// Settings (⌘, from the menu, or 设置… on the floating dot): one window with three tabs.
//   General   — start at login, floating button, language
//   Trays     — what the clipboard gets, and old-tray cleanup with the consequence of each choice
//   Shortcuts — the shortcut rows (ShortcutsWindow.makeView)
import AppKit
import ServiceManagement

final class SettingsWindow: NSObject, NSWindowDelegate {
    var onLogin: (() -> Void)?           // toggles start-at-login
    var onDot: (() -> Void)?             // toggles the floating button
    var onLanguage: ((String) -> Void)?  // "auto" / "zh" / "en"
    var onFullText: ((Bool) -> Void)?
    var fullText: () -> Bool = { false }
    var currentTray: () -> URL? = { nil }
    var onCleanNow: (() -> Void)?

    let shortcuts: ShortcutsWindow
    private var panel: NSPanel?
    private var tabs: NSTabView!
    private var loginBox: NSButton!
    private var dotBox: NSButton!
    private var shotPop: NSPopUpButton!
    private var trayPop: NSPopUpButton!
    private var unsentPop: NSPopUpButton!
    private var shotNote: NSTextField!
    private var trayNote: NSTextField!
    private var unsentNote: NSTextField!
    private var preview: NSTextField!
    private var lastRun: NSTextField!

    enum Tab: Int { case general = 0, trays, shortcuts }

    init(shortcuts: ShortcutsWindow) {
        self.shortcuts = shortcuts
        super.init()
    }

    func show(_ tab: Tab? = nil) {
        if panel == nil { build() }
        if let tab { tabs.selectTabViewItem(at: tab.rawValue) }
        refresh()
        NSApp.activate(ignoringOtherApps: true)
        panel?.makeKeyAndOrderFront(nil)
    }

    /// After a language change: rebuild in the new language, keeping the window open if it was.
    func reset() {
        let open = panel?.isVisible ?? false
        let tab = tabs.map { Tab(rawValue: $0.indexOfTabViewItem($0.selectedTabViewItem!)) } ?? nil
        shortcuts.stop()
        panel?.close()
        panel = nil
        if open { show(tab) }
    }

    func windowWillClose(_ notification: Notification) { shortcuts.stop() }

    /// For visual checks: the window's content with the given tab selected.
    func snapshot(_ tab: Tab) -> NSBitmapImageRep? {
        if panel == nil { build() }
        tabs.selectTabViewItem(at: tab.rawValue)
        refresh()
        guard let v = panel?.contentView else { return nil }
        v.layoutSubtreeIfNeeded()
        guard let rep = v.bitmapImageRepForCachingDisplay(in: v.bounds) else { return nil }
        v.cacheDisplay(in: v.bounds, to: rep)
        return rep
    }

    // MARK: build

    private static let width: CGFloat = 520

    private func build() {
        let p = NSPanel(contentRect: NSRect(x: 0, y: 0, width: Self.width, height: 420),
                        styleMask: [.titled, .closable], backing: .buffered, defer: false)
        p.title = L("TossOver 设置", "TossOver Settings")
        p.isReleasedWhenClosed = false
        p.hidesOnDeactivate = false   // stays put while you switch to another app
        p.delegate = self

        tabs = NSTabView()
        for (title, view) in [(L("通用", "General"), generalView()),
                              (L("托盘", "Trays"), traysView()),
                              (L("快捷键", "Shortcuts"), shortcuts.makeView())] {
            let item = NSTabViewItem()
            item.label = title
            item.view = view
            tabs.addTabViewItem(item)
        }
        tabs.translatesAutoresizingMaskIntoConstraints = false
        let root = NSView()
        root.addSubview(tabs)
        NSLayoutConstraint.activate([
            tabs.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 12),
            tabs.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -12),
            tabs.topAnchor.constraint(equalTo: root.topAnchor, constant: 12),
            tabs.bottomAnchor.constraint(equalTo: root.bottomAnchor, constant: -12),
            root.widthAnchor.constraint(equalToConstant: Self.width),
        ])
        p.contentView = root
        let tallest = tabs.tabViewItems.map { $0.view?.fittingSize.height ?? 0 }.max() ?? 300
        p.setContentSize(NSSize(width: Self.width, height: tallest + 100))   // tab strip and margins
        p.center()
        panel = p
    }

    private func label(_ s: String, bold: Bool = false) -> NSTextField {
        let t = NSTextField(labelWithString: s)
        if bold { t.font = .boldSystemFont(ofSize: NSFont.systemFontSize) }
        return t
    }

    private func note(_ s: String = "") -> NSTextField {
        let t = NSTextField(wrappingLabelWithString: s)
        t.font = .systemFont(ofSize: 11)
        t.textColor = .secondaryLabelColor
        t.preferredMaxLayoutWidth = Self.width - 84
        return t
    }

    private func column(_ views: [NSView], spacing: CGFloat = 10) -> NSStackView {
        let s = NSStackView(views: views)
        s.orientation = .vertical
        s.alignment = .leading
        s.spacing = spacing
        s.edgeInsets = NSEdgeInsets(top: 16, left: 18, bottom: 16, right: 18)
        // Fixed width, so wrapped notes are measured at the width they are shown at.
        s.widthAnchor.constraint(equalToConstant: Self.width - 48).isActive = true
        return s
    }

    private func row(_ title: String, _ control: NSView) -> NSStackView {
        let l = label(title)
        l.widthAnchor.constraint(equalToConstant: 140).isActive = true
        let s = NSStackView(views: [l, control])
        s.orientation = .horizontal
        s.spacing = 8
        return s
    }

    private func generalView() -> NSView {
        loginBox = NSButton(checkboxWithTitle: L("开机自动启动", "Start at login"), target: self, action: #selector(toggleLogin))
        dotBox = NSButton(checkboxWithTitle: L("显示悬浮按钮", "Show the floating button"), target: self, action: #selector(toggleDot))
        let lang = NSPopUpButton()
        let choice = UserDefaults.standard.string(forKey: "language") ?? "auto"
        for (key, title) in [("auto", L("跟随系统", "Follow the system")), ("zh", "中文"), ("en", "English")] {
            lang.addItem(withTitle: title)
            lang.lastItem?.representedObject = key
            if key == choice { lang.select(lang.lastItem) }
        }
        lang.target = self
        lang.action = #selector(pickLanguage(_:))
        return column([loginBox,
                       dotBox,
                       note(L("悬浮按钮一直在屏幕边上，点它可以框选或打开当前托盘，拖动可以换位置。",
                              "The floating button stays at the edge of the screen: click it to capture or open the current tray, drag it to move it.")),
                       row(L("语言 / Language", "Language / 语言"), lang)])
    }

    private func traysView() -> NSView {
        let clip = NSPopUpButton()
        clip.addItems(withTitles: [L("交接那一行（托盘文件路径）", "The hand-off line (the tray's file path)"),
                                   L("整盘全文", "The whole tray as text")])
        clip.selectItem(at: fullText() ? 1 : 0)
        clip.target = self
        clip.action = #selector(pickClipboard(_:))

        shotPop = popup(CleanupSettings.shotChoices)
        trayPop = popup(CleanupSettings.trayChoices)
        unsentPop = NSPopUpButton()
        unsentPop.addItems(withTitles: [L("一样清理", "Clean them up too"), L("不清理", "Keep them")])
        for p in [shotPop!, trayPop!, unsentPop!] { p.target = self; p.action = #selector(cleanupChanged) }
        shotNote = note(); trayNote = note(); unsentNote = note(); preview = note(); lastRun = note()
        preview.textColor = .labelColor

        let openFolder = NSButton(title: L("打开托盘文件夹", "Open the trays folder"), target: self, action: #selector(openFolder))
        let cleanNow = NSButton(title: L("现在清理", "Clean up now"), target: self, action: #selector(cleanNow))
        let buttons = NSStackView(views: [openFolder, cleanNow])
        buttons.spacing = 8

        let sep = NSBox(); sep.boxType = .separator
        sep.widthAnchor.constraint(equalToConstant: Self.width - 80).isActive = true

        return column([
            row(L("剪贴板里放", "Clipboard gets"), clip),
            sep,
            label(L("旧托盘清理", "Old trays"), bold: true),
            note(L("托盘都在这台 Mac 上：~/TossOver/trays，一盘一个文件夹。清理只是移到废纸篓，清空废纸篓之前都能拖回来。正在用的这盘不会被清理。",
                   "Trays live on this Mac only, in ~/TossOver/trays, one folder each. Cleaning up only moves things to the Trash, where you can drag them back until it is emptied. The tray in use is never touched.")),
            row(L("截图", "Screenshots"), shotPop), shotNote,
            row(L("整盘（含文字）", "Whole tray (text too)"), trayPop), trayNote,
            row(L("还没交出去的盘", "Trays never handed off"), unsentPop), unsentNote,
            preview, lastRun, buttons,
        ], spacing: 8)
    }

    private func popup(_ choices: [Int?]) -> NSPopUpButton {
        let p = NSPopUpButton()
        for d in choices {
            p.addItem(withTitle: Cleanup.dayLabel(d))
            p.lastItem?.representedObject = d ?? 0
        }
        return p
    }

    private func days(_ p: NSPopUpButton) -> Int? {
        let v = p.selectedItem?.representedObject as? Int ?? 0
        return v > 0 ? v : nil
    }

    private func select(_ p: NSPopUpButton, _ d: Int?) {
        if let i = p.itemArray.firstIndex(where: { ($0.representedObject as? Int ?? 0) == (d ?? 0) }) { p.selectItem(at: i) }
    }

    // MARK: state

    func refresh() {
        guard panel != nil else { return }
        loginBox.state = SMAppService.mainApp.status == .enabled ? .on : .off
        dotBox.state = FloatingDot.isHidden ? .off : .on
        let s = CleanupSettings.current
        select(shotPop, s.shotDays)
        select(trayPop, s.trayDays)
        unsentPop.selectItem(at: s.includeUnsent ? 0 : 1)
        describe(s)
    }

    /// The consequence of each choice, in plain words, under the choice.
    private func describe(_ s: CleanupSettings) {
        if let d = s.shotDays {
            shotNote.stringValue = L("\(Cleanup.dayLabel(d))，截图移到废纸篓。文字还在，agent 还能搜到；图表、表格这类“以截图为准”的段落只剩识别出的文字。",
                                     "\(Cleanup.dayLabel(d)), screenshots go to the Trash. The text stays and agents can still search it; charts and tables marked “read the screenshot” keep only the recognized text.")
        } else {
            shotNote.stringValue = L("截图一直留着。按平时的用量，一年大约 1 GB。", "Screenshots are kept. At everyday use that is about 1 GB a year.")
        }
        if let d = s.trayDays {
            trayNote.stringValue = L("\(Cleanup.dayLabel(d))，整盘移到废纸篓：托盘窗口里看不到了，agent 也搜不到了。",
                                     "\(Cleanup.dayLabel(d)), the whole tray goes to the Trash: it is gone from the tray window, and agents can no longer search it.")
        } else {
            trayNote.stringValue = L("文字一直留着，agent 一直能搜到。", "The text is kept, and agents can always search it.")
        }
        unsentNote.stringValue = s.includeUnsent
            ? L("放了很久、一直没交出去的盘，也按上面的时间清理。", "Trays that sat without being handed off are cleaned up on the same schedule.")
            : L("没交出去的盘一直留着，直到你交出去或自己删掉。", "Trays never handed off stay until you hand them off or delete them yourself.")
        preview.stringValue = Cleanup.summary(Cleanup.plan(s, trays: TrayStore.list(), keep: currentTray()))
        if let r = UserDefaults.standard.string(forKey: "cleanup.lastResult") {
            lastRun.stringValue = L("上次清理：", "Last cleanup: ") + r
            lastRun.isHidden = false
        } else {
            lastRun.isHidden = true
        }
    }

    // MARK: actions

    @objc private func toggleLogin() { onLogin?(); refresh() }
    @objc private func toggleDot() { onDot?(); refresh() }
    @objc private func pickLanguage(_ sender: NSPopUpButton) {
        onLanguage?(sender.selectedItem?.representedObject as? String ?? "auto")
    }
    @objc private func pickClipboard(_ sender: NSPopUpButton) { onFullText?(sender.indexOfSelectedItem == 1) }

    @objc private func cleanupChanged() {
        var s = CleanupSettings(shotDays: days(shotPop), trayDays: days(trayPop), includeUnsent: unsentPop.indexOfSelectedItem == 0)
        s = s.fixed   // a tray never keeps its text for less time than its screenshots
        CleanupSettings.current = s
        refresh()
    }

    @objc private func openFolder() {
        try? FileManager.default.createDirectory(at: TrayStore.root, withIntermediateDirectories: true)
        NSWorkspace.shared.open(TrayStore.root)
    }

    @objc private func cleanNow() { onCleanNow?(); refresh() }
}
