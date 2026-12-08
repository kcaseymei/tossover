// Checks for the tray model (naming, markdown, new-tray rules). Run with ./test.sh
import Foundation

Lang.forced = "zh"
var failures = 0
func check(_ ok: Bool, _ what: String, line: Int = #line) {
    if ok { print("ok   \(what)") } else { failures += 1; print("FAIL \(what)  (line \(line))") }
}

let root = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("tossover-test-\(UUID().uuidString)")
setenv("TOSSOVER_ROOT", root.path, 1)
defer { try? FileManager.default.removeItem(at: root) }

let t0 = ISO8601DateFormatter().date(from: "2026-12-07T06:30:00Z")!
let day = TrayStore.day(t0)

// Titles
check(TrayStore.cleanTitle("How to fix your entire life in 1 day - Google Chrome") == "How to fix your entire life in 1 day", "browser name stripped")
check(TrayStore.cleanTitle("Notes — Mozilla Firefox") == "Notes", "firefox stripped")
check(TrayStore.cleanTitle("A - B report.pdf") == "A - B report.pdf", "ordinary dashes kept")

var a = Capture()
a.app = "Google Chrome"; a.windowTitle = "How to fix your entire life in 1 day - Google Chrome"
a.url = "https://example.com/life"; a.jumpLink = "https://example.com/life#:~:text=one,two"
a.text = "First line\n\nSecond paragraph"

let tray = Tray(first: a, now: t0)
let c1 = tray.add(a, now: t0)
check(tray.meta.title == "\(day) · How to fix your entire life in 1 day", "title from first source: \(tray.meta.title)")
check(tray.dir.lastPathComponent == tray.meta.title, "folder uses the title")
check(tray.text.hasPrefix("# \(day) · How to fix your entire life in 1 day\n"), "heading")
check(c1.n == 1 && c1.shot == tray.dir.appendingPathComponent("1.png").path, "screenshot path")
check(tray.text.contains("## 材料 1 · Google Chrome · How to fix"), "material heading")
check(tray.text.contains("来源：https://example.com/life\n跳到原文：https://example.com/life#:~:text=one,two\n截图：\(c1.shot)\n\n> First line\n>\n> Second paragraph\n\n批注：\n"), "block layout")
check(tray.text.hasSuffix("\n\n## 我的要求\n"), "ask section stays last")

// Note from the card
check(tray.modify(1) { $0.note = "这段是重点" }, "note update finds the block")
check(tray.text.contains("批注：这段是重点\n\n## 我的要求"), "note under 批注")
check(tray.modify(1) { $0.text = "First line fixed" } && tray.text.contains("> First line fixed\n\n批注：这段是重点"), "text edit keeps note")
// URL found after the card is already up (recognition and source lookup run in the background)
check(tray.modify(1) { $0.url = "https://example.com/life"; $0.jumpLink = "https://example.com/life#:~:text=x" }
      && tray.text.contains("跳到原文：https://example.com/life#:~:text=x\n截图：") && tray.text.contains("批注：这段是重点"), "late source details keep the note")

// Second capture from the same page, third from another source
var b = a; b.url = "https://example.com/life#part2"; b.text = "more"
tray.add(b, now: t0.addingTimeInterval(60))
check(tray.meta.sources.count == 1 && !tray.meta.title.contains("等"), "same page is one source")
var p = Capture(); p.app = "Preview"; p.windowTitle = "paper.pdf"; p.filePath = "/tmp/paper.pdf"; p.text = "pdf text"
let c3 = tray.add(p, now: t0.addingTimeInterval(120))
check(tray.meta.title == "\(day) · How to fix your entire life in 1 day 等 2 个来源", "several sources: \(tray.meta.title)")
check(tray.text.hasPrefix("# \(tray.meta.title)\n"), "heading follows")
check(tray.text.contains("文件：/tmp/paper.pdf\n截图：\(c3.shot)"), "file path line")
let i2 = (tray.text as NSString).range(of: "## 材料 2").location, i3 = (tray.text as NSString).range(of: "## 材料 3").location
let iAsk = (tray.text as NSString).range(of: "## 我的要求").location
check(i2 < i3 && i3 < iAsk, "materials in order, before the ask")

// Hand edits in the window survive later captures
tray.text += "帮我总结这三段\n"
tray.add(p, now: t0.addingTimeInterval(180))
check(tray.text.hasSuffix("## 我的要求\n帮我总结这三段\n"), "typed request kept at the end")
check(!tray.text.contains("\n\n\n\n"), "no piles of blank lines")

// New-tray rules
check(!tray.isStale(now: t0.addingTimeInterval(180 + 29 * 60)), "29 min: same tray")
check(tray.isStale(now: t0.addingTimeInterval(180 + 31 * 60)), "31 min: new tray")
TrayStore.markFetched(tray.dir)
check(tray.isStale(now: t0.addingTimeInterval(200)), "fetched: new tray")
tray.reopen(now: t0.addingTimeInterval(4000))
check(!tray.isStale(now: t0.addingTimeInterval(4100)), "reopened: usable again")

// No window title
var n = Capture(); n.app = "Finder"
let tray2 = Tray(first: n, now: t0.addingTimeInterval(7200))
tray2.add(n, now: t0.addingTimeInterval(7200))
check(tray2.meta.title == "\(TrayStore.day(t0.addingTimeInterval(7200))) · Finder \(TrayStore.fmt("HH:mm", t0.addingTimeInterval(7200)))", "no title: app + time: \(tray2.meta.title)")
check(tray2.text.contains("> （没认出文字，请看截图）"), "empty text placeholder")

// Same name twice
let tray3 = Tray(first: a, now: t0)
check(tray3.dir.lastPathComponent == "\(day) · How to fix your entire life in 1 day 2", "name clash gets a number: \(tray3.dir.lastPathComponent)")

// Rename: folder, heading and screenshot paths follow
let oldDir = tray.dir
tray.rename("人生重启/笔记")
check(tray.dir.lastPathComponent == "人生重启 笔记" && !FileManager.default.fileExists(atPath: oldDir.path), "folder renamed")
check(tray.text.hasPrefix("# 人生重启/笔记\n") && tray.text.contains("截图：\(tray.dir.path)/1.png") && !tray.text.contains(oldDir.path), "paths rewritten")
tray.add(p, now: t0.addingTimeInterval(300))
check(tray.meta.title == "人生重启/笔记", "own title is not overwritten")
check(tray.modify(3) { $0.note = "after rename" } && tray.text.contains("截图：\(tray.dir.path)/3.png\n\n> pdf text\n\n批注：after rename"), "card edit still works after rename")

// Disk listing (what the MCP server reads)
let all = TrayStore.list()
check(all.count == 3, "three trays on disk")
check(TrayStore.find("人生")?.dir.lastPathComponent == tray.dir.lastPathComponent, "find by part of the name")
check(TrayStore.find(nil)?.dir.lastPathComponent == tray2.dir.lastPathComponent, "latest = most recent capture")
let reread = Tray(opening: TrayStore.find("人生")!)
check(reread?.text == tray.text && reread?.meta.count == 5, "reopened from disk")

// OCR layout: list numbers read as their own column go back in front of their rows
func L(_ t: String, _ x: CGFloat, _ row: Int, w: CGFloat = 0.8) -> OCRLine {
    OCRLine(text: t, box: CGRect(x: x, y: 0.9 - CGFloat(row) * 0.1, width: w, height: 0.06), confidence: 1)
}
let listed = Formatter.format([
    L("1.", 0.02, 1, w: 0.03), L("2.", 0.02, 2, w: 0.03), L("3.", 0.02, 4, w: 0.03),
    L("First item ends here.", 0.08, 1), L("Second item is long and wraps onto", 0.08, 2), L("the next row.", 0.08, 3, w: 0.3),
    L("Third item.", 0.08, 4, w: 0.3),
], aspect: 2)
check(listed == "1. First item ends here.\n2. Second item is long and wraps onto the next row.\n3. Third item.", "list numbers rejoin their rows: \(listed)")
let plain = Formatter.format([L("第一段文字在这里结束。", 0.05, 1), L("第二段。", 0.05, 3, w: 0.3)], aspect: 2)
check(plain == "第一段文字在这里结束。\n第二段。", "plain paragraphs unchanged")

// Jump links use only stretches OCR and the page agree on
let policy = "Picasso's policy\nUpload your policy and we'll read it for you\nRead it. Check every line below against your document before saving. AI can misread."
check(SourceFinder.jumpLink("http://localhost:5183/", text: policy) == "http://localhost:5183/#:~:text=Upload%20your%20policy%20and,AI%20can%20misread", "jump link skips apostrophes and punctuation: \(SourceFinder.jumpLink("http://localhost:5183/", text: policy) ?? "nil")")
let zh = "- 卡片出现慢：原来要等文字识别和查浏览器网址都做完才弹卡片。\n如果6秒还是不合适，告诉我想要几秒。"
check(SourceFinder.jumpLink("https://a.b/c", text: zh)?.removingPercentEncoding == "https://a.b/c#:~:text=卡片出现慢,告诉我想要几秒", "chinese stretches: \(SourceFinder.jumpLink("https://a.b/c", text: zh)?.removingPercentEncoding ?? "nil")")
check(SourceFinder.jumpLink("https://a.b/c#top", text: "Only three words here")?.hasSuffix("#top:~:text=Only%20three%20words%20here") == true, "short text: start only, existing # kept")
check(SourceFinder.jumpLink("https://a.b/c", text: "it's") == nil, "nothing safe: no link")

// English interface
Lang.forced = "en"
let en = Tray(first: p, now: t0)
en.add(p, now: t0); en.modify(1) { $0.note = "key point" }
var q = a; q.windowTitle = "Other page"; en.add(q, now: t0)
check(en.meta.title == "\(day) · paper.pdf and 1 more", "english title: \(en.meta.title)")
check(en.text.contains("## Item 1 · Preview · paper.pdf\nFile: /tmp/paper.pdf\nScreenshot: ") && en.text.contains("Note: key point\n\n## Item 2") && en.text.hasSuffix("Note:\n\n## My request\n"), "english tray layout")
Lang.forced = "zh"
en.add(p, now: t0)
check(en.text.hasSuffix("批注：\n\n## My request\n"), "a tray keeps its last section when the language changes")

print(failures == 0 ? "\nall passed" : "\n\(failures) failed")
exit(failures == 0 ? 0 : 1)
