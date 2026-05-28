# 更新日志

> [English](CHANGELOG.md) · [简体中文](CHANGELOG.zh-CN.md)

所有重要变更都记录在这里。格式遵循
[Keep a Changelog](https://keepachangelog.com/zh-CN/1.1.0/)，发布到
`1.0.0` 后会遵循[语义化版本](https://semver.org/lang/zh-CN/)。

## [Unreleased]

### Added

- **双语 README + CHANGELOG** —— 默认英文的 `README.md` / `CHANGELOG.md`
  搭配简体中文版本 `*.zh-CN.md`。两份文件头部互相链接。

- **本地化第二轮：Settings + 历史 tab 内部** —— Settings 各 tab
  （`GeneralTab`、`ProviderTab`、`ShortcutsTab`、`AppRulesTab`、
  `ScenesTab`、`HistoryTab`）和 `ScenePanelView` 键盘提示的所有用户可见
  字符串都改走 `L10n.t(...)`。本地化字符串总数从每个语言 72 → 152
  （已对齐校验）。

- **本地化：英文 + 简体中文** —— 第一轮 i18n。`KerfData` 新增
  `Resources/` 目录，包含 `en.lproj/Localizable.strings` 和
  `zh-Hans.lproj/Localizable.strings`，外加 `L10n.t(...)` 门面（包装
  `NSLocalizedString` + `Bundle.module`）。macOS 通过标准 Cocoa 链路
  （系统设置 → 语言与地区）选择活跃 locale；development region 保持
  `zh-Hans`，未支持的系统语言会回退到中文。

- **菜单栏显示当前快捷键** —— 下拉菜单顶部新增两行只读项，用
  `Shortcut.description` 实时格式化当前 KeyboardShortcuts 绑定。用户在
  Settings → 快捷键 里重新录制后立即更新（监听库的
  `KeyboardShortcuts_shortcutByNameDidChange` 通知）。这两行是禁用态
  NSMenuItem（没有点击 handler、没有 `keyEquivalent`），读上去就是信息行
  ，菜单打开时也不会拦截全局快捷键。

- **历史记录** —— 每次成功的润色都会持久化到
  `~/Library/Application Support/com.kerf.app/history.json`，结构是
  `HistoryEntry`。`HistoryStore` 最多保留 500 条（最旧的自动淘汰），
  `OSAllocatedUnfairLock` 保护并发写，原子文件写避免中途崩溃损坏。
  Settings 新增「历史」tab（图标 `clock.arrow.circlepath`），master-detail
  布局：左侧时间序列表，右侧原文 / 润色后两个全文 pane，配一键复制、
  删除、清空全部（带二次确认）。`Coordinator.Event.completed` 扩展
  承载文本 + App 上下文，让 AppDelegate 能转发到
  `AppPreferences.appendHistory(...)`。

- **Sparkle 自动更新 (2.9.2)** —— `build-and-sign.sh` 把
  `Sparkle.framework` 嵌入 `Kerf.app/Contents/Frameworks/`。EdDSA 密钥对
  通过 `bin/generate_keys` 一次性生成（私钥进 Keychain
  `SUSignatureService` 项，公钥写入 Info.plist 的 `SUPublicEDKey`）。
  `UpdaterController` 持有 `SPUStandardUpdaterController`；"检查更新…"
  菜单项做按需检查，后台调度每 24h 轮询一次
  （`SUEnableAutomaticChecks` + `SUScheduledCheckInterval`）。
  `scripts/sign-dmg-for-sparkle.sh` 产出可粘贴到 `Resources/appcast.xml`
  的 `<item sparkle:edSignature="...">` XML。Sparkle 的子组件
  （Autoupdate、Updater.app、Downloader.xpc、Installer.xpc）在外层 .app
  封装前逐个重签。

- **首次启动设置向导** —— Kerf 首次启动展示的三步弹窗
  （`PreferencesStore.Keys.hasOnboarded` UserDefaults flag，默认 false）。
  欢迎 / 辅助功能 / 服务商三步。欢迎页展示 `KerfBrandMark` + slogan + 三条
  特性。辅助功能页每 1.5s 轮询 `AXIsProcessTrusted()`，状态徽章在
  "未授权"（琥珀）和"已授权"（翡翠绿）之间实时切换，包含一键打开系统设置
  + 加粗强调"授权后请重启 Kerf"。服务商页将 Base URL / Model / API Key
  直接绑定到 `AppPreferences`；"测试连接"发一个 ping 请求并显示成功 / 失败
  chip。由 `OnboardingWindowController` 托管（和 Settings 同样模式）。
  菜单栏新增"重新运行设置向导…"项可按需重弹。

- **DMG 安装包** —— `scripts/package-dmg.sh` 把 `dist/Kerf.app` 装进压缩
  UDZO 磁盘镜像（≈7 MB），常规的拖到 Applications 布局。版本从
  `Info.plist` 读，文件名自动跟随发布。DMG 本身不签名（ad-hoc 证书签不了
  磁盘镜像），所以终端用户安装后还是要跑 `xattr -cr` —— 已在 README 里
  说明。通过 `hdiutil verify` + 在挂载后再跑 `codesign --verify --deep`
  验证。

- **`.app` bundle + AppIcon** —— `scripts/build-and-sign.sh` 装配规范的
  macOS bundle 布局（`Contents/MacOS/Kerf`、`Contents/Info.plist`、
  `Contents/Resources/`、`Contents/Frameworks/`），ad-hoc 签名，剥离
  quarantine xattr。`Resources/AppIcon.iconset` 存从 `Assets/kerf-logo.png`
  渲染的 10 套尺寸图标；`iconutil` 编译成 `Resources/AppIcon.icns`。
  `Info.plist` 设 `LSUIElement = true`，让打包后的启动成为真正的 accessory
  app。

- **`KerfResources` 访问器** —— 包装 `Bundle.module`，让同一份代码在生产
  态下从 `Contents/Resources/*.bundle/` 读资源，在 `swift run` 开发态下
  从 `.build/*/Kerf_KerfUI.bundle/` 读。原因：SwiftPM 生成的
  `Bundle.module` 默认在 `.app` 根目录找资源，而 `codesign --deep` 不允许
  `.app` 根目录有 unsealed 内容。

- **菜单栏暂停开关** —— 不解绑就能临时静默 hotkey。菜单项标签和状态图标
  跟着状态变。快捷键绑定仍然注册在 `KeyboardShortcuts` 中，不影响其他
  设置。

- **按 App 配置占位文字** —— `AppRule` 新增 `emptyPlaceholders: [String]`
  字段；App Rules 编辑器把它呈现成带内联添加行的列表。
  `SensitiveApps.builtInPlaceholders`（比如 Claude 桌面的 "Type / for
  commands"）仍然作为默认值；用户添加的字符串叠加在上面，通过
  `SensitiveApps.setUserPlaceholders(_:)` 从 `AppPreferences` 同步过去。

- **`CorrectionEngine` 的 `{num}` 通配符** —— 从 OpenLess 的
  `correction.rs` 移植过来的语义。含单个 `{num}` 占位符的字面 pattern
  匹配一串阿拉伯数字或中文数字字符（零 / 一到十 / 百 / 千 / 万 / 亿 /
  `几` / `幾`，简繁体都识别）。新增 13 个单元测试覆盖前缀-only、
  后缀-only、复合中文数、错误规则惰性、规则顺序语义。

- `CHANGELOG.md` 和 `LICENSE`（MIT）。

### Changed

- **重命名：`Lathe` → `Kerf`** —— 包名、模块、bundle ID
  (`com.lathe.app` → `com.kerf.app`)、环境变量前缀（`LATHE_*` →
  `KERF_*`）、UserDefaults key（`lathe.*` → `kerf.*`）、Keychain
  service 名，所有用户可见字符串。5 个 SwiftPM 模块 / target /
  test target 全部重命名。

- **新品牌标识** —— 全彩 logo 打包在
  `Sources/KerfUI/Resources/kerf-logo.png`，通过新增的
  `KerfBrandMark` 视图呈现在 Settings 侧栏。菜单栏状态项优先用模板图像
  `kerf-menubar.png`（找不到时退化到 SF Symbol `sparkles`）。

### Fixed

- **打包后的 .app 的 AX 权限预检** —— 打包后的二进制和 `swift run` 用的
  二进制 codesign Identifier 不同，所以之前授权过的 AX 权限不会自动延续。
  症状：每次 hotkey 都被静默吞掉，弹"没有读到任何文本"提示。Coordinator
  现在没拿到 `AXIsProcessTrusted()` 就拒绝启动流程，发出专门的
  `Coordinator.axDeniedReason`；AppDelegate 把它路由成一个 10 秒提示
  + 自动深链接打开 系统设置 → 隐私与安全性 → 辅助功能。
  `AppDelegate.applicationDidFinishLaunching` 还会调用
  `AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt: true])`
  让 macOS 在首次启动弹自己的授权框。预检通过
  `Coordinator.init(... isAXGranted:)` 注入，让 XCTest（永远不在 AX
  列表里）可以绕过。

- **测试中暴露的 Sparkle 加载 bug**：
  - SwiftPM 只把 `@executable_path/` 写进二进制的 `LC_RPATH`；
    build 脚本现在通过 `install_name_tool` 追加
    `@executable_path/../Frameworks`，让 dyld 能找到 framework。
  - Hardened runtime 的 library validation 拒绝加载
    `Sparkle.framework`，因为 Kerf 和 Sparkle 是各自独立的 ad-hoc 签名
    （没有匹配的 Team Identifier）。新增 `Resources/Kerf.entitlements`
    通过 `com.apple.security.cs.disable-library-validation` 关闭这项检查。

- 旧的不包含 `emptyPlaceholders` 字段的 `AppRule` JSON 持久化数据可以
  干净解码（默认空数组）—— 靠自定义的 `init(from:)`。

## [0.1.0-alpha] — 2026-05-27

首版提交。端到端 macOS AI 文本润色循环。

### Highlights

- **读路径**：AX `kAXSelectedTextAttribute`（Tier 1）→ Cmd+A + Cmd+C
  带 UUID sentinel + 剪贴板恢复状态机（Tier 2）。永远不直接读
  `kAXValueAttribute`（placeholder 误识别问题真实存在）。终端类
  bundle ID 限定只走 Tier 1，避免把整屏 scrollback 都吞了。

- **润色路径**：OpenAI 兼容 chat completions（OpenAI、DeepSeek、
  Anthropic 兼容、Ark、Ollama、LM Studio、各种中转 API）。非流式；只用
  `complete()`。

- **写路径**：`Cmd+V`（保留选区）或 `Cmd+A → Cmd+V`（整个字段），根据
  读取走的 tier 决定。剪贴板还原走 `ClipboardRestoreCoordinator`
  （latest-id + 内容匹配双重 guard），保证快速连按 hotkey 不会污染用户
  剪贴板。

- **Coordinator 状态机**：`idle → reading → polishing → writing → idle`。
  字数门控（`maxTextLength` 硬上限、`confirmTextLength` 软提示 NSAlert）。
  Esc 取消通过全局 `NSEvent` keyDown 监听器，只在流程进行中安装。
  抓取 `AppContext` 保证 AppRule 路由不受 UI 引起的 frontmost 切换影响。

- **Settings**：5 个 tab（通用 / 模型 / 快捷键 / 应用规则 / 场景），
  自定义扁平 Typeless 风格布局 —— 没有 card-on-card 嵌套，只有发丝线
  分隔的行；自定义 `KerfTextField` / `KerfStepper` / `KerfTextArea` /
  `KerfKeyChip` 替换 AppKit 默认控件。侧栏含品牌标识 + 导航 + 版本号
  footer。Settings 由一个普通 `NSWindow` 托管（SwiftUI 的 `Settings`
  scene + `showSettingsWindow:` 在 accessory 策略的菜单栏 app 里不工作）。

- **场景面板**：nonactivating `NSPanel` 双层斜面 vanta + onyx 表面，
  翡翠绿渐变选中态，键盘导航（↑↓ / ↵ / 1-9 / esc），失焦自动隐藏。

- **Toast**：vantablack 胶囊 + vibrancy 背景 + 白色文字 + SF Symbol
  图标徽章，进行中状态有翡翠绿环形渐变扫光动画。一直显示直到被新 toast
  替换。

- **Keychain** 集成 API Key（缓存的 `actor` 避免单次润色循环内反复弹
  系统授权框）。`PreferencesStore` 存非密类设置。

- **32 个单元测试** —— URLProtocol stub 的 LLM 客户端
  （200/401/429/500 + 解码边界）、Coordinator 状态机（empty / blocked /
  unauthorized / 状态推进 / 重入 / 字数门控 / confirm handler 各路径）、
  `ClipboardRestoreCoordinator` actor、`SentinelToken`、`PromptBuilder`、
  `CorrectionEngine`（字面替换）。

### 记录在案的设计决策

- **不做流式**：写回阶段是 Cmd+A+Cmd+V 全字符串替换；流式会让 token 和
  字段状态在 paste 中途交错，让撤销栈复杂化，并且对 CJK 输入法要做 TIS
  输入源切换。可靠性优先。

- **绝不直接读 AX value**：Claude 桌面、VSCode 等 App 把 placeholder
  通过 `kAXValueAttribute` 暴露出来。Cmd+A+C sentinel 往返是唯一通用的
  "字段里有没有真实内容"信号。

- **Toast + ScenePanel 始终保持暗色**（Kerf 身份界面）。Settings 跟随
  系统主题。

### 0.1.0 没做的

- 历史记录 _(已在 Unreleased 中加入)_
- 按 App 占位文字 UI _(已在 Unreleased 中加入)_
- CorrectionEngine 的 `{num}` 通配符 _(已在 Unreleased 中加入)_
- 菜单栏暂停开关 _(已在 Unreleased 中加入)_
- Sparkle 自动更新 _(已在 Unreleased 中加入)_
- DMG 打包和 ad-hoc 签名脚本 _(已在 Unreleased 中加入)_
- 带 `LSUIElement = true` 的正式 `.app` bundle _(已在 Unreleased 中加入)_
- 接到首次启动的 Onboarding 向导 _(已在 Unreleased 中加入)_
- 本地化 _(已在 Unreleased 中加入)_

[Unreleased]: https://example.com/kerf/compare/v0.1.0-alpha...HEAD
[0.1.0-alpha]: https://example.com/kerf/releases/tag/v0.1.0-alpha
