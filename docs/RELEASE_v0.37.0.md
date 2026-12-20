# 幕演 Slidrama v0.37.0

> 发布日期：2026-12-20 · macOS 14+ · Apple Silicon (arm64) 与 Intel (x86_64) 独立安装包 · 本地优先、离线可用的 Markdown / PDF 演示工具

## 本版亮点

### 1. 新增 Intel x86_64 支持
- v0.37.0 起分别提供两个独立 DMG，不再合并 universal：
  - **Apple Silicon（M1/M2/M3/M4 等）**：`Slidrama-0.37.0-arm64.dmg`
  - **Intel Mac**：`Slidrama-0.37.0-x86_64.dmg`
- 构建脚本按架构单架构编译与打包：
  - `bash Scripts/build_app.sh` 默认构建并安装当前主机架构
  - `SLIDRAMA_ARCH=x86_64 bash Scripts/build_app.sh [dest_dir]` 交叉构建 Intel 版
  - `bash Scripts/make_dmg.sh` 分别生成 `-arm64.dmg` 与 `-x86_64.dmg`，最后只把当前主机架构安装到 `/Applications`
- x86_64 版本已在 Rosetta 下实际运行验证（关于/检查更新、PDF FIXTURE 探针均通过）

### 2. 包含 v0.36.1 修复与 v0.36.0 功能
- 修复编辑器窗口宽度被顶栏文件名/路径标签约束卡在约 1199pt、无法自由拉宽拉窄的问题
- 品牌与技术标识统一为 Slidrama（旧 `muyan:` 语法、`.muyan` 数据包/旁车、旧偏好与支持目录自动兼容迁移）
- 设置 → 关于页 + 检查更新（GitHub Releases `releases/latest` 302 + REST API 兜底）
- 手机遥控升级：手势翻页、下一页预览、大纲/页码跳转、分步/整页导航、角色权限、PWA、手机手写
- 仓库地址与文档链接统一为 `https://github.com/zlizpro/slidrama`

## 技术栈

| 层 | 方案 |
| --- | --- |
| 语言与平台 | Swift 6 · SwiftPM · macOS 14+ · arm64 / x86_64 分别构建 |
| 原生界面 | AppKit（编辑器、HUD、观众窗、设置中心、关于页） |
| 演示渲染 | 内嵌 WKWebView + Reveal.js 4.3.1（vendored，离线） |
| Markdown / YAML | cmark-gfm · Yams |
| 公式 / 图表 / 代码 | KaTeX · Mermaid · highlight.js（全部本地内嵌） |
| 打包与分发 | Release 二进制 + 手工 `.app` + ad-hoc 签名 + 分架构 DMG（hdiutil） |
| 更新检查 | GitHub Releases `/releases/latest` 302 + REST API 兜底 |
| AI 编程工具 | Hermes Agent + deepseek-flash（DeepSeek Flash） |

## 下载哪个包？

| 你的 Mac | 芯片 | 下载文件 |
| --- | --- | --- |
| Apple Silicon（M 系列） | arm64 | `Slidrama-0.37.0-arm64.dmg` |
| Intel Mac | x86_64 | `Slidrama-0.37.0-x86_64.dmg` |

查看方法： 菜单 → 关于本机 → 芯片/处理器（Apple M… 选 arm64；Intel 选 x86_64）。

## 安装

1. 下载对应架构的 DMG
2. 打开 DMG，将 **Slidrama.app** 拖入 **Applications**
3. 本版为 ad-hoc 签名、未做 Apple 公证；若首次启动被 Gatekeeper 拦截，请在「应用程序」中右键 → 打开，或执行：

```bash
xattr -dr com.apple.quarantine /Applications/Slidrama.app
```

已有旧版用户直接覆盖安装即可；偏好、数据与旧 `.muyan` 文件均保留/兼容。

## 从源码构建

```bash
swift test
bash Scripts/build_app.sh                       # 当前主机架构
bash Scripts/make_dmg.sh                        # 分别生成 arm64 / x86_64 DMG
SLIDRAMA_ARCH=x86_64 bash Scripts/build_app.sh [dest]
```

## 校验

- `Slidrama-0.37.0-arm64.dmg` — SHA-256：`483fef03d4e01e3617460f1284d1e00429e7731c81e41b2d08de680867df2b9d`
- `Slidrama-0.37.0-x86_64.dmg` — SHA-256：`004ff6621c449dfa3ee251f7205e224912d9055a6f2850921afe34da09168668`

## 已知限制

- macOS 14+；分别支持 Apple Silicon arm64 与 Intel x86_64，不提供 universal 合并包
- 未做 Developer ID 签名与 Apple 公证
- 不使用 Sparkle 自动更新；检查更新只提示并打开发布页，需手动下载 DMG
- 运行时除背景 iframe 与 GitHub 更新检查外不访问网络

## 许可

项目代码采用 **MIT License**（见仓库 `LICENSE`，Copyright © 2026 zlizpro）。内嵌第三方组件遵循各自许可证，详见 `THIRD_PARTY_NOTICES.md`。

---

# Slidrama v0.37.0 · English

> Released 2026-12-20 · macOS 14+ · separate Apple Silicon (arm64) and Intel (x86_64) installers · local-first Markdown / PDF presentation app

## Highlights

### 1. Intel x86_64 support
- Starting with v0.37.0 there are two separate DMGs (no universal merge):
  - **Apple Silicon (M1/M2/M3/M4…)**: `Slidrama-0.37.0-arm64.dmg`
  - **Intel Macs**: `Slidrama-0.37.0-x86_64.dmg`
- Per-architecture build and packaging:
  - `bash Scripts/build_app.sh` builds and installs the host architecture by default
  - `SLIDRAMA_ARCH=x86_64 bash Scripts/build_app.sh [dest_dir]` cross-builds the Intel app
  - `bash Scripts/make_dmg.sh` produces both `-arm64.dmg` and `-x86_64.dmg`, then installs only the host architecture to `/Applications`
- The x86_64 build was exercised under Rosetta (About/update check and PDF FIXTURE probes passed)

### 2. Includes v0.36.1 fixes and v0.36.0 features
- Fixed the editor window width being pinned near 1199pt by header label constraints
- Unified Slidrama brand and technical identity (legacy `muyan:` syntax, `.muyan` packages/sidecars, old preferences and support folder stay compatible/migrate automatically)
- Settings → About with Check for Updates (GitHub Releases `releases/latest` redirect + REST API fallback)
- Phone remote upgrade: gestures, next-slide preview, outline/page jump, step/whole-slide navigation, role permissions, PWA, phone ink
- Repository and docs links unified to `https://github.com/zlizpro/slidrama`

## Tech stack

| Layer | Implementation |
| --- | --- |
| Language / platform | Swift 6 · SwiftPM · macOS 14+ · separate arm64 / x86_64 builds |
| Native UI | AppKit (editor, HUD, audience window, Settings, About) |
| Presentation | Embedded WKWebView + Reveal.js 4.3.1 (vendored, offline) |
| Markdown / YAML | cmark-gfm · Yams |
| Math / diagrams / code | KaTeX · Mermaid · highlight.js (all local) |
| Packaging | Release binary + hand-built `.app` + ad-hoc signature + per-arch DMG (hdiutil) |
| Update check | GitHub Releases `/releases/latest` redirect + REST API fallback |
| AI development tools | Hermes Agent + deepseek-flash (DeepSeek Flash) |

## Which download?

| Your Mac | Chip | File |
| --- | --- | --- |
| Apple Silicon (M series) | arm64 | `Slidrama-0.37.0-arm64.dmg` |
| Intel Mac | x86_64 | `Slidrama-0.37.0-x86_64.dmg` |

Check Apple menu → About This Mac → Chip/Processor (Apple M… → arm64; Intel → x86_64).

## Install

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
bash Scripts/build_app.sh                       # host architecture
bash Scripts/make_dmg.sh                        # build separate arm64 / x86_64 DMGs
SLIDRAMA_ARCH=x86_64 bash Scripts/build_app.sh [dest]
```

## Checksum

- `Slidrama-0.37.0-arm64.dmg` — SHA-256: `483fef03d4e01e3617460f1284d1e00429e7731c81e41b2d08de680867df2b9d`
- `Slidrama-0.37.0-x86_64.dmg` — SHA-256: `004ff6621c449dfa3ee251f7205e224912d9055a6f2850921afe34da09168668`

## Known limitations

- macOS 14+; separate Apple Silicon arm64 and Intel x86_64 builds, no universal bundle
- Ad-hoc signed, not notarized
- No Sparkle auto-update; update checks only notify and open the release page for manual DMG download
- No runtime network access except background iframes and the GitHub update check

## License

Project code is **MIT License** (see `LICENSE`, Copyright © 2026 zlizpro). Bundled third-party components keep their own licenses; see `THIRD_PARTY_NOTICES.md`.
