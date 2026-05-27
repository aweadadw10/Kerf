import SwiftUI
import LatheCore

/// Three-step onboarding shown on first launch (or whenever AX permission is
/// missing). Step 1: explain Lathe. Step 2: ask for AX. Step 3: configure
/// the provider.
public struct PermissionOnboardingView: View {
    @State private var step: Int = 0

    public init() {}

    public var body: some View {
        VStack(spacing: 24) {
            switch step {
            case 0: welcome
            case 1: accessibility
            default: provider
            }
            HStack {
                if step > 0 {
                    Button("上一步") { step -= 1 }
                }
                Spacer()
                if step < 2 {
                    Button("下一步") { step += 1 }
                        .keyboardShortcut(.defaultAction)
                } else {
                    Button("完成") { NSApp.keyWindow?.close() }
                        .keyboardShortcut(.defaultAction)
                }
            }
        }
        .padding(32)
        .frame(width: 520, height: 360)
    }

    private var welcome: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("欢迎使用 Lathe").font(.largeTitle).bold()
            Text("在任意输入框按下快捷键，Lathe 会读取当前文本，按你选的场景润色，直接替换回原位置。")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var accessibility: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("授权 Accessibility").font(.title).bold()
            Text("Lathe 需要 macOS 的辅助功能权限来读取焦点输入框，并把润色结果送回。")
            Button("打开系统设置 → 隐私 → 辅助功能") {
                AccessibilityPermission.openSystemSettings()
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var provider: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("配置 AI 服务").font(.title).bold()
            Text("Lathe 兼容 OpenAI / DeepSeek / Ark / Ollama / LM Studio 等任何 OpenAI 兼容服务。在「偏好设置 → 模型」中填入 Base URL、Model 与 API Key。")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
