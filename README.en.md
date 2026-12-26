# Slidrama (幕演) — Markdown & PDF Presentations for macOS

A **local-first macOS presentation app** with a built-in Markdown editor, live Reveal.js preview, an integrated presenter console, a directly operable audience window — and **PDF decks presented with the same experience**. Pure Swift, zero Node, zero browser dependency, all assets bundled offline from first launch.

> Current version: **v0.39.0** · macOS 14+ · Apple Silicon / Intel (separate arm64 and x86_64 DMGs); main keeps receiving new features (see below).
>
> English brand: **Slidrama** (formerly Muyan). Internal modules and bundle ID are now Slidrama; old decks using `muyan:` syntax, `.muyan` packages/sidecars and legacy settings are migrated and remain compatible automatically.

[简体中文 README](README.md)

> **Built with Hermes Agent + DeepSeek Flash.** This project is developed with the AI coding tools **Hermes** and **deepseek-flash**. Contributions are very welcome — feel free to open issues or pull requests to add features and improve the app!

## Features

> See [CHANGELOG](docs/CHANGELOG.md) for the complete release history.
>
> Latest fix (v0.36.1): the editor window width is no longer pinned around 1199pt by header label constraints — it now resizes freely.

- **Write Markdown, present instantly**: built-in editor (syntax highlighting, outline, live preview, autosave, external-change conflict banner, slash commands, table/code/image helpers) with an embedded WKWebView + Reveal.js 4.3.1; open a `.md` and present without a browser.
- **One simple syntax + full Reveal capabilities**: deck-level `slidrama:` frontmatter and per-slide ` ```slidrama ` YAML blocks for layouts, gradients/backgrounds, global layers, icons and code groups; read-only compatibility with Reveal / Marp / Slidev and legacy `muyan:`. Includes 11 themes, 6 transitions, 19 fragment effects, Auto-Animate, vertical slides, line-highlighted code, KaTeX, Mermaid, highlight.js, autoplay, overview and search — all bundled offline.
- **Integrated presenter HUD**: inside the editor window — outline on the left, live preview in the middle, presenter console on the right (notes, next-slide thumbnail, timer/countdown, page jump, overview, black/white/freeze/break, display-sleep prevention); the only presenter UI.
- **Ink / white canvas / laser**: per-slide ink sidecars (source files are never modified), undo/redo, highlighter, white canvas, laser trail and custom pointer appearance; mirrored live to the audience window.
- **Audience window + phone remote**: floating 16:9 on one display, borderless fullscreen on an external display, directly operable via click/keyboard and synced back to the master; 6-digit LAN pairing + QR code, mobile PWA with gesture navigation, next-slide preview, outline/page jump, step vs whole-slide navigation, black/white/freeze, timer, phone ink, presenter/prompter/audience read-only roles, Wake Lock and reconnect.
- **PDF presentations**: open PDFs directly (source read-only) with bookmark/thumbnail navigation, full-text search and Vision OCR, per-page notes, vector annotated-PDF export, white canvas, zoom/pan and auto-reload.
- **Export & data**: Markdown/PDF export, PNG, annotated PDF, `.slidrama` data packages (notes/ink/OCR/settings), version history and stored-data management.
- **Settings & appearance**: General / Library / Editor / Theme Center / Presentation / Data / About (version, GitHub, Check for Updates, auto-check at launch); Simplified Chinese / English UI with light/dark appearance.

## Tech stack

| Layer | Technology |
|---|---|
| Language / build | Swift 6, SwiftPM, macOS 14+, separate arm64 + x86_64 builds |
| UI | AppKit (NSWindow / NSTextView / NSToolbar) + WKWebView |
| Slide runtime | Reveal.js 4.3.1 (vendored offline; highlight / math / notes / zoom / search plugins) |
| PDF | PDFKit (open/render/outline/search/export), CoreGraphics (vector PDF + ink overlay), custom `slidrama-pdf://` URL scheme handler, NSCache |
| Markdown | cmark-gfm (`swift-cmark-gfm`) + Yams (YAML frontmatter) |
| Math / diagrams | KaTeX 0.16.11, Mermaid 10.9.1, highlight.js |
| Phone remote | Network.framework (NWListener local HTTP/SSE), CoreImage (QR code) |
| System integration | FSEvents C shim; SkyLight private APIs via dlsym (desktop/display moves, graceful fallback) |
| Distribution | SwiftPM release binary + hand-built `.app` bundle + ad-hoc code signature + DMG (hdiutil UDZO; separate arm64 / x86_64 builds) |
| AI development tools | **Hermes Agent + DeepSeek Flash (deepseek-flash)** |

The app makes **no external network requests at runtime** (except background iframes explicitly added by the deck author, and the GitHub update check you trigger or enable at launch in Settings → About). The phone remote is off by default and only listens on the local network port when you enable it.

## Install (DMG)

1. Download the DMG for your Mac from [Releases](https://github.com/zlizpro/slidrama/releases): `Slidrama-0.39.0-arm64.dmg` for Apple Silicon, `Slidrama-0.39.0-x86_64.dmg` for Intel
2. Open the DMG and drag **Slidrama.app** into **Applications**
3. If Gatekeeper blocks the first launch (the app is signed with the project self-signed `Slidrama Signing` certificate and not notarized), right-click **Slidrama.app → Open** in Applications, or run:

```bash
xattr -dr com.apple.quarantine /Applications/Slidrama.app
```

## Build from source / package

Requirements: macOS 14+, Xcode Command Line Tools (Swift 6); Apple Silicon (arm64) and Intel (x86_64) are built separately.

```bash
swift run                        # development run
swift test                       # unit tests (18)
bash Scripts/build_app.sh        # host-arch release build + .app + ad-hoc sign + install to /Applications
# cross-build: SLIDRAMA_ARCH=x86_64 bash Scripts/build_app.sh [dest_dir]
bash Scripts/make_dmg.sh         # build separate arm64 / x86_64 DMGs, install host arch only
bash Scripts/regression.sh       # one-shot regression: 22 unit tests + 10 core GUI probes + live remote check
```

## Keyboard shortcuts

| Key | Action |
|---|---|
| ⌘N / ⌘O / ⌘S | New / Open / Save |
| ⌘, | Settings |
| ⌘⏎ | Start / end presentation (integrated presenter UI) |
| Esc | End presentation; exits local fullscreen audience first |
| ⌘0 | Show editor window |
| ⌘\\ | Toggle split view |
| ⌘. | Focus preview |
| ⌘⇧F | Library search |
| ⌃⇧F | Search slides (Reveal Search; PDF uses View → PDF Full-Text Search…) |
| O | Overview |
| B | Audience blackout / restore (navigation frozen while black) |
| W | Audience white screen / restore (navigation frozen while white) |
| L | Laser pointer (while presenting) |
| P | Ink annotation (while presenting) |
| Z | Undo last stroke (while presenting) |
| ⇧Z | Redo last stroke (while presenting) |
| ⌃⇧K | White canvas / back to slide (per-slide ink layer) |
| ⌃G | Go Back (toggle current / previously visited page) |
| Arrows / Space / PageUp / PageDown | Navigate during presentation |
| Audience window: left / right click | Next / previous |

## Project structure

```
Sources/
├── FSEventsShim/            FSEvents C shim
└── Slidrama/
    ├── main.swift / AppDelegate.swift       Entry point + menus
    ├── AppModel.swift                       Document + presentation state + window sync + remote state
    ├── MarkdownPipeline.swift               YAML/frontmatter, --- and -- splitting, cmark-gfm → HTML
    ├── RevealJSBridge.swift                 Reveal template + JS bridge (nav/fragments/ink/laser/whiteboard/curtains/search)
    ├── PreviewWebView.swift                 WKWebView wrapper (message bridge, remote nav, PDF scheme)
    ├── EditorWindowController.swift         Split editor + integrated presenter UI + PDF sidebar/outline
    ├── PresentationHUD.swift                Right HUD (tools/timer/notes/next/page ▾ menu)
    ├── PresenterWindows.swift               Audience window (floating/fullscreen/display & desktop)
    ├── PDFDeck.swift                        PDFKit reading, outline/search, notes, lazy thumbnails
    ├── PDFSchemeHandler.swift               slidrama-pdf:// on-demand rendering + NSCache
    ├── PDFInkExporter.swift                 Annotated PDF export (vector page + ink overlay)
    ├── PDFNavigatorController.swift         PDF floating thumbnail panel + full-text search
    ├── RemoteControlServer.swift            LAN HTTP/SSE phone remote
    ├── PointerSettingsWindowController.swift Custom laser/pointer appearance editor
    ├── RevealCatalog.swift                  Reveal cheat-sheet catalog
    ├── RevealHelpWindow.swift               Cheat-sheet window (⌘/)
    ├── MarkdownTextView.swift / MarkdownEditing.swift / MarkdownHighlighter.swift
    ├── DeckTemplates.swift / NewDeckSheet.swift / ThemeSheet.swift
    ├── DesktopSpaces.swift                  Desktop enumeration/move (SkyLight)
    ├── LibrarySearchWindow.swift            Library search window
    ├── SettingsWindow.swift / SettingsStore.swift
    ├── WelcomeWindow.swift / EditorToolbar.swift / EditorStyle.swift
    ├── FileWatcher.swift / DeckHistory.swift / L10n.swift / DebugProbes.swift
Assets/SlideView/            Reveal.js 4.3.1 + themes + plugins + KaTeX + Mermaid (offline)
Scripts/build_app.sh         Release build + .app + sign + install
Scripts/make_dmg.sh          DMG build + verify
Tests/                       MarkdownPipeline / editing / bridge unit tests
docs/                        ARCHITECTURE / CHANGELOG / PROGRESS / ROADMAP / PDF docs
```

## Docs

- Architecture: [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md)
- Progress dashboard: [docs/PROGRESS.md](docs/PROGRESS.md)
- Changelog: [docs/CHANGELOG.md](docs/CHANGELOG.md)
- Roadmap: [docs/ROADMAP.md](docs/ROADMAP.md)
- PDF plans & architecture: [docs/PDF_PRESENTATION_PLAN.md](docs/PDF_PRESENTATION_PLAN.md), [docs/PDF_ARCHITECTURE.md](docs/PDF_ARCHITECTURE.md)
- PDF P1/P2/P3 progress: [PDF_P1_PLAN.md](docs/PDF_P1_PLAN.md), [PDF_P2_PLAN.md](docs/PDF_P2_PLAN.md), [PDF_P3_PLAN.md](docs/PDF_P3_PLAN.md)
- PDF future enhancements (P4–P7): [docs/PDF_ENHANCEMENT_PLAN.md](docs/PDF_ENHANCEMENT_PLAN.md)
- Third-party notices: [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)

## Contributing

Contributions of all kinds are welcome — bug reports, feature ideas, documentation fixes, UI polish, tests, and pull requests. This is an open-source project developed with **Hermes + DeepSeek Flash**, and we'd love to see friends who are interested join in to add new features and improve Slidrama together.

1. Fork the repo and create a feature branch
2. Run `swift test` before opening a PR
3. Open an issue to discuss larger changes first
4. By contributing you agree your changes are licensed under the project's MIT License

## License

- Project code: **MIT License**, see [LICENSE](LICENSE) (Copyright © 2026 zlizpro)
- Bundled third-party components keep their own licenses (Reveal.js / KaTeX / Mermaid: MIT; highlight.js: BSD-3-Clause; cmark-gfm: BSD-2-Clause; Yams: MIT, etc.) — see [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)

## Known limitations

- macOS 14+ / Apple Silicon (arm64) only
- Ad-hoc signed, not notarized (first launch needs right-click → Open)
- PDF decks currently do not support: forms/embedded video/JS actions (optional future work)
- Encrypted PDFs are not supported; damaged/encrypted PDFs show an error
- Phone remote is LAN HTTP with a 4-digit code (no TLS / trusted-device memory); trusted networks only
- No multi-device multiplex; background iframes require network access
