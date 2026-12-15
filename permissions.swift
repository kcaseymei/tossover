// Permissions (Casey, 2026-12-15): a checklist on first launch, our own words before macOS's
// "control this computer" dialog, and a one-time hint on the card the first time a PDF capture
// has no file line because Accessibility is off.
import AppKit
import ApplicationServices

enum Permissions {
    static var screenGranted: Bool { CGPreflightScreenCaptureAccess() }
    static var accessGranted: Bool { AXIsProcessTrusted() }

    /// The checklist has been shown once (first launch).
    static var checklistShown: Bool {
        get { UserDefaults.standard.bool(forKey: "permissionsChecklistShown") }
        set { UserDefaults.standard.set(newValue, forKey: "permissionsChecklistShown") }
    }
    /// The card's Accessibility hint was shown once and answered or closed.
    static var hintDone: Bool {
        get { UserDefaults.standard.bool(forKey: "accessHintDone") }
        set { UserDefaults.standard.set(newValue, forKey: "accessHintDone") }
    }

    static let documentApps: Set<String> = ["Preview", "Microsoft Word", "Pages", "Adobe Acrobat", "Adobe Acrobat Reader", "Acrobat Reader"]

    /// The card hint: a document window, no file path found, Accessibility off, not shown before.
    static func shouldHint(app: String, windowTitle: String, filePath: String?, trusted: Bool, done: Bool) -> Bool {
        guard !done, !trusted, filePath == nil else { return false }
        let t = windowTitle.lowercased()
        return documentApps.contains(app) || [".pdf", ".doc", ".docx", ".pages"].contains { t.hasSuffix($0) }
    }

    static var accessExplanation: String {
        L("TossOver 只用这个权限做一件事：看你在预览、Word 里打开的是哪个文件，好在托盘里写上文件名和页码。它不会替你点鼠标或打字，内容也不会离开这台电脑。\n\n下一步 macOS 会弹窗，写的是“控制这台电脑”，这是系统对这个权限的统一说法。在系统设置里打开 TossOver 就好。",
          "TossOver uses this permission for one thing: to see which file is open in Preview or Word, so the tray can show the file name and page. It never clicks or types for you, and nothing leaves this Mac.\n\nNext, macOS shows a dialog that says \"control this computer\": that is how macOS names this permission for every app. Turn TossOver on in System Settings.")
    }

    /// Our explanation first; only "Continue" opens macOS's own prompt.
    static func askAccess() {
        if accessGranted { return }
        let a = NSAlert()
        a.messageText = L("开启辅助功能", "Turn on Accessibility")
        a.informativeText = accessExplanation
        a.addButton(withTitle: L("继续", "Continue"))
        a.addButton(withTitle: L("取消", "Cancel"))
        NSApp.activate(ignoringOtherApps: true)
        guard a.runModal() == .alertFirstButtonReturn else { return }
        let opts = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(opts)
    }

    static func askScreen() {
        if !CGRequestScreenCaptureAccess(),
           let u = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") {
            NSWorkspace.shared.open(u)
        }
    }
}

/// The checklist window: one row per permission, what it is for, and its state.
final class PermissionsWindow: NSObject, NSWindowDelegate {
    private var panel: NSPanel?
    private var timer: Timer?
    private var screenState: NSTextField!
    private var screenButton: NSButton!
    private var accessState: NSTextField!
    private var accessButton: NSButton!
    private static let width: CGFloat = 480

    func show() {
        if panel == nil { build() }
        Permissions.checklistShown = true
        refresh()
        NSApp.activate(ignoringOtherApps: true)
        panel?.center()
        panel?.makeKeyAndOrderFront(nil)
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in self?.refresh() }
    }

    func reset() { panel?.close(); panel = nil }

    func windowWillClose(_ notification: Notification) { timer?.invalidate(); timer = nil }

    /// For visual checks: the window's content, with the given states.
    func snapshot(screen: Bool, access: Bool) -> NSBitmapImageRep? {
        if panel == nil { build() }
        refresh(screen: screen, access: access)
        guard let v = panel?.contentView else { return nil }
        v.layoutSubtreeIfNeeded()
        // Ordered in off screen without taking the keyboard, so the controls draw too.
        if let p = panel, !p.isVisible { p.setFrameOrigin(NSPoint(x: -10000, y: -10000)); p.orderFrontRegardless() }
        v.display()
        guard let rep = v.bitmapImageRepForCachingDisplay(in: v.bounds) else { return nil }
        v.cacheDisplay(in: v.bounds, to: rep)
        // The window's background is not part of the content view: put it under.
        guard let out = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: rep.pixelsWide, pixelsHigh: rep.pixelsHigh,
                                         bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                         colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0),
              let ctx = NSGraphicsContext(bitmapImageRep: out) else { return rep }
        let dark = v.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        let full = NSRect(x: 0, y: 0, width: rep.pixelsWide, height: rep.pixelsHigh)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = ctx
        (dark ? NSColor(white: 0.17, alpha: 1) : NSColor(white: 0.93, alpha: 1)).setFill()
        full.fill()
        rep.draw(in: full, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: false, hints: nil)
        NSGraphicsContext.restoreGraphicsState()
        out.size = rep.size
        return out
    }

    private func refresh(screen: Bool = Permissions.screenGranted, access: Bool = Permissions.accessGranted) {
        guard panel != nil else { return }
        set(screenState, screenButton, on: screen, offText: L("还没开启：TossOver 需要它才能截图", "Not on yet: TossOver needs it to capture"), offColor: .systemOrange)
        set(accessState, accessButton, on: access, offText: L("没开启（可以以后再开）", "Off (you can turn it on later)"))
    }

    private func set(_ state: NSTextField, _ button: NSButton, on: Bool, offText: String, offColor: NSColor = .secondaryLabelColor) {
        state.stringValue = on ? L("✓ 已开启", "✓ On") : offText
        state.textColor = on ? .systemGreen : offColor
        button.isHidden = on
    }

    @objc private func openScreen() { Permissions.askScreen() }
    @objc private func openAccess() { Permissions.askAccess() }
    @objc private func close() { panel?.close() }

    private func label(_ s: String, size: CGFloat = 12, weight: NSFont.Weight = .regular, color: NSColor = .labelColor) -> NSTextField {
        let f = NSTextField(wrappingLabelWithString: s)
        f.font = .systemFont(ofSize: size, weight: weight)
        f.textColor = color
        f.preferredMaxLayoutWidth = Self.width - 40 - 96
        return f
    }

    private func row(title: String, tag: String, detail: String, state: NSTextField?, button: NSButton?) -> NSView {
        let head = NSStackView(views: [label(title, size: 14, weight: .semibold), label(tag, size: 11, color: .secondaryLabelColor)])
        head.orientation = .horizontal
        head.spacing = 6
        var lines: [NSView] = [head, label(detail, size: 11, color: .secondaryLabelColor)]
        if let state { lines.append(state) }
        let text = NSStackView(views: lines)
        text.orientation = .vertical
        text.alignment = .leading
        text.spacing = 3
        let r = NSStackView(views: [text, NSView()] + (button.map { [$0] } ?? []))
        r.orientation = .horizontal
        r.alignment = .top
        r.widthAnchor.constraint(equalToConstant: Self.width - 40).isActive = true
        return r
    }

    private func build() {
        let p = NSPanel(contentRect: NSRect(x: 0, y: 0, width: Self.width, height: 400),
                        styleMask: [.titled, .closable], backing: .buffered, defer: false)
        p.title = L("TossOver 用到的权限", "Permissions TossOver uses")
        p.isReleasedWhenClosed = false
        p.hidesOnDeactivate = false
        p.delegate = self

        screenState = label("", size: 11)
        accessState = label("", size: 11)
        screenButton = NSButton(title: L("开启", "Turn on"), target: self, action: #selector(openScreen))
        screenButton.bezelStyle = .rounded
        screenButton.bezelColor = .controlAccentColor
        accessButton = NSButton(title: L("开启…", "Turn on…"), target: self, action: #selector(openAccess))
        accessButton.bezelStyle = .rounded

        let intro = label(L("每种权限只用来做一件事。文字在这台 Mac 上识别，内容只存在你的 TossOver 文件夹里，不会上传。",
                            "Each permission is used for one thing. Text is recognized on this Mac and stays in your TossOver folder; nothing is uploaded."),
                          color: .secondaryLabelColor)
        intro.preferredMaxLayoutWidth = Self.width - 40
        let rows: [NSView] = [
            row(title: L("屏幕录制", "Screen Recording"), tag: L("必须", "required"),
                detail: L("截取你框选的那块屏幕，只在你按快捷键时截。开启后要重新打开 TossOver。",
                          "Captures the area you box, only when you press the shortcut. Restart TossOver after turning it on."),
                state: screenState, button: screenButton),
            row(title: L("辅助功能", "Accessibility"), tag: L("可选", "optional"),
                detail: L("看你在预览、Word 里打开的是哪个文件，好在托盘里写上文件名和页码。不会替你点鼠标或打字。",
                          "Sees which file is open in Preview or Word, so the tray shows the file name and page. It never clicks or types for you."),
                state: accessState, button: accessButton),
            row(title: L("自动化", "Automation"), tag: L("用到时系统会问", "asked when needed"),
                detail: L("读取浏览器当前网页的网址。第一次在某个浏览器里截图时，macOS 会问一次。",
                          "Reads the page URL from your browser. macOS asks once, the first time you capture in each browser."),
                state: nil, button: nil),
        ]
        let foot = label(L("以后可以在菜单“权限…”里再打开这里。", "You can open this again from the menu: Permissions…"), size: 11, color: .tertiaryLabelColor)
        let ok = NSButton(title: L("好了", "Done"), target: self, action: #selector(close))
        ok.bezelStyle = .rounded
        ok.keyEquivalent = "\r"
        let bottom = NSStackView(views: [foot, NSView(), ok])
        bottom.orientation = .horizontal
        bottom.widthAnchor.constraint(equalToConstant: Self.width - 40).isActive = true

        var views: [NSView] = [intro]
        for r in rows { views.append(divider()); views.append(r) }
        views.append(divider())
        views.append(bottom)
        let stack = NSStackView(views: views)
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 12
        stack.edgeInsets = NSEdgeInsets(top: 18, left: 20, bottom: 16, right: 20)
        stack.translatesAutoresizingMaskIntoConstraints = false
        let content = NSView()
        content.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            stack.topAnchor.constraint(equalTo: content.topAnchor),
            stack.bottomAnchor.constraint(equalTo: content.bottomAnchor),
        ])
        p.contentView = content
        content.layoutSubtreeIfNeeded()
        p.setContentSize(stack.fittingSize)
        panel = p
    }

    private func divider() -> NSView {
        let b = NSBox()
        b.boxType = .separator
        b.widthAnchor.constraint(equalToConstant: Self.width - 40).isActive = true
        return b
    }
}
