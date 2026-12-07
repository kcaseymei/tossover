// Checks for the tray model (naming, markdown, new-tray rules). Run with ./test.sh
import Foundation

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
var c1n = c1; c1n.note = "这段是重点"
check(tray.update(c1n), "note update finds the block")
check(tray.text.contains("批注：这段是重点\n\n## 我的要求"), "note under 批注")
c1n.text = "First line fixed"
check(tray.update(c1n) && tray.text.contains("> First line fixed\n\n批注：这段是重点"), "text edit keeps note")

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
var c3n = c3; c3n.shot = c3.shot.replacingOccurrences(of: oldDir.path, with: tray.dir.path); c3n.note = "after rename"
check(tray.update(c3n), "card edit still works after rename")

// Disk listing (what the MCP server reads)
let all = TrayStore.list()
check(all.count == 3, "three trays on disk")
check(TrayStore.find("人生")?.dir.lastPathComponent == tray.dir.lastPathComponent, "find by part of the name")
check(TrayStore.find(nil)?.dir.lastPathComponent == tray2.dir.lastPathComponent, "latest = most recent capture")
let reread = Tray(opening: TrayStore.find("人生")!)
check(reread?.text == tray.text && reread?.meta.count == 5, "reopened from disk")

print(failures == 0 ? "\nall passed" : "\n\(failures) failed")
exit(failures == 0 ? 0 : 1)
