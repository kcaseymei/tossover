// Works out where a capture came from: app, window title, browser URL,
// a "jump to this passage" link, and the local file path when the app exposes one.
import AppKit
import ApplicationServices

struct CaptureSource {
    var app = ""
    var windowTitle = ""
    var url: String?
    var jumpLink: String?
    var filePath: String?
}

enum SourceFinder {
    /// Browsers we can ask for their tab URL, by app name as macOS reports it.
    static let chromeLike: Set<String> = ["Google Chrome", "Arc", "Microsoft Edge", "Brave Browser", "Chromium", "Vivaldi"]

    /// point: where the drag ended, in Cocoa screen coordinates (origin bottom-left).
    static func find(at point: NSPoint, text: String) -> CaptureSource {
        guard let win = windowUnder(point) else { return CaptureSource() }
        return details(win, text: text)
    }

    /// The slower part: asks the browser for its URL, or the app for its document path.
    static func details(_ win: WindowInfo, text: String) -> CaptureSource {
        var src = CaptureSource()
        src.app = win.owner
        src.windowTitle = win.title
        if chromeLike.contains(win.owner) || win.owner == "Safari" {
            src.url = browserURL(app: win.owner, windowTitle: win.title)
            if let u = src.url { src.jumpLink = jumpLink(u, text: text) }
        } else {
            src.filePath = documentPath(pid: win.pid, windowTitle: win.title)
        }
        return src
    }

    struct WindowInfo { let owner: String; let title: String; let pid: pid_t }

    /// Topmost normal window that contains the point. Window titles need Screen Recording permission.
    static func windowUnder(_ p: NSPoint) -> WindowInfo? {
        let mainHeight = NSScreen.screens.first?.frame.height ?? 0
        let cgPoint = CGPoint(x: p.x, y: mainHeight - p.y)   // CG window bounds use a top-left origin
        guard let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] else { return nil }
        let myPid = ProcessInfo.processInfo.processIdentifier
        for w in list {   // front to back
            guard (w[kCGWindowLayer as String] as? Int) == 0,
                  let pid = w[kCGWindowOwnerPID as String] as? pid_t, pid != myPid,
                  let b = w[kCGWindowBounds as String] as? NSDictionary,
                  let rect = CGRect(dictionaryRepresentation: b), rect.contains(cgPoint) else { continue }
            let owner = w[kCGWindowOwnerName as String] as? String ?? ""
            if owner == "screencaptureui" || owner == "Window Server" { continue }
            return WindowInfo(owner: owner, title: w[kCGWindowName as String] as? String ?? "", pid: pid)
        }
        return nil
    }

    /// Asks the browser for the URL of the tab whose title matches the captured window.
    /// First use shows macOS's "TossOver wants to control <browser>" prompt.
    static func browserURL(app: String, windowTitle: String) -> String? {
        let t = windowTitle.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
        let script: String
        if app == "Safari" {
            script = """
            tell application "Safari"
              repeat with w in windows
                try
                  if name of current tab of w is "\(t)" then return URL of current tab of w
                end try
              end repeat
              return URL of current tab of front window
            end tell
            """
        } else {
            script = """
            tell application "\(app)"
              repeat with w in windows
                try
                  if title of active tab of w is "\(t)" then return URL of active tab of w
                end try
              end repeat
              return URL of active tab of front window
            end tell
            """
        }
        var err: NSDictionary?
        guard let out = NSAppleScript(source: script)?.executeAndReturnError(&err).stringValue,
              out.hasPrefix("http") else { return nil }
        return out
    }

    /// Builds url#:~:text=start,end so the browser scrolls to and highlights the passage.
    static func jumpLink(_ url: String, text: String) -> String? {
        let firstPara = text.split(separator: "\n").first.map(String.init) ?? ""
        let lastPara = text.split(separator: "\n").last.map(String.init) ?? ""
        let start = clean(firstPara)
        let end = clean(lastPara)
        guard start.count >= 4 else { return nil }
        func piece(_ s: String, prefix: Bool) -> String {
            let isCJK = s.unicodeScalars.contains { (0x4E00...0x9FFF).contains($0.value) }
            if isCJK { return String(prefix ? s.prefix(10) : s.suffix(10)) }
            let words = s.split(separator: " ")
            return (prefix ? words.prefix(5) : words.suffix(5)).joined(separator: " ")
        }
        var allowed = CharacterSet.urlQueryAllowed
        allowed.remove(charactersIn: "-,&#=?")
        func enc(_ s: String) -> String { s.addingPercentEncoding(withAllowedCharacters: allowed) ?? s }
        let base = url.contains("#") ? url + ":~:text=" : url + "#:~:text="
        let a = piece(start, prefix: true)
        let b = piece(end, prefix: false)
        if text.count <= 40 || a == b { return base + enc(clean(text.replacingOccurrences(of: "\n", with: " "))) }
        return base + enc(a) + "," + enc(b)
    }

    /// Strips list markers and trailing punctuation that OCR or our formatter may have added.
    static func clean(_ s: String) -> String {
        var t = s.trimmingCharacters(in: .whitespaces)
        if t.hasPrefix("- ") { t = String(t.dropFirst(2)) }
        return t.trimmingCharacters(in: CharacterSet(charactersIn: "，。；：！？,.;:!?“”\"' "))
    }

    /// File path of the document shown in that window (Preview, Word, VS Code …).
    /// Needs Accessibility permission; returns nil quietly without it.
    static func documentPath(pid: pid_t, windowTitle: String) -> String? {
        guard AXIsProcessTrusted() else { return nil }
        let appEl = AXUIElementCreateApplication(pid)
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(appEl, kAXWindowsAttribute as CFString, &value) == .success,
              let windows = value as? [AXUIElement] else { return nil }
        var fallback: String?
        for w in windows {
            var titleRef: CFTypeRef?, docRef: CFTypeRef?
            AXUIElementCopyAttributeValue(w, kAXTitleAttribute as CFString, &titleRef)
            AXUIElementCopyAttributeValue(w, kAXDocumentAttribute as CFString, &docRef)
            guard let doc = docRef as? String, let u = URL(string: doc), u.isFileURL else { continue }
            if (titleRef as? String) == windowTitle { return u.path }
            fallback = u.path
        }
        // Without a title match, only trust the path when the app has a single window.
        return windows.count == 1 ? fallback : nil
    }
}
