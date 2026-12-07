// TossOver: press ⌘⇧2, drag a box on screen, the text inside goes to the clipboard.
// Press ⌘⇧1 to add the box to the basket instead: text, screenshot and where it came from.
// Menu-bar app. OCR runs locally with Apple's Vision framework (language detected automatically).
import AppKit
import Carbon.HIToolbox
import ServiceManagement
import Vision

final class AppDelegate: NSObject, NSApplicationDelegate {
    var statusItem: NSStatusItem!
    var hotKeyRef: EventHotKeyRef?
    var busy = false
    var basketHotKeyRef: EventHotKeyRef?
    let basket = Basket()

    func applicationDidFinishLaunching(_ note: Notification) {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusItem.button?.image = NSImage(systemSymbolName: "paperplane", accessibilityDescription: "TossOver")
        statusItem.button?.image?.isTemplate = true
        statusItem.button?.imagePosition = .imageLeft
        let menu = NSMenu()
        menu.addItem(withTitle: "框选识别文字  ⌘⇧2", action: #selector(grab), keyEquivalent: "")
        menu.addItem(withTitle: "框选加入收集篮  ⌘⇧1", action: #selector(grabToBasket), keyEquivalent: "")
        menu.addItem(withTitle: "打开收集篮", action: #selector(openBasket), keyEquivalent: "")
        menu.addItem(.separator())
        menu.addItem(withTitle: "允许读取本地文件路径…", action: #selector(askAccessibility), keyEquivalent: "")
        loginItem = menu.addItem(withTitle: "开机自动启动", action: #selector(toggleLogin), keyEquivalent: "")
        menu.addItem(.separator())
        menu.addItem(withTitle: "退出 TossOver", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        for item in menu.items where item.action != #selector(NSApplication.terminate(_:)) { item.target = self }
        statusItem.menu = menu
        registerHotKey()
        // Start at login is on by default; the menu toggle stores the choice.
        // Re-registering on launch keeps it working after the app is renamed or moved.
        let wantsLogin = UserDefaults.standard.object(forKey: "wantsLogin") as? Bool ?? true
        if wantsLogin && SMAppService.mainApp.status != .enabled { try? SMAppService.mainApp.register() }
        refreshLoginItem()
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
            DispatchQueue.main.async { hk.id == 2 ? me.grabToBasket() : me.grab() }
            return noErr
        }, 1, &spec, selfPtr, nil)
        let id = EventHotKeyID(signature: OSType(0x54475242), id: 1) // "TGRB"
        RegisterEventHotKey(UInt32(kVK_ANSI_2), UInt32(cmdKey | shiftKey), id,
                            GetApplicationEventTarget(), 0, &hotKeyRef)
        let id2 = EventHotKeyID(signature: OSType(0x54475242), id: 2)
        RegisterEventHotKey(UInt32(kVK_ANSI_1), UInt32(cmdKey | shiftKey), id2,
                            GetApplicationEventTarget(), 0, &basketHotKeyRef)
    }

    @objc func openBasket() { basket.show() }

    @objc func askAccessibility() {
        let opts = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        if AXIsProcessTrustedWithOptions(opts) { flash("已允许") }
    }

    /// Like grab(), but the capture goes into the basket with its screenshot and source.
    @objc func grabToBasket() {
        guard !busy else { return }
        busy = true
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
                let text = Self.recognize(cg)
                let source = SourceFinder.find(at: endPoint, text: text)
                self.basket.add(text: text, image: URL(fileURLWithPath: path), source: source)
            }
        }
        try? task.run()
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
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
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
