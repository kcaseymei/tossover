// TossOver: press ⌃⌥C, drag a box on screen, the text inside goes to the clipboard.
// Press ⌃⌥B to add the box to the current tray instead (⌃⌥N starts a new one): text, screenshot and where it came from;
// a small strip confirms it and takes a typed or dictated note.
// Menu-bar app. OCR runs locally with Apple's Vision framework (language detected automatically).
import AppKit
import Carbon.HIToolbox
import ServiceManagement
import Vision

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    var statusItem: NSStatusItem!
    var busy = false
    var tray: Tray?
    let card = CaptureCard()
    let trayWindow = TrayWindow()
    var appBeforeCapture: NSRunningApplication?
    var dragStart: NSPoint?           // where the capture drag began (screen points)
    var dragMonitor: Any?
    var lastBox: NSRect?              // the boxed area of the capture being added
    let shortcutsWindow = ShortcutsWindow()
    lazy var settingsWindow = SettingsWindow(shortcuts: shortcutsWindow)
    let permissionsWindow = PermissionsWindow()
    var cleanupTimer: Timer?
    let connectWindow = ConnectWindow()
    // Phone capture (phone.swift, phonewindow.swift) is only in builds made with PHONE=1 (build.sh):
    // Casey's own build has it; the public build does not show it and never contacts the relay.
    #if PHONE
    let phoneWindow = PhoneWindow()
    #endif
    var phoneTimer: Timer?
    var phoneBusy = false
    var phoneLastTry = Date.distantPast
    let dot = FloatingDot()
    var forceNewTray = false          // the next capture starts a new tray
    var handedOff = false             // the current tray was copied (Hand to AI, copy for chat, copy path): the next capture starts a new tray (Casey, 2026-12-15)
    var clipboardHeld = false         // the user copied one capture's text from the card: leave it until the next capture
    var recentItem: NSMenuItem!
    var openItem: NSMenuItem!
    /// What goes on the clipboard after each capture: false = one line pointing at the tray file, true = the whole text.
    var clipboardFullText: Bool {
        get { UserDefaults.standard.bool(forKey: "clipboardFullText") }
        set { UserDefaults.standard.set(newValue, forKey: "clipboardFullText") }
    }

    func applicationDidFinishLaunching(_ note: Notification) {
        // Settings saved under the old bundle id (local.casey.textgrab) move over once.
        let defaults = UserDefaults.standard
        if !defaults.bool(forKey: "migratedOldSettings") {
            for (k, v) in defaults.persistentDomain(forName: "local.casey.textgrab") ?? [:] where defaults.object(forKey: k) == nil {
                defaults.set(v, forKey: k)
            }
            defaults.set(true, forKey: "migratedOldSettings")
        }
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusItem.button?.image = Self.menuBarIcon()
        statusItem.button?.imagePosition = .imageLeft
        Hotkeys.migrateDefaults()   // before the menu shows the shortcuts
        buildMenu()
        Hotkeys.shared.onPress = { [weak self] action in self?.capture(action) }
        Hotkeys.shared.registerAll()
        shortcutsWindow.onChange = { [weak self] in self?.buildMenu(); self?.trayWindow.reload() }
        card.onChange = { [weak self] in self?.trayWindow.reload() }
        // The note is final when the card closes: refresh the hand-off text then. (Not on every
        // keystroke: Handy pastes through the clipboard and puts the old content back afterwards.)
        // The plane on the floating dot comes back now: the hand-off text is ready to paste.
        // (Not when a new capture closed the card: then the plane stays out for that one.)
        card.onClose = { [weak self] in
            guard let self else { return }
            self.updateClipboard()
            if !self.busy { self.dot.land(received: true) }
        }
        // "Copy just this text" on the card: keep that on the clipboard until the next capture.
        card.onCopyText = { [weak self] text in self?.setClipboard(text); self?.clipboardHeld = true }
        card.onHandOff = { [weak self] in self?.handOff() }
        card.onCopyForChat = { [weak self] in self?.copyForChat() }
        trayWindow.onRenamed = { [weak self] in self?.updateClipboard() }
        // Carry on with the latest tray after a restart; the 2-hour rule still applies.
        tray = TrayStore.list().first.flatMap { Tray(opening: $0) }
        trayWindow.onCopyPath = { [weak self] in self?.copyPath() }
        trayWindow.onCopyAll = { [weak self] in self?.copyForChat() }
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
        dot.onCapture = { [weak self] action in self?.capture(action) }
        dot.onOpenTray = { [weak self] in self?.openBasket() }
        dot.onHide = { [weak self] in self?.toggleDot() }
        dot.onSettings = { [weak self] in self?.showSettings() }
        #if PHONE
        dot.onPhone = { [weak self] in self?.showPhone() }
        #endif
        dot.onHandOff = { [weak self] in self?.handOff() }
        dot.onCopyForChat = { [weak self] in self?.copyForChat() }
        dot.recentTrays = { [weak self] in self?.recentTraysMenu() ?? NSMenu() }
        settingsWindow.onLogin = { [weak self] in self?.toggleLogin() }
        settingsWindow.onDot = { [weak self] in self?.toggleDot() }
        settingsWindow.onLanguage = { [weak self] in self?.setLanguage(key: $0) }
        settingsWindow.onFullText = { [weak self] on in self?.clipboardFullText = on; self?.updateClipboard(force: true) }
        settingsWindow.fullText = { [weak self] in self?.clipboardFullText ?? false }
        settingsWindow.currentTray = { [weak self] in self?.tray?.dir }
        settingsWindow.onCleanNow = { [weak self] in self?.cleanUp(manual: true) }
        // Old trays: once shortly after launch, then once a day.
        if !demo {
            DispatchQueue.main.asyncAfter(deadline: .now() + 20) { [weak self] in self?.cleanUp(manual: false) }
            cleanupTimer = Timer.scheduledTimer(withTimeInterval: 24 * 3600, repeats: true) { [weak self] _ in self?.cleanUp(manual: false) }
        }
        // Notes saved from a phone AI: picked up every minute while connected (phone.swift).
        #if PHONE
        phoneWindow.onConnected = { [weak self] in self?.pickUpPhone() }
        #endif
        if !demo && Self.hasPhone {
            DispatchQueue.main.asyncAfter(deadline: .now() + 5) { [weak self] in self?.pickUpPhone() }
            phoneTimer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in self?.pickUpPhone() }
        }
        if !demo || ProcessInfo.processInfo.environment["TOSSOVER_DEMO"] == "dot" { dot.update() }
        // First launch, or Screen Recording still off: the permissions checklist (permissions.swift).
        if !demo && (!Permissions.checklistShown || !CGPreflightScreenCaptureAccess()) {
            DispatchQueue.main.async { self.permissionsWindow.show() }
        }
        card.onAskAccess = { Permissions.askAccess() }
        if demo {
            let savedClipboard = NSPasteboard.general.string(forType: .string)   // the demos below put it back
            var s = CaptureSource()
            s.app = "Google Chrome"; s.windowTitle = "How to fix your entire life in 1 day"
            s.url = "https://example.com/life"
            appBeforeCapture = NSWorkspace.shared.frontmostApplication
            if let v = NSScreen.main?.visibleFrame {   // pretend a box in the middle of the screen
                lastBox = NSRect(x: v.midX - 260, y: v.midY - 60, width: 520, height: 180)
            }
            addToTray(text: "You are not where you want to be because you are not the person who would be there.\n第二段中文。",
                      image: URL(fileURLWithPath: "/nonexistent.png"), source: s)
            #if PHONE
            if ProcessInfo.processInfo.environment["TOSSOVER_DEMO"] == "phone" {   // look at the phone window (set TOSSOVER_RELAY)
                card.close(returnFocus: false)
                phoneWindow.show()
                if ProcessInfo.processInfo.environment["TOSSOVER_DEMO_CODE"] != nil {   // press "Make a pairing code"
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1) { self.phoneWindow.perform(Selector(("newCode"))) }
                }
                phoneTimer = Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { [weak self] _ in self?.phoneLastTry = .distantPast; self?.pickUpPhone() }
            }
            #endif
            if ProcessInfo.processInfo.environment["TOSSOVER_DEMO"] == "permissions" {   // pictures of the checklist and the card hint
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
                    let dir = ProcessInfo.processInfo.environment["TOSSOVER_SHOTS"] ?? NSTemporaryDirectory()
                    func save(_ rep: NSBitmapImageRep?, _ name: String) {
                        guard let d = rep?.representation(using: .png, properties: [:]) else { return }
                        try? d.write(to: URL(fileURLWithPath: dir).appendingPathComponent(name))
                    }
                    save(self.permissionsWindow.snapshot(screen: false, access: false), "checklist-first.png")
                    save(self.permissionsWindow.snapshot(screen: true, access: false), "checklist-screen-on.png")
                    if let t = self.tray { self.card.showAccessHint(t.meta.count, in: t) }
                    save(self.card.snapshot(), "card-hint.png")
                    exit(0)
                }
            }
            if ProcessInfo.processInfo.environment["TOSSOVER_DEMO"] == "connect" {   // look at the connect window
                card.close(returnFocus: false)
                connectWindow.show()
            }
            if ProcessInfo.processInfo.environment["TOSSOVER_DEMO"] == "copy" {   // the card's copy button holds the clipboard
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                    self.card.copyText()
                    self.card.close(returnFocus: false)
                    print("clipboard after close:", NSPasteboard.general.string(forType: .string) ?? "nil")
                    exit(0)
                }
            }
            if ProcessInfo.processInfo.environment["TOSSOVER_DEMO"] == "onetray" {   // one tray across windows (0.7.0); prints checks
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { self.demoOneTray(restoring: savedClipboard) }
            }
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

    /// Development (TOSSOVER_DEMO=onetray): walks Return, Hand to AI, a capture from another window and a new tray,
    /// printing what the clipboard and tray hold. TOSSOVER_DEMO_PAUSE=1 keeps the new tray's strip up for a screenshot.
    func demoOneTray(restoring saved: String?) {
        func clip() -> String { NSPasteboard.general.string(forType: .string) ?? "" }
        func check(_ ok: Bool, _ what: String) { print(ok ? "ok  " : "FAIL", what) }
        guard let first = tray else { print("FAIL no tray"); exit(1) }
        _ = card.control(NSTextField(), textView: NSTextView(), doCommandBy: #selector(NSResponder.insertNewline(_:)))
        check(!card.isOpen && !first.wasSent, "Return on the strip: strip closed, tray not handed off")
        check(clip().contains(first.file.path), "clipboard holds the tray's hand-off line")
        handOff()
        check(first.wasSent && clip().contains(first.file.path), "Hand to AI: line copied, tray marked sent")
        var other = CaptureSource(); other.app = "Preview"; other.windowTitle = "Paper.pdf"
        addToTray(text: "After the hand-off.", image: URL(fileURLWithPath: "/nonexistent.png"), source: other)
        check(tray !== first && first.meta.count == 1, "the capture after Hand to AI starts a new tray")
        reopen(TrayStore.info(first.dir)!)   // Recent trays › add to this tray again
        addToTray(text: "From another window.", image: URL(fileURLWithPath: "/nonexistent.png"), source: other)
        check(tray === first && first.meta.count == 2 && first.meta.sentCount == 1, "capture from another window joins the same tray; item 1 counts as sent")
        check(clip() == TrayStore.handoffLine(first.file, sent: 1, count: 2), "hand-off line names item 2 as new")
        let copied = copyPreviousTray(); forceNewTray = true
        addToTray(text: "New topic.", image: URL(fileURLWithPath: "/nonexistent.png"), source: other, keepClipboard: copied)
        guard let second = tray else { print("FAIL no new tray"); exit(1) }
        check(copied && second !== first && second.meta.count == 1, "new tray started")
        check(clip() == TrayStore.handoffLine(first.file, sent: 1, count: 2), "previous tray's line on the clipboard")
        let finish = {
            self.card.close(returnFocus: false)
            check(clip() == TrayStore.handoffLine(first.file, sent: 1, count: 2), "strip closed: previous line still there")
            self.addToTray(text: "Second piece.", image: URL(fileURLWithPath: "/nonexistent.png"), source: other)
            check(self.tray === second && clip().contains(second.file.path), "next capture: new tray's line")
            let recent = self.recentTraysMenu().items
            check(recent.count == 3 && recent[0].title.contains(L("当前", "current")) && recent[1].submenu?.items.count == 2, "recent trays: 3, current first, each with copy and add-again")
            self.copyHandOff(TrayStore.info(first.dir)!)
            check(clip() == TrayStore.handoffLine(first.file, sent: 1, count: 2) && self.tray === second, "recent tray: copy hand-off, current tray unchanged")
            self.card.close(returnFocus: false)
            NSPasteboard.general.clearContents()
            if let saved { NSPasteboard.general.setString(saved, forType: .string) }
            exit(0)
        }
        if ProcessInfo.processInfo.environment["TOSSOVER_DEMO_PAUSE"] != nil {
            DispatchQueue.main.asyncAfter(deadline: .now() + 6, execute: finish)
        } else { finish() }
    }

    /// Builds the menu in the current language (again after a language change).
    func buildMenu() {
        let menu = NSMenu()
        func item(_ a: HotkeyAction, _ sel: Selector) {
            menu.addItem(withTitle: a.title + "  " + Hotkeys.shared.display(a), action: sel, keyEquivalent: "")
        }
        item(.copyText, #selector(grab))
        item(.addToTray, #selector(grabToBasket))
        item(.newTray, #selector(grabToNewTray))
        menu.addItem(withTitle: L("交给 AI（复制这一盘的交接）", "Hand to AI (copy this tray's hand-off)"), action: #selector(handOff), keyEquivalent: "")
        menu.addItem(withTitle: L("复制给网页版 AI（文字和截图）", "Copy for web chat (text and screenshots)"), action: #selector(copyForChat), keyEquivalent: "")
        openItem = menu.addItem(withTitle: "", action: #selector(openBasket), keyEquivalent: "")
        recentItem = menu.addItem(withTitle: L("最近的盘", "Recent trays"), action: nil, keyEquivalent: "")
        menu.addItem(.separator())
        menu.addItem(withTitle: L("连接到 agent…", "Connect to an agent…"), action: #selector(showConnect), keyEquivalent: "")
        #if PHONE
        menu.addItem(withTitle: L("连接手机 AI…", "Connect phone AI…"), action: #selector(showPhone), keyEquivalent: "")
        #endif
        menu.addItem(.separator())
        // Clipboard, floating button, shortcuts, old-tray cleanup, start at login and language live in Settings.
        menu.addItem(withTitle: L("设置…", "Settings…"), action: #selector(showSettings), keyEquivalent: ",")
        menu.addItem(withTitle: L("使用说明和权限…", "How to use and permissions…"), action: #selector(showGuide), keyEquivalent: "")
        menu.addItem(withTitle: L("权限…", "Permissions…"), action: #selector(showPermissions), keyEquivalent: "")
        menu.addItem(.separator())
        menu.addItem(withTitle: L("退出 TossOver", "Quit TossOver"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        for item in menu.items where item.action != #selector(NSApplication.terminate(_:)) { item.target = self }
        menu.delegate = self
        menu.autoenablesItems = false
        statusItem.menu = menu
    }

    func setLanguage(key: String) {
        UserDefaults.standard.set(key, forKey: "language")
        card.reset()
        settingsWindow.reset()
        permissionsWindow.reset()
        connectWindow.reset()
        #if PHONE
        phoneWindow.reset()
        #endif
        trayWindow.reset()
        buildMenu()
    }

    /// What the shortcuts do and which permissions macOS will ask for. Shown on first launch
    /// (while Screen Recording is not granted yet) and from the menu.
    @objc func showShortcuts() { settingsWindow.show(.shortcuts) }
    @objc func showSettings() { settingsWindow.show() }

    /// Old trays to the Trash, as set in Settings → Trays. The tray in use is never touched.
    /// The first time anything is moved, a note says what happened and where to find it.
    func cleanUp(manual: Bool) {
        let plan = Cleanup.plan(.current, trays: TrayStore.list(), keep: forceNewTray ? nil : tray?.dir)
        let d = UserDefaults.standard
        let when = DateFormatter.localizedString(from: Date(), dateStyle: .short, timeStyle: .short)
        guard !plan.isEmpty else {
            if manual { d.set(L("\(when)，没有要清理的。", "\(when), nothing to clean up."), forKey: "cleanup.lastResult") }
            return
        }
        let r = Cleanup.run(plan)
        let what = L("\(r.shots) 张截图、\(r.trays) 盘移到了废纸篓", "\(r.shots) screenshots and \(r.trays) trays moved to the Trash")
        d.set(L("\(when)，\(what)。", "\(when), \(what)."), forKey: "cleanup.lastResult")
        trayWindow.reload()
        if !manual && !d.bool(forKey: "cleanup.noticeShown") {
            d.set(true, forKey: "cleanup.noticeShown")
            let a = NSAlert()
            a.messageText = L("TossOver 清理了旧托盘", "TossOver cleaned up old trays")
            a.informativeText = L("\(what)。在废纸篓里可以拖回来。清理的时间可以在“设置 → 托盘”里改，或者关掉。",
                                  "\(what). You can drag them back from the Trash. Change or turn off the schedule in Settings → Trays.")
            a.addButton(withTitle: L("好", "OK"))
            a.addButton(withTitle: L("打开设置", "Open Settings"))
            NSApp.activate(ignoringOtherApps: true)
            if a.runModal() == .alertSecondButtonReturn { settingsWindow.show(.trays) }
        }
    }
    @objc func showConnect() { connectWindow.show() }
    #if PHONE
    static let hasPhone = true
    #else
    static let hasPhone = false
    #endif

    @objc func showPhone() {
        #if PHONE
        phoneWindow.show()
        #endif
    }

    /// Files notes waiting on the relay as trays. Quiet when not connected or offline. Does nothing without PHONE.
    func pickUpPhone() {
        #if PHONE
        guard !phoneBusy, let link = PhoneRelay.load(), Date().timeIntervalSince(phoneLastTry) > 10 else { return }
        phoneBusy = true; phoneLastTry = Date()
        Task { @MainActor in
            defer { phoneBusy = false }
            guard let trays = try? await PhoneRelay.pickUp(link), !trays.isEmpty else { return }
            flash(L("手机存来 \(trays.count) 条", "\(trays.count) from phone"))
        }
        #endif
    }

    @objc func toggleDot() {
        FloatingDot.isHidden.toggle()
        dot.update()
        if FloatingDot.isHidden { flash(L("悬浮按钮已隐藏，可在“设置”里打开", "Floating button hidden; turn it on in Settings")) }
        settingsWindow.refresh()
    }

    @objc func showGuide() {
        let granted = CGPreflightScreenCaptureAccess()
        let k1 = Hotkeys.shared.display(.addToTray), k2 = Hotkeys.shared.display(.copyText), kN = Hotkeys.shared.display(.newTray)
        let menuWord = L("（菜单）", "(menu)")
        func key(_ k: String) -> String { k.isEmpty ? menuWord : k }
        let alert = NSAlert()
        alert.messageText = L("TossOver 怎么用", "How TossOver works")
        alert.informativeText = L("""
            \(key(k1))  框选一块屏幕 → 文字、截图和来源放进这一盘，旁边的小条可以写批注（打字或语音输入，回车保存）。从几个窗口截的都进同一盘，剪贴板里一直放着整盘的交接那一行，粘贴给 Claude Code 等 agent 即可。
            \(key(k2))  框选一块屏幕 → 只把文字复制到剪贴板。
            \(key(kN))  新开一盘再框选；上一盘的交接那一行会放进剪贴板，可以贴给 AI。
            “交给 AI”复制整盘的交接，下次截取自动开新盘。两小时没有截取，也会开新盘。以前的盘在菜单“最近的盘”里，可以接着放。
            快捷键可以在菜单的“设置…”里改。

            需要的权限：
            • 屏幕录制（必须）：用来截取你框选的区域。\(granted ? "已允许。" : "还没允许：点下面的按钮，在系统设置里打开 TossOver，然后重新启动它。")
            • 自动化（第一次在浏览器里截取时询问）：读取当前网页的网址。
            • 辅助功能（可选，菜单“权限…”里开启）：读取 PDF、Word 等文档的文件路径。

            文字识别在本机完成，内容只保存在 ~/TossOver/trays。
            """, """
            \(key(k1))  Box part of the screen → its text, a screenshot and the source go into this tray; the strip beside it takes a note (typed or dictated, Return saves it). Captures from several windows land in the same tray, and the clipboard always holds the whole tray's hand-off line to paste into Claude Code or another agent.
            \(key(k2))  Box part of the screen → only copy the text.
            \(key(kN))  Start a new tray, then box; the previous tray's hand-off line goes on the clipboard, ready to paste to your AI.
            Hand to AI copies the whole tray's hand-off; the next capture starts a new tray. So does a capture after 2 hours without one. Earlier trays are under Recent trays in the menu, where you can add to them again.
            Change the shortcuts in the menu under Settings….

            Permissions:
            • Screen Recording (required): to capture the area you box. \(granted ? "Granted." : "Not granted yet: use the button below, turn TossOver on in System Settings, then start it again.")
            • Automation (asked the first time you capture in a browser): to read the page URL.
            • Accessibility (optional, from the menu: Permissions…): to read the file path of PDFs, Word documents and others.

            Text recognition runs on this Mac; everything stays in ~/TossOver/trays.
            """)
        alert.addButton(withTitle: L("好", "OK"))
        if !granted { alert.addButton(withTitle: L("打开系统设置", "Open System Settings")) }
        NSApp.activate(ignoringOtherApps: true)
        if alert.runModal() == .alertSecondButtonReturn {
            CGRequestScreenCaptureAccess()
            NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture")!)
        }
    }

    /// The menu-bar mark: three corners of a selection box, a paper plane as the fourth
    /// (same drawing as assets/menubar.svg, on its 24-unit grid).
    static func menuBarIcon() -> NSImage {
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: true) { _ in
            let t = NSAffineTransform()
            t.scale(by: 18.0 / 24.0)
            t.concat()
            NSColor.black.set()
            let box = NSBezierPath()
            box.lineWidth = 2
            box.lineCapStyle = .round
            box.lineJoinStyle = .round
            for corner in [[(8.5, 8.0), (4.5, 8.0), (4.5, 12.0)], [(4.5, 16.0), (4.5, 20.0), (8.5, 20.0)], [(12.5, 20.0), (16.5, 20.0), (16.5, 16.0)]] {
                box.move(to: NSPoint(x: corner[0].0, y: corner[0].1))
                box.line(to: NSPoint(x: corner[1].0, y: corner[1].1))
                box.line(to: NSPoint(x: corner[2].0, y: corner[2].1))
            }
            box.stroke()
            let plane = NSBezierPath()
            let pts = [(21.5, 2.5), (2.8, 9.6), (9.8, 12.7), (12.9, 19.7)].map { NSPoint(x: 10.2 + $0.0 * 0.56, y: 1.3 + $0.1 * 0.56) }
            plane.move(to: pts[0])
            for p in pts.dropFirst() { plane.line(to: p) }
            plane.close()
            plane.fill()
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = "TossOver"
        return image
    }

    @objc func toggleLogin() {
        let s = SMAppService.mainApp
        do {
            if s.status == .enabled { try s.unregister() } else { try s.register() }
            UserDefaults.standard.set(s.status == .enabled, forKey: "wantsLogin")
        } catch { flash(L("设置失败", "Could not change it")) }
        refreshLoginItem()
    }

    func refreshLoginItem() { settingsWindow.refresh() }

    @objc func openBasket() { trayWindow.tray = forceNewTray ? nil : tray; trayWindow.show() }

    /// The items so far count as sent: the next hand-off line says which ones are new. The tray stays open.
    func markHandedOff() {
        guard let tray, !forceNewTray else { return }
        TrayStore.markHandedOff(tray.dir)
    }

    /// 交给 AI (strip, floating button, menu bar): the whole tray's hand-off line goes on the clipboard.
    /// The next capture starts a new tray (Casey, 2026-12-15; was: the tray stays open).
    @objc func handOff() {
        guard let tray, !forceNewTray, tray.meta.count > 0 else { flash(L("这一盘还是空的", "This tray is empty")); return }
        updateClipboard(force: true)
        markHandedOff()
        handedOff = true
        flash(L("已复制，粘贴给 AI；下次截取开新盘", "Copied: paste it to your AI. The next capture starts a new tray"))
    }

    /// The hand-off line of a tray that is not the current one (recent trays menu).
    func copyHandOff(_ info: TrayInfo) {
        if !forceNewTray, info.dir.lastPathComponent == tray?.dir.lastPathComponent { handOff(); return }
        setClipboard(TrayStore.handoffLine(info.file, sent: info.meta.sentCount ?? 0, count: info.meta.count))
        clipboardHeld = true
        TrayStore.markHandedOff(info.dir)
        flash(L("已复制“\(Self.short(info.meta.title))”的交接", "Copied the hand-off for “\(Self.short(info.meta.title))”"))
    }

    /// New tray: the previous tray's hand-off line goes on the clipboard, ready to paste,
    /// and stays there through the first capture of the new tray. false when there was nothing to copy.
    @discardableResult
    func copyPreviousTray() -> Bool {
        guard let old = tray, !forceNewTray, old.meta.count > 0 else { return false }
        trayWindow.flush()
        setClipboard(TrayStore.handoffLine(old.file, sent: old.meta.sentCount ?? 0, count: old.meta.count))
        TrayStore.markHandedOff(old.dir)
        clipboardHeld = true
        return true
    }

    func copyPath() {
        guard let tray else { return }
        setClipboard(TrayStore.handoffLine(tray.file, sent: tray.meta.sentCount ?? 0, count: tray.meta.count))
        markHandedOff()
        if !forceNewTray { handedOff = true }
        trayWindow.flash(L("已复制路径", "path copied"))
    }

    /// 复制给网页版 AI (strip ▾, floating button, menu bar, tray window): clean text and the screenshots
    /// (stitched into one image when there are several) for ChatGPT / Claude in a browser or the Claude app.
    @objc func copyForChat() {
        guard let tray, !forceNewTray, tray.meta.count > 0 else { flash(L("这一盘还是空的", "This tray is empty")); return }
        trayWindow.flush()
        putForChat(tray.text, sent: tray.meta.sentCount ?? 0, count: tray.meta.count, dir: tray.dir)
        handedOff = true
    }

    func putForChat(_ text: String, sent: Int, count: Int, dir: URL) {
        let c = ChatClipboard.make(text, sent: sent, count: count)
        ChatClipboard.write(c)
        clipboardHeld = true   // later captures leave it there until the next explicit copy
        TrayStore.markHandedOff(dir)
        flash(c.images.isEmpty
              ? L("已复制文字，粘贴到网页版 AI", "Text copied: paste it into your web chat")
              : L("已复制文字和截图，一次粘贴到网页版 AI", "Text and screenshots copied: paste once into your web chat"))
    }

    func setClipboard(_ s: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(s, forType: .string)
    }

    /// The next capture starts a new tray; the old one stays on disk and its hand-off line goes on the clipboard.
    func startNewTray() {
        if copyPreviousTray() { flash(L("上一盘已复制，可以贴给 AI", "Previous tray copied: paste it to your AI")) }
        forceNewTray = true
        trayWindow.tray = nil
    }

    /// Fills the clipboard with the hand-off text for the whole tray.
    /// force: an explicit choice in the menu or tray window, which wins over a held clipboard.
    func updateClipboard(force: Bool = false) {
        if clipboardHeld && !force { return }
        clipboardHeld = false
        guard let tray else { return }
        trayWindow.flush()
        let sent = tray.meta.sentCount ?? 0, count = tray.meta.count
        if clipboardFullText {
            setClipboard(TrayStore.sentNote(sent: sent, count: count).map { $0 + "\n\n" + tray.text } ?? tray.text)
        } else {
            setClipboard(TrayStore.handoffLine(tray.file, sent: sent, count: count))
        }
    }

    @objc func toggleFullText() {
        clipboardFullText.toggle()
        updateClipboard(force: true)
    }

    static func short(_ t: String) -> String { t.count > 36 ? String(t.prefix(36)) + "…" : t }

    /// 最近的盘: the latest trays, each with 复制交接 and 接着放这一盘. Shared by the menu bar and the floating button.
    func recentTraysMenu() -> NSMenu {
        let menu = NSMenu()
        menu.autoenablesItems = false
        let current = forceNewTray ? nil : tray?.dir.lastPathComponent
        let all = TrayStore.list()   // the current tray first, then the latest
        let trays = (all.filter { $0.dir.lastPathComponent == current } + all.filter { $0.dir.lastPathComponent != current }).prefix(8)
        if trays.isEmpty {
            menu.addItem(withTitle: L("还没有盘", "No trays yet"), action: nil, keyEquivalent: "").isEnabled = false
        }
        for info in trays {
            let isCurrent = info.dir.lastPathComponent == current
            let when = TrayStore.fmt(Calendar.current.isDateInToday(info.meta.lastCapture) ? "HH:mm" : "M/d HH:mm", info.meta.lastCapture)
            let title = Self.short(info.meta.title) + L(" · \(info.meta.count) 段 · \(when)", " · \(info.meta.count) items · \(when)")
                + (isCurrent ? L("（当前）", " (current)") : "")
            let item = menu.addItem(withTitle: title, action: nil, keyEquivalent: "")
            let sub = NSMenu()
            sub.autoenablesItems = false
            let copy = sub.addItem(withTitle: L("复制交接", "Copy hand-off"), action: #selector(recentCopy(_:)), keyEquivalent: "")
            copy.target = self; copy.representedObject = info.dir
            let chat = sub.addItem(withTitle: L("复制给网页版 AI", "Copy for web chat"), action: #selector(recentChat(_:)), keyEquivalent: "")
            chat.target = self; chat.representedObject = info.dir
            let use = sub.addItem(withTitle: L("接着放这一盘", "Add to this tray again"), action: #selector(recentReopen(_:)), keyEquivalent: "")
            use.target = self; use.representedObject = info.dir
            use.isEnabled = !isCurrent
            item.submenu = sub
        }
        return menu
    }

    @objc func recentCopy(_ sender: NSMenuItem) {
        guard let dir = sender.representedObject as? URL, let info = TrayStore.info(dir) else { return }
        copyHandOff(info)
    }

    @objc func recentChat(_ sender: NSMenuItem) {
        guard let dir = sender.representedObject as? URL, let info = TrayStore.info(dir) else { return }
        if !forceNewTray, info.dir.lastPathComponent == tray?.dir.lastPathComponent { copyForChat(); return }
        guard let text = try? String(contentsOf: info.file, encoding: .utf8) else { return }
        putForChat(text, sent: info.meta.sentCount ?? 0, count: info.meta.count, dir: info.dir)
    }

    @objc func recentReopen(_ sender: NSMenuItem) {
        guard let dir = sender.representedObject as? URL, let info = TrayStore.info(dir) else { return }
        reopen(info)
    }

    /// Go back to an earlier tray; captures land there again.
    func reopen(_ info: TrayInfo) {
        trayWindow.flush()
        guard let t = Tray(opening: info) else { return }
        card.close(returnFocus: false)
        t.reopen()
        tray = t
        forceNewTray = false
        handedOff = false
        updateClipboard(force: true)
        openBasket()
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        pickUpPhone()
        // Name the current tray, so it is clear which one captures go into.
        if let t = tray, !forceNewTray {
            let startsNew = handedOff ? L("（已交给 AI，下次截取开新盘）", " (handed to AI; the next capture starts a new one)")
                : t.isStale() ? L("（两小时没截取，下次开新盘）", " (idle for 2 hours; the next capture starts a new one)") : ""
            openItem.title = L("打开收集盘：\(Self.short(t.meta.title)) · \(t.meta.count) 段", "Open tray: \(Self.short(t.meta.title)) · \(t.meta.count) items") + startsNew
        } else {
            openItem.title = L("打开收集盘（空，下次截取开新盘）", "Open tray (empty; the next capture starts a new one)")
        }
        recentItem.submenu = recentTraysMenu()
    }

    func applicationWillTerminate(_ notification: Notification) {
        card.close(returnFocus: false)
        trayWindow.flush()
    }

    func capture(_ action: HotkeyAction) {
        switch action {
        case .copyText: grab()
        case .addToTray: grabToBasket()
        case .newTray: grabToNewTray()
        }
    }

    @objc func grabToNewTray() { captureToTray(newTray: true) }

    @objc func showPermissions() { permissionsWindow.show() }

    /// Like grab(), but the capture goes into the tray with its screenshot and source.
    @objc func grabToBasket() { captureToTray(newTray: false) }

    func captureToTray(newTray: Bool) {
        guard !busy else { return }
        busy = true
        dot.takeOff()
        card.close(returnFocus: false)
        if let front = NSWorkspace.shared.frontmostApplication, front != NSRunningApplication.current { appBeforeCapture = front }
        let path = NSTemporaryDirectory() + "tossover-\(UUID().uuidString).png"
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
        task.arguments = ["-i", "-x", path]
        // Watch where the drag starts, so the strip can sit next to the box afterwards.
        dragStart = nil
        dragMonitor = NSEvent.addGlobalMonitorForEvents(matching: .leftMouseDown) { [weak self] _ in
            if self?.dragStart == nil { self?.dragStart = NSEvent.mouseLocation }
        }
        task.terminationHandler = { [weak self] _ in
            DispatchQueue.main.async {
                guard let self else { return }
                self.busy = false
                if let m = self.dragMonitor { NSEvent.removeMonitor(m); self.dragMonitor = nil }
                let endPoint = NSEvent.mouseLocation   // where the drag ended
                guard let image = NSImage(contentsOfFile: path),
                      let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else { self.dot.land(received: false); return } // cancelled
                // The plane stays out until the card closes (card.onClose).
                self.lastBox = Self.boxedArea(start: self.dragStart, end: endPoint, pixels: NSSize(width: cg.width, height: cg.height))
                // Only once the capture really happened: the previous tray's line goes on the clipboard and stays.
                var copiedPrevious = false
                if newTray { copiedPrevious = self.copyPreviousTray(); self.forceNewTray = true }
                // The card comes up at once with what is known already (app and window title);
                // recognition runs in the background, then the URL / file path lookup.
                let win = SourceFinder.windowUnder(endPoint)
                var source = CaptureSource()
                source.app = win?.owner ?? ""; source.windowTitle = win?.title ?? ""
                guard let (t, n) = self.addToTray(text: CaptureCard.pendingText, image: URL(fileURLWithPath: path), source: source,
                                                  keepClipboard: copiedPrevious) else { self.dot.land(received: false); return }
                DispatchQueue.global(qos: .userInitiated).async {
                    let (text, stats) = Self.recognize(cg)
                    DispatchQueue.main.async {
                        t.modify(n) { $0.text = text; $0.imageFirst = stats.imageFirst }
                        self.card.textArrived(n, in: t)
                        self.trayWindow.reload()
                        DispatchQueue.main.async {   // after the text is on screen: this lookup can take a moment
                            if let win {
                                let d = SourceFinder.details(win, text: text)
                                t.modify(n) { $0.url = d.url; $0.jumpLink = d.jumpLink; $0.filePath = d.filePath }
                                self.trayWindow.reload()
                                if Permissions.shouldHint(app: win.owner, windowTitle: win.title, filePath: d.filePath ?? d.url,
                                                          trusted: Permissions.accessGranted, done: Permissions.hintDone) {
                                    self.card.showAccessHint(n, in: t)
                                }
                                // A local PDF: find the page in its text layer, off the main thread (pdfpage.swift).
                                if let pdf = SourceFinder.pdfPath(d) {
                                    PDFPageFinder.queue.async {
                                        guard let (page, label) = PDFPageFinder.locate(in: pdf, text: text) else { return }
                                        DispatchQueue.main.async {
                                            t.modify(n) { c in
                                                guard c.filePath == pdf || c.url.flatMap(PDFPageFinder.localPath(fromURL:)) == pdf else { return }
                                                c.pdfPage = page; c.pdfLabel = label
                                                if c.filePath == nil, let u = c.url { c.jumpLink = PDFPageFinder.pageLink(u, page: page) }
                                            }
                                            self.trayWindow.reload()
                                            self.updateClipboard()
                                        }
                                    }
                                }
                            }
                            self.updateClipboard()
                        }
                    }
                }
            }
        }
        do { try task.run() } catch { busy = false; dot.land(received: false) }
    }

    @discardableResult
    /// keepClipboard: the previous tray's hand-off line was just copied for a new tray; leave it there.
    func addToTray(text: String, image: URL, source: CaptureSource, keepClipboard: Bool = false) -> (Tray, Int)? {
        var c = Capture()
        c.app = source.app; c.windowTitle = source.windowTitle
        c.url = source.url; c.jumpLink = source.jumpLink; c.filePath = source.filePath
        c.text = text
        trayWindow.flush()
        // A new tray only when asked for, or after 2 hours without a capture. After a hand-off or an agent
        // fetching it, the tray goes on, and the items so far count as sent.
        let t: Tray
        let isNew: Bool
        if let current = tray, !forceNewTray, !handedOff, !current.isStale() {
            if current.wasSent { current.reopenAfterSend() }
            t = current; isNew = false
        } else { t = Tray(first: c); isNew = true }
        forceNewTray = false
        handedOff = false
        tray = t
        try? FileManager.default.moveItem(at: image, to: t.nextShot)
        c = t.add(c)
        trayWindow.tray = t
        if keepClipboard { clipboardHeld = true } else { updateClipboard(force: true) }
        card.show(c, in: t, isNewTray: isNew, previousCopied: keepClipboard, previousApp: appBeforeCapture, near: lastBox)
        lastBox = nil
        return (t, c.n)
    }

    /// The boxed area in screen points: from the drag's start and end when they agree with the image size,
    /// otherwise the image size laid out up-left of where the mouse was released (the usual drag direction).
    static func boxedArea(start: NSPoint?, end: NSPoint, pixels: NSSize) -> NSRect {
        let scale = (NSScreen.screens.first { $0.frame.contains(end) } ?? NSScreen.main)?.backingScaleFactor ?? 2
        let size = NSSize(width: pixels.width / scale, height: pixels.height / scale)
        if let s = start {
            let r = NSRect(x: min(s.x, end.x), y: min(s.y, end.y), width: abs(s.x - end.x), height: abs(s.y - end.y))
            if abs(r.width - size.width) < 12 && abs(r.height - size.height) < 12 { return r }
        }
        return NSRect(x: end.x - size.width, y: end.y, width: size.width, height: size.height)
    }

    @objc func grab() {
        guard !busy else { return }
        busy = true
        dot.takeOff()
        let path = NSTemporaryDirectory() + "tossover-\(UUID().uuidString).png"
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
        task.arguments = ["-i", "-x", path]   // interactive box select, no sound
        task.terminationHandler = { [weak self] _ in
            defer { try? FileManager.default.removeItem(atPath: path); DispatchQueue.main.async { self?.busy = false } }
            guard let image = NSImage(contentsOfFile: path),
                  let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else {   // cancelled
                DispatchQueue.main.async { self?.dot.land(received: false) }
                return
            }
            let text = Self.recognize(cg).text
            // The plane comes back once the text is on the clipboard.
            DispatchQueue.main.async { self?.finish(text); self?.dot.land(received: true) }
        }
        do { try task.run() } catch { busy = false; dot.land(received: false) }
    }

    static func recognize(_ image: CGImage) -> (text: String, stats: OCRStats) {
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
        return (Formatter.format(lines, aspect: CGFloat(image.width) / CGFloat(max(image.height, 1))), OCRStats(lines))
    }

    func finish(_ text: String) {
        if text.isEmpty { flash(L("没认出文字", "No text found")); NSSound.beep(); return }
        setClipboard(text)
        flash(L("已复制 \(text.count) 字", "Copied \(text.count) characters"))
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
