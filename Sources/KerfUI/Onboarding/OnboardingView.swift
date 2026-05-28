import AppKit
import Combine
import SwiftUI
import KerfCore
import KerfData
import KerfServices

/// First-launch wizard. Three steps:
///   1. Welcome — brand mark + value proposition, primary "开始" CTA.
///   2. Accessibility — live AX status indicator + open-System-Settings
///      affordance + "授权后请重启 Kerf" explainer. Continues whether or not
///      AX is granted (some users will configure it later — we don't gate).
///   3. Provider — Base URL / Model / API Key fields bound to AppPreferences,
///      "测试连接" + "完成" buttons. Completing flips `hasOnboarded = true`
///      so this never reappears.
///
/// Lives in a plain `NSWindow` owned by `OnboardingWindowController`, same
/// pattern as Settings (SwiftUI `WindowGroup` / `Settings` scenes don't
/// integrate cleanly with `.accessory` activation policy).
public struct OnboardingView: View {
    @EnvironmentObject private var prefs: AppPreferences
    @State private var step: Int = 0
    @State private var axGranted: Bool = AccessibilityPermission.current() == .granted
    @State private var connectionStatus: ConnectionStatus = .idle

    /// Closure invoked when the wizard finishes (either via the "完成" button
    /// or when the user closes the window after reaching step 3). The
    /// controller wires this to set `hasOnboarded = true` and dismiss.
    var onFinish: () -> Void

    /// Re-probes AX every 1.5s so the indicator updates without the user
    /// having to click back into the window. Lightweight — just calls
    /// `AXIsProcessTrusted()` which is a near-zero-cost lookup.
    private let axPoll = Timer.publish(every: 1.5, on: .main, in: .common).autoconnect()

    public init(onFinish: @escaping () -> Void) {
        self.onFinish = onFinish
    }

    public var body: some View {
        VStack(spacing: 0) {
            content
                .padding(.horizontal, 40)
                .padding(.top, 36)
                .padding(.bottom, 24)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            footer
        }
        .frame(width: 560, height: 460)
        .background(Color(nsColor: .windowBackgroundColor))
        .onReceive(axPoll) { _ in
            axGranted = AccessibilityPermission.current() == .granted
        }
    }

    // MARK: - Content per step

    @ViewBuilder
    private var content: some View {
        switch step {
        case 0: welcomeStep
        case 1: accessibilityStep
        default: providerStep
        }
    }

    private var welcomeStep: some View {
        VStack(alignment: .leading, spacing: 22) {
            KerfBrandMark(size: 56)

            VStack(alignment: .leading, spacing: 8) {
                Text("欢迎使用 Kerf")
                    .font(.system(size: 28, weight: .bold))
                    .tracking(-0.4)
                Text("macOS 原生 AI 文本润色工具")
                    .font(.system(size: 14, weight: .regular))
                    .foregroundStyle(.secondary)
            }

            Text("在任意输入框打完字，按下全局快捷键，Kerf 会读取当前文本，按你选的场景润色，再一次性替换回原位置。完全本地控制，支持任意 OpenAI 兼容服务。")
                .font(.system(size: 13.5))
                .foregroundStyle(.primary.opacity(0.85))
                .lineSpacing(4)
                .fixedSize(horizontal: false, vertical: true)

            VStack(alignment: .leading, spacing: 10) {
                bulletRow(icon: "command", text: "默认快捷键 ⌃⌥⇧K 静默润色 · ⌃⌥⇧J 选场景")
                bulletRow(icon: "lock.shield", text: "API Key 走 Keychain，永不写盘")
                bulletRow(icon: "menubar.rectangle", text: "纯菜单栏应用，不占 Dock")
            }
            .padding(.top, 4)

            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var accessibilityStep: some View {
        VStack(alignment: .leading, spacing: 22) {
            stepHeader(
                title: "授权辅助功能",
                subtitle: "Kerf 需要读取焦点输入框、并把润色结果发送回去。"
            )

            // Live status pill — switches between "未授权" and "已授权" as
            // the user toggles the OS pane in another space.
            HStack(spacing: 10) {
                Image(systemName: axGranted ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                    .foregroundStyle(axGranted ? KerfTokens.accent : KerfTokens.warning)
                    .font(.system(size: 18, weight: .semibold))
                Text(axGranted ? "已授权 — 可以继续下一步" : "尚未授权 — 请打开系统设置")
                    .font(.system(size: 13.5, weight: .medium))
                    .foregroundStyle(.primary)
                Spacer()
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color.primary.opacity(0.05))
            )

            VStack(alignment: .leading, spacing: 8) {
                Text("怎么做")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .textCase(.uppercase)
                    .tracking(0.4)
                stepNumber(1, "点击下方按钮，跳转到「系统设置 → 隐私与安全性 → 辅助功能」")
                stepNumber(2, "在列表里找到 Kerf，把右侧开关打开")
                stepNumber(3, "**完全退出 Kerf 再重新打开**（辅助功能权限不对运行中的进程生效）")
            }

            Button {
                AccessibilityPermission.openSystemSettings()
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "gear")
                    Text("打开系统设置")
                }
                .font(.system(size: 13, weight: .medium))
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(Color.primary.opacity(0.08))
                )
            }
            .buttonStyle(.plain)

            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var providerStep: some View {
        VStack(alignment: .leading, spacing: 18) {
            stepHeader(
                title: "配置 AI 服务",
                subtitle: "Kerf 兼容任意 OpenAI 协议端点（OpenAI / DeepSeek / Ark / Ollama 等）。"
            )

            VStack(alignment: .leading, spacing: 12) {
                providerField("Base URL", binding: $prefs.provider.baseURL, placeholder: "https://api.openai.com/v1")
                providerField("Model", binding: $prefs.provider.model, placeholder: "gpt-4o-mini")
                providerField("API Key", binding: $prefs.apiKey, placeholder: "sk-...", secure: true)
            }

            // Connection status indicator — purely informational. We don't
            // gate "完成" on a successful test because some users (Ollama
            // local) won't have the server running yet at onboarding time.
            connectionRow

            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - Atoms

    private func bulletRow(icon: String, text: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(KerfTokens.accent)
                .frame(width: 18)
            Text(text)
                .font(.system(size: 13))
                .foregroundStyle(.primary.opacity(0.85))
        }
    }

    private func stepHeader(title: String, subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.system(size: 22, weight: .semibold))
                .tracking(-0.3)
            Text(subtitle)
                .font(.system(size: 13))
                .foregroundStyle(.secondary)
                .lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func stepNumber(_ n: Int, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Text("\(n)")
                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                .foregroundStyle(.secondary)
                .frame(width: 20, height: 20)
                .background(
                    Circle().fill(Color.primary.opacity(0.07))
                )
            Text(.init(text))
                .font(.system(size: 13))
                .foregroundStyle(.primary.opacity(0.88))
                .lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func providerField(_ label: String, binding: Binding<String>, placeholder: String, secure: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.secondary)
                .textCase(.uppercase)
                .tracking(0.4)
            Group {
                if secure {
                    SecureField(placeholder, text: binding)
                } else {
                    TextField(placeholder, text: binding)
                }
            }
            .textFieldStyle(.plain)
            .font(.system(size: 13, design: secure ? .monospaced : .default))
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(Color.primary.opacity(0.05))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
            )
        }
    }

    private var connectionRow: some View {
        HStack(spacing: 10) {
            switch connectionStatus {
            case .idle:
                Color.clear.frame(height: 1)
            case .testing:
                ProgressView().scaleEffect(0.6).frame(width: 16, height: 16)
                Text("正在测试连接…").font(.system(size: 12)).foregroundStyle(.secondary)
            case .ok:
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(KerfTokens.accent)
                    .font(.system(size: 14))
                Text("连接成功").font(.system(size: 12)).foregroundStyle(KerfTokens.accent)
            case .fail(let reason):
                Image(systemName: "xmark.circle.fill")
                    .foregroundStyle(KerfTokens.danger)
                    .font(.system(size: 14))
                Text(reason).font(.system(size: 12)).foregroundStyle(KerfTokens.danger)
                    .lineLimit(2)
            }
            Spacer()
            Button("测试连接") {
                testConnection()
            }
            .buttonStyle(.plain)
            .font(.system(size: 12, weight: .medium))
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(Color.primary.opacity(0.07))
            )
            .disabled({
                if case .testing = connectionStatus { return true } else { return false }
            }())
        }
        .frame(height: 24)
    }

    // MARK: - Footer (step indicator + nav buttons)

    private var footer: some View {
        HStack(spacing: 14) {
            // Progress dots — current step in accent, others muted.
            HStack(spacing: 6) {
                ForEach(0..<3, id: \.self) { i in
                    Circle()
                        .fill(i == step ? KerfTokens.accent : Color.primary.opacity(0.18))
                        .frame(width: 6, height: 6)
                }
            }

            Spacer()

            if step > 0 {
                Button("上一步") {
                    step -= 1
                }
                .buttonStyle(.plain)
                .font(.system(size: 13))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
            }

            primaryButton
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 16)
        .background(
            Rectangle().fill(Color.primary.opacity(0.04))
                .overlay(Rectangle().fill(Color.primary.opacity(0.08)).frame(height: 1), alignment: .top)
        )
    }

    private var primaryButton: some View {
        Button {
            advance()
        } label: {
            Text(primaryLabel)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.black)
                .padding(.horizontal, 18)
                .padding(.vertical, 8)
                .background(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(KerfTokens.accent)
                )
        }
        .buttonStyle(.plain)
        .keyboardShortcut(.defaultAction)
    }

    private var primaryLabel: String {
        switch step {
        case 0: return "开始 →"
        case 1: return axGranted ? "继续 →" : "我知道了，继续"
        default: return "完成"
        }
    }

    private func advance() {
        if step < 2 {
            step += 1
        } else {
            onFinish()
        }
    }

    // MARK: - Connection test

    private func testConnection() {
        connectionStatus = .testing
        let config = prefs.makeCoordinatorConfiguration()
        let provider = config.provider

        Task { @MainActor in
            do {
                _ = try await provider.complete(
                    messages: [.init(role: .user, content: "ping")],
                    temperature: 0.0
                )
                connectionStatus = .ok
            } catch let err as LLMError {
                connectionStatus = .fail(reason: friendlyError(err))
            } catch {
                connectionStatus = .fail(reason: "连接失败：\(error.localizedDescription)")
            }
        }
    }

    private func friendlyError(_ err: LLMError) -> String {
        switch err {
        case .unauthorized:        return "API Key 无效（401 / 403）"
        case .rateLimited:         return "限流（429），请稍后再试"
        case .timeout:             return "请求超时"
        case .badResponse(let m):  return "响应格式异常：\(m)"
        case .network(let m):      return "网络错误：\(m)"
        case .decoding(let m):     return "响应解码失败：\(m)"
        case .cancelled:           return "已取消"
        }
    }

    enum ConnectionStatus: Equatable {
        case idle
        case testing
        case ok
        case fail(reason: String)
    }
}
