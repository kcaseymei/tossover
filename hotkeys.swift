// Global shortcuts: three actions, each with a shortcut the user can change or switch off
// in the Shortcuts tab of Settings (menu: 设置… / Settings…).
import AppKit
import Carbon.HIToolbox

struct Shortcut: Codable, Equatable {
    var code: UInt32      // virtual key code
    var mods: UInt32      // Carbon modifier flags
    var key: String       // the key as shown, e.g. "1" or "N"

    var display: String {
        var s = ""
        if mods & UInt32(controlKey) != 0 { s += "⌃" }
        if mods & UInt32(optionKey) != 0 { s += "⌥" }
        if mods & UInt32(shiftKey) != 0 { s += "⇧" }
        if mods & UInt32(cmdKey) != 0 { s += "⌘" }
        return s + key
    }
}

enum HotkeyAction: Int, CaseIterable {
    case copyText = 1, addToTray = 2, newTray = 3, pasteWhole = 4

    /// ⌃⌥ + a right-hand letter (0.7.0): B = box into the tray, N = new tray, C = copy text.
    /// ⌃⌥ keeps clear of Chrome and Finder (⌘⇧N is incognito and New Folder there).
    var defaultShortcut: Shortcut {
        let m = UInt32(controlKey | optionKey)
        switch self {
        case .copyText: return Shortcut(code: UInt32(kVK_ANSI_C), mods: m, key: "C")
        case .addToTray: return Shortcut(code: UInt32(kVK_ANSI_B), mods: m, key: "B")
        case .newTray: return Shortcut(code: UInt32(kVK_ANSI_N), mods: m, key: "N")
        case .pasteWhole: return Shortcut(code: UInt32(kVK_ANSI_V), mods: m, key: "V")   // Casey, 2026-12-15
        }
    }
    /// The defaults before 0.7.0 (⇧⌘2, ⇧⌘1, ⇧⌘N).
    var oldDefaultShortcut: Shortcut {
        let m = UInt32(cmdKey | shiftKey)
        switch self {
        case .copyText: return Shortcut(code: UInt32(kVK_ANSI_2), mods: m, key: "2")
        case .addToTray: return Shortcut(code: UInt32(kVK_ANSI_1), mods: m, key: "1")
        case .newTray: return Shortcut(code: UInt32(kVK_ANSI_N), mods: m, key: "N")
        case .pasteWhole: return defaultShortcut   // new in 0.7.0: nothing to move
        }
    }
    var title: String {
        switch self {
        case .copyText: return L("框选复制文字", "Copy text from screen")
        case .addToTray: return L("放进这一盘", "Add to this tray")
        case .newTray: return L("新开一盘", "New tray")
        case .pasteWhole: return MenuText.copyWhole
        }
    }
    var defaultsKey: String { "shortcut.\(rawValue)" }
}

final class Hotkeys {
    static let shared = Hotkeys()
    var onPress: ((HotkeyAction) -> Void)?
    private var refs: [Int: EventHotKeyRef] = [:]
    private var handlerInstalled = false

    /// nil = switched off by the user.
    func shortcut(_ a: HotkeyAction) -> Shortcut? {
        guard let d = UserDefaults.standard.data(forKey: a.defaultsKey) else { return a.defaultShortcut }
        return try? JSONDecoder().decode(Shortcut.self, from: d)   // empty data = off
    }

    func set(_ a: HotkeyAction, _ s: Shortcut?) {
        UserDefaults.standard.set(s.flatMap { try? JSONEncoder().encode($0) } ?? Data(), forKey: a.defaultsKey)
    }

    func reset(_ a: HotkeyAction) { UserDefaults.standard.removeObject(forKey: a.defaultsKey) }

    /// Once, on the first launch of 0.7.0: users on the old defaults move to the new ones; shortcuts the user
    /// set themselves stay. Before this, a stored value equal to the old default counts as the old default
    /// (the app stored nothing for a default, but a user may have typed the same keys back in).
    /// An action whose new default is already one of the user's own shortcuts keeps its old default instead.
    static func migrateDefaults(_ d: UserDefaults = .standard) {
        let flag = "shortcuts.migrated070"
        guard !d.bool(forKey: flag) else { return }
        d.set(true, forKey: flag)
        func stored(_ a: HotkeyAction) -> Shortcut?? {   // nil = nothing stored; .some(nil) = switched off
            guard let data = d.data(forKey: a.defaultsKey) else { return nil }
            return .some(try? JSONDecoder().decode(Shortcut.self, from: data))
        }
        var onOld: [HotkeyAction] = []
        for a in HotkeyAction.allCases {
            switch stored(a) {
            case .none: onOld.append(a)
            case .some(let s?) where s == a.oldDefaultShortcut: d.removeObject(forKey: a.defaultsKey); onOld.append(a)
            default: break
            }
        }
        // The user's own shortcuts, after the clean-up above.
        let custom = HotkeyAction.allCases.filter { !onOld.contains($0) }.compactMap { stored($0) ?? nil }
        for a in onOld where custom.contains(a.defaultShortcut) {
            // An action with no old default (paste whole tray) is switched off rather than clash.
            d.set(a.oldDefaultShortcut == a.defaultShortcut ? Data() : try? JSONEncoder().encode(a.oldDefaultShortcut), forKey: a.defaultsKey)
        }
    }

    /// "⌃⌥B", or "" when off.
    func display(_ a: HotkeyAction) -> String { shortcut(a)?.display ?? "" }

    func unregisterAll() {
        for r in refs.values { UnregisterEventHotKey(r) }
        refs = [:]
    }

    /// Returns the actions whose shortcut macOS refused (taken by another app).
    @discardableResult
    func registerAll() -> [HotkeyAction] {
        installHandler()
        unregisterAll()
        var failed: [HotkeyAction] = []
        for a in HotkeyAction.allCases {
            guard let s = shortcut(a) else { continue }
            var ref: EventHotKeyRef?
            let id = EventHotKeyID(signature: OSType(0x54475242), id: UInt32(a.rawValue))   // "TGRB"
            if RegisterEventHotKey(s.code, s.mods, id, GetApplicationEventTarget(), 0, &ref) == noErr, let ref {
                refs[a.rawValue] = ref
            } else { failed.append(a) }
        }
        return failed
    }

    private func installHandler() {
        guard !handlerInstalled else { return }
        handlerInstalled = true
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, _ in
            var hk = EventHotKeyID()
            GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                              nil, MemoryLayout<EventHotKeyID>.size, nil, &hk)
            if let a = HotkeyAction(rawValue: Int(hk.id)) { DispatchQueue.main.async { Hotkeys.shared.onPress?(a) } }
            return noErr
        }, 1, &spec, nil, nil)
    }

    /// A key press as a shortcut; nil without ⌘, ⌃ or ⌥ (a plain key would block typing).
    static func shortcut(from e: NSEvent) -> Shortcut? {
        let f = e.modifierFlags
        var mods: UInt32 = 0
        if f.contains(.command) { mods |= UInt32(cmdKey) }
        if f.contains(.shift) { mods |= UInt32(shiftKey) }
        if f.contains(.option) { mods |= UInt32(optionKey) }
        if f.contains(.control) { mods |= UInt32(controlKey) }
        guard mods & UInt32(cmdKey | controlKey | optionKey) != 0 else { return nil }
        let special: [Int: String] = [kVK_Space: "Space", kVK_Return: "↩", kVK_Tab: "⇥", kVK_F1: "F1", kVK_F2: "F2", kVK_F3: "F3",
                                      kVK_F4: "F4", kVK_F5: "F5", kVK_F6: "F6", kVK_F7: "F7", kVK_F8: "F8", kVK_F9: "F9",
                                      kVK_F10: "F10", kVK_F11: "F11", kVK_F12: "F12", kVK_LeftArrow: "←", kVK_RightArrow: "→",
                                      kVK_UpArrow: "↑", kVK_DownArrow: "↓"]
        // The key as printed on the keyboard, not what Option or Shift turn it into.
        let plain = e.charactersIgnoringModifiers?.uppercased() ?? ""
        let base = Self.baseKeys[Int(e.keyCode)] ?? special[Int(e.keyCode)] ?? plain
        guard !base.isEmpty else { return nil }
        return Shortcut(code: UInt32(e.keyCode), mods: mods, key: base)
    }

    static let baseKeys: [Int: String] = [
        kVK_ANSI_A: "A", kVK_ANSI_B: "B", kVK_ANSI_C: "C", kVK_ANSI_D: "D", kVK_ANSI_E: "E", kVK_ANSI_F: "F", kVK_ANSI_G: "G",
        kVK_ANSI_H: "H", kVK_ANSI_I: "I", kVK_ANSI_J: "J", kVK_ANSI_K: "K", kVK_ANSI_L: "L", kVK_ANSI_M: "M", kVK_ANSI_N: "N",
        kVK_ANSI_O: "O", kVK_ANSI_P: "P", kVK_ANSI_Q: "Q", kVK_ANSI_R: "R", kVK_ANSI_S: "S", kVK_ANSI_T: "T", kVK_ANSI_U: "U",
        kVK_ANSI_V: "V", kVK_ANSI_W: "W", kVK_ANSI_X: "X", kVK_ANSI_Y: "Y", kVK_ANSI_Z: "Z",
        kVK_ANSI_0: "0", kVK_ANSI_1: "1", kVK_ANSI_2: "2", kVK_ANSI_3: "3", kVK_ANSI_4: "4", kVK_ANSI_5: "5", kVK_ANSI_6: "6",
        kVK_ANSI_7: "7", kVK_ANSI_8: "8", kVK_ANSI_9: "9",
    ]
}

/// The settings window: one row per action. Click a shortcut, then press the new keys.
final class ShortcutsWindow: NSObject, NSWindowDelegate {
    var onChange: (() -> Void)?
    private var panel: NSPanel?
    private var buttons: [HotkeyAction: NSButton] = [:]
    private var hint: NSTextField!
    private var recording: HotkeyAction?
    private var monitor: Any?

    func show() {
        panel?.close()
        build()
        NSApp.activate(ignoringOtherApps: true)
        panel?.center()
        panel?.makeKeyAndOrderFront(nil)
    }

    private func build() {
        let p = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 420, height: 200),
                        styleMask: [.titled, .closable], backing: .buffered, defer: false)
        p.title = L("快捷键", "Shortcuts")
        p.isReleasedWhenClosed = false
        p.delegate = self
        let stack = makeView()
        p.contentView = stack
        p.setContentSize(stack.fittingSize)
        panel = p
    }

    /// The rows on their own, for the Shortcuts tab of the settings window.
    func makeView() -> NSView {
        var rows: [NSView] = []
        buttons = [:]
        for a in HotkeyAction.allCases {
            let label = NSTextField(labelWithString: a.title)
            label.widthAnchor.constraint(equalToConstant: 170).isActive = true
            let b = NSButton(title: "", target: self, action: #selector(startRecording(_:)))
            b.bezelStyle = .rounded
            b.tag = a.rawValue
            b.widthAnchor.constraint(equalToConstant: 110).isActive = true
            buttons[a] = b
            let reset = NSButton(title: L("恢复默认", "Default"), target: self, action: #selector(resetOne(_:)))
            reset.bezelStyle = .inline
            reset.tag = a.rawValue
            let row = NSStackView(views: [label, b, reset])
            row.orientation = .horizontal
            rows.append(row)
        }
        hint = NSTextField(wrappingLabelWithString: "")
        hint.font = .systemFont(ofSize: 11)
        hint.textColor = .secondaryLabelColor
        hint.preferredMaxLayoutWidth = 380
        rows.append(hint)
        let stack = NSStackView(views: rows)
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 12
        stack.edgeInsets = NSEdgeInsets(top: 18, left: 20, bottom: 18, right: 20)
        refresh()
        return stack
    }

    /// Ends a recording in progress (the window holding the rows is closing).
    func stop() { stopRecording() }

    private func refresh(_ message: String? = nil) {
        for (a, b) in buttons {
            b.title = recording == a ? L("按下新的组合键…", "Press the keys…") : (Hotkeys.shared.shortcut(a)?.display ?? L("未设置", "Off"))
        }
        hint.stringValue = message ?? L("点一个快捷键，再按下新的组合键（要带 ⌘、⌃ 或 ⌥）。按 Delete 关掉这个快捷键，按 Esc 取消。全局快捷键会让其他应用收不到同一组合键。",
                                         "Click a shortcut, then press the new keys (with ⌘, ⌃ or ⌥). Delete switches the shortcut off, Esc cancels. Other apps no longer receive a combination used here.")
    }

    @objc private func startRecording(_ sender: NSButton) {
        stopRecording()
        guard let a = HotkeyAction(rawValue: sender.tag) else { return }
        recording = a
        Hotkeys.shared.unregisterAll()   // so pressing a current shortcut reaches this window
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] e in
            self?.record(e)
            return nil
        }
        refresh()
    }

    private func record(_ e: NSEvent) {
        guard let a = recording else { return }
        var message: String?
        if e.keyCode == UInt16(kVK_Escape) {
            // keep the old one
        } else if e.keyCode == UInt16(kVK_Delete) || e.keyCode == UInt16(kVK_ForwardDelete) {
            Hotkeys.shared.set(a, nil)
        } else if let s = Hotkeys.shortcut(from: e) {
            if let other = HotkeyAction.allCases.first(where: { $0 != a && Hotkeys.shared.shortcut($0) == s }) {
                message = L("\(s.display) 已经用在“\(other.title)”上了。", "\(s.display) is already used for “\(other.title)”.")
            } else {
                Hotkeys.shared.set(a, s)
            }
        } else {
            message = L("组合键里要带 ⌘、⌃ 或 ⌥。", "The combination needs ⌘, ⌃ or ⌥.")
        }
        stopRecording(message)
    }

    private func stopRecording(_ message: String? = nil) {
        if let m = monitor { NSEvent.removeMonitor(m); monitor = nil }
        guard recording != nil else { return }
        recording = nil
        let failed = Hotkeys.shared.registerAll()
        var msg = message
        if let f = failed.first, msg == nil {
            msg = L("“\(f.title)”的快捷键被系统或别的应用占用了，换一个试试。", "The shortcut for “\(f.title)” is taken by the system or another app; try another.")
        }
        refresh(msg)
        onChange?()
    }

    @objc private func resetOne(_ sender: NSButton) {
        guard let a = HotkeyAction(rawValue: sender.tag) else { return }
        stopRecording()
        Hotkeys.shared.reset(a)
        Hotkeys.shared.registerAll()
        refresh()
        onChange?()
    }

    func windowWillClose(_ notification: Notification) { stopRecording() }
}
