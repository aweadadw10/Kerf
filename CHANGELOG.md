# Changelog

All notable changes to Kerf are documented here. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/) and the project
adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html)
once a `1.0.0` line is cut.

## [Unreleased]

### Fixed
- **AX permission preflight for the bundled `.app`** — the packaged
  binary has a different codesign Identifier than `swift run`, so any
  prior Accessibility grant doesn't carry over. Symptom: every hotkey
  silently failed with the generic "没有读到任何文本" toast. Coordinator
  now refuses to start the flow without `AXIsProcessTrusted()` and
  emits a specific `Coordinator.axDeniedReason`; AppDelegate routes
  that to a 10-second toast plus an automatic deeplink into
  `System Settings → Privacy → Accessibility`. `AppDelegate.applicationDidFinishLaunching`
  also fires `AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt: true])`
  on first launch so macOS shows its own grant prompt (it was previously
  only checking via `AXIsProcessTrusted`, which never prompts). The
  precheck is injectable via `Coordinator.init(... isAXGranted:)` so
  XCTest (never in the AX list) can opt out.

### Added
- **Localization round 2: Settings + History tab body content** —
  every user-facing string in the Settings tabs (`GeneralTab`,
  `ProviderTab`, `ShortcutsTab`, `AppRulesTab`, `ScenesTab`,
  `HistoryTab`) and the `ScenePanelView` keyboard hints is now
  routed through `L10n.t(...)`. Total localized strings grew from 72
  → 152 per locale (parity-checked across en + zh-Hans). No new
  plumbing required — purely incremental over round 1.
- **Localization: English + Simplified Chinese** — first round of
  i18n. `KerfData` gains a `Resources/` directory with
  `en.lproj/Localizable.strings` + `zh-Hans.lproj/Localizable.strings`
  (72 keys each, parity-checked), plus a small `L10n.t(...)` façade
  that wraps `NSLocalizedString` against `Bundle.module`. macOS picks
  the active locale via the standard Cocoa chain (System Settings →
  Language & Region); the development region stays at `zh-Hans` so
  any unsupported system language falls back to Chinese.

  Migrated surfaces in this round: menu bar items, Settings sidebar
  tab names + window title, the entire onboarding wizard, all
  Coordinator failure reasons, AppDelegate toasts, and the long-text
  confirmation NSAlert. The `Coordinator.axDeniedReason` sentinel
  switched to a key-based identifier (`axDeniedReasonKey`) so
  AppDelegate's match still works across locales. Three new
  `L10nTests` (48/48 total) lock the lookup contract.

  Not yet localized: Settings tab body content (provider / scenes /
  app-rules detail forms), tooltips, history-tab strings. These can
  follow incrementally without further plumbing changes — just add
  keys to both .strings files and replace string literals with
  `L10n.t(...)`.
- **Menu bar shows current shortcuts** — top of the dropdown now
  displays two read-only rows ("静默优化    ⌃⌥⇧K" / "场景面板    ⌃⌥⇧J")
  formatted via `Shortcut.description` from the live KeyboardShortcuts
  bindings. Updates immediately when the user rebinds in Settings →
  快捷键 via the library's `KeyboardShortcuts_shortcutByNameDidChange`
  notification. Rows are disabled NSMenuItems (no click handler, no
  `keyEquivalent`) so they read as informational and don't intercept
  the global hotkey while the menu is open.
- **History ledger** — every completed polish now persists to
  `~/Library/Application Support/com.kerf.app/history.json` as a
  `HistoryEntry` (UUID, timestamp, originalText, polishedText,
  sceneName, appBundleID, appDisplayName). `HistoryStore` caps at
  500 entries with newest-first LRU eviction and `OSAllocatedUnfairLock`
  for concurrent safety; atomic writes survive mid-write crashes.
  A new "历史" tab in Settings (sidebar icon `clock.arrow.circlepath`)
  shows a master-detail layout: chronological list on the left, full
  original/polished panes on the right with one-click copy + delete +
  clear-all-with-confirmation. `Coordinator.Event.completed` was
  extended to carry the texts + app context so AppDelegate can
  forward into `AppPreferences.appendHistory(...)`.
- **Sparkle auto-update (2.9.2)** — Sparkle.framework is embedded into
  `Kerf.app/Contents/Frameworks/` by `build-and-sign.sh`. EdDSA key
  pair generated once via `bin/generate_keys` (private key in Keychain
  `SUSignatureService`, public key in `Info.plist` under
  `SUPublicEDKey`). `UpdaterController` owns the
  `SPUStandardUpdaterController`; a "检查更新…" menu item runs an
  on-demand check, and the background scheduler polls every 24h
  (`SUEnableAutomaticChecks` + `SUScheduledCheckInterval`).
  `scripts/sign-dmg-for-sparkle.sh` produces the
  `<item sparkle:edSignature="...">` XML block to paste into
  `Resources/appcast.xml`. Release flow + appcast template documented
  in README "Cutting a release". Sparkle helpers (Autoupdate,
  Updater.app, Downloader.xpc, Installer.xpc) are individually re-signed
  before the outer .app gets sealed.
- Fixed two Sparkle-loading bugs surfaced during testing:
  - SwiftPM bakes only `@executable_path/` into the binary's
    `LC_RPATH`; the build script now appends
    `@executable_path/../Frameworks` via `install_name_tool` so dyld
    looks in the right place.
  - Hardened runtime's library validation refused to load
    `Sparkle.framework` because Kerf and Sparkle have independent
    ad-hoc signatures (no matching Team Identifier). A new
    `Resources/Kerf.entitlements` opts out with
    `com.apple.security.cs.disable-library-validation`.
- **First-launch onboarding wizard** — three-step modal shown the first
  time Kerf opens (`PreferencesStore.Keys.hasOnboarded` flag in
  UserDefaults, defaults to false). Welcome / Accessibility / Provider
  steps:
  - Welcome surfaces the `KerfBrandMark`, tagline, and a 3-bullet
    feature summary.
  - Accessibility step polls `AXIsProcessTrusted()` every 1.5s and
    flips a live status chip between "未授权" (amber) and "已授权"
    (emerald). Includes a one-tap "打开系统设置" deeplink and
    explicit "授权后请重启 Kerf" callout.
  - Provider step binds Base URL / Model / API Key directly to
    `AppPreferences`; "测试连接" fires a ping completion and renders a
    pass/fail chip with the friendly error message. "完成" flips the
    `hasOnboarded` flag so the window never reappears.
  Hosted by `OnboardingWindowController` in a plain `NSWindow` (same
  pattern as Settings — SwiftUI window scenes are flaky in accessory
  mode). Menu bar now has a "重新运行设置向导…" item to re-launch
  the wizard on demand.
- **DMG installer** — `scripts/package-dmg.sh` wraps `dist/Kerf.app` in
  a compressed UDZO disk image (`dist/Kerf-<version>.dmg`, ≈6 MB) with
  the conventional drag-to-Applications layout (`Kerf.app` + a symlink
  to `/Applications`). Version is read from `Info.plist` so the
  filename tracks releases automatically. Output is unsigned (ad-hoc
  certs can't sign DMGs) so end users still run `xattr -cr` after
  install — documented in README. Verified by `hdiutil verify`,
  mounting, and re-running `codesign --verify --deep` on the mounted
  bundle.
- **`.app` bundle + AppIcon** — `scripts/build-and-sign.sh` assembles
  `dist/Kerf.app` with the canonical macOS layout (`Contents/MacOS/Kerf`,
  `Contents/Info.plist`, `Contents/Resources/{AppIcon.icns,*.bundle}`),
  ad-hoc signs it (`codesign --sign -`), and strips the quarantine
  xattr. `Resources/AppIcon.iconset` holds the 10-size set rendered
  from `Assets/kerf-logo.png`; `iconutil` compiles them to
  `Resources/AppIcon.icns`. `Info.plist` flips `LSUIElement = true` so
  the bundled launch is a true accessory app (no Dock tile, no app
  switcher); the runtime `setActivationPolicy(.accessory)` call stays
  as a `swift run` dev-mode fallback.
- **`KerfResources` accessor** — wraps `Bundle.module` so the same code
  loads `kerf-logo.png` / `kerf-menubar.png` from
  `Contents/Resources/Kerf_KerfUI.bundle/` in production and from
  `.build/*/Kerf_KerfUI.bundle/` during `swift run`. Necessary because
  SwiftPM's generated `Bundle.module` probes the `.app` root, which
  `codesign --deep` rejects as "unsealed bundle root content".

### Changed
- **Rename: `Lathe` → `Kerf`** — package, modules, bundle ID
  (`com.lathe.app` → `com.kerf.app`), env-var prefix (`LATHE_*` → `KERF_*`),
  UserDefaults keys (`lathe.*` → `kerf.*`), Keychain service name, and
  every user-facing string. All 5 SwiftPM modules / targets / test targets
  renamed (`Sources/LatheApp` → `Sources/KerfApp` etc.). 45 tests still pass.
- **New brand mark** — full-color logo (Gemini-generated) bundled at
  `Sources/KerfUI/Resources/kerf-logo.png` and surfaced in the Settings
  sidebar (`KerfBrandMark` view, loads via `Bundle.module`). Menu bar
  status item prefers the bundled template glyph
  `Resources/kerf-menubar.png` (falls back to SF Symbol `sparkles`).

### Added
- **Menu bar pause toggle** — Hotkeys can now be temporarily silenced
  via the menu bar without unbinding them. Menu item label and status
  icon (`sparkles` ↔ `pause.circle.fill`) reflect state. Hotkeys stay
  registered with `KeyboardShortcuts` so settings are unaffected.
- **Per-app placeholder editor** — `AppRule` gained an
  `emptyPlaceholders: [String]` field, and the AppRulesTab editor
  surfaces it as a list with monospaced rows + an inline add row.
  `SensitiveApps.builtInPlaceholders` (e.g. Claude desktop's
  `"Type / for commands"`) remain as defaults; user-added strings layer
  on top via `SensitiveApps.setUserPlaceholders(_:)`, kept in sync from
  `AppPreferences` on init + on every edit.
- **`{num}` wildcard in `CorrectionEngine`** — Ports the OpenLess
  `correction.rs` semantics: literal patterns containing a single
  `{num}` placeholder match a run of Arabic digits or Chinese number
  characters (zero / one-through-ten / hundred / thousand /
  ten-thousand / hundred-million / `几` / `幾`, both simplified and
  traditional). 13 new unit tests cover prefix-only, suffix-only,
  compound Chinese numbers, malformed-rule inertness, and
  rule-ordering semantics.
- **`CHANGELOG.md`** and **`LICENSE`** (MIT).

### Fixed
- Persisted `AppRule` JSON without the new `emptyPlaceholders` field
  decodes cleanly (defaults to `[]`) thanks to a custom `init(from:)`.

## [0.1.0-alpha] — 2026-05-27

Initial commit. End-to-end macOS AI text polish loop.

### Highlights
- **Read path**: AX `kAXSelectedTextAttribute` (Tier 1) →
  Cmd+A + Cmd+C with UUID sentinel + clipboard restore state machine
  (Tier 2). Never reads `kAXValueAttribute` directly (placeholder
  bleed-through is real). Terminal-class bundle IDs are restricted to
  Tier 1 only to avoid grabbing the entire scrollback.
- **Polish path**: OpenAI-compatible chat completions (any provider:
  OpenAI, DeepSeek, Anthropic compat, Ark, Ollama, LM Studio, relay
  APIs). Non-streaming; `complete()` only — see README rationale.
- **Write path**: `Cmd+V` (selection preserved) or `Cmd+A → Cmd+V`
  (whole field) depending on read tier. Restore goes through
  `ClipboardRestoreCoordinator` (latest-id + content-match guards) so
  rapid double-firing of the hotkey doesn't corrupt the user's clipboard.
- **Coordinator state machine**: `idle → reading → polishing → writing
  → idle`. Length gates (`maxTextLength` hard cap, `confirmTextLength`
  soft NSAlert), Esc-cancel via global `NSEvent` keyDown monitor
  installed only during in-flight states, captured `AppContext` so
  AppRule routing survives any frontmost flip from UI affordances.
- **Settings**: 5 tabs (通用 / 模型 / 快捷键 / 应用规则 / 场景),
  custom flat Typeless-style layout — no card-on-card chrome, just
  hairline-divided rows; custom `KerfTextField` / `KerfStepper` /
  `KerfTextArea` / `KerfKeyChip` replace AppKit defaults. Sidebar
  with brand mark + nav + version footer. Settings hosted in a plain
  `NSWindow` (SwiftUI `Settings` scene's `showSettingsWindow:`
  selector doesn't work in accessory-policy menu-bar apps).
- **Scene panel**: nonactivating `NSPanel` with double-bezel vanta +
  onyx surface, emerald-tinted selection wash, keyboard nav
  (↑↓ / ↵ / 1-9 / esc), dismiss-on-resign-key.
- **Toast**: vantablack capsule with vibrancy backing, white text,
  SF Symbol icon badge, animated emerald conic-gradient ring during
  in-flight states. Persistent until replaced.
- **Keychain** integration for API keys (cached `actor` to avoid
  re-prompting the system permission dialog during a single dictation
  cycle). `PreferencesStore` for non-secret settings.
- **32 unit tests** — URLProtocol-stubbed LLM client (200/401/429/500
  + decoding edge cases), Coordinator state machine (empty/blocked/
  unauthorized/state-progression/re-entrant/length-threshold/confirm-
  handler paths), `ClipboardRestoreCoordinator` actor, `SentinelToken`,
  `PromptBuilder`, `CorrectionEngine` (literal substitution).

### Design decisions documented
- **No streaming**: write tier is whole-string Cmd+A+Cmd+V; streaming
  would interleave tokens with field state mid-paste, complicate undo,
  and force TIS input-source switching for CJK IMEs. Reliability wins.
- **AX value never read directly**: Claude desktop, VSCode, similar
  apps expose placeholder text via `kAXValueAttribute`. The Cmd+A+C
  sentinel round-trip is the only universal "is there real content?"
  signal. Mirrors OpenLess `selection.rs`.
- **Toast + ScenePanel stay dark always** (Kerf-identity surfaces).
  Settings respects system theme.

### Not in 0.1.0
- History pane _(added in Unreleased)_
- Per-app placeholder UI _(added in Unreleased)_
- `{num}` wildcard in CorrectionEngine _(added in Unreleased)_
- Menu bar pause toggle _(added in Unreleased)_
- Sparkle auto-update
- DMG packaging and ad-hoc signing script
- Proper Xcode `.app` bundle target with `LSUIElement = true` in
  Info.plist (currently sets `.accessory` activation policy at runtime)
- Onboarding wizard wired to first launch

[Unreleased]: https://example.com/kerf/compare/v0.1.0-alpha...HEAD
[0.1.0-alpha]: https://example.com/kerf/releases/tag/v0.1.0-alpha
