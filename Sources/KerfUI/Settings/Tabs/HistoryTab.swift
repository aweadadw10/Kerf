import AppKit
import SwiftUI
import KerfData

/// Settings tab that exposes the polish-history ledger.
///
/// Layout: master-detail. Left column is a chronological list (newest
/// first); right column shows the selected entry's full original /
/// polished text side-by-side plus copy / delete affordances. Empty-state
/// is its own view so we don't render a useless split when the user has
/// never polished anything.
public struct HistoryTab: View {
    @EnvironmentObject private var prefs: AppPreferences
    @State private var selectedID: UUID?
    @State private var confirmingClearAll: Bool = false

    public init() {}

    public var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            header

            if prefs.history.isEmpty {
                emptyState
            } else {
                splitLayout
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .frame(minHeight: 460)
        .onChange(of: prefs.history.map(\.id)) { ids in
            // If the previously-selected entry got deleted (or cleared),
            // pick the next-newest so the detail pane never shows stale
            // data referring to a missing id.
            if let sel = selectedID, !ids.contains(sel) {
                selectedID = ids.first
            } else if selectedID == nil {
                selectedID = ids.first
            }
        }
        .onAppear {
            selectedID = prefs.history.first?.id
        }
    }

    // MARK: - Header

    private var header: some View {
        HStack(spacing: 10) {
            Text(L10n.t("history.header.counts", prefs.history.count, HistoryStore.maxEntries))
                .font(.system(size: 12.5))
                .foregroundStyle(.secondary)
            Spacer()
            if !prefs.history.isEmpty {
                clearAllButton
            }
        }
    }

    private var clearAllButton: some View {
        Button {
            confirmingClearAll = true
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "trash")
                Text(L10n.t("history.clearAll"))
            }
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(KerfTokens.danger)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(KerfTokens.danger.opacity(0.10))
            )
        }
        .buttonStyle(.plain)
        .confirmationDialog(
            L10n.t("history.clearAll.confirm.title", prefs.history.count),
            isPresented: $confirmingClearAll,
            titleVisibility: .visible
        ) {
            Button(L10n.t("history.clearAll.confirm.action"), role: .destructive) { prefs.clearHistory() }
            Button(L10n.t("history.clearAll.confirm.cancel"), role: .cancel) {}
        } message: {
            Text(L10n.t("history.clearAll.confirm.note"))
        }
    }

    // MARK: - Empty state

    private var emptyState: some View {
        VStack(spacing: 12) {
            Image(systemName: "clock.arrow.circlepath")
                .font(.system(size: 36, weight: .light))
                .foregroundStyle(.tertiary)
            Text(L10n.t("history.empty.title"))
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(.secondary)
            Text(L10n.t("history.empty.subtitle"))
                .font(.system(size: 12))
                .foregroundStyle(.tertiary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 80)
    }

    // MARK: - Master-detail split

    private var splitLayout: some View {
        HStack(alignment: .top, spacing: 14) {
            list.frame(width: 260)
            detail.frame(maxWidth: .infinity, alignment: .top)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var list: some View {
        ScrollView {
            LazyVStack(spacing: 1) {
                ForEach(prefs.history) { entry in
                    HistoryRow(
                        entry: entry,
                        selected: entry.id == selectedID
                    ) {
                        selectedID = entry.id
                    }
                }
            }
        }
        .frame(maxHeight: 440)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color.primary.opacity(0.04))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
        )
    }

    @ViewBuilder
    private var detail: some View {
        if let entry = currentEntry {
            HistoryDetail(
                entry: entry,
                onDelete: { prefs.deleteHistoryEntry(id: entry.id) }
            )
            // Force a fresh view when selection changes — otherwise
            // SwiftUI reuses the same TextEditor instance and the scroll
            // position from the previous entry leaks across.
            .id(entry.id)
        } else {
            Color.clear.frame(maxHeight: 440)
        }
    }

    private var currentEntry: HistoryEntry? {
        guard let id = selectedID else { return prefs.history.first }
        return prefs.history.first(where: { $0.id == id })
    }
}

// MARK: - Row

private struct HistoryRow: View {
    let entry: HistoryEntry
    let selected: Bool
    let onTap: () -> Void
    @State private var hovered: Bool = false

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 6) {
                Text(entry.appDisplayName.isEmpty ? L10n.t("history.unknownApp") : entry.appDisplayName)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                Text("·")
                    .foregroundStyle(.tertiary)
                Text(entry.sceneName)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Spacer(minLength: 0)
                Text(Self.timeFormatter.string(from: entry.timestamp))
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(.tertiary)
            }
            Text(preview)
                .font(.system(size: 11.5))
                .foregroundStyle(.secondary.opacity(0.85))
                .lineLimit(2)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(
            Rectangle().fill(rowFill)
        )
        .contentShape(Rectangle())
        .onHover { hovered = $0 }
        .onTapGesture(perform: onTap)
        .animation(KerfTokens.curveHover, value: hovered)
        .animation(KerfTokens.curveHover, value: selected)
    }

    private var rowFill: Color {
        if selected { return KerfTokens.accent.opacity(0.18) }
        if hovered  { return Color.primary.opacity(0.05) }
        return .clear
    }

    private var preview: String {
        let raw = entry.originalText.trimmingCharacters(in: .whitespacesAndNewlines)
        if raw.count <= 100 { return raw }
        return String(raw.prefix(100)) + "…"
    }

    private static let timeFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "MM-dd HH:mm"
        return f
    }()
}

// MARK: - Detail

private struct HistoryDetail: View {
    let entry: HistoryEntry
    let onDelete: () -> Void

    @State private var copiedSide: Side? = nil

    enum Side { case original, polished }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            metaRow

            paneTitle(L10n.t("history.pane.original"), side: .original)
            textPane(entry.originalText)

            paneTitle(L10n.t("history.pane.polished"), side: .polished)
            textPane(entry.polishedText, accent: true)

            HStack {
                Spacer()
                Button(role: .destructive, action: onDelete) {
                    HStack(spacing: 4) {
                        Image(systemName: "trash")
                        Text(L10n.t("history.delete"))
                    }
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(KerfTokens.danger)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(KerfTokens.danger.opacity(0.10))
                    )
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var metaRow: some View {
        HStack(spacing: 10) {
            metaChip(systemImage: "app.badge",
                     text: entry.appDisplayName.isEmpty ? L10n.t("history.unknownApp") : entry.appDisplayName)
            metaChip(systemImage: "wand.and.stars", text: entry.sceneName)
            metaChip(systemImage: "clock", text: Self.fullFormatter.string(from: entry.timestamp))
            Spacer()
        }
    }

    private func metaChip(systemImage: String, text: String) -> some View {
        HStack(spacing: 4) {
            Image(systemName: systemImage)
                .font(.system(size: 10, weight: .medium))
            Text(text)
                .font(.system(size: 11, weight: .medium))
        }
        .foregroundStyle(.secondary)
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(
            Capsule().fill(Color.primary.opacity(0.06))
        )
    }

    private func paneTitle(_ label: String, side: Side) -> some View {
        HStack(spacing: 6) {
            Text(label)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.secondary)
                .textCase(.uppercase)
                .tracking(0.4)
            Spacer()
            Button {
                copy(side: side)
            } label: {
                HStack(spacing: 3) {
                    Image(systemName: copiedSide == side ? "checkmark" : "doc.on.doc")
                    Text(L10n.t(copiedSide == side ? "history.copied" : "history.copy"))
                }
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(copiedSide == side ? KerfTokens.accent : Color.secondary)
            }
            .buttonStyle(.plain)
        }
    }

    private func textPane(_ text: String, accent: Bool = false) -> some View {
        ScrollView {
            Text(text)
                .font(.system(size: 12.5, design: .default))
                .foregroundStyle(.primary)
                .lineSpacing(3)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(10)
                .textSelection(.enabled)
        }
        .frame(maxHeight: 140)
        .background(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(accent ? KerfTokens.accent.opacity(0.06) : Color.primary.opacity(0.04))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .strokeBorder(
                    accent ? KerfTokens.accent.opacity(0.20) : Color.primary.opacity(0.08),
                    lineWidth: 1
                )
        )
    }

    private func copy(side: Side) {
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(side == .original ? entry.originalText : entry.polishedText, forType: .string)
        withAnimation(KerfTokens.curveHover) { copiedSide = side }
        // Revert the "已复制" affordance after 1.5s so the row stops
        // hijacking user attention.
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
            if copiedSide == side {
                withAnimation(KerfTokens.curveHover) { copiedSide = nil }
            }
        }
    }

    private static let fullFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "yyyy-MM-dd HH:mm"
        return f
    }()
}
