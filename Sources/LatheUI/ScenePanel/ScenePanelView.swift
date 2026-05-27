import SwiftUI
import AppKit
import LatheData

/// Raycast/Linear-inspired compact scene picker. Double-bezel architecture:
/// outer vanta shell (2pt padding + hairline) holds an onyx inner card with
/// scrolling rows. Selection uses an emerald gradient wash. Keyboard hints
/// rendered as monospace pill chips in the footer.
public struct ScenePanelView: View {
    let scenes: [LatheData.Scene]
    let onPick: (LatheData.Scene) -> Void
    let onCancel: () -> Void

    @State private var index: Int = 0
    @State private var monitor: Any?
    @State private var presented = false

    public init(
        scenes: [LatheData.Scene],
        onPick: @escaping (LatheData.Scene) -> Void,
        onCancel: @escaping () -> Void
    ) {
        self.scenes = scenes
        self.onPick = onPick
        self.onCancel = onCancel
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
            withAnimation(LatheTokens.curveIslandIn) { presented = true }
        }
        .onDisappear { removeMonitor() }
    }

    // MARK: - Double-bezel shell

    private var doubleBezel: some View {
        innerCard
            .padding(2)
            .latheGlass(
                in: RoundedRectangle(cornerRadius: LatheTokens.radiusPanel, style: .continuous),
                tint: LatheTokens.surfaceVanta
            )
            .overlay(
                RoundedRectangle(cornerRadius: LatheTokens.radiusPanel, style: .continuous)
                    .strokeBorder(LatheTokens.hairline, lineWidth: 0.5)
            )
            .latheBevelHighlight(RoundedRectangle(cornerRadius: LatheTokens.radiusPanel, style: .continuous))
            .latheDepthShadow()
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
            RoundedRectangle(cornerRadius: LatheTokens.radiusPanelInner, style: .continuous)
                .fill(LatheTokens.surfaceOnyx)
        )
        .clipShape(RoundedRectangle(cornerRadius: LatheTokens.radiusPanelInner, style: .continuous))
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
                Circle().fill(LatheTokens.accent)
                Image(systemName: "sparkles")
                    .font(.system(size: 9, weight: .heavy))
                    .foregroundStyle(.black.opacity(0.85))
            }
            .frame(width: 18, height: 18)

            Text("Lathe")
                .font(.system(size: 13, weight: .semibold))
                .tracking(-0.05)
                .foregroundStyle(LatheTokens.textPrimary)

            Text("/")
                .font(.system(size: 12, weight: .regular))
                .foregroundStyle(LatheTokens.textTertiary)

            Text("Scenes")
                .font(.system(size: 13, weight: .regular))
                .tracking(-0.05)
                .foregroundStyle(LatheTokens.textSecondary)

            Spacer()

            countChip
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
    }

    private var countChip: some View {
        Text("\(scenes.count)")
            .font(.system(size: 10, weight: .medium, design: .monospaced))
            .tracking(0.4)
            .foregroundStyle(LatheTokens.textTertiary)
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(
                Capsule(style: .continuous)
                    .fill(LatheTokens.surfaceObsidian)
            )
            .overlay(
                Capsule(style: .continuous)
                    .strokeBorder(LatheTokens.hairline, lineWidth: 0.5)
            )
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
                    withAnimation(LatheTokens.curveSelectionMove) {
                        proxy.scrollTo(scenes[newIndex].id, anchor: .center)
                    }
                }
            }
        }
    }

    // MARK: - Footer

    private var footer: some View {
        HStack(spacing: 14) {
            keyHint(keys: ["↑", "↓"], label: "导航")
            keyHint(keys: ["↵"], label: "选择")
            keyHint(keys: ["1-9"], label: "快速")
            Spacer()
            keyHint(keys: ["esc"], label: "关闭")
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
                        .foregroundStyle(LatheTokens.textSecondary)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1.5)
                        .background(
                            RoundedRectangle(cornerRadius: LatheTokens.radiusChip, style: .continuous)
                                .fill(LatheTokens.surfaceObsidian)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: LatheTokens.radiusChip, style: .continuous)
                                .strokeBorder(LatheTokens.hairline, lineWidth: 0.5)
                        )
                }
            }
            Text(label)
                .font(.system(size: 10, weight: .regular))
                .foregroundStyle(LatheTokens.textTertiary)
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
    let scene: LatheData.Scene
    let index: Int
    let selected: Bool

    var body: some View {
        HStack(spacing: 11) {
            badge
            VStack(alignment: .leading, spacing: 2) {
                Text(scene.name)
                    .font(.system(size: 13, weight: .medium))
                    .tracking(-0.05)
                    .foregroundStyle(selected ? .white : LatheTokens.textPrimary)
                if !scene.instruction.isEmpty {
                    Text(scene.instruction)
                        .font(.system(size: 11, weight: .regular))
                        .foregroundStyle(selected ? .white.opacity(0.75) : LatheTokens.textTertiary)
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
        .animation(LatheTokens.curveSelectionMove, value: selected)
    }

    @ViewBuilder
    private var rowBackground: some View {
        if selected {
            ZStack {
                RoundedRectangle(cornerRadius: LatheTokens.radiusRow, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [
                                LatheTokens.accent.opacity(0.22),
                                LatheTokens.accent.opacity(0.08),
                            ],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                RoundedRectangle(cornerRadius: LatheTokens.radiusRow, style: .continuous)
                    .strokeBorder(LatheTokens.accent.opacity(0.40), lineWidth: 0.5)
            }
        } else {
            Color.clear
        }
    }

    private var badge: some View {
        ZStack {
            RoundedRectangle(cornerRadius: LatheTokens.radiusBadge, style: .continuous)
                .fill(selected ? LatheTokens.accent : LatheTokens.surfaceVanta)
            RoundedRectangle(cornerRadius: LatheTokens.radiusBadge, style: .continuous)
                .strokeBorder(selected ? Color.clear : LatheTokens.hairline, lineWidth: 0.5)
            Text(index < 9 ? "\(index + 1)" : "•")
                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                .foregroundStyle(selected ? .black.opacity(0.85) : LatheTokens.textSecondary)
        }
        .frame(width: 22, height: 22)
    }
}
