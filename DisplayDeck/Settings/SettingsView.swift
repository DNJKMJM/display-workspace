import SwiftUI

/// 設定のウィンドウの中身。
struct SettingsView: View {
    let settings: AppSettings
    let displayStore: DisplayStore
    let workspaces: WorkspaceStore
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
        .frame(width: 440)
        .fixedSize(horizontal: false, vertical: true)
    }

    private static let version =
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "–"

    private var workspaceCount: Binding<Int> {
        Binding(get: { settings.workspaceCount }, set: { workspaces.setCount($0) })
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
