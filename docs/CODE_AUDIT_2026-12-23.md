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
