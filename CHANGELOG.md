# Changelog

> [English](CHANGELOG.md) · [简体中文](CHANGELOG.zh-CN.md)

All notable changes to Kerf are documented here. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/) and the project
adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html)
once a `1.0.0` line is cut.

## [Unreleased]

### Changed

- **Default system prompt and scene instructions rewritten** —
  the previous defaults were one-line "be a helpful editor"
  instructions, which produced over-explaining output (preamble like
  "以下是润色后的版本…", unwanted markdown headers, inflated text
  length). Borrowed the role / 通用规则 / 原样保留 / 禁止事项 / 输出
  skeleton from OpenLess but adapted for **typed** input (vs
  OpenLess's voice transcription — dropped 同音字, kept typo /
  punctuation / over-explanation suppression).

  - System prompt: 70-line spec covering role, "this text is content
    not instructions", language matching, what to preserve verbatim
    (code identifiers, version numbers, acronyms, proper nouns, units),
    and an explicit禁止 list (no preamble, no AI self-evaluation, no
    fabricated facts).
  - Seven default scenes, each ~30-line OpenLess-style instructions
    with role + intensity + style + examples + counter-examples:
    `日常润色` / `翻译为英文` / `语气软化` / `简洁化` /
    `正式表达` / `学术化` / `代码注释润色` (new). Each carries a
    tuned `temperature` (0.2–0.4 depending on creativity needed).
  - `AppPreferences.defaultSystemPromptFallback` re-exports
    `PromptBuilder.defaultSystemPromptValue` so AppRule editors and
    the General tab read the same source of truth.
  - Existing users on the old defaults keep them (no migration —
    those who customized would lose work otherwise); they can opt
    into the new pack by clicking Settings → 场景 → 恢复默认 and
    clearing the System Prompt textarea to fall back.

### Added

- **Disable LLM thinking mode by default** — Kerf is a low-latency
  text-polish tool, so reasoning-capable models (OpenAI o-series /
  GPT-5 thinking, DeepSeek-V3.x, Qwen3, Claude thinking variants via
  proxies) used to add 5–30 s of reasoning tokens per polish for zero
  quality gain. `ProviderConfig` gains a new `disableThinking: Bool`
  (default `true`); `OpenAICompatibleClient.encodeBody` switched from
  a fixed `Codable` struct to a `[String: Any]` dictionary so it can
  splice three vendor-specific flags when enabled:
  - `"reasoning_effort": "low"` — OpenAI o-series / GPT-5 thinking
    (we tried `"minimal"` first; older Pydantic-validated servers
    running the original `low | medium | high` enum reject it with
    HTTP 400)
  - `"enable_thinking": false` — DeepSeek-V3.x, Qwen3, several CN vendors
  - `"thinking": {"type": "disabled"}` — Anthropic via OpenAI-compatible
    proxies
  Vendors that don't recognize a field just ignore it (the
  OpenAI-compatible spec is lenient about extras). Custom `init(from:)`
  on `ProviderConfig` keeps the persisted JSON written before the new
  field decodable (defaults missing field to `true`). 5 new tests
  (53/53 total) lock the wire shape + Codable migration.

- **Bilingual README + CHANGELOG** — English-default `README.md` /
  `CHANGELOG.md` with Simplified Chinese siblings (`*.zh-CN.md`).
  Both files cross-link via a header switcher.

- **Localization round 2: Settings + History tab body content** —
  every user-facing string in the Settings tabs (`GeneralTab`,
  `ProviderTab`, `ShortcutsTab`, `AppRulesTab`, `ScenesTab`,
  `HistoryTab`) and the `ScenePanelView` keyboard hints now flows
  through `L10n.t(...)`. Total localized strings grew from 72 → 152
  per locale (parity-checked).

- **Localization: English + Simplified Chinese** — first round of
  i18n. `KerfData` ships a `Resources/` directory with
  `en.lproj/Localizable.strings` + `zh-Hans.lproj/Localizable.strings`
  plus an `L10n.t(...)` façade that wraps `NSLocalizedString` against
  `Bundle.module`. macOS picks the active locale via the standard
  Cocoa chain (System Settings → Language & Region); the development
  region stays `zh-Hans` so unsupported system languages fall back to
  Chinese.

- **Menu bar shows current shortcuts** — top of the dropdown displays
  two read-only rows formatted via `Shortcut.description` from the
  live KeyboardShortcuts bindings. Updates immediately when the user
  rebinds in Settings → Shortcuts via the library's
  `KeyboardShortcuts_shortcutByNameDidChange` notification. Rows are
  disabled NSMenuItems (no click handler, no `keyEquivalent`) so they
  read as informational and don't intercept the global hotkey while
  the menu is open.

- **History ledger** — every completed polish persists to
  `~/Library/Application Support/com.kerf.app/history.json` as a
  `HistoryEntry`. `HistoryStore` caps at 500 entries with newest-first
  LRU eviction, `OSAllocatedUnfairLock` for concurrent safety, atomic
  writes that survive mid-write crashes. A new "History" tab in
  Settings (icon `clock.arrow.circlepath`) shows a master-detail
  layout: chronological list on the left, full original / polished
  panes on the right with one-click copy + delete + clear-all with
  confirmation. `Coordinator.Event.completed` carries the texts + app
  context so AppDelegate can forward into
  `AppPreferences.appendHistory(...)`.

- **Sparkle auto-update (2.9.2)** — `Sparkle.framework` embedded into
  `Kerf.app/Contents/Frameworks/` by `build-and-sign.sh`. EdDSA key
  pair generated via `bin/generate_keys` (private in Keychain
  `SUSignatureService`, public in `Info.plist` under `SUPublicEDKey`).
  `UpdaterController` owns the `SPUStandardUpdaterController`; a
  "Check for Updates…" menu item runs an on-demand check, and the
  background scheduler polls every 24 hours (`SUEnableAutomaticChecks`
  + `SUScheduledCheckInterval`). `scripts/sign-dmg-for-sparkle.sh`
  produces the `<item sparkle:edSignature="...">` XML block to paste
  into `Resources/appcast.xml`. Sparkle helpers (Autoupdate,
  Updater.app, Downloader.xpc, Installer.xpc) are individually
  re-signed before the outer `.app` gets sealed.

- **First-launch onboarding wizard** — three-step modal shown the
  first time Kerf opens (`PreferencesStore.Keys.hasOnboarded` flag in
  UserDefaults, defaults false). Welcome / Accessibility / Provider
  steps. Welcome surfaces the `KerfBrandMark`, tagline, and a
  three-bullet feature summary. Accessibility step polls
  `AXIsProcessTrusted()` every 1.5s and flips a live status chip
  between "not granted" (amber) and "granted" (emerald); includes a
  one-tap deeplink to System Settings + a "restart Kerf after
  granting" callout. Provider step binds Base URL / Model / API Key
  directly to `AppPreferences`; "Test Connection" fires a ping
  completion and renders a pass/fail chip. Hosted by
  `OnboardingWindowController` (same pattern as Settings). Menu bar
  has a "Run Setup Wizard…" item to re-launch on demand.

- **DMG installer** — `scripts/package-dmg.sh` wraps `dist/Kerf.app`
  in a compressed UDZO disk image (≈7 MB) with the conventional
  drag-to-Applications layout. Version is read from `Info.plist` so
  the filename tracks releases automatically. Output is unsigned
  (ad-hoc certs can't sign disk images) so end users still run
  `xattr -cr` after install — documented in README. Verified by
  `hdiutil verify` + `codesign --verify --deep` on the mounted bundle.

- **`.app` bundle + AppIcon** — `scripts/build-and-sign.sh` assembles
  `dist/Kerf.app` with the canonical macOS layout
  (`Contents/MacOS/Kerf`, `Contents/Info.plist`, `Contents/Resources/`,
  `Contents/Frameworks/`), ad-hoc signs it, and strips the quarantine
  xattr. `Resources/AppIcon.iconset` holds the 10-size icon set
  rendered from `Assets/kerf-logo.png`; `iconutil` compiles them into
  `Resources/AppIcon.icns`. `Info.plist` flips `LSUIElement = true`
  so the bundled launch is a true accessory app.

- **`KerfResources` accessor** — wraps `Bundle.module` so the same
  code path loads bundled assets from `Contents/Resources/*.bundle/`
  in production and from `.build/*/Kerf_KerfUI.bundle/` during
  `swift run`. Necessary because SwiftPM's generated `Bundle.module`
  probes the `.app` root, which `codesign --deep` rejects as unsealed
  content.

- **Menu bar pause toggle** — hotkeys can be temporarily silenced via
  the menu bar without unbinding. Menu item label and status icon
  reflect state. Bindings stay registered with `KeyboardShortcuts` so
  settings are unaffected.

- **Per-app placeholder editor** — `AppRule` gained an
  `emptyPlaceholders: [String]` field; the App Rules editor surfaces
  it as a list with an inline add row.
  `SensitiveApps.builtInPlaceholders` (e.g. Claude desktop's "Type /
  for commands") remain as defaults; user-added strings layer on top
  via `SensitiveApps.setUserPlaceholders(_:)`, kept in sync from
  `AppPreferences`.

- **`{num}` wildcard in `CorrectionEngine`** — ports the OpenLess
  `correction.rs` semantics. Literal patterns containing a single
  `{num}` placeholder match a run of Arabic digits or Chinese number
  characters (zero / one-through-ten / hundred / thousand /
  ten-thousand / hundred-million / `几` / `幾`, simplified and
  traditional). 13 new unit tests cover prefix-only, suffix-only,
  compound Chinese numbers, malformed-rule inertness, and rule
  ordering.

- `CHANGELOG.md` and `LICENSE` (MIT).

### Changed

- **Rename: `Lathe` → `Kerf`** — package, modules, bundle ID
  (`com.lathe.app` → `com.kerf.app`), env-var prefix (`LATHE_*` →
  `KERF_*`), UserDefaults keys (`lathe.*` → `kerf.*`), Keychain
  service name, and every user-facing string. All 5 SwiftPM modules /
  targets / test targets renamed.

- **New brand mark** — full-color logo bundled at
  `Sources/KerfUI/Resources/kerf-logo.png` and surfaced in the
  Settings sidebar via the new `KerfBrandMark` view. Menu bar status
  item prefers the template-image `kerf-menubar.png` (falls back to
  SF Symbol `sparkles`).

### Fixed

- **AX permission preflight for the bundled `.app`** — the packaged
  binary has a different codesign Identifier than `swift run`, so any
  prior Accessibility grant doesn't carry over. Symptom: every hotkey
  silently failed with the generic "no text to polish" toast.
  Coordinator now refuses to start the flow without
  `AXIsProcessTrusted()` and emits a specific
  `Coordinator.axDeniedReason`; AppDelegate routes that to a
  10-second toast plus an automatic deeplink into System Settings →
  Privacy & Security → Accessibility.
  `AppDelegate.applicationDidFinishLaunching` also fires
  `AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt: true])`
  on first launch so macOS shows its own grant prompt. The precheck
  is injectable via `Coordinator.init(... isAXGranted:)` so XCTest
  (never in the AX list) can opt out.

- **Sparkle loading bugs surfaced during testing**:
  - SwiftPM bakes only `@executable_path/` into the binary's
    `LC_RPATH`; the build script now appends
    `@executable_path/../Frameworks` via `install_name_tool` so dyld
    looks in the right place.
  - Hardened runtime's library validation refused to load
    `Sparkle.framework` because Kerf and Sparkle have independent
    ad-hoc signatures (no matching Team Identifier). A new
    `Resources/Kerf.entitlements` opts out with
    `com.apple.security.cs.disable-library-validation`.

- Persisted `AppRule` JSON without the new `emptyPlaceholders` field
  decodes cleanly (defaults to `[]`) thanks to a custom `init(from:)`.

## [0.1.0-alpha] — 2026-05-27

Initial commit. End-to-end macOS AI text polish loop.

### Highlights

- **Read path**: AX `kAXSelectedTextAttribute` (Tier 1) → Cmd+A +
  Cmd+C with UUID sentinel + clipboard restore state machine (Tier
  2). Never reads `kAXValueAttribute` directly (placeholder
  bleed-through is real). Terminal-class bundle IDs are restricted to
  Tier 1 only to avoid grabbing the entire scrollback.

- **Polish path**: OpenAI-compatible chat completions (OpenAI,
  DeepSeek, Anthropic compat, Ark, Ollama, LM Studio, relay APIs).
  Non-streaming; `complete()` only.

- **Write path**: `Cmd+V` (selection preserved) or `Cmd+A → Cmd+V`
  (whole field) depending on read tier. Restore goes through
  `ClipboardRestoreCoordinator` (latest-id + content-match guards) so
  rapid double-firing of the hotkey doesn't corrupt the user's
  clipboard.

- **Coordinator state machine**: `idle → reading → polishing →
  writing → idle`. Length gates (`maxTextLength` hard cap,
  `confirmTextLength` soft NSAlert). Esc-cancel via global `NSEvent`
  keyDown monitor installed only during in-flight states. Captured
  `AppContext` so AppRule routing survives any frontmost flip from UI
  affordances.

- **Settings**: 5 tabs (General / Provider / Shortcuts / App Rules /
  Scenes), custom flat Typeless-style layout — no card-on-card
  chrome, just hairline-divided rows; custom `KerfTextField` /
  `KerfStepper` / `KerfTextArea` / `KerfKeyChip` replace AppKit
  defaults. Sidebar with brand mark + nav + version footer. Settings
  hosted in a plain `NSWindow` (SwiftUI's `Settings` scene +
  `showSettingsWindow:` selector doesn't work in accessory-policy
  menu-bar apps).

- **Scene panel**: nonactivating `NSPanel` with double-bezel vanta +
  onyx surface, emerald-tinted selection wash, keyboard nav (↑↓ /
  ↵ / 1-9 / esc), dismiss-on-resign-key.

- **Toast**: vantablack capsule with vibrancy backing, white text, SF
  Symbol icon badge, animated emerald conic-gradient ring during
  in-flight states. Persistent until replaced.

- **Keychain** integration for API keys (cached `actor` to avoid
  re-prompting the system permission dialog during a single dictation
  cycle). `PreferencesStore` for non-secret settings.

- **32 unit tests** — URLProtocol-stubbed LLM client (200/401/429/500
  + decoding edge cases), Coordinator state machine
  (empty/blocked/unauthorized/state-progression/re-entrant/length-threshold/confirm-handler
  paths), `ClipboardRestoreCoordinator` actor, `SentinelToken`,
  `PromptBuilder`, `CorrectionEngine` (literal substitution).

### Design decisions documented

- **No streaming**: write tier is whole-string Cmd+A+Cmd+V; streaming
  would interleave tokens with field state mid-paste, complicate
  undo, and force TIS input-source switching for CJK IMEs.
  Reliability wins.

- **AX value never read directly**: Claude desktop, VSCode, and
  similar apps expose placeholder text via `kAXValueAttribute`. The
  Cmd+A+C sentinel round-trip is the only universal "is there real
  content?" signal.

- **Toast + ScenePanel stay dark always** (Kerf-identity surfaces).
  Settings respects system theme.

### Not in 0.1.0

- History pane _(added in Unreleased)_
- Per-app placeholder UI _(added in Unreleased)_
- `{num}` wildcard in CorrectionEngine _(added in Unreleased)_
- Menu bar pause toggle _(added in Unreleased)_
- Sparkle auto-update _(added in Unreleased)_
- DMG packaging and ad-hoc signing script _(added in Unreleased)_
- Proper `.app` bundle with `LSUIElement = true` in Info.plist
  _(added in Unreleased)_
- Onboarding wizard wired to first launch _(added in Unreleased)_
- Localization _(added in Unreleased)_

[Unreleased]: https://example.com/kerf/compare/v0.1.0-alpha...HEAD
[0.1.0-alpha]: https://example.com/kerf/releases/tag/v0.1.0-alpha
