import SwiftUI
import LatheData

public struct ScenesTab: View {
    @EnvironmentObject private var prefs: AppPreferences
    @State private var editor: EditorTarget?

    public init() {}

    /// Sheet identity for the editor. `Identifiable` so we can drive
    /// `.sheet(item:)`. Each open of the sheet replaces this value;
    /// dismissal sets it to nil.
    private enum EditorTarget: Identifiable {
        case new(LatheData.Scene)
        case editing(id: UUID, draft: LatheData.Scene)

        var id: UUID {
            switch self {
            case .new(let s):           return s.id
            case .editing(let id, _):   return id
            }
        }

        var isNew: Bool {
            if case .new = self { return true }
            return false
        }

        var scene: LatheData.Scene {
            switch self {
            case .new(let s):           return s
            case .editing(_, let s):    return s
            }
        }
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 40) {
            defaultSection
            listSection
        }
        .sheet(item: $editor) { target in
            SceneEditorSheet(
                title: target.isNew ? "添加场景" : "编辑场景",
                initial: target.scene,
                onCancel: { editor = nil },
                onSave: { saved in
                    apply(target: target, saved: saved)
                    editor = nil
                }
            )
        }
    }

    // MARK: - Default scene picker

    private var defaultSection: some View {
        SettingsSection(title: "默认场景", systemImage: "star") {
            SettingsRow(
                title: "⌃⌥⇧K 触发时使用",
                subtitle: "静默优化用这个场景；用 ⌃⌥⇧J 时由你在面板里挑。"
            ) {
                Picker("", selection: $prefs.defaultSceneID) {
                    ForEach(prefs.scenes) { scene in
                        Text(scene.name).tag(Optional(scene.id))
                    }
                }
                .labelsHidden()
                .pickerStyle(.menu)
                .frame(minWidth: 160)
            }
        }
    }

    // MARK: - Scene list

    private var listSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 8) {
                Image(systemName: "list.bullet")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.tertiary)
                Text("场景列表")
                    .font(.system(size: 12, weight: .semibold))
                    .tracking(0.1)
                    .foregroundStyle(.tertiary)
                Spacer()
                pillButton(systemImage: "plus", label: "添加", primary: true) {
                    editor = .new(LatheData.Scene(name: "新场景", instruction: ""))
                }
                pillButton(systemImage: "arrow.counterclockwise", label: "恢复默认") {
                    prefs.scenes = LatheData.Scene.defaults
                    prefs.defaultSceneID = prefs.scenes.first?.id
                }
            }

            VStack(spacing: 0) {
                ForEach(prefs.scenes) { scene in
                    SceneRow(
                        scene: scene,
                        onEdit: {
                            editor = .editing(id: scene.id, draft: scene)
                        },
                        onDelete: {
                            deleteScene(id: scene.id)
                        }
                    )
                    if scene.id != prefs.scenes.last?.id {
                        SectionDivider()
                    }
                }
            }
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
                    .strokeBorder(primary ? LatheTokens.accent.opacity(0.30) : Color.primary.opacity(0.10), lineWidth: 0.5)
            )
        }
        .buttonStyle(.plain)
    }

    // MARK: - Mutations

    /// Delete is safe here because we use a value-typed `ForEach(prefs.scenes)`
    /// (no $binding) — SwiftUI doesn't hold a stale binding into a removed
    /// index. Earlier crash was caused by `ForEach($prefs.scenes)` keeping
    /// bindings live across deletion.
    private func deleteScene(id: UUID) {
        prefs.scenes.removeAll { $0.id == id }
        if prefs.defaultSceneID == id {
            prefs.defaultSceneID = prefs.scenes.first?.id
        }
    }

    private func apply(target: EditorTarget, saved: LatheData.Scene) {
        switch target {
        case .new:
            prefs.scenes.append(saved)
            if prefs.defaultSceneID == nil {
                prefs.defaultSceneID = saved.id
            }
        case .editing(let id, _):
            guard let index = prefs.scenes.firstIndex(where: { $0.id == id }) else { return }
            // Mutate fields in place — preserve the original id so any
            // existing references (defaultSceneID) stay valid.
            prefs.scenes[index].name = saved.name
            prefs.scenes[index].instruction = saved.instruction
            prefs.scenes[index].temperature = saved.temperature
        }
    }
}

// MARK: - Row

private struct SceneRow: View {
    let scene: LatheData.Scene
    let onEdit: () -> Void
    let onDelete: () -> Void

    @State private var hovered = false

    var body: some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 3) {
                Text(scene.name)
                    .font(.system(size: 14, weight: .medium))
                    .tracking(-0.05)
                    .foregroundStyle(.primary)
                if !scene.instruction.isEmpty {
                    Text(scene.instruction)
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
            }

            Spacer(minLength: 12)

            HStack(spacing: 6) {
                iconButton(systemImage: "pencil", help: "编辑场景", action: onEdit)
                iconButton(systemImage: "trash", help: "删除场景", action: onDelete)
            }
            .opacity(hovered ? 1 : 0.35)
            .animation(LatheTokens.curveHover, value: hovered)
        }
        .padding(.vertical, 14)
        .padding(.horizontal, 6)
        .contentShape(Rectangle())
        .onHover { hovered = $0 }
        .onTapGesture(count: 2, perform: onEdit)   // double-click row to edit
    }

    private func iconButton(systemImage: String, help: String, action: @escaping () -> Void) -> some View {
        IconHoverButton(systemImage: systemImage, help: help, action: action)
    }
}

/// Small × button in the modal title bar. Same chromeless treatment as the
/// row icons: invisible until hover.
private struct CloseButton: View {
    let action: () -> Void
    @State private var hovered = false

    var body: some View {
        Button(action: action) {
            Image(systemName: "xmark")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(hovered ? .primary : .tertiary)
                .frame(width: 24, height: 24)
                .background(
                    Circle().fill(hovered ? Color.primary.opacity(0.08) : .clear)
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovered = $0 }
        .animation(LatheTokens.curveHover, value: hovered)
        .keyboardShortcut(.escape, modifiers: [])
    }
}

/// Chromeless icon button that only reveals a subtle background tint when
/// the cursor is on it. Matches Linear/Things 3 row-action style — no
/// permanent "sticker" frame around every icon.
private struct IconHoverButton: View {
    let systemImage: String
    let help: String
    let action: () -> Void

    @State private var hovered = false

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 12, weight: .regular))
                .foregroundStyle(hovered ? .primary : .secondary)
                .frame(width: 24, height: 24)
                .background(
                    Circle().fill(hovered ? Color.primary.opacity(0.08) : .clear)
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(help)
        .onHover { hovered = $0 }
        .animation(LatheTokens.curveHover, value: hovered)
    }
}

// MARK: - Editor sheet

private struct SceneEditorSheet: View {
    @State private var draft: LatheData.Scene
    private let title: String
    private let onCancel: () -> Void
    private let onSave: (LatheData.Scene) -> Void

    init(
        title: String,
        initial: LatheData.Scene,
        onCancel: @escaping () -> Void,
        onSave: @escaping (LatheData.Scene) -> Void
    ) {
        self._draft = State(initialValue: initial)
        self.title = title
        self.onCancel = onCancel
        self.onSave = onSave
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            HStack {
                Text(title)
                    .font(.system(size: 17, weight: .semibold))
                    .tracking(-0.2)
                Spacer()
                CloseButton(action: onCancel)
            }

            VStack(alignment: .leading, spacing: 18) {
                labeledField("场景名称") {
                    LatheTextField("如：日常润色", text: $draft.name)
                }

                labeledField("指令") {
                    LatheTextArea(text: $draft.instruction, minHeight: 140)
                }

                Text("指令以 User 角色发给模型。比如「把以下文本翻译为地道的英文，保持原有的语气与场景」。")
                    .font(.system(size: 11))
                    .foregroundStyle(.tertiary)
            }

            Divider().opacity(0.5)

            HStack(spacing: 10) {
                Spacer()
                cancelButton
                saveButton
            }
        }
        .padding(24)
        .frame(width: 460)
    }

    private var canSave: Bool {
        !draft.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var cancelButton: some View {
        Button(action: onCancel) {
            Text("取消")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 18)
                .padding(.vertical, 8)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .keyboardShortcut(.escape, modifiers: [])
    }

    /// Dark commit button matching the Lathe pill aesthetic — black surface
    /// with white text, subtle hairline + accent-tinted shadow when enabled.
    /// "Save" is a commit action; the seriousness of solid black reads more
    /// premium than a candy-accent CTA.
    private var saveButton: some View {
        Button(action: { onSave(draft) }) {
            Text("保存")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.white)
                .padding(.horizontal, 20)
                .padding(.vertical, 8)
                .background(
                    Capsule(style: .continuous)
                        .fill(canSave ? Color(red: 0.07, green: 0.07, blue: 0.08) : Color(white: 0.55))
                )
                .overlay(
                    Capsule(style: .continuous)
                        .strokeBorder(Color.white.opacity(canSave ? 0.10 : 0), lineWidth: 0.5)
                )
        }
        .buttonStyle(.plain)
        .disabled(!canSave)
        .keyboardShortcut(.return, modifiers: .command)
    }

    private func labeledField<C: View>(_ title: String, @ViewBuilder content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.secondary)
            content()
        }
    }
}
