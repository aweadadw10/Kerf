import SwiftUI

/// A flat row: title + descriptive subtitle on the left, control on the
/// right. No background; lives directly on the detail pane. Generous
/// vertical padding so adjacent rows breathe.
public struct SettingsRow<Control: View>: View {
    private let title: String
    private let subtitle: String?
    private let control: () -> Control

    public init(
        title: String,
        subtitle: String? = nil,
        @ViewBuilder control: @escaping () -> Control
    ) {
        self.title = title
        self.subtitle = subtitle
        self.control = control
    }

    public var body: some View {
        HStack(alignment: .center, spacing: 32) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.system(size: 14, weight: .medium))
                    .tracking(-0.05)
                    .foregroundStyle(.primary)
                if let subtitle {
                    Text(subtitle)
                        .font(.system(size: 12, weight: .regular))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 16)
            control()
        }
        .padding(.vertical, 18)
    }
}

/// A row where the editor is too tall to sit on the right side, so the
/// editor stacks below the title block.
public struct SettingsBlockRow<Editor: View>: View {
    private let title: String
    private let subtitle: String?
    private let editor: () -> Editor

    public init(
        title: String,
        subtitle: String? = nil,
        @ViewBuilder editor: @escaping () -> Editor
    ) {
        self.title = title
        self.subtitle = subtitle
        self.editor = editor
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.system(size: 14, weight: .medium))
                    .tracking(-0.05)
                    .foregroundStyle(.primary)
                if let subtitle {
                    Text(subtitle)
                        .font(.system(size: 12, weight: .regular))
                        .foregroundStyle(.secondary)
                }
            }
            editor()
        }
        .padding(.vertical, 18)
    }
}

// MARK: - Styled inputs (replace AppKit defaults)

/// A clean text input — no `.roundedBorder` chrome, just a tinted background
/// + soft focus ring. Matches the Typeless / 闪电说 input look.
public struct LatheTextField: View {
    @Binding private var text: String
    private let placeholder: String
    private let monospaced: Bool
    @FocusState private var focused: Bool

    public init(
        _ placeholder: String = "",
        text: Binding<String>,
        monospaced: Bool = false
    ) {
        self.placeholder = placeholder
        self._text = text
        self.monospaced = monospaced
    }

    public var body: some View {
        TextField(placeholder, text: $text)
            .textFieldStyle(.plain)
            .font(.system(size: 12.5, weight: .regular, design: monospaced ? .monospaced : .default))
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(Color.primary.opacity(focused ? 0.06 : 0.04))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .strokeBorder(
                        focused ? LatheTokens.accent.opacity(0.6) : Color.primary.opacity(0.08),
                        lineWidth: focused ? 1 : 0.5
                    )
            )
            .focused($focused)
            .animation(LatheTokens.curveHover, value: focused)
    }
}

public struct LatheSecureField: View {
    @Binding private var text: String
    private let placeholder: String
    @FocusState private var focused: Bool

    public init(_ placeholder: String = "", text: Binding<String>) {
        self.placeholder = placeholder
        self._text = text
    }

    public var body: some View {
        SecureField(placeholder, text: $text)
            .textFieldStyle(.plain)
            .font(.system(size: 12.5))
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(Color.primary.opacity(focused ? 0.06 : 0.04))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .strokeBorder(
                        focused ? LatheTokens.accent.opacity(0.6) : Color.primary.opacity(0.08),
                        lineWidth: focused ? 1 : 0.5
                    )
            )
            .focused($focused)
            .animation(LatheTokens.curveHover, value: focused)
    }
}

/// Pill-shaped numeric stepper. Cleaner than the AppKit default Stepper.
public struct LatheStepper: View {
    @Binding private var value: Int
    private let range: ClosedRange<Int>
    private let step: Int

    public init(value: Binding<Int>, in range: ClosedRange<Int>, step: Int = 1) {
        self._value = value
        self.range = range
        self.step = step
    }

    public var body: some View {
        HStack(spacing: 0) {
            iconButton("minus") {
                value = max(range.lowerBound, value - step)
            }
            Text("\(value)")
                .font(.system(size: 12.5, weight: .medium, design: .monospaced))
                .monospacedDigit()
                .frame(minWidth: 56)
                .padding(.vertical, 5)
                .foregroundStyle(.primary)
            iconButton("plus") {
                value = min(range.upperBound, value + step)
            }
        }
        .background(
            Capsule(style: .continuous)
                .fill(Color.primary.opacity(0.05))
        )
        .overlay(
            Capsule(style: .continuous)
                .strokeBorder(Color.primary.opacity(0.10), lineWidth: 0.5)
        )
    }

    private func iconButton(_ symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 10, weight: .semibold))
                .frame(width: 28, height: 24)
                .contentShape(Rectangle())
                .foregroundStyle(.secondary)
        }
        .buttonStyle(.plain)
    }
}

/// Read-only display chip for showing a single key binding (e.g. `esc`).
/// Used in info rows that aren't editable.
public struct LatheKeyChip: View {
    private let label: String
    public init(_ label: String) { self.label = label }
    public var body: some View {
        Text(label)
            .font(.system(size: 11, weight: .medium, design: .monospaced))
            .tracking(0.3)
            .foregroundStyle(.secondary)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .fill(Color.primary.opacity(0.06))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.10), lineWidth: 0.5)
            )
    }
}
