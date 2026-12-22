import SwiftUI

/// メニューバーのアイコンから開くパネルの中身。
struct PanelView: View {
    let store: DisplayStore
    let nightShift: NightShiftStore
    let workspaces: WorkspaceStore
    let settings: AppSettings
    let shortcuts: ShortcutController
    let state: PanelState
    let relaunch: () -> Void
    /// パネルを閉じる。
    let close: () -> Void

    var body: some View {
        if state.showsSettings {
            SettingsView(
                settings: settings, displayStore: store, workspaces: workspaces, shortcuts: shortcuts,
                state: state, relaunch: relaunch, back: { state.showsSettings = false }, close: close
            )
        } else {
            list
        }
    }

    private var list: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            Divider()
            if store.displays.isEmpty {
                Text("No displays found")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.vertical, 24)
            } else {
                ForEach(store.displays) { display in
                    DisplayRow(display: display, store: store, workspaces: workspaces, settings: settings)
                    Divider()
                }
            }
            if !workspaces.isTrusted {
                WorkspacePermissionSection(workspaces: workspaces, relaunch: relaunch)
                Divider()
            } else if !workspaces.pinnedWindows.isEmpty {
                PinnedWindowsSection(workspaces: workspaces)
                Divider()
            }
            NightShiftSection(nightShift: nightShift)
            Divider()
            footer
        }
        .frame(width: 320)
    }

    private var header: some View {
        HStack {
            Text("Displays")
                .font(.headline)
            Spacer()
            Text(verbatim: "\(store.displays.count)")
                .font(.subheadline.monospacedDigit())
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }

    private var footer: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                state.showsSettings = true
            } label: {
                HStack {
                    Text("Settings")
                    Spacer()
                    if state.hasUnappliedChanges(settings: settings) {
                        Text("Unapplied changes")
                            .font(.caption)
                            .foregroundStyle(.orange)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            Divider()
            footerButton("Quit DisplayWorkspace") {
                NSApplication.shared.terminate(nil)
            }
        }
    }

    private func footerButton(_ title: LocalizedStringKey, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }
}

/// 画面に出すワークスペースを選ぶボタンの並び。
private struct WorkspaceSwitcher: View {
    let display: DisplayInfo
    let workspaces: WorkspaceStore

    var body: some View {
        HStack(spacing: 4) {
            ForEach(0..<workspaces.layout.count, id: \.self) { workspace in
                WorkspaceButton(
                    workspace: workspace, isSelected: workspaces.layout.visible[display.id] == workspace
                ) {
                    workspaces.show(workspace, on: display)
                }
            }
        }
    }
}

/// ワークスペース 1 つ分のボタン（A・B・C…）。
private struct WorkspaceButton: View {
    let workspace: Int
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        let name = WorkspaceLayout.name(of: workspace)
        Button(action: action) {
            Text(verbatim: name)
                .font(.caption.weight(.semibold))
                .foregroundStyle(isSelected ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
                .frame(width: 26, height: 20)
                .background(
                    isSelected ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(.quaternary),
                    in: RoundedRectangle(cornerRadius: 5)
                )
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("Workspace \(name)"))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// 固定してあるウィンドウの一覧。行ごとに、入っているワークスペースの番号と、固定を外すボタンを出す。
struct PinnedWindowsSection: View {
    let workspaces: WorkspaceStore

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label("Pinned Windows", systemImage: "pin")
                .font(.subheadline.weight(.semibold))
            ForEach(workspaces.pinnedWindows) { pinned in
                PinnedWindowRow(
                    icon: NSRunningApplication(processIdentifier: pinned.pid)?.icon,
                    title: pinned.title ?? NSRunningApplication(processIdentifier: pinned.pid)?.localizedName ?? "",
                    workspace: pinned.workspace
                ) {
                    workspaces.unpin(pinned)
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }
}

/// 固定してあるウィンドウ 1 枚分の行。
struct PinnedWindowRow: View {
    let icon: NSImage?
    let title: String
    let workspace: Int
    let unpin: () -> Void

    var body: some View {
        HStack(spacing: 6) {
            if let icon {
                Image(nsImage: icon)
                    .resizable()
                    .frame(width: 16, height: 16)
            }
            // 長い名前は、途中を省いて 1 行に収める。
            Text(verbatim: title)
                .font(.callout)
                .lineLimit(1)
                .truncationMode(.middle)
            Spacer(minLength: 6)
            Text(verbatim: WorkspaceLayout.name(of: workspace))
                .font(.caption.weight(.semibold))
                .frame(width: 26, height: 20)
                .background(.quaternary, in: RoundedRectangle(cornerRadius: 5))
                .accessibilityLabel(Text("Workspace \(WorkspaceLayout.name(of: workspace))"))
            Button(action: unpin) {
                Image(systemName: "pin.slash")
                    .frame(width: 22, height: 20)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)
            .help(Text("Unpin"))
            .accessibilityLabel(Text("Unpin"))
        }
    }
}

/// アクセシビリティの許可をもらう前に出す案内。
private struct WorkspacePermissionSection: View {
    let workspaces: WorkspaceStore
    let relaunch: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label("Workspaces", systemImage: "rectangle.3.group")
                .font(.body.weight(.medium))
            Text("To move windows between workspaces, allow DisplayWorkspace in Accessibility settings.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Button("Open Accessibility Settings") {
                workspaces.requestPermission()
            }
            .controlSize(.small)
            Text("If the buttons don’t appear after allowing, restart DisplayWorkspace.")
                .font(.caption2)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Button("Restart DisplayWorkspace", action: relaunch)
                .controlSize(.small)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }
}

/// Night Shift のスイッチと強さ。Mac 全体で 1 つの設定なので、ディスプレイの行とは別に置く。
private struct NightShiftSection: View {
    let nightShift: NightShiftStore

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Toggle(isOn: isEnabled) {
                Label("Night Shift", systemImage: "moon")
                    .font(.body.weight(.medium))
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .toggleStyle(.switch)
            .controlSize(.small)

            HStack(spacing: 6) {
                Image(systemName: "thermometer.medium")
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
                Slider(value: strength, in: 0...1) {
                    Text("Color Temperature")
                }
                .labelsHidden()
                .controlSize(.small)
                Text(verbatim: Brightness.percentText(nightShift.strength))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
                    .frame(width: 36, alignment: .trailing)
            }
            .disabled(!nightShift.isEnabled)

            if !nightShift.isSupported {
                Text("Night Shift isn’t available on this Mac")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else if nightShift.didFail {
                Text("Couldn’t change Night Shift")
                    .font(.caption2)
                    .foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .disabled(!nightShift.isSupported)
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }

    private var isEnabled: Binding<Bool> {
        Binding(get: { nightShift.isEnabled }, set: { nightShift.setEnabled($0) })
    }

    private var strength: Binding<Double> {
        Binding(get: { nightShift.strength }, set: { nightShift.setStrength($0) })
    }
}

/// ディスプレイ 1 台分の行。
struct DisplayRow: View {
    let display: DisplayInfo
    let store: DisplayStore
    let workspaces: WorkspaceStore
    let settings: AppSettings

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: display.isBuiltin ? "laptopcomputer" : "display")
                .font(.title2)
                .foregroundStyle(.secondary)
                .frame(width: 30)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    // 別名があれば別名を出す。macOS の名前は、重ねたときの説明で見られる。
                    Text(verbatim: settings.alias(for: display.stableKey) ?? display.name)
                        .font(.body.weight(.medium))
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .help(Text(verbatim: display.name))
                    Spacer(minLength: 0)
                    PowerButton(display: display, store: store)
                }

                HStack(spacing: 4) {
                    if display.isBuiltin {
                        Badge("Built-in")
                    } else {
                        Badge("External")
                    }
                    if display.isMain {
                        Badge("Main")
                    }
                    if display.isMirrored, !isOff {
                        Badge("Mirrored")
                    }
                    if isOff {
                        Badge("Off")
                    }
                }

                // オフの間は、解像度と明るさを出さない（ミラーの相手の値になっていて、操作もできない）。
                if !isOff {
                    if workspaces.canShowWorkspaces(on: display) {
                        WorkspaceSwitcher(display: display, workspaces: workspaces)
                            .padding(.vertical, 2)
                    }

                    Text(detailText)
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)

                    if !display.resolutions.isEmpty {
                        ResolutionControl(display: display, store: store)
                            .padding(.top, 4)
                    }

                    if hasBrightnessState {
                        BrightnessControl(display: display, store: store)
                    }
                }

                if store.powerFailedDisplayIDs.contains(display.id) {
                    Text("Couldn’t turn the display on or off")
                        .font(.caption2)
                        .foregroundStyle(.red)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }

    private var isOff: Bool {
        store.offDisplayIDs.contains(display.id)
    }

    /// 明るさを変えられるか・変えられないかが分かっている（外付けを調べている途中ではない）。
    private var hasBrightnessState: Bool {
        store.brightness[display.id] != nil
            || store.brightnessUnsupportedDisplayIDs.contains(display.id)
    }

    private var detailText: String {
        var parts = [String(localized: "\(display.pixelResolutionText) px")]
        if display.isScaled {
            parts.append(String(localized: "Looks like \(display.pointResolutionText)"))
        }
        if let refreshRate = display.refreshRateText {
            parts.append(refreshRate)
        }
        return parts.joined(separator: " · ")
    }
}

/// 倍率（解像度）を選ぶ選択欄。
private struct ResolutionControl: View {
    let display: DisplayInfo
    let store: DisplayStore

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Picker(selection: selection) {
                // 広い順に並べる。
                ForEach(display.listedResolutions.reversed()) { option in
                    Text(verbatim: label(for: option)).tag(option.id)
                }
            } label: {
                Text("Resolution")
            }
            .pickerStyle(.menu)
            .labelsHidden()
            .fixedSize()
            .disabled(display.isMirrored)

            if display.isMirrored {
                Text("Unavailable while mirroring")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else if store.failedDisplayIDs.contains(display.id) {
                Text("Couldn’t change the resolution")
                    .font(.caption2)
                    .foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var selection: Binding<String> {
        Binding(
            get: { display.listedResolutions.first { display.isCurrent($0) }?.id ?? "" },
            set: { id in
                guard let option = display.listedResolutions.first(where: { $0.id == id }) else { return }
                store.setResolution(option, for: display)
            }
        )
    }

    /// 例: 「1920×1080(FHD)」「2560×1440(WQHD)」「3024×1964(Default)」。
    private func label(for option: ResolutionOption) -> String {
        var notes: [String] = []
        if !display.isBuiltin, let name = option.standardName {
            notes.append(name)
        }
        if option.isDefault {
            notes.append(String(localized: "Default"))
        }
        let size = option.sizeText(isBuiltin: display.isBuiltin)
        guard !notes.isEmpty else { return size }
        return "\(size)(\(notes.joined(separator: String(localized: ", "))))"
    }
}

/// 画面のオン/オフのボタン。
private struct PowerButton: View {
    let display: DisplayInfo
    let store: DisplayStore

    private var isOff: Bool {
        store.offDisplayIDs.contains(display.id)
    }

    var body: some View {
        Button {
            store.setPower(on: isOff, for: display)
        } label: {
            Image(systemName: "power")
                .font(.caption.weight(.bold))
                .foregroundStyle(isOff ? AnyShapeStyle(.secondary) : AnyShapeStyle(.white))
                .frame(width: 22, height: 22)
                .background(
                    isOff ? AnyShapeStyle(.quaternary) : AnyShapeStyle(Color.accentColor),
                    in: Circle()
                )
        }
        .buttonStyle(.plain)
        // 最後の 1 台などオフにできない画面も、点いている見た目のままにする（押しても何も起きない。
        // 無効の見た目にすると、オフの画面と見分けがつかない）。理由は、重ねたときの説明に出す。
        .help(helpText)
        .accessibilityLabel(isOff ? Text("Turn On") : Text("Turn Off"))
    }

    private var helpText: LocalizedStringKey {
        if isOff { return "Turn On" }
        if store.isInOtherMirror(display) { return "Unavailable while mirroring" }
        if !store.canTurnOff(display) { return "The last display that is on can’t be turned off" }
        return "Turn Off"
    }
}

/// 明るさのスライダー。
private struct BrightnessControl: View {
    let display: DisplayInfo
    let store: DisplayStore

    private var isSupported: Bool {
        store.brightness[display.id] != nil
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 6) {
                Image(systemName: "sun.max")
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
                Slider(value: value, in: 0...1) {
                    Text("Brightness")
                }
                .labelsHidden()
                .controlSize(.small)
                Text(verbatim: isSupported ? Brightness.percentText(store.brightness[display.id] ?? 0) : "–")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
                    .frame(width: 36, alignment: .trailing)
            }
            .disabled(!isSupported)

            if !isSupported {
                Text(display.isBuiltin
                    ? "Brightness isn’t available on this Mac"
                    : "Brightness can’t be changed on this display or connection")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else if store.brightnessFailedDisplayIDs.contains(display.id) {
                Text("Couldn’t change the brightness")
                    .font(.caption2)
                    .foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var value: Binding<Double> {
        Binding(
            get: { store.brightness[display.id] ?? 0 },
            set: { store.setBrightness($0, for: display) }
        )
    }
}

/// 「内蔵」「メイン」などの小さなラベル。
private struct Badge: View {
    private let title: LocalizedStringKey

    init(_ title: LocalizedStringKey) {
        self.title = title
    }

    var body: some View {
        Text(title)
            .font(.caption2.weight(.medium))
            .lineLimit(1)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(.quaternary, in: Capsule())
    }
}
