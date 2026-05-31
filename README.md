<div align="center">

<img src="Assets/kerf-dock.png" width="160" alt="Kerf logo" />

# Kerf

**Polish any text in any app, with one keystroke.**

A native macOS menu-bar AI text polisher. Press a global hotkey in any input field — Notes, Mail, Safari, VS Code, Claude desktop, WeChat, Lark, anywhere — and Kerf reads what you wrote, runs it through the LLM you choose, and writes the polished version back in place.

[English](README.md) · [简体中文](README.zh-CN.md)

<br/>

![Platform](https://img.shields.io/badge/platform-macOS%2013%2B-black?style=flat-square)
![Architecture](https://img.shields.io/badge/arch-Universal%20(arm64%20%2B%20x86__64)-blue?style=flat-square)
![Swift](https://img.shields.io/badge/Swift-5.9-orange?style=flat-square&logo=swift)
![License](https://img.shields.io/badge/license-MIT-green?style=flat-square)
![Tests](https://img.shields.io/badge/tests-55%2F55-brightgreen?style=flat-square)
![Status](https://img.shields.io/badge/status-v0.1.0--alpha-yellow?style=flat-square)

</div>

---

## The problem

You've just typed something into WeChat. Your phrasing is a bit awkward. You'd like the AI to clean it up, soften the tone, or translate it to English — but:

- Opening ChatGPT / Claude in a browser breaks your flow.
- Copy → switch app → paste → wait → copy → switch back → paste eats 30 seconds and three context switches.
- You don't trust web apps with API keys you've already paid for.
- Most "AI input" tools are Electron apps that look out of place on macOS or want you to switch input methods entirely.

**Kerf is one global hotkey away from any text field, on any app, with any LLM.**

```
  Before              After
  ──────              ─────

  你写的草稿          ⌃⌥⇧K            你写好的回复
  ────────────  ─────────────────►   ────────────
                                              (in place, in the same field,
  哦今天会议改到三点                       in under 2 seconds, with no
  其他人都OK了                             switching apps)

                                       今天会议改到三点，其他人都已确认。
```

## ✨ Features

<table>
<tr>
<td width="50%" valign="top">

### 🎯 Three hotkeys, three workflows
- **⌃⌥⇧K** — silent polish with the default scene
- **⌃⌥⇧J** — pick a scene from a Raycast-style picker
- **⌃⌥⇧L** — type a one-off custom instruction for this polish

### 🧠 Seven curated scenes, all editable
- 日常润色 · 翻译为英文 · 语气软化
- 简洁化 · 正式表达 · 学术化
- 代码注释润色 (JSDoc / Rustdoc / Swift / Python aware)

### 🌐 Works with any OpenAI-compatible provider
OpenAI · DeepSeek · Anthropic (via proxy) · Ark / 火山方舟 · OpenRouter · One-API · NewAPI · Ollama · LM Studio · vLLM. Just change Base URL + Model.

### 🔐 Privacy-first by default
- API key lives in **Keychain**, never on disk in plaintext
- No telemetry, no analytics, no phone-home
- **Disable-thinking flags** sent by default (`reasoning_effort=low` + `enable_thinking=false` + `thinking={type:disabled}`) — your tokens don't pay for reasoning you didn't ask for

</td>
<td width="50%" valign="top">

### 📜 Per-app rules
Each app gets its own System Prompt + placeholder filter. Claude desktop's `Type / for commands` placeholder won't fool the read path.

### 📚 Local polish history
Every successful polish saves to `~/Library/Application Support/com.kerf.app/history.json` (capped at 500). Browse the master-detail History tab to copy any past result.

### 🛡️ Sophisticated hotkey defense
HID-layer modifier tracker via `CGEventSource.flagsState(.hidSystemState)` rejects forged ⌃⌥⇧K events injected by IMEs (Sogou / Baidu) or remappers (Karabiner). Your hotkey only fires when you actually press it.

### 🚀 Sparkle auto-update with EdDSA
Ad-hoc signed, but updates are EdDSA-signed end-to-end. Publish releases on GitHub, every user gets verified delivery without you paying $99/yr for an Apple Developer cert.

### 🌍 Bilingual UI
152 localized strings × {en, zh-Hans}. macOS picks the locale automatically.

</td>
</tr>
</table>

## 🎬 How it works (under the hood)

```
                  ┌─────────────────────────────────┐
                  │     User presses ⌃⌥⇧K           │
                  └────────────────┬────────────────┘
                                   ▼
   ┌──────────────────────────────────────────────────────────────┐
   │  1. HID-layer modifier guard                                  │
   │     CGEventSource.flagsState(.hidSystemState) confirms        │
   │     ⌃⌥⇧ physically held → reject synthetic events             │
   └────────────────┬─────────────────────────────────────────────┘
                    ▼
   ┌──────────────────────────────────────────────────────────────┐
   │  2. Read tier                                                 │
   │     Tier 1: AX kAXSelectedTextAttribute (non-invasive)        │
   │     Tier 2: Cmd+A + Cmd+C + UUID sentinel + clipboard         │
   │             restore state machine (universal fallback)        │
   │     Terminal apps → Tier 1 only (don't grab scrollback)       │
   └────────────────┬─────────────────────────────────────────────┘
                    ▼
   ┌──────────────────────────────────────────────────────────────┐
   │  3. Build prompt                                              │
   │     system: 70-line OpenLess-inspired skeleton                │
   │     user:   scene instruction + <USER_INPUT>…</USER_INPUT>    │
   │     (tag-wrapping prevents the model from echoing scene       │
   │      examples — bug we fixed in the wild)                     │
   └────────────────┬─────────────────────────────────────────────┘
                    ▼
   ┌──────────────────────────────────────────────────────────────┐
   │  4. POST /chat/completions                                    │
   │     + reasoning_effort=low                                    │
   │     + enable_thinking=false                                   │
   │     + thinking={type:disabled}                                │
   │     temperature from the scene · API key from Keychain        │
   └────────────────┬─────────────────────────────────────────────┘
                    ▼
   ┌──────────────────────────────────────────────────────────────┐
   │  5. CorrectionEngine                                          │
   │     Apply user-defined literal & {num}-wildcard replacements  │
   │     (port of OpenLess `correction.rs`)                        │
   └────────────────┬─────────────────────────────────────────────┘
                    ▼
   ┌──────────────────────────────────────────────────────────────┐
   │  6. Write tier                                                │
   │     Cmd+V (selection preserved) OR Cmd+A → Cmd+V (whole       │
   │     field), depending on which read tier won                  │
   │     Restore clipboard via latest-id + content-match state     │
   │     machine so rapid double-fires don't corrupt your clipboard │
   └────────────────┬─────────────────────────────────────────────┘
                    ▼
   ┌──────────────────────────────────────────────────────────────┐
   │  7. Persist to history + show toast                           │
   └──────────────────────────────────────────────────────────────┘
```

Each Swift file references the corresponding [OpenLess](https://github.com/kkkkkkkka/openless) (Rust/Tauri ancestor) source file it was ported from.

## 🚀 Quick start

### Install (end users)

1. Download `Kerf-X.Y.Z.dmg` from the [Releases](../../releases) page.
2. Open the DMG and drag **Kerf** to **Applications**.
3. Kerf is ad-hoc signed — strip the quarantine attribute so Gatekeeper lets it launch:
   ```bash
   xattr -cr /Applications/Kerf.app
   ```
4. Launch from Spotlight. A three-step wizard walks you through Accessibility permission and provider setup.
5. **Quit and relaunch once** after granting Accessibility — macOS doesn't apply AX grants to running processes.

### Build from source

```bash
git clone https://github.com/YOUR_USERNAME/Kerf.git
cd Kerf

swift build                          # all modules
swift test                           # 55 unit tests
swift run Kerf                       # dev launch (no .app bundle)

./scripts/build-and-sign.sh          # → dist/Kerf.app (universal, ad-hoc signed)
./scripts/package-dmg.sh             # → dist/Kerf-<version>.dmg
```

The build script produces a universal binary (arm64 + x86_64), embeds Sparkle.framework, fixes the LC_RPATH for `Contents/Frameworks/` lookup, and individually re-signs every nested helper (Autoupdate, Updater.app, Downloader.xpc, Installer.xpc) before sealing the outer bundle.

## 🧪 Try it without installing

```bash
./scripts/probe-llm.py --base-url https://api.deepseek.com/v1 --model deepseek-chat
```

Single-file Python (stdlib only) that hits the same endpoint Kerf would, reads your API key from Keychain, sends the same disable-thinking flags, and reports TTFB / total latency / token throughput. Use it to compare providers before committing.

## ⚙️ Configuration

Configure via **Settings → 模型**, the onboarding wizard, or environment variables. Env vars override saved settings:

| Env var               | Default                          | Notes                                                  |
|-----------------------|----------------------------------|--------------------------------------------------------|
| `KERF_API_KEY`        | _(reads Keychain)_               | Bearer token sent in `Authorization`                   |
| `KERF_BASE_URL`       | `https://api.openai.com/v1`      | Root URL; `/chat/completions` appended automatically   |
| `KERF_MODEL`          | `gpt-4o-mini`                    | Model ID as your provider expects it                   |
| `KERF_TEMPERATURE`    | `0.3`                            | Sampling temperature                                   |
| `KERF_PROVIDER_NAME`  | `OpenAI`                         | Display label only                                     |

Tested provider snippets in [README — Configuration examples](#configuring-the-ai-provider) below.

## 🧱 Architecture

Five-module Swift package, strict separation between platform primitives, business logic, and UI:

```
Sources/
├── KerfApp/        @main + AppDelegate (hotkeys, length-confirm NSAlert,
│                    Esc-cancel monitor, Sparkle controller)
│
├── KerfCore/       Platform primitives:
│                    • Permissions (AX)
│                    • Hotkey (KeyboardShortcuts wrapper)
│                    • HardwareModifierTracker (HID-layer guard)
│                    • Context (frontmost-app snapshot)
│                    • Selection (TextReader, AX + Cmd+A+C sentinel)
│                    • Clipboard restore state machine
│                    • Insertion (TextWriter, Cmd+V via CGEvent)
│                    • SecureInput probe
│                    • SensitiveApps (terminal blocklist + placeholder filter)
│
├── KerfServices/   LLM + prompt + flow:
│                    • LLMProvider protocol
│                    • OpenAICompatibleClient (with disable-thinking flags)
│                    • PromptBuilder (system + scene + <USER_INPUT> tags)
│                    • CorrectionEngine ({num} wildcard, port of correction.rs)
│                    • Coordinator (state machine: idle → reading → polishing →
│                      writing → idle, with length gates + AX preflight)
│
├── KerfData/       Models + persistence + i18n:
│                    • AppRule / Scene / ProviderConfig / HistoryEntry
│                    • KeychainStore (actor-cached, no re-prompts)
│                    • PreferencesStore (UserDefaults JSON)
│                    • HistoryStore (file-backed, OSAllocatedUnfairLock,
│                      atomic writes)
│                    • L10n + Localizable.strings (en + zh-Hans, 152 keys each)
│
└── KerfUI/         All AppKit + SwiftUI:
                     • MenuBarController (with live shortcut display)
                     • Settings (6 tabs, custom Typeless-style layout)
                     • Onboarding wizard (welcome → AX → provider)
                     • ScenePanel (nonactivating NSPanel, double-bezel)
                     • CustomInstructionPanel (free-form one-off prompt)
                     • Toast (vantablack capsule + animated thinking sweep)
                     • KerfBrandMark + design tokens
```

## 🗣️ Use cases

| You want to…                                                              | Just do…                                              |
|---------------------------------------------------------------------------|-------------------------------------------------------|
| Fix typos and grammar in a casual message you're typing in WeChat         | Type → ⌃⌥⇧K                                          |
| Translate your Chinese reply to natural English before sending an email   | Type → ⌃⌥⇧J → pick "翻译为英文"                       |
| Soften the tone of a frustrated PR comment on GitHub                      | Type → ⌃⌥⇧J → pick "语气软化"                         |
| Compress a long Slack post into a one-paragraph summary                   | Type → ⌃⌥⇧J → pick "简洁化"                          |
| Polish a code comment in VS Code with JSDoc-correct phrasing              | Type → ⌃⌥⇧J → pick "代码注释润色"                     |
| Run a one-off instruction ("translate to Japanese", "make it more formal")| Type → ⌃⌥⇧L → type your instruction                  |
| Apply company-specific system prompt only in your work email client       | Settings → 应用规则 → add rule for `com.apple.mail`   |

## 🛣️ Roadmap

- [ ] Streaming write tier (when paste reliability permits)
- [ ] Per-scene model override (e.g. translate-to-English on Claude, daily polish on a cheap model)
- [ ] More example scenes (cover letter polish, commit message polish)
- [ ] Homebrew Cask
- [ ] Optional Wayland-style overlay for typing visualization

## 🧠 Design decisions

- **No streaming on the write tier.** Cmd+A+V requires a fully-known polished string; streaming would interleave tokens with field state mid-paste, complicate Cmd+Z undo, and force input-source switches for CJK IMEs. Reliability wins.
- **Never read `kAXValueAttribute` directly.** Claude desktop and similar apps expose placeholder text via `kAXValueAttribute`. The Cmd+A+C sentinel round-trip is the only universal "is there real content?" signal.
- **HID-layer hotkey guard.** `NSEvent.modifierFlags` can be temporarily set by `CGEventPost`-injected events from IMEs, so it's spoofable. `CGEventSource.flagsState(.hidSystemState)` reads the kernel's HID system view, which synthetic events can't reach.
- **Disable thinking by default.** Reasoning-capable models (o-series, DeepSeek-V3, Qwen3) silently add 5-30s and reasoning tokens to every polish for zero quality gain on short rewrites. Three vendor families, three flags, all sent.
- **Ad-hoc signed + Sparkle EdDSA.** No $99/yr Apple Developer fee. Code-signing identity is independent from update-signing identity — EdDSA keys live in the release machine's Keychain.

## 🏗️ Tech stack

- **Swift 5.9** · **SwiftUI** + **AppKit** · macOS 13 (Ventura) or newer
- [**sindresorhus/KeyboardShortcuts**](https://github.com/sindresorhus/KeyboardShortcuts) — global hotkey registration via Carbon `RegisterEventHotKey`
- [**Sparkle 2.x**](https://sparkle-project.org/) — EdDSA-verified auto-updates
- **Security.framework** — Keychain credential storage
- **Pillow** (Python, build-time only) — icon rendering pipeline

## 🤝 Contributing

Issues and PRs welcome. The architecture is intentionally modular — each `Sources/Kerf*` directory is a standalone Swift package target with its own `Tests/Kerf*Tests/`.

If you find a provider or model that doesn't work, please open an issue with:
1. The provider's Base URL + model ID
2. The HTTP response body from `./scripts/probe-llm.py --base-url ... --model ...`
3. The error you saw in the Test Connection badge

## 📜 License

MIT — see [`LICENSE`](LICENSE).

Release history: [`CHANGELOG.md`](CHANGELOG.md) (English) · [`CHANGELOG.zh-CN.md`](CHANGELOG.zh-CN.md) (中文).

## 🙏 Acknowledgments

- [**OpenLess**](https://github.com/kkkkkkkka/openless) — the Rust/Tauri ancestor of Kerf. Read paths, write paths, clipboard restore state machine, correction rules, and the system-prompt skeleton all started there.
- [**sindresorhus/KeyboardShortcuts**](https://github.com/sindresorhus/KeyboardShortcuts) — saved a hundred lines of Carbon hotkey plumbing.
- [**Sparkle**](https://sparkle-project.org/) — the reason ad-hoc signed apps can still ship secure updates.

---

<a name="configuring-the-ai-provider"></a>

<details>
<summary><strong>Configuration examples (click to expand)</strong></summary>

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
export KERF_API_KEY=ollama       # any non-empty string; Ollama ignores it
export KERF_BASE_URL=http://localhost:11434/v1
export KERF_MODEL=llama3.2
swift run Kerf

# OpenAI-compatible relay (One-API / NewAPI / OpenRouter / 中转)
export KERF_API_KEY=sk-relay-xxxx
export KERF_BASE_URL=https://your-relay.example.com/v1
export KERF_MODEL=gpt-4o
swift run Kerf
```

</details>
