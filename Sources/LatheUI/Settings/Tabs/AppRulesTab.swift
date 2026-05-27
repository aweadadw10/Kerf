import SwiftUI
import AppKit
import UniformTypeIdentifiers
import LatheCore
import LatheData

public struct AppRulesTab: View {
    @EnvironmentObject private var prefs: AppPreferences
    @State private var selection: AppRule.ID?

    public init() {}

    public var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            toolbar

            HStack(alignment: .top, spacing: 28) {
                ruleList
                    .frame(width: 240, alignment: .topLeading)

                Divider()
                    .frame(width: 0.5)

                editor
                    .frame(maxWidth: .infinity, alignment: .topLeading)
            }
            .frame(maxWidth: .infinity, minHeight: 360, alignment: .topLeading)

            SettingsFootnote("命中规则后，对应 App 里触发 ⌃⌥⇧K 会用规则里的 System Prompt 替代默认提示词。")
        }
    }

    // MARK: - Toolbar

    private var toolbar: some View {
        HStack(spacing: 10) {
            pillButton(systemImage: "plus", label: "添加 App", primary: true) {
                presentAppPicker()
            }
            pillButton(systemImage: "minus", label: "删除") {
                deleteSelected()
            }
            .opacity(selection == nil ? 0.4 : 1)
            .disabled(selection == nil)

            Spacer()

            Text("\(prefs.appRules.count) 条")
                .font(.system(size: 11, weight: .medium, design: .monospaced))
                .foregroundStyle(.tertiary)
        }
    }

    private func pillButton(systemImage: String, label: String, primary: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: systemImage)
                    .font(.system(size: 10.5, weight: .semibold))
                Text(label)
                    .font(.system(size: 12, weight: .medium))
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .foregroundStyle(primary ? LatheTokens.accent : Color.primary.opacity(0.75))
            .background(
                Capsule(style: .continuous)
                    .fill(primary ? LatheTokens.accent.opacity(0.14) : Color.primary.opacity(0.05))
            )
            .overlay(
                Capsule(style: .continuous)
                    .strokeBorder(
                        primary ? LatheTokens.accent.opacity(0.30) : Color.primary.opacity(0.10),
                        lineWidth: 0.5
                    )
            )
        }
        .buttonStyle(.plain)
    }

    // MARK: - List

    private var ruleList: some View {
        VStack(alignment: .leading, spacing: 0) {
            if prefs.appRules.isEmpty {
                Text("还没有规则")
                    .font(.system(size: 12))
                    .foregroundStyle(.tertiary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 36)
            } else {
                ForEach(prefs.appRules) { rule in
                    AppRuleRow(rule: rule, selected: selection == rule.id) {
                        selection = rule.id
                    }
                    if rule.id != prefs.appRules.last?.id {
                        SectionDivider()
                    }
                }
            }
        }
    }

    // MARK: - Editor

    @ViewBuilder
    private var editor: some View {
        if let id = selection,
           let index = prefs.appRules.firstIndex(where: { $0.id == id }) {
            AppRuleEditor(rule: $prefs.appRules[index])
        } else {
            VStack(spacing: 12) {
                Image(systemName: "app.dashed")
                    .font(.system(size: 30, weight: .light))
                    .foregroundStyle(.quaternary)
                Text("从左侧选一条规则，或新建。")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(.vertical, 60)
        }
    }

    // MARK: - Mutators

    /// Show the standard macOS open panel scoped to .app bundles. Defaults to
    /// /Applications so users land where they expect. We extract the bundle
    /// identifier + display name from the chosen .app; if it doesn't have a
    /// bundle identifier (rare — non-standard apps), we fall back to the
    /// file name without extension so the rule is still usable.
    private func presentAppPicker() {
        let panel = NSOpenPanel()
        panel.title = "选择要添加规则的 App"
        panel.message = "选一个 .app，Lathe 在该 App 里触发 ⌃⌥⇧K 时会使用此规则的 System Prompt。"
        panel.prompt = "选择"
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.allowedContentTypes = [.application]
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.treatsFilePackagesAsDirectories = false

        NSApp.activate(ignoringOtherApps: true)

        guard panel.runModal() == .OK, let url = panel.url else { return }
        addRule(forAppAt: url)
    }

    private func addRule(forAppAt url: URL) {
        let bundle = Bundle(url: url)
        let bundleID = bundle?.bundleIdentifier
            ?? url.deletingPathExtension().lastPathComponent
        let displayName = (bundle?.localizedInfoDictionary?["CFBundleDisplayName"] as? String)
            ?? (bundle?.infoDictionary?["CFBundleDisplayName"] as? String)
            ?? FileManager.default.displayName(atPath: url.path)

        if let existing = prefs.appRules.first(where: { $0.bundleID == bundleID }) {
            selection = existing.id
            return
        }
        let rule = AppRule(
            bundleID: bundleID,
            displayName: displayName,
            systemPrompt: AppPreferences.defaultSystemPromptFallback
        )
        prefs.appRules.append(rule)
        selection = rule.id
    }

    private func deleteSelected() {
        guard let id = selection else { return }
        prefs.appRules.removeAll { $0.id == id }
        selection = nil
    }
}

// MARK: - Row

private struct AppRuleRow: View {
    let rule: AppRule
    let selected: Bool
    let action: () -> Void

    @State private var hovered = false

    var body: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(rule.displayName)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(.primary)
                    if !rule.enabled {
                        Text("已禁用")
                            .font(.system(size: 9, weight: .medium))
                            .foregroundStyle(.tertiary)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(Capsule().fill(Color.primary.opacity(0.07)))
                    }
                }
                Text(rule.bundleID)
                    .font(.system(size: 10.5, weight: .regular, design: .monospaced))
                    .foregroundStyle(.tertiary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            Spacer(minLength: 0)
            if selected {
                Image(systemName: "chevron.right")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(LatheTokens.accent)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 11)
        .background(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(rowFill)
        )
        .contentShape(Rectangle())
        .onHover { hovered = $0 }
        .onTapGesture(perform: action)
        .animation(LatheTokens.curveHover, value: selected)
        .animation(LatheTokens.curveHover, value: hovered)
    }

    private var rowFill: Color {
        if selected { return LatheTokens.accent.opacity(0.14) }
        if hovered  { return Color.primary.opacity(0.04) }
        return .clear
    }
}

// MARK: - Editor

private struct AppRuleEditor: View {
    @Binding var rule: AppRule

    var body: some View {
        VStack(alignment: .leading, spacing: 28) {
            metadata
            promptBlock
            placeholderBlock
        }
    }

    private var metadata: some View {
        VStack(alignment: .leading, spacing: 16) {
            labeledField("App 名称") {
                LatheTextField(text: $rule.displayName)
            }
            labeledField("Bundle ID") {
                LatheTextField(text: $rule.bundleID, monospaced: true)
            }
            HStack(spacing: 10) {
                Toggle(isOn: $rule.enabled) {
                    Text("启用此规则")
                        .font(.system(size: 13, weight: .medium))
                }
                .toggleStyle(.switch)
                .tint(LatheTokens.accent)
                Spacer()
            }
        }
    }

    private var promptBlock: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("System Prompt")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.secondary)
            LatheTextArea(text: $rule.systemPrompt, minHeight: 160)
            Text("⌃⌥⇧K 在此 App 触发时，这段会作为 System 角色发给模型。Scene 的指令以 User 角色追加。")
                .font(.system(size: 11, weight: .regular))
                .foregroundStyle(.tertiary)
        }
    }

    private var placeholderBlock: some View {
        PlaceholderEditor(placeholders: $rule.emptyPlaceholders)
    }

    private func labeledField<C: View>(_ title: String, @ViewBuilder content: () -> C) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 14) {
            Text(title)
                .font(.system(size: 12.5, weight: .medium))
                .frame(width: 76, alignment: .trailing)
                .foregroundStyle(.secondary)
            content()
        }
    }
}

// MARK: - Placeholder editor

/// Inline editor for the per-app "treat-this-AX-value-as-empty" list.
/// Used in the right pane of `AppRulesTab` to let users register
/// app-specific placeholder strings (Claude desktop's
/// `"Type / for commands"` is the prototype). Hardcoded built-ins in
/// `SensitiveApps.builtInPlaceholders` still apply on top.
private struct PlaceholderEditor: View {
    @Binding var placeholders: [String]
    @State private var draft: String = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Text("占位文字")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.secondary)
                Text("(Placeholder)")
                    .font(.system(size: 11, weight: .regular, design: .monospaced))
                    .foregroundStyle(.tertiary)
            }

            Text("Lathe 在这个 App 里如果读到下列字符串，会当作「空字段」处理，跳过润色。例如 Claude 桌面的 Type / for commands。")
                .font(.system(size: 11, weight: .regular))
                .foregroundStyle(.tertiary)
                .fixedSize(horizontal: false, vertical: true)

            // Existing entries
            if !placeholders.isEmpty {
                VStack(spacing: 0) {
                    ForEach(Array(placeholders.enumerated()), id: \.offset) { offset, value in
                        PlaceholderRow(value: value) {
                            placeholders.remove(at: offset)
                        }
                        if offset != placeholders.count - 1 {
                            SectionDivider()
                        }
                    }
                }
            }

            // Add new
            HStack(spacing: 8) {
                LatheTextField("输入要忽略的字符串…", text: $draft, monospaced: true)
                Button(action: commit) {
                    Image(systemName: "plus")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(canAdd ? AnyShapeStyle(LatheTokens.accent) : AnyShapeStyle(HierarchicalShapeStyle.tertiary))
                        .frame(width: 28, height: 26)
                        .background(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(canAdd ? LatheTokens.accent.opacity(0.14) : Color.primary.opacity(0.04))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .strokeBorder(canAdd ? LatheTokens.accent.opacity(0.30) : Color.primary.opacity(0.08), lineWidth: 0.5)
                        )
                }
                .buttonStyle(.plain)
                .disabled(!canAdd)
                .keyboardShortcut(.return, modifiers: [])
            }
        }
    }

    private var canAdd: Bool {
        let trimmed = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        return !trimmed.isEmpty && !placeholders.contains(trimmed)
    }

    private func commit() {
        let trimmed = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !placeholders.contains(trimmed) else { return }
        placeholders.append(trimmed)
        draft = ""
    }
}

private struct PlaceholderRow: View {
    let value: String
    let onDelete: () -> Void

    @State private var hovered = false

    var body: some View {
        HStack(spacing: 8) {
            Text(value)
                .font(.system(size: 12, design: .monospaced))
                .foregroundStyle(.primary)
                .lineLimit(1)
                .truncationMode(.tail)
            Spacer(minLength: 8)
            Button(action: onDelete) {
                Image(systemName: "xmark")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(hovered ? .primary : .tertiary)
                    .frame(width: 22, height: 22)
                    .background(
                        Circle().fill(hovered ? Color.primary.opacity(0.08) : .clear)
                    )
            }
            .buttonStyle(.plain)
            .onHover { hovered = $0 }
            .animation(LatheTokens.curveHover, value: hovered)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
    }
}
