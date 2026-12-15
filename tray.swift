// The tray: one markdown file per batch of captures, with screenshots next to it.
// Foundation only, so the menu-bar app, the MCP server and the tests share this file.
//
// On disk:  ~/TossOver/trays/<folder>/tray.md   the hand-off text (materials, then "## 我的要求")
//                                    /N.png     screenshot of capture N
//                                    /tray.json title, dates, sources (written by the app only)
//                                    /fetched   present once an agent fetched the tray through MCP
import Foundation

/// Interface language: Chinese or English. Follows the system unless the menu sets it
/// (UserDefaults "language": auto / zh / en).
enum Lang {
    static var forced: String?   // tests
    static var isChinese: Bool {
        let choice = forced ?? UserDefaults.standard.string(forKey: "language") ?? "auto"
        if choice == "zh" { return true }
        if choice == "en" { return false }
        return (Locale.preferredLanguages.first ?? "en").hasPrefix("zh")
    }
}
func L(_ zh: String, _ en: String) -> String { Lang.isChinese ? zh : en }

struct Capture {
    var n = 0
    var app = ""
    var windowTitle = ""
    var url: String?
    var jumpLink: String?
    var filePath: String?
    var pdfPage: Int?    // page of a PDF the text was found on (pdfpage.swift); nil = not found or not a PDF
    var pdfLabel: String?   // the page number printed on that page, when it differs from pdfPage
    var shot = ""        // absolute path of the screenshot
    var text = ""
    var note = ""
    var imageFirst = false   // a chart, formula or diagram: the screenshot carries it, not the text
}

struct PDFLink: Equatable { var path: String; var page: Int; var label: String? = nil }

struct TrayMeta: Codable {
    var title = ""             // the "# " heading
    var titleEdited = false    // the user typed their own title: stop auto-naming
    var baseTitle = ""         // first source's title, or "App HH:mm"
    var created = Date()
    var lastCapture = Date()
    var count = 0
    var sources: [String] = [] // distinct source keys (URL, file path, or app + window title)
    var lastSource: String?    // source key of the latest capture
    var sentCount: Int?        // items 1…sentCount were handed off before; later ones are new
    var nameFrom: String?      // window title said nothing useful: "app" (app + time), "text" (OCR words), "chip" (chip + OCR words) or "note"; nil = window title
}

struct TrayInfo {
    var dir: URL
    var meta: TrayMeta
    var fetched: Bool
    var file: URL { dir.appendingPathComponent(TrayStore.fileName) }
    var screenshots: [String] {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: dir.path)) ?? []
        return names.filter { $0.hasSuffix(".png") }
            .sorted { (Int($0.dropLast(4)) ?? 0) < (Int($1.dropLast(4)) ?? 0) }
            .map { dir.appendingPathComponent($0).path }
    }
}

enum TrayStore {
    static let fileName = "tray.md"
    /// The last section of a tray. A tray keeps the language it was started in.
    static var askHeading: String { L("## 我的要求", "## My request") }
    static let askHeadings = ["## 我的要求", "## My request"]
    static let idleLimit: TimeInterval = 2 * 3600

    /// TOSSOVER_ROOT overrides the folder (tests).
    static var root: URL {
        if let r = ProcessInfo.processInfo.environment["TOSSOVER_ROOT"], !r.isEmpty { return URL(fileURLWithPath: r) }
        return FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("TossOver/trays")
    }

    // MARK: naming

    static func day(_ d: Date) -> String { fmt("yyyy-MM-dd", d) }
    static func fmt(_ pattern: String, _ d: Date) -> String {
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = pattern
        return f.string(from: d)
    }

    /// Window title without the browser's own name at the end ("… - Google Chrome").
    static func cleanTitle(_ t: String) -> String {
        let browsers = "Google Chrome|Microsoft Edge|Brave|Mozilla Firefox|Firefox|Safari|Arc|Chromium|Vivaldi"
        let s = t.replacingOccurrences(of: "\\s+[-—–|]\\s+(?:\(browsers))(?:\\s[-—–]\\s.*)?$", with: "", options: .regularExpression)
        return s.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression).trimmingCharacters(in: .whitespaces)
    }

    /// A window title that says nothing about the content: empty, just the app's name ("Claude"),
    /// or an image file name with its size ("HYTu01NWoAAiA8Z (2700×2183)" in Preview).
    static func isWeakTitle(_ title: String, app: String) -> Bool {
        let t = cleanTitle(title)
        if t.isEmpty || t.caseInsensitiveCompare(app) == .orderedSame { return true }
        if t.range(of: "\\(\\d+\\s*[×xX]\\s*\\d+\\)$", options: .regularExpression) != nil { return true }
        return t.range(of: "\\.(png|jpe?g|gif|heic|webp|tiff?|bmp)$", options: [.regularExpression, .caseInsensitive]) != nil
    }

    /// The text a capture holds until recognition finishes (the strip shows it). Never a name.
    static let pendingTexts = ["（正在识别…）", "(Recognizing…)"]

    /// Preset requests the card's ▾ chips put in the note, both languages (and the older "… this" wording).
    /// A note made only of these says nothing about the content, so it never names a tray.
    static let intentPairs = [("总结一下", "Summarize"), ("解释一下", "Explain"), ("翻译成中文", "Translate into English"), ("找出处", "Find the source")]
    static let intentWords: Set<String> = Set(intentPairs.flatMap { [$0.0, $0.1] } + ["Summarize this", "Explain this", "Translate this into English", "Find the source of this"]).reduce(into: []) { $0.insert($1.lowercased()) }

    /// The part of a note that may name a tray: what the user typed, without the chip requests.
    static func namingNote(_ note: String) -> String {
        note.components(separatedBy: CharacterSet(charactersIn: "；;，,\n"))
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty && !intentWords.contains($0.lowercased()) }
            .joined(separator: " ")
    }

    /// The first chip request in a note, as it was picked ("Summarize", "总结一下"); "" if none.
    static func chip(_ note: String) -> String {
        note.components(separatedBy: CharacterSet(charactersIn: "；;，,\n"))
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .first { intentWords.contains($0.lowercased()) } ?? ""
    }

    /// "Summarize：原来已经换好了…": the chip, then the first words of the recognized text (Casey, 2026-12-15).
    /// The text part is shorter (20 characters) so the whole name stays readable.
    static func chipName(_ c: Capture) -> String {
        let k = chip(c.note), w = words(c.text, max: 20)
        return k.isEmpty || w.isEmpty ? "" : k + "：" + w
    }

    /// The first few words of a note or recognized text: about 6 words, at most 30 characters.
    /// "" for the placeholder shown while the text is still being recognized.
    static func words(_ s: String, max: Int = 30) -> String {
        if pendingTexts.contains(s.trimmingCharacters(in: .whitespacesAndNewlines)) { return "" }
        let line = s.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }.first { !$0.isEmpty } ?? ""
        var t = line.split(separator: " ", omittingEmptySubsequences: true).prefix(6).joined(separator: " ")
        if t.count > max {
            var cut = String(t.prefix(max))
            // English: end on a whole word rather than "the t…"
            if let sp = cut.lastIndex(of: " "), !t[cut.endIndex...].hasPrefix(" ") { cut = String(cut[..<sp]) }
            t = cut.trimmingCharacters(in: .whitespaces) + "…"
        }
        return t
    }

    /// The tray's name and where it came from: the window title when it says something;
    /// otherwise the words typed in the note, then chip + first words, then the first words of the recognized text, then app name + time.
    static func name(_ c: Capture, at d: Date) -> (title: String, from: String?) {
        if !isWeakTitle(c.windowTitle, app: c.app) { return (cleanTitle(c.windowTitle), nil) }
        let n = words(namingNote(c.note)); if !n.isEmpty { return (n, "note") }
        let k = chipName(c); if !k.isEmpty { return (k, "chip") }
        let w = words(c.text); if !w.isEmpty { return (w, "text") }
        return ("\(c.app.isEmpty ? L("未知来源", "Unknown source") : c.app) \(fmt("HH:mm", d))", "app")
    }

    static func baseTitle(_ c: Capture, at d: Date) -> String { name(c, at: d).title }

    /// App + window title: known the moment a capture is made (URL and file path arrive later).
    static func sourceKey(_ c: Capture) -> String { c.app + "|" + cleanTitle(c.windowTitle) }

    /// "2026-12-07 · How to fix your entire life in 1 day 等 3 个来源"
    static func autoTitle(_ m: TrayMeta) -> String {
        var t = "\(day(m.created)) · \(m.baseTitle)"
        if m.sources.count > 1 { t += L(" 等 \(m.sources.count) 个来源", " and \(m.sources.count - 1) more") }
        return t
    }

    /// A title made safe as a folder name; " 2", " 3" … when the name is taken.
    static func freeFolder(for title: String, keeping current: URL? = nil) -> URL {
        var name = title.replacingOccurrences(of: "[/:\\\\\\n\\r\\t]", with: " ", options: .regularExpression)
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: CharacterSet(charactersIn: " ."))
        if name.count > 70 { name = String(name.prefix(70)).trimmingCharacters(in: .whitespaces) }
        if name.isEmpty { name = fmt("yyyy-MM-dd HHmmss", Date()) }
        var url = root.appendingPathComponent(name)
        var i = 2
        while url.path != current?.path && FileManager.default.fileExists(atPath: url.path) {
            url = root.appendingPathComponent("\(name) \(i)"); i += 1
        }
        return url
    }

    // MARK: markdown

    static func render(_ c: Capture) -> String {
        var head = "## \(L("材料", "Item")) \(c.n) · \(c.app.isEmpty ? L("未知来源", "Unknown source") : c.app)"
        if !c.windowTitle.isEmpty { head += " · \(c.windowTitle)" }
        var lines = [head]
        let page = c.pdfPage.map { TrayStore.pageSuffix($0, label: c.pdfLabel) } ?? ""
        if let u = c.url { lines.append(L("来源：", "Source: ") + u + (c.filePath == nil ? page : "")) }
        if let j = c.jumpLink { lines.append(L("跳到原文：", "Jump to passage: ") + j) }
        if let f = c.filePath { lines.append(L("文件：", "File: ") + f + page) }
        if !c.shot.isEmpty { lines.append(L("截图：", "Screenshot: ") + c.shot) }   // phone notes have none
        if c.imageFirst { lines.append(L(TrayStore.imageFirstMarks[0], TrayStore.imageFirstMarks[1])) }
        lines.append("")
        if c.text.isEmpty {
            lines.append(L("> （没认出文字，请看截图）", "> (No text recognized; see the screenshot)"))
        } else {
            lines += c.text.components(separatedBy: "\n").map { $0.isEmpty ? ">" : "> " + $0 }
        }
        lines.append("")
        lines.append((L("批注：", "Note: ") + c.note.trimmingCharacters(in: .whitespacesAndNewlines)).trimmingCharacters(in: .whitespaces))
        return lines.joined(separator: "\n")
    }

    /// " 第 12 页" / ", page 12", after a PDF's path or URL. With a different printed number:
    /// " 第 15 页（书上印的第 1 页）" / ", page 15 (printed page 1)".
    static func pageSuffix(_ n: Int, label: String? = nil) -> String {
        guard let l = label, !l.isEmpty, l != String(n) else { return L(" 第 \(n) 页", ", page \(n)") }
        return L(" 第 \(n) 页（书上印的第 \(l) 页）", ", page \(n) (printed page \(l))")
    }
    /// Matches that suffix at the end of a line; group 1/3 = page, group 2/4 = printed label.
    static let pageSuffixPattern = " 第 (\\d+) 页(?:（书上印的第 (.+?) 页）)?$|, page (\\d+)(?: \\(printed page (.+?)\\))?$"

    /// A "文件：/…/a.pdf 第 12 页" / "File: /…/a.pdf, page 12" line (any language, maybe with the printed
    /// page after it), for the tray window's link.
    static func pdfLink(in line: String) -> PDFLink? {
        for prefix in ["文件：", "File: "] where line.hasPrefix(prefix) {
            let rest = String(line.dropFirst(prefix.count))
            guard let (at, page, label) = pageSuffix(in: rest) else { return nil }
            let path = String(rest[..<at])
            guard path.lowercased().hasSuffix(".pdf") else { return nil }
            return PDFLink(path: path, page: page, label: label)
        }
        return nil
    }

    /// Where the page suffix starts in `s`, the page, and the printed label if any.
    static func pageSuffix(in s: String) -> (String.Index, Int, String?)? {
        guard let re = try? NSRegularExpression(pattern: pageSuffixPattern),
              let m = re.firstMatch(in: s, range: NSRange(s.startIndex..., in: s)),
              let whole = Range(m.range, in: s) else { return nil }
        func group(_ i: Int) -> String? { Range(m.range(at: i), in: s).map { String(s[$0]) } }
        guard let page = (group(1) ?? group(3)).flatMap(Int.init) else { return nil }
        return (whole.lowerBound, page, group(2) ?? group(4))
    }

    static let imageFirstMarks = ["⚠ 这段以截图为准", "⚠ Read the screenshot for this one"]

    /// Captures marked image-first in a tray's markdown, with their screenshot paths.
    static func imageFirstCaptures(_ text: String) -> [(n: Int, shot: String)] {
        var out: [(Int, String)] = []
        var n = 0, shot = ""
        for line in text.components(separatedBy: "\n") {
            if line.hasPrefix("## ") {
                n = line.range(of: "^## (?:材料|Item) (\\d+) · ", options: .regularExpression).flatMap { Int(line[$0].filter(\.isNumber)) } ?? 0
                shot = ""
            } else if line.hasPrefix("截图：") || line.hasPrefix("Screenshot: ") {
                shot = String(line.drop(while: { $0 != "：" && $0 != ":" }).dropFirst()).trimmingCharacters(in: .whitespaces)
            } else if n > 0 && imageFirstMarks.contains(line.trimmingCharacters(in: .whitespaces)) {
                out.append((n, shot))
            }
        }
        return out
    }

    static func emptyDoc(title: String) -> String { "# \(title)\n\n\(askHeading)\n" }

    /// Replaces the first "# " line.
    static func setHeading(_ text: String, _ title: String) -> String {
        var lines = text.components(separatedBy: "\n")
        if let i = lines.firstIndex(where: { $0.hasPrefix("# ") }) { lines[i] = "# \(title)" }
        else { lines.insert(contentsOf: ["# \(title)", ""], at: 0) }
        return lines.joined(separator: "\n")
    }

    /// New material goes above "## 我的要求".
    static func insertBeforeAsk(_ text: String, _ block: String) -> String {
        let s = text as NSString
        let found = askHeadings.map { s.range(of: "\n" + $0).location }.filter { $0 != NSNotFound }.min()
        let at = found ?? s.length
        var before = s.substring(to: at)
        while before.hasSuffix("\n") { before.removeLast() }
        let after = s.substring(from: at)
        return before + "\n\n" + block + "\n" + (after.isEmpty ? "" : after)
    }

    static func handoffLine(_ file: URL, sent: Int = 0, count: Int = 0) -> String {
        let line = L("请读这个材料盘，里面每段材料的截图路径也一并看一下：", "Please read this tray, and look at each item's screenshot too: ") + file.path
        guard let note = sentNote(sent: sent, count: count) else { return line }
        return line + L("。", ". ") + note
    }

    /// When a tray went on after a hand-off: which items the agent has seen already.
    static func sentNote(sent: Int, count: Int) -> String? {
        guard sent > 0, count > sent else { return nil }
        let old = sent == 1 ? L("第 1 段", "Item 1 was") : L("第 1–\(sent) 段", "Items 1–\(sent) were")
        return L("\(old)之前已经交过，作为上下文就行；这次只处理第 \(sent + 1) 段起新加的，也只看这些段的截图。",
                 "\(old) handed off before; treat them as context. This time, work only on item \(sent + 1) onward, and look only at their screenshots.")
    }

    // MARK: disk

    static func info(_ dir: URL) -> TrayInfo? {
        let fm = FileManager.default
        let file = dir.appendingPathComponent(fileName)
        guard fm.fileExists(atPath: file.path) else { return nil }
        var meta = TrayMeta()
        let dec = JSONDecoder(); dec.dateDecodingStrategy = .iso8601
        if let d = try? Data(contentsOf: dir.appendingPathComponent("tray.json")), let m = try? dec.decode(TrayMeta.self, from: d) {
            meta = m
        } else {   // no tray.json: fall back to what the files say
            let mod = (try? fm.attributesOfItem(atPath: file.path))?[.modificationDate] as? Date ?? Date()
            meta.title = dir.lastPathComponent; meta.created = mod; meta.lastCapture = mod
        }
        return TrayInfo(dir: dir, meta: meta, fetched: fm.fileExists(atPath: dir.appendingPathComponent("fetched").path))
    }

    /// All trays, the most recently used first.
    static func list() -> [TrayInfo] {
        let dirs = (try? FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)) ?? []
        return dirs.compactMap(info).sorted { $0.meta.lastCapture > $1.meta.lastCapture }
    }

    /// By folder name, exact title, or a piece of either. nil or "" = the latest tray.
    static func find(_ name: String?) -> TrayInfo? {
        let all = list()
        guard let q = name?.trimmingCharacters(in: .whitespaces), !q.isEmpty, q != "latest" else { return all.first }
        return all.first { $0.dir.lastPathComponent == q || $0.meta.title == q }
            ?? all.first { $0.dir.lastPathComponent.localizedCaseInsensitiveContains(q) || $0.meta.title.localizedCaseInsensitiveContains(q) }
    }

    static func markFetched(_ dir: URL, at d: Date = Date()) {
        try? ISO8601DateFormatter().string(from: d).write(to: dir.appendingPathComponent("fetched"), atomically: true, encoding: .utf8)
    }
    static func clearFetched(_ dir: URL) {
        try? FileManager.default.removeItem(at: dir.appendingPathComponent("fetched"))
    }

    /// The user handed this tray to an agent (Hand to AI, or copied its hand-off line or text).
    /// Like `fetched`, it does not close the tray: the next capture joins it and the items so far count as sent.
    static func markHandedOff(_ dir: URL, at d: Date = Date()) {
        try? ISO8601DateFormatter().string(from: d).write(to: dir.appendingPathComponent("handed-off"), atomically: true, encoding: .utf8)
    }

    // MARK: search (read-only, for the MCP tool search_trays)

    struct SearchHit {
        var tray: String       // the tray's title (or folder name)
        var file: URL
        var date: Date
        var capture: Int       // 0 = the match is in the tray's title or request, not in a capture
        var source: String     // URL, file path, or "App · window title"
        var snippet: String
    }

    /// Case-insensitive search over every tray.md (and the older baskets/*/basket.md), newest first.
    static func search(_ query: String, limit: Int = 20) -> [SearchHit] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return [] }
        let fm = FileManager.default
        var files: [(URL, Date)] = []
        for (dir, name) in [(root, fileName), (root.deletingLastPathComponent().appendingPathComponent("baskets"), "basket.md")] {
            for d in (try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)) ?? [] {
                let f = d.appendingPathComponent(name)
                guard fm.fileExists(atPath: f.path) else { continue }
                let date = info(d)?.meta.lastCapture
                    ?? (try? fm.attributesOfItem(atPath: f.path))?[.modificationDate] as? Date ?? .distantPast
                files.append((f, date))
            }
        }
        var hits: [SearchHit] = []
        for (f, date) in files.sorted(by: { $0.1 > $1.1 }) {
            guard let text = try? String(contentsOf: f, encoding: .utf8) else { continue }
            hits += searchDoc(text, q, file: f, date: date)
            if hits.count >= limit { break }
        }
        return Array(hits.prefix(limit))
    }

    /// One hit per matching capture block (and one for the title / request part).
    static func searchDoc(_ text: String, _ q: String, file: URL, date: Date) -> [SearchHit] {
        let lines = text.components(separatedBy: "\n")
        let title = lines.first { $0.hasPrefix("# ") }.map { String($0.dropFirst(2)) } ?? file.deletingLastPathComponent().lastPathComponent
        // Split into blocks at "## " headings; a capture heading is "## 材料 N · …" / "## Item N · …".
        var blocks: [(n: Int, head: String, body: [String])] = [(0, "", [])]
        for line in lines {
            if line.hasPrefix("## ") {
                let m = line.range(of: "^## (?:材料|Item) (\\d+) · ", options: .regularExpression)
                let n = m.flatMap { Int(line[$0].filter(\.isNumber)) } ?? 0
                blocks.append((n, line, []))
            } else {
                blocks[blocks.count - 1].body.append(line)
            }
        }
        var out: [SearchHit] = []
        var titleHit = title.range(of: q, options: [.caseInsensitive, .diacriticInsensitive]) != nil
        for b in blocks {
            let all = [b.head] + b.body
            guard let line = all.first(where: { $0.range(of: q, options: [.caseInsensitive, .diacriticInsensitive]) != nil }) else { continue }
            if b.n == 0 { titleHit = true; continue }
            out.append(SearchHit(tray: title, file: file, date: date, capture: b.n, source: source(b.head, b.body), snippet: snippet(line, q)))
        }
        if titleHit {
            out.insert(SearchHit(tray: title, file: file, date: date, capture: 0, source: "",
                                 snippet: snippet(title.range(of: q, options: .caseInsensitive) != nil ? title : (lines.first { $0.range(of: q, options: .caseInsensitive) != nil } ?? title), q)), at: 0)
        }
        return out
    }

    static func source(_ head: String, _ body: [String]) -> String {
        for prefix in ["来源：", "Source: ", "文件：", "File: "] {
            if let l = body.first(where: { $0.hasPrefix(prefix) }) { return String(l.dropFirst(prefix.count)) }
        }
        // "## 材料 1 · App · Window title" -> "App · Window title"
        return head.replacingOccurrences(of: "^## (?:材料|Item) \\d+ · ", with: "", options: .regularExpression)
    }

    /// The matching line, without the quote marker, cut to about 60 characters on each side of the match.
    static func snippet(_ line: String, _ q: String) -> String {
        var l = line.trimmingCharacters(in: .whitespaces)
        if l.hasPrefix("> ") { l = String(l.dropFirst(2)) }
        guard let r = l.range(of: q, options: [.caseInsensitive, .diacriticInsensitive]) else { return String(l.prefix(120)) }
        let start = l.index(r.lowerBound, offsetBy: -60, limitedBy: l.startIndex) ?? l.startIndex
        let end = l.index(r.upperBound, offsetBy: 60, limitedBy: l.endIndex) ?? l.endIndex
        return (start > l.startIndex ? "…" : "") + l[start..<end] + (end < l.endIndex ? "…" : "")
    }
}

/// The tray the app is filling. `text` is the truth: the tray window edits it freely,
/// and captures are spliced in as rendered blocks.
final class Tray {
    private(set) var dir: URL
    private(set) var meta: TrayMeta
    var text: String
    private var rendered: [Int: String] = [:]   // block of capture n as last written, for later changes
    private var captures: [Int: Capture] = [:]  // captures added since the app started
    func capture(_ n: Int) -> Capture? { captures[n] }
    var file: URL { dir.appendingPathComponent(TrayStore.fileName) }
    var isFetched: Bool { FileManager.default.fileExists(atPath: dir.appendingPathComponent("fetched").path) }
    var isHandedOff: Bool { FileManager.default.fileExists(atPath: dir.appendingPathComponent("handed-off").path) }

    /// A new tray, named after its first capture.
    init(first c: Capture, now: Date = Date()) {
        var m = TrayMeta()
        m.created = now; m.lastCapture = now
        (m.baseTitle, m.nameFrom) = TrayStore.name(c, at: now)
        m.title = TrayStore.autoTitle(m)
        meta = m
        dir = TrayStore.freeFolder(for: m.title)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        text = TrayStore.emptyDoc(title: m.title)
        save()
    }

    /// An existing tray from disk.
    init?(opening info: TrayInfo) {
        guard let t = try? String(contentsOf: info.file, encoding: .utf8) else { return nil }
        dir = info.dir; meta = info.meta; text = t
    }

    /// A capture now starts a new tray: none for 2 hours. (Hand-offs and agent fetches no longer close a tray.)
    func isStale(now: Date = Date()) -> Bool {
        now.timeIntervalSince(meta.lastCapture) > TrayStore.idleLimit
    }

    /// Where the screenshot of the next capture goes.
    var nextShot: URL { dir.appendingPathComponent("\(meta.count + 1).png") }

    /// Adds a capture (its `n` and `shot` are filled in here) and returns it.
    /// `withShot: false` for text without a screenshot (notes saved from a phone AI).
    @discardableResult
    func add(_ capture: Capture, now: Date = Date(), withShot: Bool = true) -> Capture {
        var c = capture
        c.shot = withShot ? nextShot.path : ""
        meta.count += 1
        c.n = meta.count
        meta.lastCapture = now
        let key = TrayStore.sourceKey(c)
        if !meta.sources.contains(key) { meta.sources.append(key) }
        meta.lastSource = key
        betterName(from: c)
        if !meta.titleEdited { meta.title = TrayStore.autoTitle(meta) }
        let block = TrayStore.render(c)
        rendered[c.n] = block
        captures[c.n] = c
        text = TrayStore.setHeading(TrayStore.insertBeforeAsk(text, block), meta.title)
        save()
        return c
    }

    /// Changes capture n (recognized text arriving, a note or a text fix from the card) and rewrites its block.
    /// false when the block is no longer there as written (edited by hand in the tray window).
    @discardableResult
    func modify(_ n: Int, _ change: (inout Capture) -> Void) -> Bool {
        guard var c = captures[n] else { return false }
        change(&c)
        captures[n] = c
        let renamed = betterName(from: c)
        if renamed { text = TrayStore.setHeading(text, meta.title) }
        guard let old = rendered[n], let r = text.range(of: old, options: .backwards) else {
            if renamed { save() }
            return false
        }
        let block = TrayStore.render(c)
        guard block != old else { if renamed { save() }; return true }
        text.replaceSubrange(r, with: block)
        rendered[n] = block
        save()
        return true
    }

    /// A tray named after its app + time (or after recognized words) takes a better name when one arrives:
    /// app + time < recognized words < chip + words of the first capture < words typed in a note.
    /// A name the user typed is never touched.
    /// Only the name and heading change; the folder keeps its first name (screenshots are being written there).
    @discardableResult
    private func betterName(from c: Capture) -> Bool {
        guard !meta.titleEdited, var from = meta.nameFrom else { return false }
        if TrayStore.pendingTexts.contains(meta.baseTitle) { from = "app" }   // named after the placeholder (before this fix)
        var firstOnly = false   // a tray named after a chip alone (before this fix) takes the first capture's words
        if from == "note", TrayStore.namingNote(meta.baseTitle).isEmpty { from = "app"; firstOnly = true }
        guard from != "note" else { return false }
        let note = TrayStore.words(TrayStore.namingNote(c.note)), words = TrayStore.words(c.text)
        let chip = c.n <= 1 ? TrayStore.chipName(c) : ""   // only the first capture's chip names the tray
        if !note.isEmpty { meta.baseTitle = note; meta.nameFrom = "note" }
        else if !chip.isEmpty, from != "chip" || chip != meta.baseTitle { meta.baseTitle = chip; meta.nameFrom = "chip" }
        else if from == "app", !words.isEmpty, !firstOnly || c.n <= 1 { meta.baseTitle = words; meta.nameFrom = "text" }
        else { return false }
        meta.title = TrayStore.autoTitle(meta)
        return true
    }

    /// The user's own title: heading and folder follow it. Empty = back to the automatic name.
    func rename(_ newTitle: String) {
        let t = newTitle.replacingOccurrences(of: "\n", with: " ").trimmingCharacters(in: .whitespaces)
        meta.titleEdited = !t.isEmpty
        meta.title = t.isEmpty ? TrayStore.autoTitle(meta) : t
        text = TrayStore.setHeading(text, meta.title)
        let target = TrayStore.freeFolder(for: meta.title, keeping: dir)
        if target.path != dir.path, (try? FileManager.default.moveItem(at: dir, to: target)) != nil {
            // Screenshot paths inside the text follow the folder.
            text = text.replacingOccurrences(of: dir.path + "/", with: target.path + "/")
            for (n, b) in rendered { rendered[n] = b.replacingOccurrences(of: dir.path + "/", with: target.path + "/") }
            for n in captures.keys { captures[n]!.shot = captures[n]!.shot.replacingOccurrences(of: dir.path + "/", with: target.path + "/") }
            dir = target
        }
        save()
    }

    /// Tests only: a name as an older build would have saved it.
    func forceNameForTest(_ base: String, from: String?) { meta.baseTitle = base; meta.nameFrom = from; meta.title = TrayStore.autoTitle(meta) }

    var wasSent: Bool { isHandedOff || isFetched }

    /// Before the next capture joins a tray that was handed off or fetched: what is in it so far counts as sent,
    /// so the next hand-off line tells the agent which items are new.
    func reopenAfterSend() {
        meta.sentCount = meta.count
        TrayStore.clearFetched(dir)
        try? FileManager.default.removeItem(at: dir.appendingPathComponent("handed-off"))
        save()
    }

    /// Reopened from the menu: captures go here again.
    func reopen(now: Date = Date()) {
        if wasSent { meta.sentCount = meta.count }
        TrayStore.clearFetched(dir)
        try? FileManager.default.removeItem(at: dir.appendingPathComponent("handed-off"))
        meta.lastCapture = now
        save()
    }

    func save() {
        try? text.write(to: file, atomically: true, encoding: .utf8)
        let enc = JSONEncoder(); enc.dateEncodingStrategy = .iso8601; enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let d = try? enc.encode(meta) { try? d.write(to: dir.appendingPathComponent("tray.json"), options: .atomic) }
    }
}
