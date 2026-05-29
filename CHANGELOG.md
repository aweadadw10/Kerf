# Changelog

> [English](CHANGELOG.md) · [简体中文](CHANGELOG.zh-CN.md)

All notable changes to Kerf are documented here. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/) and the project
adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html)
once a `1.0.0` line is cut.

## [Unreleased]

### Added

- **Custom-instruction hotkey (⌃⌥⇧L)** — opens a centered translucent
  input box (same double-bezel look as the scene picker) where you type
  a one-off instruction; on confirm the AI polishes the current
  selection using that instruction as the scene. Enter submits,
  Shift+Enter inserts a newline, Esc cancels; the editor multi-lines.
  New `Coordinator.Trigger.customInstruction(String)` builds an
  ephemeral `Scene` from the typed text and rides the existing
  read → polish → write pipeline, so length gates, Esc-cancel, history,
  and toasts all apply. To avoid making you type an instruction only to
  discover the field was empty, Kerf does a **pre-read gate** at
  hotkey-fire time (the reliable Cmd+A+Cmd+C path, which works even in
  apps whose AX snapshot lies) and prompts up front when there's nothing
  to polish. The box **activates Kerf** while open so input-method and
  Dictation (voice) input route into the editor rather than the original
  field; the previous app is reactivated on submit/cancel. Rebindable in
  Settings → Shortcuts; shown in the menu bar. New test
  `test_custom_instruction_uses_typed_text_as_scene_and_polishes`.

### Fixed

- **Hotkey stopped firing after a while ("works the first few times,
  then never")** — the synthetic-event guard's hardware-modifier check
  was backed by an always-on `CGEventTap` at `kCGHIDEventTap`. macOS
  disables such taps (timeout / user-input) and the cached modifier
  state then froze at `[]`, so every real keypress afterwards was
  mis-classified as "modifiers not physically held" and dropped —
  permanently, until relaunch. Moving the tap to a dedicated thread and
  re-enabling on disable was not enough in practice. Replaced the tap
  entirely with an **on-demand `CGEventSource.flagsState(.hidSystemState)`
  query** at fire time: no tap to die, no background runloop, no
  staleness window, and it still reflects hardware-truth (synthetic
  session-level events don't alter the HID system state), so it keeps
  defeating spoofed-flag forgeries. `HardwareModifierTracker`'s public
  surface is unchanged.

- **HID-layer modifier check defeats spoofed-flag synthetic hotkey
  events** — an earlier session captured a `live=[.control,.option,.shift]`
  hotkey fire 71 ms before a `live=[.function]` event from the same
  source, proving an IME helper was calling `CGEventPost` with forged
  modifier flags. `looksSynthetic` consults the HID-truth modifier state
  (rejected fires log as `synthetic (HID)`); `NSEvent.modifierFlags`
  remains as a backup.

- **Hotkey guard against synthetic events** (predecessor of the HID
  fix) — reads the bound modifier set via
  `KeyboardShortcuts.getShortcut(for:)?.modifiers` and compares to
  `NSEvent.modifierFlags` at fire time. Drops fires where the bound
  modifiers aren't physically held. Still useful as fallback when the
  HID tap can't install.

- **250 ms hotkey debounce + live modifier logging** — log line
  written on every fire showing the live modifier state at that
  instant (`[hk] ⌃⌥⇧K fired — live modifiers=[.control, .option,
  .shift]`). Surfaces forged events for triage. Bursts arriving
  within 250 ms of each other (impossible for a human double-tap) are
  collapsed.

- **`<USER_INPUT>` tags around the actual polish target** —
  `PromptBuilder` wraps the real text in `<USER_INPUT>` …
  `</USER_INPUT>` after the scene instruction. Previously the
  separator was a bare `---` line, which let a one-character input
  (e.g. `哦`) get "polished" to the literal example output baked into
  the 日常润色 scene's `# 示例` block. Two new tests lock the
  framing (`test_user_input_is_wrapped_in_user_input_tags`,
  `test_user_input_preserved_verbatim_even_for_short_inputs`).

- **Universal binary** — `swift build --arch arm64 --arch x86_64` in
  `scripts/build-and-sign.sh`. An alpha tester on an Intel Mac saw
  Kerf launch silently fail: launchd rejects an architecture-mismatched
  binary without any user-visible error. Sparkle.framework was already
  universal; the main executable now matches.

- **`L10n.t(...)` no longer crashes on other people's machines** —
  i18n round 1 added `Sources/KerfData/Resources/` but the L10n
  façade called `NSLocalizedString(_, bundle: .module, ...)`. SwiftPM's
  generated `Bundle.module` accessor fatalErrors when its hardcoded
  developer build path (`/Users/<author>/code/ai/lathe/.build/...`)
  isn't present. `L10n.bundle` now probes
  `Bundle.main.url(forResource: "Kerf_KerfData", withExtension:
  "bundle")` first and only falls back to `.module` in `swift run` dev
  mode. Same pattern as `KerfResources.bundle`.

- **`reasoning_effort: "low"` instead of `"minimal"`** — captured an
  HTTP 400 from a Pydantic-validated relay rejecting `"minimal"` as
  not in the `low | medium | high` enum (it's a GPT-5-only addition).
  `low` is the broadly-supported minimum that still keeps reasoning
  budget at the floor.

- **Default request timeout 30 s → 60 s** — measured an OpenAI-
  compatible relay returning at ~1 token/s for `mimo-v2-flash` (total
  ~57 s for the full Kerf prompt). 30 s was tripping
  `LLMError.timeout` mid-response. 60 s lets slow upstreams complete;
  power users on direct endpoints (OpenAI / DeepSeek / Ark — typically
  1–3 s) can lower it via Settings → 模型.

- **Test-connection badge surfaces the real LLM error** — previous
  `catch { error.localizedDescription }` returned the generic Swift
  template "未能完成操作 (KerfServices.LLMError error N.)" for any
  case beyond `.unauthorized` / `.rateLimited` / `.timeout`. New
  `friendlyMessage(for: LLMError)` covers every case and splices
  `.badResponse` / `.network` / `.decoding` detail strings into the
  "AI 调用失败：%@" template. Badge widened to two lines + middle
  truncation + `.help(msg)` hover tooltip for very long server
  responses.

- **AppIcon + menubar template transparency** — qlmanage's SVG→PNG
  conversion baked in solid white backgrounds, so every pixel of
  `kerf-menubar.png` had alpha=255. `isTemplate = true` then tinted
  every pixel white, producing a solid white square in the menu bar
  instead of a glyph. Dock icon had the same family of issue: the
  Gemini logo was opaque to the edges, so macOS Sequoia/Tahoe didn't
  apply its squircle mask and the inner artwork showed through with
  the source PNG's gray background visible in the corners.
  `scripts/render-icons.py` redraws both shapes directly in PIL —
  true alpha-zero corners, dark gradient squircle for the dock, pure
  black tapered hexagon on transparent for the menu bar template.

- **Settings sidebar brand mark replaced with the new dock-icon
  artwork** — `kerf-logo.png` was still the 4.4 MB Gemini original
  with a light-gray background outside the inner squircle. Reuses the
  `render-icons.py` master so KerfBrandMark, the onboarding wizard,
  and the dock all share one visual identity. 30 KB after the swap.

### Added

- **Scene panel header opens Settings** — the count chip in the
  top-right of the scene picker is now a clickable gear button. New
  users had no obvious entry point to Settings besides the menu bar;
  the panel is the surface most users see most often.

- **LLM request/response logging** — `OpenAICompatibleClient` writes
  to `os.Logger(subsystem: "com.kerf.app", category: "LLM")` on every
  request: URL, model, body size, the three disable-thinking flag
  values (or `<not sent>`), elapsed wall-clock time, response size,
  output char count. Viewable live in Console.app or after the fact
  with `log show --process Kerf --predicate 'subsystem ==
  "com.kerf.app" AND category == "LLM"' --last 10m --info`. Body is
  safe to log (API key lives in the Authorization header, not JSON).

- **`scripts/probe-llm.py`** — stdlib-only Python script for
  self-service LLM latency triage. Reads the API key from Keychain
  (the same item Kerf uses), mirrors Kerf's request shape including
  the disable-thinking flags, reports TTFB / total per run and
  min/median/max over N runs. Flags: `--no-disable-thinking`,
  `--minimal` (skip preamble), `--base-url` / `--model`.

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
