import SwiftUI
import AppKit
import KerfData

/// Centered translucent input box for a free-form custom instruction
/// (⌃⌥⇧L). Shares the ScenePanel's double-bezel visual language — outer vanta
/// shell holds an onyx inner card — but the body is a single multi-line text
/// editor instead of a scrolling list.
///
/// Submit semantics (confirmed with user): **Enter submits, Shift+Enter
/// inserts a newline**, Esc cancels. The editor grabs first-responder on
/// appear so the user can type immediately without clicking.
public struct CustomInstructionPanelView: View {
    let onSubmit: (String) -> Void
    let onCancel: () -> Void

    @State private var text: String = ""
    @State private var presented = false

    public init(
        onSubmit: @escaping (String) -> Void,
        onCancel: @escaping () -> Void
    ) {
        self.onSubmit = onSubmit
        self.onCancel = onCancel
    }

    public var body: some View {
        ZStack {
            doubleBezel
                .scaleEffect(presented ? 1 : 0.96, anchor: .center)
                .opacity(presented ? 1 : 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(2)
        .onAppear {
            withAnimation(KerfTokens.curveIslandIn) { presented = true }
        }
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
            editor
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
                Image(systemName: "text.cursor")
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

            Text(L10n.t("customPanel.title"))
                .font(.system(size: 13, weight: .regular))
                .tracking(-0.05)
                .foregroundStyle(KerfTokens.textSecondary)

            Spacer()
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
    }

    // MARK: - Editor

    private var editor: some View {
        ZStack(alignment: .topLeading) {
            if text.isEmpty {
                Text(L10n.t("customPanel.placeholder"))
                    .font(.system(size: 13, weight: .regular))
                    .foregroundStyle(KerfTokens.textTertiary)
                    .padding(.horizontal, 15)
                    .padding(.vertical, 13)
                    .allowsHitTesting(false)
            }
            InstructionTextEditor(
                text: $text,
                onSubmit: submit,
                onCancel: onCancel
            )
            .padding(.horizontal, 11)
            .padding(.vertical, 8)
        }
        .frame(minHeight: 92, maxHeight: 220)
    }

    // MARK: - Footer

    private var footer: some View {
        HStack(spacing: 14) {
            keyHint(keys: ["↵"], label: L10n.t("customPanel.hint.submit"))
            keyHint(keys: ["⇧", "↵"], label: L10n.t("customPanel.hint.newline"))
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

    // MARK: - Actions

    private func submit() {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        // Empty instruction is a no-op submit — keep the panel open so the
        // user can type something rather than silently firing a blank polish.
        guard !trimmed.isEmpty else { return }
        onSubmit(trimmed)
    }
}

// MARK: - NSTextView-backed editor

/// Multi-line editor with chat-style key handling: Enter submits, Shift+Enter
/// inserts a newline, Esc cancels. SwiftUI's `TextEditor` can't intercept
/// Return, so we drop to an `NSTextView` subclass that overrides `keyDown`.
private struct InstructionTextEditor: NSViewRepresentable {
    @Binding var text: String
    let onSubmit: () -> Void
    let onCancel: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(text: $text, onSubmit: onSubmit, onCancel: onCancel)
    }

    func makeNSView(context: Context) -> NSScrollView {
        let textView = SubmitTextView()
        textView.delegate = context.coordinator
        textView.onSubmit = onSubmit
        textView.onCancel = onCancel
        textView.string = text
        textView.font = .systemFont(ofSize: 13, weight: .regular)
        textView.textColor = NSColor(white: 0.96, alpha: 1)
        textView.insertionPointColor = NSColor(
            red: 0.341, green: 0.847, blue: 0.667, alpha: 1
        )
        textView.drawsBackground = false
        textView.isRichText = false
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticDashSubstitutionEnabled = false
        textView.textContainerInset = NSSize(width: 4, height: 4)
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.textContainer?.widthTracksTextView = true

        let scrollView = NSScrollView()
        scrollView.drawsBackground = false
        scrollView.hasVerticalScroller = true
        scrollView.documentView = textView
        scrollView.verticalScrollElasticity = .allowed

        // First-responder is set by CustomInstructionPanelController.focusEditor
        // once the panel is key — doing it here races the window becoming key.
        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        guard let textView = scrollView.documentView as? SubmitTextView else { return }
        textView.onSubmit = onSubmit
        textView.onCancel = onCancel
        if textView.string != text {
            textView.string = text
        }
    }

    final class Coordinator: NSObject, NSTextViewDelegate {
        private let text: Binding<String>
        let onSubmit: () -> Void
        let onCancel: () -> Void

        init(text: Binding<String>, onSubmit: @escaping () -> Void, onCancel: @escaping () -> Void) {
            self.text = text
            self.onSubmit = onSubmit
            self.onCancel = onCancel
        }

        func textDidChange(_ notification: Notification) {
            guard let textView = notification.object as? NSTextView else { return }
            text.wrappedValue = textView.string
        }
    }
}

/// `NSTextView` that routes Return / Shift+Return / Esc to closures.
private final class SubmitTextView: NSTextView {
    var onSubmit: (() -> Void)?
    var onCancel: (() -> Void)?

    override func keyDown(with event: NSEvent) {
        // 36 = Return, 76 = keypad Enter.
        if event.keyCode == 36 || event.keyCode == 76 {
            if event.modifierFlags.contains(.shift) {
                super.keyDown(with: event)   // Shift+Enter → newline
            } else {
                onSubmit?()                  // Enter → submit
            }
            return
        }
        // 53 = Esc.
        if event.keyCode == 53 {
            onCancel?()
            return
        }
        super.keyDown(with: event)
    }
}
