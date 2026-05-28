import SwiftUI
import KerfData

public struct GeneralTab: View {
    @EnvironmentObject private var prefs: AppPreferences

    public init() {}

    public var body: some View {
        VStack(alignment: .leading, spacing: 40) {
            promptSection
            limitsSection
            shortcutsSection
        }
    }

    // MARK: - Default prompt

    private var promptSection: some View {
        SettingsSection(title: L10n.t("general.section.defaultPrompt"), systemImage: "text.bubble") {
            SettingsBlockRow(
                title: "System Prompt",
                subtitle: L10n.t("general.prompt.subtitle")
            ) {
                KerfTextArea(text: $prefs.defaultSystemPrompt, minHeight: 96)
            }
        }
    }

    // MARK: - Length limits

    private var limitsSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            SettingsSection(title: L10n.t("general.section.lengthLimits"), systemImage: "ruler") {
                SettingsRow(
                    title: L10n.t("general.confirm.title"),
                    subtitle: L10n.t("general.confirm.subtitle")
                ) {
                    KerfStepper(value: $prefs.confirmTextLength, in: 100...10_000, step: 100)
                }
                SectionDivider()
                SettingsRow(
                    title: L10n.t("general.maxlen.title"),
                    subtitle: L10n.t("general.maxlen.subtitle")
                ) {
                    KerfStepper(value: $prefs.maxTextLength, in: 200...20_000, step: 100)
                }
            }

            if prefs.confirmTextLength >= prefs.maxTextLength {
                HStack(spacing: 6) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 11))
                        .foregroundStyle(KerfTokens.warning)
                    Text(L10n.t("general.limits.warning"))
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                }
                .padding(.top, 12)
            }
        }
    }

    // MARK: - Shortcuts tip

    private var shortcutsSection: some View {
        SettingsSection(title: L10n.t("general.section.shortcuts"), systemImage: "command") {
            SettingsRow(
                title: L10n.t("general.esc.title"),
                subtitle: L10n.t("general.esc.subtitle")
            ) {
                KerfKeyChip("esc")
            }
        }
    }
}

/// Plain styled text area used by the default-prompt block row + per-app
/// rule editor. No `.roundedBorder` chrome.
public struct KerfTextArea: View {
    @Binding private var text: String
    private let minHeight: CGFloat
    @FocusState private var focused: Bool

    public init(text: Binding<String>, minHeight: CGFloat = 96) {
        self._text = text
        self.minHeight = minHeight
    }

    public var body: some View {
        TextEditor(text: $text)
            .font(.system(size: 12.5, design: .monospaced))
            .scrollContentBackground(.hidden)
            .padding(10)
            .frame(minHeight: minHeight)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color.primary.opacity(focused ? 0.05 : 0.035))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(
                        focused ? KerfTokens.accent.opacity(0.5) : Color.primary.opacity(0.08),
                        lineWidth: focused ? 1 : 0.5
                    )
            )
            .focused($focused)
            .animation(KerfTokens.curveHover, value: focused)
    }
}
