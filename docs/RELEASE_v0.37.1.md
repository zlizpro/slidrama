# 幕演 Slidrama v0.37.1

> 发布日期：2026-12-21 · macOS 14+ · Apple Silicon (arm64) 与 Intel (x86_64) 独立安装包 · 本地优先、离线可用的 Markdown / PDF 演示工具

## 本版修复

### 1. 导出中心弹窗无法使用
- **原因**：`NSAlert.accessoryView` 直接使用 Auto Layout 的 `NSStackView`，没有显式容器 frame，弹窗高度被压缩、控件互相重叠
- **修复**：包进 400×176 显式容器并约束内部 stack
- **结果**：格式、范围、页码、两个复选框、取消/导出…按钮完整显示；实测弹窗 432×314

### 2. 分享中心弹窗同类问题
- 全面排查项目中全部 12 处 `NSAlert.accessoryView`
- 「分享中心」同样使用 `frame = .zero` 的下拉框作为 accessoryView，已改为 380×32 显式容器
- 实测弹窗 412×187，下拉框 380×28，继续/取消按钮正常
- 其余 10 处弹窗均已有显式 frame，无需修改

### 3. 新增回归探针
- `SD_SMOKE_EXPORTCENTER`：断言导出中心 sheet=432×314，下拉框/复选框/按钮尺寸正常
- `SD_SMOKE_SHARECENTER`：断言分享中心 sheet=412×187，下拉框/按钮 frame 正常

### 4. 包含 v0.37.0 全部能力
- Intel x86_64 支持：arm64 与 x86_64 分别构建、独立 DMG，不再合并 universal
- 修复窗口宽度、设置关于页/检查更新、手机遥控升级、Slidrama 品牌统一与旧语法兼容迁移
- `Scripts/build_app.sh` 默认构建主机架构；`Scripts/make_dmg.sh` 分别输出两个架构包并只安装主机架构

## 技术栈

| 层 | 方案 |
| --- | --- |
| 语言与平台 | Swift 6 · SwiftPM · macOS 14+ · arm64 / x86_64 分别构建 |
| 原生界面 | AppKit（编辑器、HUD、观众窗、设置中心、导出/分享中心） |
| 演示渲染 | 内嵌 WKWebView + Reveal.js 4.3.1（vendored，离线） |
| Markdown / YAML | cmark-gfm · Yams |
| 公式 / 图表 / 代码 | KaTeX · Mermaid · highlight.js（全部本地内嵌） |
| 打包与分发 | Release 二进制 + 手工 `.app` + ad-hoc 签名 + 分架构 DMG（hdiutil） |
| 更新检查 | GitHub Releases `/releases/latest` 302 + REST API 兜底 |
| AI 编程工具 | Hermes Agent + deepseek-flash（DeepSeek Flash） |

## 下载哪个包？

| 你的 Mac | 芯片 | 下载文件 |
| --- | --- | --- |
| Apple Silicon（M 系列） | arm64 | `Slidrama-0.37.1-arm64.dmg` |
| Intel Mac | x86_64 | `Slidrama-0.37.1-x86_64.dmg` |

查看方法：Apple 菜单 → 关于本机 → 芯片/处理器（Apple M… 选 arm64；Intel 选 x86_64）。

## 安装

1. 下载对应架构的 DMG
2. 打开 DMG，将 **Slidrama.app** 拖入 **Applications**
3. 本版为 ad-hoc 签名、未做 Apple 公证；若首次启动被 Gatekeeper 拦截，请在「应用程序」中右键 → 打开，或执行：

```bash
xattr -dr com.apple.quarantine /Applications/Slidrama.app
```

已有旧版用户直接覆盖安装即可；偏好、数据与旧 `.muyan` 文件均保留/兼容。

## 校验

- `Slidrama-0.37.1-arm64.dmg` — SHA-256：`7bde2ad618ae455d7e7c836deb982c9d8cd99fe096c19e27e26da6505ae47feb`
- `Slidrama-0.37.1-x86_64.dmg` — SHA-256：`e9c0dd410b1781721a8b1b795f84560d0dfed025d15172387d20ddcbef5702d5`

## 验证记录

- `swift test`：98/98 + 4/4 通过（按要求未跑全量 regression）
- `SD_SMOKE_EXPORTCENTER`：`sheet=432x314` 通过
- `SD_SMOKE_SHARECENTER`：`sheet=412x187` 通过
- arm64 / x86_64 DMG：架构、版本 0.37.1、`hdiutil verify`、`codesign --verify --deep --strict` 通过
- 本机 `/Applications/Slidrama.app`：host 架构 arm64（非 universal）

## 已知限制

- macOS 14+；分别支持 Apple Silicon arm64 与 Intel x86_64，不提供 universal 合并包
- 未做 Developer ID 签名与 Apple 公证
- 不使用 Sparkle 自动更新；检查更新只提示并打开发布页，需手动下载 DMG
- 运行时除背景 iframe 与 GitHub 更新检查外不访问网络

## 许可

项目代码采用 **MIT License**（见仓库 `LICENSE`，Copyright © 2026 zlizpro）。内嵌第三方组件遵循各自许可证，详见 `THIRD_PARTY_NOTICES.md`。

---

# Slidrama v0.37.1 · English

> Released 2026-12-21 · macOS 14+ · separate Apple Silicon (arm64) and Intel (x86_64) installers · local-first Markdown / PDF presentation app

## Fixes

### 1. Export Center sheet was unusable
- **Cause**: `NSAlert.accessoryView` was an Auto Layout `NSStackView` without an explicit container frame, so the sheet collapsed and controls overlapped
- **Fix**: wrapped it in an explicit 400×176 container with constraints
- **Result**: format, range, slides field, both checkboxes and Cancel/Export buttons all display correctly; measured sheet 432×314

### 2. Share Center sheet had the same issue
- Audited all 12 `NSAlert.accessoryView` alerts in the project
- Share Center also passed a zero-frame popup as accessoryView; changed to an explicit 380×32 container
- Measured sheet 412×187, popup 380×28, buttons normal
- The other 10 alerts already use explicit frames and needed no change

### 3. New smoke probes
- `SD_SMOKE_EXPORTCENTER`: asserts sheet=432×314 and accessory controls sized correctly
- `SD_SMOKE_SHARECENTER`: asserts sheet=412×187, popup/button frames normal

### 4. Includes all v0.37.0 capabilities
- Intel x86_64 support: separate arm64 and x86_64 builds/DMGs, no universal merge
- Window width fix, About/update check, phone remote upgrade, Slidrama branding and legacy compatibility migration
- `Scripts/build_app.sh` builds host arch by default; `Scripts/make_dmg.sh` outputs both DMGs and installs only the host arch

## Tech stack

| Layer | Implementation |
| --- | --- |
| Language / platform | Swift 6 · SwiftPM · macOS 14+ · separate arm64 / x86_64 builds |
| Native UI | AppKit (editor, HUD, audience window, Settings, Export/Share Center) |
| Presentation | Embedded WKWebView + Reveal.js 4.3.1 (vendored, offline) |
| Markdown / YAML | cmark-gfm · Yams |
| Math / diagrams / code | KaTeX · Mermaid · highlight.js (all local) |
| Packaging | Release binary + hand-built `.app` + ad-hoc signature + per-arch DMG (hdiutil) |
| Update check | GitHub Releases `/releases/latest` redirect + REST API fallback |
| AI development tools | Hermes Agent + deepseek-flash (DeepSeek Flash) |

## Which download?

| Your Mac | Chip | File |
| --- | --- | --- |
| Apple Silicon (M series) | arm64 | `Slidrama-0.37.1-arm64.dmg` |
| Intel Mac | x86_64 | `Slidrama-0.37.1-x86_64.dmg` |

Check Apple menu → About This Mac → Chip/Processor (Apple M… → arm64; Intel → x86_64).

## Install

1. Download the DMG for your architecture
2. Open the DMG and drag **Slidrama.app** into **Applications**
3. This build is ad-hoc signed and not notarized. If Gatekeeper blocks the first launch, right-click **Slidrama.app → Open** in Applications, or run:

```bash
xattr -dr com.apple.quarantine /Applications/Slidrama.app
```

Existing users can install over the previous app; preferences, data and legacy `.muyan` files are preserved/compatible.

## Checksum

- `Slidrama-0.37.1-arm64.dmg` — SHA-256: `7bde2ad618ae455d7e7c836deb982c9d8cd99fe096c19e27e26da6505ae47feb`
- `Slidrama-0.37.1-x86_64.dmg` — SHA-256: `e9c0dd410b1781721a8b1b795f84560d0dfed025d15172387d20ddcbef5702d5`

## Verification

- `swift test`: 98/98 + 4/4 passed (full regression intentionally skipped per request)
- `SD_SMOKE_EXPORTCENTER`: `sheet=432x314` passed
- `SD_SMOKE_SHARECENTER`: `sheet=412x187` passed
- arm64 / x86_64 DMGs: arch, version 0.37.1, `hdiutil verify`, `codesign --verify --deep --strict` passed
- Local `/Applications/Slidrama.app`: host arch arm64 (not universal)

## Known limitations

- macOS 14+; separate Apple Silicon arm64 and Intel x86_64 builds, no universal bundle
- Ad-hoc signed, not notarized
- No Sparkle auto-update; update checks only notify and open the release page for manual DMG download
- No runtime network access except background iframes and the GitHub update check

## License

Project code is **MIT License** (see `LICENSE`, Copyright © 2026 zlizpro). Bundled third-party components keep their own licenses; see `THIRD_PARTY_NOTICES.md`.
