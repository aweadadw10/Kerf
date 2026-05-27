import AppKit
import SwiftUI

/// Semantic kind of toast — drives icon + colour + whether the animated
/// "thinking sweep" orbits the pill.
public enum ToastKind: Sendable, Equatable {
    case info
    case progress       // in-flight LLM call; gets the thinking sweep
    case success
    case warning
    case error
}

/// Vantablack capsule toast modeled on the Typeless / Raycast aesthetic.
///
/// One pill at a time, anchored bottom-center. Each `show` invocation gets a
/// monotonically increasing token; the dismissal task only fires `orderOut`
/// when the current token still matches, so newer toasts cancel older
/// pending hides. `duration: nil` makes it persistent until replaced —
/// used for the in-flight states so the user has continuous feedback
/// through the (potentially multi-second) LLM round-trip.
@MainActor
public final class ToastNotification {
    public static let shared = ToastNotification()

    /// The pill is dynamic-width but never exceeds this. The hosting NSPanel
    /// is sized to this maximum + shadow padding so the shadow renders fully.
    private static let panelWidth: CGFloat = 540
    private static let panelHeight: CGFloat = 96
    private static let bottomMargin: CGFloat = 88

    private var window: NSPanel?
    private var currentToken: UInt64 = 0
    private var nextToken: UInt64 = 0

    public init() {}

    public func show(
        _ message: String,
        kind: ToastKind = .info,
        duration: TimeInterval? = 2.5
    ) {
        nextToken += 1
        let myToken = nextToken
        currentToken = myToken

        let panel = window ?? makePanel()
        panel.contentView = NSHostingView(
            rootView: ToastView(model: ToastModel(message: message, kind: kind))
        )
        positionBottomCenter(panel)
        panel.orderFrontRegardless()
        window = panel

        guard let duration else { return }   // persistent
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(duration))
            await MainActor.run {
                guard let self else { return }
                if self.currentToken == myToken {
                    self.window?.orderOut(nil)
                }
            }
        }
    }

    public func hide() {
        window?.orderOut(nil)
        currentToken = nextToken
    }

    private func makePanel() -> NSPanel {
        let p = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: Self.panelWidth, height: Self.panelHeight),
            styleMask: [.nonactivatingPanel, .borderless, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        p.isOpaque = false
        p.backgroundColor = .clear
        p.level = .floating
        p.hasShadow = false       // we draw our own; AppKit's adds harsh ring
        p.ignoresMouseEvents = true
        p.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
        return p
    }

    private func positionBottomCenter(_ window: NSWindow) {
        let screen = NSScreen.main ?? NSScreen.screens[0]
        let target = NSRect(
            x: screen.visibleFrame.midX - Self.panelWidth / 2,
            y: screen.visibleFrame.minY + Self.bottomMargin,
            width: Self.panelWidth,
            height: Self.panelHeight
        )
        window.setFrame(target, display: true)
    }
}

// MARK: - SwiftUI

private struct ToastModel: Equatable {
    let message: String
    let kind: ToastKind
}

private struct ToastView: View {
    let model: ToastModel
    @State private var presented = false

    var body: some View {
        ZStack {
            // Wrapper container — sized to the host NSPanel so the pill
            // can float bottom-aligned with shadow room below.
            pill
                .frame(maxWidth: .infinity, alignment: .center)
                .scaleEffect(presented ? 1 : 0.94, anchor: .center)
                .opacity(presented ? 1 : 0)
                .blur(radius: presented ? 0 : 4)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
        .padding(.horizontal, 16)
        .onAppear {
            withAnimation(LatheTokens.curveIslandIn) {
                presented = true
            }
        }
    }

    private var pill: some View {
        HStack(spacing: 10) {
            iconBadge
            Text(model.message)
                .font(.system(size: 13, weight: .medium))
                .tracking(-0.05)
                .foregroundStyle(LatheTokens.textPrimary)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
        }
        .padding(.leading, 8)
        .padding(.trailing, 16)
        .padding(.vertical, 7)
        .latheGlass(in: Capsule(style: .continuous), tint: LatheTokens.surfaceVanta)
        .latheBevelHighlight(Capsule(style: .continuous))
        .overlay(
            Capsule(style: .continuous)
                .strokeBorder(LatheTokens.hairline, lineWidth: 0.5)
        )
        .overlay(
            Group {
                if model.kind == .progress {
                    LatheThinkingSweep()
                        .padding(-0.5)    // align with capsule edge
                }
            }
            .allowsHitTesting(false)
        )
        .latheDepthShadow()
        .frame(maxWidth: 440)
    }

    private var iconBadge: some View {
        ZStack {
            Circle()
                .fill(badgeFill)
            Image(systemName: iconName)
                .font(.system(size: 10, weight: .heavy))
                .foregroundStyle(iconColor)
        }
        .frame(width: 22, height: 22)
    }

    private var iconName: String {
        switch model.kind {
        case .info:     return "info"
        case .progress: return "sparkles"
        case .success:  return "checkmark"
        case .warning:  return "exclamationmark"
        case .error:    return "xmark"
        }
    }

    private var badgeFill: Color {
        switch model.kind {
        case .info:     return LatheTokens.surfaceObsidian
        case .progress: return LatheTokens.accent
        case .success:  return LatheTokens.accent
        case .warning:  return LatheTokens.warning
        case .error:    return LatheTokens.danger
        }
    }

    private var iconColor: Color {
        switch model.kind {
        case .info:     return LatheTokens.textSecondary
        case .progress, .success, .warning, .error: return .black.opacity(0.85)
        }
    }
}
