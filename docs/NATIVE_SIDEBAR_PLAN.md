# 原生侧边栏重构方案（方案 A：NSSplitViewController sidebar + 红框工具栏不变）

日期：2026-12-23 · 状态：已完成（2026-12-23） · 备份：`~/Backups/Muyan/Muyan-backup-20261223-native-sidebar/`

## 目标

把自绘的侧栏（`sideView` 固定 236pt，塞在 `leftPane` 里）换成真正系统原生的侧边栏：
`NSSplitViewController` + `NSSplitViewItem(sidebarWithViewController:)`，玻璃材质
（`NSVisualEffectView(material: .sidebar, blendingMode: .behindWindow)`）、原生折叠/展开动画、
分隔线拖动。

**硬约束（红框工具栏 = 顶部 60pt `ZoomHeaderView`）**：
- `window.toolbar` 继续隐藏，不启用 `NSToolbar`（上次失败原因：双工具栏叠加）。
- `styleMask` / `titlebarAppearsTransparent` / `titleVisibility = .hidden` / `titlebarSeparatorStyle = .none`
  全部不变；`ZoomHeaderView` 仍在 root 最上层占顶部 60pt，控件/间距/配色原样；不透明底色盖住侧栏材质，视觉不变。
- 窗口仍是 `.fullSizeContentView`，红框里最左的 `sidebar.left` 按钮外观不变，只把点击行为换成原生侧栏折叠。

## 结构（改前 → 改后）

```
改前：root
      ├─ ZoomHeaderView (60)
      └─ inner NSSplitView (splitView)
          ├─ leftPane  [ sideView(236, 含滑块/＋/‹/页表/库树) + scrollView + statusLabel ]
          └─ previewPane

改后：root
      ├─ ZoomHeaderView (60)                    ← 不动
      └─ outer NSSplitViewController (outerSplitVC)
          ├─ sidebar item  (sidebarItem)        ← 新：NSVisualEffectView(.sidebar) 为底，
          │    sideView：滑块/＋/‹/outlineTable/演示库树，内容逻辑全部沿用
          └─ content item (contentVC.view = contentHost)
               └─ inner NSSplitView (splitView) ← 沿用：leftPane(只剩编辑器) | previewPane
```

- 侧栏宽度：编辑 236、演讲竖向/紧凑 168、PDF 236；`sidebarItem.minimumThickness = 168`,
  `maximumThickness = 360`。通过 `outerSplitVC.splitView.setPosition(_:ofDividerAt: 0)` 设定。
- 折叠：`sidebarItem.isCollapsed`（`toggleOutline()` 用 `animator().isCollapsed` 走原生动画）。
- `outlineWidth` 约束删除；`outlineVisible` 仍保留为状态，但外显用 `sidebarItem.isCollapsed`。
- `splitRootLeading/Trailing` 改为 inner splitView ↔ `contentHost`（原来是 ↔ root）；
  `splitHUDTrailing` 仍把 inner splitView 右边约束到 HUD 左边（跨层约束，共同祖先 root）。
- 演讲竖向布局不再搬 `sideView` 到 root（`verticalSideMovedToRoot` 永远 false，保留代码位不用）；
  侧栏天然在左列，`applyPresentationResponsiveLayout` 只调 sidebarItem 宽度/折叠。
- 列表样式：`outline.style = .sourceList`（原生圆角选中条），保持行内容（缩略图/页码/标题/备注点）；
  演示库 `NSOutlineView.style = .sourceList`。背景 `.clear` 以透出玻璃材质。
- 调试/探针字符串：`sideHidden` / `outlineW` 改读 `sidebarItem.isCollapsed` / 实际宽度
  （`debugSidebarVisible()`、`debugPDFPresentSidebar()`、`debugVerticalPresentation()` 等）。

## 改动清单（EditorWindowController.swift）

1. 属性：+`sidebarVC / sidebarItem / outerSplitVC / contentHost`；删 `outlineWidth`（或保留不用）。
2. `layoutSplit()` 侧栏构建段：`side` 改 `NSVisualEffectView`，去掉宽度约束与 side↔left 约束。
3. `leftPane`：不再 addSubview(side)；`scroll.leading == left.leading`。
4. 窗口组装：构建 `outerSplitVC`（sidebar item + content item），`outerSplitVC.view` 放 root，
   约束 `top = header.bottom, leading/trailing/bottom = root`；inner splitView 放 `contentHost` 四边贴齐。
5. 折叠/宽度 helper：`setSidebar(collapsed:width:animated:)`、`sidebarThickness`、`isSidebarCollapsed`。
6. 替换所有 `sideView?.isHidden = ...` + `outlineWidth?.constant = ...` 组合点：
   `toggleOutline`、`togglePresentationSidebar`、`restoreSidebarAfterPresentation`、
   `enterPresentationMode`、`applyPresentationResponsiveLayout`、`setPreviewOutlineSidebar`、
   `showWindow`、`reloadDocument`、`setEditorMode`、PDF exit 路径、`enter/exitVerticalPresentationLayout`。
7. 探针/调试字符串更新。

## 验证（定向，不跑全量回归）

1. `swift build -c release` 通过。
2. 实际启动应用，截图：红框工具栏与改前截图逐像素/人工比对一致；侧栏呈玻璃材质；折叠/展开动画；拖动分隔线。
3. 定向探针：PDF 模式（侧栏 236 固定 + 隐藏切换按钮）、预览模式（236）、演讲竖向分栏（168 + HUD 右边约束）、
   专注模式（收起）、`toggleOutline` 持久化 `settings.sidebarVisible`。
4. 浅色/深色切换侧栏材质跟随系统外观。

## 实施结果（2026-12-23）

- 改动文件：`Sources/Slidrama/EditorWindowController.swift`、`Sources/Slidrama/DebugProbes.swift`、本文档 / CHANGELOG / PROGRESS / ROADMAP
- 构建：`swift build -c release` 通过；`Scripts/build_app.sh` 打包并安装 `/Applications/Slidrama.app`
- 验证（`SD_SMOKE_NATIVESIDEBAR`）：
  - `win=1280x780 hdr=1280x60`（header 尺寸不变），`toolbarVisible=false`，`material=true`
  - 初始 `collapsed=false sbW=236 inner=1043`；折叠后 `collapsed=true sbW=0 inner=1280`；展开回 236
  - 预览模式 `leftHidden=true sbW=236 preview=1042x720`；切回分屏 `leftHidden=false`
  - `debugHeaderLayout` 工具栏项坐标沿用旧值（`新建@116,8,94x44 … ▶ 开始演讲@1144,8,132x44`）
- 其它探针：`MDPREVIEW`（edit/preview/split 左右 pane 状态正常）、`PDFOUTLINE`（`leftHidden=true sidebarW=236`，跳页后仍为 true）、`PDFPRESENTSIDE`（演讲中 177≈168、结束后 236）、`SPLIT2`（竖向 168 / 侧面恢复 236，HUD 右约束正常）、`SIDEBAR`（decks=2 sidebarVisible=true）
- 说明：`NSSplitViewItem` 侧栏设定 168 时实际视图宽约 177（系统侧栏内边距），属正常表现
