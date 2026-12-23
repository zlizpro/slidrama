# 幕演 Slidrama v0.38.0

> 发布日期：2026-12-23 · macOS 14+ · Apple Silicon (arm64) 与 Intel (x86_64) 独立安装包 · 本地优先、离线可用的 Markdown / PDF 演示工具

## 本版亮点

### 1. 原生窗口 chrome（编辑器 + 演讲者界面统一）
- **原生 `NSToolbar` 接管窗口顶部**：撤掉自绘 60pt 顶栏，侧栏通顶（红绿灯压在侧栏上），工具栏控件从侧栏右缘开始；编辑/分屏/预览/正在演讲的分段状态、外观/快速设置/开始演讲全部收进系统工具栏；演讲时同一工具栏切换为 页码 / 总览 / 幕布 / 观众窗
- **原生侧栏**：`NSSplitViewController` sidebar item + `NSVisualEffectView(.sidebar)` 玻璃材质、原生折叠动画、可拖动分隔线；大纲/演示库改 `.sourceList` 样式
- **备忘录式侧栏开关**：无边框纯图标放在侧栏列右上角；模式分段靠右并与 ☾ ✦ ▶ 成组；分段改系统强调色选中 + semibold + 加宽 + 填充 SF Symbol 图标
- **风格统一**：演示者界面 画笔/激光/幕布 激活态统一为强调色蓝底白字，图标全部换填充版 SF Symbol；演示工具栏按钮增加 6pt 间距；工具栏底部新增 1pt 系统色分隔线（编辑态与演讲态都生效）

### 2. 演讲者界面整理
- 演讲中隐藏编辑器顶部工具行（本页/新页/排版/插入/命令面板），不再残留或截断；演讲中展开侧栏只显示紧凑大纲，不再露出分段/＋/‹
- 演讲态收紧编辑器与预览顶部为编辑控件预留的空白条（左侧 38pt→6pt、隐藏重复的预览信息行、预览画布上移）
- 右侧计时器、HUD 与按题切换均保留原有能力（演讲左右分栏预览布局已按要求保持原样）

### 3. 三轮代码体检（并发 / 内存 / 卡顿 / 清理）
- **稳定性**：`RemoteControlServer` 全部状态收敛到串行队列（消除跨线程读写竞争与 `main.sync` × `queue.sync` 死锁），主线程推快照 + 标题缓存、SSE 断连即停；`PDFSchemeHandler` 渲染移到私有串行队列、被 `stop` 的 task 不再收到回调且跳过排队渲染；LAN 分享异步启动 + 后台导出 HTML；PDF OCR 可取消并复用 `PDFDocument`
- **内存与卡顿**：缩略图缓存 LRU 上限 150、换文档清空、离屏 WKWebView 闲置 60s 释放；版本历史快照移后台队列；文档保存/大文件读取/PDF 打开/大文档渲染异步化；HUD 计时器与休息倒计时加入 `.common` run loop mode；修复关窗时可能丢掉最后一次未保存编辑
- **清理**：删除死代码约 350 行；block 观察者改 selector；生产代码 0 个 `window!` / `as!` / `try!`；PDFKit 废弃 API 清零；发布构建 **0 warning**；DebugProbes（约 7000 行）隔离出发布包（`#if DEBUG || SLIDRAMA_SMOKE`）
- **测试**：新增 `AuditRegressionTests`（遥控并发配置、LAN 异步 start + HTTP、PDF 白名单、版本历史快照），`swift test` 共 102 条全通过

## 包含 v0.37.x 全部能力
- 导出中心 / 分享中心弹窗修复、Intel x86_64 支持（分架构独立 DMG）、窗口宽度修复、设置与更新检查、PDF 演示、手机遥控（6 位配对 + 二维码 + PWA）、数据包与版本历史等

## 技术栈

| 层 | 方案 |
| --- | --- |
| 语言与平台 | Swift 6 · SwiftPM · macOS 14+ · arm64 / x86_64 分别构建 |
| 原生界面 | AppKit（NSToolbar / NSSplitViewController 侧栏 / 编辑器 / HUD / 观众窗 / 设置中心） |
| 演示渲染 | 内嵌 WKWebView + Reveal.js 4.3.1（vendored，离线） |
| Markdown / YAML | cmark-gfm · Yams |
| 公式 / 图表 / 代码 | KaTeX · Mermaid · highlight.js（全部本地内嵌） |
| 打包与分发 | Release 二进制 + 手工 `.app` + ad-hoc 签名 + 分架构 DMG（hdiutil） |
| 更新检查 | GitHub Releases `/releases/latest` 302 + REST API 兜底 |
| AI 编程工具 | Hermes Agent + deepseek-flash（DeepSeek Flash） |

## 下载哪个包？

| 你的 Mac | 芯片 | 下载文件 |
| --- | --- | --- |
| Apple Silicon（M 系列） | arm64 | `Slidrama-0.38.0-arm64.dmg` |
| Intel Mac | x86_64 | `Slidrama-0.38.0-x86_64.dmg` |

查看方法：Apple 菜单 → 关于本机 → 芯片/处理器（Apple M… 选 arm64；Intel 选 x86_64）。

## 安装

1. 下载对应架构的 DMG
2. 打开 DMG，将 **Slidrama.app** 拖入 **Applications**
3. 本版为 ad-hoc 签名、未做 Apple 公证；若首次启动被 Gatekeeper 拦截，请在「应用程序」中右键 → 打开，或执行：

```bash
xattr -dr com.apple.quarantine /Applications/Slidrama.app
```

已有旧版用户直接覆盖安装即可；偏好、数据与旧 `.muyan` 文件均保留/兼容。

## 从源码构建 / 打包

```bash
swift test
bash Scripts/build_app.sh     # 单架构 release .app（默认主机架构）
bash Scripts/make_dmg.sh      # 分别构建 arm64 / x86_64 DMG，并只安装主机架构
```

## 校验

- `Slidrama-0.38.0-arm64.dmg` — SHA-256：`03cfeb77c270fd9daf5e65b9b062e4f18d637da4ef276122d06054585f08e705`
- `Slidrama-0.38.0-x86_64.dmg` — SHA-256：`15026ae4d4940bfb1d4b8a6cdf47d6927cf34184c6ea1259186e9061f3f8bb70`

## 验证记录

- `swift test`：102/102 通过（按要求未跑全量 regression 探针）
- 定向探针：`MARP0` / `MARP12` / `MARP15` / `THUMBRENDER` / `EDITOR2` / `PDF` / `PDFEXPORT` / `SECURITY` / `MARP13` / `MARP14` / `MARP16` / `PDFOCR` / `PDFSWITCH` / `SPLIT2` / `HOLD` / `PRESENTBAR` 通过
- release 干净构建：0 warning
- arm64 / x86_64 DMG：架构、版本 0.38.0、`hdiutil verify`、`codesign --verify --deep --strict` 通过
- 本机 `/Applications/Slidrama.app`：host arch arm64（非 universal）

## 已知限制

- macOS 14+；Apple Silicon 与 Intel 分别独立构建，无 universal 包
- ad-hoc 签名、未公证
- 无 Sparkle 自动更新；仅提示新版本并打开 Release 页手动下载 DMG
- 除背景 iframe 与 GitHub 更新检查外无运行时网络访问

## 许可

项目代码采用 **MIT License**（见 `LICENSE`，Copyright © 2026 zlizpro）。内嵌第三方组件遵循各自许可，见 `THIRD_PARTY_NOTICES.md`。

---

# Slidrama v0.38.0 · English

> Released 2026-12-23 · macOS 14+ · separate Apple Silicon (arm64) and Intel (x86_64) installers · local-first, offline Markdown / PDF presentation app

## Highlights

### 1. Native window chrome (editor + presenter)
- **Native `NSToolbar`** takes over the window top: the custom 60pt header is gone, the sidebar runs full height (traffic lights over the sidebar), toolbar controls start at the sidebar's trailing edge; Edit/Split/Preview & presenting segmented control, appearance/quick settings/present live in the system toolbar; while presenting it swaps to Page / Overview / Curtain / Audience items
- **Native sidebar**: `NSSplitViewController` sidebar item with `NSVisualEffectView(.sidebar)` material, native collapse animation, draggable divider; outline/library lists use `.sourceList`
- **Notes-style sidebar toggle** (borderless icon at the sidebar column's top-right); view-mode segmented aligned right next to ☾ ✦ ▶; accent-filled selected segment with semibold text and filled SF Symbols
- **Consistent button language**: presenter toolbar/HUD active buttons use accent-blue fill + white text; filled SF Symbols everywhere; 6pt spacing between presenter toolbar buttons; 1pt system separator under the toolbar (edit + presenting)

### 2. Presenter layout cleanup
- The editor tool row (Slide / New Slide / Arrange / Insert / Command Palette) is hidden during presentation; toggling the sidebar while presenting keeps the compact outline header only
- Dead top bands in presentation are collapsed (editor scroll top 38→6pt, redundant preview info label hidden, preview stage lifted)
- Timer, HUD, page jump and other presenter capabilities unchanged; side-by-side presenter preview layout kept as before

### 3. Three rounds of code audit (concurrency / memory / jank / cleanup)
- **Stability**: `RemoteControlServer` state confined to its serial queue (no data races, no `main.sync` × `queue.sync` deadlock), main-thread snapshot push + cached titles, SSE pump stops on disconnect; `PDFSchemeHandler` renders on a private serial queue and never messages stopped tasks; LAN share starts asynchronously with background HTML export; PDF OCR is cancellable and reuses one `PDFDocument`
- **Memory & jank**: bounded 150-image LRU thumbnail cache, cleared per document, offscreen WKWebView released after 60s idle; version history snapshots on a background queue; async document save / large-file read / PDF open / large-deck render; timers registered in `.common` run loop mode; closing the window now flushes a pending debounced autosave
- **Cleanup**: ~350 lines of dead code removed; block observer → selector; zero `window!` / `as!` / `try!` in production code; no deprecated PDFKit APIs; release build has **0 warnings**; the ~7,000-line DebugProbes harness is gated out of release builds (`#if DEBUG || SLIDRAMA_SMOKE`)
- **Tests**: new `AuditRegressionTests` (remote concurrency, async LAN start + HTTP, PDF allowlist, history snapshots); `swift test` 102 tests all green

## Includes all of v0.37.x
- Export Center / Share Center dialog fixes, Intel x86_64 support (separate per-arch DMGs), window-width fix, settings & update checker, PDF presentation, phone remote (6-digit pairing + QR + PWA), data packages & version history, etc.

## Tech stack

| Layer | Choice |
| --- | --- |
| Language / platform | Swift 6 · SwiftPM · macOS 14+ · arm64 and x86_64 built separately |
| Native UI | AppKit (NSToolbar / NSSplitViewController sidebar / editor / HUD / audience window / settings) |
| Rendering | Embedded WKWebView + Reveal.js 4.3.1 (vendored, offline) |
| Markdown / YAML | cmark-gfm · Yams |
| Math / diagrams / code | KaTeX · Mermaid · highlight.js (all bundled locally) |
| Packaging | Release binary + hand-built `.app` + ad-hoc signing + per-arch DMG (hdiutil) |
| Update check | GitHub Releases `/releases/latest` 302 + REST API fallback |
| AI dev tools | Hermes Agent + deepseek-flash (DeepSeek Flash) |

## Which DMG?

| Your Mac | Chip | Download |
| --- | --- | --- |
| Apple Silicon (M series) | arm64 | `Slidrama-0.38.0-arm64.dmg` |
| Intel Mac | x86_64 | `Slidrama-0.38.0-x86_64.dmg` |

Check: Apple menu → About This Mac → Chip/Processor.

## Installation

1. Download the DMG for your architecture
2. Open the DMG and drag **Slidrama.app** into **Applications**
3. This build is ad-hoc signed and not notarized. If Gatekeeper blocks the first launch, right-click **Slidrama.app → Open** in Applications, or run:

```bash
xattr -dr com.apple.quarantine /Applications/Slidrama.app
```

Existing users can install over the previous app; preferences, data and legacy `.muyan` files are preserved/compatible.

## Build from source

```bash
swift test
bash Scripts/build_app.sh     # release .app for the host arch
bash Scripts/make_dmg.sh      # per-arch arm64 / x86_64 DMGs, installs host arch only
```

## Checksum

- `Slidrama-0.38.0-arm64.dmg` — SHA-256: `03cfeb77c270fd9daf5e65b9b062e4f18d637da4ef276122d06054585f08e705`
- `Slidrama-0.38.0-x86_64.dmg` — SHA-256: `15026ae4d4940bfb1d4b8a6cdf47d6927cf34184c6ea1259186e9061f3f8bb70`

## Verification

- `swift test`: 102/102 passed (full regression probes intentionally skipped per request)
- Targeted probes: `MARP0` / `MARP12` / `MARP15` / `THUMBRENDER` / `EDITOR2` / `PDF` / `PDFEXPORT` / `SECURITY` / `MARP13` / `MARP14` / `MARP16` / `PDFOCR` / `PDFSWITCH` / `SPLIT2` / `HOLD` / `PRESENTBAR` passed
- Clean release build: 0 warnings
- arm64 / x86_64 DMGs: arch, version 0.38.0, `hdiutil verify`, `codesign --verify --deep --strict` passed
- Local `/Applications/Slidrama.app`: host arch arm64 (not universal)

## Known limitations

- macOS 14+; separate Apple Silicon arm64 and Intel x86_64 builds, no universal bundle
- Ad-hoc signed, not notarized
- No Sparkle auto-update; update checks only notify and open the release page for manual DMG download
- No runtime network access except background iframes and the GitHub update check

## License

Project code is **MIT License** (see `LICENSE`, Copyright © 2026 zlizpro). Bundled third-party components keep their own licenses; see `THIRD_PARTY_NOTICES.md`.
