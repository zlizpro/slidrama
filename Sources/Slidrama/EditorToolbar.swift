import AppKit
import Foundation

/// Native window toolbar (edit / PDF / presentation item sets) + the actions
/// and state helpers that used to live on the custom 60pt header.
extension EditorWindowController: NSToolbarDelegate {

    static let toolbarThemePopup = NSPopUpButton(frame: NSRect(x: 0, y: 0, width: 168, height: 24), pullsDown: false)
    static let toolbarTransitionPopup = NSPopUpButton(frame: NSRect(x: 0, y: 0, width: 108, height: 24), pullsDown: false)

    func makeToolbar() -> NSToolbar {
        let tb = NSToolbar(identifier: "SlidramaChromeToolbar")
        tb.delegate = self
        tb.displayMode = .iconOnly   // labels are carried by the custom-view controls
        tb.allowsUserCustomization = false
        let theme = Self.toolbarThemePopup
        theme.removeAllItems()
        for t in DeckTemplates.themes() { theme.addItem(withTitle: DeckTemplates.label(for: t)) }
        theme.target = self
        theme.action = #selector(toolbarThemeChanged)
        let tr = Self.toolbarTransitionPopup
        tr.removeAllItems()
        for t in DeckTemplates.transitions { tr.addItem(withTitle: t.title) }
        tr.target = self
        tr.action = #selector(toolbarTransitionChanged)
        return tb
    }

    // MARK: - item sets

    var editToolbarIdentifiers: [NSToolbarItem.Identifier] {
        // Notes-style: the sidebar toggle sits at the sidebar's top edge
        // (left of the tracking separator, over the sidebar column).
        [.flexibleSpace, .slidramaSidebar, .sidebarTrackingSeparator, .slidramaDoc,
         .flexibleSpace, .slidramaMode, .slidramaAppearance, .slidramaQuick, .slidramaPresent]
    }

    var pdfToolbarIdentifiers: [NSToolbarItem.Identifier] {
        [.sidebarTrackingSeparator, .slidramaDoc, .slidramaPDFThumb, .flexibleSpace, .slidramaPresent]
    }

    var presentationToolbarIdentifiers: [NSToolbarItem.Identifier] {
        [.flexibleSpace, .slidramaPSidebar, .sidebarTrackingSeparator, .slidramaPPage, .flexibleSpace,
         .slidramaPOverview, .slidramaPCurtain, .slidramaPAudience]
    }

    func currentToolbarIdentifiers() -> [NSToolbarItem.Identifier] {
        if presentationMode { return presentationToolbarIdentifiers }
        if isPDFMode { return pdfToolbarIdentifiers }
        return editToolbarIdentifiers
    }

    func rebuildToolbarItems() {
        guard let tb = window?.toolbar else { return }
        let ids = currentToolbarIdentifiers()
        if #available(macOS 15.0, *) {
            tb.itemIdentifiers = ids
        } else {
            while !tb.items.isEmpty { tb.removeItem(at: 0) }
            for id in ids { tb.insertItem(withItemIdentifier: id, at: tb.items.count) }
        }
    }

    func toolbarDefaultItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        currentToolbarIdentifiers()
    }

    func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        editToolbarIdentifiers + pdfToolbarIdentifiers + presentationToolbarIdentifiers
            + [.flexibleSpace, .space]
    }

    // MARK: - control factory (moved from the retired 60pt custom header)

    /// Build every chrome control once. They are hosted as custom views of the
    /// native toolbar items afterwards; identifiers keep the same button styles.
    func buildEditorChromeControls() {
        let title = NSTextField(labelWithString: "")
        title.font = .systemFont(ofSize: 13, weight: .semibold)
        title.textColor = .labelColor
        title.lineBreakMode = .byTruncatingTail
        title.setContentCompressionResistancePriority(.init(600), for: .horizontal)
        title.translatesAutoresizingMaskIntoConstraints = false
        docTitleLabel = title

        let path = NSTextField(labelWithString: "")
        path.font = .systemFont(ofSize: 11)
        path.textColor = .secondaryLabelColor
        path.lineBreakMode = .byTruncatingMiddle
        path.setContentCompressionResistancePriority(.init(300), for: .horizontal)
        path.translatesAutoresizingMaskIntoConstraints = false
        docPathLabel = path

        let docBox = NSView()
        docBox.translatesAutoresizingMaskIntoConstraints = false
        docBox.addSubview(title)
        docBox.addSubview(path)
        let boxW = docBox.widthAnchor.constraint(equalToConstant: 300)
        boxW.priority = .init(500)
        NSLayoutConstraint.activate([
            docBox.heightAnchor.constraint(equalToConstant: 32),
            boxW,
            title.leadingAnchor.constraint(equalTo: docBox.leadingAnchor, constant: 2),
            title.centerYAnchor.constraint(equalTo: docBox.centerYAnchor),
            title.widthAnchor.constraint(greaterThanOrEqualToConstant: 44),
            path.leadingAnchor.constraint(equalTo: title.trailingAnchor, constant: 8),
            path.centerYAnchor.constraint(equalTo: docBox.centerYAnchor),
            path.trailingAnchor.constraint(lessThanOrEqualTo: docBox.trailingAnchor, constant: -2),
        ])
        docBox.setContentHuggingPriority(.init(1), for: .horizontal)
        toolbarDocBox = docBox

        let mode = NSSegmentedControl(labels: [L10n.t("编辑", "Edit"),
                                               L10n.t("分屏", "Split"),
                                               L10n.t("预览", "Preview")],
                                      trackingMode: .selectOne,
                                      target: self, action: #selector(modeChanged(_:)))
        // V1: system material style + accent-filled selected segment so the
        // active mode is unmistakable on the glass toolbar.
        mode.segmentStyle = .automatic
        mode.controlSize = .large
        mode.font = .systemFont(ofSize: 13, weight: .semibold)
        mode.selectedSegmentBezelColor = .controlAccentColor
        for i in 0..<3 { mode.setWidth(66, forSegment: i) }
        mode.selectedSegment = editorMode.rawValue
        mode.translatesAutoresizingMaskIntoConstraints = false
        modeControl = mode

        for t in DeckTemplates.themes() { headerThemePopup.addItem(withTitle: DeckTemplates.label(for: t)) }
        headerThemePopup.target = self
        headerThemePopup.action = #selector(headerThemeChanged)
        headerThemePopup.translatesAutoresizingMaskIntoConstraints = false
        for t in DeckTemplates.transitions { headerTransitionPopup.addItem(withTitle: t.title) }
        headerTransitionPopup.target = self
        headerTransitionPopup.action = #selector(headerTransitionChanged)
        headerTransitionPopup.translatesAutoresizingMaskIntoConstraints = false

        let appearanceBtn = NSButton(title: "", target: self, action: #selector(toggleAppearanceMode))
        appearanceBtn.image = NSImage(systemSymbolName: "moon.fill", accessibilityDescription: L10n.t("外观", "Appearance"))
        appearanceBtn.imagePosition = .imageOnly
        appearanceBtn.imageScaling = .scaleProportionallyDown
        appearanceBtn.bezelStyle = .circular
        appearanceBtn.contentTintColor = .labelColor
        appearanceBtn.toolTip = L10n.t("切换白天 / 黑夜模式", "Toggle light / dark mode")
        appearanceBtn.translatesAutoresizingMaskIntoConstraints = false
        appearanceButton = appearanceBtn

        let quick = NSButton(title: "", target: self, action: #selector(toggleQuickSettings(_:)))
        quick.image = NSImage(systemSymbolName: "sparkles", accessibilityDescription: L10n.t("主题与动画", "Theme & transition"))
        quick.imagePosition = .imageOnly
        quick.imageScaling = .scaleProportionallyDown
        quick.bezelStyle = .circular
        quick.contentTintColor = .labelColor
        quick.toolTip = L10n.t("主题与换页动画", "Theme & transition")
        quick.translatesAutoresizingMaskIntoConstraints = false
        quickButton = quick

        let present = NSButton(title: L10n.t("▶ 开始演讲", "▶ Present"), target: self, action: #selector(toolbarPresent))
        present.bezelStyle = .rounded
        present.bezelColor = .controlAccentColor
        present.contentTintColor = .white
        present.controlSize = .large
        present.font = .systemFont(ofSize: 14, weight: .semibold)
        present.keyEquivalent = "\r"
        present.keyEquivalentModifierMask = [.command]
        present.translatesAutoresizingMaskIntoConstraints = false
        presentButton = present

        let pdfThumb = NSButton(title: L10n.t("缩略图", "Thumbnails"), target: self, action: #selector(headerPDFThumbnails))
        pdfThumb.image = NSImage(systemSymbolName: "rectangle.grid.2x2", accessibilityDescription: L10n.t("缩略图", "Thumbnails"))
        pdfThumb.imagePosition = .imageLeading
        pdfThumb.imageScaling = .scaleProportionallyDown
        pdfThumb.bezelStyle = .rounded
        pdfThumb.controlSize = .large
        pdfThumb.font = .systemFont(ofSize: 13, weight: .medium)
        pdfThumb.toolTip = L10n.t("PDF 页面缩略图", "PDF page thumbnails")
        pdfThumb.translatesAutoresizingMaskIntoConstraints = false
        pdfThumb.isHidden = true
        pdfThumbButton = pdfThumb
    }

    // MARK: - item construction

    private func sized(_ view: NSView, width: CGFloat? = nil, height: CGFloat? = nil) -> NSView {
        view.translatesAutoresizingMaskIntoConstraints = false
        if let width { view.widthAnchor.constraint(equalToConstant: width).isActive = true }
        if let height { view.heightAnchor.constraint(equalToConstant: height).isActive = true }
        return view
    }

    /// Wrap a custom-view control with horizontal breathing room so adjacent
    /// toolbar buttons don't touch each other.
    private func padded(_ view: NSView, h: CGFloat) -> NSView {
        let box = NSView()
        box.translatesAutoresizingMaskIntoConstraints = false
        view.translatesAutoresizingMaskIntoConstraints = false
        box.addSubview(view)
        NSLayoutConstraint.activate([
            view.leadingAnchor.constraint(equalTo: box.leadingAnchor, constant: h),
            view.trailingAnchor.constraint(equalTo: box.trailingAnchor, constant: -h),
            view.topAnchor.constraint(equalTo: box.topAnchor),
            view.bottomAnchor.constraint(equalTo: box.bottomAnchor),
        ])
        return box
    }

    func toolbar(_ toolbar: NSToolbar,
                 itemForItemIdentifier itemIdentifier: NSToolbarItem.Identifier,
                 willBeInsertedIntoToolbar flag: Bool) -> NSToolbarItem? {
        func makeItem(_ view: NSView, label: String,
                      priority: NSToolbarItem.VisibilityPriority = .standard) -> NSToolbarItem {
            let item = NSToolbarItem(itemIdentifier: itemIdentifier)
            view.translatesAutoresizingMaskIntoConstraints = false
            item.label = label
            item.view = view
            item.visibilityPriority = priority
            return item
        }
        switch itemIdentifier {
        case .slidramaSidebar:
            // Standard bordered toolbar item (system-drawn icon button, hover/active
            // states) — the native macOS place/style for the sidebar toggle.
            let item = NSToolbarItem(itemIdentifier: itemIdentifier)
            item.label = L10n.t("侧边栏", "Sidebar")
            item.paletteLabel = item.label
            item.image = NSImage(systemSymbolName: "sidebar.left", accessibilityDescription: L10n.t("侧边栏", "Sidebar"))
                ?? NSImage(systemSymbolName: "rectangle.split.3x1", accessibilityDescription: L10n.t("侧边栏", "Sidebar"))
            item.isBordered = false
            item.target = self
            item.action = #selector(toggleOutlineFromHeader)
            item.visibilityPriority = .high
            sidebarToolbarItem = item
            updateSidebarHeaderButton()
            return item
        case .slidramaDoc:
            guard let box = toolbarDocBox else { return nil }
            return makeItem(box, label: L10n.t("文档", "Document"), priority: .low)
        case .slidramaMode:
            guard let seg = modeControl else { return nil }
            return makeItem(sized(seg, height: 32), label: L10n.t("视图", "View"), priority: .high)
        case .slidramaAppearance:
            guard let b = appearanceButton else { return nil }
            return makeItem(sized(b, width: 32, height: 32), label: L10n.t("外观", "Appearance"))
        case .slidramaQuick:
            guard let b = quickButton else { return nil }
            return makeItem(sized(b, width: 32, height: 32), label: L10n.t("主题与动画", "Theme & transition"))
        case .slidramaPDFThumb:
            guard let b = pdfThumbButton else { return nil }
            b.isHidden = false
            return makeItem(sized(b, height: 32), label: L10n.t("缩略图", "Thumbnails"))
        case .slidramaPresent:
            guard let b = presentButton else { return nil }
            let item = makeItem(sized(b, height: 32),
                                label: L10n.t("开始演讲", "Present"), priority: .high)
            item.toolTip = L10n.t("开始 / 结束演讲（⌘⏎ 开始，Esc 结束）", "Start / end the talk (⌘⏎ start, Esc end)")
            presentToolbarItem = item
            updatePresentItem(presenting: AppModel.shared.isPresenting)
            return item
        case .slidramaPSidebar:
            guard let bar = presentTopBar else { return nil }
            return makeItem(sized(bar.sidebarButton, width: 32, height: 32),
                            label: L10n.t("侧边栏", "Sidebar"), priority: .high)
        case .slidramaPPage:
            guard let bar = presentTopBar else { return nil }
            return makeItem(padded(sized(bar.pageButton, height: 44), h: 6), label: L10n.t("页码", "Page"))
        case .slidramaPOverview:
            guard let bar = presentTopBar else { return nil }
            return makeItem(padded(sized(bar.overviewButton, height: 44), h: 6), label: L10n.t("总览", "Overview"))
        case .slidramaPCurtain:
            guard let bar = presentTopBar else { return nil }
            return makeItem(padded(sized(bar.curtainButton, height: 44), h: 6), label: L10n.t("幕布", "Curtain"))
        case .slidramaPAudience:
            guard let bar = presentTopBar else { return nil }
            return makeItem(padded(sized(bar.audienceButton, height: 44), h: 6), label: L10n.t("观众窗", "Audience"))
        default:
            return nil
        }
    }

    // MARK: - actions

    @objc func toolbarNewDeck() { AppModel.shared.presentNewDeck() }
    @objc func toolbarOpen() { AppModel.shared.openFolder() }
    @objc func toolbarPresent() {
        // Three states: not presenting -> start; presenting without the
        // presenter view -> resume it; presenting with the view -> end.
        if AppModel.shared.isPresenting {
            if AppModel.shared.editorWindow?.isPresentationViewActive == false {
                AppModel.shared.startPresentation()
            } else {
                AppModel.shared.endPresentation()
            }
        } else {
            AppModel.shared.startPresentation()
        }
    }

    func updatePresentItem(presenting: Bool) {
        if presenting && (AppModel.shared.editorWindow?.isPresentationViewActive ?? false) {
            presentButton?.title = L10n.t("■ 结束演讲", "■ End Talk")
        } else if presenting {
            presentButton?.title = L10n.t("▶ 继续演讲", "▶ Resume")
        } else {
            presentButton?.title = L10n.t("▶ 开始演讲", "▶ Present")
        }
        guard let item = presentToolbarItem else { return }
        let viewActive = AppModel.shared.editorWindow?.isPresentationViewActive ?? false
        if presenting && viewActive {
            item.label = L10n.t("结束演讲", "End Talk")
            item.toolTip = L10n.t("结束演讲并回到编辑器（Esc）", "End the talk and return to the editor (Esc)")
        } else if presenting {
            item.label = L10n.t("继续演讲", "Resume")
            item.toolTip = L10n.t("恢复演讲界面继续放映（⌘⏎）", "Resume the integrated talk view (⌘⏎)")
        } else {
            item.label = L10n.t("开始演讲", "Present")
            item.toolTip = L10n.t("一键开始演讲：集成演讲界面 + 观众窗（⌘⏎）", "Start presenting: integrated speaker view + audience window (⌘⏎)")
        }
    }

    @objc func toolbarAudience() { AppModel.shared.ensureAudienceWindow().showWindow(nil) }

    @objc func toolbarThemeChanged() {
        guard !isSyncingToolbar else { return }
        let i = Self.toolbarThemePopup.indexOfSelectedItem
        let list = DeckTemplates.themes()
        guard list.indices.contains(i) else { return }
        applyTheme(theme: list[i].id, transition: currentTransitionID())
    }

    @objc func toolbarTransitionChanged() {
        guard !isSyncingToolbar else { return }
        let i = Self.toolbarTransitionPopup.indexOfSelectedItem
        guard DeckTemplates.transitions.indices.contains(i) else { return }
        applyTheme(theme: currentThemeID(), transition: DeckTemplates.transitions[i].id)
    }

    // MARK: - state helpers

    /// Reflect the open document's config in the dropdowns (no actions fired).
    func syncToolbarToDocument() {
        isSyncingToolbar = true
        defer { isSyncingToolbar = false }
        let list = DeckTemplates.themes()
        // Users may drop new theme CSS in while the app runs — refresh the
        // popup contents when the discovered set changes.
        if Self.toolbarThemePopup.numberOfItems != list.count {
            Self.toolbarThemePopup.removeAllItems()
            for t in list { Self.toolbarThemePopup.addItem(withTitle: DeckTemplates.label(for: t)) }
        }
        let theme = currentThemeID()
        let tr = currentTransitionID()
        if let i = list.firstIndex(where: { $0.id == theme }) {
            Self.toolbarThemePopup.selectItem(at: i)
            headerThemePopup.selectItem(at: i)
        }
        if let i = DeckTemplates.transitions.firstIndex(where: { $0.id == tr }) {
            Self.toolbarTransitionPopup.selectItem(at: i)
            headerTransitionPopup.selectItem(at: i)
        }
    }

    func currentThemeID() -> String {
        let deck = MarkdownPipeline.render(text: textView.string)
        return (deck.config["theme"]?.value as? String) ?? "black"
    }

    func currentTransitionID() -> String {
        let deck = MarkdownPipeline.render(text: textView.string)
        return (deck.config["transition"]?.value as? String) ?? "slide"
    }
}

extension NSToolbarItem.Identifier {
    static let slidramaSidebar = NSToolbarItem.Identifier("slidrama.sidebar")
    static let slidramaDoc = NSToolbarItem.Identifier("slidrama.doc")
    static let slidramaMode = NSToolbarItem.Identifier("slidrama.mode")
    static let slidramaAppearance = NSToolbarItem.Identifier("slidrama.appearance")
    static let slidramaQuick = NSToolbarItem.Identifier("slidrama.quick")
    static let slidramaPDFThumb = NSToolbarItem.Identifier("slidrama.pdfThumb")
    static let slidramaPresent = NSToolbarItem.Identifier("slidrama.present")
    static let slidramaPSidebar = NSToolbarItem.Identifier("slidrama.p.sidebar")
    static let slidramaPPage = NSToolbarItem.Identifier("slidrama.p.page")
    static let slidramaPOverview = NSToolbarItem.Identifier("slidrama.p.overview")
    static let slidramaPCurtain = NSToolbarItem.Identifier("slidrama.p.curtain")
    static let slidramaPAudience = NSToolbarItem.Identifier("slidrama.p.audience")
    static let slidramaTheme = NSToolbarItem.Identifier("slidrama.theme")
    static let slidramaTransition = NSToolbarItem.Identifier("slidrama.transition")
    static let slidramaAudience = NSToolbarItem.Identifier("slidrama.audience")
}
