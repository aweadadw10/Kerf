import SwiftUI
import KeyboardShortcuts
import LatheCore

public struct ShortcutsTab: View {
    public init() {}

    public var body: some View {
        VStack(alignment: .leading, spacing: 28) {
            SettingsSection(title: "全局快捷键", systemImage: "keyboard") {
                LatheShortcutRow(
                    title: "静默优化",
                    subtitle: "读取当前输入框，用默认场景润色后写回。",
                    name: .silentOptimize
                )
                SectionDivider()
                LatheShortcutRow(
                    title: "场景面板",
                    subtitle: "弹出场景选择器，挑一个场景后再润色。",
                    name: .scenePanel
                )
            }

            VStack(alignment: .leading, spacing: 6) {
                SettingsFootnote("点击右侧框开始录制；录制时按 Esc 取消；按 Delete 清空已有绑定后再点一次即可重新录。")
                SettingsFootnote("快捷键修改即刻生效，无需重启。建议使用 ⌃⌥⇧ 三键组合避免与系统 / App 内快捷键冲突。")
            }
        }
    }
}

/// A row that pairs a `KeyboardShortcuts.Recorder` with a "Reset" affordance
/// so users always have a way to re-bind an empty/cleared shortcut.
private struct LatheShortcutRow: View {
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
                    "点击录制",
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
                .help("恢复为默认快捷键")
            }
        }
        .onAppear { refreshHasShortcut() }
    }

    private func refreshHasShortcut() {
        hasShortcut = KeyboardShortcuts.getShortcut(for: name) != nil
    }
}
