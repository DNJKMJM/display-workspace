import SwiftUI

/// 設定のウィンドウの中身。
struct SettingsView: View {
    let settings: AppSettings
    let displayStore: DisplayStore
    let workspaces: WorkspaceStore
    let shortcuts: ShortcutController
    /// 言語を変えたあとに、アプリを起動し直す。
    let relaunch: () -> Void

    @State private var launchesAtLogin = LoginItem.isEnabled
    @State private var loginItemFailed = false

    var body: some View {
        Form {
            Section("Workspaces") {
                Picker("Number of workspaces", selection: workspaceCount) {
                    ForEach(Array(SettingsRules.workspaceCountRange), id: \.self) { count in
                        Text(verbatim: "\(count)").tag(count)
                    }
                }
                Toggle("Bring the selected app’s window to the current display", isOn: bringsActivatedWindow)
            }

            Section {
                shortcutPicker(
                    "Show a workspace", selected: settings.showShortcut, other: settings.moveShortcut,
                    failed: shortcuts.showFailed
                ) { shortcuts.setShow($0) }
                shortcutPicker(
                    "Move the window to a workspace", selected: settings.moveShortcut,
                    other: settings.showShortcut, failed: shortcuts.moveFailed
                ) { shortcuts.setMove($0) }
            } header: {
                Text("Keyboard Shortcuts")
            } footer: {
                Text("Press together with a number key: 1 for A, 2 for B, and so on.")
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            Section("Display Names") {
                ForEach(displayStore.displays) { display in
                    TextField(text: alias(for: display), prompt: Text(verbatim: display.name)) {
                        Text(verbatim: display.name)
                    }
                }
            }

            Section("General") {
                Picker("Language", selection: language) {
                    Text("System Default").tag("")
                    ForEach(SettingsRules.languages, id: \.code) { language in
                        Text(verbatim: language.name).tag(language.code)
                    }
                }
                Toggle("Launch at login", isOn: loginItem)
                if loginItemFailed {
                    Text("Couldn’t change the login setting")
                        .font(.caption)
                        .foregroundStyle(.red)
                }
            }

            Section {
                Text("Version \(Self.version)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .frame(width: 520)
        .fixedSize(horizontal: false, vertical: true)
    }

    private static let version =
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "–"

    private var workspaceCount: Binding<Int> {
        Binding(
            get: { settings.workspaceCount },
            set: {
                workspaces.setCount($0)
                shortcuts.apply()
            }
        )
    }

    /// 数字キーと一緒に押すキーの選択欄。もう片方のショートカットが使っている組み合わせは出さない。
    @ViewBuilder
    private func shortcutPicker(
        _ title: LocalizedStringKey, selected: ShortcutModifiers?, other: ShortcutModifiers?,
        failed: Bool, set: @escaping (ShortcutModifiers?) -> Void
    ) -> some View {
        let digits = settings.workspaceCount > 1 ? "1–\(settings.workspaceCount)" : "1"
        // 選択肢が長いので、項目名の下の行に置く（横に並べると、選んだ組み合わせが途中で切れる）。
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
            Picker(title, selection: Binding(
                get: { selected?.rawValue ?? 0 },
                set: { set($0 == 0 ? nil : ShortcutModifiers(rawValue: $0)) }
            )) {
                Text("Don’t use").tag(0)
                ForEach(ShortcutModifiers.choices.filter { $0 != other }, id: \.rawValue) { choice in
                    Text(verbatim: "\(choice.displayName) + \(digits)").tag(choice.rawValue)
                }
            }
            .labelsHidden()
            .fixedSize()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        if failed {
            Text("This combination can’t be used")
                .font(.caption)
                .foregroundStyle(.red)
        }
    }

    private var bringsActivatedWindow: Binding<Bool> {
        Binding(get: { settings.bringsActivatedWindow }, set: { settings.setBringsActivatedWindow($0) })
    }

    private func alias(for display: DisplayInfo) -> Binding<String> {
        Binding(
            get: { settings.alias(for: display.stableKey) ?? "" },
            set: { settings.setAlias($0, for: display.stableKey) }
        )
    }

    private var language: Binding<String> {
        Binding(
            get: { settings.languageCode ?? "" },
            set: { code in
                let code = code.isEmpty ? nil : code
                guard code != settings.languageCode else { return }
                settings.setLanguageCode(code)
                relaunch()
            }
        )
    }

    private var loginItem: Binding<Bool> {
        Binding(
            get: { launchesAtLogin },
            set: { enabled in
                loginItemFailed = !LoginItem.setEnabled(enabled)
                launchesAtLogin = LoginItem.isEnabled
            }
        )
    }
}
