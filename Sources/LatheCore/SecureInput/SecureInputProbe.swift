import Carbon
import Foundation

/// Thin wrapper around `IsSecureEventInputEnabled()`.
///
/// When `true`, any app currently in focus is requesting Secure Event Input
/// (typical: password fields, 1Password, terminal sudo prompt). Synthetic
/// keystroke events posted via CGEvent will be silently dropped — there is
/// no workaround. Lathe must detect this and tell the user to paste manually.
public enum SecureInputProbe {
    public static func isActive() -> Bool {
        IsSecureEventInputEnabled()
    }
}
