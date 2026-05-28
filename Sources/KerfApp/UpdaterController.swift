import AppKit
import Sparkle

/// Owns Sparkle's `SPUStandardUpdaterController`. Wraps it in a Kerf-native
/// façade so the rest of the app doesn't need to import Sparkle directly.
///
/// **How Sparkle verifies updates**
///
/// `Info.plist` carries `SUPublicEDKey` — an EdDSA public key. The matching
/// private key lives in the release machine's Keychain (item
/// `SUSignatureService`, generated once via
/// `.build/artifacts/sparkle/Sparkle/bin/generate_keys`). When we cut a
/// release the `sign_update` tool signs `Kerf-X.Y.Z.dmg` with the private
/// key; the resulting `sparkle:edSignature` attribute goes into
/// `appcast.xml`. Sparkle on the user's machine fetches the appcast,
/// downloads the DMG, and refuses to install anything whose signature
/// doesn't verify against `SUPublicEDKey`. This is independent of the
/// code-signing identity — that's why an ad-hoc-signed app can still
/// have a secure update channel.
///
/// **Activation policy gotcha**
///
/// Kerf is an `.accessory` app (no Dock tile). Sparkle's "no updates
/// available" / "update found" dialogs need a regular activation policy
/// to render with focus. We don't bounce the dock icon — `NSApp.activate`
/// is enough to bring the alert to the front because we're already key
/// when the user picks "检查更新…" from the menu bar.
@MainActor
final class UpdaterController {
    private let controller: SPUStandardUpdaterController

    init() {
        // startingUpdater: true → Sparkle starts its background scheduler
        // immediately (honors SUEnableAutomaticChecks +
        // SUScheduledCheckInterval from Info.plist).
        // updaterDelegate / userDriverDelegate: nil for v1; we can add a
        // delegate later to e.g. show a Kerf-styled toast when an
        // update is available, instead of Sparkle's default alert.
        self.controller = SPUStandardUpdaterController(
            startingUpdater: true,
            updaterDelegate: nil,
            userDriverDelegate: nil
        )
    }

    /// Wired to the menu bar "检查更新…" item. Forwards to Sparkle's
    /// `checkForUpdates(_:)` selector — that's the user-visible "show a
    /// dialog now" path, distinct from the silent background check.
    func checkForUpdates() {
        NSApp.activate(ignoringOtherApps: true)
        controller.checkForUpdates(nil)
    }
}
