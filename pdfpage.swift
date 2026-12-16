// Which page of a PDF a capture came from: the recognized text is searched in the PDF's own text,
// locally with PDFKit (no network, no AI). No confident match (a scanned PDF, too little text,
// text on two near-identical pages) means no page: never a guess.
// Foundation + PDFKit only, so the tests can run it.
import Foundation
import PDFKit

enum PDFPageFinder {
    /// Letters and digits only, lowercased, compatibility-folded (ﬁ → fi, full-width → ASCII).
    /// Spaces, line breaks, hyphenation, quotes and other punctuation differ between OCR and the
    /// PDF's text layer, so they are left out on both sides.
    static func normalize(_ s: String) -> [Character] {
        let folded = s.precomposedStringWithCompatibilityMapping.lowercased()
        return folded.filter { $0.isLetter || $0.isNumber }.map { $0 }
    }

    static func isHan(_ c: Character) -> Bool { c.unicodeScalars.allSatisfy { (0x3400...0x9FFF).contains($0.value) } }

    /// Overlapping pieces of the recognized text. Chinese packs more meaning per character, so its
    /// pieces are shorter. Overlap means a difference anywhere (two near-identical pages) changes
    /// at least one piece.
    static func probes(_ text: [Character], maxCount: Int = 60) -> [String] {
        guard !text.isEmpty else { return [] }
        let han = text.filter(isHan).count * 2 > text.count
        let len = han ? 6 : 14
        guard text.count >= len * 2 else { return [] }   // too little text to be sure
        let step = max(1, len / 2)
        var starts = Array(stride(from: 0, through: text.count - len, by: step))
        if starts.last != text.count - len { starts.append(text.count - len) }
        if starts.count > maxCount {   // spread evenly over the whole capture
            starts = (0..<maxCount).map { starts[$0 * (starts.count - 1) / (maxCount - 1)] }
        }
        var seen = Set<String>()
        return starts.map { String(text[$0..<$0 + len]) }.filter { seen.insert($0).inserted }
    }

    struct Match: Equatable { var page: Int; var score: Double }

    /// The page (1-based) whose text holds the most pieces, when that is clear:
    /// at least half of the pieces, and more than any other page (a tie means two near-identical
    /// pages and a capture of only their shared part: no page).
    static func bestPage(probes: [String], pages: [String]) -> Match? {
        guard probes.count >= 3 else { return nil }   // a repeated banner collapses to one or two pieces
        let counts = pages.map { page in page.isEmpty ? 0 : probes.reduce(0) { $0 + (page.contains($1) ? 1 : 0) } }
        guard let best = counts.max(), best >= 2 else { return nil }
        let winners = counts.indices.filter { counts[$0] == best }
        guard winners.count == 1 else { return nil }
        let score = Double(best) / Double(probes.count)
        guard score >= 0.5 else { return nil }
        return Match(page: winners[0] + 1, score: score)
    }

    // MARK: the PDF's text, cached for repeated captures from the same file

    private static var cache: [(key: String, pages: [String], labels: [String?])] = []
    private static let lock = NSLock()

    /// Normalized text of each page. Empty strings for pages without a text layer (scans).
    static func pageTexts(_ path: String) -> [String]? { document(path)?.pages }

    /// Each page's text, and its printed label where that differs from its position
    /// ("iii" or "1" on the 4th sheet of a book; nil when the label is just "4" or missing).
    static func document(_ path: String) -> (pages: [String], labels: [String?])? {
        let attrs = try? FileManager.default.attributesOfItem(atPath: path)
        let stamp = "\(path)|\((attrs?[.modificationDate] as? Date)?.timeIntervalSince1970 ?? 0)|\(attrs?[.size] ?? 0)"
        lock.lock()
        if let hit = cache.first(where: { $0.key == stamp }) { lock.unlock(); return (hit.pages, hit.labels) }
        lock.unlock()
        guard let doc = PDFDocument(url: URL(fileURLWithPath: path)), !doc.isLocked else { return nil }
        var pages: [String] = [], labels: [String?] = []
        for i in 0..<doc.pageCount {
            autoreleasepool {
                let p = doc.page(at: i)
                pages.append(String(normalize(p?.string ?? "")))
                let label = p?.label?.trimmingCharacters(in: .whitespaces) ?? ""
                labels.append(label.isEmpty || label == String(i + 1) ? nil : label)
            }
        }
        lock.lock()
        cache.removeAll { $0.key.hasPrefix(path + "|") }
        cache.append((stamp, pages, labels))
        if cache.count > 3 { cache.removeFirst() }   // a few documents, not all of them (RAM)
        lock.unlock()
        return (pages, labels)
    }

    /// PDFKit is not thread-safe: every search runs here, one at a time.
    static let queue = DispatchQueue(label: "tossover.pdfpage", qos: .utility)

    /// The page of `path` that `text` (recognized from a capture) came from, or nil.
    /// Reads the file: call it on `queue` (tests call it directly, on one thread).
    static func page(in path: String, text: String) -> Int? { locate(in: path, text: text)?.page }

    /// The page, and its printed label when that differs from the page's position.
    static func locate(in path: String, text: String) -> (page: Int, label: String?)? {
        guard path.lowercased().hasSuffix(".pdf"), let doc = document(path),
              let m = bestPage(probes: probes(normalize(text)), pages: doc.pages) else { return nil }
        return (m.page, doc.labels[m.page - 1])
    }

    /// A local PDF behind a browser URL ("file:///…/a%20b.pdf#page=3" → "/…/a b.pdf"). Remote PDFs: nil.
    static func localPath(fromURL s: String) -> String? {
        guard let u = URL(string: s), u.isFileURL, u.path.lowercased().hasSuffix(".pdf") else { return nil }
        return u.path
    }

    /// A browser URL of a PDF, local or remote (text-fragment links do not work in PDF viewers).
    static func isPDF(url s: String) -> Bool {
        guard let u = URL(string: s) else { return false }
        return u.path.lowercased().hasSuffix(".pdf")
    }

    /// "file:///…/a.pdf#page=12": the URL without any fragment, then the page.
    static func pageLink(_ url: String, page: Int) -> String {
        let base = url.components(separatedBy: "#").first ?? url
        return base + "#page=\(page)"
    }
}
