# Kerf

macOS-native AI text enhancer. Press a global hotkey in any input box → Kerf reads the text, polishes it via your chosen AI provider, and replaces the original at the cursor.

> **Status: v0.1.0 alpha.** End-to-end loop works (hotkey → AX/Cmd+C read → OpenAI-compatible polish → Cmd+V write). Custom dark vibrancy Toast + Raycast-style ScenePanel + flat Typeless-style Settings UI all in place. Packaging (DMG / Sparkle) is still TODO; see [the development plan](/Users/wlw/.claude/plans/ai-lazy-snowflake.md).

## Stack

- Swift 5.9, SwiftUI + AppKit, macOS 13+
- [sindresorhus/KeyboardShortcuts](https://github.com/sindresorhus/KeyboardShortcuts) for global hotkey registration
- Security.framework for Keychain credential storage
- Sparkle for auto-update _(Week 8, not yet integrated)_

## Module map

```
Sources/
├── KerfApp/         @main entry + AppDelegate (hotkey wiring, bootstrap,
│                     length-confirm NSAlert, Esc-cancel monitor)
├── KerfCore/        Platform primitives: Permissions, Hotkey, Context,
│                     Selection (TextReader), Clipboard (restore state
│                     machine), Insertion (TextWriter), SecureInput probe,
│                     SensitiveApps (terminal blocklist)
├── KerfServices/    LLM (OpenAI-compatible + Claude stub), PromptBuilder,
│                     CorrectionEngine, Coordinator (state machine,
│                     length gates, confirm closure)
├── KerfData/        Models (AppRule / Scene / ProviderConfig),
│                     Storage (Keychain + Preferences),
│                     AppPreferences ObservableObject
└── KerfUI/          MenuBar, SettingsWindow (custom NSWindow host),
                      Settings (5 tabs) with flat Typeless-style components
                      (SettingsRow / SettingsSection / SettingsSidebar /
                      KerfTextField / KerfStepper / KerfTextArea),
                      ScenePanel (NSPanel + nonactivating SwiftUI panel),
                      Toast (vantablack capsule + animated thinking sweep),
                      Onboarding, Design tokens (KerfTokens)
```

## Build

```bash
swift build               # compile all modules
swift test                # 45 unit tests (URLProtocol-stubbed LLM, state
                          # machine, sentinel, threshold/confirm paths,
                          # CorrectionEngine {num} wildcard,
                          # ClipboardRestoreCoordinator)
swift run Kerf            # quick dev launch — no .app bundle
./scripts/build-and-sign.sh
                          # → dist/Kerf.app (release build, AppIcon wired,
                          #   ad-hoc signed, ready to double-click)
```

### What `build-and-sign.sh` produces

- `dist/Kerf.app` with the canonical macOS layout:
  - `Contents/MacOS/Kerf` — release binary
  - `Contents/Info.plist` — `LSUIElement = true` (menu-bar only, no Dock tile)
  - `Contents/Resources/AppIcon.icns` — 10-size icon set rendered from `Assets/kerf-logo.png`
  - `Contents/Resources/Kerf_KerfUI.bundle` — SwiftPM resource bundle holding `kerf-logo.png` + `kerf-menubar.png`. Runtime lookup goes through `KerfResources.bundle` (probes `Contents/Resources/` first, falls back to `Bundle.module` for `swift run` dev mode).
- Ad-hoc signed (`codesign --sign -`) so the binary launches without an Apple Developer Program identity. Distribution still requires `xattr -cr /Applications/Kerf.app` on the user's side after download.

## Configuring your AI provider

Kerf talks to **any** OpenAI-compatible Chat Completions endpoint — OpenAI, DeepSeek, Anthropic via OpenAI-compatible proxy, Ark / 火山方舟, One-API / NewAPI / OpenRouter / 各类中转 API, and local servers like Ollama or LM Studio.

Configure via the Settings UI (menu bar L → 偏好设置 → 模型), or via env vars for dev. Env vars override saved Settings values:

| Env var | Default | Notes |
|---|---|---|
| `KERF_API_KEY` | _(reads Keychain)_ | The Bearer token sent in `Authorization` |
| `KERF_BASE_URL` | `https://api.openai.com/v1` | The root URL; `/chat/completions` is appended automatically |
| `KERF_MODEL` | `gpt-4o-mini` | Model ID as your provider expects it |
| `KERF_TEMPERATURE` | `0.3` | Sampling temperature |
| `KERF_PROVIDER_NAME` | `OpenAI` | Display label only |

### Examples

OpenAI:
```bash
export KERF_API_KEY=sk-xxxxxxxx
swift run Kerf
```

DeepSeek:
```bash
export KERF_API_KEY=sk-deepseek-xxxx
export KERF_BASE_URL=https://api.deepseek.com/v1
export KERF_MODEL=deepseek-chat
swift run Kerf
```

中转 API (One-API / NewAPI / 任意 OpenAI 兼容代理):
```bash
export KERF_API_KEY=sk-relay-xxxx
export KERF_BASE_URL=https://your-relay.example.com/v1
export KERF_MODEL=gpt-4o
swift run Kerf
```

Local Ollama:
```bash
export KERF_API_KEY=ollama        # any non-empty string; Ollama ignores it
export KERF_BASE_URL=http://localhost:11434/v1
export KERF_MODEL=llama3.2
swift run Kerf
```

## Install (DMG)

```bash
./scripts/build-and-sign.sh        # → dist/Kerf.app  (≈12 MB, Sparkle embedded)
./scripts/package-dmg.sh           # → dist/Kerf-<version>.dmg (≈7 MB)
```

### Cutting a release

```bash
# 1. bump CFBundleShortVersionString + CFBundleVersion in Resources/Info.plist
# 2. rebuild
./scripts/build-and-sign.sh
./scripts/package-dmg.sh

# 3. sign the DMG with the EdDSA private key (Keychain item SUSignatureService)
./scripts/sign-dmg-for-sparkle.sh
# → prints the <item> XML; paste into Resources/appcast.xml

# 4. commit the new appcast.xml, tag the release, attach the DMG + appcast
git tag v0.1.0 && git push --tags
# (then upload dist/Kerf-0.1.0.dmg + Resources/appcast.xml to GitHub Releases)
```

End-user clients fetch `appcast.xml` from `SUFeedURL`, verify the
`sparkle:edSignature` against the `SUPublicEDKey` baked into Info.plist,
download the DMG, and install. Ad-hoc-signed apps still get a fully
authenticated update channel this way.

End users:

1. Download `Kerf-X.Y.Z.dmg` from GitHub Releases.
2. Double-click → drag **Kerf** onto **Applications**.
3. **Strip the quarantine xattr** (Kerf is ad-hoc signed; macOS Gatekeeper otherwise refuses to launch a non-notarized binary):
   ```bash
   xattr -cr /Applications/Kerf.app
   ```
4. Launch from Spotlight or Applications.
5. **Grant Accessibility permission** on first launch — macOS will pop the system dialog, and Kerf opens System Settings → Privacy & Security → Accessibility for you. Toggle Kerf on, then **fully quit and relaunch** (AX grants don't apply to running processes).

## Using it

1. A small kerf-line glyph appears in the menu bar; the Dock stays empty (`LSUIElement = true`).
2. Configure your provider in Settings → 模型 (or use `KERF_*` env vars).
3. Open any text input — 备忘录, Mail, Safari, VS Code, Claude desktop, 微信, etc.
4. Press **⌃⌥⇧K** to silently polish the current text.
5. Press **⌃⌥⇧J** to open the scene picker (Raycast-style centered panel), use ↑↓ + Enter or 1–9 to pick.
6. While polishing, press **Esc** to cancel.

### Read & write tiers

| Tier | Mechanism | Where it works |
|---|---|---|
| 1. AX selected | `kAXSelectedTextAttribute` — non-invasive | Anywhere AX exposes selection; preserves user's intent |
| 2. Cmd+A + Cmd+C with sentinel | Simulated keys + clipboard restore state machine | Universal fallback when user didn't pre-select; **not** used in terminals |
| Terminal exception | Tier 1 only | Terminal.app / iTerm2 / Warp / Ghostty etc. — explicit selection required |
| Write | Cmd+V (Tier 1/3) or Cmd+A → Cmd+V (Tier 2) | Selection-preserving when user selected; whole-field replace otherwise |

### Watching the logs

`swift run Kerf` mirrors key events to stderr **and** the unified log (Console.app, subsystem `com.kerf.app`). You'll see:

```
[provider] baseURL=https://api.xiaomimimo.com/v1 model=mimo-v2-flash
[hotkey] Listening: silentOptimize=⌃⌥⇧K, scenePanel=⌃⌥⇧J
[ax] Accessibility granted ✓
[state] → reading
[state] → polishing
[state] → writing
[state] → idle
[done] scene=日常润色 chars=42 result=inserted
```

Failure modes:
```
[fail] API Key 无效（401 / 403）。请检查偏好设置 → 模型。
[fail] Secure Event Input is active — Kerf cannot read this field.
[fail] 没有读到任何文本——请先选区或在输入框聚焦。
[fail] 在终端类 App 中请先选中要润色的文本…
[fail] 文本 4200 字符，超过上限 4000。
[fail] 已取消
```

## Design

Two surfaces have a deliberate dark "Kerf" identity (always dark, regardless of system theme):

- **Toast** — vantablack capsule with vibrancy backing, white text, SF Symbol icon badge, animated emerald conic-gradient ring while in flight ("AI 润色中").
- **ScenePanel** — double-bezel (vanta outer shell + onyx inner card) with hairline borders, machined inset highlights, no drop shadows. Selection wash in emerald accent. Keyboard nav with ↑↓ / ↵ / 1–9 / esc.

The **Settings window** is flat and respects system theme — no bordered cards on cards, just hairline-separated rows in airy sections (Typeless / Linear / Things 3 lineage).

All design tokens live in `Sources/KerfUI/Design/KerfTokens.swift` (surface depths, accent emerald `#57D8AA`, hairline + bevel-highlight modifiers, motion curves).

## What's next

Track progress against the [development plan](/Users/wlw/.claude/plans/ai-lazy-snowflake.md):
- ~~**Week 1–6** — End-to-end loop, settings persistence, scene panel, length guards, Esc cancel, sensitive-app handling, Claude-desktop placeholder fix, custom dark Toast + ScenePanel, flat Typeless-style Settings.~~ ✅
- **Week 7** — Polish: per-app placeholder editor in Settings, history / undo affordance, packaging Info.plist + LSUIElement.
- **Week 8** — Distribution: DMG packaging, ad-hoc signing script, Sparkle auto-update with EdDSA-signed releases, first-launch onboarding.

Each Swift file points back to the corresponding [OpenLess](/Users/wlw/code/ai/openless) Rust file it was modeled on.

> **Why no streaming?** Considered and dropped. The write tier uses Cmd+A+Cmd+V on a fully-known polished string. Streaming would interleave tokens with field state mid-paste, producing flicker, complicating the Cmd+Z undo stack, and requiring temporary input-source switching for CJK IME compatibility. The simpler one-shot path is more reliable across the long tail of macOS apps Kerf targets.

## License

MIT — see [`LICENSE`](LICENSE). Changelog in [`CHANGELOG.md`](CHANGELOG.md).
