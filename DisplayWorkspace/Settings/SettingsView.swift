import SwiftUI

/// 設定の画面。パネルの中に、画面の一覧と入れ替えて出す。
///
/// 値を変えただけでは反映しない。「適用」で保存・反映する。適用する前に「戻る」を押した・
/// パネルが閉じた場合も、編集中の値は `PanelState` に残る（次に開いたときに、適用するか元に戻すかを選べる）。
struct SettingsView: View {
    let settings: AppSettings
    let displayStore: DisplayStore
    let workspaces: WorkspaceStore
    let shortcuts: ShortcutController
    /// 編集中の値の置き場所。
    let state: PanelState
    /// 言語を変えたあとに、アプリを起動し直す。
    let relaunch: () -> Void
    /// 画面の一覧に戻る。
    let back: () -> Void
    /// パネルを閉じる。
    let close: () -> Void

    /// 保存してある値。
    @State private var saved: SettingsDraft
    @State private var loginItemFailed = false
    /// 全部出したときの、設定の中身の高さ（測った値）。
    @State private var formHeight: CGFloat?

    /// 設定を出している間のパネルの幅。
    static let width: CGFloat = 520

    init(
        settings: AppSettings, displayStore: DisplayStore, workspaces: WorkspaceStore,
        shortcuts: ShortcutController, state: PanelState, relaunch: @escaping () -> Void, back: @escaping () -> Void,
        close: @escaping () -> Void
    ) {
        self.settings = settings
        self.displayStore = displayStore
        self.workspaces = workspaces
        self.shortcuts = shortcuts
        self.state = state
        self.relaunch = relaunch
        self.back = back
        self.close = close
        _saved = State(initialValue: Self.snapshot(of: settings))
    }

    /// 編集している途中の値。まだ何も変えていなければ、保存してある値。
    private var draft: SettingsDraft { state.settingsDraft ?? saved }

    private var draftBinding: Binding<SettingsDraft> {
        Binding(get: { draft }, set: { state.settingsDraft = $0 })
    }

    private var isChanged: Bool { draft.differs(from: saved) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            Divider()
            // 画面に収まるなら、中身の高さのまま全部出す。収まらない（画面が低い）ときは、
            // 高さを上限で止めて、中をスクロールさせる。
            if let formHeight, formHeight > maxFormHeight {
                form.frame(height: maxFormHeight)
            } else {
                form
                    .fixedSize(horizontal: false, vertical: true)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { formHeight = $0 }
            }
            Divider()
            buttons
        }
        .frame(width: Self.width)
        // 画面の構成が変わったら、収まるかどうかを測り直す。
        .onChange(of: maxFormHeight) { formHeight = nil }
    }

    /// 設定の中身の高さの上限。いちばん低い画面でも、メニューバーの下に収まるようにする。
    private var maxFormHeight: CGFloat {
        let lowest = displayStore.displays.map(\.pointHeight).min() ?? 800
        return max(CGFloat(lowest) - Self.reservedHeight, 300)
    }

    /// メニューバー・見出し・下のボタン・余白のぶん。
    private static let reservedHeight: CGFloat = 170

    private var header: some View {
        HStack(spacing: 8) {
            Button(action: back) {
                Label("Back", systemImage: "chevron.left")
            }
            .buttonStyle(.plain)
            Spacer()
            Text("Settings")
                .font(.headline)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }

    private var buttons: some View {
        HStack {
            Spacer()
            Button("Revert") {
                state.settingsDraft = nil
            }
            .disabled(!isChanged)
            Button("Apply", action: apply)
                .keyboardShortcut(.defaultAction)
                .disabled(!isChanged)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }

    private var form: some View {
        Form {
            Section("Workspaces") {
                Picker("Number of workspaces", selection: draftBinding.workspaceCount) {
                    ForEach(Array(SettingsRules.workspaceCountRange), id: \.self) { count in
                        Text(verbatim: "\(count)").tag(count)
                    }
                }
                selectionModePicker
            }

            Section {
                shortcutPicker(
                    "Show the workspace on the display with the pointer", selection: draftBinding.showShortcut,
                    choices: ShortcutModifiers.choices(excluding: ShortcutModifiers(rawValue: draft.moveShortcut)),
                    key: digits, failed: shortcuts.showFailed
                )
                shortcutPicker(
                    "Move the window in use to the workspace", selection: draftBinding.moveShortcut,
                    choices: ShortcutModifiers.choices(excluding: ShortcutModifiers(rawValue: draft.showShortcut)),
                    key: digits, failed: shortcuts.moveFailed
                )
                shortcutPicker(
                    "Pin or unpin the window in use", selection: draftBinding.pinShortcut,
                    choices: ShortcutModifiers.choices(excluding: nil),
                    key: "0", failed: shortcuts.pinFailed,
                    note: "A pinned window stays in its workspace when you select its app. Press again to unpin."
                )
            } header: {
                Text("Keyboard Shortcuts")
            }

            Section("Display Names") {
                ForEach(displayStore.displays) { display in
                    TextField(text: alias(for: display), prompt: Text(verbatim: display.name)) {
                        Text(verbatim: display.name)
                    }
                }
            }

            Section("General") {
                Picker("Language", selection: draftBinding.languageCode) {
                    Text("System Default").tag("")
                    ForEach(SettingsRules.languages, id: \.code) { language in
                        Text(verbatim: language.name).tag(language.code)
                    }
                }
                Toggle("Launch at login", isOn: draftBinding.launchesAtLogin)
                if loginItemFailed {
                    Text("Couldn’t change the login setting")
                        .font(.caption)
                        .foregroundStyle(.red)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            Section {
                Text("Version \(Self.version)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }

    private static let version =
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "–"

    /// ショートカットの選択肢に出す、数字キーの範囲（ワークスペースの数に合わせる）。
    private var digits: String {
        draft.workspaceCount > 1 ? "1–\(draft.workspaceCount)" : "1"
    }

    /// ショートカットの、一緒に押すキーの選択欄。
    /// - Parameter key: 組み合わせと一緒に押すキーの表示（数字の範囲か、0）。
    @ViewBuilder
    private func shortcutPicker(
        _ title: LocalizedStringKey, selection: Binding<Int>, choices: [ShortcutModifiers], key: String, failed: Bool,
        note: LocalizedStringKey? = nil
    ) -> some View {
        // 選択肢が長いので、項目名の下の行に置く（横に並べると、選んだ組み合わせが途中で切れる）。
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .fixedSize(horizontal: false, vertical: true)
            Picker(title, selection: selection) {
                ForEach(choices, id: \.rawValue) { choice in
                    Text(verbatim: "\(choice.displayName) + \(key)").tag(choice.rawValue)
                }
            }
            .labelsHidden()
            .fixedSize()
            // 補足は、区切り線で分けずに、同じ行の中に置く。
            if let note {
                Text(note)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        if failed {
            Text("This combination can’t be used")
                .font(.caption)
                .foregroundStyle(.red)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// アプリを選んだときの動きの選択欄。
    private var selectionModePicker: some View {
        let title: LocalizedStringKey = "When an app is selected with ⌘Command + Tab or the Dock"
        // 選択肢が長いので、項目名の下の行に置く。
        return VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .fixedSize(horizontal: false, vertical: true)
            Picker(title, selection: draftBinding.selectionMode) {
                Text("Bring its window to the current workspace").tag(WindowTracking.SelectionMode.bring)
                Text("Switch to the workspace of its window").tag(WindowTracking.SelectionMode.switchWorkspace)
                Text("Do nothing").tag(WindowTracking.SelectionMode.off)
            }
            .labelsHidden()
            .fixedSize()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func alias(for display: DisplayInfo) -> Binding<String> {
        Binding(
            get: { draft.aliases[display.stableKey] ?? "" },
            set: {
                var edited = draft
                edited.aliases[display.stableKey] = $0
                state.settingsDraft = edited
            }
        )
    }

    static func snapshot(of settings: AppSettings) -> SettingsDraft {
        SettingsDraft(
            workspaceCount: settings.workspaceCount,
            selectionMode: settings.selectionMode,
            showShortcut: settings.showShortcut.rawValue,
            moveShortcut: settings.moveShortcut.rawValue,
            pinShortcut: settings.pinShortcut.rawValue,
            aliases: settings.displayAliases,
            languageCode: settings.languageCode ?? "",
            launchesAtLogin: LoginItem.isEnabled
        )
    }

    /// 変えた項目だけを保存・反映する。
    private func apply() {
        let old = saved.normalized()
        let new = draft.normalized()

        if new.workspaceCount != old.workspaceCount {
            workspaces.setCount(new.workspaceCount)
        }
        let shortcutsChanged = new.showShortcut != old.showShortcut || new.moveShortcut != old.moveShortcut
            || new.pinShortcut != old.pinShortcut
        if shortcutsChanged {
            settings.setShowShortcut(ShortcutModifiers(rawValue: new.showShortcut))
            settings.setMoveShortcut(ShortcutModifiers(rawValue: new.moveShortcut))
            settings.setPinShortcut(ShortcutModifiers(rawValue: new.pinShortcut))
        }
        if shortcutsChanged || new.workspaceCount != old.workspaceCount {
            // 数字キーの範囲や、組み合わせが変わるので、登録をやり直す。
            shortcuts.apply()
        }
        if new.selectionMode != old.selectionMode {
            settings.setSelectionMode(new.selectionMode)
        }
        for key in Set(old.aliases.keys).union(new.aliases.keys) where old.aliases[key] != new.aliases[key] {
            settings.setAlias(new.aliases[key] ?? "", for: key)
        }
        var loginFailed = false
        if new.launchesAtLogin != old.launchesAtLogin {
            loginFailed = !LoginItem.setEnabled(new.launchesAtLogin)
            loginItemFailed = loginFailed
        }

        let languageChanged = new.languageCode != old.languageCode
        if languageChanged {
            settings.setLanguageCode(new.languageCode.isEmpty ? nil : new.languageCode)
        }

        // 実際に保存された値（断られた項目は元のまま）を読み直す。
        saved = Self.snapshot(of: settings)
        state.settingsDraft = nil

        if languageChanged {
            relaunch()
        } else if !loginFailed, !shortcuts.anyFailed {
            // 適用できたら、パネルを閉じる。断られた項目があるときは、その表示を見せるために残す。
            close()
        }
    }
}
