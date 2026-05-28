import SwiftUI
import KerfData
import KerfServices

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
        SettingsSection(title: L10n.t("provider.section.title"), systemImage: "cloud") {
            SettingsRow(title: L10n.t("provider.displayName")) {
                KerfTextField("OpenAI", text: $prefs.provider.displayName)
                    .frame(width: Self.controlColumn)
            }
            SectionDivider()
            SettingsRow(
                title: "Base URL",
                subtitle: L10n.t("provider.baseURL.subtitle")
            ) {
                KerfTextField("https://api.openai.com/v1",
                               text: $prefs.provider.baseURL,
                               monospaced: true)
                    .frame(width: Self.controlColumn)
            }
            SectionDivider()
            SettingsRow(title: "Model") {
                KerfTextField("gpt-4o-mini",
                               text: $prefs.provider.model,
                               monospaced: true)
                    .frame(width: Self.controlColumn)
            }
            SectionDivider()
            SettingsRow(
                title: "API Key",
                subtitle: L10n.t("provider.apiKey.subtitle")
            ) {
                KerfSecureField("sk-…", text: $prefs.apiKey)
                    .frame(width: Self.controlColumn)
            }
            SectionDivider()
            SettingsRow(
                title: "Temperature",
                subtitle: L10n.t("provider.temperature.subtitle")
            ) {
                HStack(spacing: 14) {
                    Slider(value: $prefs.provider.temperature, in: 0...1, step: 0.05)
                        .tint(KerfTokens.accent)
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
        SettingsSection(title: L10n.t("provider.test.section"), systemImage: "antenna.radiowaves.left.and.right") {
            SettingsRow(
                title: "Ping",
                subtitle: L10n.t("provider.test.subtitle")
            ) {
                HStack(spacing: 12) {
                    testResultBadge
                    Spacer()
                    pillButton(systemImage: testing ? "ellipsis" : "antenna.radiowaves.left.and.right",
                               label: L10n.t(testing ? "provider.test.testing" : "provider.test.button"),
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
            .foregroundStyle(KerfTokens.accent)
            .background(
                Capsule(style: .continuous)
                    .fill(KerfTokens.accent.opacity(0.14))
            )
            .overlay(
                Capsule(style: .continuous)
                    .strokeBorder(KerfTokens.accent.opacity(0.30), lineWidth: 0.5)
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
                .foregroundStyle(KerfTokens.accent)
            case .failure(let msg):
                HStack(spacing: 5) {
                    Image(systemName: "xmark.octagon.fill")
                        .font(.system(size: 11))
                    Text(msg)
                        .font(.system(size: 11.5))
                        .lineLimit(2)
                        .truncationMode(.middle)
                }
                .foregroundStyle(KerfTokens.danger)
                // Tooltip exposes the full error — server responses can
                // be much longer than the visible badge width.
                .help(msg)
            }
        }
    }

    // MARK: - Tips

    private var tipsSection: some View {
        SettingsSection(title: L10n.t("provider.tips.section"), systemImage: "lightbulb") {
            VStack(alignment: .leading, spacing: 6) {
                SettingsFootnote(L10n.t("provider.tips.commonURLs"))
                SettingsFootnote("• OpenAI: https://api.openai.com/v1")
                SettingsFootnote("• DeepSeek: https://api.deepseek.com/v1")
                SettingsFootnote("• Local Ollama: http://localhost:11434/v1")
                SettingsFootnote(L10n.t("provider.tips.envOverride"))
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
        } catch let err as LLMError {
            // Friendly per-case message. Previously the catch-all swallowed
            // .badResponse / .network / .decoding / .cancelled and showed
            // Swift's generic "未能完成操作 (KerfServices.LLMError error N.)"
            // template — useless for diagnosing what actually went wrong.
            testResult = .failure(friendlyMessage(for: err))
        } catch {
            testResult = .failure(error.localizedDescription)
        }
    }

    /// Translate an `LLMError` into a user-facing string. `.badResponse`
    /// and `.network` carry an embedded detail (HTTP status + body
    /// preview, URLError description) — surface it so the user can tell
    /// the difference between "wrong Base URL" and "model rejected our
    /// request body".
    private func friendlyMessage(for err: LLMError) -> String {
        switch err {
        case .unauthorized:
            return L10n.t("provider.test.fail.unauthorized")
        case .rateLimited:
            return L10n.t("provider.test.fail.rateLimited")
        case .timeout:
            return L10n.t("provider.test.fail.timeout")
        case .badResponse(let detail):
            return "\(L10n.t("coord.fail.llm_generic", detail))"
        case .network(let detail):
            return "\(L10n.t("coord.fail.llm_generic", detail))"
        case .decoding(let detail):
            return "\(L10n.t("coord.fail.llm_generic", detail))"
        case .cancelled:
            return L10n.t("coord.fail.cancelled")
        }
    }
}
