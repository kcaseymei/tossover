// The floating dot: a small round button that stays above other windows on every Space.
// Click: a menu with the three capture modes, 当前托盘 / Current tray and Hide. Drag: move it; the position is kept.
// It moves a little: shrinks when pressed, tips up on hover, the plane flies off during a capture and
// lands again, and a capture that arrived gives a small bump.
// It never takes the keyboard, so the app you are reading stays in front.
import AppKit

final class FloatingDot: NSObject {
    static let size: CGFloat = 44          // the disc
    static let pad: CGFloat = 10           // room around it for the animations
    static var frameSize: CGFloat { size + 2 * pad }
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
            let f = frameSize
            let r = NSRect(origin: o, size: NSSize(width: f, height: f))
            if screens.contains(where: { $0.contains(r) }) { return o }
            // Partly off a screen (a display was unplugged or resized): pull it back onto the nearest one.
            if let v = screens.first(where: { $0.intersects(r) }) {
                return NSPoint(x: min(max(o.x, v.minX), v.maxX - f), y: min(max(o.y, v.minY), v.maxY - f))
            }
        }
        let v = NSScreen.main?.visibleFrame ?? screens.first ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        return NSPoint(x: v.maxX - frameSize - 2, y: v.midY + v.height * 0.1)
    }

    @objc private func screensChanged() {
        guard let p = panel, p.isVisible else { return }
        p.setFrameOrigin(Self.fit(p.frame.origin, screens: NSScreen.screens.map(\.visibleFrame)))
    }

    // MARK: view

    private var view: DotView?

    /// A capture started: the paper plane flies off.
    func takeOff() { view?.takeOff() }
    /// The capture ended: the plane comes back; when something was captured the dot also gives a small "got it" bump.
    func land(received: Bool) { view?.land(received: received) }

    private func build() {
        let f = Self.frameSize
        let p = NSPanel(contentRect: NSRect(x: 0, y: 0, width: f, height: f),
                        styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        p.level = .floating
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = false   // the disc layer draws its own shadow; a window shadow would box the padding
        p.hidesOnDeactivate = false
        p.isReleasedWhenClosed = false
        p.becomesKeyOnlyIfNeeded = true
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]

        let v = DotView(frame: NSRect(x: 0, y: 0, width: f, height: f), disc: Self.size)
        let hit = DotHitView(frame: NSRect(x: Self.pad, y: Self.pad, width: Self.size, height: Self.size))
        hit.dot = self
        hit.look = v
        hit.toolTip = L("TossOver：点一下选择框选方式，拖动可以挪位置", "TossOver: click to choose how to capture, drag to move")
        v.addSubview(hit)
        p.contentView = v
        panel = p
        view = v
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
    weak var look: DotView?
    private var downAt: NSPoint = .zero      // screen point of mouse-down
    private var originAt: NSPoint = .zero    // window origin at mouse-down
    private var dragged = false

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
    }
    override func mouseEntered(with event: NSEvent) { look?.hover(true) }
    override func mouseExited(with event: NSEvent) { look?.hover(false) }

    override func mouseDown(with event: NSEvent) {
        downAt = NSEvent.mouseLocation
        originAt = window?.frame.origin ?? .zero
        dragged = false
        look?.press(true)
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
        look?.press(false)
        if dragged {
            let fitted = FloatingDot.fit(w.frame.origin, screens: NSScreen.screens.map(\.visibleFrame))
            w.setFrameOrigin(fitted)
            dot?.save(fitted)
        } else {
            dot?.clicked(in: self)
        }
    }
}

/// The dot's look, in layers so parts can move: a dark disc with the white selection corners and the
/// orange paper plane of assets/icon.svg. Shape layers are vectors, so it stays crisp on Retina.
/// Every animation is skipped when "Reduce motion" is on, and nothing moves while the dot is left alone.
final class DotView: NSView {
    private let badge = CALayer()        // disc + corners + plane; scaled for press, hover and the bump
    private let disc = CAShapeLayer()
    private let plane = CALayer()
    private let ring = CAShapeLayer()    // the orange ring that spreads out when a capture arrives
    private var hovering = false
    private var pressed = false
    private var flying = false

    private static let orange = NSColor(srgbRed: 0xf0 / 255, green: 0x8a / 255, blue: 0x52 / 255, alpha: 1).cgColor
    private static let rim = NSColor(white: 1, alpha: 0.22).cgColor
    private var calm: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

    init(frame: NSRect, disc s: CGFloat) {
        super.init(frame: frame)
        wantsLayer = true
        let root = layer!
        let c = CGPoint(x: frame.width / 2, y: frame.height / 2)
        let box = CGRect(x: c.x - s / 2, y: c.y - s / 2, width: s, height: s)

        ring.frame = bounds
        ring.path = CGPath(ellipseIn: box.insetBy(dx: 0.5, dy: 0.5), transform: nil)
        ring.fillColor = nil
        ring.strokeColor = Self.orange
        ring.lineWidth = 2
        ring.opacity = 0
        root.addSublayer(ring)

        badge.frame = bounds
        root.addSublayer(badge)

        disc.frame = bounds
        disc.path = CGPath(ellipseIn: box.insetBy(dx: 0.5, dy: 0.5), transform: nil)
        disc.fillColor = NSColor(srgbRed: 0x1b / 255, green: 0x1a / 255, blue: 0x18 / 255, alpha: 1).cgColor
        disc.strokeColor = Self.rim
        disc.lineWidth = 1
        disc.shadowColor = NSColor.black.cgColor
        disc.shadowOpacity = 0.35
        disc.shadowRadius = 4
        disc.shadowOffset = CGSize(width: 0, height: -1.5)
        disc.shadowPath = disc.path
        badge.addSublayer(disc)

        // icon.svg units -> view points. Centered on the selection frame with a nudge toward the plane:
        // the frame is what the eye reads. The plane tip, 557 units out, reaches 42% of the disc size.
        let k = s * 0.42 / 557
        func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: c.x + (x - 475) * k, y: c.y - (y - 535) * k) }

        let corners = CAShapeLayer()
        let cp = CGMutablePath()
        for pts in [[(345, 330), (215, 330), (215, 460)], [(345, 810), (215, 810), (215, 680)], [(565, 810), (695, 810), (695, 680)]] {
            cp.move(to: pt(CGFloat(pts[0].0), CGFloat(pts[0].1)))
            for q in pts.dropFirst() { cp.addLine(to: pt(CGFloat(q.0), CGFloat(q.1))) }
        }
        corners.frame = bounds
        corners.path = cp
        corners.fillColor = nil
        corners.strokeColor = NSColor.white.cgColor
        corners.lineWidth = 52 * k
        corners.lineCap = .round
        corners.lineJoin = .round
        badge.addSublayer(corners)

        // The plane gets its own layer, anchored at its middle, so it can tilt and fly.
        let tri: [[(CGFloat, CGFloat)]] = [[(21.5, 2.5), (2.8, 9.6), (9.8, 12.7)], [(21.5, 2.5), (9.8, 12.7), (12.9, 19.7)]]
        let all = tri.flatMap { $0 }.map { pt(395 + $0.0 * 21, 120 + $0.1 * 21) }
        let pb = CGRect(x: all.map(\.x).min()!, y: all.map(\.y).min()!, width: 0, height: 0)
            .union(CGRect(x: all.map(\.x).max()!, y: all.map(\.y).max()!, width: 0, height: 0))
        plane.frame = pb
        for (n, t) in tri.enumerated() {
            let half = CAShapeLayer()
            let hp = CGMutablePath()
            for (i, q) in t.enumerated() {
                let p = pt(395 + q.0 * 21, 120 + q.1 * 21)
                let local = CGPoint(x: p.x - pb.minX, y: p.y - pb.minY)
                i == 0 ? hp.move(to: local) : hp.addLine(to: local)
            }
            hp.closeSubpath()
            half.path = hp
            half.fillColor = n == 0 ? Self.orange : NSColor(srgbRed: 0xc9 / 255, green: 0x66 / 255, blue: 0x2f / 255, alpha: 1).cgColor
            plane.addSublayer(half)
        }
        badge.addSublayer(plane)
        // Scale and tilt around the middle of the disc / the plane.
        for l in [badge, ring] { l.anchorPoint = CGPoint(x: 0.5, y: 0.5); l.position = c }
        for l in [badge, ring] { l.bounds = CGRect(origin: .zero, size: frame.size) }
    }
    required init?(coder: NSCoder) { fatalError() }

    // MARK: A — press: shrink under the finger, spring back on release.
    func press(_ down: Bool) {
        pressed = down
        if down { scale(to: 0.9, duration: 0.08) } else { spring(to: restScale) }
    }

    // MARK: C — hover: a little bigger, the plane tips up, the rim turns orange.
    func hover(_ on: Bool) {
        hovering = on
        if !pressed { scale(to: restScale, duration: 0.15) }
        if !flying { set(plane, "transform.rotation.z", on ? 0.17 : 0, duration: 0.15) }
        set(disc, "strokeColor", on ? Self.orange : Self.rim, duration: 0.15)
    }
    private var restScale: CGFloat { hovering ? 1.08 : 1 }

    // MARK: B — take off and land.
    func takeOff() {
        guard !flying else { return }
        flying = true
        guard !calm else { return }
        let fly = CABasicAnimation(keyPath: "transform")
        fly.toValue = CATransform3DTranslate(CATransform3DMakeRotation(0.17, 0, 0, 1), 16, 4, 0)
        let fade = CABasicAnimation(keyPath: "opacity")
        fade.toValue = 0
        let g = CAAnimationGroup()
        g.animations = [fly, fade]
        g.duration = 0.32
        g.timingFunction = CAMediaTimingFunction(name: .easeIn)
        CATransaction.begin(); CATransaction.setDisableActions(true)
        plane.opacity = 0
        plane.transform = fly.toValue as! CATransform3D
        CATransaction.commit()
        plane.add(g, forKey: "fly")
    }

    func land(received: Bool) {
        let was = flying
        flying = false
        CATransaction.begin(); CATransaction.setDisableActions(true)
        plane.opacity = 1
        plane.transform = CATransform3DMakeRotation(hovering ? 0.17 : 0, 0, 0, 1)
        CATransaction.commit()
        guard !calm else { return }
        if was {
            // Comes back in from the lower left.
            let come = CABasicAnimation(keyPath: "transform")
            come.fromValue = CATransform3DMakeTranslation(-14, -10, 0)
            let fade = CABasicAnimation(keyPath: "opacity")
            fade.fromValue = 0
            let g = CAAnimationGroup()
            g.animations = [come, fade]
            g.duration = 0.35
            g.timingFunction = CAMediaTimingFunction(name: .easeOut)
            plane.add(g, forKey: "fly")
        }
        if received { bump() }
    }

    // MARK: D — got it: a soft bump and an orange ring spreading out.
    private func bump() {
        let b = CAKeyframeAnimation(keyPath: "transform.scale")
        b.values = [1, 1.12, 0.96, 1].map { $0 * restScale }
        b.keyTimes = [0, 0.35, 0.7, 1]
        b.duration = 0.45
        b.beginTime = CACurrentMediaTime() + 0.15   // just after the plane is back
        b.fillMode = .backwards
        badge.add(b, forKey: "bump")

        let grow = CABasicAnimation(keyPath: "transform.scale")
        grow.fromValue = 1
        grow.toValue = 1.32
        let fade = CABasicAnimation(keyPath: "opacity")
        fade.fromValue = 0.9
        fade.toValue = 0
        let g = CAAnimationGroup()
        g.animations = [grow, fade]
        g.duration = 0.55
        g.beginTime = CACurrentMediaTime() + 0.15
        g.timingFunction = CAMediaTimingFunction(name: .easeOut)
        ring.add(g, forKey: "ring")
    }

    // MARK: helpers
    private func scale(to v: CGFloat, duration: CFTimeInterval) {
        guard !calm else { setNow(badge, v); return }
        set(badge, "transform.scale", v, duration: duration)
    }

    private func spring(to v: CGFloat) {
        guard !calm else { setNow(badge, v); return }
        let a = CASpringAnimation(keyPath: "transform.scale")
        a.fromValue = badge.presentation()?.value(forKeyPath: "transform.scale") ?? 0.9
        a.toValue = v
        a.damping = 9
        a.stiffness = 320
        a.mass = 0.6
        a.duration = a.settlingDuration
        setNow(badge, v)
        badge.add(a, forKey: "scale")
    }

    private func setNow(_ l: CALayer, _ s: CGFloat) {
        CATransaction.begin(); CATransaction.setDisableActions(true)
        l.setValue(s, forKeyPath: "transform.scale")
        CATransaction.commit()
    }

    private func set(_ l: CALayer, _ key: String, _ value: Any, duration: CFTimeInterval) {
        CATransaction.begin()
        CATransaction.setAnimationDuration(calm ? 0 : duration)
        CATransaction.setAnimationTimingFunction(CAMediaTimingFunction(name: .easeOut))
        let a = CABasicAnimation(keyPath: key)
        a.fromValue = l.presentation()?.value(forKeyPath: key)
        a.toValue = value
        a.duration = calm ? 0 : duration
        a.timingFunction = CAMediaTimingFunction(name: .easeOut)
        CATransaction.setDisableActions(true)
        l.setValue(value, forKeyPath: key)
        l.add(a, forKey: key)
        CATransaction.commit()
    }
}
