import AppKit
import SwiftUI

/// Design tokens for Lathe's overlay UI (toast + scene panel).
///
/// Inspired by Typeless / Raycast / Linear / Things 3 — vantablack pills with
/// hairline borders, inset highlights, heavy depth shadows. Pills are dark
/// even in light system appearance, but **translucent**: an NSVisualEffectView
/// (`.hudWindow` material) sits behind every surface so a hint of the host
/// app bleeds through. Without that vibrancy, the pills look like opaque
/// black stickers pasted on screen.
public enum LatheTokens {

    // MARK: - Surface tints
    // These are alpha-reduced so the vibrancy backing shows through. The
    // values are chosen so the *effective* darkness reads as #0B0B0C-ish
    // even when sitting over a bright photo.

    /// Pill / outer-shell tint. ~80% opacity on top of HUD vibrancy.
    public static let surfaceVanta = Color(red: 0.043, green: 0.043, blue: 0.047).opacity(0.78)
    /// Panel inner card tint. More opaque so content reads solidly.
    public static let surfaceOnyx = Color(red: 0.078, green: 0.078, blue: 0.086).opacity(0.88)
    /// Row hover / inactive chip background. Solid because it sits over the
    /// already-translucent surface and shouldn't double-stack alpha.
    public static let surfaceObsidian = Color(red: 0.106, green: 0.106, blue: 0.114)     // #1B1B1D

    // MARK: - Text
    public static let textPrimary = Color(white: 0.96)
    public static let textSecondary = Color(white: 0.62)
    public static let textTertiary = Color(white: 0.42)

    // MARK: - Hairlines & highlights
    /// Outer border on dark surfaces — barely there.
    public static let hairline = Color.white.opacity(0.07)
    /// Top inner highlight, simulating a machined-aluminum bevel.
    public static let innerHighlight = Color.white.opacity(0.12)

    // MARK: - Accent (cool emerald — distinct from purple-AI default)
    public static let accent = Color(red: 0.341, green: 0.847, blue: 0.667)              // #57D8AA
    public static let accentSoft = Color(red: 0.341, green: 0.847, blue: 0.667).opacity(0.18)
    public static let accentGlow = Color(red: 0.341, green: 0.847, blue: 0.667).opacity(0.40)

    // MARK: - Semantic
    public static let danger = Color(red: 0.973, green: 0.443, blue: 0.443)              // #F87171
    public static let warning = Color(red: 0.984, green: 0.749, blue: 0.286)             // #FBBF49

    // MARK: - Radii
    public static let radiusPanel: CGFloat = 14
    public static let radiusPanelInner: CGFloat = 12        // outer 14 - 2pt bezel padding
    public static let radiusRow: CGFloat = 9
    public static let radiusBadge: CGFloat = 6
    public static let radiusChip: CGFloat = 5

    // MARK: - Motion (custom cubic-beziers, not linear / ease-in-out)
    public static let curveIslandIn = Animation.timingCurve(0.32, 0.72, 0, 1, duration: 0.34)
    public static let curveIslandOut = Animation.timingCurve(0.55, 0.06, 0.68, 0.19, duration: 0.18)
    public static let curveSelectionMove = Animation.timingCurve(0.32, 0.72, 0, 1, duration: 0.22)
    public static let curveHover = Animation.timingCurve(0.4, 0, 0.2, 1, duration: 0.16)
}

// MARK: - View modifiers

public extension View {
    /// No-op. Used to be a layered drop-shadow recipe but user feedback was
    /// that any drop shadow under the translucent dark surface looked dated
    /// against macOS's vibrancy + hairline aesthetic. Kept as a hook so call
    /// sites don't need to change if we want to reintroduce a different
    /// elevation treatment later.
    func latheDepthShadow() -> some View {
        self
    }

    /// Inset top highlight stroke — gives the "machined edge" feeling on
    /// dark surfaces. Use over a `Capsule` or `RoundedRectangle`.
    func latheBevelHighlight<S: InsettableShape>(_ shape: S, lineWidth: CGFloat = 1) -> some View {
        self.overlay(
            shape.strokeBorder(
                LinearGradient(
                    colors: [LatheTokens.innerHighlight, .clear],
                    startPoint: .top,
                    endPoint: .center
                ),
                lineWidth: lineWidth
            )
        )
    }
}

// MARK: - Vibrancy backing

/// NSVisualEffectView wrapped for SwiftUI. Provides the dark backdrop blur
/// that sits behind every translucent Lathe surface. `.hudWindow` is the
/// material that stays dark in both light and dark system appearance, which
/// is what Lathe wants (pills look the same regardless of host theme).
public struct LatheVibrancy: NSViewRepresentable {
    public init() {}

    public func makeNSView(context: Context) -> NSVisualEffectView {
        let v = NSVisualEffectView()
        v.material = .hudWindow
        v.blendingMode = .behindWindow
        v.state = .active
        v.isEmphasized = true
        return v
    }

    public func updateNSView(_ nsView: NSVisualEffectView, context: Context) {}
}

public extension View {
    /// Wrap an arbitrary clip shape with the vibrancy backing + the given
    /// tint on top. Use as `.background(...)` replacement when you want
    /// translucent dark glass instead of flat fill.
    func latheGlass<S: Shape>(in shape: S, tint: Color) -> some View {
        self.background(
            ZStack {
                shape.fill(.black.opacity(0.001))      // hit-test target
                LatheVibrancy()
                    .clipShape(shape)
                shape.fill(tint)
            }
        )
    }
}

// MARK: - Animated "thinking" sweep

/// Conic gradient that orbits the edge of a Capsule once every 2.4s.
/// Sit it under a transparent stroke of the same Capsule shape so the gradient
/// shows through. Cheap to animate (transform-only).
public struct LatheThinkingSweep: View {
    @State private var phase: Double = 0

    public init() {}

    public var body: some View {
        Capsule(style: .continuous)
            .stroke(
                AngularGradient(
                    gradient: Gradient(stops: [
                        .init(color: .clear, location: 0.00),
                        .init(color: LatheTokens.accent.opacity(0.00), location: 0.55),
                        .init(color: LatheTokens.accent.opacity(0.85), location: 0.80),
                        .init(color: Color.white.opacity(0.95), location: 0.88),
                        .init(color: LatheTokens.accent.opacity(0.85), location: 0.96),
                        .init(color: LatheTokens.accent.opacity(0.00), location: 1.00),
                    ]),
                    center: .center,
                    angle: .degrees(phase)
                ),
                lineWidth: 1.4
            )
            .blur(radius: 0.4)   // softens the sweep, avoids aliasing
            .onAppear {
                withAnimation(.linear(duration: 2.4).repeatForever(autoreverses: false)) {
                    phase = 360
                }
            }
    }
}
