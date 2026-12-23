# 原生工具栏方案 T：NSToolbar 全面接管（编辑 + 演示者界面统一）

日期：2026-12-23 · 状态：已完成（2026-12-23） · 备份：`~/Backups/Muyan/Muyan-backup-20261223-native-toolbar/`

## 目标

1. 撤掉自绘 60pt `ZoomHeaderView`，改用原生 `NSToolbar`（`.unified`）承载现有全部控件：
   侧栏开关 / 新建 / 打开 / 文档名+路径 / 编辑·分屏·预览分段 / 外观 ☾ / 快速设置 ✦ / PDF 缩略图 / ▶ 开始演讲。
2. 侧栏通顶：窗口 `contentViewController = outerSplitVC`（NSSplitViewController），
   `.fullSizeContentView` + 透明标题栏 → 原生侧栏从窗口顶贯通到底，红绿灯压在侧栏左上；
   工具栏用 `sidebarTrackingSeparator` 让轨道控件从侧栏右侧开始并跟随侧栏宽度。
3. 演示者界面统一：演示中**不再隐藏工具栏、不再画 64pt 自定义顶部条**
   （删 `presentZoomStrip` / `presentTopBackground` / `installPresentZoomStripIfNeeded`），
   改为同一原生工具栏切换为演示项：侧栏开关 / 第 N/M 页 ▾ / 总览 / 幕布 ▾ / 观众窗 ▾
   （复用 `PresentationTopBar` 的按钮与菜单逻辑，按钮直接作为 toolbar item 的 custom view）。
   右侧 HUD 控制台保持原样。

## 结构

```
window (fullSizeContentView, titlebarAppearsTransparent, titleVisibility hidden, toolbarStyle .unified)
├─ NSToolbar (visible always; items rebuilt on mode change)
└─ contentViewController = outerSplitVC (NSSplitViewController)
   ├─ sidebar item (NSVisualEffectView .sidebar, 通顶通底; 内容顶部用 safeAreaLayoutGuide 避开红绿灯/工具栏)
   └─ content item → host → inner splitView (leftPane=编辑器 | previewPane)
```

## Toolbar item 集（按状态切换，`setConfigurationFromDefaultItemIdentifiers`）

- 编辑（Markdown）：`sidebarTrackingSeparator`, 侧栏开关, 新建, 打开, 文档名/路径, 编辑|分屏|预览, flexibleSpace, 外观, 快速设置, ▶ 开始演讲
- PDF：`sidebarTrackingSeparator`, 新建, 打开, 文档名/路径, 缩略图, flexibleSpace, ▶ 开始演讲
- 演示：`sidebarTrackingSeparator`, 侧栏开关(演示), 第 N/M 页 ▾, flexibleSpace, 总览, 幕布 ▾, 观众窗 ▾

## 必然的原生差异（已与哥确认选 T）

- 侧栏通顶，红绿灯落进侧栏左上
- 侧栏开关按钮位于侧栏右侧（内容区左端），工具栏内容随侧栏宽度移动
- 高度由系统定（unified ≈ 52pt，不再是 60pt）
- 背景为系统工具栏材质（深浅色自动跟随），不再自绘 `refreshChromeColors` 的 header 底色
- 窄窗时系统可能折叠低优先级 item 到溢出菜单
- 双击标题栏缩放/拖动窗口由系统接管（`ZoomHeaderView` 删除）

## 改动清单

- `PresentationTopBar.swift`：改为 `NSObject` 控制器，保留全部按钮（`FlatBigButton`）、回调、状态更新、
  debugInfo/debugCurtainTitles；不再自建 stack/背景/64pt 高度约束，按钮由 toolbar item 承载
- `EditorToolbar.swift`：重写 `NSToolbarDelegate` — 编辑/PDF/演示三套 item 列表、各 custom-view 控件
  （复用原 header 的 NSButton/NSSegmentedControl 样式配置）、`rebuildToolbarItems()`
- `EditorWindowController.swift`：
  - `window.contentViewController = outerSplitVC`；删除 `makeHeaderBar`、`ZoomHeaderView`、`headerBar`
  - 控件创建移到 `EditorToolbar`，属性引用不变（presentButton/modeControl/sidebarToggleButton/…）
  - 侧栏内容顶部改 `side.safeAreaLayoutGuide.topAnchor`（编辑 + 紧凑模式）
  - 演示进出只切 toolbar items；`applyPDFChromeVisibility` 触发 toolbar 重建
  - debug 函数（debugHeaderLayout/debugNativeSidebarInfo/debugTopBar/debugPrevewState）改读 toolbar
- 文档：CHANGELOG / PROGRESS / ROADMAP / skill 参考

## 验证

- `swift build -c release`；`Scripts/build_app.sh` 安装 `/Applications/Slidrama.app`
- 探针：`SD_SMOKE_NATIVESIDEBAR`（通顶：side top == 0；safeArea 顶部内边距；折叠/展开/预览切换）、
  `SD_SMOKE_V3`（演示顶部条 page/overview/curtain 标题）、`SD_SMOKE_PDFOUTLINE/PDFPRESENTSIDE`、
  `SD_SMOKE_SPLIT2`、`SD_SMOKE_MDPREVIEW`、`SD_SMOKE_SIDEBAR`、`SD_SMOKE_HEADER`
- 实机截图 OCR + 像素：侧栏从 y≈0 起、红绿灯在侧栏上、工具栏按钮在侧栏右侧、演示态工具栏项正确

## 实施结果（2026-12-23）

- 改动：`Sources/Slidrama/EditorToolbar.swift`（重写）、`EditorWindowController.swift`、`PresentationTopBar.swift`（改为 NSObject 控制器）、`DebugProbes.swift`、文档
- 探针证据（`SD_SMOKE_NATIVESIDEBAR`）：`win=1280x780 sideTopGap=0 safeTop=52 toolbarVisible=true`
  （侧栏通顶、safe area 52=系统工具栏高度）；折叠/展开/预览切换正常；`NS_HEADER` 输出
  `toolbarStyle=3 items=[NSToolbarSidebarTrackingSeparatorItemIdentifier slidrama.sidebar@44x44 slidrama.new@75x44 slidrama.open@79x44 slidrama.doc@300x32 slidrama.mode@218x44 NSToolbarFlexibleSpaceItem slidrama.appearance@40x39 slidrama.quick@40x39 slidrama.present@98x44]`
- PDF：`PDFOUTL_CHROME ... items=[… slidrama.new … slidrama.open … slidrama.doc … slidrama.pdfThumb … flexibleSpace … slidrama.present]`；PDFOUTLINE/PDFPRESENTSIDE 通过
- 演示：`SD_SMOKE_HOLD` → `HOLD: toolbarVisible=true presenting=true`，`HOLD_CHROME ... items=[… slidrama.p.sidebar … slidrama.p.page … slidrama.p.overview … slidrama.p.curtain … slidrama.p.audience]`；`SD_SMOKE_V3` 标题断言全部通过；实机演讲态截图 OCR 可见 第 1/6 页 ▾、总览、幕布 ▾、观众窗 ▾ 在原生工具栏中，HUD 正常
- 其它：`MDPREVIEW` / `SPLIT2` / `SIDEBAR` / `HEADER` 通过；`swift test` 通过；实机编辑态截图 OCR 显示工具栏（新建/打开/文档名路径/编辑·分屏·预览/开始演讲）位于侧栏右侧，编辑器工具栏行（⌘⋯ 新页/排版/插入/命令面板/文档设置）在系统工具栏之下
- 踩坑：`NSToolbar.setConfigurationFromDefaultItemIdentifiers` 不存在 → macOS 15+ 用 `toolbar.itemIdentifiers = ids`，14 走 remove/insert；控件从 makeHeaderBar 搬到 EditorToolbar.swift 是跨文件访问 private 成员，需把这些属性/方法放宽为 internal；`layoutEditorDock` 原用 `hostH - 38` 会把编辑行顶到 y=0（被系统工具栏盖住）→ 改 `scrollView.frame.maxY`；`reloadDocument` 里遗留的 `toolbar?.isVisible = false` 两处要改成 true

## 后续调整（09:40 哥反馈）
- 新建/打开按钮改图标-only（44x44 圆角，`square.and.pencil` / `folder`），tooltip 保留快捷键
- 编辑集加两个 flexibleSpace 把 编辑|分屏|预览 分段居中；item 顺序：sidebarTrackingSeparator, sidebar, new, open, doc, flex, mode, flex, appearance, quick, present
- 确认：实机 OCR 工具栏行（新建/打开图标 + 文档名路径 + 居中分段 + ☾✦ + ▶开始演讲）与下方编辑器工具行（本页/新页/排版/插入/命令面板/文档设置）分离，无重叠；旧窗口若仍重叠说明是更新前启动的旧进程

## B1 调整（09:48 哥拍板）
- 移除工具栏的新建/打开按钮（`.slidramaNew` / `.slidramaOpen` 从编辑集与 PDF 集删除，相关属性和创建代码一并删除）；入口保留在欢迎页、File 菜单 ⌘N/⌘O、侧边栏演示库 ＋/文件树、Finder 双击
- 探针 NS_HEADER：`sidebarTrackingSeparator, sidebar, doc, flexibleSpace, mode, flexibleSpace, appearance, quick, present`；PDFOUTLINE_CHROME：`tracking, doc, pdfThumb, flexibleSpace, present`

## 侧栏开关样式（09:52 哥反馈位置突兀）
- 位置保持不变（`sidebarTrackingSeparator` 后第一位，Notes/Xcode/Finder 同款原生位置）；改为标准 `NSToolbarItem`（`isBordered = true` + `sidebar.left` SF Symbol + target/action），由系统绘制按钮与 hover/选中态，不再放自绘 NSButton 进 custom view
- 探针 NS_HEADER：`… slidrama.sidebar slidrama.doc@300x32 …`（不再有 44/56 的自定义视图尺寸）；OCR 文档名起点左移（按钮不再占 56pt 白块）

## 侧栏开关位置对齐备忘录（09:56）
- 参考截图：备忘录的侧栏开关是无边框图标，位于侧栏列顶部（红绿灯右侧区域），不在内容工具栏首位
- 实现：`.slidramaSidebar` 改 `isBordered = false`；item 顺序改为 `[.flexibleSpace, .slidramaSidebar, .sidebarTrackingSeparator, .slidramaDoc, …]`（flexibleSpace 把图标推到侧栏列右端）；演示态 `[.flexibleSpace, .slidramaPSidebar, .sidebarTrackingSeparator, .slidramaPPage, …]`
- 验证：NS_HEADER 顺序；实机 OCR 文档名起点 332→299（右侧内容区不再被开关占用）

## 方案 M1（10:03 哥拍板）
- 编辑|分屏|预览 分段从居中移到右侧，紧挨 ☾ ✦ ▶ 开始演讲（去掉第二个 flexibleSpace）；编辑集：`[flex, sidebar, trackingSeparator, doc, flex, mode, appearance, quick, present]`；实机 OCR：编辑 989 / 分屏 1050 / 预览 1119，开始演讲 1248

## 方案 V1（10:06 哥拍板）
- 分段：`.automatic` + `selectedSegmentBezelColor = .controlAccentColor` + semibold 13 + 每段 66pt（探针 mode@242x44）
- 外观/快速设置按钮：文字符号 → 填充 SF Symbol（`moon.fill` / `sun.max.fill` / `sparkles`），`labelColor` tint；`refreshAppearanceIcon` 改切 image

## 方案 U1（10:12 哥拍板）
- `PresentationTopBar.swift` FlatBigButton `.normal` 选中态：`bezelColor = .controlAccentColor`、文字/图标白色、semibold
- 图标填充化：顶栏 page/overview/curtain/audience 与 HUD 的 ink/laser/reset/overview 同步换 filled 符号（含 `refreshLocalization` 里重新赋值的 3 处）
- 验证：SD_SMOKE_V3 断言通过；HOLD 演示截图 OCR 按钮仍在；M1/V1 编辑工具栏不受影响

## 演示工具栏拥挤修复（10:15）
- `padded(_:h:)` 容器包装 p.page / p.overview / p.curtain / p.audience（height 44 约束 + 左右 6pt padding），相邻按钮出现空气感；OCR 幕布→观众窗间距 83→103px

## 演讲中隐藏编辑器工具行（10:34 哥指出 → 15:22 选 A）
- 问题：enter/exit 未调 `refreshSlideSettingsBar` → 演讲时工具行残留；`layoutEditorDock` 因 `!presentationMode` 早退 → 宽度停在旧值被裁切（「命令面…」截断）；toggleOutline 演讲展开侧栏时露出 幻灯片|演示库 ＋ ‹
- 修复：进入/退出演讲（含 KeepingTalk）调用 `refreshSlideSettingsBar()`；`toggleOutline` 演讲分支隐藏侧栏头部控件并切 compact 表头
- 验证：`SD_SMOKE_PRESENTBAR` IN `barHidden=true` → TOGGLED `barHidden=true segHidden=true plusHidden=true collapseHidden=true compactHeader=true` → AFTER_END `barHidden=false segHidden=false ...`（进入编辑态恢复）

## 演讲态空白收紧（15:31 哥圈两处红框 → 15:34 选 A）
- 左：`scroll.top` 38→6（工具行隐藏后不留 38pt 死空）；右：演讲隐藏 `previewInfo`，`stage.top` 切 `safeArea.top+8`（存 `stageTopInfo/stageTopTalk` 双约束）
- `applyPresentationContentInsets(_:)` 在 enter/exit（两处）调用；退出后工具行 + info 行 + 38pt 全部恢复
- 验证：`SD_SMOKE_PRESENTBAR` scrollTopConst 6↔38、infoHidden true↔false、stageTopTalk true↔false；HOLD OCR 无 info 行、预览标题 279→267；SPLIT2_VERTICAL preview 638x359、SIDE 127x710、AFTER_END 390x219

## 工具栏-内容分隔线（15:39 哥反馈区隔不明显）
- 试过 `window.titlebarSeparatorStyle = .line`（透明标题栏下实测不绘制），回退 `.none`；改为自绘 `ToolbarHairlineView`（系统 separatorColor 1pt）钉在 contentHost safeArea 顶（=工具栏底），只跨内容列不压侧栏
- 验证：浅色截图行扫描 y=90 处 235→212/219（编辑态+演示态都有），侧栏列保持 220 不受影响；`SD_SMOKE_EDIT_SHOT` 可复现编辑态截图
