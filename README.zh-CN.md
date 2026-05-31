<div align="center">

<img src="Assets/kerf-dock.png" width="160" alt="Kerf logo" />

# Kerf

**任意 App、任意输入框，一个快捷键润色当前文本。**

macOS 原生菜单栏 AI 文本润色工具。在任意输入框（备忘录、邮件、Safari、VS Code、Claude 桌面、微信、飞书……都行）按一下全局快捷键，Kerf 会读取当前文本，发给你选的 LLM 润色，再一次性替换回原位置。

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

## 为什么需要这个工具

你在微信里敲了一段话发出去前觉得不太顺。想让 AI 帮你润色一下、翻译成英文、或者把语气改委婉一点，但是：

- 打开浏览器登 ChatGPT / Claude 会打断思路
- 复制 → 切 App → 粘贴 → 等响应 → 复制 → 切回去 → 粘贴 —— 30 秒 + 三次 context switch 没了
- 不太放心把已经付费的 API key 给在线 Web 应用
- 大多数"AI 输入"工具是 Electron 应用，跟 macOS 视觉不搭，或要你换整个输入法

**Kerf 让"任意 App 的任意输入框，按一下快捷键就用任意 LLM 润色"成为现实。**

```
  改之前                              改之后
  ──────                              ──────

  你写的草稿                ⌃⌥⇧K           润色好的文本
  ────────────       ──────────────►      ────────────
                                                  (在原位置、同一个输入框、
  哦今天会议改到三点                          2 秒内完成，不切 App)
  其他人都OK了
                                              今天会议改到三点，其他人都已确认。
```

## ✨ 功能

<table>
<tr>
<td width="50%" valign="top">

### 🎯 三个快捷键，三种工作流
- **⌃⌥⇧K** —— 用默认场景静默润色
- **⌃⌥⇧J** —— 弹场景选择面板（Raycast 风格）
- **⌃⌥⇧L** —— 写一次性的自定义指令润色

### 🧠 7 个精心写好的场景，全部可改
- 日常润色 · 翻译为英文 · 语气软化
- 简洁化 · 正式表达 · 学术化
- 代码注释润色（识别 JSDoc / Rustdoc / Swift / Python 风格）

### 🌐 兼容所有 OpenAI 协议的 provider
OpenAI · DeepSeek · Anthropic（经兼容代理）· Ark / 火山方舟 · OpenRouter · One-API · NewAPI · Ollama · LM Studio · vLLM。改 Base URL + Model 即可。

### 🔐 隐私优先
- API Key 进 **Keychain**，不会以明文形式落盘
- 零遥测、零数据采集、不联网"home call"
- 默认下发 **disable-thinking** 三件套（`reasoning_effort=low` + `enable_thinking=false` + `thinking={type:disabled}`），不让你的 token 付钱给你不想要的推理过程

</td>
<td width="50%" valign="top">

### 📜 按 App 配置规则
每个 App 可以有自己的 System Prompt 和 placeholder 过滤列表。Claude 桌面那个 `Type / for commands` 占位文字不会再骗到读取层。

### 📚 本地润色历史
每次成功的润色都保存到
`~/Library/Application Support/com.kerf.app/history.json`（最多 500 条），在 Settings 历史 tab 用主从布局浏览，一键复制任何过往结果。

### 🛡️ 精心设计的快捷键防御
通过 `CGEventSource.flagsState(.hidSystemState)` 在 HID 层判断 ⌃⌥⇧ 是否真的物理按下，拒绝由 IME（搜狗/百度）或 Karabiner 这类工具**伪造**的合成 ⌃⌥⇧K 事件。只有你真的按了快捷键它才会触发。

### 🚀 Sparkle 自动更新 + EdDSA 签名
ad-hoc 签名的 app，但更新本身是 EdDSA 端到端签名的。发布到 GitHub Releases，每个用户都能收到经过验证的更新，**不用花 $99/年买 Apple Developer 证书**。

### 🌍 中英双语 UI
每个 locale 152 个本地化字符串。macOS 自动按系统语言选择。

</td>
</tr>
</table>

## 🎬 工作原理（内部链路）

```
                  ┌─────────────────────────────────┐
                  │     用户按下 ⌃⌥⇧K              │
                  └────────────────┬────────────────┘
                                   ▼
   ┌──────────────────────────────────────────────────────────────┐
   │  1. HID 层修饰键校验                                          │
   │     CGEventSource.flagsState(.hidSystemState) 验证            │
   │     ⌃⌥⇧ 是否物理按下 → 拒绝合成事件                          │
   └────────────────┬─────────────────────────────────────────────┘
                    ▼
   ┌──────────────────────────────────────────────────────────────┐
   │  2. 读取 tier                                                 │
   │     Tier 1: AX kAXSelectedTextAttribute（非侵入式）           │
   │     Tier 2: Cmd+A + Cmd+C + UUID sentinel + 剪贴板恢复状态机  │
   │             （通用兜底）                                       │
   │     终端类 App → 只走 Tier 1（不抓 scrollback）               │
   └────────────────┬─────────────────────────────────────────────┘
                    ▼
   ┌──────────────────────────────────────────────────────────────┐
   │  3. 构造 prompt                                               │
   │     system: 70 行 OpenLess 风格骨架                           │
   │     user:   场景指令 + <USER_INPUT>…</USER_INPUT>             │
   │     （tag 包裹防止模型把场景示例 echo 回来 —— 实战修复过的    │
   │      bug）                                                    │
   └────────────────┬─────────────────────────────────────────────┘
                    ▼
   ┌──────────────────────────────────────────────────────────────┐
   │  4. POST /chat/completions                                    │
   │     + reasoning_effort=low                                    │
   │     + enable_thinking=false                                   │
   │     + thinking={type:disabled}                                │
   │     temperature 取自场景 · API key 从 Keychain 取             │
   └────────────────┬─────────────────────────────────────────────┘
                    ▼
   ┌──────────────────────────────────────────────────────────────┐
   │  5. CorrectionEngine                                          │
   │     应用用户自定义的字面与 {num} 通配替换规则                  │
   │     （移植自 OpenLess `correction.rs`）                       │
   └────────────────┬─────────────────────────────────────────────┘
                    ▼
   ┌──────────────────────────────────────────────────────────────┐
   │  6. 写入 tier                                                 │
   │     Cmd+V（保留选区）或 Cmd+A → Cmd+V（替换整个字段），       │
   │     取决于哪个读取 tier 成功                                  │
   │     剪贴板还原走 latest-id + 内容匹配双重 guard，快速连按     │
   │     hotkey 不会污染你的剪贴板                                  │
   └────────────────┬─────────────────────────────────────────────┘
                    ▼
   ┌──────────────────────────────────────────────────────────────┐
   │  7. 持久化到历史 + 显示 Toast                                 │
   └──────────────────────────────────────────────────────────────┘
```

每个 Swift 文件都会引用对应的 [OpenLess](https://github.com/kkkkkkkka/openless)（Rust/Tauri 前身）源文件作为参考。

## 🚀 快速开始

### 安装（终端用户）

1. 从 [Releases](../../releases) 下载 `Kerf-X.Y.Z.dmg`
2. 打开 DMG，把 **Kerf** 拖进 **Applications**
3. Kerf 是 ad-hoc 签名 —— 先把 quarantine 属性去掉，否则 Gatekeeper 不让启动：
   ```bash
   xattr -cr /Applications/Kerf.app
   ```
4. 从 Spotlight 启动。三步设置向导会带你完成辅助功能授权和 provider 配置
5. 授权辅助功能后**完全退出 Kerf 再重新打开** —— macOS 不会把 AX 权限应用到正在运行的进程上

### 从源码编译

```bash
git clone https://github.com/YOUR_USERNAME/Kerf.git
cd Kerf

swift build                          # 编译所有模块
swift test                           # 55 个单元测试
swift run Kerf                       # 开发态启动（无 .app bundle）

./scripts/build-and-sign.sh          # → dist/Kerf.app（universal，ad-hoc 签名）
./scripts/package-dmg.sh             # → dist/Kerf-<版本>.dmg
```

打包脚本会产出 universal 二进制（arm64 + x86_64），嵌入 Sparkle.framework，修复 LC_RPATH 让 dyld 找到 `Contents/Frameworks/`，并在外层 .app 封装前逐个重签每个子组件（Autoupdate / Updater.app / Downloader.xpc / Installer.xpc）。

## 🧪 不装也能测延迟

```bash
./scripts/probe-llm.py --base-url https://api.deepseek.com/v1 --model deepseek-chat
```

纯标准库 Python 脚本，打的是 Kerf 同款 endpoint，从 Keychain 读 API key，发同样的 disable-thinking 三件套，报告 TTFB / 总耗时 / 吞吐。选 provider 之前先用它比一比。

## ⚙️ 配置

通过 **Settings → 模型**、Onboarding 向导或环境变量都行。env var 优先于已保存的设置：

| 环境变量              | 默认值                            | 说明                                                       |
|----------------------|----------------------------------|-----------------------------------------------------------|
| `KERF_API_KEY`       | _(从 Keychain 读)_                | 发到 `Authorization` 头的 Bearer token                   |
| `KERF_BASE_URL`      | `https://api.openai.com/v1`      | 根 URL；`/chat/completions` 自动追加                      |
| `KERF_MODEL`         | `gpt-4o-mini`                    | 服务商接受的 model ID                                     |
| `KERF_TEMPERATURE`   | `0.3`                            | 采样温度                                                   |
| `KERF_PROVIDER_NAME` | `OpenAI`                         | 仅用于显示                                                 |

具体 provider 的命令例子见下方的 [配置示例](#配置示例)。

## 🧱 架构

5 个 SwiftPM 模块，严格分离平台原语、业务逻辑、UI：

```
Sources/
├── KerfApp/        @main + AppDelegate（hotkey 接线、长文本确认 NSAlert、
│                    Esc 取消监听、Sparkle 控制器）
│
├── KerfCore/       平台原语：
│                    • Permissions（AX）
│                    • Hotkey（KeyboardShortcuts 包装）
│                    • HardwareModifierTracker（HID 层守卫）
│                    • Context（frontmost-app 快照）
│                    • Selection（TextReader，AX + Cmd+A+C sentinel）
│                    • Clipboard 恢复状态机
│                    • Insertion（TextWriter，CGEvent 模拟 Cmd+V）
│                    • SecureInput 探针
│                    • SensitiveApps（终端黑名单 + 占位文字过滤）
│
├── KerfServices/   LLM + prompt + 主流程：
│                    • LLMProvider 协议
│                    • OpenAICompatibleClient（含 disable-thinking 字段）
│                    • PromptBuilder（system + scene + <USER_INPUT> 标签）
│                    • CorrectionEngine（{num} 通配符，移植 correction.rs）
│                    • Coordinator（状态机：idle → reading → polishing →
│                      writing → idle，含字数门控 + AX 预检）
│
├── KerfData/       Models + 持久化 + i18n：
│                    • AppRule / Scene / ProviderConfig / HistoryEntry
│                    • KeychainStore（actor 缓存，不反复弹授权）
│                    • PreferencesStore（UserDefaults JSON）
│                    • HistoryStore（文件持久化，OSAllocatedUnfairLock，
│                      原子写）
│                    • L10n + Localizable.strings（en + zh-Hans，152 keys 每个）
│
└── KerfUI/         所有 AppKit + SwiftUI：
                     • MenuBarController（含当前快捷键实时显示）
                     • Settings（6 tabs，自定义 Typeless 风格布局）
                     • Onboarding 向导（欢迎 → AX → provider）
                     • ScenePanel（nonactivating NSPanel + 双层斜面）
                     • CustomInstructionPanel（一次性自定义指令）
                     • Toast（vantablack 胶囊 + 翡翠绿扫光动画）
                     • KerfBrandMark + 设计 token
```

## 🗣️ 使用场景

| 你想…                                                                | 这样做                                                |
|---------------------------------------------------------------------|------------------------------------------------------|
| 微信里随手发的消息，修一下错别字和语法                                  | 打字 → ⌃⌥⇧K                                          |
| 写英文邮件前把中文草稿翻译成自然英文                                    | 打字 → ⌃⌥⇧J → 选「翻译为英文」                       |
| 在 GitHub 上把生气的 PR 评论改委婉                                     | 打字 → ⌃⌥⇧J → 选「语气软化」                         |
| 一条很长的 Slack 帖压缩成一段话                                        | 打字 → ⌃⌥⇧J → 选「简洁化」                          |
| 在 VS Code 里润色代码注释（JSDoc 措辞规范化）                          | 打字 → ⌃⌥⇧J → 选「代码注释润色」                     |
| 临时一次性指令（"翻译成日语"、"再正式一些"）                            | 打字 → ⌃⌥⇧L → 写指令                                |
| 在公司邮箱里始终用特定的 System Prompt                                | Settings → 应用规则 → 为 `com.apple.mail` 加规则     |

## 🛣️ 路线图

- [ ] 流式写入 tier（在 paste 可靠性允许的前提下）
- [ ] 按场景指定模型（比如翻译用 Claude，日常润色用便宜模型）
- [ ] 更多示例场景（求职信、commit 信息）
- [ ] Homebrew Cask
- [ ] 可选的悬浮式输入可视化

## 🧠 设计决策

- **写入 tier 不做流式**：Cmd+A+V 需要完整字符串；流式会让 token 和字段状态在 paste 中途交错，污染 Cmd+Z 撤销栈，还要为 CJK 输入法切换输入源。可靠性优先。
- **绝不直接读 `kAXValueAttribute`**：Claude 桌面等 App 把 placeholder 通过 `kAXValueAttribute` 暴露。Cmd+A+C sentinel 往返是唯一通用的"字段里有没有真实内容"信号。
- **HID 层 hotkey 守卫**：`NSEvent.modifierFlags` 会被 `CGEventPost` 注入的事件临时设置，所以可被欺骗。`CGEventSource.flagsState(.hidSystemState)` 读的是内核 HID 系统视图，合成事件触及不到。
- **默认禁用 thinking**：reasoning 模型（o-series、DeepSeek-V3、Qwen3）默认会给每次润色加 5-30s 推理 token，对短文本改写毫无收益。同时下发 3 家厂商的禁用字段。
- **ad-hoc 签名 + Sparkle EdDSA**：省下每年 $99 的 Apple Developer 费。代码签名身份和更新签名身份完全独立 —— EdDSA 私钥在发布机的 Keychain 里。

## 🏗️ 技术栈

- **Swift 5.9** · **SwiftUI** + **AppKit** · macOS 13 Ventura+
- [**sindresorhus/KeyboardShortcuts**](https://github.com/sindresorhus/KeyboardShortcuts) —— 通过 Carbon `RegisterEventHotKey` 注册全局快捷键
- [**Sparkle 2.x**](https://sparkle-project.org/) —— EdDSA 验证的自动更新
- **Security.framework** —— Keychain 凭证存储
- **Pillow**（Python，仅 build 时用）—— 图标渲染流水线

## 🤝 贡献

欢迎 Issue / PR。架构刻意做成模块化 —— 每个 `Sources/Kerf*` 目录都是独立的 SwiftPM target，对应独立的 `Tests/Kerf*Tests/`。

如果发现某个 provider / 模型用不了，请开 issue 附：
1. provider 的 Base URL + model ID
2. `./scripts/probe-llm.py --base-url ... --model ...` 的 HTTP 响应 body
3. Test Connection 红色徽章里的错误信息

## 📜 协议

MIT —— 见 [`LICENSE`](LICENSE)。

更新日志：[`CHANGELOG.md`](CHANGELOG.md)（英文）· [`CHANGELOG.zh-CN.md`](CHANGELOG.zh-CN.md)（中文）。

## 🙏 致谢

- [**OpenLess**](https://github.com/kkkkkkkka/openless) —— Kerf 的 Rust/Tauri 前身。读路径、写路径、剪贴板还原状态机、纠错规则、系统提示词骨架，都在那里第一次成形。
- [**sindresorhus/KeyboardShortcuts**](https://github.com/sindresorhus/KeyboardShortcuts) —— 省了上百行 Carbon hotkey 样板代码。
- [**Sparkle**](https://sparkle-project.org/) —— 让 ad-hoc 签名的 app 也能跑安全更新通道。

---

<a name="配置示例"></a>

<details>
<summary><strong>配置示例（点击展开）</strong></summary>

```bash
# OpenAI
export KERF_API_KEY=sk-xxxxxxxx
swift run Kerf

# DeepSeek
export KERF_API_KEY=sk-deepseek-xxxx
export KERF_BASE_URL=https://api.deepseek.com/v1
export KERF_MODEL=deepseek-chat
swift run Kerf

# 本地 Ollama
export KERF_API_KEY=ollama       # 任意非空字符串；Ollama 不校验
export KERF_BASE_URL=http://localhost:11434/v1
export KERF_MODEL=llama3.2
swift run Kerf

# OpenAI 兼容中转（One-API / NewAPI / OpenRouter / 各类中转）
export KERF_API_KEY=sk-relay-xxxx
export KERF_BASE_URL=https://your-relay.example.com/v1
export KERF_MODEL=gpt-4o
swift run Kerf
```

</details>
