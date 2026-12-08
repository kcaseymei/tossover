// The floating dot: a small round button that stays above other windows on every Space.
// Click: a menu with 框选 / Capture and 当前托盘 / Current tray. Drag: move it; the position is kept.
// It never takes the keyboard, so the app you are reading stays in front.
import AppKit

final class FloatingDot: NSObject {
    static let size: CGFloat = 34
    var onCapture: ((HotkeyAction) -> Void)?
    var onOpenTray: (() -> Void)?
    var onHide: (() -> Void)?

    private var panel: NSPanel?

    static var isHidden: Bool {
        get { UserDefaults.standard.bool(forKey: "dot.hidden") }
        set { UserDefaults.standard.set(newValue, forKey: "dot.hidden") }
    }

    override init() {
        super.init()
        NotificationCenter.default.addObserver(self, selector: #selector(screensChanged),
                                               name: NSApplication.didChangeScreenParametersNotification, object: nil)
    }

    func update() { Self.isHidden ? hide() : show() }

    func show() {
        if panel == nil { build() }
        panel?.setFrameOrigin(Self.fit(savedOrigin, screens: NSScreen.screens.map(\.visibleFrame)))
        panel?.orderFrontRegardless()
    }

    func hide() { panel?.orderOut(nil) }

    /// After a language change the menu strings change; nothing to rebuild beyond that.
    func reset() { }

    // MARK: position

    private var savedOrigin: NSPoint? {
        let d = UserDefaults.standard
        guard d.object(forKey: "dot.x") != nil else { return nil }
        return NSPoint(x: d.double(forKey: "dot.x"), y: d.double(forKey: "dot.y"))
    }

    fileprivate func save(_ origin: NSPoint) {
        UserDefaults.standard.set(Double(origin.x), forKey: "dot.x")
        UserDefaults.standard.set(Double(origin.y), forKey: "dot.y")
    }

    /// The saved spot when it is still on a screen; otherwise the right edge of the main screen, a little above the middle.
    static func fit(_ origin: NSPoint?, screens: [NSRect]) -> NSPoint {
        if let o = origin {
            let r = NSRect(origin: o, size: NSSize(width: size, height: size))
            if screens.contains(where: { $0.contains(r) }) { return o }
            // Partly off a screen (a display was unplugged or resized): pull it back onto the nearest one.
            if let v = screens.first(where: { $0.intersects(r) }) {
                return NSPoint(x: min(max(o.x, v.minX), v.maxX - size), y: min(max(o.y, v.minY), v.maxY - size))
            }
        }
        let v = NSScreen.main?.visibleFrame ?? screens.first ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        return NSPoint(x: v.maxX - size - 12, y: v.midY + v.height * 0.1)
    }

    @objc private func screensChanged() {
        guard let p = panel, p.isVisible else { return }
        p.setFrameOrigin(Self.fit(p.frame.origin, screens: NSScreen.screens.map(\.visibleFrame)))
    }

    // MARK: view

    /// The app icon (assets/icon.svg) redrawn on a round dark disc.
    static func badge(size s: CGFloat) -> NSImage {
        NSImage(size: NSSize(width: s, height: s), flipped: true) { r in
            let disc = NSBezierPath(ovalIn: r.insetBy(dx: 0.5, dy: 0.5))
            NSColor(srgbRed: 0x1b / 255, green: 0x1a / 255, blue: 0x18 / 255, alpha: 1).setFill()
            disc.fill()
            NSColor(white: 1, alpha: 0.22).setStroke()
            disc.lineWidth = 1
            disc.stroke()
            // icon.svg content spans about x 215…846, y 120…810 of 1024: fit it in 64% of the disc.
            let k = s * 0.64 / 690
            let t = NSAffineTransform()
            t.translateX(by: s / 2, yBy: s / 2)
            t.scale(by: k)
            t.translateX(by: -530, yBy: -465)
            t.concat()
            let corners = NSBezierPath()
            for pts in [[(345, 330), (215, 330), (215, 460)], [(345, 810), (215, 810), (215, 680)], [(565, 810), (695, 810), (695, 680)]] {
                corners.move(to: NSPoint(x: pts[0].0, y: pts[0].1))
                for q in pts.dropFirst() { corners.line(to: NSPoint(x: q.0, y: q.1)) }
            }
            corners.lineWidth = 52
            corners.lineCapStyle = .round
            corners.lineJoinStyle = .round
            NSColor.white.setStroke()
            corners.stroke()
            func plane(_ pts: [(CGFloat, CGFloat)], _ hex: (CGFloat, CGFloat, CGFloat)) {
                let path = NSBezierPath()
                for (i, q) in pts.enumerated() {
                    let pt = NSPoint(x: 395 + q.0 * 21, y: 120 + q.1 * 21)
                    i == 0 ? path.move(to: pt) : path.line(to: pt)
                }
                path.close()
                NSColor(srgbRed: hex.0 / 255, green: hex.1 / 255, blue: hex.2 / 255, alpha: 1).setFill()
                path.fill()
            }
            plane([(21.5, 2.5), (2.8, 9.6), (9.8, 12.7)], (0xf0, 0x8a, 0x52))
            plane([(21.5, 2.5), (9.8, 12.7), (12.9, 19.7)], (0xc9, 0x66, 0x2f))
            return true
        }
    }

    private func build() {
        let s = Self.size
        let p = NSPanel(contentRect: NSRect(x: 0, y: 0, width: s, height: s),
                        styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        p.level = .floating
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = true
        p.hidesOnDeactivate = false
        p.isReleasedWhenClosed = false
        p.becomesKeyOnlyIfNeeded = true
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]

        // The colored app-icon look: dark disc, white selection corners, orange paper plane.
        // Drawn as vectors, so it stays crisp on Retina; a faint rim keeps it visible on dark pages.
        let bg = NSImageView(frame: NSRect(x: 0, y: 0, width: s, height: s))
        bg.image = Self.badge(size: s)

        let hit = DotHitView(frame: bg.bounds)
        hit.dot = self
        hit.toolTip = L("TossOver：点一下选择框选方式，拖动可以挪位置", "TossOver: click to choose how to capture, drag to move")
        bg.addSubview(hit)
        p.contentView = bg
        panel = p
    }

    fileprivate func clicked(in view: NSView) {
        let menu = NSMenu()
        func add(_ title: String, _ action: Selector) {
            let item = menu.addItem(withTitle: title, action: action, keyEquivalent: "")
            item.target = self
        }
        // The three capture modes, Hand to AI first. A mode with no shortcut shows its label alone.
        for (action, title) in [(HotkeyAction.addToTray, L("框选交给 AI", "Capture for AI")),
                                (.copyText, L("框选复制文字", "Capture and copy text")),
                                (.newTray, L("框选放进新的一盘", "Capture into a new tray"))] {
            let key = Hotkeys.shared.display(action)
            let item = menu.addItem(withTitle: key.isEmpty ? title : title + "  " + key, action: #selector(capture(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = action.rawValue
        }
        add(L("当前托盘", "Current tray"), #selector(openTray))
        menu.addItem(.separator())
        add(L("隐藏悬浮按钮", "Hide floating button"), #selector(hideDot))
        // Open beside the dot, on the side facing the middle of the screen, so the dot never covers it.
        let frame = view.window?.frame ?? .zero
        let screen = view.window?.screen?.visibleFrame ?? NSScreen.main?.visibleFrame ?? .zero
        let x = frame.midX > screen.midX ? -menu.size.width - 6 : view.bounds.width + 6
        menu.popUp(positioning: nil, at: NSPoint(x: x, y: view.bounds.height), in: view)
    }

    // Run after the menu has closed, so screencapture starts with the screen clear.
    @objc private func capture(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? Int, let action = HotkeyAction(rawValue: raw) else { return }
        DispatchQueue.main.async { self.onCapture?(action) }
    }
    @objc private func openTray() { DispatchQueue.main.async { self.onOpenTray?() } }
    @objc private func hideDot() { DispatchQueue.main.async { self.onHide?() } }
}

/// Tells a click from a drag: a move of a few points or less is a click.
private final class DotHitView: NSView {
    weak var dot: FloatingDot?
    private var downAt: NSPoint = .zero      // screen point of mouse-down
    private var originAt: NSPoint = .zero    // window origin at mouse-down
    private var dragged = false

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseDown(with event: NSEvent) {
        downAt = NSEvent.mouseLocation
        originAt = window?.frame.origin ?? .zero
        dragged = false
    }

    override func mouseDragged(with event: NSEvent) {
        let now = NSEvent.mouseLocation
        let dx = now.x - downAt.x, dy = now.y - downAt.y
        if !dragged && hypot(dx, dy) < 4 { return }
        dragged = true
        window?.setFrameOrigin(NSPoint(x: originAt.x + dx, y: originAt.y + dy))
    }

    override func mouseUp(with event: NSEvent) {
        guard let w = window else { return }
        if dragged {
            let fitted = FloatingDot.fit(w.frame.origin, screens: NSScreen.screens.map(\.visibleFrame))
            w.setFrameOrigin(fitted)
            dot?.save(fitted)
        } else {
            dot?.clicked(in: self)
        }
    }
}
