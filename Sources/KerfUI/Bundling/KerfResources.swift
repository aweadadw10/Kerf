import AppKit
import Foundation

/// Resource accessor that survives both `swift run` (SwiftPM dev mode) and
/// the assembled `.app` (production / DMG distribution).
///
/// **Why we don't just use `Bundle.module`**
///
/// SwiftPM auto-generates `Bundle.module` with a hardcoded lookup:
/// `Bundle.main.bundleURL.appendingPathComponent("Kerf_KerfUI.bundle")`.
///
/// When the binary runs as `Kerf.app/Contents/MacOS/Kerf`,
/// `Bundle.main.bundleURL` points at the `.app` root — so SwiftPM's accessor
/// expects the resource bundle at `Kerf.app/Kerf_KerfUI.bundle`. But
/// `codesign --deep` refuses any "unsealed" content at the bundle root,
/// so we can't actually put it there.
///
/// `KerfResources.bundle` instead probes the canonical `Contents/Resources/`
/// location first (where `scripts/build-and-sign.sh` drops the SwiftPM
/// resource bundles), then falls back to `Bundle.module` for `swift run`.
public enum KerfResources {

    public static let bundle: Bundle = {
        // Production path: the build script copies `Kerf_KerfUI.bundle` into
        // `Contents/Resources/`. This is canonical and signs cleanly.
        if let url = Bundle.main.url(forResource: "Kerf_KerfUI", withExtension: "bundle"),
           let nested = Bundle(url: url) {
            return nested
        }
        // Dev fallback: `swift run` puts the resource bundle next to the
        // binary in `.build/debug/`. The auto-generated `Bundle.module`
        // accessor handles that case correctly.
        return .module
    }()

    /// Load a bundled PNG by base name. Returns nil if the file is missing
    /// in both lookup paths so callers can fall back gracefully (e.g. to
    /// an SF Symbol).
    public static func image(named name: String, withExtension ext: String = "png") -> NSImage? {
        guard let url = bundle.url(forResource: name, withExtension: ext) else {
            return nil
        }
        return NSImage(contentsOf: url)
    }
}
