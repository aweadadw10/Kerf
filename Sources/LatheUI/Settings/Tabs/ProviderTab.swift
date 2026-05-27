import SwiftUI
import LatheData
import LatheServices

public struct ProviderTab: View {
    @EnvironmentObject private var prefs: AppPreferences
    @State private var testResult: TestResult?
    @State private var testing: Bool = false

    private enum TestResult: Equatable {
        case success(String)
        case failure(String)
    }

    public init() {}

    public var body: some View {
        VStack(alignment: .leading, spacing: 40) {
            apiSection
            testSection
            tipsSection
        }
    }

    // MARK: - API config

    /// Fixed control column width — every input/control in this tab is
    /// constrained to this so left edges line up perfectly.
    private static let controlColumn: CGFloat = 320

    private var apiSection: some View {
        SettingsSection(title: "OpenAI 兼容服务", systemImage: "cloud") {
            SettingsRow(title: "显示名称") {
                LatheTextField("OpenAI", text: $prefs.provider.displayName)
                    .frame(width: Self.controlColumn)
            }
            SectionDivider()
            SettingsRow(
                title: "Base URL",
                subtitle: "支持任何兼容 /chat/completions 的端点。"
            ) {
                LatheTextField("https://api.openai.com/v1",
                               text: $prefs.provider.baseURL,
                               monospaced: true)
                    .frame(width: Self.controlColumn)
            }
            SectionDivider()
            SettingsRow(title: "Model") {
                LatheTextField("gpt-4o-mini",
                               text: $prefs.provider.model,
                               monospaced: true)
                    .frame(width: Self.controlColumn)
            }
            SectionDivider()
            SettingsRow(
                title: "API Key",
                subtitle: "保存在系统 Keychain；不会写入磁盘明文。"
            ) {
                LatheSecureField("sk-…", text: $prefs.apiKey)
                    .frame(width: Self.controlColumn)
            }
            SectionDivider()
            SettingsRow(
                title: "Temperature",
                subtitle: "0 = 最稳定，1 = 最有创造性。润色场景建议 0.2 – 0.5。"
            ) {
                HStack(spacing: 14) {
                    Slider(value: $prefs.provider.temperature, in: 0...1, step: 0.05)
                        .tint(LatheTokens.accent)
                    Text(String(format: "%.2f", prefs.provider.temperature))
                        .font(.system(size: 12, weight: .medium, design: .monospaced))
                        .monospacedDigit()
                        .frame(width: 44, alignment: .trailing)
                        .foregroundStyle(.secondary)
                }
                .frame(width: Self.controlColumn)
            }
        }
    }

    // MARK: - Test connection

    private var testSection: some View {
        SettingsSection(title: "连接测试", systemImage: "antenna.radiowaves.left.and.right") {
            SettingsRow(
                title: "Ping",
                subtitle: "发一条 \"ping\" 验证 Base URL + Key + Model 是否可用。"
            ) {
                HStack(spacing: 12) {
                    testResultBadge
                    Spacer()
                    pillButton(systemImage: testing ? "ellipsis" : "antenna.radiowaves.left.and.right",
                               label: testing ? "测试中…" : "测试连接",
                               disabled: testing || prefs.apiKey.isEmpty) {
                        Task { await runTest() }
                    }
                }
                .frame(width: Self.controlColumn)
            }
        }
    }

    private func pillButton(systemImage: String, label: String, disabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: systemImage)
                    .font(.system(size: 10.5, weight: .semibold))
                Text(label)
                    .font(.system(size: 12, weight: .medium))
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .foregroundStyle(LatheTokens.accent)
            .background(
                Capsule(style: .continuous)
                    .fill(LatheTokens.accent.opacity(0.14))
            )
            .overlay(
                Capsule(style: .continuous)
                    .strokeBorder(LatheTokens.accent.opacity(0.30), lineWidth: 0.5)
            )
            .opacity(disabled ? 0.4 : 1)
        }
        .buttonStyle(.plain)
        .disabled(disabled)
    }

    @ViewBuilder
    private var testResultBadge: some View {
        if let result = testResult {
            switch result {
            case .success(let msg):
                HStack(spacing: 5) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 11))
                    Text(msg)
                        .font(.system(size: 11.5))
                        .lineLimit(1)
                }
                .foregroundStyle(LatheTokens.accent)
            case .failure(let msg):
                HStack(spacing: 5) {
                    Image(systemName: "xmark.octagon.fill")
                        .font(.system(size: 11))
                    Text(msg)
                        .font(.system(size: 11.5))
                        .lineLimit(1)
                }
                .foregroundStyle(LatheTokens.danger)
            }
        }
    }

    // MARK: - Tips

    private var tipsSection: some View {
        SettingsSection(title: "提示", systemImage: "lightbulb") {
            VStack(alignment: .leading, spacing: 6) {
                SettingsFootnote("常见 Base URL：")
                SettingsFootnote("• OpenAI：https://api.openai.com/v1")
                SettingsFootnote("• DeepSeek：https://api.deepseek.com/v1")
                SettingsFootnote("• 本地 Ollama：http://localhost:11434/v1")
                SettingsFootnote("环境变量 LATHE_* 仍可作为开发覆盖，优先级高于此处。")
            }
            .padding(.vertical, 6)
        }
    }

    // MARK: - Logic

    @MainActor
    private func runTest() async {
        testing = true
        defer { testing = false }
        testResult = nil

        let snapshotKey = prefs.apiKey
        let client = OpenAICompatibleClient(
            config: prefs.provider,
            apiKeyProvider: { @Sendable in snapshotKey }
        )

        do {
            let reply = try await client.complete(
                messages: [
                    LLMMessage(role: .system, content: "Respond with exactly: pong"),
                    LLMMessage(role: .user, content: "ping"),
                ],
                temperature: 0
            )
            testResult = .success("OK · \(reply.prefix(20))")
        } catch LLMError.unauthorized {
            testResult = .failure("401/403 — Key 或 URL 不对")
        } catch LLMError.rateLimited {
            testResult = .failure("429 — 限流")
        } catch LLMError.timeout {
            testResult = .failure("请求超时")
        } catch {
            testResult = .failure(error.localizedDescription)
        }
    }
}
