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
    var onSettings: (() -> Void)?
    var onPhone: (() -> Void)?   // builds with PHONE only (build.sh)
    var onHandOff: (() -> Void)?
    var onCopyForChat: (() -> Void)?   // 复制给网页版 AI: text + screenshots for ChatGPT / Claude in a browser
    var recentTrays: (() -> NSMenu)?   // 最近的盘, built by the app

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

    /// Extra room around the window while the plane is out, so it can fly well clear of the dot.
    static let flightRoom: CGFloat = 70
    private var grown = false
    private var flights = 0

    /// A capture started: the paper plane flies off. It stays away until the capture is handed off.
    func takeOff() {
        guard let v = view, !v.isFlying else { return }
        grow(true)
        v.takeOff()
        shrinkLater(after: 1.0)   // the plane is gone by then; don't keep a big window around while the card is up
    }

    /// The plane comes back: the text is ready to paste (received), or the capture was cancelled.
    func land(received: Bool) {
        guard let v = view, v.isFlying else { return }
        grow(true)
        v.land(received: received)
        shrinkLater(after: 1.3)
    }

    private func grow(_ on: Bool) {
        flights += 1
        guard on != grown, let p = panel, p.isVisible || !on else { return }
        grown = on
        let d = on ? -Self.flightRoom : Self.flightRoom
        p.setFrame(p.frame.insetBy(dx: d, dy: d), display: true)
    }

    private func shrinkLater(after s: TimeInterval) {
        let flight = flights
        DispatchQueue.main.asyncAfter(deadline: .now() + s) { [weak self] in
            guard let self, self.flights == flight else { return }
            self.grow(false)
        }
    }

    /// The window's resting origin (without the flight room), for saving after a drag.
    fileprivate func restingOrigin(_ o: NSPoint) -> NSPoint { grown ? NSPoint(x: o.x + Self.flightRoom, y: o.y + Self.flightRoom) : o }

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
        hit.autoresizingMask = [.minXMargin, .maxXMargin, .minYMargin, .maxYMargin]   // stays centered when the window grows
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
        // The three capture modes, the tray first. A mode with no shortcut shows its label alone.
        for (action, title) in [(HotkeyAction.addToTray, L("框选放进这一盘", "Capture into this tray")),
                                (.copyText, L("框选复制文字", "Capture and copy text")),
                                (.newTray, L("新开一盘并框选", "New tray and capture"))] {
            let key = Hotkeys.shared.display(action)
            let item = menu.addItem(withTitle: key.isEmpty ? title : title + "  " + key, action: #selector(capture(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = action.rawValue
        }
        menu.addItem(.separator())
        add(L("交给 AI（复制这一盘）", "Hand to AI (copy this tray)"), #selector(handOff))
        add(L("复制给网页版 AI（文字和截图）", "Copy for web chat (text and screenshots)"), #selector(copyForChat))
        add(L("当前托盘", "Current tray"), #selector(openTray))
        if let recent = recentTrays?() {
            let item = menu.addItem(withTitle: L("最近的盘", "Recent trays"), action: nil, keyEquivalent: "")
            item.submenu = recent
        }
        #if PHONE
        add(L("连接手机 AI…", "Connect phone AI…"), #selector(openPhone))
        #endif
        add(L("设置…", "Settings…"), #selector(openSettings))
        menu.addItem(.separator())
        add(L("隐藏悬浮按钮", "Hide floating button"), #selector(hideDot))
        // Open beside the dot, on the side facing the middle of the screen, so the dot never covers it.
        let frame = view.window?.frame ?? .zero
        let screen = view.window?.screen?.visibleFrame ?? NSScreen.main?.visibleFrame ?? .zero
        let x = frame.midX > screen.midX ? -menu.size.width - 6 : view.bounds.width + 6
        // The point is the menu's top-left. Hanging down from the dot's top, a dot near the bottom of
        // the screen would cut the menu off (it turns the last items into a scroll arrow): lift it so it fits.
        let lowest = screen.minY + menu.size.height + 4 - frame.minY   // top that keeps the bottom on screen
        let y = max(view.bounds.height, lowest)
        menu.popUp(positioning: nil, at: NSPoint(x: x, y: y), in: view)
    }

    // Run after the menu has closed, so screencapture starts with the screen clear.
    @objc private func capture(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? Int, let action = HotkeyAction(rawValue: raw) else { return }
        DispatchQueue.main.async { self.onCapture?(action) }
    }
    @objc private func handOff() { DispatchQueue.main.async { self.onHandOff?() } }
    @objc private func copyForChat() { DispatchQueue.main.async { self.onCopyForChat?() } }
    @objc private func openTray() { DispatchQueue.main.async { self.onOpenTray?() } }
    @objc private func openSettings() { DispatchQueue.main.async { self.onSettings?() } }
    @objc private func openPhone() { DispatchQueue.main.async { self.onPhone?() } }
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
            let fitted = FloatingDot.fit(dot?.restingOrigin(w.frame.origin) ?? w.frame.origin, screens: NSScreen.screens.map(\.visibleFrame))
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
    private let stage = CALayer()        // everything, kept at the middle of the view
    private let trail = CAShapeLayer()   // dashed orange line the plane leaves behind on takeoff
    private var planeHome = CGPoint.zero
    private var out = CGPoint(x: 78, y: 58)   // where the plane flies to, from its resting spot
    private let badge = CALayer()        // disc + corners + plane; scaled for press, hover and the bump
    private let disc = CAShapeLayer()
    private let plane = CALayer()
    private let ring = CAShapeLayer()    // the orange ring that spreads out when a capture arrives
    private var hovering = false
    private var pressed = false
    private var flying = false
    var isFlying: Bool { flying }

    private static let orange = NSColor(srgbRed: 0xf0 / 255, green: 0x8a / 255, blue: 0x52 / 255, alpha: 1).cgColor
    private static let rim = NSColor(white: 1, alpha: 0.22).cgColor
    private var calm: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

    init(frame: NSRect, disc s: CGFloat) {
        super.init(frame: frame)
        wantsLayer = true
        let root = stage
        stage.frame = bounds
        layer!.addSublayer(stage)
        let c = CGPoint(x: frame.width / 2, y: frame.height / 2)
        let box = CGRect(x: c.x - s / 2, y: c.y - s / 2, width: s, height: s)

        ring.frame = bounds
        ring.path = CGPath(ellipseIn: box.insetBy(dx: 0.5, dy: 0.5), transform: nil)
        ring.fillColor = nil
        ring.strokeColor = Self.orange
        ring.lineWidth = 2
        ring.opacity = 0
        root.addSublayer(ring)

        trail.frame = bounds
        trail.fillColor = nil
        trail.strokeColor = Self.orange
        trail.lineWidth = 1.6
        trail.lineCap = .round
        trail.lineDashPattern = [2, 4]
        trail.opacity = 0
        root.addSublayer(trail)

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
        planeHome = CGPoint(x: pb.midX, y: pb.midY)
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

    override func layout() {
        super.layout()
        CATransaction.begin(); CATransaction.setDisableActions(true)
        stage.position = CGPoint(x: bounds.midX, y: bounds.midY)
        CATransaction.commit()
    }

    // The plane's resting pose: pulled back while pressed (like a slingshot), lifted and tipped up on hover.
    private var planePose: CATransform3D {
        if pressed { return CATransform3DScale(CATransform3DMakeTranslation(-3, -3, 0), 0.85, 0.85, 1) }
        if hovering { return CATransform3DScale(CATransform3DRotate(CATransform3DMakeTranslation(3, 3, 0), 0.35, 0, 0, 1), 1.2, 1.2, 1) }
        return CATransform3DIdentity
    }

    // MARK: A — press: shrink under the finger and pull the plane back; spring back on release.
    func press(_ down: Bool) {
        pressed = down
        if down { scale(to: 0.9, duration: 0.08) } else { spring(to: restScale) }
        if !flying { set(plane, "transform", planePose, duration: down ? 0.08 : 0.2) }
    }

    // MARK: C — hover: a little bigger, the rim turns orange, the plane lifts, tips up and bobs gently.
    func hover(_ on: Bool) {
        hovering = on
        if !pressed { scale(to: restScale, duration: 0.15) }
        if !flying {
            set(plane, "transform", planePose, duration: 0.2)
            bob(on)
        }
        set(disc, "strokeColor", on ? Self.orange : Self.rim, duration: 0.15)
    }
    private var restScale: CGFloat { hovering ? 1.08 : 1 }

    private func bob(_ on: Bool) {
        plane.removeAnimation(forKey: "bob")
        guard on, !calm else { return }
        let b = CABasicAnimation(keyPath: "position")
        b.isAdditive = true
        b.fromValue = NSValue(point: .zero)
        b.toValue = NSValue(point: NSPoint(x: 1.2, y: 1.8))
        b.duration = 0.7
        b.autoreverses = true
        b.repeatCount = .infinity
        b.beginTime = CACurrentMediaTime() + 0.2
        b.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        plane.add(b, forKey: "bob")
    }

    // MARK: B — take off and land.
    // Takeoff: a short wind-up, then the plane shoots out to the upper right, growing, and leaves a dashed trail.
    func takeOff() {
        guard !flying else { return }
        flying = true
        plane.removeAnimation(forKey: "bob")
        guard !calm else { setPlane(opacity: 0, CATransform3DIdentity); return }
        // Up and to the right when there is room; at the right edge of the screen, mostly straight up.
        let cx = window?.frame.midX ?? 0
        let roomRight = (window?.screen?.frame.maxX ?? .greatestFiniteMagnitude) - cx
        out = roomRight > 120 ? CGPoint(x: 78, y: 58) : CGPoint(x: 18, y: 92)
        let turn: CGFloat = roomRight > 120 ? 0.3 : 0.6
        let d = 0.6

        let move = CAKeyframeAnimation(keyPath: "transform")
        move.values = [planePose,
                       CATransform3DScale(CATransform3DRotate(CATransform3DMakeTranslation(-4, -4, 0), -0.12, 0, 0, 1), 0.85, 0.85, 1),
                       CATransform3DScale(CATransform3DRotate(CATransform3DMakeTranslation(out.x * 0.55, out.y * 0.55, 0), turn * 0.7, 0, 0, 1), 1.35, 1.35, 1),
                       CATransform3DScale(CATransform3DRotate(CATransform3DMakeTranslation(out.x, out.y, 0), turn, 0, 0, 1), 1.5, 1.5, 1)]
        move.keyTimes = [0, 0.22, 0.65, 1]
        move.timingFunctions = [CAMediaTimingFunction(name: .easeOut), CAMediaTimingFunction(name: .easeIn), CAMediaTimingFunction(name: .linear)]
        let fade = CAKeyframeAnimation(keyPath: "opacity")
        fade.values = [1, 1, 1, 0]
        fade.keyTimes = [0, 0.22, 0.7, 1]
        let g = CAAnimationGroup()
        g.animations = [move, fade]
        g.duration = d
        setPlane(opacity: 0, CATransform3DTranslate(CATransform3DIdentity, out.x, out.y, 0))
        plane.add(g, forKey: "fly")

        // The trail draws out behind the plane, then fades.
        let path = CGMutablePath()
        path.move(to: planeHome)
        path.addQuadCurve(to: CGPoint(x: planeHome.x + out.x * 0.9, y: planeHome.y + out.y * 0.9),
                          control: CGPoint(x: planeHome.x + out.x * 0.55, y: planeHome.y + out.y * 0.2))
        trail.path = path
        let draw = CAKeyframeAnimation(keyPath: "strokeEnd")
        draw.values = [0, 0, 1, 1]
        draw.keyTimes = [0, 0.22, 0.75, 1]
        let show = CAKeyframeAnimation(keyPath: "opacity")
        show.values = [0, 0.9, 0.9, 0]
        show.keyTimes = [0, 0.25, 0.7, 1]
        let t = CAAnimationGroup()
        t.animations = [draw, show]
        t.duration = d + 0.3
        trail.add(t, forKey: "trail")

        // The dot itself gives a little kick as the plane leaves.
        let kick = CAKeyframeAnimation(keyPath: "transform.scale")
        kick.values = [1, 1, 0.93, 1].map { $0 * restScale }
        kick.keyTimes = [0, 0.2, 0.4, 0.75]
        kick.duration = d
        badge.add(kick, forKey: "kick")
    }

    // Landing: the plane glides back in from the lower left, overshoots a hair and settles.
    func land(received: Bool) {
        let was = flying
        flying = false
        setPlane(opacity: 1, planePose)
        if hovering { bob(true) }
        guard !calm else { return }
        if was {
            let back = CAKeyframeAnimation(keyPath: "transform")
            // From the opposite side of where it left.
            back.values = [CATransform3DScale(CATransform3DRotate(CATransform3DMakeTranslation(-out.x * 0.8 - 8, -out.y * 0.8, 0), 0.25, 0, 0, 1), 1.4, 1.4, 1),
                           CATransform3DScale(CATransform3DMakeTranslation(3, 2, 0), 1.08, 1.08, 1),
                           planePose]
            back.keyTimes = [0, 0.75, 1]
            back.timingFunctions = [CAMediaTimingFunction(name: .easeOut), CAMediaTimingFunction(name: .easeInEaseOut)]
            let fade = CAKeyframeAnimation(keyPath: "opacity")
            fade.values = [0, 1, 1]
            fade.keyTimes = [0, 0.35, 1]
            let g = CAAnimationGroup()
            g.animations = [back, fade]
            g.duration = 0.5
            plane.add(g, forKey: "fly")
        }
        if received && was { bump() }   // only a capture that went out gets the "done" ring
    }

    private func setPlane(opacity: Float, _ t: CATransform3D) {
        CATransaction.begin(); CATransaction.setDisableActions(true)
        plane.opacity = opacity
        plane.transform = t
        CATransaction.commit()
    }

    // MARK: D — got it: a soft bump and an orange ring spreading out.
    private func bump() {
        let b = CAKeyframeAnimation(keyPath: "transform.scale")
        b.values = [1, 1.12, 0.96, 1].map { $0 * restScale }
        b.keyTimes = [0, 0.35, 0.7, 1]
        b.duration = 0.45
        b.beginTime = CACurrentMediaTime() + 0.4   // as the plane settles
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
        g.beginTime = CACurrentMediaTime() + 0.4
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
