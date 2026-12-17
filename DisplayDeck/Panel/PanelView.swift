import SwiftUI

/// メニューバーのアイコンから開くパネルの中身。
struct PanelView: View {
    let store: DisplayStore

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

/// 倍率（解像度）を選ぶ操作。横一列の候補と、すべての解像度から選ぶメニュー。
private struct ResolutionControl: View {
    let display: DisplayInfo
    let store: DisplayStore

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 4) {
                ForEach(Array(display.recommendedResolutions.enumerated()), id: \.element.id) { index, option in
                    stepButton(option, index: index)
                }
            }

            HStack(spacing: 4) {
                Text("Larger Text")
                Spacer(minLength: 4)
                allResolutionsMenu
                Spacer(minLength: 4)
                Text("More Space")
            }
            .font(.caption2)
            .foregroundStyle(.secondary)
            .lineLimit(1)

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
        .disabled(display.isMirrored)
    }

    /// 候補 1 つ分のボタン。左ほど文字が大きく、右ほど小さい。
    private func stepButton(_ option: ResolutionOption, index: Int) -> some View {
        let isCurrent = display.isCurrent(option)
        let count = display.recommendedResolutions.count
        let fontSize = count > 1
            ? 17 - 8 * Double(index) / Double(count - 1)
            : 13
        let label = option.isDefault
            ? String(localized: "\(option.text) (Default)")
            : option.text
        return Button {
            store.setResolution(option, for: display)
        } label: {
            VStack(spacing: 1) {
                Text(verbatim: "Aa")
                    .font(.system(size: fontSize, weight: .medium))
                    .frame(height: 22)
                Circle()
                    .frame(width: 3, height: 3)
                    .opacity(option.isDefault ? 0.6 : 0)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 3)
            .foregroundStyle(isCurrent ? Color.white : Color.primary)
            .background(
                isCurrent ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(.quaternary),
                in: RoundedRectangle(cornerRadius: 6)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(label)
        .accessibilityLabel(label)
        .accessibilityAddTraits(isCurrent ? .isSelected : [])
    }

    /// 今の解像度を表示し、押すとすべての解像度から選べるメニュー。
    private var allResolutionsMenu: some View {
        Menu {
            ForEach(display.resolutions.reversed()) { option in
                Button {
                    store.setResolution(option, for: display)
                } label: {
                    if display.isCurrent(option) {
                        Label(option.text, systemImage: "checkmark")
                    } else {
                        Text(verbatim: option.text)
                    }
                }
            }
        } label: {
            Text(verbatim: display.pointResolutionText)
                .font(.caption.monospacedDigit())
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
        .accessibilityLabel(Text("Resolution"))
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
