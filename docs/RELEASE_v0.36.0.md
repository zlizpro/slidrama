# 幕演 Slidrama v0.36.0

> 发布日期：2026-12-20 · macOS 14+ · Apple Silicon (arm64) · 本地优先、离线可用的 Markdown / PDF 演示工具

## 本版亮点

### 1. 品牌与技术标识全面统一为 Slidrama
- 应用：`/Applications/Slidrama.app`，Bundle ID `dev.slidrama.app`，可执行文件 `Slidrama`
- Swift 模块：`Slidrama` / `SlidramaCore`（源码目录 `Sources/Slidrama`、测试 `SlidramaTests` / `SlidramaCoreTests`）
- 新语法：文档级 `slidrama:` frontmatter，页面级 ` ```slidrama ` YAML 块；模板、示例、斜杠菜单、CLI 帮助全部切换
- 新文件/数据：数据包 `.slidrama`（format `slidrama-data`）、旁车 `.slidrama-notes/ink/ocr.json`、PDF 内部 scheme `slidrama-pdf`、偏好 `slidrama.*`、支持目录 `Application Support/Slidrama/`、预览 JS `window.Slidrama` 与 CSS `slidrama-*`
- **旧数据无损兼容（`LegacyCompat`）**：
  - 旧 `muyan:` frontmatter 与 ` ```muyan ` 页面块仍可解析、编辑，编辑时保留旧块键名
  - 旧 `.muyan` 数据包（`muyan-data`）仍可导入
  - 旧 `.muyan-notes/ink/ocr.json` 旁车仍可读取；写入新旁车或清空时清理旧副本，避免旧数据复活
  - 首次启动自动从 `dev.muyan.app` 迁移偏好/窗口状态、把 `Application Support/Muyan/` 复制到 `Slidrama/` 并重写最近文件路径

### 2. 设置新增「关于」页 + 检查更新
- 设置窗口（⌘,）新增「关于」页签：应用图标、名称、版本与简介、GitHub 链接、检查更新按钮、状态文案、启动时自动检查更新开关、MIT 许可及第三方许可说明
- 新增 `UpdateChecker`：
  - 主路径请求 `https://github.com/zlizpro/slidrama/releases/latest`，跟随 302 解析最新 tag（不受 API 限流影响）
  - 失败时回退 GitHub REST API `/repos/zlizpro/slidrama/releases/latest`
  - 语义化版本比较，只有严格更新的版本才判定为有更新
- 发现新版本时显示「前往下载」按钮，直接打开发布页；检查中按钮禁用并显示「检查中…」
- 应用菜单「检查更新…」直接打开设置 → 关于页并立即检查
- 新偏好 `slidrama.autoCheckUpdate`（默认开启）；启动后后台自动检查（探针环境跳过）

### 3. 手机遥控全面升级
- 修复扫码后手机只看到黑色空白页：内嵌 JS 模板中的换行转义错误导致语法错误
- 手势与大点击区：舞台轻点左/右 1/3 翻步，左右滑动切整页
- 下一页预览与跳页：当前/下一页标题、进度条、页码输入跳转、大纲下拉跳转
- 分步动画与整页导航：`stepnext/stepprev`（fragment 感知）与 `slidenext/slideprev`（整页）两套动作
- 防误触：锁定控制、结束演讲二次确认
- 稳定性：Wake Lock 防熄屏、SSE 断线重连并回退轮询、页面恢复后重连
- PWA：manifest、icon、apple-mobile-web-app 元信息、safe-area、浅/深色主题、横屏两栏
- 角色与权限：遥控器 / 提词器 / 观众跟随；服务端按 token 角色强制权限（观众只读 403 `read_only`，提词器仅导航）；Mac 已配对设备列表显示角色并可单独移除
- 手机手写：5 色/粗细/荧光笔，实时投到 Mac 白画布并同步观众
- 页面精简：首屏保留舞台、跳页、上一步/下一步、上一页/下一页、Clicker、黑屏/白屏/冻结；低频控制收进「⚙ 更多控制」

### 4. 其他修复
- 修复重命名后 GitHub 仓库链接误指向 `zlizpro/slidrama`，恢复为 `zlizpro/slidrama`
- 更新 MARP20 / MARP21 探针，适配当前「兼容语法（只读）」与不再插入旧 `<!-- key: value -->` 注释的行为

## 技术栈

| 层 | 方案 |
| --- | --- |
| 语言与平台 | Swift 6 · SwiftPM · macOS 14+ · Apple Silicon arm64 |
| 原生界面 | AppKit（编辑器、HUD、观众窗、设置中心、关于页） |
| 演示渲染 | 内嵌 WKWebView + Reveal.js 4.3.1（vendored，离线） |
| Markdown / YAML | cmark-gfm · Yams |
| 公式 / 图表 / 代码 | KaTeX · Mermaid · highlight.js（全部本地内嵌） |
| 打包与分发 | Release 二进制 + 手工 `.app` + ad-hoc 签名 + DMG（hdiutil） |
| 更新检查 | GitHub Releases `/releases/latest` 302 + REST API 兜底 |
| AI 编程工具 | Hermes Agent + deepseek-flash（DeepSeek Flash） |

## 安装

1. 下载附件 `Slidrama-0.36.0-arm64.dmg`
2. 打开 DMG，将 **Slidrama.app** 拖入 **Applications**
3. 本版为 ad-hoc 签名、未做 Apple 公证；若首次启动被 Gatekeeper 拦截，请在「应用程序」中右键 → 打开，或执行：

```bash
xattr -dr com.apple.quarantine /Applications/Slidrama.app
```

已有旧版 Muyan / Slidrama 用户：首次启动会自动迁移旧偏好、窗口状态与支持目录；旧 `.muyan` 文档、数据包与旁车仍可用。

## 从源码构建

```bash
swift test
bash Scripts/build_app.sh
bash Scripts/make_dmg.sh
```

## 校验

- 产物：`Slidrama-0.36.0-arm64.dmg`
- SHA-256：`6fd2fc063418fccab63d526f5ecf524593d1b2b95d60387dec689821d577e040`

## 已知限制

- 仅支持 macOS 14+、Apple Silicon arm64；未做 Developer ID 签名与 Apple 公证
- 不使用 Sparkle 自动更新；检查更新只提示并打开发布页，需手动下载 DMG
- 应用运行时除背景 iframe 与 GitHub 更新检查外不访问网络；字幕后端依赖已全部离线内嵌
- 旧的 `muyan:` 语法、`.muyan` 数据包/旁车走兼容层（可读可编辑），新文档与新导出统一使用 `slidrama`

## 许可

项目代码采用 **MIT License**（见仓库 `LICENSE`，Copyright © 2026 zlizpro）。内嵌第三方组件遵循各自许可证，详见 `THIRD_PARTY_NOTICES.md`。

---

# Slidrama v0.36.0 · English

> Released 2026-12-20 · macOS 14+ · Apple Silicon (arm64) · local-first Markdown / PDF presentation app

## Highlights

### 1. Unified Slidrama brand and technical identity
- App: `/Applications/Slidrama.app`, bundle ID `dev.slidrama.app`, executable `Slidrama`
- Swift modules: `Slidrama` / `SlidramaCore` (`Sources/Slidrama`, tests `SlidramaTests` / `SlidramaCoreTests`)
- Canonical syntax: deck `slidrama:` frontmatter and per-slide ` ```slidrama ` YAML blocks; templates, samples, slash menu and CLI help updated
- Files/data: `.slidrama` packages (`slidrama-data`), `.slidrama-notes/ink/ocr.json` sidecars, internal PDF scheme `slidrama-pdf`, preferences `slidrama.*`, support folder `Application Support/Slidrama/`, preview JS `window.Slidrama` and CSS `slidrama-*`
- **Backward compatibility (`LegacyCompat`)**:
  - Legacy `muyan:` frontmatter and ` ```muyan ` blocks still parse and edit; editing preserves the old block key
  - Legacy `.muyan` packages (`muyan-data`) still import
  - Legacy `.muyan-notes/ink/ocr.json` sidecars still load; new writes/clears remove stale legacy duplicates
  - First launch migrates preferences/window state from `dev.muyan.app`, copies `Application Support/Muyan/` to `Slidrama/`, and rewrites recent-file paths

### 2. New Settings → About page with update checks
- About tab in Settings (⌘,): icon, name, version and description, GitHub link, Check for Updates button, status text, auto-check-at-launch toggle, MIT and third-party license notices
- New `UpdateChecker`:
  - Primary path follows `https://github.com/zlizpro/slidrama/releases/latest` redirect to the latest tag (no API rate limit)
  - Falls back to GitHub REST API `/repos/zlizpro/slidrama/releases/latest`
  - Semantic version comparison; only a strictly newer version counts as an update
- Shows a Download release button when an update is available; disables the button while checking
- App menu "Check for Updates…" opens Settings → About and checks immediately
- New preference `slidrama.autoCheckUpdate` (on by default); background check at launch (skipped in smoke probes)

### 3. Phone remote upgrade
- Fixed blank black page after pairing caused by newline escaping in the embedded JS template
- Gestures with large touch zones: tap left/right thirds of the stage to step, swipe to change slides
- Next-slide preview, current/next titles, progress bar, page-number jump, outline dropdown jump
- Separate step navigation (`stepnext/stepprev`, fragment-aware) and whole-slide navigation (`slidenext/slideprev`)
- Lock control and end-talk confirmation to prevent accidental taps
- Wake Lock, SSE reconnect with polling fallback, reconnect on visibility change
- PWA manifest/icon, apple-mobile-web-app metadata, safe areas, light/dark themes, landscape two-column layout
- Roles: presenter / prompter / audience; server enforces role permissions (audience read-only 403 `read_only`, prompter navigation only); paired-device list shows roles and supports removal
- Phone ink (5 colors, width, highlighter) draws to the Mac white canvas and syncs to the audience
- Compact first screen: stage, page jump, step/whole-slide navigation, Clicker, black/white/freeze; low-frequency controls under "More controls"

### 4. Other fixes
- Fixed repository links that were accidentally rewritten to `zlizpro/slidrama`; restored `zlizpro/slidrama`
- Updated MARP20 / MARP21 probes for the current read-only legacy syntax behavior (no legacy `<!-- key: value -->` insertion)

## Tech stack

| Layer | Implementation |
| --- | --- |
| Language / platform | Swift 6 · SwiftPM · macOS 14+ · Apple Silicon arm64 |
| Native UI | AppKit (editor, HUD, audience window, Settings, About) |
| Presentation | Embedded WKWebView + Reveal.js 4.3.1 (vendored, offline) |
| Markdown / YAML | cmark-gfm · Yams |
| Math / diagrams / code | KaTeX · Mermaid · highlight.js (all local) |
| Packaging | Release binary + hand-built `.app` + ad-hoc signature + DMG (hdiutil) |
| Update check | GitHub Releases `/releases/latest` redirect + REST API fallback |
| AI development tools | Hermes Agent + deepseek-flash (DeepSeek Flash) |

## Install

1. Download `Slidrama-0.36.0-arm64.dmg`
2. Open the DMG and drag **Slidrama.app** into **Applications**
3. This build is ad-hoc signed and not notarized. If Gatekeeper blocks the first launch, right-click **Slidrama.app → Open** in Applications, or run:

```bash
xattr -dr com.apple.quarantine /Applications/Slidrama.app
```

Existing Muyan / Slidrama users: preferences, window state and the support folder migrate automatically on first launch; old `.muyan` decks, packages and sidecars remain usable.

## Build from source

```bash
swift test
bash Scripts/build_app.sh
bash Scripts/make_dmg.sh
```

## Checksum

- Asset: `Slidrama-0.36.0-arm64.dmg`
- SHA-256: `6fd2fc063418fccab63d526f5ecf524593d1b2b95d60387dec689821d577e040`

## Known limitations

- macOS 14+ and Apple Silicon arm64 only; ad-hoc signed and not notarized
- No Sparkle auto-update; update checks only notify and open the release page for manual DMG download
- No runtime network access except background iframes and the GitHub update check; all presentation assets are bundled offline
- Legacy `muyan:` syntax and `.muyan` packages/sidecars go through the compatibility layer (readable/editable); new documents and exports use `slidrama`

## License

Project code is **MIT License** (see `LICENSE`, Copyright © 2026 zlizpro). Bundled third-party components keep their own licenses; see `THIRD_PARTY_NOTICES.md`.
