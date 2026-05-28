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

    /// Look up a key. If the key is missing in the active locale, falls
    /// back to the same key in the development region; if that also
    /// fails, returns the key itself (NSLocalizedString's default). The
    /// `value` parameter is the development-language string used as the
    /// fallback before the lookup even runs — we set it to the key to
    /// surface missing translations loudly during dev (the raw key
    /// appears in the UI instead of an empty string).
    public static func t(_ key: String) -> String {
        NSLocalizedString(key, bundle: .module, value: key, comment: "")
    }

    /// Variant for strings that interpolate runtime values. Pass the
    /// format arguments after the key. Matches `String(format:)` /
    /// `printf` conventions; `%@` for objects, `%d` for Ints, etc.
    public static func t(_ key: String, _ args: CVarArg...) -> String {
        let format = NSLocalizedString(key, bundle: .module, value: key, comment: "")
        return String(format: format, arguments: args)
    }
}
