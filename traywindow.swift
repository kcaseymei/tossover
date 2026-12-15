// The tray window: the current tray's title and markdown, both editable, plus the
// two manual copy buttons (the clipboard is normally filled automatically after each capture).
import AppKit

final class TrayWindow: NSObject, NSTextViewDelegate, NSTextFieldDelegate {
    var tray: Tray? { didSet { reload() } }
    var onCopyPath: (() -> Void)?
    var onCopyAll: (() -> Void)?
    var onNewTray: (() -> Void)?
    var onRenamed: (() -> Void)?

    private var panel: NSPanel!
    private var titleField: NSTextField!
    private var textView: NSTextView!
    private var saveTimer: Timer?

    var isVisible: Bool { panel?.isVisible ?? false }

    /// Shows what the tray holds now (after a capture, a note from the card, or a switch of tray).
    func reload() {
        guard panel != nil else { return }
        saveTimer?.invalidate()
        titleField.stringValue = tray?.meta.title ?? ""
        titleField.isEnabled = tray != nil
        textView.isEditable = tray != nil
        let new = tray?.text ?? L("盘里还没有材料。按 \(Hotkeys.shared.display(.addToTray)) 框选第一段。", "The tray is empty. Press \(Hotkeys.shared.display(.addToTray)) and box the first passage.")
        if textView.string != new {
            let sel = textView.selectedRange()
            textView.string = new
            let len = (new as NSString).length
            textView.setSelectedRange(NSRange(location: min(sel.location, len), length: 0))
        }
        linkify()
        updateTitle()
    }

    func flash(_ msg: String) {
        panel?.title = L("收集盘 · ", "Tray · ") + msg
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { self.updateTitle() }
    }

    private func updateTitle() {
        panel?.title = tray.map { L("收集盘 · \($0.meta.count) 段", "Tray · \($0.meta.count) items") } ?? L("收集盘", "Tray")
    }

    // MARK: links on the source lines

    /// Makes the source lines clickable: URLs, jump links, file paths, and a PDF at its page.
    /// The text stays plain; links are attributes added after each reload.
    private func linkify() {
        guard let storage = textView.textStorage else { return }
        let text = storage.string as NSString
        storage.beginEditing()
        storage.removeAttribute(.link, range: NSRange(location: 0, length: text.length))
        var app = ""
        var at = 0
        for line in storage.string.components(separatedBy: "\n") {
            let len = (line as NSString).length
            defer { at += len + 1 }
            if let r = line.range(of: "^## (?:材料|Item) \\d+ · ", options: .regularExpression) {
                app = String(line[r.upperBound...].prefix { $0 != "·" }).trimmingCharacters(in: .whitespaces)
                continue
            }
            for prefix in ["来源：", "Source: ", "跳到原文：", "Jump to passage: ", "文件：", "File: "] where line.hasPrefix(prefix) {
                let start = (prefix as NSString).length
                let rest = String(line.dropFirst(prefix.count))
                var target: URL?, shown = rest
                if let pdf = TrayStore.pdfLink(in: line) {
                    var c = URLComponents(); c.scheme = "tossover-pdf"; c.host = "open"
                    c.queryItems = [URLQueryItem(name: "path", value: pdf.path), URLQueryItem(name: "page", value: "\(pdf.page)"),
                                    URLQueryItem(name: "app", value: app)] + (pdf.label.map { [URLQueryItem(name: "label", value: $0)] } ?? [])
                    target = c.url
                } else if prefix.hasPrefix("文件") || prefix.hasPrefix("File") {
                    target = rest.hasPrefix("/") ? URL(fileURLWithPath: rest) : nil
                } else {
                    // A URL, then maybe the page of a local PDF (" 第 12 页" / ", page 12"): link the URL at that page.
                    let page = TrayStore.pageSuffix(in: rest)
                    shown = page.map { String(rest[..<$0.0]) } ?? String(rest.prefix { $0 != " " })
                    let n = page?.1
                    target = URL(string: n.map { PDFPageFinder.pageLink(shown, page: $0) } ?? shown).flatMap { $0.scheme == nil ? nil : $0 }
                }
                if let target {
                    storage.addAttribute(.link, value: target, range: NSRange(location: at + start, length: (shown as NSString).length))
                }
                break
            }
        }
        storage.endEditing()
    }

    func textView(_ textView: NSTextView, clickedOnLink link: Any, at charIndex: Int) -> Bool {
        guard let url = link as? URL else { return false }
        if url.scheme == "tossover-pdf" {
            let q = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
            func v(_ n: String) -> String? { q.first { $0.name == n }?.value }
            if let path = v("path"), let page = v("page").flatMap(Int.init) { PDFOpener.open(path: path, page: page, label: v("label"), app: v("app") ?? "") }
            return true
        }
        // A local PDF page link ("file:///…/a.pdf#page=12"): through the browser it came from.
        if url.isFileURL, url.fragment?.hasPrefix("page=") == true, let app = appOfLine(at: charIndex),
           SourceFinder.chromeLike.contains(app) || app == "Safari" {
            PDFOpener.openInBrowser(url.absoluteString, app: app)
            return true
        }
        NSWorkspace.shared.open(url)
        return true
    }

    /// The app named in the "## 材料 N · App · …" heading above this point of the text.
    private func appOfLine(at index: Int) -> String? {
        let before = (textView.string as NSString).substring(to: min(index, (textView.string as NSString).length))
        guard let line = before.components(separatedBy: "\n").reversed().first(where: { $0.hasPrefix("## ") }),
              let r = line.range(of: "^## (?:材料|Item) \\d+ · ", options: .regularExpression) else { return nil }
        return String(line[r.upperBound...].prefix { $0 != "·" }).trimmingCharacters(in: .whitespaces)
    }

    // MARK: edits

    func textDidChange(_ notification: Notification) {
        guard let tray else { return }
        tray.text = textView.string
        saveTimer?.invalidate()
        saveTimer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: false) { _ in tray.save() }
    }

    /// Writes pending edits to disk now (before copying, switching tray or quitting).
    func flush() {
        guard let t = saveTimer, t.isValid else { return }
        t.fire()
    }

    func controlTextDidEndEditing(_ obj: Notification) {
        guard let tray, titleField.stringValue != tray.meta.title else { return }
        flush()
        tray.rename(titleField.stringValue)
        reload()
        onRenamed?()
    }

    @objc private func copyPath() { flush(); onCopyPath?() }
    @objc private func copyAll() { flush(); onCopyAll?() }
    @objc private func newTray() { flush(); onNewTray?() }
    @objc private func openFolder() { NSWorkspace.shared.open(tray?.dir ?? TrayStore.root) }

    /// After a language change: build the window again next time.
    func reset() { flush(); panel?.close(); panel = nil }

    // MARK: window

    func show() {
        ensureWindow()
        reload()
        NSApp.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)
        panel.makeFirstResponder(textView)
        // The cursor waits at the end, under "## 我的要求".
        textView.setSelectedRange(NSRange(location: (textView.string as NSString).length, length: 0))
        textView.scrollToEndOfDocument(nil)
    }

    private func ensureWindow() {
        guard panel == nil else { return }
        panel = EditKeysPanel(contentRect: NSRect(x: 0, y: 0, width: 560, height: 520),
                        styleMask: [.titled, .closable, .resizable, .utilityWindow],
                        backing: .buffered, defer: false)
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.setFrameAutosaveName("TossOverBasket")
        if !panel.setFrameUsingName("TossOverBasket") { panel.center() }

        titleField = NSTextField(string: "")
        titleField.placeholderString = L("这一盘的名字（留空则自动取名）", "Name of this tray (empty = automatic)")
        titleField.font = .systemFont(ofSize: 13, weight: .semibold)
        titleField.delegate = self
        titleField.lineBreakMode = .byTruncatingTail

        let scroll = NSTextView.scrollableTextView()
        textView = (scroll.documentView as! NSTextView)
        textView.font = NSFont.systemFont(ofSize: 13)
        textView.isRichText = false
        textView.allowsUndo = true
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticDashSubstitutionEnabled = false
        textView.delegate = self
        textView.textContainerInset = NSSize(width: 8, height: 8)

        func button(_ title: String, _ action: Selector) -> NSButton {
            let b = NSButton(title: title, target: self, action: action)
            b.bezelStyle = .rounded
            return b
        }
        let copyPathButton = button(L("复制路径（给 Claude Code / Codex）", "Copy path (for Claude Code / Codex)"), #selector(copyPath))
        copyPathButton.keyEquivalent = "\r"
        copyPathButton.keyEquivalentModifierMask = [.command]
        let bar = NSStackView(views: [
            copyPathButton,
            button(L("复制给网页版 AI（文字和截图）", "Copy for web chat (text and screenshots)"), #selector(copyAll)),
            NSView(),
            button(L("新开一盘", "New tray"), #selector(newTray)),
            button(L("打开文件夹", "Open folder"), #selector(openFolder)),
        ])
        bar.orientation = .horizontal
        bar.spacing = 8

        let stack = NSStackView(views: [titleField, scroll, bar])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 8
        stack.edgeInsets = NSEdgeInsets(top: 10, left: 0, bottom: 10, right: 0)
        panel.contentView = stack
        NSLayoutConstraint.activate([
            titleField.leadingAnchor.constraint(equalTo: stack.leadingAnchor, constant: 10),
            titleField.trailingAnchor.constraint(equalTo: stack.trailingAnchor, constant: -10),
            scroll.widthAnchor.constraint(equalTo: stack.widthAnchor),
            bar.leadingAnchor.constraint(equalTo: stack.leadingAnchor, constant: 10),
            bar.trailingAnchor.constraint(equalTo: stack.trailingAnchor, constant: -10),
        ])
    }
}
