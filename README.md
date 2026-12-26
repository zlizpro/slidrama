# 幕演（Slidrama）

[English](README.en.md) | 简体中文

**本地优先的 macOS 演示 App**：内置 Markdown 编辑器 + Reveal.js 实时预览 + 集成演讲者界面 + 观众窗，同时支持把 **PDF 直接作为演示文稿** 播放。纯 Swift 实现，零 Node、零浏览器依赖，资源全部内嵌，首次启动即可完全离线使用。

> 当前版本：**v0.39.0**（macOS 14+ · Apple Silicon / Intel；分别提供 arm64 与 x86_64 两个独立 DMG）；main 分支持续增加功能，最新能力见下方功能说明。
>
> 英文品牌名：**Slidrama**（原名 Muyan）。内部模块、Bundle ID 已统一为 Slidrama；旧文档中的 `muyan:` 语法、`.muyan` 数据包/旁车与旧设置会自动兼容并迁移。

> **本项目使用 Hermes + deepseek-flash 编程工具开发（Hermes Agent + DeepSeek Flash）。** 欢迎感兴趣的朋友一起来增加新的功能、完善程序——欢迎提交 Issue 和 Pull Request！

## 功能亮点

> 完整更新记录见 [CHANGELOG](docs/CHANGELOG.md)。
>
> 最新版本（v0.39.0）：新增 Sparkle 2 自动更新（GitHub Pages appcast，按 arm64/x86_64 分 feed，稳定自签身份签名）；旧版用户手动安装本版后后续可自动更新；原生 NSToolbar + 通顶原生侧栏（备忘录式侧栏开关、模式分段靠右强调色、统一按钮语义与分隔线）；演讲态隐藏编辑工具行、收紧顶部留白、按钮间距优化；三轮代码体检修复并发死锁/PDF 渲染崩溃/内存与卡顿问题，release 构建 0 警告。

- **Markdown 边写边演示**：内置编辑器（语法高亮、大纲、实时预览、自动保存、外部修改冲突提示、斜杠命令、表格/代码/图片快捷操作）配内嵌 WKWebView + Reveal.js 4.3.1；直接打开 `.md` 即可演示，无需浏览器。
- **一套简洁语法 + 完整 Reveal 能力**：`slidrama:` frontmatter 与页首 ` ```slidrama ` YAML 块，支持语义布局、渐变/背景、全局层、图标、代码分组等；兼容 Reveal / Marp / Slidev 只读写法与旧 `muyan:` 语法。包含 11 套主题、6 种转场、19 种 fragment 动效、Auto-Animate、垂直子页、逐行代码高亮、KaTeX、Mermaid、highlight.js、自动播放、总览与搜索，全部本地离线。
- **集成演讲者 HUD**：编辑器窗口内左侧大纲 + 中间预览 + 右侧演讲台（备注、下一页缩略图、计时/倒计时、页码跳转、总览、黑屏/白屏/冻结/休息、防息屏）；仅此一个演讲界面。
- **画笔 / 白画布 / 激光**：按页保存笔迹旁车（不修改源文件），支持撤销/重做、荧光笔、白画布、激光拖尾与自定义指针外观；观众窗实时镜像。
- **观众窗 + 手机遥控**：单屏 16:9 浮窗、多屏无边框全屏，可直接点击/键盘操作并回传主控；局域网 6 位配对 + 二维码，手机 PWA 支持手势翻页、下一页预览、大纲/页码跳转、分步与整页导航、黑/白屏/冻结、计时、手机手写、提词器/观众只读角色、Wake Lock 与断线重连。
- **PDF 演示**：直接打开 PDF（源只读），书签/缩略图导航、全文搜索与 Vision OCR、每页备注、矢量批注导出、白画布、缩放平移、自动重载。
- **导出与数据**：Markdown/PDF 导出、PNG、带批注 PDF、`.slidrama` 数据包（备注/笔迹/OCR/设置）、版本历史与已存文档数据管理。
- **设置与外观**：通用 / 演示库 / 编辑器 / 主题中心 / 演示 / 数据 / 关于（版本信息、GitHub、检查更新、启动自动检查）；简体中文 / English 双语与浅/深色外观。

## 技术栈

| 层 | 技术 |
|---|---|
| 语言 / 构建 | Swift 6（SwiftPM）、arm64 + x86_64 分别构建、macOS 14+ |
| 界面 | AppKit（NSWindow / NSTextView / NSToolbar）、WKWebView |
| 幻灯片运行时 | Reveal.js 4.3.1（随 App 内嵌，含 highlight / math / notes / zoom / search 插件） |
| PDF | PDFKit（打开/渲染/大纲/搜索/导出）、CoreGraphics（矢量 PDF + 笔迹叠加）、自定义 `slidrama-pdf://` URL scheme handler、NSCache |
| Markdown | cmark-gfm（`swift-cmark-gfm`）+ Yams（YAML frontmatter） |
| 公式/图表 | KaTeX 0.16.11、Mermaid 10.9.1、highlight.js |
| 纯逻辑模块 | SlidramaCore（计时模型 / 遥控配对策略，独立单测） |
| 手机遥控 | Network.framework（NWListener 本地 HTTP/SSE）、CoreImage（二维码） |
| 其他 | FSEvents（C shim）、SkyLight 私有 API（桌面/显示器移动，dlsym 容错降级） |
| 分发 | SwiftPM release binary + 手工 .app bundle + ad-hoc 签名 + DMG（hdiutil；arm64 / x86_64 分别构建） |
| AI 编程工具 | **Hermes Agent + deepseek-flash (DeepSeek Flash)** |

运行期**不访问外部网络**（背景 iframe 由用户在文档中显式指定、以及你在「关于」页或启动时开启的 GitHub 更新检查除外）；手机遥控默认关闭，仅在你主动开启后监听本机局域网端口。

## 安装（DMG）

1. 从 [Releases](https://github.com/zlizpro/slidrama/releases) 下载对应架构的 DMG：Apple Silicon 选 `Slidrama-0.39.0-arm64.dmg`，Intel Mac 选 `Slidrama-0.39.0-x86_64.dmg`
2. 打开 DMG，把 **Slidrama.app** 拖入 **Applications**
3. 首次启动若被 Gatekeeper 拦截（本应用使用项目自签证书 `Slidrama Signing` 签名、未做 Apple 公证），在「应用程序」里**右键 → 打开**，或执行：

```bash
xattr -dr com.apple.quarantine /Applications/Slidrama.app
```

当前 DMG 已带 Applications 快捷方式，拖入即完成安装。

> 架构说明：`arm64` 包用于 Apple Silicon，`x86_64` 包用于 Intel Mac（macOS 14+）。两者独立构建、独立打包；源码构建默认只安装当前主机架构。

## 从源码构建 / 打包

环境要求：macOS 14+、Xcode Command Line Tools（Swift 6）；按架构分别构建 Apple Silicon（arm64）与 Intel（x86_64）。

```bash
swift run                        # 开发运行
swift test                       # 单元测试（18 项）
bash Scripts/build_app.sh        # 当前主机架构 release 编译 + 打包 + ad-hoc 签名 + 安装到 /Applications
# 交叉构建：SLIDRAMA_ARCH=x86_64 bash Scripts/build_app.sh [dest_dir]
bash Scripts/make_dmg.sh         # 分别构建 arm64 / x86_64 两个 DMG，并只安装当前主机架构
bash Scripts/regression.sh       # 一键回归：22 项单测 + 10 个核心 GUI 探针 + 实时手机遥控检查（13 项）
```

- `Scripts/build_app.sh` 生成 `build/Slidrama.app` 并复制到 `/Applications/Slidrama.app`
- `Scripts/make_dmg.sh` 额外生成 UDZO 格式 DMG（内含 `Slidrama.app` 与 `Applications` 链接）并执行 `hdiutil verify`

## 快捷键

| 键 | 作用 |
|---|---|
| ⌘N / ⌘O / ⌘S | 新建 / 打开 / 保存 |
| ⌘, | 设置 |
| ⌘⏎ | 开始 / 结束演讲（演讲界面集成在编辑器窗口内） |
| Esc | 结束演讲；本机全屏观众窗时先退出全屏 |
| ⌘0 | 显示编辑器窗口 |
| ⌘\\ | 切换分栏 |
| ⌘. | 焦点到预览 |
| ⌘⇧F | 演示库搜索 |
| ⌃⇧F | 在幻灯片中搜索（Reveal Search；PDF 用显示菜单的 PDF 全文搜索） |
| O | 总览模式 |
| B | 观众窗黑屏 / 恢复（黑屏时锁定导航） |
| W | 观众窗白屏 / 恢复（白屏时锁定导航） |
| L | 激光笔（演讲中） |
| F | 冻结 / 解除冻结观众画面（演讲中） |
| ⇧→ / ⇧← | PDF 下一帧 / 上一帧（演讲中，跳过构建步骤） |
| P | 画笔批注（演讲中） |
| ☕ | HUD「休息 Break」按钮选择分钟数，再点结束休息（或 Esc/Space/Return） |
| Z | 撤销上一笔批注（演讲中） |
| ⇧Z | 重做上一笔批注（演讲中） |
| ⌃⇧K | 白画布 / 回到当前页（每页独立笔迹层） |
| ⌃G | 返回上一页（当前页与上一访问页切换） |
| ← → ↑ ↓ / Space / PageUp / PageDown | 翻页（演讲中） |
| 观众窗内：左键 / 右键 | 下一页 / 上一页 |

## 项目结构

```
Sources/
├── FSEventsShim/            FSEvents C 封装（SDK 27 回调签名）
└── Slidrama/
    ├── main.swift / AppDelegate.swift       入口 + 菜单
    ├── AppModel.swift                       Document + 演示状态 + 多窗协调 + 手机遥控状态
    ├── MarkdownPipeline.swift               YAML/frontmatter、--- 与 -- 分页、cmark-gfm→HTML
    ├── RevealJSBridge.swift                 Reveal 模板 + JS 桥（导航/片段/批注/激光/白板/黑屏/白屏/搜索）
    ├── PreviewWebView.swift                 WKWebView 封装（消息桥、远程导航、PDF scheme）
    ├── EditorWindowController.swift         分栏编辑器 + 集成演讲者界面 + PDF 侧边栏/大纲
    ├── PresentationHUD.swift                右侧 HUD（工具栏/计时/备注/下一页/页码 ▾ 菜单）
    ├── PresenterWindows.swift               观众窗（浮窗/全屏/显示器与桌面/悬停控件）
    ├── PDFDeck.swift                        PDFKit 读取、书签/搜索、备注、按需缩略图
    ├── PDFSchemeHandler.swift               slidrama-pdf:// 按需渲染 + NSCache
    ├── PDFInkExporter.swift                 导出带批注 PDF（保留矢量 + 叠加笔迹）
    ├── PDFNavigatorController.swift         PDF 悬浮缩略图面板 + 全文搜索
    ├── RemoteControlServer.swift            局域网 HTTP/SSE 手机遥控服务（配对/设备 token）
  ├── RemotePairingStore.swift             已配对遥控设备 token 持久化
    ├── PointerSettingsWindowController.swift 自定义激光/指针外观编辑器
    ├── RevealCatalog.swift                  速查表目录（fragment/背景/Auto-Animate/代码行等）
    ├── RevealHelpWindow.swift               速查表窗口（⌘/）
    ├── MarkdownTextView.swift / MarkdownEditing.swift / MarkdownHighlighter.swift
    ├── DeckTemplates.swift / NewDeckSheet.swift / ThemeSheet.swift
    ├── DesktopSpaces.swift                  桌面枚举与移动（SkyLight）
    ├── LibrarySearchWindow.swift            全库搜索窗口
    ├── SettingsWindow.swift / SettingsStore.swift
    ├── WelcomeWindow.swift / EditorToolbar.swift / EditorStyle.swift
    ├── FileWatcher.swift / DeckHistory.swift / L10n.swift / DebugProbes.swift
Assets/SlideView/            Reveal.js 4.3.1 + 主题 + 插件 + KaTeX + Mermaid（内嵌离线）
Scripts/build_app.sh         release 构建 + .app 打包 + 签名 + 安装
Scripts/make_dmg.sh          DMG 打包 + 校验
Tests/                       MarkdownPipeline / 编辑 / 桥接单元测试
docs/                        ARCHITECTURE / CHANGELOG / PROGRESS / ROADMAP / PDF 系列文档等
```

## 文档

- 架构与数据流：[docs/ARCHITECTURE.md](docs/ARCHITECTURE.md)
- 进度仪表盘：[docs/PROGRESS.md](docs/PROGRESS.md)
- 更新日志：[docs/CHANGELOG.md](docs/CHANGELOG.md)
- 路线图：[docs/ROADMAP.md](docs/ROADMAP.md)
- PDF 演示方案与架构：[docs/PDF_PRESENTATION_PLAN.md](docs/PDF_PRESENTATION_PLAN.md)、[docs/PDF_ARCHITECTURE.md](docs/PDF_ARCHITECTURE.md)
- PDF P1/P2/P3 进度：[PDF_P1_PLAN.md](docs/PDF_P1_PLAN.md)、[PDF_P2_PLAN.md](docs/PDF_P2_PLAN.md)、[PDF_P3_PLAN.md](docs/PDF_P3_PLAN.md)
- PDF 后续增强方案（P4–P7）：[docs/PDF_ENHANCEMENT_PLAN.md](docs/PDF_ENHANCEMENT_PLAN.md)
- 第三方组件声明：[THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)

## 参与贡献

欢迎感兴趣的朋友一起来增加新功能、完善程序！无论是功能建议、Bug 反馈、文档改进、UI 打磨、测试还是 Pull Request 都非常欢迎。

1. Fork 本仓库并创建功能分支
2. 提交 PR 前先跑 `swift test`
3. 较大的改动建议先开 Issue 讨论
4. 提交即表示你的贡献以本项目的 MIT License 授权

## License

- 项目代码采用 **MIT License**，见 [LICENSE](LICENSE)（Copyright © 2026 zlizpro）
- 内嵌第三方组件遵循各自许可证：Reveal.js / KaTeX / Mermaid（MIT）、highlight.js（BSD-3-Clause）、cmark-gfm（BSD-2-Clause）、Yams（MIT）等，详见 [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)

## 已知限制

- 仅支持 macOS 14+、Apple Silicon（arm64）
- ad-hoc 签名，未做 Apple 开发者公证（首次启动需右键打开）
- PDF 演示当前不支持：表单/内嵌视频/JS 动作（后续可选增强）
- PDF 仅支持无密码可打开的文档；加密/损坏 PDF 会提示无法打开
- 手机遥控为局域网 HTTP（无 TLS），依靠 6 位配对码换设备 token（存 UserDefaults），仅用于可信局域网；移除设备即时失效
- 不实现多设备 Multiplex；背景 iframe 需要联网
