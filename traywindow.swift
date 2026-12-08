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
        updateTitle()
    }

    func flash(_ msg: String) {
        panel?.title = L("收集盘 · ", "Tray · ") + msg
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { self.updateTitle() }
    }

    private func updateTitle() {
        panel?.title = tray.map { L("收集盘 · \($0.meta.count) 段", "Tray · \($0.meta.count) items") } ?? L("收集盘", "Tray")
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
            button(L("复制全文（给网页版）", "Copy all text (for web chats)"), #selector(copyAll)),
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
