import ApplicationServices
import AppKit

/// Checks and requests the macOS Accessibility (AX) permission needed to
/// read focus / selection from any application and to post `CGEvent` keyboard
/// events to inject text.
///
/// Mirrors OpenLess `permissions.rs` (AXIsProcessTrusted /
/// AXIsProcessTrustedWithOptions) but in idiomatic Swift.
public enum AccessibilityPermission {
    public enum Status: Sendable {
        case granted
        case denied
    }

    /// Returns current AX permission status without prompting.
    public static func current() -> Status {
        AXIsProcessTrusted() ? .granted : .denied
    }

    /// Prompts the system permission dialog if not yet granted. The dialog
    /// is shown by the OS; Lathe should still display its own onboarding
    /// pointing at System Settings → Privacy → Accessibility because users
    /// often miss the system prompt.
    @discardableResult
    public static func requestWithPrompt() -> Status {
        let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as NSString
        let options: NSDictionary = [key: true]
        return AXIsProcessTrustedWithOptions(options) ? .granted : .denied
    }

    /// Opens System Settings → Privacy & Security → Accessibility.
    public static func openSystemSettings() {
        let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!
        NSWorkspace.shared.open(url)
    }
}
