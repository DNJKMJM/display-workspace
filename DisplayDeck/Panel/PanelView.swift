import SwiftUI

/// メニューバーのアイコンから開くパネルの中身。
struct PanelView: View {
    let store: DisplayStore
    let nightShift: NightShiftStore

    var body: some View {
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
                    DisplayRow(display: display, store: store)
                    Divider()
                }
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
        Button {
            NSApplication.shared.terminate(nil)
        } label: {
            Text("Quit DisplayDeck")
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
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
            } else if nightShift.didFail {
                Text("Couldn’t change Night Shift")
                    .font(.caption2)
                    .foregroundStyle(.red)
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

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: display.isBuiltin ? "laptopcomputer" : "display")
                .font(.title2)
                .foregroundStyle(.secondary)
                .frame(width: 30)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 4) {
                Text(verbatim: display.name)
                    .font(.body.weight(.medium))
                    .lineLimit(1)
                    .truncationMode(.tail)

                HStack(spacing: 4) {
                    if display.isBuiltin {
                        Badge("Built-in")
                    } else {
                        Badge("External")
                    }
                    if display.isMain {
                        Badge("Main")
                    }
                    if display.isMirrored {
                        Badge("Mirrored")
                    }
                }

                Text(detailText)
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                if !display.resolutions.isEmpty {
                    ResolutionControl(display: display, store: store)
                        .padding(.top, 4)
                }

                if store.brightness[display.id] != nil
                    || store.brightnessUnsupportedDisplayIDs.contains(display.id) {
                    BrightnessControl(display: display, store: store)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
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
            } else if store.failedDisplayIDs.contains(display.id) {
                Text("Couldn’t change the resolution")
                    .font(.caption2)
                    .foregroundStyle(.red)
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
