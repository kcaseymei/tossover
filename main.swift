// TossOver: press ⌘⇧2, drag a box on screen, the text inside goes to the clipboard.
// Press ⌘⇧1 to add the box to the tray instead: text, screenshot and where it came from;
// a small card confirms it and takes a typed or dictated note.
// Menu-bar app. OCR runs locally with Apple's Vision framework (language detected automatically).
import AppKit
import Carbon.HIToolbox
import ServiceManagement
import Vision

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    var statusItem: NSStatusItem!
    var hotKeyRef: EventHotKeyRef?
    var busy = false
    var basketHotKeyRef: EventHotKeyRef?
    var tray: Tray?
    let card = CaptureCard()
    let trayWindow = TrayWindow()
    var appBeforeCapture: NSRunningApplication?
    var newTrayHotKeyRef: EventHotKeyRef?
    var forceNewTray = false          // the next capture starts a new tray
    var previousItem: NSMenuItem!
    var openItem: NSMenuItem!
    var fullTextItem: NSMenuItem!
    /// What goes on the clipboard after each capture: false = one line pointing at the tray file, true = the whole text.
    var clipboardFullText: Bool {
        get { UserDefaults.standard.bool(forKey: "clipboardFullText") }
        set { UserDefaults.standard.set(newValue, forKey: "clipboardFullText") }
    }

    func applicationDidFinishLaunching(_ note: Notification) {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusItem.button?.image = NSImage(systemSymbolName: "paperplane", accessibilityDescription: "TossOver")
        statusItem.button?.image?.isTemplate = true
        statusItem.button?.imagePosition = .imageLeft
        let menu = NSMenu()
        menu.addItem(withTitle: "框选识别文字  ⌘⇧2", action: #selector(grab), keyEquivalent: "")
        menu.addItem(withTitle: "框选放进收集盘  ⌘⇧1", action: #selector(grabToBasket), keyEquivalent: "")
        menu.addItem(withTitle: "框选放进新的一盘  ⌘⇧N", action: #selector(grabToNewTray), keyEquivalent: "")
        openItem = menu.addItem(withTitle: "打开收集盘", action: #selector(openBasket), keyEquivalent: "")
        previousItem = menu.addItem(withTitle: "上一盘", action: #selector(reopenPrevious), keyEquivalent: "")
        menu.addItem(.separator())
        fullTextItem = menu.addItem(withTitle: "剪贴板放全文（不勾 = 放托盘文件路径）", action: #selector(toggleFullText), keyEquivalent: "")
        menu.addItem(.separator())
        menu.addItem(withTitle: "允许读取本地文件路径…", action: #selector(askAccessibility), keyEquivalent: "")
        loginItem = menu.addItem(withTitle: "开机自动启动", action: #selector(toggleLogin), keyEquivalent: "")
        menu.addItem(.separator())
        menu.addItem(withTitle: "退出 TossOver", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        for item in menu.items where item.action != #selector(NSApplication.terminate(_:)) { item.target = self }
        menu.delegate = self
        menu.autoenablesItems = false
        statusItem.menu = menu
        registerHotKey()
        card.onChange = { [weak self] in self?.trayWindow.reload() }
        // The note is final when the card closes: refresh the hand-off text then. (Not on every
        // keystroke: Handy pastes through the clipboard and puts the old content back afterwards.)
        card.onClose = { [weak self] in self?.updateClipboard() }
        trayWindow.onRenamed = { [weak self] in self?.updateClipboard() }
        // Carry on with the latest tray after a restart; the 30-minute and fetched rules still apply.
        tray = TrayStore.list().first.flatMap { Tray(opening: $0) }
        trayWindow.onCopyPath = { [weak self] in self?.copyPath() }
        trayWindow.onCopyAll = { [weak self] in self?.copyAll() }
        trayWindow.onNewTray = { [weak self] in self?.startNewTray() }
        // Start at login is on by default; the menu toggle stores the choice.
        // Re-registering on launch keeps it working after the app is renamed or moved.
        // Development: TOSSOVER_DEMO=1 shows the card with a made-up capture (no screen access needed).
        // A demo build must never become a login item.
        let demo = ProcessInfo.processInfo.environment["TOSSOVER_DEMO"] != nil
        if demo && SMAppService.mainApp.status == .enabled { try? SMAppService.mainApp.unregister() }
        let wantsLogin = UserDefaults.standard.object(forKey: "wantsLogin") as? Bool ?? true
        if !demo && wantsLogin && SMAppService.mainApp.status != .enabled { try? SMAppService.mainApp.register() }
        refreshLoginItem()
        if demo {
            var s = CaptureSource()
            s.app = "Google Chrome"; s.windowTitle = "How to fix your entire life in 1 day"
            s.url = "https://example.com/life"
            appBeforeCapture = NSWorkspace.shared.frontmostApplication
            addToTray(text: "You are not where you want to be because you are not the person who would be there.\n第二段中文。",
                      image: URL(fileURLWithPath: "/nonexistent.png"), source: s)
            if ProcessInfo.processInfo.environment["TOSSOVER_DEMO"] == "paste" {   // ⌘V must reach the note field
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                    self.setClipboard("口述的批注 pasted")
                    print("paste handled:", self.card.pressCommand("v", keyCode: 9))
                    self.card.close(returnFocus: false)
                    exit(0)
                }
            }
        }
    }

    var loginItem: NSMenuItem!

    @objc func toggleLogin() {
        let s = SMAppService.mainApp
        do {
            if s.status == .enabled { try s.unregister() } else { try s.register() }
            UserDefaults.standard.set(s.status == .enabled, forKey: "wantsLogin")
        } catch { flash("设置失败") }
        refreshLoginItem()
    }

    func refreshLoginItem() {
        loginItem.state = SMAppService.mainApp.status == .enabled ? .on : .off
    }

    func registerHotKey() {
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let selfPtr = Unmanaged.passUnretained(self).toOpaque()
        InstallEventHandler(GetApplicationEventTarget(), { _, event, userData in
            let me = Unmanaged<AppDelegate>.fromOpaque(userData!).takeUnretainedValue()
            var hk = EventHotKeyID()
            GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                              nil, MemoryLayout<EventHotKeyID>.size, nil, &hk)
            DispatchQueue.main.async {
                switch hk.id {
                case 2: me.grabToBasket()
                case 3: me.grabToNewTray()
                default: me.grab()
                }
            }
            return noErr
        }, 1, &spec, selfPtr, nil)
        let id = EventHotKeyID(signature: OSType(0x54475242), id: 1) // "TGRB"
        RegisterEventHotKey(UInt32(kVK_ANSI_2), UInt32(cmdKey | shiftKey), id,
                            GetApplicationEventTarget(), 0, &hotKeyRef)
        let id2 = EventHotKeyID(signature: OSType(0x54475242), id: 2)
        RegisterEventHotKey(UInt32(kVK_ANSI_1), UInt32(cmdKey | shiftKey), id2,
                            GetApplicationEventTarget(), 0, &basketHotKeyRef)
        // ⌘⇧N (Casey's choice, 2026-12-07): capture into a new tray. While TossOver runs,
        // other apps no longer get ⌘⇧N (new folder in Finder, incognito window in Chrome).
        let id3 = EventHotKeyID(signature: OSType(0x54475242), id: 3)
        RegisterEventHotKey(UInt32(kVK_ANSI_N), UInt32(cmdKey | shiftKey), id3,
                            GetApplicationEventTarget(), 0, &newTrayHotKeyRef)
    }

    @objc func openBasket() { trayWindow.tray = forceNewTray ? nil : tray; trayWindow.show() }

    func copyPath() {
        guard let tray else { return }
        setClipboard(TrayStore.handoffLine(tray.file))
        trayWindow.flash("已复制路径")
    }

    func copyAll() {
        guard let tray else { return }
        setClipboard(tray.text)
        trayWindow.flash("已复制全文")
    }

    func setClipboard(_ s: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(s, forType: .string)
    }

    /// The next capture starts a new tray; the old one stays on disk.
    func startNewTray() {
        forceNewTray = true
        trayWindow.tray = nil
    }

    /// Fills the clipboard with the hand-off text for the whole tray.
    func updateClipboard() {
        guard let tray else { return }
        trayWindow.flush()
        setClipboard(clipboardFullText ? tray.text : TrayStore.handoffLine(tray.file))
    }

    @objc func toggleFullText() {
        clipboardFullText.toggle()
        updateClipboard()
    }

    /// The tray used before the current one (the latest on disk when a new one is about to start).
    var previousTray: TrayInfo? {
        let current = forceNewTray ? nil : tray?.dir.lastPathComponent
        return TrayStore.list().first { $0.dir.lastPathComponent != current }
    }

    /// "上一盘": go back to the previous tray; captures land there again.
    @objc func reopenPrevious() {
        trayWindow.flush()
        guard let info = previousTray, let t = Tray(opening: info) else { return }
        card.close(returnFocus: false)
        t.reopen()
        tray = t
        forceNewTray = false
        updateClipboard()
        openBasket()
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        fullTextItem.state = clipboardFullText ? .on : .off
        func short(_ t: String) -> String { t.count > 36 ? String(t.prefix(36)) + "…" : t }
        // Name the current tray, so it is clear which one captures go into.
        if let t = tray, !forceNewTray {
            let startsNew = t.isStale() ? "（下次截取开新盘）" : ""
            openItem.title = "打开收集盘：\(short(t.meta.title)) · \(t.meta.count) 段\(startsNew)"
        } else {
            openItem.title = "打开收集盘（空，下次截取开新盘）"
        }
        if let p = previousTray {
            let name = short(p.meta.title)
            previousItem.title = "上一盘：\(name) · \(p.meta.count) 段"
            previousItem.isEnabled = true
        } else {
            previousItem.title = "上一盘"
            previousItem.isEnabled = false
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        card.close(returnFocus: false)
        trayWindow.flush()
    }

    @objc func grabToNewTray() { captureToTray(newTray: true) }

    @objc func askAccessibility() {
        let opts = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        if AXIsProcessTrustedWithOptions(opts) { flash("已允许") }
    }

    /// Like grab(), but the capture goes into the tray with its screenshot and source.
    @objc func grabToBasket() { captureToTray(newTray: false) }

    func captureToTray(newTray: Bool) {
        guard !busy else { return }
        busy = true
        card.close(returnFocus: false)
        if let front = NSWorkspace.shared.frontmostApplication, front != NSRunningApplication.current { appBeforeCapture = front }
        let path = NSTemporaryDirectory() + "tossover-\(UUID().uuidString).png"
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
        task.arguments = ["-i", "-x", path]
        task.terminationHandler = { [weak self] _ in
            DispatchQueue.main.async {
                guard let self else { return }
                self.busy = false
                let endPoint = NSEvent.mouseLocation   // where the drag ended
                guard let image = NSImage(contentsOfFile: path),
                      let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return } // cancelled
                if newTray { self.forceNewTray = true }   // only once the capture really happened
                // The card comes up at once with what is known already (app and window title);
                // recognition runs in the background, then the URL / file path lookup.
                let win = SourceFinder.windowUnder(endPoint)
                var source = CaptureSource()
                source.app = win?.owner ?? ""; source.windowTitle = win?.title ?? ""
                guard let (t, n) = self.addToTray(text: CaptureCard.pendingText, image: URL(fileURLWithPath: path), source: source) else { return }
                DispatchQueue.global(qos: .userInitiated).async {
                    let text = Self.recognize(cg)
                    DispatchQueue.main.async {
                        t.modify(n) { $0.text = text }
                        self.card.textArrived(n, in: t)
                        self.trayWindow.reload()
                        DispatchQueue.main.async {   // after the text is on screen: this lookup can take a moment
                            if let win {
                                let d = SourceFinder.details(win, text: text)
                                t.modify(n) { $0.url = d.url; $0.jumpLink = d.jumpLink; $0.filePath = d.filePath }
                                self.trayWindow.reload()
                            }
                            self.updateClipboard()
                        }
                    }
                }
            }
        }
        try? task.run()
    }

    @discardableResult
    func addToTray(text: String, image: URL, source: CaptureSource) -> (Tray, Int)? {
        var c = Capture()
        c.app = source.app; c.windowTitle = source.windowTitle
        c.url = source.url; c.jumpLink = source.jumpLink; c.filePath = source.filePath
        c.text = text
        trayWindow.flush()
        // A new tray when asked for, when an agent fetched the current one, or after 30 minutes without a capture.
        let t: Tray
        let isNew: Bool
        if let current = tray, !forceNewTray, !current.isStale() { t = current; isNew = false } else { t = Tray(first: c); isNew = true }
        forceNewTray = false
        tray = t
        try? FileManager.default.moveItem(at: image, to: t.nextShot)
        c = t.add(c)
        trayWindow.tray = t
        updateClipboard()
        card.show(c, in: t, isNewTray: isNew, previousApp: appBeforeCapture)
        return (t, c.n)
    }

    @objc func grab() {
        guard !busy else { return }
        busy = true
        let path = NSTemporaryDirectory() + "tossover-\(UUID().uuidString).png"
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
        task.arguments = ["-i", "-x", path]   // interactive box select, no sound
        task.terminationHandler = { [weak self] _ in
            defer { try? FileManager.default.removeItem(atPath: path); DispatchQueue.main.async { self?.busy = false } }
            guard let image = NSImage(contentsOfFile: path),
                  let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return } // cancelled
            let text = Self.recognize(cg)
            DispatchQueue.main.async { self?.finish(text) }
        }
        try? task.run()
    }

    static func recognize(_ image: CGImage) -> String {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = true
        // Let Vision detect the language: covers Chinese, English, Japanese, Korean, European languages and more.
        request.automaticallyDetectsLanguage = true
        try? VNImageRequestHandler(cgImage: image).perform([request])
        let lines = (request.results ?? []).compactMap { obs -> OCRLine? in
            guard let c = obs.topCandidates(1).first else { return nil }
            return OCRLine(text: c.string, box: obs.boundingBox, confidence: c.confidence)
        }
        return Formatter.format(lines, aspect: CGFloat(image.width) / CGFloat(max(image.height, 1)))
    }

    func finish(_ text: String) {
        if text.isEmpty { flash("没认出文字"); NSSound.beep(); return }
        setClipboard(text)
        flash("已复制 \(text.count) 字")
    }

    // Briefly show the result in the menu bar instead of needing notification permission.
    func flash(_ msg: String) {
        statusItem.button?.title = " " + msg
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { self.statusItem.button?.title = "" }
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
