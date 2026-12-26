# 幕演 Slidrama v0.39.0

> 发布日期：2026-12-26 · macOS 14+ · Apple Silicon (arm64) / Intel (x86_64) · 本地优先、离线可用的 Markdown / PDF 演示工具

## 本版亮点

- **Sparkle 2 自动更新**
  - GitHub Pages 托管 appcast：`https://zlizpro.github.io/slidrama/appcast-arm64.xml`（Intel 对应 `appcast-x86_64.xml`）
  - 更新包为 Release 中的 zip（EdDSA `sparkle:edSignature` 签名）；「关于」页「检查更新」与启动时自动检查（每 24 小时，默认开启可关）全部走 Sparkle 原生弹窗：版本说明 → 下载进度 → 安装并重启
  - 稳定自签代码签名 `Slidrama Signing`（替代 ad-hoc）：保证更新校验通过、系统权限稳定；打包脚本自动嵌入 Sparkle.framework 并按架构写入 `SUFeedURL` / `SUPublicEDKey`
  - 旧版（≤0.38.0）无 Sparkle，需手动安装本版一次；之后即可自动更新
- 其余功能与 v0.38.0 一致（原生工具栏/侧栏、演讲者界面、三轮代码体检等）

## 下载哪个包？

| 你的 Mac | 架构 | 首次安装（手动） | 自动更新包 |
| --- | --- | --- | --- |
| Apple Silicon（M 系列） | arm64 | `Slidrama-0.39.0-arm64.dmg` | `Slidrama-0.39.0-arm64.zip` |
| Intel Mac | x86_64 | `Slidrama-0.39.0-x86_64.dmg` | `Slidrama-0.39.0-x86_64.zip` |

## 安装

1. 下载对应架构的 DMG（或 zip），把 **Slidrama.app** 拖入 / 移动到「应用程序」
2. 首次启动若被 Gatekeeper 拦截（自签证书、未公证）：右键 → 打开，或 `xattr -dr com.apple.quarantine /Applications/Slidrama.app`
3. 之后在设置 → 关于里可手动「检查更新」，或保持「启动时自动检查更新」开启，由 Sparkle 自动检查和提示安装

## 从源码构建

``bash
swift test
SLIDRAMA_ARCH=arm64 bash Scripts/build_app.sh /tmp/slidrama-arm64
SLIDRAMA_ARCH=x86_64 bash Scripts/build_app.sh /tmp/slidrama-x86
``

## 校验（SHA-256）

- `Slidrama-0.39.0-arm64.zip` — `1b310f22c585d6e8788123fb5b6fd3028abc4820e4429bdd528d8f4413bd1ef1`
- `Slidrama-0.39.0-arm64.dmg` — `6851fc45c73844644dd0ba8dc7dbf26ca68cdea2fb76162f34d6623f6c7407c1`
- `Slidrama-0.39.0-x86_64.zip` — `1d1c677f119da98f3f3586d728efe11813f32de73d44481ae998bbf5956483ee`
- `Slidrama-0.39.0-x86_64.dmg` — `e388580cbe282c170f746c262e193233ad4ba9216c4261e14906d8622b3b6661`

## 验证记录

- `swift test`：通过（含 UpdateChecker 等既有单测）
- 本地 Sparkle 端到端：0.38.0 → 0.39.0 自动检测、下载、替换并重启成功（签名仍为 `Slidrama Signing`）
- arm64 / x86_64 构建均通过；`codesign --verify --deep --strict` 通过；`SUFeedURL` 按架构分别为 `appcast-arm64.xml` / `appcast-x86_64.xml`
- GitHub Pages appcast 与 GitHub Release 资产已回验 SHA-256 / edSignature 一致

## 许可

项目代码采用 **MIT License**；内嵌第三方组件遵循各自许可（见 `THIRD_PARTY_NOTICES.md`）。

---

# Slidrama v0.39.0 · English

> Released 2026-12-26 · macOS 14+ · Apple Silicon (arm64) / Intel (x86_64) · local-first, offline Markdown / PDF presentation app

## Highlights

- **Sparkle 2 auto-update**
  - Appcast on GitHub Pages: `https://zlizpro.github.io/slidrama/appcast-arm64.xml` (Intel: `appcast-x86_64.xml`)
  - Updates use the Release zip with an EdDSA `sparkle:edSignature`; "Check for updates" in About and the automatic launch check (24h interval, on by default, can be disabled) use the native Sparkle flow: release notes → download progress → install & relaunch
  - Stable self-signed code identity `Slidrama Signing` (replaces ad-hoc) so update validation and system permissions stay stable; `build_app.sh` embeds Sparkle.framework and writes per-arch `SUFeedURL` / `SUPublicEDKey`
  - Versions ≤0.38.0 have no Sparkle and need a one-time manual install of this build; later updates are automatic
- Otherwise identical to v0.38.0

## Which download?

| Your Mac | Arch | First install (manual) | Auto-update payload |
| --- | --- | --- | --- |
| Apple Silicon | arm64 | `Slidrama-0.39.0-arm64.dmg` | `Slidrama-0.39.0-arm64.zip` |
| Intel Mac | x86_64 | `Slidrama-0.39.0-x86_64.dmg` | `Slidrama-0.39.0-x86_64.zip` |

## Install

1. Download the DMG/zip for your architecture and move **Slidrama.app** into Applications
2. If Gatekeeper blocks the first launch (self-signed, not notarized): right-click → Open, or `xattr -dr com.apple.quarantine /Applications/Slidrama.app`
3. Afterwards use Settings → About → Check for updates, or keep "Check for updates at launch" enabled for Sparkle prompts

## Checksums (SHA-256)

- `Slidrama-0.39.0-arm64.zip` — `1b310f22c585d6e8788123fb5b6fd3028abc4820e4429bdd528d8f4413bd1ef1`
- `Slidrama-0.39.0-arm64.dmg` — `6851fc45c73844644dd0ba8dc7dbf26ca68cdea2fb76162f34d6623f6c7407c1`
- `Slidrama-0.39.0-x86_64.zip` — `1d1c677f119da98f3f3586d728efe11813f32de73d44481ae998bbf5956483ee`
- `Slidrama-0.39.0-x86_64.dmg` — `e388580cbe282c170f746c262e193233ad4ba9216c4261e14906d8622b3b6661`

## License

**MIT License**; bundled components keep their own licenses (`THIRD_PARTY_NOTICES.md`).
