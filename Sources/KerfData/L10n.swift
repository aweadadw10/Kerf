import Foundation

/// Lightweight localization façade. Every user-facing string in Kerf
/// flows through `L10n.t("some.key")`, which looks the value up in the
/// `Localizable.strings` table inside `KerfData`'s resource bundle.
///
/// **Why KerfData and not KerfUI**: Coordinator failure reasons (in
/// `KerfServices`) and toast strings (in `KerfApp`) both need
/// translation. Centralizing the table in KerfData — which every other
/// target already depends on — avoids duplicating .strings files across
/// modules and keeps the translator's workflow simple (one file per
/// language).
///
/// **macOS locale selection**: `Bundle.module.localizedString(...)`
/// consults the standard Cocoa localization chain, which picks the best
/// match against the user's preferred-languages list in System Settings
/// → General → Language & Region. We ship `en` + `zh-Hans`; any other
/// system language falls back to the development region declared in
/// `Info.plist` (`zh_CN`).
public enum L10n {

    /// Resource bundle that ships our `Localizable.strings` files.
    ///
    /// **Why not just `Bundle.module`**: SwiftPM's auto-generated
    /// `Bundle.module` accessor probes two paths and `fatalError`s if
    /// both miss:
    ///
    /// ```swift
    /// let mainPath  = Bundle.main.bundleURL.appendingPathComponent("Kerf_KerfData.bundle").path
    /// let buildPath = "/Users/<dev>/code/ai/lathe/.build/.../Kerf_KerfData.bundle"
    /// guard let bundle = Bundle(path: mainPath) ?? Bundle(path: buildPath) else {
    ///     Swift.fatalError("could not load resource bundle: from \(mainPath) or \(buildPath)")
    /// }
    /// ```
    ///
    /// In a `.app` bundle `Bundle.main.bundleURL` points at the `.app`
    /// root (not `Contents/Resources/`), so `mainPath` misses — and the
    /// hardcoded `buildPath` only exists on the developer's machine,
    /// so on a friend's Mac the whole app crashes at the first
    /// `NSLocalizedString(... bundle: .module ...)` call.
    ///
    /// This probe checks the canonical `Contents/Resources/` location
    /// first (where `scripts/build-and-sign.sh` deposits the bundle)
    /// and only falls back to `Bundle.module` for `swift run` dev mode.
    /// Production therefore never touches the panic-prone accessor.
    private static let bundle: Bundle = {
        if let url = Bundle.main.url(forResource: "Kerf_KerfData", withExtension: "bundle"),
           let nested = Bundle(url: url) {
            return nested
        }
        return .module
    }()

    /// Look up a key. If the key is missing in the active locale, falls
    /// back to the same key in the development region; if that also
    /// fails, returns the key itself (NSLocalizedString's default). The
    /// `value` parameter is the development-language string used as the
    /// fallback before the lookup even runs — we set it to the key to
    /// surface missing translations loudly during dev (the raw key
    /// appears in the UI instead of an empty string).
    public static func t(_ key: String) -> String {
        NSLocalizedString(key, bundle: bundle, value: key, comment: "")
    }

    /// Variant for strings that interpolate runtime values. Pass the
    /// format arguments after the key. Matches `String(format:)` /
    /// `printf` conventions; `%@` for objects, `%d` for Ints, etc.
    public static func t(_ key: String, _ args: CVarArg...) -> String {
        let format = NSLocalizedString(key, bundle: bundle, value: key, comment: "")
        return String(format: format, arguments: args)
    }
}
