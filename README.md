# Kerf

> [English](README.md) · [简体中文](README.zh-CN.md)

A native macOS menu-bar app that polishes text in any input field through your choice of LLM. Press a global hotkey, Kerf reads the focused field, sends it to the AI provider you configured, and writes the result back in place.

> **Status**: v0.1.0 alpha. End-to-end loop works (hotkey → AX/Cmd+C read → OpenAI-compatible polish → Cmd+V write), packaged as a signed `.app`, distributed via DMG, Sparkle auto-update wired with EdDSA-signed releases. UI ships in Simplified Chinese + English.

## Highlights

- **Three hotkeys**: ⌃⌥⇧K to silently polish with the default scene, ⌃⌥⇧J to pick a scene from a centered translucent panel, ⌃⌥⇧L to type a one-off custom instruction.
- **Any OpenAI-compatible provider**: OpenAI, DeepSeek, Anthropic via a compatible proxy, Ark / 火山方舟, One-API / NewAPI / OpenRouter, Ollama, LM Studio — all by tweaking Base URL + Model.
- **Per-app rules**: Each app can carry its own System Prompt and per-app placeholder strings (e.g. Claude desktop's "Type / for commands").
- **Polish history**: Every completed polish persists to disk; recover or copy any result later from Settings → History.
- **Keychain credentials**: API key never touches disk in plaintext.
- **Sparkle auto-update**: EdDSA-signed releases over GitHub Releases. Ad-hoc-signed app, still secure update channel.
- **Menu-bar only**: `LSUIElement = true`, no Dock tile. Pause toggle, current-shortcut visibility, "Re-run setup wizard…" all from the menu.

## Stack

- Swift 5.9, SwiftUI + AppKit, macOS 13 Ventura or newer
- [sindresorhus/KeyboardShortcuts](https://github.com/sindresorhus/KeyboardShortcuts) for global hotkey registration
- [Sparkle 2.x](https://sparkle-project.org/) for EdDSA-verified updates
- Security.framework for Keychain credential storage

## Modules

```
Sources/
├── KerfApp/        @main + AppDelegate (hotkeys, length-confirm NSAlert,
│                    Esc-cancel monitor, Sparkle controller)
├── KerfCore/       Platform primitives: Permissions, Hotkey, Context,
│                    Selection (TextReader), Clipboard (restore state
│                    machine), Insertion (TextWriter), SecureInput probe,
│                    SensitiveApps (terminal blocklist + placeholders)
├── KerfServices/   LLM (OpenAI-compatible + Claude stub), PromptBuilder,
│                    CorrectionEngine, Coordinator (state machine, length
│                    gates, AX preflight)
├── KerfData/       Models (AppRule / Scene / ProviderConfig / HistoryEntry),
│                    Storage (Keychain + Preferences + HistoryStore),
│                    L10n + Localizable.strings (en + zh-Hans)
└── KerfUI/         MenuBar, Settings (6 tabs), Onboarding wizard, ScenePanel,
                     Toast, KerfBrandMark, design tokens
```

## Build

```bash
swift build                        # compile all modules
swift test                         # 55 unit tests
swift run Kerf                     # quick dev launch (no .app bundle)
./scripts/build-and-sign.sh        # → dist/Kerf.app, ad-hoc signed
./scripts/package-dmg.sh           # → dist/Kerf-<version>.dmg
```

`build-and-sign.sh` produces a canonical `.app` bundle:

- `Contents/MacOS/Kerf` — release binary, hardened runtime, `LC_RPATH` patched to find `Sparkle.framework`
- `Contents/Info.plist` — `LSUIElement = true`, `SUFeedURL`, `SUPublicEDKey`, supported localizations
- `Contents/Resources/AppIcon.icns` — 10-size icon set from `Assets/kerf-logo.png`
- `Contents/Resources/Kerf_KerfUI.bundle` + `Contents/Resources/Kerf_KerfData.bundle` — SwiftPM resource bundles (logos + Localizable.strings). Runtime lookup goes through `KerfResources.bundle` so the same code path works in production and `swift run` dev mode.
- `Contents/Frameworks/Sparkle.framework` — embedded, individually re-signed (Autoupdate, Updater.app, Downloader.xpc, Installer.xpc)
- Ad-hoc signed with `--entitlements Resources/Kerf.entitlements` (library validation disabled so dyld loads the framework)

## Install

End-user flow:

1. Download `Kerf-X.Y.Z.dmg` from GitHub Releases.
2. Open the DMG and drag **Kerf** onto **Applications**.
3. Strip the quarantine xattr — Kerf is ad-hoc signed, so Gatekeeper otherwise refuses to launch:
   ```bash
   xattr -cr /Applications/Kerf.app
   ```
4. Launch from Spotlight or Applications. The first launch:
   - Triggers macOS's Accessibility prompt
   - Opens **System Settings → Privacy & Security → Accessibility** for you
   - Shows a three-step onboarding wizard (welcome → grant AX → configure API key)
5. **Quit Kerf completely and reopen it** once you've toggled the AX permission on. macOS doesn't apply AX grants to running processes.

## Configuring the AI provider

Configure via Settings → Provider, the onboarding wizard, or environment variables. Env vars override saved Settings values when present:

| Env var               | Default                          | Notes                                                  |
|-----------------------|----------------------------------|--------------------------------------------------------|
| `KERF_API_KEY`        | _(reads Keychain)_               | Bearer token sent in `Authorization`                   |
| `KERF_BASE_URL`       | `https://api.openai.com/v1`      | Root URL; `/chat/completions` is appended automatically |
| `KERF_MODEL`          | `gpt-4o-mini`                    | Model ID as your provider expects it                   |
| `KERF_TEMPERATURE`    | `0.3`                            | Sampling temperature                                   |
| `KERF_PROVIDER_NAME`  | `OpenAI`                         | Display label only                                     |

Examples:

```bash
# OpenAI
export KERF_API_KEY=sk-xxxxxxxx
swift run Kerf

# DeepSeek
export KERF_API_KEY=sk-deepseek-xxxx
export KERF_BASE_URL=https://api.deepseek.com/v1
export KERF_MODEL=deepseek-chat
swift run Kerf

# Local Ollama
export KERF_API_KEY=ollama      # any non-empty string; Ollama ignores it
export KERF_BASE_URL=http://localhost:11434/v1
export KERF_MODEL=llama3.2
swift run Kerf
```

## Using it

1. The Kerf glyph appears in the menu bar (no Dock tile).
2. Open any text input — Notes, Mail, Safari, VS Code, Cursor, Claude desktop, WeChat, Lark, etc.
3. Press **⌃⌥⇧K** to silently polish the current text.
4. Press **⌃⌥⇧J** to open the scene picker (centered translucent panel). Navigate with ↑↓ + Enter, or type `1`–`9` for a direct pick.
5. Press **⌃⌥⇧L** to open the custom-instruction box, type a one-off instruction (e.g. "translate to English", "make it more formal"), and press Return to polish — Shift+Return inserts a newline, Esc cancels. If nothing is selected/focused, Kerf prompts before opening the box.
6. While polishing, press **Esc** to cancel.
7. Review past polishes in Settings → History.

### Read & write tiers

| Tier                          | Mechanism                                                       | Where it works                                                       |
|-------------------------------|------------------------------------------------------------------|----------------------------------------------------------------------|
| AX selected                   | `kAXSelectedTextAttribute` — non-invasive                       | Anywhere AX exposes selection; preserves user's intent               |
| Cmd+A + Cmd+C with sentinel   | Simulated keys + clipboard restore state machine                | Universal fallback when user didn't pre-select; **not** in terminals |
| Terminal exception            | Tier 1 only                                                     | Terminal.app / iTerm2 / Warp / Ghostty — explicit selection required |
| Write                         | Cmd+V (selection-preserving) or Cmd+A → Cmd+V (whole-field)     | Mode picked based on which read tier succeeded                       |

### Watching the logs

`swift run Kerf` mirrors key events to stderr and the unified log (Console.app, subsystem `com.kerf.app`):

```
[provider] baseURL=https://api.openai.com/v1 model=gpt-4o-mini
[hotkey] Listening: silentOptimize=⌃⌥⇧K, scenePanel=⌃⌥⇧J, customInstruction=⌃⌥⇧L
[ax] Accessibility granted ✓
[state] → reading
[state] → polishing
[state] → writing
[state] → idle
[done] scene=Daily polish chars=42 result=inserted
```

## Cutting a release

```bash
# 1. Bump CFBundleShortVersionString + CFBundleVersion in Resources/Info.plist
# 2. Rebuild + repackage
./scripts/build-and-sign.sh
./scripts/package-dmg.sh

# 3. EdDSA-sign the DMG. Private key lives in the release machine's
#    Keychain (item SUSignatureService — generated once via
#    .build/artifacts/sparkle/Sparkle/bin/generate_keys).
./scripts/sign-dmg-for-sparkle.sh
# → prints the <item> XML; paste into Resources/appcast.xml

# 4. Commit appcast.xml, tag, and push.
git tag v0.1.0 && git push --tags
# Then upload dist/Kerf-X.Y.Z.dmg + Resources/appcast.xml to GitHub Releases.
```

Sparkle clients fetch `appcast.xml` from `SUFeedURL`, verify the `sparkle:edSignature` against the `SUPublicEDKey` baked into Info.plist, download the DMG, and install. Ad-hoc-signed apps still get a fully authenticated update channel this way.

## Design

Two surfaces have a deliberate dark Kerf identity (always dark, regardless of system theme):

- **Toast** — vantablack capsule with vibrancy backing, white text, SF Symbol icon badge, animated emerald conic-gradient ring while in flight.
- **ScenePanel** — double-bezel (vanta outer shell + onyx inner card), hairline borders, machined inset highlights, no drop shadows. Selection in emerald accent. Keyboard nav: ↑↓ / ↵ / 1–9 / esc.

The **Settings window** is flat and respects system theme — no nested cards, just hairline-separated rows in airy sections. Typeless / Linear / Things 3 lineage.

All design tokens live in `Sources/KerfUI/Design/KerfTokens.swift` (surface depths, accent emerald `#57D8AA`, motion curves).

## Why no streaming?

Considered and dropped. The write tier uses Cmd+A+Cmd+V on a fully-known polished string. Streaming would interleave tokens with field state mid-paste, producing flicker, complicating the Cmd+Z undo stack, and requiring temporary input-source switching for CJK IME compatibility. The simpler one-shot path is more reliable across the long tail of macOS apps Kerf targets.

## License

MIT — see [`LICENSE`](LICENSE). Release history in [`CHANGELOG.md`](CHANGELOG.md).
