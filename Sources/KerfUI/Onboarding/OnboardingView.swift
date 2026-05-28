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
                Text(L10n.t("onboarding.welcome.title"))
                    .font(.system(size: 28, weight: .bold))
                    .tracking(-0.4)
                Text(L10n.t("onboarding.welcome.subtitle"))
                    .font(.system(size: 14, weight: .regular))
                    .foregroundStyle(.secondary)
            }

            Text(L10n.t("onboarding.welcome.body"))
                .font(.system(size: 13.5))
                .foregroundStyle(.primary.opacity(0.85))
                .lineSpacing(4)
                .fixedSize(horizontal: false, vertical: true)

            VStack(alignment: .leading, spacing: 10) {
                bulletRow(icon: "command", text: L10n.t("onboarding.welcome.bullet1"))
                bulletRow(icon: "lock.shield", text: L10n.t("onboarding.welcome.bullet2"))
                bulletRow(icon: "menubar.rectangle", text: L10n.t("onboarding.welcome.bullet3"))
            }
            .padding(.top, 4)

            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var accessibilityStep: some View {
        VStack(alignment: .leading, spacing: 22) {
            stepHeader(
                title: L10n.t("onboarding.ax.title"),
                subtitle: L10n.t("onboarding.ax.subtitle")
            )

            // Live status pill — switches between "未授权" and "已授权" as
            // the user toggles the OS pane in another space.
            HStack(spacing: 10) {
                Image(systemName: axGranted ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                    .foregroundStyle(axGranted ? KerfTokens.accent : KerfTokens.warning)
                    .font(.system(size: 18, weight: .semibold))
                Text(L10n.t(axGranted ? "onboarding.ax.granted" : "onboarding.ax.denied"))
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
                Text(L10n.t("onboarding.ax.howto"))
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .textCase(.uppercase)
                    .tracking(0.4)
                stepNumber(1, L10n.t("onboarding.ax.step1"))
                stepNumber(2, L10n.t("onboarding.ax.step2"))
                stepNumber(3, L10n.t("onboarding.ax.step3"))
            }

            Button {
                AccessibilityPermission.openSystemSettings()
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "gear")
                    Text(L10n.t("onboarding.ax.openButton"))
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
                title: L10n.t("onboarding.provider.title"),
                subtitle: L10n.t("onboarding.provider.subtitle")
            )

            VStack(alignment: .leading, spacing: 12) {
                providerField(L10n.t("onboarding.provider.baseURL"), binding: $prefs.provider.baseURL, placeholder: "https://api.openai.com/v1")
                providerField(L10n.t("onboarding.provider.model"), binding: $prefs.provider.model, placeholder: "gpt-4o-mini")
                providerField(L10n.t("onboarding.provider.apiKey"), binding: $prefs.apiKey, placeholder: "sk-...", secure: true)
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
                Text(L10n.t("onboarding.provider.testing")).font(.system(size: 12)).foregroundStyle(.secondary)
            case .ok:
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(KerfTokens.accent)
                    .font(.system(size: 14))
                Text(L10n.t("onboarding.provider.testOK")).font(.system(size: 12)).foregroundStyle(KerfTokens.accent)
            case .fail(let reason):
                Image(systemName: "xmark.circle.fill")
                    .foregroundStyle(KerfTokens.danger)
                    .font(.system(size: 14))
                Text(reason).font(.system(size: 12)).foregroundStyle(KerfTokens.danger)
                    .lineLimit(2)
            }
            Spacer()
            Button(L10n.t("onboarding.provider.testButton")) {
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
                Button(L10n.t("onboarding.button.prev")) {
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
        case 0: return L10n.t("onboarding.button.start")
        case 1: return L10n.t(axGranted ? "onboarding.button.continue" : "onboarding.button.gotIt")
        default: return L10n.t("onboarding.button.finish")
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
                connectionStatus = .fail(reason: L10n.t("coord.fail.llm_generic", error.localizedDescription))
            }
        }
    }

    private func friendlyError(_ err: LLMError) -> String {
        // Reuse Coordinator's localized failure keys — the same set of
        // user-visible problems can surface either from a real polish
        // or from the onboarding "test connection" probe.
        switch err {
        case .unauthorized:        return L10n.t("coord.fail.unauthorized")
        case .rateLimited:         return L10n.t("coord.fail.rate_limited")
        case .timeout:             return L10n.t("coord.fail.timeout")
        case .badResponse(let m):  return L10n.t("coord.fail.llm_generic", m)
        case .network(let m):      return L10n.t("coord.fail.llm_generic", m)
        case .decoding(let m):     return L10n.t("coord.fail.llm_generic", m)
        case .cancelled:           return L10n.t("coord.fail.cancelled")
        }
    }

    enum ConnectionStatus: Equatable {
        case idle
        case testing
        case ok
        case fail(reason: String)
    }
}
