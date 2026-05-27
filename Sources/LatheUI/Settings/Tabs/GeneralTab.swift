import SwiftUI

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
        SettingsSection(title: "默认提示词", systemImage: "text.bubble") {
            SettingsBlockRow(
                title: "System Prompt",
                subtitle: "未匹配到「应用规则」时使用。每个 App 的专属提示词在「应用规则」里维护。"
            ) {
                LatheTextArea(text: $prefs.defaultSystemPrompt, minHeight: 96)
            }
        }
    }

    // MARK: - Length limits

    private var limitsSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            SettingsSection(title: "字数限制", systemImage: "ruler") {
                SettingsRow(
                    title: "二次确认阈值",
                    subtitle: "超过此字数会弹窗让你确认，避免误浪费 token。"
                ) {
                    LatheStepper(value: $prefs.confirmTextLength, in: 100...10_000, step: 100)
                }
                SectionDivider()
                SettingsRow(
                    title: "硬上限",
                    subtitle: "超过此字数会直接拒绝润色请求。"
                ) {
                    LatheStepper(value: $prefs.maxTextLength, in: 200...20_000, step: 100)
                }
            }

            if prefs.confirmTextLength >= prefs.maxTextLength {
                HStack(spacing: 6) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 11))
                        .foregroundStyle(LatheTokens.warning)
                    Text("二次确认阈值 ≥ 硬上限，确认对话框不会被触发。")
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                }
                .padding(.top, 12)
            }
        }
    }

    // MARK: - Shortcuts tip

    private var shortcutsSection: some View {
        SettingsSection(title: "快捷操作", systemImage: "command") {
            SettingsRow(
                title: "撤销当前优化",
                subtitle: "流程进行中按 Esc 立刻取消，不会写入任何内容。"
            ) {
                LatheKeyChip("esc")
            }
        }
    }
}

/// Plain styled text area used by the default-prompt block row + per-app
/// rule editor. No `.roundedBorder` chrome.
public struct LatheTextArea: View {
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
                        focused ? LatheTokens.accent.opacity(0.5) : Color.primary.opacity(0.08),
                        lineWidth: focused ? 1 : 0.5
                    )
            )
            .focused($focused)
            .animation(LatheTokens.curveHover, value: focused)
    }
}
