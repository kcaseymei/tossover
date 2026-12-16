// Turns raw OCR lines into tidy text: one paragraph per line, "- " bullets,
// mid-sentence line breaks joined, stray icons and cut-off rows dropped.
import Foundation
import CoreGraphics

struct OCRLine {
    var text: String
    var box: CGRect      // Vision normalized box, origin bottom-left
    var confidence: Float
}

/// How much of a capture the recognized text covers, to tell prose from a chart, formula or diagram.
/// Measured on real captures (2026-12-07): text pages cover 0.13–0.66 of the box; charts,
/// diagrams and table images 0.01–0.03 with labels scattered over it. Vision rates Chinese prose
/// only 0.44–0.75, so confidence alone flags only text it could barely read.
struct OCRStats {
    var lines = 0
    var chars = 0
    var coverage = 0.0     // summed line boxes / whole box
    var confidence = 0.0   // average per character

    static let sparseCoverage = 0.08
    static let lowConfidence = 0.35

    init(lines: Int, chars: Int, coverage: Double, confidence: Double) {
        self.lines = lines; self.chars = chars; self.coverage = coverage; self.confidence = confidence
    }

    init(_ ocr: [OCRLine]) {
        var weighted = 0.0
        for l in ocr {
            lines += 1
            chars += l.text.count
            coverage += Double(l.box.width * l.box.height)
            weighted += Double(l.confidence) * Double(l.text.count)
        }
        confidence = chars > 0 ? weighted / Double(chars) : 0
    }

    /// The agent should look at the screenshot rather than trust the text.
    var imageFirst: Bool {
        chars == 0                                              // a formula, a photo, a picture of text Vision missed
            || (lines >= 3 && coverage < Self.sparseCoverage)   // labels scattered over a chart, diagram or table image
            || confidence < Self.lowConfidence                  // text Vision could barely read
    }
}

enum Formatter {
    static let bulletRegex = try! NSRegularExpression(pattern: #"^\s*(?:[•·●○◦▪■▫◆◇►▸‣⁃。]|[-*+o](?=\s))\s*"#)
    static let numberRegex = try! NSRegularExpression(pattern: #"^\s*(?:\d{1,2}|[一二三四五六七八九十]{1,2})[.、．)）]\s*"#)
    static let sentenceEnd: Set<Character> = ["。", "！", "？", "!", "?", "：", ":", "”", "」", "』", "；", ";", "…"]

    /// aspect = image width / height, so line heights can be compared with x positions.
    static let loneMarkerRegex = try! NSRegularExpression(pattern: #"^\s*(?:[•·●○◦▪■▫◆◇►▸‣⁃\-*]|(?:\d{1,2}|[一二三四五六七八九十]{1,2})[.、．)）])\s*$"#)

    /// Vision often reads the numbers of a list as their own column ("1." "2." … then the texts).
    /// Puts each lone marker back in front of the text on the same row.
    static func attachMarkers(_ raw: [OCRLine]) -> [OCRLine] {
        var lines = raw
        var drop = Set<Int>()
        for (i, m) in raw.enumerated() where match(loneMarkerRegex, m.text) {
            var best: Int?
            for (j, l) in raw.enumerated() where j != i && !match(loneMarkerRegex, l.text) {
                guard l.box.minX >= m.box.maxX - 0.005, l.box.midY > m.box.minY, l.box.midY < m.box.maxY else { continue }
                if best == nil || l.box.minX < raw[best!].box.minX { best = j }
            }
            guard let j = best else { continue }
            lines[j].text = m.text.trimmingCharacters(in: .whitespaces) + " " + lines[j].text
            lines[j].box = lines[j].box.union(m.box)
            drop.insert(i)
        }
        return lines.enumerated().filter { !drop.contains($0.offset) }.map { $0.element }
    }

    /// The top candidate, unless it has a ")" with no "(" before it and a candidate about as sure is the same
    /// text with that "(" put back ("Power BI DAX)" → "Power BI (DAX)"). A "(" or ")" carried over from the line
    /// before or after is left alone.
    static func pickCandidate(_ cands: [String], confidences: [Float]) -> String {
        guard let top = cands.first else { return "" }
        func strayClose(_ s: String) -> Bool {
            var open = 0
            for ch in s { if "(（".contains(ch) { open += 1 } else if ")）".contains(ch) { if open == 0 { return true }; open -= 1 } }
            return false
        }
        guard strayClose(top) else { return top }
        for (i, alt) in cands.enumerated().dropFirst() where !strayClose(alt) && alt.count == top.count + 1
            && confidences[0] - confidences[i] < 0.05 {
            if let k = alt.firstIndex(where: { "(（".contains($0) }), alt[..<k] + alt[alt.index(after: k)...] == top { return alt }
        }
        return top
    }

    static func format(_ input: [OCRLine], aspect: CGFloat = 1) -> String {
        let raw = attachMarkers(input)
        let allHeights = raw.map { $0.box.height }.sorted()
        let typical = allHeights.isEmpty ? 0 : allHeights[allHeights.count / 2]
        // 1. Drop noise: very unsure lines, lone non-CJK characters (icons read as "G"),
        //    and shaky lines cut off at the top/bottom edge of the selection.
        let lines = raw.filter { l in
            let t = l.text.trimmingCharacters(in: .whitespaces)
            if t.isEmpty || l.confidence < 0.3 { return false }
            if t.count == 1 && !isCJK(t.first!) { return false }
            // A row sliced by the selection edge comes out short and garbled.
            let atEdge = l.box.minY < 0.03 || l.box.maxY > 0.97
            if atEdge && l.box.height < 0.75 * typical { return false }
            return true
        }
        guard !lines.isEmpty else { return "" }

        let heights = lines.map { $0.box.height }.sorted()
        let h = heights[heights.count / 2]
        let hx = h / max(aspect, 0.01)   // line height in x units
        let maxRight = lines.map { $0.box.maxX }.max()!

        var paras: [String] = []
        for (i, line) in lines.enumerated() {
            var text = cleanup(line.text)
            let isBullet = match(bulletRegex, text)
            let isNumbered = match(numberRegex, text)
            if isBullet { text = "- " + replace(bulletRegex, in: text, with: "") }

            var newPara = i == 0 || isBullet || isNumbered
            if !newPara {
                let prev = lines[i - 1]
                let gap = prev.box.minY - line.box.maxY
                let prevShort = prev.box.maxX < maxRight - 2.5 * hx   // previous line stopped early
                let prevText = paras.last ?? ""
                let prevEnded = prevText.last.map { sentenceEnd.contains($0) } ?? true
                if gap > 0.9 * h || gap < -0.5 * h { newPara = true }   // blank line, or a new column
                else if prevShort && prevEnded { newPara = true }
                else if prevShort && prev.box.maxX < maxRight - 4 * hx { newPara = true }
                // A right-aligned date or label ("Apr 2026 - Present" beside a job title) is not wrapped text:
                // the next line starts far to its left (Casey, 2026-12-15).
                else if prev.box.minX > line.box.minX + 0.3 { newPara = true }
            }
            if newPara { paras.append(text) } else { paras[paras.count - 1] = join(paras.last!, text) }
        }
        return paras.map(chinesePunctuation).joined(separator: "\n")
    }

    // In a mostly-Chinese paragraph, turn half-width punctuation into Chinese punctuation.
    // Leaves URLs, numbers (1,000 / 3.14 / 12:30), and English-only paragraphs alone.
    static func chinesePunctuation(_ p: String) -> String {
        // Keep URLs and e-mail addresses untouched: swap them out, then back in.
        var kept: [String] = []
        var t = p
        let urlRegex = try! NSRegularExpression(pattern: #"(?:https?://|www\.)[^\s\p{Han}，。]+|[\w.+-]+@[\w-]+\.[\w.]+"#)
        for m in urlRegex.matches(in: p, range: NSRange(p.startIndex..., in: p)).reversed() {
            let r = Range(m.range, in: t)!
            kept.insert(String(t[r]), at: 0)
            t.replaceSubrange(r, with: "\u{E000}\(kept.count - 1)\u{E001}")
        }
        // Placeholders were inserted back to front, so renumber in order.
        kept.reverse()
        // Only for mostly-Chinese text (URLs not counted).
        let han = t.unicodeScalars.filter { (0x4E00...0x9FFF).contains($0.value) }.count
        let latin = t.unicodeScalars.filter { CharacterSet.letters.contains($0) && $0.isASCII }.count
        guard han >= 4, Double(han) >= 0.4 * Double(han + latin) else { return p }

        let rules: [(String, String)] = [
            (#"(?<!\d),|,(?!\d)"#, "，"),            // not 1,000
            (#";"#, "；"),
            (#"(?<!\d):|:(?!\d)"#, "："),            // not 12:30
            (#"!"#, "！"),
            (#"\?"#, "？"),
            (#"\((?=[^()]*\p{Han})"#, "（"),         // brackets around Chinese text
            (#"(?<=\p{Han}[^()]{0,40})\)"#, "）"),
            (#"(?<=\p{Han})\.(?!\d)"#, "。"),         // full stop right after Chinese
        ]
        for (pattern, rep) in rules {
            t = t.replacingOccurrences(of: pattern, with: rep, options: .regularExpression)
        }
        // Chinese punctuation never needs spaces around it.
        t = t.replacingOccurrences(of: #" *([，。；：！？（）]) *"#, with: "$1", options: .regularExpression)
        for (i, s) in kept.enumerated() { t = t.replacingOccurrences(of: "\u{E000}\(i)\u{E001}", with: s) }
        return t
    }

    // Fixes OCR slips that show up often in Chinese text.
    static func cleanup(_ s: String) -> String {
        var t = s.trimmingCharacters(in: .whitespaces)
        // "Al" read for "AI" (lower-case L): only when it stands alone.
        t = t.replacingOccurrences(of: #"(?<![A-Za-z])Al(?![A-Za-z])"#, with: "AI", options: .regularExpression)
        // "⌘Q" read as "8Q" or "°Q" (Casey, 2026-12-14). Only for Q and Z (8V, 8W are volts and watts) standing alone and followed by
        // Chinese ("然后 8Q 退出"), so "8K"、"25°C"、"8V 电池" and model names stay as they are.
        t = t.replacingOccurrences(of: #"(?<![^\s\p{Han}，。：；（、“])(?:8|°|3[68])([QZ])(?=\s*\p{Han})"#, with: "⌘$1", options: .regularExpression)
        // "⌃⌥V" read as "^CV" and "⌃V" as "^V" (Casey, 2026-12-15; Claude app, dark UI): only a capital key letter right
        // after "^", standing alone and followed by Chinese, as with ⌘ above. So "x^2", "^C" in terminal output and
        // "A^B" stay. A space goes back between the shortcut and the Chinese after it.
        t = t.replacingOccurrences(of: #"(?<![^\s\p{Han}，。：；（、“])\^C([A-Z])(?=\s*\p{Han})"#, with: "⌃⌥$1", options: .regularExpression)
        t = t.replacingOccurrences(of: #"(?<![^\s\p{Han}，。：；（、“])\^([A-Z])(?=\s*\p{Han})"#, with: "⌃$1", options: .regularExpression)
        t = t.replacingOccurrences(of: #"(?<=⌃)(⌥?[A-Z])(?=\p{Han})"#, with: "$1 ", options: .regularExpression)
        // ".." or "..." right after Chinese is an ellipsis read as dots ("全部托盘…" → "盘..").
        t = t.replacingOccurrences(of: #"(?<=\p{Han})\.{2,3}(?!\.)"#, with: "…", options: .regularExpression)
        // Stray spaces between Chinese characters.
        t = t.replacingOccurrences(of: #"(?<=\p{Han}) +(?=\p{Han})"#, with: "", options: .regularExpression)
        return t
    }

    static func join(_ a: String, _ b: String) -> String {
        guard let l = a.last, let f = b.first else { return a + b }
        if l == "-" && f.isLetter && !isCJK(f) { return String(a.dropLast()) + b }   // hyphenated word
        if (l.isLetter || l.isNumber || l == "," || l == "." ) && !isCJK(l) && !isCJK(f) { return a + " " + b }
        return a + b
    }

    static func isCJK(_ c: Character) -> Bool {
        c.unicodeScalars.contains { (0x4E00...0x9FFF).contains($0.value) || (0x3400...0x4DBF).contains($0.value) || (0x3000...0x303F).contains($0.value) || (0xFF00...0xFFEF).contains($0.value) }
    }
    static func match(_ r: NSRegularExpression, _ s: String) -> Bool {
        r.firstMatch(in: s, range: NSRange(s.startIndex..., in: s)) != nil
    }
    static func replace(_ r: NSRegularExpression, in s: String, with w: String) -> String {
        r.stringByReplacingMatches(in: s, range: NSRange(s.startIndex..., in: s), withTemplate: w)
    }
}
