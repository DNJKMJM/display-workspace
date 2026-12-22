import SwiftUI

/// 「使うウィンドウを選ぶ一覧」の見た目。
struct WindowPickerView: View {
    let state: WindowPickerState
    let choose: (Int) -> Void

    static let width: CGFloat = 440
    private static let rowHeight: CGFloat = 30
    private static let rowSpacing: CGFloat = 2
    /// スクロールせずに出す行数の上限。
    private static let visibleRows = 10

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                if let icon = state.icon {
                    Image(nsImage: icon)
                        .resizable()
                        .frame(width: 20, height: 20)
                }
                Text(verbatim: state.appName)
                    .font(.headline)
                    .lineLimit(1)
            }
            .padding(.horizontal, 6)

            ScrollViewReader { proxy in
                ScrollView(.vertical) {
                    VStack(spacing: Self.rowSpacing) {
                        ForEach(state.items) { item in
                            row(item)
                                .id(item.id)
                        }
                    }
                }
                .frame(height: listHeight)
                .onChange(of: state.selection) { _, selection in
                    proxy.scrollTo(selection)
                }
            }
        }
        .padding(10)
        .frame(width: Self.width)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
    }

    private var listHeight: CGFloat {
        let rows = CGFloat(min(state.items.count, Self.visibleRows))
        return rows * Self.rowHeight + max(rows - 1, 0) * Self.rowSpacing
    }

    private func row(_ item: WindowPickerItem) -> some View {
        let isSelected = item.id == state.selection
        return HStack(spacing: 8) {
            // 数字キーで選べる行には、その数字を出す。
            Text(verbatim: item.id < WindowChoice.digitLimit ? "\(item.id + 1)" : "")
                .font(.callout.monospacedDigit())
                .foregroundStyle(isSelected ? AnyShapeStyle(.white.opacity(0.8)) : AnyShapeStyle(.secondary))
                .frame(width: 14, alignment: .trailing)
            // 長い名前は、途中を省いて 1 行に収める。
            Text(verbatim: item.title)
                .lineLimit(1)
                .truncationMode(.middle)
            Spacer(minLength: 8)
            if item.isPinned {
                Image(systemName: "pin.fill")
                    .font(.caption)
                    .foregroundStyle(isSelected ? AnyShapeStyle(.white.opacity(0.8)) : AnyShapeStyle(.secondary))
                    .accessibilityLabel(Text("Pinned"))
            }
            place(item)
                .font(.caption)
                .foregroundStyle(isSelected ? AnyShapeStyle(.white.opacity(0.8)) : AnyShapeStyle(.secondary))
                .lineLimit(1)
                .fixedSize()
        }
        .foregroundStyle(isSelected ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
        .padding(.horizontal, 8)
        .frame(height: Self.rowHeight)
        .background(isSelected ? Color.accentColor : .clear, in: RoundedRectangle(cornerRadius: 6))
        .contentShape(Rectangle())
        .onHover { inside in
            if inside { state.selection = item.id }
        }
        .onTapGesture { choose(item.id) }
    }

    /// そのウィンドウが今どこにあるか（最小化している・どのワークスペースにあるか）。
    @ViewBuilder
    private func place(_ item: WindowPickerItem) -> some View {
        if item.isMinimized {
            Text("Minimized")
        } else if let workspace = item.workspace {
            Text("Workspace \(WorkspaceLayout.name(of: workspace))")
        }
    }
}
