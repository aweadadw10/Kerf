import SwiftUI
import KeyboardShortcuts
import KerfCore
import KerfData

public struct ShortcutsTab: View {
    public init() {}

    public var body: some View {
        VStack(alignment: .leading, spacing: 28) {
            SettingsSection(title: L10n.t("shortcuts.section.title"), systemImage: "keyboard") {
                KerfShortcutRow(
                    title: L10n.t("menu.shortcut.silentOptimize"),
                    subtitle: L10n.t("shortcuts.silent.subtitle"),
                    name: .silentOptimize
                )
                SectionDivider()
                KerfShortcutRow(
                    title: L10n.t("menu.shortcut.scenePanel"),
                    subtitle: L10n.t("shortcuts.scene.subtitle"),
                    name: .scenePanel
                )
                SectionDivider()
                KerfShortcutRow(
                    title: L10n.t("menu.shortcut.customInstruction"),
                    subtitle: L10n.t("shortcuts.custom.subtitle"),
                    name: .customInstruction
                )
            }

            VStack(alignment: .leading, spacing: 6) {
                SettingsFootnote(L10n.t("shortcuts.footnote.howto"))
                SettingsFootnote(L10n.t("shortcuts.footnote.tip"))
            }
        }
    }
}

/// A row that pairs a `KeyboardShortcuts.Recorder` with a "Reset" affordance
/// so users always have a way to re-bind an empty/cleared shortcut.
private struct KerfShortcutRow: View {
    let title: String
    let subtitle: String
    let name: KeyboardShortcuts.Name

    @State private var hasShortcut: Bool = false

    var body: some View {
        SettingsRow(title: title, subtitle: subtitle) {
            HStack(spacing: 8) {
                // Native recorder — Chinese placeholder when empty so users
                // see a clear "click to record" affordance.
                KeyboardShortcuts.Recorder(
                    L10n.t("shortcuts.recorder.placeholder"),
                    name: name,
                    onChange: { _ in refreshHasShortcut() }
                )
                .frame(width: 180)

                Button {
                    KeyboardShortcuts.reset(name)
                    refreshHasShortcut()
                } label: {
                    Image(systemName: "arrow.counterclockwise")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 26, height: 22)
                        .background(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(Color.primary.opacity(0.05))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .strokeBorder(Color.primary.opacity(0.10), lineWidth: 0.5)
                        )
                }
                .buttonStyle(.plain)
                .help(L10n.t("shortcuts.reset.help"))
            }
        }
        .onAppear { refreshHasShortcut() }
    }

    private func refreshHasShortcut() {
        hasShortcut = KeyboardShortcuts.getShortcut(for: name) != nil
    }
}
