import SwiftUI
import AppKit
import KerfData

/// Raycast/Linear-inspired compact scene picker. Double-bezel architecture:
/// outer vanta shell (2pt padding + hairline) holds an onyx inner card with
/// scrolling rows. Selection uses an emerald gradient wash. Keyboard hints
/// rendered as monospace pill chips in the footer.
public struct ScenePanelView: View {
    let scenes: [KerfData.Scene]
    let onPick: (KerfData.Scene) -> Void
    let onCancel: () -> Void
    /// Invoked when the user clicks the gear button in the header. The
    /// controller dismisses the panel as part of this (Settings stealing
    /// key focus triggers our resign-key observer), so callers only need
    /// to bring the Settings window forward.
    let onOpenSettings: () -> Void

    @State private var index: Int = 0
    @State private var monitor: Any?
    @State private var presented = false
    @State private var settingsHovered = false

    public init(
        scenes: [KerfData.Scene],
        onPick: @escaping (KerfData.Scene) -> Void,
        onCancel: @escaping () -> Void,
        onOpenSettings: @escaping () -> Void
    ) {
        self.scenes = scenes
        self.onPick = onPick
        self.onCancel = onCancel
        self.onOpenSettings = onOpenSettings
    }

    public var body: some View {
        ZStack {
            doubleBezel
                .scaleEffect(presented ? 1 : 0.96, anchor: .center)
                .opacity(presented ? 1 : 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(2)                         // no shadow now — minimal frame slack
        .onAppear {
            installMonitor()
            withAnimation(KerfTokens.curveIslandIn) { presented = true }
        }
        .onDisappear { removeMonitor() }
    }

    // MARK: - Double-bezel shell

    private var doubleBezel: some View {
        innerCard
            .padding(2)
            .kerfGlass(
                in: RoundedRectangle(cornerRadius: KerfTokens.radiusPanel, style: .continuous),
                tint: KerfTokens.surfaceVanta
            )
            .overlay(
                RoundedRectangle(cornerRadius: KerfTokens.radiusPanel, style: .continuous)
                    .strokeBorder(KerfTokens.hairline, lineWidth: 0.5)
            )
            .kerfBevelHighlight(RoundedRectangle(cornerRadius: KerfTokens.radiusPanel, style: .continuous))
            .kerfDepthShadow()
            .frame(width: 520)
    }

    private var innerCard: some View {
        VStack(spacing: 0) {
            header
            hairline
            list
            hairline
            footer
        }
        .background(
            RoundedRectangle(cornerRadius: KerfTokens.radiusPanelInner, style: .continuous)
                .fill(KerfTokens.surfaceOnyx)
        )
        .clipShape(RoundedRectangle(cornerRadius: KerfTokens.radiusPanelInner, style: .continuous))
    }

    private var hairline: some View {
        Rectangle()
            .fill(Color.white.opacity(0.05))
            .frame(height: 0.5)
    }

    // MARK: - Header

    private var header: some View {
        HStack(spacing: 9) {
            ZStack {
                Circle().fill(KerfTokens.accent)
                Image(systemName: "sparkles")
                    .font(.system(size: 9, weight: .heavy))
                    .foregroundStyle(.black.opacity(0.85))
            }
            .frame(width: 18, height: 18)

            Text("Kerf")
                .font(.system(size: 13, weight: .semibold))
                .tracking(-0.05)
                .foregroundStyle(KerfTokens.textPrimary)

            Text("/")
                .font(.system(size: 12, weight: .regular))
                .foregroundStyle(KerfTokens.textTertiary)

            Text("Scenes")
                .font(.system(size: 13, weight: .regular))
                .tracking(-0.05)
                .foregroundStyle(KerfTokens.textSecondary)

            Spacer()

            settingsButton
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
    }

    /// Header-right gear button. Replaces what used to be a passive count
    /// chip — that read as decorative noise, and the menu bar entry to
    /// Settings is too small for new users to discover. Putting an explicit
    /// Settings affordance on every scene-panel invocation puts Settings
    /// one click away from the most-used Kerf surface.
    private var settingsButton: some View {
        Button(action: {
            onOpenSettings()
        }) {
            Image(systemName: "gearshape")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(settingsHovered ? KerfTokens.textPrimary : KerfTokens.textSecondary)
                .frame(width: 22, height: 18)
                .background(
                    Capsule(style: .continuous)
                        .fill(settingsHovered ? KerfTokens.accent.opacity(0.18) : KerfTokens.surfaceObsidian)
                )
                .overlay(
                    Capsule(style: .continuous)
                        .strokeBorder(
                            settingsHovered ? KerfTokens.accent.opacity(0.35) : KerfTokens.hairline,
                            lineWidth: 0.5
                        )
                )
        }
        .buttonStyle(.plain)
        .help(L10n.t("menu.preferences"))
        .onHover { settingsHovered = $0 }
        .animation(KerfTokens.curveHover, value: settingsHovered)
    }

    // MARK: - List

    private var list: some View {
        ScrollViewReader { proxy in
            ScrollView(showsIndicators: false) {
                VStack(spacing: 1) {
                    ForEach(Array(scenes.enumerated()), id: \.element.id) { offset, scene in
                        SceneRow(
                            scene: scene,
                            index: offset,
                            selected: offset == index
                        )
                        .id(scene.id)
                        .onTapGesture { onPick(scene) }
                    }
                }
                .padding(6)
            }
            .frame(minHeight: 220, maxHeight: 320)
            .onChange(of: index) { newIndex in
                if scenes.indices.contains(newIndex) {
                    withAnimation(KerfTokens.curveSelectionMove) {
                        proxy.scrollTo(scenes[newIndex].id, anchor: .center)
                    }
                }
            }
        }
    }

    // MARK: - Footer

    private var footer: some View {
        HStack(spacing: 14) {
            keyHint(keys: ["↑", "↓"], label: L10n.t("scenePanel.hint.nav"))
            keyHint(keys: ["↵"], label: L10n.t("scenePanel.hint.select"))
            keyHint(keys: ["1-9"], label: L10n.t("scenePanel.hint.quick"))
            Spacer()
            keyHint(keys: ["esc"], label: L10n.t("scenePanel.hint.close"))
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }

    private func keyHint(keys: [String], label: String) -> some View {
        HStack(spacing: 5) {
            HStack(spacing: 3) {
                ForEach(keys, id: \.self) { key in
                    Text(key)
                        .font(.system(size: 10, weight: .medium, design: .monospaced))
                        .tracking(0.2)
                        .foregroundStyle(KerfTokens.textSecondary)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1.5)
                        .background(
                            RoundedRectangle(cornerRadius: KerfTokens.radiusChip, style: .continuous)
                                .fill(KerfTokens.surfaceObsidian)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: KerfTokens.radiusChip, style: .continuous)
                                .strokeBorder(KerfTokens.hairline, lineWidth: 0.5)
                        )
                }
            }
            Text(label)
                .font(.system(size: 10, weight: .regular))
                .foregroundStyle(KerfTokens.textTertiary)
        }
    }

    // MARK: - Keyboard

    private func installMonitor() {
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            switch event.keyCode {
            case 125: advance(by: 1); return nil
            case 126: advance(by: -1); return nil
            case 36, 76: pickCurrent(); return nil
            case 53: onCancel(); return nil
            default:
                if let chars = event.charactersIgnoringModifiers,
                   let digit = chars.first?.wholeNumberValue,
                   (1...9).contains(digit),
                   scenes.indices.contains(digit - 1) {
                    onPick(scenes[digit - 1])
                    return nil
                }
                return event
            }
        }
    }

    private func removeMonitor() {
        if let m = monitor { NSEvent.removeMonitor(m); monitor = nil }
    }

    private func advance(by delta: Int) {
        guard !scenes.isEmpty else { return }
        index = (index + delta + scenes.count) % scenes.count
    }

    private func pickCurrent() {
        guard scenes.indices.contains(index) else { return }
        onPick(scenes[index])
    }
}

// MARK: - Row

private struct SceneRow: View {
    let scene: KerfData.Scene
    let index: Int
    let selected: Bool

    var body: some View {
        HStack(spacing: 11) {
            badge
            VStack(alignment: .leading, spacing: 2) {
                Text(scene.name)
                    .font(.system(size: 13, weight: .medium))
                    .tracking(-0.05)
                    .foregroundStyle(selected ? .white : KerfTokens.textPrimary)
                if !scene.instruction.isEmpty {
                    Text(scene.instruction)
                        .font(.system(size: 11, weight: .regular))
                        .foregroundStyle(selected ? .white.opacity(0.75) : KerfTokens.textTertiary)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 8)
            if selected {
                Image(systemName: "return")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.80))
                    .transition(.opacity.combined(with: .move(edge: .trailing)))
            }
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 9)
        .background(rowBackground)
        .contentShape(Rectangle())
        .animation(KerfTokens.curveSelectionMove, value: selected)
    }

    @ViewBuilder
    private var rowBackground: some View {
        if selected {
            ZStack {
                RoundedRectangle(cornerRadius: KerfTokens.radiusRow, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [
                                KerfTokens.accent.opacity(0.22),
                                KerfTokens.accent.opacity(0.08),
                            ],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                RoundedRectangle(cornerRadius: KerfTokens.radiusRow, style: .continuous)
                    .strokeBorder(KerfTokens.accent.opacity(0.40), lineWidth: 0.5)
            }
        } else {
            Color.clear
        }
    }

    private var badge: some View {
        ZStack {
            RoundedRectangle(cornerRadius: KerfTokens.radiusBadge, style: .continuous)
                .fill(selected ? KerfTokens.accent : KerfTokens.surfaceVanta)
            RoundedRectangle(cornerRadius: KerfTokens.radiusBadge, style: .continuous)
                .strokeBorder(selected ? Color.clear : KerfTokens.hairline, lineWidth: 0.5)
            Text(index < 9 ? "\(index + 1)" : "•")
                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                .foregroundStyle(selected ? .black.opacity(0.85) : KerfTokens.textSecondary)
        }
        .frame(width: 22, height: 22)
    }
}
