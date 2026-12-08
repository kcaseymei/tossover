// Opening a capture's source from the tray window, at the PDF page when one was found.
// Browsers: "file:///…/a.pdf#page=N" through the browser (TossOver already asks it for tab URLs).
// Preview: open the file, then its own "Go to Page…" menu item (⌥⌘G) through Accessibility, the
// permission TossOver already uses to read file paths. Without it the file opens at its first page.
import AppKit
import ApplicationServices

enum PDFOpener {
    static func open(path: String, page: Int, label: String? = nil, app: String) {
        let file = URL(fileURLWithPath: path)
        if SourceFinder.chromeLike.contains(app) || app == "Safari" {
            openInBrowser(PDFPageFinder.pageLink(file.absoluteString, page: page), app: app)
            return
        }
        let preview = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.Preview")
        let config = NSWorkspace.OpenConfiguration()
        config.activates = true
        let done: (NSRunningApplication?, Error?) -> Void = { running, _ in
            guard let running, running.bundleIdentifier == "com.apple.Preview" else { return }
            DispatchQueue.main.async { goToPage(label ?? String(page), pid: running.processIdentifier, path: path, tries: 20) }
        }
        if app == "Preview", let preview {
            NSWorkspace.shared.open([file], withApplicationAt: preview, configuration: config, completionHandler: done)
        } else if let def = NSWorkspace.shared.urlForApplication(toOpen: file) {
            NSWorkspace.shared.open([file], withApplicationAt: def, configuration: config, completionHandler: done)
        } else {
            NSWorkspace.shared.open(file)
        }
    }

    /// A page URL (file:// with #page) or any other link from the source lines.
    static func openInBrowser(_ link: String, app: String) {
        func esc(_ s: String) -> String { s.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"") }
        var err: NSDictionary?
        // Launch Services may drop a file URL's fragment; the browser's own "open location" keeps it.
        let ran = NSAppleScript(source: "tell application \"\(esc(app))\" to open location \"\(esc(link))\"")?.executeAndReturnError(&err)
        if ran == nil {
            if let u = URL(string: link) { NSWorkspace.shared.open(u) }
        } else {
            NSRunningApplication.runningApplications(withBundleIdentifier: bundleID(app) ?? "").first?.activate()
        }
    }

    static func bundleID(_ app: String) -> String? {
        ["Google Chrome": "com.google.Chrome", "Safari": "com.apple.Safari", "Arc": "company.thebrowser.Browser",
         "Microsoft Edge": "com.microsoft.edgemac", "Brave Browser": "com.brave.Browser", "Chromium": "org.chromium.Chromium",
         "Vivaldi": "com.vivaldi.Vivaldi"][app]
    }

    /// Waits until Preview shows the file, then Go → Go to Page…, types the page and confirms.
    /// Preview's field reads a PDF's printed page labels first ("2" is the sheet labelled 2, even
    /// when that is the 5th sheet), so a labelled page is typed as its label.
    static func goToPage(_ typed: String, pid: pid_t, path: String, tries: Int) {
        guard AXIsProcessTrusted(), tries > 0 else { return }
        let app = AXUIElementCreateApplication(pid)
        guard focusedDocument(app) == path, let item = menuItem(app, key: "G", modifiers: 2) else {   // 2 = ⌥ (⌘ implied)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { goToPage(typed, pid: pid, path: path, tries: tries - 1) }
            return
        }
        var before: CFTypeRef?   // a field focused before the press (a search field) is not the sheet's
        AXUIElementCopyAttributeValue(app, kAXFocusedUIElementAttribute as CFString, &before)
        AXUIElementPerformAction(item, kAXPressAction as CFString)
        typeWhenSheetIsUp(typed, app: app, pid: pid, path: path, before: before, tries: 20)
    }

    /// The sheet's number field takes typed keys (setting its value through Accessibility is ignored).
    /// Typed only once that field has the keyboard focus, or the keys would go to the document.
    static func typeWhenSheetIsUp(_ typed: String, app: AXUIElement, pid: pid_t, path: String, before: CFTypeRef?, tries: Int) {
        guard tries > 0 else { return }
        var f: CFTypeRef?, role: CFTypeRef?
        if AXUIElementCopyAttributeValue(app, kAXFocusedUIElementAttribute as CFString, &f) == .success, let f,
           CFGetTypeID(f) == AXUIElementGetTypeID() {
            AXUIElementCopyAttributeValue(f as! AXUIElement, kAXRoleAttribute as CFString, &role)
        }
        let isNew = before == nil || f == nil || !CFEqual(f!, before!)
        guard (role as? String) == kAXTextFieldRole, isNew else {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                typeWhenSheetIsUp(typed, app: app, pid: pid, path: path, before: before, tries: tries - 1)
            }
            return
        }
        func key(_ code: CGKeyCode, _ text: String? = nil, flags: CGEventFlags = []) {
            for down in [true, false] {
                let e = CGEvent(keyboardEventSource: nil, virtualKey: code, keyDown: down)
                if let text { e?.keyboardSetUnicodeString(stringLength: text.utf16.count, unicodeString: Array(text.utf16)) }
                e?.flags = flags
                e?.postToPid(pid)
            }
        }
        key(0, "a", flags: .maskCommand)                       // select what the field holds
        for ch in typed { key(0, String(ch)) }
        key(36)                                                // Return confirms
    }

    static func focusedDocument(_ app: AXUIElement) -> String? {
        var win: CFTypeRef?, doc: CFTypeRef?
        guard AXUIElementCopyAttributeValue(app, kAXFocusedWindowAttribute as CFString, &win) == .success, let w = win,
              CFGetTypeID(w) == AXUIElementGetTypeID() else { return nil }
        AXUIElementCopyAttributeValue(w as! AXUIElement, kAXDocumentAttribute as CFString, &doc)
        guard let s = doc as? String, let u = URL(string: s), u.isFileURL else { return nil }
        return u.path
    }

    /// The menu-bar item with this shortcut (language-independent, unlike its title).
    static func menuItem(_ app: AXUIElement, key: String, modifiers: Int) -> AXUIElement? {
        func children(_ el: AXUIElement) -> [AXUIElement] {
            var v: CFTypeRef?
            AXUIElementCopyAttributeValue(el, kAXChildrenAttribute as CFString, &v)
            return v as? [AXUIElement] ?? []
        }
        var bar: CFTypeRef?
        guard AXUIElementCopyAttributeValue(app, kAXMenuBarAttribute as CFString, &bar) == .success, let b = bar,
              CFGetTypeID(b) == AXUIElementGetTypeID() else { return nil }
        for top in children(b as! AXUIElement) {
            for menu in children(top) {
                for item in children(menu) {
                    var ch: CFTypeRef?, mod: CFTypeRef?
                    AXUIElementCopyAttributeValue(item, kAXMenuItemCmdCharAttribute as CFString, &ch)
                    AXUIElementCopyAttributeValue(item, kAXMenuItemCmdModifiersAttribute as CFString, &mod)
                    if (ch as? String)?.uppercased() == key, (mod as? Int) == modifiers { return item }
                }
            }
        }
        return nil
    }
}
