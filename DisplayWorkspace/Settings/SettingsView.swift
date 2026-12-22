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
                VStack(alignment: .leading, spacing: 4) {
                    // 訳が長い言語でも切れないように、ラベルを折り返す。
                    Toggle(isOn: draftBinding.movesOnCommandTab) {
                        Text("Bring the app selected with ⌘Command + Tab to the display with the pointer")
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text("New windows and apps selected from the Dock always appear on the display with the pointer.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                VStack(alignment: .leading, spacing: 4) {
                    Toggle(isOn: draftBinding.choosesWindowAfterCommandTab) {
                        Text("Choose which window to use after ⌘Command + Tab")
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text("When the app has two or more windows, a list appears on the display with the pointer.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                pinnedSelectionPicker
            }

            Section {
                shortcutPicker
                windowActionToggles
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

    /// 数字キーと一緒に押すキーの選択欄。
    @ViewBuilder
    private var shortcutPicker: some View {
        let title: LocalizedStringKey = "Show the workspace on the display with the pointer"
        let digits = draft.workspaceCount > 1 ? "1–\(draft.workspaceCount)" : "1"
        // 選択肢が長いので、項目名の下の行に置く（横に並べると、選んだ組み合わせが途中で切れる）。
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .fixedSize(horizontal: false, vertical: true)
            Picker(title, selection: draftBinding.showShortcut) {
                Text("Don’t use").tag(0)
                ForEach(showChoices, id: \.rawValue) { choice in
                    Text(verbatim: "\(choice.displayName) + \(digits)").tag(choice.rawValue)
                }
            }
            .labelsHidden()
            .fixedSize()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        if shortcuts.showFailed {
            Text("This combination can’t be used")
                .font(.caption)
                .foregroundStyle(.red)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// 「出す」の選択欄に出す組み合わせ。「移す」「固定」がオンの間は、その組み合わせを出さない。
    private var showChoices: [ShortcutModifiers] {
        ShortcutModifiers.showChoices(
            reservesWindowActions: draft.movesWindowWithShortcut || draft.pinsWindowWithShortcut,
            current: draft.showShortcut
        )
    }

    /// 固定したウィンドウが選ばれたときの動きの選択欄。
    private var pinnedSelectionPicker: some View {
        let title: LocalizedStringKey = "When a pinned window is selected"
        // 選択肢が長いので、項目名の下の行に置く。
        return VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .fixedSize(horizontal: false, vertical: true)
            Picker(title, selection: draftBinding.pinnedSelection) {
                Text("Show its workspace on the display with the pointer")
                    .tag(WindowTracking.PinnedSelection.showWorkspace)
                Text("Change nothing and show which workspace it is pinned to")
                    .tag(WindowTracking.PinnedSelection.stay)
            }
            .labelsHidden()
            .fixedSize()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// 「使っているウィンドウを移す」「固定する」ショートカットのスイッチ。キーの組み合わせは変えられない。
    @ViewBuilder
    private var windowActionToggles: some View {
        let keys = ShortcutModifiers.windowActions.displayName
        let digits = draft.workspaceCount > 1 ? "1–\(draft.workspaceCount)" : "1"
        // 「出す」が同じ組み合わせを使っている間は、使えない。
        let canUse = ShortcutModifiers.canUseWindowActions(
            show: draft.showShortcut == 0 ? nil : ShortcutModifiers(rawValue: draft.showShortcut)
        )
        Toggle(isOn: draftBinding.movesWindowWithShortcut) {
            Text("Move the window in use to a workspace with \("\(keys) + \(digits)")")
                .fixedSize(horizontal: false, vertical: true)
        }
        .disabled(!canUse)
        VStack(alignment: .leading, spacing: 4) {
            Toggle(isOn: draftBinding.pinsWindowWithShortcut) {
                Text("Pin the window in use to its workspace with \("\(keys) + 0")")
                    .fixedSize(horizontal: false, vertical: true)
            }
            .disabled(!canUse)
            Text("A pinned window stays in its workspace when you select its app. Press again to unpin.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        if shortcuts.windowActionsFailed {
            Text("This combination can’t be used")
                .font(.caption)
                .foregroundStyle(.red)
                .fixedSize(horizontal: false, vertical: true)
        }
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
            movesOnCommandTab: settings.movesOnCommandTab,
            choosesWindowAfterCommandTab: settings.choosesWindowAfterCommandTab,
            movesWindowWithShortcut: settings.movesWindowWithShortcut,
            pinsWindowWithShortcut: settings.pinsWindowWithShortcut,
            pinnedSelection: settings.pinnedSelection,
            showShortcut: settings.showShortcut?.rawValue ?? 0,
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
        let windowActionsChanged = new.movesWindowWithShortcut != old.movesWindowWithShortcut
            || new.pinsWindowWithShortcut != old.pinsWindowWithShortcut
        if windowActionsChanged {
            settings.setMovesWindowWithShortcut(new.movesWindowWithShortcut)
            settings.setPinsWindowWithShortcut(new.pinsWindowWithShortcut)
        }
        if new.showShortcut != old.showShortcut {
            shortcuts.setShow(new.showShortcut == 0 ? nil : ShortcutModifiers(rawValue: new.showShortcut))
        } else if new.workspaceCount != old.workspaceCount || windowActionsChanged {
            // 数字キーの範囲や、登録するショートカットが変わるので、登録をやり直す。
            shortcuts.apply()
        }
        if new.pinnedSelection != old.pinnedSelection {
            settings.setPinnedSelection(new.pinnedSelection)
        }
        if new.movesOnCommandTab != old.movesOnCommandTab {
            settings.setMovesOnCommandTab(new.movesOnCommandTab)
        }
        if new.choosesWindowAfterCommandTab != old.choosesWindowAfterCommandTab {
            settings.setChoosesWindowAfterCommandTab(new.choosesWindowAfterCommandTab)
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
        } else if !loginFailed, !shortcuts.showFailed, !shortcuts.windowActionsFailed {
            // 適用できたら、パネルを閉じる。断られた項目があるときは、その表示を見せるために残す。
            close()
        }
    }
}
