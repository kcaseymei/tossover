// The capture strip: a small panel next to the boxed area right after a capture
// (bottom-right of the screen when the box is unknown), with 复制 / 交给 AI / ▾ buttons.
// It shows the first recognized line (click it to edit the text) and a note field that
// takes the keyboard, so Handy (hold Right Option) pastes a spoken note into it.
// Left alone it closes after 6 seconds and the keyboard goes back to the app in front before.
// It stays while you speak: Option held (Handy push-to-talk) or a microphone in use (any dictation tool).
import AppKit
import CoreAudio

/// Whether some app is using a microphone right now (Handy, macOS Dictation, …).
/// Only asks Core Audio whether an input device is running; nothing is recorded and no permission is needed.
enum Mic {
    static func inUse() -> Bool {
        var addr = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDevices,
                                              mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        var size: UInt32 = 0
        let system = AudioObjectID(kAudioObjectSystemObject)
        guard AudioObjectGetPropertyDataSize(system, &addr, 0, nil, &size) == noErr, size > 0 else { return false }
        var devices = [AudioDeviceID](repeating: 0, count: Int(size) / MemoryLayout<AudioDeviceID>.size)
        guard AudioObjectGetPropertyData(system, &addr, 0, nil, &size, &devices) == noErr else { return false }
        for d in devices {
            // Input devices only: speakers playing music must not count.
            var streams = AudioObjectPropertyAddress(mSelector: kAudioDevicePropertyStreams,
                                                     mScope: kAudioObjectPropertyScopeInput, mElement: kAudioObjectPropertyElementMain)
            var streamSize: UInt32 = 0
            guard AudioObjectGetPropertyDataSize(d, &streams, 0, nil, &streamSize) == noErr, streamSize > 0 else { continue }
            var running = AudioObjectPropertyAddress(mSelector: kAudioDevicePropertyDeviceIsRunningSomewhere,
                                                     mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
            var on: UInt32 = 0
            var onSize = UInt32(MemoryLayout<UInt32>.size)
            if AudioObjectGetPropertyData(d, &running, 0, nil, &onSize, &on) == noErr, on != 0 { return true }
        }
        return false
    }
}

/// A menu-bar app has no Edit menu, so ⌘V / ⌘C / ⌘X / ⌘A / ⌘Z would do nothing in its text fields.
/// Handy pastes dictation with ⌘V, so the panels route these keys to the focused field themselves.
class EditKeysPanel: NSPanel {
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        let mods = event.modifierFlags.intersection([.command, .shift, .option, .control])
        let action: Selector?
        switch (mods, event.charactersIgnoringModifiers?.lowercased() ?? "") {
        case (.command, "v"): action = #selector(NSText.paste(_:))
        case (.command, "c"): action = #selector(NSText.copy(_:))
        case (.command, "x"): action = #selector(NSText.cut(_:))
        case (.command, "a"): action = #selector(NSText.selectAll(_:))
        case (.command, "z"): action = Selector(("undo:"))
        case ([.command, .shift], "z"): action = Selector(("redo:"))
        default: action = nil
        }
        if let action, NSApp.sendAction(action, to: nil, from: self) { return true }
        return super.performKeyEquivalent(with: event)
    }
}

final class CardPanel: EditKeysPanel {
    override var canBecomeKey: Bool { true }
}

final class CaptureCard: NSObject, NSTextFieldDelegate, NSTextViewDelegate {
    static let width: CGFloat = 380
    static let idle: TimeInterval = 6          // nothing happening, or since the last change
    static var pendingText: String { L(TrayStore.pendingTexts[0], TrayStore.pendingTexts[1]) }   // shown until the recognized text arrives
    static let afterSpeaking: TimeInterval = 8 // Option released: Handy still has to transcribe and paste

    var onChange: (() -> Void)?   // the tray text changed
    var onClose: (() -> Void)?
    var onCopyText: ((String) -> Void)?   // 复制 / Copy: the text of this capture only
    var onHandOff: (() -> Void)?          // 交给 AI / Hand to AI: the hand-off line goes on the clipboard
    var onCopyForChat: (() -> Void)?      // ▾ 复制给网页版 AI: text + screenshots for a web chat
    var onAskAccess: (() -> Void)?        // the one-time hint's "Turn on…" (permissions.swift)

    private var panel: CardPanel?
    private var tray: Tray?
    private var n = 0             // which capture of the tray the card is about
    private var previousApp: NSRunningApplication?
    private var timer: Timer?
    private var deadline = Date()
    private var pinned = false    // the text editor is open: stay until dismissed
    private var hintRow: NSStackView!
    private var hintShown = false
    private var micBusyAtShow = false   // a microphone was already in use (a call, an always-on tool): ignore it

    private var header: NSTextField!
    private var firstLine: NSButton!
    private var copyButton: NSButton!
    private var handButton: NSButton!
    private var intentButton: NSButton!
    private var anchor: NSRect?          // the boxed area on screen (points); the strip sits next to it
    private var editorScroll: NSScrollView!
    private var editor: NSTextView!
    private var note: NSTextField!
    private var stack: NSStackView!

    var isOpen: Bool { panel?.isVisible ?? false }

    /// previousApp: the app in front when the hotkey was pressed; it gets the keyboard back on close.
    /// box: the captured area in screen points, when known; the strip appears next to it.
    func show(_ c: Capture, in tray: Tray, isNewTray: Bool, previousCopied: Bool = false, previousApp: NSRunningApplication?, near box: NSRect? = nil) {
        close(returnFocus: false)
        build()
        anchor = box
        self.n = c.n
        self.tray = tray
        if let p = previousApp, p.processIdentifier != ProcessInfo.processInfo.processIdentifier { self.previousApp = p }
        // Says which tray it went into and how many pieces it holds now, or that a tray was just started
        // (and the previous one's hand-off line is on the clipboard).
        if isNewTray {
            header.stringValue = previousCopied ? L("新开一盘 · 上一盘已复制，可以贴给 AI", "New tray · previous tray copied, paste it to your AI")
                                                : L("新开一盘 · ", "New tray · ") + tray.meta.title
        } else {
            header.stringValue = L("这一盘已有 \(c.n) 段 · ", "\(c.n) items in this tray · ") + tray.meta.title
        }
        header.toolTip = tray.meta.title
        editor.string = c.text
        setFirstLine()
        editorScroll.isHidden = true
        note.stringValue = ""
        hintRow.isHidden = true
        hintShown = false
        pinned = false
        micBusyAtShow = Mic.inUse()
        copyButton.title = Self.copyTitle
        layout()
        // The panel takes the keyboard without making TossOver the active app, so the app
        // being read stays in front; activate() is the fallback when macOS refuses that.
        panel!.makeKeyAndOrderFront(nil)
        if !panel!.isKeyWindow { NSApp.activate(ignoringOtherApps: true); panel!.makeKeyAndOrderFront(nil) }
        panel!.makeFirstResponder(note)
        deadline = Date().addingTimeInterval(Self.idle)
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 0.2, repeats: true) { [weak self] _ in self?.tick() }
    }

    @objc func done() { close(returnFocus: true) }

    static var copyTitle: String { L("复制", "Copy") }
    static var handTitle: String { L("交给 AI", "Hand to AI") }

    /// 复制: puts this capture's text (with any edits) on the clipboard and closes shortly after.
    /// The capture stays in the tray; the clipboard keeps the text until the next capture.
    @objc func copyText() {
        commit()
        guard let text = tray?.capture(n)?.text, text != Self.pendingText else {
            flashCopy(L("还在识别…", "Still recognizing…")); return
        }
        onCopyText?(text)
        flashCopy(L("已复制 ✓", "Copied ✓"))
        pinned = false
        deadline = Date().addingTimeInterval(0.9)
    }

    /// 交给 AI: the note is final; the hand-off line for the whole tray goes on the clipboard and the strip closes.
    /// The tray stays open: later captures join it.
    @objc func handOff() {
        commit()
        onHandOff?()
        close(returnFocus: true)
    }

    /// ▾ 复制给网页版 AI: like 交给 AI, but the clipboard gets text and screenshots for ChatGPT / Claude in a browser.
    @objc func copyForChat() {
        commit()
        onCopyForChat?()
        close(returnFocus: true)
    }

    /// Preset requests for the agent; picking one fills the note, which stays editable.
    static var intents: [String] {
        TrayStore.intentPairs.map { L($0.0, $0.1) }
    }

    @objc private func showIntents(_ sender: NSButton) {
        let menu = NSMenu()
        for (i, t) in Self.intents.enumerated() {
            let item = menu.addItem(withTitle: t, action: #selector(pickIntent(_:)), keyEquivalent: "")
            item.target = self
            item.tag = i
        }
        menu.addItem(.separator())
        let chat = menu.addItem(withTitle: L("复制给网页版 AI（文字和截图）", "Copy for web chat (text and screenshots)"), action: #selector(copyForChat), keyEquivalent: "")
        chat.target = self
        deadline = max(deadline, Date().addingTimeInterval(Self.idle))
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: sender.bounds.height + 4), in: sender)
    }

    @objc private func pickIntent(_ item: NSMenuItem) {
        let t = Self.intents[item.tag]
        let current = note.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        note.stringValue = current.isEmpty ? t : current + L("；", "; ") + t
        commit()
        layout()
        panel?.makeKeyAndOrderFront(nil)
        panel?.makeFirstResponder(note)
        note.currentEditor()?.selectedRange = NSRange(location: (note.stringValue as NSString).length, length: 0)
        deadline = Date().addingTimeInterval(Self.idle)
    }

    private func flashCopy(_ title: String) {
        copyButton.title = title
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in self?.copyButton?.title = Self.copyTitle }
    }

    /// After a language change: build the card again next time.
    func reset() { close(returnFocus: false); panel = nil }

    /// The recognized text arrived for capture n: show it and give the user the full time to look at it.
    func textArrived(_ n: Int, in tray: Tray) {
        guard n == self.n, tray === self.tray, let c = tray.capture(n) else { return }
        if editor.string == Self.pendingText { editor.string = c.text }
        setFirstLine()
        deadline = max(deadline, Date().addingTimeInterval(Self.idle))
    }

    /// Once ever: this capture's PDF got no file line because Accessibility is off (permissions.swift).
    func showAccessHint(_ n: Int, in tray: Tray) {
        guard n == self.n, tray === self.tray, let p = panel, p.isVisible, hintRow.isHidden else { return }
        hintRow.isHidden = false
        hintShown = true
        layout()
        deadline = max(deadline, Date().addingTimeInterval(Self.idle))
    }

    @objc private func hintOpen() {
        Permissions.hintDone = true
        hintRow.isHidden = true
        layout()
        close(returnFocus: false)
        onAskAccess?()
    }

    @objc private func hintDismiss() {
        Permissions.hintDone = true
        hintRow.isHidden = true
        layout()
    }

    /// For visual checks: the card as it is on screen now.
    func snapshot() -> NSBitmapImageRep? {
        guard let v = panel?.contentView else { return nil }
        v.layoutSubtreeIfNeeded()
        guard let rep = v.bitmapImageRepForCachingDisplay(in: v.bounds) else { return nil }
        v.cacheDisplay(in: v.bounds, to: rep)
        return rep
    }

    /// Development: presses ⌘<key> on the card the way Handy's paste arrives.
    func pressCommand(_ key: String, keyCode: UInt16) -> Bool {
        guard let p = panel, let e = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: .command, timestamp: 0,
                windowNumber: p.windowNumber, context: nil, characters: key, charactersIgnoringModifiers: key,
                isARepeat: false, keyCode: keyCode) else { return false }
        return p.performKeyEquivalent(with: e)
    }

    func close(returnFocus: Bool) {
        guard let p = panel, p.isVisible else { return }
        if hintShown { Permissions.hintDone = true }   // seen once: never again
        timer?.invalidate(); timer = nil
        commit()
        let hadKeyboard = p.isKeyWindow
        p.orderOut(nil)
        // Only pull the earlier app forward when the card still had the keyboard:
        // if the user already clicked somewhere else, leave them there.
        if returnFocus && hadKeyboard { previousApp?.activate() }
        onClose?()
    }

    // MARK: timing

    private func tick() {
        guard let p = panel, p.isVisible else { return }
        let now = Date()
        if pinned { return }
        // Option held = Handy is listening. Keep the card open, and after release wait for the paste.
        if CGEventSource.flagsState(.combinedSessionState).contains(.maskAlternate) {
            deadline = max(deadline, now.addingTimeInterval(Self.afterSpeaking))
        }
        // A microphone switched on after the card appeared = dictation (Handy toggle mode, macOS Dictation…).
        // While it is on, keep the card; after it stops, the same wait for the paste as above.
        let mic = Mic.inUse()
        if mic && !micBusyAtShow { deadline = max(deadline, now.addingTimeInterval(Self.afterSpeaking)) }
        if !mic { micBusyAtShow = false }
        if p.frame.contains(NSEvent.mouseLocation) { deadline = max(deadline, now.addingTimeInterval(1.5)) }
        if now > deadline { close(returnFocus: true) }
    }

    // MARK: edits

    func controlTextDidChange(_ obj: Notification) {
        deadline = Date().addingTimeInterval(Self.idle)
        commit()
        layout()
    }

    func textDidChange(_ notification: Notification) { commit() }

    /// Return in the note field saves the note and closes the strip (keep collecting); Esc too. Esc in the text editor too.
    func control(_ control: NSControl, textView: NSTextView, doCommandBy sel: Selector) -> Bool {
        if sel == #selector(NSResponder.insertNewline(_:)) { done(); return true }
        if sel == #selector(NSResponder.cancelOperation(_:)) { done(); return true }
        return false
    }
    func textView(_ textView: NSTextView, doCommandBy sel: Selector) -> Bool {
        if sel == #selector(NSResponder.cancelOperation(_:)) { done(); return true }
        return false
    }

    private func commit() {
        guard let tray, let before = tray.capture(n) else { return }
        let newNote = note.stringValue
        var newText = before.text
        if !editorScroll.isHidden && editor.string != Self.pendingText {
            newText = editor.string.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        guard newNote != before.note || newText != before.text else { return }
        if tray.modify(n, { $0.note = newNote; $0.text = newText }) { setFirstLine(); onChange?() }
    }

    @objc private func editText() {
        pinned = true
        editorScroll.isHidden = false
        layout()
        panel?.makeFirstResponder(editor)
    }

    private func setFirstLine() {
        let line = (tray?.capture(n)?.text ?? "").components(separatedBy: "\n").first { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
        firstLine.title = line ?? L("（没认出文字，点这里补）", "(No text recognized; click to type it)")
    }

    // MARK: view

    private func layout() {
        guard let p = panel else { return }
        stack.layoutSubtreeIfNeeded()
        let h = stack.fittingSize.height
        p.setFrame(Self.place(size: NSSize(width: Self.width, height: h), near: anchor), display: true)
    }

    /// Next to the box: below it, left edges lined up; above it when there is no room below;
    /// otherwise the bottom-right corner of that screen. Always inside the screen the box is on.
    static func place(size: NSSize, near box: NSRect?, screens: [NSRect]? = nil, gap: CGFloat = 8) -> NSRect {
        let frames = screens ?? NSScreen.screens.map(\.visibleFrame)
        let probe = box.map { NSPoint(x: $0.midX, y: $0.midY) } ?? NSEvent.mouseLocation
        let v = frames.first { $0.contains(probe) } ?? frames.first { box?.intersects($0) == true } ?? NSScreen.main?.visibleFrame ?? frames[0]
        guard let b = box else {
            return NSRect(x: v.maxX - size.width - 16, y: v.minY + 16, width: size.width, height: size.height)
        }
        let x = min(max(b.minX, v.minX + gap), v.maxX - size.width - gap)
        if b.minY - gap - size.height >= v.minY + gap {
            return NSRect(x: x, y: b.minY - gap - size.height, width: size.width, height: size.height)
        }
        if b.maxY + gap + size.height <= v.maxY - gap {
            return NSRect(x: x, y: b.maxY + gap, width: size.width, height: size.height)
        }
        return NSRect(x: v.maxX - size.width - 16, y: v.minY + 16, width: size.width, height: size.height)
    }

    private func build() {
        guard panel == nil else { return }
        let p = CardPanel(contentRect: NSRect(x: 0, y: 0, width: Self.width, height: 96),
                          styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        p.level = .floating
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = true
        p.hidesOnDeactivate = false
        p.isReleasedWhenClosed = false
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]

        let bg = NSVisualEffectView()
        bg.material = .popover
        bg.state = .active
        bg.wantsLayer = true
        bg.layer?.cornerRadius = 12
        bg.layer?.masksToBounds = true

        header = NSTextField(labelWithString: "")
        header.font = .systemFont(ofSize: 11)
        header.textColor = .secondaryLabelColor
        header.lineBreakMode = .byTruncatingTail
        header.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        let doneButton = NSButton(title: "✕", target: self, action: #selector(done))
        doneButton.bezelStyle = .inline
        doneButton.controlSize = .small
        doneButton.toolTip = L("收起（Esc）。材料已在盘里，剪贴板里是交接那一行", "Close (Esc). The capture is in the tray; the clipboard holds the hand-off line")
        let top = NSStackView(views: [header, NSView(), doneButton])
        top.orientation = .horizontal

        firstLine = NSButton(title: "", target: self, action: #selector(editText))
        firstLine.isBordered = false
        firstLine.alignment = .left
        firstLine.font = .systemFont(ofSize: 13, weight: .medium)
        firstLine.lineBreakMode = .byTruncatingTail
        firstLine.toolTip = L("点一下改识别出的文字", "Click to edit the recognized text")
        firstLine.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        editorScroll = NSTextView.scrollableTextView()
        editor = (editorScroll.documentView as! NSTextView)
        editor.font = .systemFont(ofSize: 12)
        editor.isRichText = false
        editor.allowsUndo = true
        editor.isAutomaticQuoteSubstitutionEnabled = false
        editor.isAutomaticDashSubstitutionEnabled = false
        editor.delegate = self
        editorScroll.borderType = .lineBorder
        editorScroll.heightAnchor.constraint(equalToConstant: 150).isActive = true

        note = NSTextField(string: "")
        note.placeholderString = L("批注：打字或语音输入；回车保存，接着收集", "Note: type or dictate; Return saves it, keep collecting")
        note.font = .systemFont(ofSize: 13)
        note.delegate = self
        note.cell?.wraps = true
        note.cell?.isScrollable = false
        note.usesSingleLineMode = false
        note.maximumNumberOfLines = 6
        note.preferredMaxLayoutWidth = Self.width - 24

        copyButton = NSButton(title: Self.copyTitle, target: self, action: #selector(copyText))
        copyButton.bezelStyle = .rounded
        copyButton.toolTip = L("只把这一段的文字放进剪贴板，粘贴到哪里都行；材料仍留在盘里",
                               "Put just this capture's text on the clipboard to paste anywhere; it stays in the tray")
        handButton = NSButton(title: Self.handTitle, target: self, action: #selector(handOff))
        handButton.bezelStyle = .rounded
        handButton.bezelColor = .controlAccentColor
        handButton.toolTip = L("剪贴板里放好整盘的交接那一行，粘贴给 agent；这一盘还开着，之后截的还放进来",
                                 "Put the whole tray's hand-off line on the clipboard to paste to your agent; the tray stays open for later captures")
        intentButton = NSButton(title: "▾", target: self, action: #selector(showIntents(_:)))
        intentButton.bezelStyle = .rounded
        intentButton.toolTip = L("常用要求：总结、解释、翻译、找出处", "Common requests: summarize, explain, translate, find the source")
        let actions = NSStackView(views: [copyButton, NSView(), handButton, intentButton])
        actions.orientation = .horizontal
        actions.spacing = 4

        let hintText = NSTextField(wrappingLabelWithString: L("开启辅助功能后，能记下 PDF 的文件名和页码。", "Turn on Accessibility to keep the PDF's file name and page."))
        hintText.font = .systemFont(ofSize: 11)
        hintText.textColor = .secondaryLabelColor
        hintText.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        let hintOn = NSButton(title: L("开启…", "Turn on…"), target: self, action: #selector(hintOpen))
        hintOn.bezelStyle = .inline
        hintOn.controlSize = .small
        let hintNo = NSButton(title: L("不用了", "No thanks"), target: self, action: #selector(hintDismiss))
        hintNo.bezelStyle = .inline
        hintNo.controlSize = .small
        hintRow = NSStackView(views: [hintText, NSView(), hintOn, hintNo])
        hintRow.orientation = .horizontal
        hintRow.spacing = 4
        hintRow.isHidden = true

        stack = NSStackView(views: [top, firstLine, editorScroll, note, actions, hintRow])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 6
        stack.edgeInsets = NSEdgeInsets(top: 10, left: 12, bottom: 12, right: 12)
        stack.translatesAutoresizingMaskIntoConstraints = false
        bg.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: bg.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: bg.trailingAnchor),
            stack.topAnchor.constraint(equalTo: bg.topAnchor),
            stack.widthAnchor.constraint(equalToConstant: Self.width),
        ])
        for v in [top, firstLine!, editorScroll!, note!, actions, hintRow!] as [NSView] {
            v.widthAnchor.constraint(equalToConstant: Self.width - 24).isActive = true
        }
        p.contentView = bg
        panel = p
    }
}
