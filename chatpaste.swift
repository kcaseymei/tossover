// Copy whole tray, pasted one screenshot at a time (Casey, 2026-12-15). Chromium takes only the first image
// of a multi-image paste, so with Accessibility on TossOver pastes the text and then each screenshot with its
// own ⌘V into the chat box that has the keyboard. Paste test (2026-12-14, Chrome): 80–300 ms between pastes
// all arrived; 30 ms lost some.
//
// Guards (the 2026-12-14 incident pasted test text into the Claude app): only when the menu was used from
// another app whose focused element takes text; before every ⌘V the same app must be in front and a text
// field must still have the keyboard, otherwise it stops. It never presses Return.
import AppKit
import ApplicationServices

enum PasteStep: Equatable { case text(String), image(String) }

enum ChatPaster {
    static let gap: TimeInterval = 0.3   // between pastes; images need longer than text
    private(set) static var running = false

    /// The text first, then each screenshot.
    static func steps(_ c: ChatCopy) -> [PasteStep] { [.text(c.text)] + c.images.map { .image($0) } }

    /// The element with the keyboard in `app` takes text (a text field, a text area, or an editable web box).
    /// Chromium apps (Chrome, Electron apps such as the Claude app) answer only once asked to build their
    /// accessibility tree (AXManualAccessibility), so that is set if the first try gets nothing.
    static func focusedTakesText(in app: NSRunningApplication) -> Bool {
        let a = AXUIElementCreateApplication(app.processIdentifier)
        var ref: CFTypeRef?
        if AXUIElementCopyAttributeValue(a, kAXFocusedUIElementAttribute as CFString, &ref) != .success {
            AXUIElementSetAttributeValue(a, "AXManualAccessibility" as CFString, kCFBooleanTrue)
            guard AXUIElementCopyAttributeValue(a, kAXFocusedUIElementAttribute as CFString, &ref) == .success else { return false }
        }
        guard let el = ref, CFGetTypeID(el) == AXUIElementGetTypeID() else { return false }
        let e = el as! AXUIElement
        var role: CFTypeRef?
        AXUIElementCopyAttributeValue(e, kAXRoleAttribute as CFString, &role)
        if let r = role as? String, [kAXTextAreaRole as String, kAXTextFieldRole as String, kAXComboBoxRole as String].contains(r) { return true }
        var settable: DarwinBoolean = false
        return AXUIElementIsAttributeSettable(e, kAXValueAttribute as CFString, &settable) == .success && settable.boolValue
    }

    /// Whether a paste run may start: Accessibility on, enough screenshots (from the menu: more than one,
    /// since one pastes fine as it is; from ⌃⌥V: any, the shortcut means "paste it here"), another app
    /// in front with a text box that has the keyboard.
    static func canRun(_ c: ChatCopy, front: NSRunningApplication?, minImages: Int = 2) -> Bool {
        guard !running, AXIsProcessTrusted(), c.images.count >= minImages, let f = front,
              f.processIdentifier != ProcessInfo.processInfo.processIdentifier else { return false }
        return focusedTakesText(in: f)
    }

    /// Pastes each step into `app`. done(pasted, total): pasted < total when it stopped because the
    /// window or the focus changed.
    static func run(_ c: ChatCopy, into app: NSRunningApplication, done: @escaping (Int, Int) -> Void) {
        let all = steps(c)
        running = true
        var i = 0
        var waited = 0.0
        func next() {
            // After ⌃⌥V the keys may still be down; ⌘V with ⌃⌥ held is a different shortcut. Wait (up to 2 s).
            if !CGEventSource.flagsState(.hidSystemState).intersection([.maskControl, .maskAlternate, .maskShift, .maskCommand]).isEmpty, waited < 2 {
                waited += 0.05
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { next() }
                return
            }
            let front = NSWorkspace.shared.frontmostApplication?.processIdentifier
            guard front == app.processIdentifier, focusedTakesText(in: app) else { running = false; done(i, all.count); return }
            let pb = NSPasteboard.general
            pb.clearContents()
            switch all[i] {
            case .text(let t): pb.setString(t, forType: .string)
            case .image(let p): if let d = ChatClipboard.png(p) { pb.setData(d, forType: .png) }
            }
            pressPaste()
            i += 1
            if i < all.count { DispatchQueue.main.asyncAfter(deadline: .now() + gap) { next() } }
            else { DispatchQueue.main.asyncAfter(deadline: .now() + gap) { running = false; done(i, all.count) } }
        }
        next()
    }

    /// ⌘V, and nothing else: no Return.
    private static func pressPaste() {
        let src = CGEventSource(stateID: .combinedSessionState)
        let down = CGEvent(keyboardEventSource: src, virtualKey: 9, keyDown: true)
        let up = CGEvent(keyboardEventSource: src, virtualKey: 9, keyDown: false)
        down?.flags = .maskCommand; up?.flags = .maskCommand
        down?.post(tap: .cghidEventTap); up?.post(tap: .cghidEventTap)
    }
}
