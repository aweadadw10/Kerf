import AppKit
import SwiftUI

/// Custom sidebar that replaces SwiftUI's stock `NavigationSplitView` chrome
/// with a Typeless/Linear-style hand-built layout:
///   • Brand mark (logo + wordmark) at top
///   • Nav items with icon + label, hover/selected accent
///   • Footer area for version / status
///
/// The container uses macOS's `.sidebar` vibrancy material so it looks
/// native in both light and dark system appearance.
public struct SettingsSidebar<Tab: Hashable & Identifiable>: View {
    public struct Item: Identifiable {
        public let id: Tab
        public let label: String
        public let systemImage: String
        public init(id: Tab, label: String, systemImage: String) {
            self.id = id; self.label = label; self.systemImage = systemImage
        }
    }

    @Binding private var selection: Tab
    private let items: [Item]
    private let footer: AnyView?

    public init(
        selection: Binding<Tab>,
        items: [Item],
        footer: (some View)? = EmptyView?.none
    ) {
        self._selection = selection
        self.items = items
        self.footer = footer.map { AnyView($0) }
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            brandMark
                .padding(.horizontal, 16)
                .padding(.top, 22)
                .padding(.bottom, 28)

            VStack(spacing: 1) {
                ForEach(items) { item in
                    SidebarRow(
                        item: item,
                        selected: item.id == selection
                    ) {
                        selection = item.id
                    }
                }
            }
            .padding(.horizontal, 10)

            Spacer(minLength: 0)

            if let footer {
                footer
                    .padding(.horizontal, 18)
                    .padding(.vertical, 14)
            }
        }
        .frame(width: 220)
        .background(Color(nsColor: .textBackgroundColor))
    }

    private var brandMark: some View {
        HStack(spacing: 10) {
            ZStack {
                Circle().fill(LatheTokens.accent)
                Image(systemName: "sparkles")
                    .font(.system(size: 10, weight: .heavy))
                    .foregroundStyle(.black.opacity(0.85))
            }
            .frame(width: 24, height: 24)

            Text("Lathe")
                .font(.system(size: 16, weight: .semibold))
                .tracking(-0.2)
                .foregroundStyle(.primary)
        }
    }
}

// MARK: - Row

private struct SidebarRow<Tab: Hashable & Identifiable>: View {
    let item: SettingsSidebar<Tab>.Item
    let selected: Bool
    let action: () -> Void

    @State private var hovered = false

    var body: some View {
        HStack(spacing: 11) {
            Image(systemName: item.systemImage)
                .font(.system(size: 14, weight: .regular))
                .foregroundStyle(selected ? .primary : .secondary)
                .frame(width: 18)
            Text(item.label)
                .font(.system(size: 13.5, weight: selected ? .semibold : .regular))
                .tracking(-0.1)
                .foregroundStyle(selected ? Color.primary : Color.primary.opacity(0.72))
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(rowFill)
        )
        .contentShape(Rectangle())
        .onHover { hovered = $0 }
        .onTapGesture(perform: action)
        .animation(LatheTokens.curveHover, value: hovered)
        .animation(LatheTokens.curveHover, value: selected)
    }

    private var rowFill: Color {
        if selected { return Color.primary.opacity(0.10) }
        if hovered  { return Color.primary.opacity(0.05) }
        return .clear
    }
}

