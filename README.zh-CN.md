# Kerf

> [English](README.md) · [简体中文](README.zh-CN.md)

macOS 原生菜单栏应用，让你在任意输入框里按一下全局快捷键就调 LLM 润色文本。Kerf 读取当前焦点字段、发给你配置的 AI 服务商、把结果替换回原位置。

> **状态**：v0.1.0 alpha。端到端流程跑通了（hotkey → AX/Cmd+C 读 → OpenAI 兼容 LLM → Cmd+V 写），已打包成签名 `.app`，通过 DMG 分发，Sparkle 自动更新已用 EdDSA 签名串好。UI 支持简体中文 + 英文。

## 主要特性

- **三个快捷键**：⌃⌥⇧K 用默认场景静默润色；⌃⌥⇧J 弹场景选择面板；⌃⌥⇧L 弹输入框，输入一次性自定义指令。
- **任意 OpenAI 兼容服务**：OpenAI、DeepSeek、Anthropic 兼容代理、Ark / 火山方舟、One-API / NewAPI / OpenRouter / 各类中转、Ollama、LM Studio —— 改 Base URL + Model 即可。
- **按 App 配规则**：每个 App 可以有自己的 System Prompt 和"占位文字"列表（比如 Claude 桌面的 "Type / for commands"）。
- **润色历史**：每次成功的润色都会落盘，可以从「设置 → 历史」里再次查看或复制。
- **凭证走 Keychain**：API Key 不会以明文形式写进磁盘。
- **Sparkle 自动更新**：通过 GitHub Releases 推送 EdDSA 签名的更新包。即使是 ad-hoc 签名的 App 也能拿到安全的更新通道。
- **纯菜单栏**：`LSUIElement = true`，没有 Dock 图标。菜单里可暂停、看当前快捷键绑定、重跑设置向导。

## 技术栈

- Swift 5.9、SwiftUI + AppKit、macOS 13 Ventura+
- [sindresorhus/KeyboardShortcuts](https://github.com/sindresorhus/KeyboardShortcuts) 注册全局快捷键
- [Sparkle 2.x](https://sparkle-project.org/) EdDSA 验证更新
- Security.framework 存储 Keychain 凭证

## 模块布局

```
Sources/
├── KerfApp/        @main + AppDelegate（hotkey 接线、长文本确认 NSAlert、
│                    Esc 取消监听、Sparkle 控制器）
├── KerfCore/       平台原语：Permissions / Hotkey / Context / Selection
│                    (TextReader) / Clipboard (恢复状态机) / Insertion
│                    (TextWriter) / SecureInput 探针 / SensitiveApps
│                    （终端黑名单 + 占位文字）
├── KerfServices/   LLM（OpenAI 兼容 + Claude 占位）、PromptBuilder、
│                    CorrectionEngine、Coordinator（状态机、字数门控、
│                    AX 预检）
├── KerfData/       Models（AppRule / Scene / ProviderConfig / HistoryEntry）、
│                    Storage（Keychain + Preferences + HistoryStore）、
│                    L10n + Localizable.strings（en + zh-Hans）
└── KerfUI/         MenuBar、Settings（6 个 tab）、Onboarding 向导、
                     ScenePanel、Toast、KerfBrandMark、设计 token
```

## 编译

```bash
swift build                        # 编译所有模块
swift test                         # 55 个单元测试
swift run Kerf                     # 开发态启动（不含 .app bundle）
./scripts/build-and-sign.sh        # → dist/Kerf.app，ad-hoc 签名
./scripts/package-dmg.sh           # → dist/Kerf-<version>.dmg
```

`build-and-sign.sh` 产出一个规范的 `.app` bundle：

- `Contents/MacOS/Kerf` —— release 二进制，hardened runtime，`LC_RPATH` 已注入 `@executable_path/../Frameworks`
- `Contents/Info.plist` —— `LSUIElement = true`、`SUFeedURL`、`SUPublicEDKey`、支持的本地化语言
- `Contents/Resources/AppIcon.icns` —— 从 `Assets/kerf-logo.png` 渲染的 10 套尺寸图标
- `Contents/Resources/Kerf_KerfUI.bundle` + `Contents/Resources/Kerf_KerfData.bundle` —— SwiftPM 资源包（logo + Localizable.strings）。运行时通过 `KerfResources.bundle` 查找，开发态和打包态使用同一个代码路径
- `Contents/Frameworks/Sparkle.framework` —— 已嵌入，子组件（Autoupdate、Updater.app、Downloader.xpc、Installer.xpc）逐个重签
- ad-hoc 签名 + `--entitlements Resources/Kerf.entitlements`（禁用 library validation 让 dyld 能加载 Sparkle.framework）

## 安装

终端用户流程：

1. 从 GitHub Releases 下载 `Kerf-X.Y.Z.dmg`
2. 打开 DMG，把 **Kerf** 拖进 **Applications**
3. **去掉 quarantine 属性**（Kerf 是 ad-hoc 签名，不去掉 Gatekeeper 会拒绝启动）：
   ```bash
   xattr -cr /Applications/Kerf.app
   ```
4. 从 Spotlight 或 Applications 启动。首次启动会：
   - 弹出 macOS 的辅助功能授权对话框
   - 帮你打开 **系统设置 → 隐私与安全性 → 辅助功能**
   - 展示三步设置向导（欢迎 → 授权 AX → 配置 API Key）
5. **打开辅助功能开关后，完全退出 Kerf 再重新打开**。macOS 不会把 AX 权限应用到正在运行的进程上。

## 配置 AI 服务

通过 Settings → 模型、Onboarding 向导，或环境变量。设置了环境变量时，它会覆盖保存的偏好设置：

| 环境变量              | 默认值                            | 说明                                                       |
|----------------------|----------------------------------|-----------------------------------------------------------|
| `KERF_API_KEY`       | _(从 Keychain 读)_                | 发到 `Authorization` 头里的 Bearer token                  |
| `KERF_BASE_URL`      | `https://api.openai.com/v1`      | 根 URL；`/chat/completions` 会自动追加                    |
| `KERF_MODEL`         | `gpt-4o-mini`                    | 服务商接受的 model ID                                     |
| `KERF_TEMPERATURE`   | `0.3`                            | 采样温度                                                   |
| `KERF_PROVIDER_NAME` | `OpenAI`                         | 仅用于显示                                                 |

示例：

```bash
# OpenAI
export KERF_API_KEY=sk-xxxxxxxx
swift run Kerf

# DeepSeek
export KERF_API_KEY=sk-deepseek-xxxx
export KERF_BASE_URL=https://api.deepseek.com/v1
export KERF_MODEL=deepseek-chat
swift run Kerf

# 中转 API（One-API / NewAPI / 任意 OpenAI 兼容代理）
export KERF_API_KEY=sk-relay-xxxx
export KERF_BASE_URL=https://your-relay.example.com/v1
export KERF_MODEL=gpt-4o
swift run Kerf

# 本地 Ollama
export KERF_API_KEY=ollama      # 任何非空字符串；Ollama 不校验
export KERF_BASE_URL=http://localhost:11434/v1
export KERF_MODEL=llama3.2
swift run Kerf
```

## 使用

1. 菜单栏出现 Kerf 标识（没有 Dock 图标）
2. 在任意输入框里写字 —— 备忘录、邮件、Safari、VS Code、Cursor、Claude 桌面、微信、飞书等
3. 按 **⌃⌥⇧K** 静默润色当前文本
4. 按 **⌃⌥⇧J** 弹场景选择面板。↑↓ + Enter 选择，或直接按 `1`–`9` 数字键
5. 按 **⌃⌥⇧L** 弹自定义指令输入框，输入一次性指令（如"翻译为英文""调整为正式语气"），Enter 提交润色 —— Shift+Enter 换行，Esc 取消。若当前没选中/读不到文本，会先提示再决定是否弹框
6. 润色过程中按 **Esc** 取消
7. 在 Settings → 历史 里查看过往润色

### 读 / 写 tier

| Tier                          | 机制                                                              | 适用场景                                                       |
|-------------------------------|-------------------------------------------------------------------|---------------------------------------------------------------|
| AX 选区                       | `kAXSelectedTextAttribute`，非侵入式                              | 任何暴露 AX 选区的地方；保留用户选择意图                       |
| Cmd+A + Cmd+C + sentinel      | 模拟按键 + 剪贴板恢复状态机                                       | 用户未选区时的通用兜底；**不**在终端类 App 使用                |
| 终端例外                       | 仅 Tier 1                                                          | Terminal.app / iTerm2 / Warp / Ghostty —— 必须先手动选区       |
| 写回                          | Cmd+V（保留选区）或 Cmd+A → Cmd+V（替换整个字段）                 | 根据读取走的 tier 自动选择                                     |

### 看日志

`swift run Kerf` 会把关键事件同时输出到 stderr 和 unified log（Console.app，subsystem `com.kerf.app`）：

```
[provider] baseURL=https://api.openai.com/v1 model=gpt-4o-mini
[hotkey] Listening: silentOptimize=⌃⌥⇧K, scenePanel=⌃⌥⇧J, customInstruction=⌃⌥⇧L
[ax] Accessibility granted ✓
[state] → reading
[state] → polishing
[state] → writing
[state] → idle
[done] scene=日常润色 chars=42 result=inserted
```

## 发版流程

```bash
# 1. 在 Resources/Info.plist 里 bump CFBundleShortVersionString + CFBundleVersion
# 2. 重新打包
./scripts/build-and-sign.sh
./scripts/package-dmg.sh

# 3. 用 EdDSA 私钥签 DMG。私钥在发版机的 Keychain 里
#    （SUSignatureService 项，由 .build/artifacts/sparkle/Sparkle/bin/generate_keys
#    一次性生成）
./scripts/sign-dmg-for-sparkle.sh
# → 打印 <item> XML，粘贴到 Resources/appcast.xml

# 4. 提交 appcast.xml、打 tag、推送
git tag v0.1.0 && git push --tags
# 然后把 dist/Kerf-X.Y.Z.dmg + Resources/appcast.xml 上传到 GitHub Releases
```

Sparkle 客户端从 `SUFeedURL` 拉 `appcast.xml`，用 Info.plist 里的 `SUPublicEDKey` 验证 `sparkle:edSignature`，再下载 DMG 并安装。ad-hoc 签名也能跑通完整的受信任更新通道。

## 设计

两个界面有刻意保留的暗色 Kerf 身份（无论系统主题都是暗色）：

- **Toast** —— vantablack 胶囊 + vibrancy 背景 + 白色文字 + SF Symbol 图标徽章；进行中状态有翡翠绿环形渐变扫光
- **ScenePanel** —— 双重斜面（vanta 外壳 + onyx 内卡）、发丝线边框、机加工内嵌高光，无投影。选中态用翡翠绿渐变。键盘导航：↑↓ / ↵ / 1–9 / esc

**Settings 窗口**则保持扁平，跟随系统主题 —— 没有嵌套卡片，只有发丝线分隔的疏朗 section（Typeless / Linear / Things 3 风格血脉）。

所有设计 token 在 `Sources/KerfUI/Design/KerfTokens.swift` 里（surface 深度、翡翠绿强调色 `#57D8AA`、动效曲线）。

## 为什么不做流式

评估过、否了。写回阶段用的是 Cmd+A + Cmd+V 全量替换，需要完整的润色字符串。流式会让 token 和字段状态在 paste 中途交错产生抖动，污染 Cmd+Z 撤销栈，并且要在 CJK 输入法之间切输入源。一次性写入更可靠，能扛住 macOS 长尾应用的兼容性问题。

## 协议

MIT —— 见 [`LICENSE`](LICENSE)。更新历史见 [`CHANGELOG.md`](CHANGELOG.md)（英文）/ [`CHANGELOG.zh-CN.md`](CHANGELOG.zh-CN.md)（中文）。
