# Lathe

macOS-native AI text enhancer. Press a global hotkey in any input box → Lathe reads the text, polishes it via your chosen AI provider, and replaces the original at the cursor.

> **Status: v0.1.0 alpha.** End-to-end loop works (hotkey → AX/Cmd+C read → OpenAI-compatible polish → Cmd+V write). Custom dark vibrancy Toast + Raycast-style ScenePanel + flat Typeless-style Settings UI all in place. Packaging (DMG / Sparkle) is still TODO; see [the development plan](/Users/wlw/.claude/plans/ai-lazy-snowflake.md).

## Stack

- Swift 5.9, SwiftUI + AppKit, macOS 13+
- [sindresorhus/KeyboardShortcuts](https://github.com/sindresorhus/KeyboardShortcuts) for global hotkey registration
- Security.framework for Keychain credential storage
- Sparkle for auto-update _(Week 8, not yet integrated)_

## Module map

```
Sources/
├── LatheApp/         @main entry + AppDelegate (hotkey wiring, bootstrap,
│                     length-confirm NSAlert, Esc-cancel monitor)
├── LatheCore/        Platform primitives: Permissions, Hotkey, Context,
│                     Selection (TextReader), Clipboard (restore state
│                     machine), Insertion (TextWriter), SecureInput probe,
│                     SensitiveApps (terminal blocklist)
├── LatheServices/    LLM (OpenAI-compatible + Claude stub), PromptBuilder,
│                     CorrectionEngine, Coordinator (state machine,
│                     length gates, confirm closure)
├── LatheData/        Models (AppRule / Scene / ProviderConfig),
│                     Storage (Keychain + Preferences),
│                     AppPreferences ObservableObject
└── LatheUI/          MenuBar, SettingsWindow (custom NSWindow host),
                      Settings (5 tabs) with flat Typeless-style components
                      (SettingsRow / SettingsSection / SettingsSidebar /
                      LatheTextField / LatheStepper / LatheTextArea),
                      ScenePanel (NSPanel + nonactivating SwiftUI panel),
                      Toast (vantablack capsule + animated thinking sweep),
                      Onboarding, Design tokens (LatheTokens)
```

## Build

```bash
swift build               # compile all modules
swift test                # 32 unit tests (URLProtocol-stubbed LLM, state
                          # machine, sentinel, threshold/confirm paths,
                          # ClipboardRestoreCoordinator)
swift run Lathe           # launch the menu-bar app
```

## Configuring your AI provider

Lathe talks to **any** OpenAI-compatible Chat Completions endpoint — OpenAI, DeepSeek, Anthropic via OpenAI-compatible proxy, Ark / 火山方舟, One-API / NewAPI / OpenRouter / 各类中转 API, and local servers like Ollama or LM Studio.

Configure via the Settings UI (menu bar L → 偏好设置 → 模型), or via env vars for dev. Env vars override saved Settings values:

| Env var | Default | Notes |
|---|---|---|
| `LATHE_API_KEY` | _(reads Keychain)_ | The Bearer token sent in `Authorization` |
| `LATHE_BASE_URL` | `https://api.openai.com/v1` | The root URL; `/chat/completions` is appended automatically |
| `LATHE_MODEL` | `gpt-4o-mini` | Model ID as your provider expects it |
| `LATHE_TEMPERATURE` | `0.3` | Sampling temperature |
| `LATHE_PROVIDER_NAME` | `OpenAI` | Display label only |

### Examples

OpenAI:
```bash
export LATHE_API_KEY=sk-xxxxxxxx
swift run Lathe
```

DeepSeek:
```bash
export LATHE_API_KEY=sk-deepseek-xxxx
export LATHE_BASE_URL=https://api.deepseek.com/v1
export LATHE_MODEL=deepseek-chat
swift run Lathe
```

中转 API (One-API / NewAPI / 任意 OpenAI 兼容代理):
```bash
export LATHE_API_KEY=sk-relay-xxxx
export LATHE_BASE_URL=https://your-relay.example.com/v1
export LATHE_MODEL=gpt-4o
swift run Lathe
```

Local Ollama:
```bash
export LATHE_API_KEY=ollama        # any non-empty string; Ollama ignores it
export LATHE_BASE_URL=http://localhost:11434/v1
export LATHE_MODEL=llama3.2
swift run Lathe
```

## Using it

1. Launch (`swift run Lathe`). A small "L" appears in the menu bar; the Dock stays empty.
2. **Grant Accessibility permission** on first launch. macOS prompts — open System Settings → Privacy & Security → Accessibility and tick the running Lathe binary. **Restart the app afterwards** (AX permissions don't apply to running processes).
3. Configure your provider in Settings → 模型 (or use `LATHE_*` env vars).
4. Open any text input — 备忘录, Mail, Safari, VS Code, Claude desktop, 微信, etc.
5. Press **⌃⌥⇧K** to silently polish the current text.
6. Press **⌃⌥⇧J** to open the scene picker (Raycast-style centered panel), use ↑↓ + Enter or 1–9 to pick.
7. While polishing, press **Esc** to cancel.

### Read & write tiers

| Tier | Mechanism | Where it works |
|---|---|---|
| 1. AX selected | `kAXSelectedTextAttribute` — non-invasive | Anywhere AX exposes selection; preserves user's intent |
| 2. Cmd+A + Cmd+C with sentinel | Simulated keys + clipboard restore state machine | Universal fallback when user didn't pre-select; **not** used in terminals |
| Terminal exception | Tier 1 only | Terminal.app / iTerm2 / Warp / Ghostty etc. — explicit selection required |
| Write | Cmd+V (Tier 1/3) or Cmd+A → Cmd+V (Tier 2) | Selection-preserving when user selected; whole-field replace otherwise |

### Watching the logs

`swift run Lathe` mirrors key events to stderr **and** the unified log (Console.app, subsystem `com.lathe.app`). You'll see:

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
[fail] Secure Event Input is active — Lathe cannot read this field.
[fail] 没有读到任何文本——请先选区或在输入框聚焦。
[fail] 在终端类 App 中请先选中要润色的文本…
[fail] 文本 4200 字符，超过上限 4000。
[fail] 已取消
```

## Design

Two surfaces have a deliberate dark "Lathe" identity (always dark, regardless of system theme):

- **Toast** — vantablack capsule with vibrancy backing, white text, SF Symbol icon badge, animated emerald conic-gradient ring while in flight ("AI 润色中").
- **ScenePanel** — double-bezel (vanta outer shell + onyx inner card) with hairline borders, machined inset highlights, no drop shadows. Selection wash in emerald accent. Keyboard nav with ↑↓ / ↵ / 1–9 / esc.

The **Settings window** is flat and respects system theme — no bordered cards on cards, just hairline-separated rows in airy sections (Typeless / Linear / Things 3 lineage).

All design tokens live in `Sources/LatheUI/Design/LatheTokens.swift` (surface depths, accent emerald `#57D8AA`, hairline + bevel-highlight modifiers, motion curves).

## What's next

Track progress against the [development plan](/Users/wlw/.claude/plans/ai-lazy-snowflake.md):
- ~~**Week 1–6** — End-to-end loop, settings persistence, scene panel, length guards, Esc cancel, sensitive-app handling, Claude-desktop placeholder fix, custom dark Toast + ScenePanel, flat Typeless-style Settings.~~ ✅
- **Week 7** — Polish: per-app placeholder editor in Settings, history / undo affordance, packaging Info.plist + LSUIElement.
- **Week 8** — Distribution: DMG packaging, ad-hoc signing script, Sparkle auto-update with EdDSA-signed releases, first-launch onboarding.

Each Swift file points back to the corresponding [OpenLess](/Users/wlw/code/ai/openless) Rust file it was modeled on.

> **Why no streaming?** Considered and dropped. The write tier uses Cmd+A+Cmd+V on a fully-known polished string. Streaming would interleave tokens with field state mid-paste, producing flicker, complicating the Cmd+Z undo stack, and requiring temporary input-source switching for CJK IME compatibility. The simpler one-shot path is more reliable across the long tail of macOS apps Lathe targets.

## License

MIT — see [`LICENSE`](LICENSE). Changelog in [`CHANGELOG.md`](CHANGELOG.md).
