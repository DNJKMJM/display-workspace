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
                    DisplayRow(display: display)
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
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .accessibilityElement(children: .combine)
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
