import SwiftUI

/// Flat section: just a small header line + content. No bordered card, no
/// background tint. Rows live directly on the detail pane background and
/// are separated by hairlines (use `SectionDivider`).
///
/// Matches the Typeless / 闪电说 reference aesthetic where every section is
/// part of one continuous, airy white surface — not a 2010s "card on a
/// card" stack.
public struct SettingsSection<Content: View>: View {
    private let title: String
    private let systemImage: String?
    private let content: () -> Content

    public init(
        title: String,
        systemImage: String? = nil,
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.title = title
        self.systemImage = systemImage
        self.content = content
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            content()
        }
    }

    private var header: some View {
        HStack(spacing: 7) {
            if let systemImage {
                Image(systemName: systemImage)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.tertiary)
            }
            Text(title)
                .font(.system(size: 12, weight: .semibold))
                .tracking(0.1)
                .foregroundStyle(.tertiary)
        }
        .padding(.bottom, 10)
    }
}

/// Thin inset hairline between rows in the same section. Inset matches the
/// row's left padding so the line never touches the edge.
public struct SectionDivider: View {
    public init() {}
    public var body: some View {
        Rectangle()
            .fill(Color.primary.opacity(0.08))
            .frame(height: 0.5)
    }
}

/// Plain prose paragraph used *outside* row groups for footnotes or links.
/// Smaller, secondary, with a leading-aligned indent matching row content.
public struct SettingsFootnote: View {
    private let text: String

    public init(_ text: String) {
        self.text = text
    }

    public var body: some View {
        Text(text)
            .font(.system(size: 11.5, weight: .regular))
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }
}
