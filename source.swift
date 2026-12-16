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
            // PDF viewers ignore text-fragment links; a local PDF gets "#page=N" later (pdfPage(for:)).
            if let u = src.url, !PDFPageFinder.isPDF(url: u) { src.jumpLink = jumpLink(u, text: text) }
        } else {
            src.filePath = documentPath(pid: win.pid, windowTitle: win.title) ?? pdfByName(app: win.owner, windowTitle: win.title)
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
              out.hasPrefix("http") || out.hasPrefix("file://") else { return nil }   // file://: a local PDF
        return out
    }

    /// Builds url#:~:text=start,end so the browser scrolls to and highlights the passage.
    /// The browser needs an exact match, and OCR text differs from the page in small ways
    /// (' for ’, changed punctuation, spacing between Chinese and Latin). So start and end are
    /// taken only from "safe" stretches: plain words or plain Chinese characters, nothing else.
    static func jumpLink(_ url: String, text: String) -> String? {
        let paras = text.components(separatedBy: "\n")
        var start: String?, end: String?
        for p in paras { if let s = safeStretches(p).first(where: isLongEnough) { start = head(s); break } }
        for p in paras.reversed() { if let s = safeStretches(p).last(where: isLongEnough) { end = tail(s); break } }
        guard let a = start else { return nil }
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "._~")
        func enc(_ s: String) -> String { s.addingPercentEncoding(withAllowedCharacters: allowed) ?? s }
        let base = url.contains("#") ? url + ":~:text=" : url + "#:~:text="
        // One short stretch: the start alone marks it.
        guard let b = end, b != a, !a.hasSuffix(b), text.count > 40 else { return base + enc(a) }
        return base + enc(a) + "," + enc(b)
    }

    /// Stretches of a paragraph that OCR and the page surely agree on: runs of Chinese characters,
    /// or runs of Latin words/numbers separated by single spaces. Words touching an apostrophe,
    /// quote, hyphen or any other punctuation are left out.
    static func safeStretches(_ para: String) -> [String] {
        func isHan(_ c: Character) -> Bool { c.unicodeScalars.allSatisfy { (0x4E00...0x9FFF).contains($0.value) } }
        func isWordChar(_ c: Character) -> Bool { c.isASCII && (c.isLetter || c.isNumber) }
        var out: [String] = []
        var han = ""
        var words: [String] = []
        func flush() {
            if !han.isEmpty { out.append(han); han = "" }
            if !words.isEmpty { out.append(words.joined(separator: " ")); words = [] }
        }
        // Split on spaces first, so a word with any odd character in it can be dropped whole.
        for token in para.split(separator: " ", omittingEmptySubsequences: true) {
            if token.allSatisfy(isWordChar) {
                if !han.isEmpty { flush() }
                words.append(String(token))
                continue
            }
            // "misread." – the word is safe, but the stretch stops at the punctuation.
            let bare = token.reversed().drop(while: { ".,;:!?)".contains($0) }).reversed()
            if !bare.isEmpty && bare.allSatisfy(isWordChar) {
                if !han.isEmpty { flush() }
                words.append(String(bare))
                flush()
                continue
            }
            flush()
            // Mixed or Chinese token: keep only its runs of Chinese characters.
            for c in token {
                if isHan(c) { han.append(c) } else if !han.isEmpty { out.append(han); han = "" }
            }
            if !han.isEmpty { out.append(han); han = "" }
        }
        flush()
        return out
    }

    static func isChinese(_ s: String) -> Bool { s.unicodeScalars.contains { (0x4E00...0x9FFF).contains($0.value) } }
    /// Long enough to be unlikely elsewhere on the page: 4 Chinese characters or 3 words.
    static func isLongEnough(_ s: String) -> Bool { isChinese(s) ? s.count >= 4 : s.split(separator: " ").count >= 3 }
    static func head(_ s: String) -> String { isChinese(s) ? String(s.prefix(10)) : s.split(separator: " ").prefix(5).joined(separator: " ") }
    static func tail(_ s: String) -> String { isChinese(s) ? String(s.suffix(10)) : s.split(separator: " ").suffix(5).joined(separator: " ") }

    /// The local PDF behind a capture (Preview's document, or a file:// PDF open in a browser), if any.
    static func pdfPath(_ src: CaptureSource) -> String? {
        if let f = src.filePath, f.lowercased().hasSuffix(".pdf") { return f }
        return src.url.flatMap(PDFPageFinder.localPath(fromURL:))
    }

    /// Without Accessibility: Preview's window title is the PDF's file name, so ask Spotlight for files with
    /// exactly that name and use the path only when there is one (Casey, 2026-12-15). None or several: nil,
    /// and the capture has no file or page line. Accessibility, when granted, is asked first and always wins.
    static func pdfByName(app: String, windowTitle: String, search: (String) -> [String] = spotlight) -> String? {
        let name = windowTitle.trimmingCharacters(in: .whitespaces)
        guard app == "Preview", name.lowercased().hasSuffix(".pdf"), !name.contains("/") else { return nil }
        let trash = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".Trash").path + "/"
        let hits = Set(search(name).filter {
            // No check on the file itself: in Downloads, Desktop or Documents that would make macOS ask for
            // folder access, and this runs on the main thread. Spotlight lists only files that exist.
            ($0 as NSString).lastPathComponent == name && !$0.hasPrefix(trash)
        })
        return hits.count == 1 ? hits.first : nil
    }

    /// Paths whose file name contains `name`, from Spotlight (mdfind). Gives up after 1.5 s.
    static func spotlight(_ name: String) -> [String] {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/mdfind")
        p.arguments = ["-name", name]
        let out = Pipe()
        p.standardOutput = out
        p.standardError = FileHandle.nullDevice
        let done = DispatchSemaphore(value: 0)
        p.terminationHandler = { _ in done.signal() }
        guard (try? p.run()) != nil else { return [] }
        var data = Data()
        let reader = DispatchQueue(label: "tossover.mdfind")
        reader.async { data = out.fileHandleForReading.readDataToEndOfFile() }
        if done.wait(timeout: .now() + 1.5) == .timedOut { p.terminate(); return [] }
        reader.sync {}
        return String(decoding: data, as: UTF8.self).split(separator: "\n").map(String.init)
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
