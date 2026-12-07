// The basket: a small editable window that collects captures as one markdown file,
// with screenshots saved next to it. Two ways out: copy the file path (for Claude Code,
// Codex) or copy the full text (for web chats).
import AppKit

final class Basket: NSObject, NSTextViewDelegate {
    static let root = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Chachong/baskets")
    static let askHeading = "## 我的要求"

    var dir: URL?
    var count = 0
    var panel: NSPanel!
    var textView: NSTextView!
    var saveTimer: Timer?

    var fileURL: URL? { dir?.appendingPathComponent("basket.md") }

    // MARK: adding material

    /// Adds one capture. `image` is the temporary PNG from screencapture; it is moved into the basket.
    func add(text: String, image: URL, source: CaptureSource) {
        ensureWindow()
        if dir == nil { startNew() }
        count += 1
        let shot = dir!.appendingPathComponent("\(count).png")
        try? FileManager.default.moveItem(at: image, to: shot)

        var head = "## 材料 \(count) · \(source.app.isEmpty ? "未知来源" : source.app)"
        if !source.windowTitle.isEmpty { head += " · \(source.windowTitle)" }
        var lines = [head]
        if let u = source.url { lines.append("来源：\(u)") }
        if let j = source.jumpLink { lines.append("跳到原文：\(j)") }
        if let f = source.filePath { lines.append("文件：\(f)") }
        lines.append("截图：\(shot.path)")
        lines.append("")
        if text.isEmpty {
            lines.append("> （没认出文字，请看截图）")
        } else {
            lines += text.split(separator: "\n", omittingEmptySubsequences: false).map { "> " + $0 }
        }
        lines.append("")
        let block = lines.joined(separator: "\n") + "\n批注："
        insertBeforeAsk(block)
        show()
    }

    /// New material goes above "## 我的要求"; the cursor lands after "批注：" so Handy can dictate there.
    func insertBeforeAsk(_ block: String) {
        let s = textView.string as NSString
        let r = s.range(of: "\n" + Self.askHeading)
        let insertAt = r.location == NSNotFound ? s.length : r.location
        let piece = "\n" + block + "\n"
        textView.textStorage?.replaceCharacters(in: NSRange(location: insertAt, length: 0), with: piece)
        let caret = insertAt + (piece as NSString).length - 1   // just before the trailing newline
        textView.setSelectedRange(NSRange(location: caret, length: 0))
        textView.scrollRangeToVisible(NSRange(location: caret, length: 0))
        scheduleSave()
    }

    @objc func startNew() {
        save()
        let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd-HHmmss"
        let d = Self.root.appendingPathComponent(f.string(from: Date()))
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        dir = d
        count = 0
        let g = DateFormatter(); g.dateFormat = "yyyy-MM-dd HH:mm"
        ensureWindow()
        textView.string = "# 材料包 · \(g.string(from: Date()))\n\n\(Self.askHeading)\n"
        textView.setSelectedRange(NSRange(location: (textView.string as NSString).length, length: 0))
        save()
    }

    // MARK: copying out

    @objc func copyPath() {
        save()
        guard let f = fileURL else { return }
        copy("请读这个材料包，里面每段材料的截图路径也一并看一下：\(f.path)")
    }

    @objc func copyAll() {
        save()
        copy(textView.string)
    }

    @objc func openFolder() {
        if let d = dir { NSWorkspace.shared.open(d) } else { NSWorkspace.shared.open(Self.root) }
    }

    func copy(_ s: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(s, forType: .string)
        panel.title = "收集篮 · 已复制"
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { self.updateTitle() }
    }

    // MARK: saving

    func textDidChange(_ notification: Notification) { scheduleSave() }

    func scheduleSave() {
        saveTimer?.invalidate()
        saveTimer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: false) { [weak self] _ in self?.save() }
    }

    func save() {
        guard let f = fileURL, let tv = textView else { return }
        try? tv.string.write(to: f, atomically: true, encoding: .utf8)
        updateTitle()
    }

    func updateTitle() {
        panel?.title = "收集篮 · \(count) 段" + (dir.map { " · \($0.lastPathComponent)" } ?? "")
    }

    // MARK: window

    @objc func show() {
        ensureWindow()
        if dir == nil { startNew() }
        NSApp.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)
        panel.makeFirstResponder(textView)
    }

    func ensureWindow() {
        guard panel == nil else { return }
        panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 560, height: 520),
                        styleMask: [.titled, .closable, .resizable, .utilityWindow],
                        backing: .buffered, defer: false)
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.setFrameAutosaveName("ChachongBasket")
        if !panel.setFrameUsingName("ChachongBasket") { panel.center() }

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
        let copyPathButton = button("复制路径（给 Claude Code / Codex）", #selector(copyPath))
        copyPathButton.keyEquivalent = "\r"
        copyPathButton.keyEquivalentModifierMask = [.command]
        let bar = NSStackView(views: [
            copyPathButton,
            button("复制全文（给网页版）", #selector(copyAll)),
            NSView(),
            button("新篮子", #selector(startNew)),
            button("打开文件夹", #selector(openFolder)),
        ])
        bar.orientation = .horizontal
        bar.spacing = 8

        let stack = NSStackView(views: [scroll, bar])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 8
        stack.edgeInsets = NSEdgeInsets(top: 0, left: 0, bottom: 10, right: 0)
        scroll.translatesAutoresizingMaskIntoConstraints = false
        bar.translatesAutoresizingMaskIntoConstraints = false
        panel.contentView = stack
        NSLayoutConstraint.activate([
            scroll.widthAnchor.constraint(equalTo: stack.widthAnchor),
            bar.leadingAnchor.constraint(equalTo: stack.leadingAnchor, constant: 10),
            bar.trailingAnchor.constraint(equalTo: stack.trailingAnchor, constant: -10),
        ])
        updateTitle()
    }
}
