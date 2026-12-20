# 幕演 Slidrama v0.36.1

> 发布日期：2026-12-20 · macOS 14+ · Apple Silicon (arm64) · 本地优先、离线可用的 Markdown / PDF 演示工具

## 本版修复

### 编辑器窗口宽度无法自由调整
- 根因：顶栏文件名与路径标签使用默认的高抗压缩优先级参与 Auto Layout，连同居中的模式切换控件把窗口最小宽度顶到约 1199pt；虽然 `contentMinSize` 是 960，但实际只能在约 1199pt 到屏幕边缘之间微调，看起来像宽度被锁死、只能拉高度
- 修复：
  - 文件名改为尾部截断（`byTruncatingTail`），水平抗压缩优先级降为 600
  - 路径保持中间截断，水平抗压缩优先级降为 300
  - 文件名为 44pt 最小宽度设置较低优先级；窄窗口下标题/路径截断而不撑住窗口
  - 窗口最小宽度继续沿用 `contentMinSize = 960`
- 验证：系统窗口尺寸接口实测 900 / 1100 / 1350 均可调整（最小收到约 983pt，屏幕内可拉宽到 1350+）

### 其他
- 仓库地址统一为 `https://github.com/zlizpro/slidrama`（README、关于页检查更新、发布链接）
- README 功能亮点精简为 8 条核心能力，版本更新记录统一链接到 CHANGELOG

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

1. 下载附件 `Slidrama-0.36.1-arm64.dmg`
2. 打开 DMG，将 **Slidrama.app** 拖入 **Applications**
3. 本版为 ad-hoc 签名、未做 Apple 公证；若首次启动被 Gatekeeper 拦截，请在「应用程序」中右键 → 打开，或执行：

```bash
xattr -dr com.apple.quarantine /Applications/Slidrama.app
```

已有旧版或 v0.36.0 用户可直接覆盖安装；偏好与数据自动保留。

## 从源码构建

```bash
swift test
bash Scripts/build_app.sh
bash Scripts/make_dmg.sh
```

## 校验

- 产物：`Slidrama-0.36.1-arm64.dmg`
- SHA-256：`15a1e42a3be510a9417a9ee3da597131adba4c6a3e1d6f830265b8dd4dfe2845`

## 许可

项目代码采用 **MIT License**（见仓库 `LICENSE`，Copyright © 2026 zlizpro）。内嵌第三方组件遵循各自许可证，详见 `THIRD_PARTY_NOTICES.md`。

---

# Slidrama v0.36.1 · English

> Released 2026-12-20 · macOS 14+ · Apple Silicon (arm64) · local-first Markdown / PDF presentation app

## Fixes in this release

### Editor window width could not be resized freely
- Root cause: the header's file title and path labels kept their default high anti-compression priorities in Auto Layout; together with the centered Edit/Split/Preview control they pushed the window's effective minimum width to about 1199pt (despite `contentMinSize` being 960). The window could only be nudged between ~1199pt and the screen edge, which felt like the width was locked while height still resized.
- Fix:
  - File title now truncates at the tail (`byTruncatingTail`) with horizontal compression resistance lowered to 600
  - Path keeps middle truncation with horizontal compression resistance lowered to 300
  - A 44pt minimum title width gets a lower priority; on narrow windows the labels truncate instead of holding the window open
  - Minimum window width continues to use `contentMinSize = 960`
- Verified: the system window-size API adjusts to 900 / 1100 / 1350 as requested (clamped to ~983pt minimum, screen edge maximum)

### Other
- Repository links unified to `https://github.com/zlizpro/slidrama` (README, About update checker, release links)
- README feature highlights trimmed to 8 core bullets; per-release history links to CHANGELOG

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

1. Download `Slidrama-0.36.1-arm64.dmg`
2. Open the DMG and drag **Slidrama.app** into **Applications**
3. This build is ad-hoc signed and not notarized. If Gatekeeper blocks the first launch, right-click **Slidrama.app → Open** in Applications, or run:

```bash
xattr -dr com.apple.quarantine /Applications/Slidrama.app
```

Existing users (including v0.36.0) can install over the previous app; preferences and data are preserved.

## Build from source

```bash
swift test
bash Scripts/build_app.sh
bash Scripts/make_dmg.sh
```

## Checksum

- Asset: `Slidrama-0.36.1-arm64.dmg`
- SHA-256: `15a1e42a3be510a9417a9ee3da597131adba4c6a3e1d6f830265b8dd4dfe2845`

## License

Project code is **MIT License** (see `LICENSE`, Copyright © 2026 zlizpro). Bundled third-party components keep their own licenses; see `THIRD_PARTY_NOTICES.md`.
