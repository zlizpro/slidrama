# 代码体检 2026-12-23（42,764 行 / 78 文件）

工具：`swift build` 干净构建警告 + `swiftlint 0.65.1`（5363 条，多数为标识符风格）+ 聚类扫描。

## 第一批（P0，已修复：commit 9502f31）
- RemoteControlServer：属性跨线程读写竞争；queue 内 `main.sync` 与 main 上 `queue.sync` 互等死锁；SSE pump 断连不停；remoteStateJSON 每 350ms 现算 120 标题 → 改为 queue 收敛 + 主线程推快照 + 标题缓存 + 存活检查
- PDFSchemeHandler：停止后的 task 仍被回调（WebKit 会抛异常）；渲染阻塞 scheme 线程 → 串行后台队列 + stopped 集合 + 锁内投递
- LANShareServer：`start()` 主线程 semaphore 等 5s；编辑器主线程导出 HTML → 异步 start + 后台导出
- PDFOCR：重入不取消旧循环；每页重开 PDF → OCRRunFlag + Recognizer 复用 PDFDocument

## 第二批（已修复）
- 缩略图 LRU 上限 150 / 换文档清缓存 / 离屏 WKWebView 闲置 60s 释放 / push completion 替代固定等待（SlideThumbnailService + PreviewWebView.push）
- DeckHistory 保存后快照、>64KB 走后台串行队列、无 DateFormatter 分配
- block 观察者改 selector；windowWillClose 统一 cancel 所有 Task/WorkItem/watcher；overflow 加 generation 校验
- renderToPreview >16KB 异步解析；HUD Timer 加 .common mode；PDFSchemeHandler MainActor 对齐消除 data-race 警告

## 第三批（已修复）
- 死代码 ~250 行删除（PresentationHUD 旧控件 / AppModel / EditorWindowController / RevealJSBridge / MarkdownHighlighter）
- 警告：PreviewWebView async 导航代理（消除 nearly matches）、EditorStyle/BgPopupTarget @MainActor、Selector/弃用 API/未用变量清理
- 生产代码 0 个 `window!` / `as!` / `try!`
- DebugProbes 用 `#if DEBUG || SLIDRAMA_SMOKE` 隔离出 release（探针构建：SLIDRAMA_SMOKE=1 swift build -c release）
- 新增 AuditRegressionTests（remote 并发 / LAN async / PDF allowlist / DeckHistory）

## 剩余（低优先）
- PDFDeck/PDFInkExporter 使用已废弃 PDFAnnotationLink/Ink（2 条警告，升级需重写 PDF 注释层）
- 风格类 swiftlint 项（identifier_name/line_length）未逐条清理


## 复检（16:29，三批修复后）
- 生产 release 干净构建：118 条 warning → **2 条**（仅 PDFDeck/PDFInkExporter 的 PDFAnnotationLink/Ink 废弃 API）
- swiftlint（Sources/Slidrama，含 DebugProbes）：4868 条（identifier_name 2310 / line_length 1893 为主），比修复前 5363 下降；force_try 只剩 2 条（MarpCompat，已修）；生产代码 0 个 window!/as!/try!
- 复检发现并已修：
  - windowWillClose 取消 autosaveTask 可能丢最后一次未保存编辑 → 关闭前先 flush（commitPendingHUDNoteIfNeeded + isDirty 且 autosave 时 save()）
  - MarpCompat 2 处 try! 改 try?
- 复检发现未修（记录）：
  - AppModel.breakTimer 仍是 Timer.scheduledTimer（default runloop mode，滚动/菜单时休息倒计时会停）
  - AppModel.openPath 读文件、openPDF 解析 PDFDeck、Document.save() 写文件都在主线程（大文件/网络盘可能卡顿）
  - SlidramaDirectives.lastValidSlides 静态字典按文档路径累积且 clearSlideCache() 从未被调用
  - AppModel.openPDF 的 document! 强解包（1 处）
  - 残留未用 @objc/辅助方法：EditorToolbar(toolbarNewDeck/toolbarOpen/toolbarAudience)、PresentationHUD? 已清；SlideSettingsBar(layoutOptions/moreDeckSettings/moreCommands)、SlidramaDataPackage.inkURL、PreviewWebView.currentSlideIndex、CommandPalette.focusSearch、MarkdownEditing.speakerNote、LibrarySearchWindow.getTask、AppDelegate.openAudienceWindow、SlidramaDirectives.clearSlideCache/extractSlideBlock
  - 高复杂度函数：SlidramaDirectives.swift:219 (109)、MarkdownPipeline.swift:104 (64)、DeckPreflight.swift:13 (47)、SlideComposer.swift:448 (45)、AppModel.swift:1392 (40)、MarkdownDiagnostics.swift:14 (39)
  - 每次编辑仍主线程：MarkdownHighlighter（≥500KB 仍 3 正则+2 扫描）、wordCount 全文扫描、Document.save 同步写、DeckPreflight 每页编译 8 个正则
  - PDFSchemeHandler 被 stop 的排队任务仍会光栅化完再丢弃（仅结果丢弃）
  - SlideThumbnailService 仍固定 0.22s/页等待
  - FileWatcher C 回调与 deinit 的理论 use-after-free 窗口
  - 测试 102 条（新增 4 条回归）；仍缺 UI 流程/缩略图/PDFSchemeHandler 停止语义的自动化测试


## 续修（16:36，剩余 1–3 项）
- `AppModel.breakTimer` 改 Timer + RunLoop.main.add(_:forMode: .common)（滚动/菜单时休息倒计时不再停）
- `Document.saveAsync(completion:)`：串行后台队列 `dev.slidrama.documentwrite` 写盘，顺序写；EditorWindowController.save 用 saveAsync，写完后才触发 DeckHistory 快照（保持先后）；同步 save() 保留
- `AppModel.openPath`：≤64KB 同步读（保持小文档/探针即时性），>64KB 后台读 + openGeneration 防过期；`openPDF`：PDFDeck 解析 + OCR 缓存加载挪后台，主线程 apply，`pdfOpenGeneration` 防过期，并去掉 document! 强解包
- `SlidramaDirectiveParser.clearSlideCache()` 接入 `reloadDocument()`（lastValidSlides 随文档切换清理）
- 验证：SD_SMOKE_PDF / PDFSWITCH / PDFOCR / EDITOR2 / MARP0 通过；swift test 102/0；build_app OK


## 低优先项清理（16:42）
- 删残留死代码：EditorToolbar(toolbarNewDeck/toolbarOpen/toolbarAudience)、SlideSettingsBar(layoutOptions/moreDeckSettings/moreCommands)、SlidramaDataPackage.inkURL、PreviewWebView.currentSlideIndex、RevealJSBridge.currentSlideIndexJS、CommandPalette.focusSearch、MarkdownEditing.speakerNote、LibrarySearchWindow.getTask、AppDelegate.openAudienceWindow、SlidramaDirectives.extractSlideBlock
- 拆复杂函数：DeckPreflight.check（预编译正则 + 拆 5 个 helper，每页不再现编译 8 个 NSRegularExpression）、MarkdownDiagnostics.check（拆 5 段 helper + 预编译图片正则）、AppModel.handleRemoteAction（拆导航/舞台/墨迹/缩放）已低于阈值；SlideComposer.migrate 抽出 migrateLeftovers。仍剩两个巨型解析器未拆：SlidramaDirectives.parseDeck (247 行/复杂度 109)、MarkdownPipeline.render (264 行/复杂度 64) —— 交互局部太多，需要专门重构+回归
- PDFKit 废弃 API 清零：PDFDeck 用 KVC 读 legacy destination（不再引用 PDFAnnotationLink）；PDFInkExporter 用 `PDFAnnotation(bounds:forType:.ink)` 替代 PDFAnnotationInk → 生产构建 0 warning
- 缩略图逐页等待：离屏渲染器关闭 Reveal transition（configure transition:'none'），goToSlide 带 completion 回调 + 40ms 合成等待替代固定 0.22s
- PDFSchemeHandler：stop 标记进线程安全 StopTracker（主线程 & renderQueue 共享），已取消的排队任务不再光栅化
- 验证：swift test 102/0；SD_SMOKE_MARP12/15/0、THUMBRENDER、EDITOR2、PDF、PDFEXPORT 通过；release build 0 warning；build_app OK
