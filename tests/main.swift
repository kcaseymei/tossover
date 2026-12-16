// Checks for the tray model (naming, markdown, new-tray rules). Run with ./test.sh
import Foundation
import AppKit

Lang.forced = "zh"
var failures = 0
func check(_ ok: Bool, _ what: String, line: Int = #line) {
    if ok { print("ok   \(what)") } else { failures += 1; print("FAIL \(what)  (line \(line))") }
}

let home = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("tossover-test-\(UUID().uuidString)")
let root = home.appendingPathComponent("trays")
setenv("TOSSOVER_ROOT", root.path, 1)
defer { try? FileManager.default.removeItem(at: home) }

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
check(!tray.isStale(now: t0.addingTimeInterval(180 + 119 * 60)), "1 h 59 min: same tray")
check(tray.isStale(now: t0.addingTimeInterval(180 + 121 * 60)), "2 h 1 min: new tray")
TrayStore.markFetched(tray.dir)
check(!tray.isStale(now: t0.addingTimeInterval(200)), "fetched: tray stays open")
tray.reopen(now: t0.addingTimeInterval(4000))
check(!tray.isStale(now: t0.addingTimeInterval(4100)) && !tray.wasSent, "reopened: usable again")
TrayStore.markHandedOff(tray.dir)
check(!tray.isStale(now: t0.addingTimeInterval(4110)) && tray.wasSent, "handed off: tray stays open, marked sent")
tray.reopen(now: t0.addingTimeInterval(4200))
check(!tray.isStale(now: t0.addingTimeInterval(4210)), "reopened after hand-off: usable again")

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

// Search (MCP search_trays): every tray plus the older baskets folder, case-insensitive
let basket = home.appendingPathComponent("baskets/2026-12-01-101010")
try? FileManager.default.createDirectory(at: basket, withIntermediateDirectories: true)
try? "# 材料包 · 2026-12-01 10:10\n\n## 材料 1 · Claude · Claude\n截图：/x/1.png\n\n> Old basket mentions Attention span.\n\n批注：\n\n## 我的要求\n".write(to: basket.appendingPathComponent("basket.md"), atomically: true, encoding: .utf8)
var s1 = a; s1.text = "Where ATTENTION goes is where thinking happens."
let st = Tray(first: s1, now: t0); st.add(s1, now: t0)
var s2 = p; s2.text = "Nothing here."; st.add(s2, now: t0); st.modify(2) { $0.note = "about attention too" }
let hits = TrayStore.search("attention")
func inST(_ h: TrayStore.SearchHit) -> Bool { h.file.deletingLastPathComponent().lastPathComponent == st.dir.lastPathComponent }
check(hits.contains { inST($0) && $0.capture == 1 && $0.source == "https://example.com/life" && $0.snippet.contains("ATTENTION goes") }, "search finds capture text, case-insensitive, with source")
check(hits.contains { inST($0) && $0.capture == 2 && $0.source == "/tmp/paper.pdf" && $0.snippet.contains("批注：about attention") }, "search finds a note, with the file as source")
check(hits.contains { $0.file.lastPathComponent == "basket.md" && $0.capture == 1 && $0.source == "Claude · Claude" }, "search covers the older baskets folder")
check(TrayStore.search("attention", limit: 1).count == 1 && TrayStore.search("  ").isEmpty && TrayStore.search("zzz-none").isEmpty, "limit, empty query, no match")
check(!TrayStore.info(st.dir)!.fetched, "search marks nothing as fetched")
let long = String(repeating: "x", count: 100) + "needle" + String(repeating: "y", count: 100)
check(TrayStore.snippet("> " + long, "NEEDLE").count == 60 + 6 + 60 + 2, "snippet cut around the match")

// Connecting agents (A): Codex TOML and Cursor JSON edits in a temporary home, backups, existing entries
let fakeHome = home.appendingPathComponent("home")
setenv("TOSSOVER_HOME", fakeHome.path, 1)
let server = "/Applications/TossOver.app/Contents/MacOS/tossover-mcp"
let codexFile = fakeHome.appendingPathComponent(".codex/config.toml")
try? FileManager.default.createDirectory(at: codexFile.deletingLastPathComponent(), withIntermediateDirectories: true)
let codexBefore = "model = \"gpt\"\n\n[mcp_servers.other]\ncommand = \"/bin/other\"\n\n[mcp_servers.other.env]\nA = \"1\"\n\n[profiles.x]\nmodel = \"y\"\n"
try? codexBefore.write(to: codexFile, atomically: true, encoding: .utf8)
check(AgentConnect.link(.codex, server: server) == .notConnected, "codex: not connected yet")
_ = try? AgentConnect.plan(.codex, connect: true, server: server).apply()
let codexAfter = (try? String(contentsOf: codexFile, encoding: .utf8)) ?? ""
check(codexAfter == codexBefore + "\n[mcp_servers.tossover]\ncommand = \"\(server)\"\nargs = []\n", "codex: entry appended, rest untouched")
check(AgentConnect.link(.codex, server: server) == .connected, "codex: connected")
check(AgentConnect.link(.codex, server: "/elsewhere") == .other(server), "codex: an entry for another path is reported, not hidden")
let backups = ((try? FileManager.default.contentsOfDirectory(atPath: codexFile.deletingLastPathComponent().path)) ?? []).filter { $0.hasPrefix("config.toml.tossover-backup-") }
check(backups.count == 1, "codex: backup made before the change")
_ = try? AgentConnect.plan(.codex, connect: false, server: server).apply()
check(((try? String(contentsOf: codexFile, encoding: .utf8)) ?? "") == codexBefore, "codex: disconnect restores the file exactly")
let middle = "[a]\nx = 1\n\n[mcp_servers.tossover]\ncommand = \"/old\"\n\n[mcp_servers.tossover.env]\nK = \"v\"\n\n[b]\ny = 2\n"
check(TOML.removeTable(middle, "mcp_servers.tossover") == "[a]\nx = 1\n\n[b]\ny = 2\n", "toml: a table in the middle and its sub-table removed")
check(TOML.stringValue("[t]\ncommand = \"/a b/c\"\n", key: "command") == "/a b/c", "toml: string value")

let cursorFile = fakeHome.appendingPathComponent(".cursor/mcp.json")
try? FileManager.default.createDirectory(at: cursorFile.deletingLastPathComponent(), withIntermediateDirectories: true)
try? "{\"mcpServers\":{\"screenpipe\":{\"command\":\"/x/sp\"}},\"other\":true}".write(to: cursorFile, atomically: true, encoding: .utf8)
_ = try? AgentConnect.plan(.cursor, connect: true, server: server).apply()
let cj = (try? JSONSerialization.jsonObject(with: Data(contentsOf: cursorFile))) as? [String: Any]
let cs = cj?["mcpServers"] as? [String: Any]
check((cs?["tossover"] as? [String: Any])?["command"] as? String == server && cs?["screenpipe"] != nil && cj?["other"] as? Bool == true, "cursor: entry added, others kept")
check(AgentConnect.link(.cursor, server: server) == .connected, "cursor: connected")
_ = try? AgentConnect.plan(.cursor, connect: false, server: server).apply()
check(AgentConnect.link(.cursor, server: server) == .notConnected && ((try? JSONSerialization.jsonObject(with: Data(contentsOf: cursorFile))) as? [String: Any])?["other"] as? Bool == true, "cursor: disconnect removes only tossover")
try? "not json".write(to: cursorFile, atomically: true, encoding: .utf8)
check((try? AgentConnect.plan(.cursor, connect: true, server: server).apply()) == nil && ((try? String(contentsOf: cursorFile, encoding: .utf8)) ?? "") == "not json", "cursor: broken JSON is left alone")

try? "{\"mcpServers\":{\"tossover\":{\"type\":\"stdio\",\"command\":\"\(server)\",\"args\":[]}}}".write(to: fakeHome.appendingPathComponent(".claude.json"), atomically: true, encoding: .utf8)
check(AgentConnect.link(.claudeCode, server: server) == .connected, "claude code: an existing user entry reads as connected")
check(AgentConnect.plan(.claudeCode, connect: true, server: server).summary.contains("mcp remove --scope user tossover"), "claude code: replacing says it removes the old entry first")

// Claude desktop app: same JSON shape, its other settings kept
let deskFile = fakeHome.appendingPathComponent("Library/Application Support/Claude/claude_desktop_config.json")
check(AgentConnect.configFile(.claudeDesktop) == deskFile, "claude desktop: config file path")
try? FileManager.default.createDirectory(at: deskFile.deletingLastPathComponent(), withIntermediateDirectories: true)
try? "{\"mcpServers\":{\"screenpipe\":{\"command\":\"/x/sp\"}},\"preferences\":{\"a\":1},\"coworkUserFilesPath\":\"/u/files\"}".write(to: deskFile, atomically: true, encoding: .utf8)
check(AgentConnect.isInstalled(.claudeDesktop), "claude desktop: found by its support folder")
check(AgentConnect.link(.claudeDesktop, server: server) == .notConnected, "claude desktop: not connected yet")
let deskPlan = AgentConnect.plan(.claudeDesktop, connect: true, server: server)
check(deskPlan.summary.contains(server) && deskPlan.summary.contains("⌘Q"), "claude desktop: summary shows the entry and says to restart")
_ = try? deskPlan.apply()
let dj = (try? JSONSerialization.jsonObject(with: Data(contentsOf: deskFile))) as? [String: Any]
let dsv = dj?["mcpServers"] as? [String: Any]
check((dsv?["tossover"] as? [String: Any])?["command"] as? String == server && dsv?["screenpipe"] != nil
      && (dj?["preferences"] as? [String: Any])?["a"] as? Int == 1 && dj?["coworkUserFilesPath"] as? String == "/u/files", "claude desktop: entry added, other servers and settings kept")
check(AgentConnect.link(.claudeDesktop, server: server) == .connected, "claude desktop: connected")
check(((try? FileManager.default.contentsOfDirectory(atPath: deskFile.deletingLastPathComponent().path)) ?? []).contains { $0.hasPrefix("claude_desktop_config.json.tossover-backup-") }, "claude desktop: backup made")
_ = try? AgentConnect.plan(.claudeDesktop, connect: false, server: server).apply()
check(AgentConnect.link(.claudeDesktop, server: server) == .notConnected && ((try? JSONSerialization.jsonObject(with: Data(contentsOf: deskFile))) as? [String: Any])?["preferences"] != nil, "claude desktop: disconnect removes only tossover")

// Image-first captures (E). Fixture numbers measured with Vision on real captures and generated images.
let fixtures: [(String, OCRStats, Bool)] = [
    ("english prose",              OCRStats(lines: 5,  chars: 387, coverage: 0.30, confidence: 1.00), false),
    ("chinese chat text",          OCRStats(lines: 10, chars: 279, coverage: 0.39, confidence: 0.44), false),
    ("chinese, short box",         OCRStats(lines: 2,  chars: 69,  coverage: 0.49, confidence: 0.72), false),
    ("web form with buttons",      OCRStats(lines: 16, chars: 461, coverage: 0.13, confidence: 1.00), false),
    ("one line in a loose box",    OCRStats(lines: 1,  chars: 8,   coverage: 0.03, confidence: 1.00), false),
    ("bar chart with axis labels", OCRStats(lines: 9,  chars: 45,  coverage: 0.03, confidence: 0.99), true),
    ("line chart with legend",     OCRStats(lines: 14, chars: 69,  coverage: 0.03, confidence: 0.96), true),
    ("box-and-arrow diagram",      OCRStats(lines: 4,  chars: 19,  coverage: 0.01, confidence: 1.00), true),
    ("table image",                OCRStats(lines: 9,  chars: 28,  coverage: 0.02, confidence: 1.00), true),
    ("formula",                    OCRStats(lines: 0,  chars: 0,   coverage: 0,    confidence: 0),    true),
    ("blurry text",                OCRStats(lines: 6,  chars: 120, coverage: 0.30, confidence: 0.30), true),
]
for (what, stats, expected) in fixtures { check(stats.imageFirst == expected, "image-first: \(what) -> \(expected)") }
let ocr = [OCRLine(text: "abcd", box: CGRect(x: 0, y: 0, width: 0.5, height: 0.1), confidence: 1), OCRLine(text: "ef", box: CGRect(x: 0, y: 0.5, width: 0.2, height: 0.1), confidence: 0.4)]
let st2 = OCRStats(ocr)
check(st2.lines == 2 && st2.chars == 6 && abs(st2.coverage - 0.07) < 0.0001 && abs(st2.confidence - 0.8) < 0.0001, "stats from OCR lines")

var chart = a; chart.text = "Jan Feb Mar"; chart.imageFirst = true
var prose = a; prose.text = "Plain prose."
let ft = Tray(first: prose, now: t0); ft.add(prose, now: t0); ft.add(chart, now: t0)
check(ft.text.contains("截图：\(ft.dir.appendingPathComponent("2.png").path)\n⚠ 这段以截图为准\n\n> Jan Feb Mar"), "flag line under the screenshot link")
check(TrayStore.imageFirstCaptures(ft.text).map { $0.n } == [2] && TrayStore.imageFirstCaptures(ft.text).first?.shot.hasSuffix("/2.png") == true, "flagged captures found with their screenshots")
check(ft.modify(1) { $0.imageFirst = true } && TrayStore.imageFirstCaptures(ft.text).map { $0.n } == [1, 2], "flag added after recognition")
Lang.forced = "en"
var ce = chart; ce.windowTitle = "Chart page"
let fe = Tray(first: ce, now: t0); fe.add(ce, now: t0)
check(fe.text.contains("\n⚠ Read the screenshot for this one\n") && TrayStore.imageFirstCaptures(fe.text).map { $0.n } == [1], "english flag line")
Lang.forced = "zh"

// Where the capture strip goes (next to the box, never off the screen the box is on)
let scr = [NSRect(x: 0, y: 0, width: 1440, height: 875), NSRect(x: 1440, y: 0, width: 1920, height: 1055)]
let sz = NSSize(width: 380, height: 120)
check(CaptureCard.place(size: sz, near: NSRect(x: 200, y: 400, width: 500, height: 200), screens: scr) == NSRect(x: 200, y: 272, width: 380, height: 120), "strip below the box, left edges lined up")
check(CaptureCard.place(size: sz, near: NSRect(x: 200, y: 60, width: 500, height: 200), screens: scr) == NSRect(x: 200, y: 268, width: 380, height: 120), "strip above when no room below")
check(CaptureCard.place(size: sz, near: NSRect(x: 0, y: 30, width: 1440, height: 800), screens: scr) == NSRect(x: 1044, y: 16, width: 380, height: 120), "box fills the screen: bottom-right corner")
check(CaptureCard.place(size: sz, near: NSRect(x: 1300, y: 400, width: 100, height: 100), screens: scr).maxX == 1432, "pulled in from the right edge")
check(CaptureCard.place(size: sz, near: NSRect(x: 1500, y: 500, width: 300, height: 200), screens: scr) == NSRect(x: 1500, y: 372, width: 380, height: 120), "second display: stays on the display of the box")

// Any window after a hand-off: the tray goes on (0.7.0), and the items so far count as sent
var sa = Capture(); sa.app = "Google Chrome"; sa.windowTitle = "Essay - Google Chrome"
var sb = Capture(); sb.app = "Google Chrome"; sb.windowTitle = "Other page - Google Chrome"
let sameTray = Tray(first: sa, now: t0); sameTray.add(sa, now: t0); sameTray.add(sa, now: t0)
TrayStore.markHandedOff(sameTray.dir)
check(!sameTray.isStale(now: t0.addingTimeInterval(60)), "handed off: the next capture, from any window, joins the tray")
check(sameTray.isStale(now: t0.addingTimeInterval(2 * 3600 + 60)), "2 hours later: new tray")
sameTray.reopenAfterSend(); sameTray.add(sb, now: t0.addingTimeInterval(60))
check(sameTray.meta.sentCount == 2 && sameTray.meta.count == 3 && !sameTray.wasSent, "carried on from another page: items 1–2 count as sent")
TrayStore.markFetched(sameTray.dir)
sameTray.reopenAfterSend(); sameTray.add(sa, now: t0.addingTimeInterval(90))
check(sameTray.meta.sentCount == 3 && sameTray.meta.count == 4, "after an agent fetch: items 1–3 count as sent")
let hl = TrayStore.handoffLine(sameTray.file, sent: 2, count: 3)
check(hl.contains("第 1–2 段之前已经交过") && hl.contains("第 3 段起"), "hand-off line names the new items")
check(TrayStore.handoffLine(sameTray.file, sent: 0, count: 3) == TrayStore.handoffLine(sameTray.file), "nothing sent: plain hand-off line")
check(TrayStore.sentNote(sent: 3, count: 3) == nil, "nothing new yet: no note")

// Shortcut defaults move to ⌃⌥ once (0.7.0); the user's own shortcuts stay
func migrated(_ setup: (UserDefaults) -> Void) -> UserDefaults {
    let name = "tossover-tests-shortcuts"   // test.sh deletes it afterwards
    let d = UserDefaults(suiteName: name)!
    d.removePersistentDomain(forName: name)
    setup(d)
    Hotkeys.migrateDefaults(d)
    return d
}
func stored(_ d: UserDefaults, _ a: HotkeyAction) -> Shortcut? {
    d.data(forKey: a.defaultsKey).flatMap { try? JSONDecoder().decode(Shortcut.self, from: $0) }
}
func store(_ d: UserDefaults, _ a: HotkeyAction, _ s: Shortcut?) {
    d.set(s.flatMap { try? JSONEncoder().encode($0) } ?? Data(), forKey: a.defaultsKey)
}
check(HotkeyAction.addToTray.defaultShortcut.display == "⌃⌥B" && HotkeyAction.newTray.defaultShortcut.display == "⌃⌥N"
      && HotkeyAction.copyText.defaultShortcut.display == "⌃⌥C", "new defaults ⌃⌥B / ⌃⌥N / ⌃⌥C")
let freshKeys = migrated { _ in }
check(HotkeyAction.allCases.allSatisfy { freshKeys.data(forKey: $0.defaultsKey) == nil }, "nothing stored: new defaults")
let typedOld = migrated { store($0, .addToTray, HotkeyAction.addToTray.oldDefaultShortcut) }
check(typedOld.data(forKey: HotkeyAction.addToTray.defaultsKey) == nil, "old default typed back in: moves to the new one")
let own = Shortcut(code: 18, mods: UInt32(1 << 11 | 1 << 8), key: "1")   // ⌥⌘1
let custom = migrated { store($0, .addToTray, own); store($0, .newTray, nil) }
check(stored(custom, .addToTray) == own, "own shortcut kept")
check(custom.data(forKey: HotkeyAction.newTray.defaultsKey) == Data(), "switched off stays off")
let clash = migrated { store($0, .copyText, HotkeyAction.addToTray.defaultShortcut) }   // the user put ⌃⌥B on copy text
check(stored(clash, .copyText) == HotkeyAction.addToTray.defaultShortcut, "clash: the user's ⌃⌥B stays on copy text")
check(stored(clash, .addToTray) == HotkeyAction.addToTray.oldDefaultShortcut, "clash: add-to-tray keeps ⇧⌘1")
check(clash.data(forKey: HotkeyAction.newTray.defaultsKey) == nil, "clash: the others still move")
store(clash, .addToTray, own); Hotkeys.migrateDefaults(clash)
check(stored(clash, .addToTray) == own, "runs once only")

// Old-tray cleanup
var cx = Capture(); cx.app = "Cleanup"; cx.windowTitle = "Cleanup test"
let old = Tray(first: cx, now: t0); old.add(cx, now: t0)          // will be 40 days old
let ancient = Tray(first: cx, now: t0); ancient.add(cx, now: t0)  // will be 400 days old
let fresh = Tray(first: cx, now: t0); fresh.add(cx, now: t0)      // will be 5 days old
for t in [old, ancient, fresh] { try? Data([1]).write(to: t.dir.appendingPathComponent("1.png")) }
TrayStore.markHandedOff(old.dir); TrayStore.markHandedOff(ancient.dir)
func info(_ t: Tray, ageDays: Double, now: Date) -> TrayInfo {
    var i = TrayStore.info(t.dir)!; i.meta.lastCapture = now.addingTimeInterval(-ageDays * 86400); return i
}
let now = t0.addingTimeInterval(500 * 86400)
let infos = [info(old, ageDays: 40, now: now), info(ancient, ageDays: 400, now: now), info(fresh, ageDays: 5, now: now)]
let plan = Cleanup.plan(.defaults, trays: infos, now: now)
check(plan.trays == [ancient.dir], "a year old: the whole tray goes")
check(plan.shots.map { $0.deletingLastPathComponent().lastPathComponent + "/" + $0.lastPathComponent } == [old.dir.lastPathComponent + "/1.png"], "40 days old: only its screenshots go; 5 days old: untouched")
check(Cleanup.plan(.defaults, trays: infos, keep: ancient.dir, now: now).trays.isEmpty, "the tray in use is never touched")
check(Cleanup.plan(CleanupSettings(shotDays: nil, trayDays: nil, includeUnsent: true), trays: infos, now: now).isEmpty, "keep everything: nothing goes")
try? FileManager.default.removeItem(at: old.dir.appendingPathComponent("handed-off"))
check(Cleanup.plan(CleanupSettings(shotDays: 30, trayDays: 365, includeUnsent: false), trays: infos, now: now).shots.isEmpty, "unsent trays skipped when asked")
check(CleanupSettings(shotDays: 90, trayDays: nil, includeUnsent: true).fixed.trayDays == nil, "screenshots 90 days, text kept")
check(CleanupSettings(shotDays: nil, trayDays: 90, includeUnsent: true).fixed.shotDays == 90, "trays 90 days: screenshots go with them")
let done = Cleanup.run(plan, remove: { try FileManager.default.removeItem(at: $0) })
check(done.shots == 1 && done.trays == 1, "plan carried out")
let oldText = (try? String(contentsOf: old.file, encoding: .utf8)) ?? ""
check(oldText.contains("截图：（截图已清理，移到了废纸篓）") && !oldText.contains("/1.png"), "cleared screenshot noted in the markdown")
check(FileManager.default.fileExists(atPath: fresh.dir.appendingPathComponent("1.png").path), "fresh tray keeps its screenshot")

// PDF page numbers (D): the recognized text is searched in the PDF's own text, locally.
func makePDF(_ pages: [String?], at url: URL) {
    var box = CGRect(x: 0, y: 0, width: 612, height: 792)
    guard let ctx = CGContext(url as CFURL, mediaBox: &box, nil) else { return }
    for text in pages {
        ctx.beginPDFPage(nil)
        if let text {   // nil: a scanned page, a picture without a text layer
            let attr = NSAttributedString(string: text, attributes: [.font: NSFont.systemFont(ofSize: 11)])
            let frame = CTFramesetterCreateFrame(CTFramesetterCreateWithAttributedString(attr), CFRange(location: 0, length: 0),
                                                 CGPath(rect: box.insetBy(dx: 60, dy: 60), transform: nil), nil)
            CTFrameDraw(frame, ctx)
        } else {
            ctx.setFillColor(gray: 0.5, alpha: 1); ctx.fill(CGRect(x: 60, y: 60, width: 400, height: 600))
        }
        ctx.endPDFPage()
    }
    ctx.closePDF()
}
let shared = "The committee reviewed the quarterly figures and agreed that the regional offices would report their spending in the same format from next year, so that the numbers can be compared directly. "
let page3 = shared + "Northern office: spending rose by twelve percent, mostly on travel and new laptops for the field staff."
let page4 = shared + "Southern office: spending fell by four percent after the warehouse lease was renegotiated in March."
let pdfURL = home.appendingPathComponent("report.pdf")
try? FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)
makePDF(["Annual Report 2026",
         "Introduction. This report explains how the budget was planned, which teams received extra funding, and why the hiring freeze ended in October. It also lists the open questions for the board.",
         page3, page4,
         "第五章 预算执行情况。各部门在第三季度按照新的报销流程提交了单据，财务部门据此核对了差旅和设备采购的支出，并在月底汇总上报董事会。",
         nil], at: pdfURL)
let pdf = pdfURL.path
// OCR differs from the text layer: line breaks, a hyphenated word, curly quotes, double spaces.
check(PDFPageFinder.page(in: pdf, text: "Introduction. This report explains how the bud-\nget was planned, which teams received  extra funding, and why the hiring ’freeze’ ended") == 2, "page found despite OCR differences")
check(PDFPageFinder.page(in: pdf, text: "Northern office: spending rose by twelve percent, mostly on travel and new laptops") == 3, "near-identical pages: the differing sentence decides (3)")
check(PDFPageFinder.page(in: pdf, text: "would report their spending in the same format from next year, so that the numbers can be compared directly. Southern office: spending fell") == 4, "near-identical pages: the differing sentence decides (4)")
check(PDFPageFinder.page(in: pdf, text: "The committee reviewed the quarterly figures and agreed that the regional offices would report their spending") == nil, "text both near-identical pages share: no page, never a guess")
check(PDFPageFinder.page(in: pdf, text: "各部门在第三季度按照新的报销流程提交了单据，财务部门据此核对了差旅和设备采购的支出") == 5, "Chinese page")
check(PDFPageFinder.page(in: pdf, text: "Annual Report 2026") == nil, "too little text (the cover): no page")
check(PDFPageFinder.page(in: pdf, text: "Completely different words that appear nowhere in this document at all, about gardening and the weather.") == nil, "text not in the PDF: no page")
let scanURL = home.appendingPathComponent("scan.pdf")
makePDF([nil, nil], at: scanURL)
check(PDFPageFinder.page(in: scanURL.path, text: "Introduction. This report explains how the budget was planned, which teams received extra funding") == nil, "scanned PDF (no text layer): no page")
check(PDFPageFinder.bestPage(probes: ["confidentialdra"], pages: ["", "xxconfidentialdraxx"]) == nil, "one repeated banner piece: no page")
check(PDFPageFinder.bestPage(probes: ["aaaaaaaaaaaaaa", "bbbbbbbbbbbbbb", "cccccccccccccc"], pages: ["", "aaaaaaaaaaaaaa"]) == nil, "a single matching piece is not enough")
check(PDFPageFinder.page(in: home.appendingPathComponent("missing.pdf").path, text: page3) == nil, "missing file: no page")
check(PDFPageFinder.localPath(fromURL: "file:///Users/x/My%20Report.pdf#page=3") == "/Users/x/My Report.pdf", "Chrome file:// URL to a local path")
check(PDFPageFinder.localPath(fromURL: "https://example.com/a.pdf") == nil, "remote PDF: nothing downloaded, no path")
check(PDFPageFinder.pageLink("file:///Users/x/a.pdf#page=3", page: 12) == "file:///Users/x/a.pdf#page=12", "page link replaces an old fragment")
var pc = Capture()
pc.app = "Preview"; pc.windowTitle = "report.pdf"; pc.filePath = "/Users/x/报告.pdf"; pc.pdfPage = 12; pc.shot = "/s/1.png"; pc.text = "x"
check(TrayStore.render(pc).contains("\n文件：/Users/x/报告.pdf 第 12 页\n"), "file line names the page (zh)")
Lang.forced = "en"
check(TrayStore.render(pc).contains("\nFile: /Users/x/报告.pdf, page 12\n"), "file line names the page (en)")
Lang.forced = "zh"
check(TrayStore.source("## 材料 1 · Preview · report.pdf", ["文件：/Users/x/报告.pdf 第 12 页"]) == "/Users/x/报告.pdf 第 12 页", "search_trays source shows the page")
check(TrayStore.pdfLink(in: "文件：/Users/x/报告.pdf 第 12 页") == PDFLink(path: "/Users/x/报告.pdf", page: 12), "tray window: file line with a page")
check(TrayStore.pdfLink(in: "File: /Users/x/My Report.pdf, page 3") == PDFLink(path: "/Users/x/My Report.pdf", page: 3), "tray window: English file line with a page")
check(TrayStore.pdfLink(in: "文件：/Users/x/a.txt") == nil, "tray window: no page, no PDF link")

// Printed page labels: roman front matter, then 1, 2, 3 (written by hand: PDFKit cannot set labels).
func labelledPDF(_ texts: [String]) -> Data {
    var objs = ["<< /Type /Catalog /Pages 2 0 R /PageLabels << /Nums [0 << /S /r >> 3 << /S /D >>] >> >>",
                "<< /Type /Pages /Kids [\((0..<texts.count).map { "\(4 + $0 * 2) 0 R" }.joined(separator: " "))] /Count \(texts.count) >>",
                "<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>"]
    for t in texts {
        let stream = "BT /F1 12 Tf 72 700 Td (\(t)) Tj ET"
        objs.append("<< /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] /Resources << /Font << /F1 3 0 R >> >> /Contents \(objs.count + 2) 0 R >>")
        objs.append("<< /Length \(stream.utf8.count) >>\nstream\n\(stream)\nendstream")
    }
    var out = "%PDF-1.4\n", offsets: [Int] = []
    for (i, o) in objs.enumerated() { offsets.append(out.utf8.count); out += "\(i + 1) 0 obj\n\(o)\nendobj\n" }
    let xref = out.utf8.count
    out += "xref\n0 \(objs.count + 1)\n0000000000 65535 f \n" + offsets.map { String(format: "%010d 00000 n \n", $0) }.joined()
    out += "trailer\n<< /Size \(objs.count + 1) /Root 1 0 R >>\nstartxref\n\(xref)\n%%EOF\n"
    return out.data(using: .utf8)!
}
let bookURL = home.appendingPathComponent("book.pdf")
let sheets = ["Foreword by the editors about why this collection of essays was put together in the first place",
              "Table of contents listing every chapter title together with the page on which it begins",
              "Acknowledgements to the many librarians and archivists who helped locate the original letters",
              "Chapter one opens in a small harbour town where the fishing fleet has not returned for three days",
              "Chapter two follows the lighthouse keeper as she climbs the stairs each evening to light the lamp",
              "Chapter three ends with the boats appearing on the horizon just before dawn on the fourth day"]
try? labelledPDF(sheets).write(to: bookURL)
let fifth = PDFPageFinder.locate(in: bookURL.path, text: "Chapter two follows the lighthouse keeper as she climbs the stairs each evening")
check(fifth?.page == 5 && fifth?.label == "2", "labelled PDF: 5th sheet, printed 2 (\(String(describing: fifth)))")
check(PDFPageFinder.locate(in: bookURL.path, text: "Table of contents listing every chapter title together with the page")?.label == "ii", "front matter: roman label")
check(PDFPageFinder.locate(in: pdf, text: "Northern office: spending rose by twelve percent, mostly on travel and new laptops")?.label == nil, "no labels: index only")
var lc = pc; lc.pdfPage = 15; lc.pdfLabel = "1"
check(TrayStore.render(lc).contains("\n文件：/Users/x/报告.pdf 第 15 页（书上印的第 1 页）\n"), "both numbers when the printed one differs (zh)")
Lang.forced = "en"
check(TrayStore.render(lc).contains("\nFile: /Users/x/报告.pdf, page 15 (printed page 1)\n"), "both numbers when the printed one differs (en)")
Lang.forced = "zh"
lc.pdfLabel = "15"
check(TrayStore.render(lc).contains("\n文件：/Users/x/报告.pdf 第 15 页\n"), "same printed number: index only")
check(TrayStore.pdfLink(in: "文件：/Users/x/报告.pdf 第 15 页（书上印的第 1 页）") == PDFLink(path: "/Users/x/报告.pdf", page: 15, label: "1"), "link from a line with both numbers (zh)")
check(TrayStore.pdfLink(in: "File: /Users/x/My Book.pdf, page 2 (printed page ii)") == PDFLink(path: "/Users/x/My Book.pdf", page: 2, label: "ii"), "link from a line with both numbers (en)")

// Better tray names when the window title says nothing (Casey, 2026-12-14)
check(TrayStore.isWeakTitle("Claude", app: "Claude"), "title = app name is weak")
check(TrayStore.isWeakTitle("", app: "Claude"), "empty title is weak")
check(TrayStore.isWeakTitle("HYTu01NWoAAiA8Z (2700×2183)", app: "Preview") && TrayStore.isWeakTitle("scan.PNG", app: "Preview"), "image file name is weak")
check(!TrayStore.isWeakTitle("Q3 report.pdf", app: "Preview") && !TrayStore.isWeakTitle("Claude prompts guide", app: "Google Chrome"), "real titles are kept")
check(TrayStore.words("  \nthe quick brown fox jumps over the lazy dog") == "the quick brown fox jumps over", "six words")
check(TrayStore.words("这是一段很长很长的中文识别结果没有空格所以按字数截断到三十个字为止后面的不要") == "这是一段很长很长的中文识别结果没有空格所以按字数截断到三十个…", "30 chars")
var cl = Capture(); cl.app = "Claude"; cl.windowTitle = "Claude"
// 1. title = app name, a note already there: named from the note
var cn = cl; cn.note = "部署步骤要记下来"; cn.text = "Some answer text"
let nt = Tray(first: cn, now: t0); nt.add(cn, now: t0)
check(nt.meta.title == "\(day) · 部署步骤要记下来" && nt.meta.nameFrom == "note", "named from the note: \(nt.meta.title)")
// 2. image file title, no note: first words of the recognized text
var ci = Capture(); ci.app = "Preview"; ci.windowTitle = "HYTu01NWoAAiA8Z (2700×2183)"; ci.text = "Attention is all you need. We propose a new"
let it = Tray(first: ci, now: t0); it.add(ci, now: t0)
check(it.meta.title == "\(day) · Attention is all you need. We" && it.meta.nameFrom == "text", "named from the recognized text: \(it.meta.title)")
// 3. empty title, nothing yet: app + time; recognized text then the note upgrade it
var ce2 = Capture(); ce2.app = "Claude"
let at = Tray(first: ce2, now: t0); at.add(ce2, now: t0)
check(at.meta.title == "\(day) · Claude \(TrayStore.fmt("HH:mm", t0))" && at.meta.nameFrom == "app", "fallback app + time: \(at.meta.title)")
let firstDir = at.dir
check(at.modify(1) { $0.text = "How do I deploy the worker" } && at.meta.title == "\(day) · How do I deploy the worker", "text arriving renames: \(at.meta.title)")
check(at.modify(1) { $0.note = "worker 部署" } && at.meta.title == "\(day) · worker 部署" && at.text.hasPrefix("# \(day) · worker 部署\n"), "note arriving renames, heading follows")
check(at.dir == firstDir, "folder keeps its first name")
at.add(cl, now: t0); at.modify(2) { $0.note = "later note" }
check(at.meta.title.hasPrefix("\(day) · worker 部署"), "a later note does not replace a note name")
let atDisk = TrayStore.list().first { $0.dir.lastPathComponent == at.dir.lastPathComponent }
check(atDisk?.meta.title == at.meta.title, "new name saved to tray.json (recent trays list)")
// 4. a name typed by hand is never overwritten
var cm = Capture(); cm.app = "Claude"
let mt = Tray(first: cm, now: t0); mt.add(cm, now: t0)
mt.rename("我的名字")
mt.modify(1) { $0.text = "recognized words"; $0.note = "a note" }
check(mt.meta.title == "我的名字" && mt.text.hasPrefix("# 我的名字\n"), "manual rename survives text and note")
// Old trays (no nameFrom in tray.json) keep their names
check((try? JSONDecoder().decode(TrayMeta.self, from: Data(#"{"title":"x","titleEdited":false,"baseTitle":"x","created":0,"lastCapture":0,"count":1,"sources":[]}"#.utf8)))?.nameFrom == nil, "old tray.json still reads")

// Clipboard contents: Hand to AI (path line) vs Copy for chat (clean text + screenshots as images)
var k1 = Capture(); k1.app = "Preview"; k1.windowTitle = "Q3 report.pdf"; k1.filePath = "/Users/x/Q3 report.pdf"; k1.text = "Revenue by region"
var k2 = Capture(); k2.app = "Google Chrome"; k2.windowTitle = "Chart page"; k2.url = "https://example.com/c"; k2.jumpLink = "https://example.com/c#:~:text=a"; k2.text = "Figure 2"; k2.imageFirst = true
let kt = Tray(first: k1, now: t0); kt.add(k1, now: t0); kt.modify(1) { $0.note = "看第二季度" }; kt.add(k2, now: t0)
func testPNG(_ w: Int, _ h: Int) -> Data {
    let r = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: w, pixelsHigh: h, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
                             isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    return r.representation(using: .png, properties: [:])!
}
FileManager.default.createFile(atPath: kt.dir.appendingPathComponent("1.png").path, contents: testPNG(800, 300))
FileManager.default.createFile(atPath: kt.dir.appendingPathComponent("2.png").path, contents: testPNG(2400, 600))
let line = TrayStore.handoffLine(kt.file, sent: 0, count: 2)
check(line.contains(kt.file.path), "hand to AI: clipboard is the line with the tray file path")
let cc = ChatClipboard.make(kt.text, sent: 0, count: 2)
check(!cc.text.contains(kt.dir.path) && !cc.text.contains(".png"), "chat: no screenshot paths in the text")
check(cc.images == [kt.dir.appendingPathComponent("1.png").path, kt.dir.appendingPathComponent("2.png").path], "chat: both screenshots attached, in order")
check(cc.text.contains("（截图：附图 1）") && cc.text.contains("（截图：附图 2）") && cc.text.hasPrefix("（2 张截图拼成了一张图一起贴上，从上到下是附图 1–2。）"), "chat: text points to image 1 and 2")
check(cc.text.contains("文件：/Users/x/Q3 report.pdf") && cc.text.contains("来源：https://example.com/c") && cc.text.contains("跳到原文：https://example.com/c#:~:text=a"), "chat: sources and jump links kept")
check(cc.text.contains("> Revenue by region") && cc.text.contains("批注：看第二季度") && cc.text.contains("## 材料 2 · Google Chrome · Chart page"), "chat: text, notes and item headings kept")
let pb = NSPasteboard(name: NSPasteboard.Name("tossover-tests-\(UUID().uuidString)"))
ChatClipboard.write(cc, to: pb)
let pitems = pb.pasteboardItems ?? []
let stitched = pitems.count > 1 ? pitems[1].data(forType: .png).flatMap { NSBitmapImageRep(data: $0) } : nil
check(pitems.count == 2 && pitems[0].string(forType: .string) == cc.text && pitems[1].string(forType: .string) == nil,
      "chat: pasteboard = text item + one image item (works in Chrome and the Claude app too)")
// 800×300 kept, 2400×600 scaled to 1600×400; 16 px margins, a 40 px label above each
check(stitched?.pixelsWide == 1632 && stitched?.pixelsHigh == 16 + 40 + 300 + 16 + 40 + 400 + 16, "chat: screenshots stitched top to bottom (\(stitched?.pixelsWide ?? 0)×\(stitched?.pixelsHigh ?? 0))")
let one = ChatCopy(text: "x", images: [kt.dir.appendingPathComponent("1.png").path])
check(ChatClipboard.items(one).last?.data(forType: .png) == testPNG(800, 300), "chat: a single screenshot goes in as it is")
pb.releaseGlobally()
let cs2 = ChatClipboard.make(kt.text, sent: 1, count: 2)
check(cs2.images == [kt.dir.appendingPathComponent("2.png").path] && cs2.text.hasPrefix("（截图作为图片一起贴上了。）\n\n第 1 段之前已经交过"), "chat: after a hand-off only new items' screenshots, with the sent note")
try? FileManager.default.removeItem(at: kt.dir.appendingPathComponent("1.png"))
check(ChatClipboard.make(kt.text).images.count == 1, "chat: a missing screenshot file is left out")

// Not named after the "recognizing" placeholder (Casey's tray "2026-12-14 · (Recognizing…)", 2026-12-14)
var cp = Capture(); cp.app = "Claude"; cp.windowTitle = "Claude"; cp.text = CaptureCard.pendingText
let pt = Tray(first: cp, now: t0); pt.add(cp, now: t0)
check(pt.meta.nameFrom == "app" && !pt.meta.title.contains("识别") && !pt.meta.title.contains("Recogniz"), "placeholder text is not a name: \(pt.meta.title)")
check(pt.modify(1) { $0.text = "然后 Q 退出 Claude 再打开" } && pt.meta.title == "\(day) · 然后 Q 退出 Claude 再打开", "recognized text renames it: \(pt.meta.title)")
var en2 = cp; Lang.forced = "en"; en2.text = CaptureCard.pendingText; Lang.forced = "zh"
check(TrayStore.words(en2.text) == "" && TrayStore.words("(Recognizing…)") == "", "English placeholder ignored too")
// A tray saved before the fix, named after the placeholder, takes the text when it arrives
let old2 = Tray(first: cp, now: t0); old2.add(cp, now: t0)
old2.forceNameForTest("(Recognizing…)", from: "text")
check(old2.modify(1) { $0.text = "real words here" } && old2.meta.title == "\(day) · real words here", "old placeholder name is replaced: \(old2.meta.title)")
// A chip alone does not name a tray; a typed note still does (Casey's tray "2026-12-15 · Summarize", 2026-12-15)
var chipCap = cl; chipCap.text = "原来已经换好了：昨晚你直接让开发对话重装"
let ct = Tray(first: chipCap, now: t0); ct.add(chipCap, now: t0)
check(ct.modify(1) { $0.note = "Summarize" } && ct.meta.nameFrom == "chip" && ct.meta.title == "\(day) · Summarize：原来已经换好了：昨晚你直接让开发对话重装", "chip + first words: \(ct.meta.title)")
_ = ct.modify(1) { $0.note = "总结一下；Explain this" }
check(ct.meta.title == "\(day) · 总结一下：原来已经换好了：昨晚你直接让开发对话重装", "the first chip in the note, as picked: \(ct.meta.title)")
check(ct.modify(1) { $0.note = "总结一下；部署步骤要记下来" } && ct.meta.title == "\(day) · 部署步骤要记下来" && ct.meta.nameFrom == "note", "typed words beside a chip win: \(ct.meta.title)")
var chipCap2 = cl; chipCap2.note = "Summarize"; chipCap2.text = "first words of the text"
let ct2 = Tray(first: chipCap2, now: t0); ct2.add(chipCap2, now: t0)
check(ct2.meta.title == "\(day) · Summarize：first words of the…", "chip on the first capture: \(ct2.meta.title)")
var later = cl; later.text = "second capture words"; later.note = "Explain"
ct2.add(later, now: t0)
check(ct2.meta.title == "\(day) · Summarize：first words of the…", "a later capture's chip does not rename: \(ct2.meta.title)")
// The chip is picked while the text is still being recognized: the name comes when the text does
var early = cl; early.text = CaptureCard.pendingText
let et = Tray(first: early, now: t0); et.add(early, now: t0)
_ = et.modify(1) { $0.note = "Explain" }
check(et.meta.nameFrom == "app", "chip before the text: app + time for now: \(et.meta.title)")
check(et.modify(1) { $0.text = "why the build fails" } && et.meta.title == "\(day) · Explain：why the build fails", "then chip + words: \(et.meta.title)")
// No chip: first words only, as before
var noChip = cl; noChip.text = "just some words"
let pl = Tray(first: noChip, now: t0); pl.add(noChip, now: t0)
check(pl.meta.title == "\(day) · just some words" && pl.meta.nameFrom == "text", "no chip: words only")
let old3 = Tray(first: chipCap, now: t0); old3.add(chipCap, now: t0)
old3.forceNameForTest("Summarize", from: "note")
check(old3.modify(1) { $0.text = "real words here"; $0.note = "Summarize" } && old3.meta.title == "\(day) · Summarize：real words here", "a tray named after a chip alone (0.7.0 test) is renamed: \(old3.meta.title)")
check(CaptureCard.intents.prefix(2) == ["总结一下", "解释一下"], "zh chips unchanged")
Lang.forced = "en"
check(CaptureCard.intents == ["Summarize", "Explain", "Translate into English", "Find the source"], "en chips without 'this'")
Lang.forced = "zh"

// ⌘ read as 8 or ° before a letter, in Chinese text
check(Formatter.cleanup("Disconnect，然后 8Q 退出 Claude 再打开；后 °Q退出 Claude 再打开：") == "Disconnect，然后 ⌘Q 退出 Claude 再打开；后 ⌘Q退出 Claude 再打开：", "8Q / °Q before Chinese → ⌘Q")
check(Formatter.cleanup("温度 25°C以上") == "温度 25°C以上" && Formatter.cleanup("8V 电池") == "8V 电池" && Formatter.cleanup("8K 视频") == "8K 视频" && Formatter.cleanup("8W 充电") == "8W 充电", "°C, 8V, 8W, 8K kept")
check(Formatter.cleanup("型号 A8Q 发布") == "型号 A8Q 发布" && Formatter.cleanup("press 8Q now") == "press 8Q now", "not inside a word, not in English")
check(Formatter.cleanup("然后 36Q 退出 Claude；38Z 撤销") == "然后 ⌘Q 退出 Claude；⌘Z 撤销", "36Q / 38Z before Chinese → ⌘")

// PDF path by name when Accessibility is off (Casey, 2026-12-15)
let pdfDir = FileManager.default.temporaryDirectory.appendingPathComponent("tossover-pdfname-\(UUID().uuidString)")
try? FileManager.default.createDirectory(at: pdfDir.appendingPathComponent("b"), withIntermediateDirectories: true)
let resume = pdfDir.appendingPathComponent("Yuxuan(Casey) Mei_Resume.pdf").path
let resumeCopy = pdfDir.appendingPathComponent("b/Yuxuan(Casey) Mei_Resume.pdf").path
let other = pdfDir.appendingPathComponent("My Yuxuan(Casey) Mei_Resume.pdf").path
for f in [resume, resumeCopy, other] { FileManager.default.createFile(atPath: f, contents: Data()) }
let title = "Yuxuan(Casey) Mei_Resume.pdf"
check(SourceFinder.pdfByName(app: "Preview", windowTitle: title, search: { _ in [resume, other] }) == resume, "one exact name: that path (a longer name is ignored)")
check(SourceFinder.pdfByName(app: "Preview", windowTitle: title, search: { _ in [resume, resumeCopy] }) == nil, "two files with that name: none")
check(SourceFinder.pdfByName(app: "Preview", windowTitle: title, search: { _ in [] }) == nil, "no file: none")
check(SourceFinder.pdfByName(app: "Preview", windowTitle: title, search: { _ in [resume, resume] }) == resume, "the same path twice counts once")
check(SourceFinder.pdfByName(app: "Preview", windowTitle: title, search: { _ in [NSHomeDirectory() + "/.Trash/" + title] }) == nil, "a file in the Trash: none")
check(SourceFinder.pdfByName(app: "Preview", windowTitle: "scan.png", search: { _ in [resume] }) == nil
      && SourceFinder.pdfByName(app: "Microsoft Word", windowTitle: title, search: { _ in [resume] }) == nil, "only PDFs in Preview")
try? FileManager.default.removeItem(at: pdfDir)

// Card hint for Accessibility (Casey, 2026-12-15)
check(Permissions.shouldHint(app: "Preview", windowTitle: "a.pdf", filePath: nil, trusted: false, done: false), "PDF in Preview, no path, off: hint")
check(!Permissions.shouldHint(app: "Preview", windowTitle: "a.pdf", filePath: "/x/a.pdf", trusted: false, done: false), "path found by name: no hint")
check(!Permissions.shouldHint(app: "Preview", windowTitle: "a.pdf", filePath: nil, trusted: true, done: false), "permission on: no hint")
check(!Permissions.shouldHint(app: "Preview", windowTitle: "a.pdf", filePath: nil, trusted: false, done: true), "shown before: no hint")
check(Permissions.shouldHint(app: "Microsoft Word", windowTitle: "Report", filePath: nil, trusted: false, done: false)
      && Permissions.shouldHint(app: "Some Viewer", windowTitle: "notes.docx", filePath: nil, trusted: false, done: false), "Word, or a document file name")
check(!Permissions.shouldHint(app: "Claude", windowTitle: "Claude", filePath: nil, trusted: false, done: false), "a chat window: no hint")
check(Permissions.accessExplanation.contains("控制这台电脑"), "explanation names macOS's own wording")

// A tray named after a chip alone takes the FIRST capture's words, not a later one's (Casey's tray, 2026-12-15)
var oc1 = cl; oc1.text = "first capture words"
let oct = Tray(first: oc1, now: t0); oct.add(oc1, now: t0)
oct.forceNameForTest("Summarize", from: "note")
var oc7 = cl; oc7.text = "Data Analyst"
oct.add(oc7, now: t0)
check(oct.meta.baseTitle == "Summarize" || !oct.meta.title.contains("Data Analyst"), "a later capture does not name it: \(oct.meta.title)")
check(oct.modify(1) { $0.note = "" } && oct.meta.title.contains("first capture words"), "item 1 changing names it: \(oct.meta.title)")

// Shared menu layout (Casey, 2026-12-15)
func menuTitles(_ m: NSMenu) -> [String] { m.items.map { $0.isSeparatorItem ? "─" : $0.title } }
var menuLog: [String] = []
func acts(dot: Bool, tray: Bool = true, phone: Bool = true) -> MenuActions {
    MenuActions(capture: { menuLog.append("capture \($0.rawValue)") }, openTray: { menuLog.append("open") },
                handOff: tray ? { menuLog.append("hand") } : nil, copyWhole: tray ? { menuLog.append("whole") } : nil,
                recent: { NSMenu() }, connectAgent: { menuLog.append("agent") }, connectPhone: phone ? ("Phone AI test", { menuLog.append("phone") }) : nil,
                settings: { menuLog.append("settings") }, help: { menuLog.append("help") },
                last: dot ? (MenuText.hideDot, "", { menuLog.append("hide") }) : (MenuText.quit, "q", { menuLog.append("quit") }))
}
for lang in ["zh", "en"] {
    Lang.forced = lang
    let m = NSMenu()
    MenuBuilder.fill(m, acts(dot: false), trayName: "部署步骤", count: 3)
    let t = menuTitles(m).map { $0.replacingOccurrences(of: #"  .*$"#, with: "", options: .regularExpression) }
    let want = lang == "zh"
        ? ["框选复制文字", "放进这一盘", "新开一盘", "复制整盘（文字＋截图）", "─", "这一盘：部署步骤（3）", "交给 AI（路径）", "最近的托盘", "─", "连接", "设置…", "帮助和权限…", "─", "退出 TossOver"]
        : ["Copy text from screen", "Add to this tray", "New tray", "Copy whole tray (text + screenshots)", "─", "This tray: 部署步骤 (3)", "Hand to AI (path)", "Recent trays", "─", "Connect", "Settings…", "Help & permissions…", "─", "Quit TossOver"]
    check(t == want, "menu-bar layout (\(lang)): \(t)")
    check(!menuTitles(m).contains { $0.contains("→") || $0.contains("框选放进") || $0.contains("then box") }, "no Box → prefixes (\(lang))")
    check(m.items[6].indentationLevel == 1, "hand-off sits under the tray header")
    check(menuTitles(m.items[9].submenu!) == [MenuText.connectAgent, "Phone AI test"], "Connect › Agent…, Phone AI… (\(lang))")
    check(m.items.last?.keyEquivalent == "q" && m.items[10].keyEquivalent == ",", "⌘Q and ⌘,")
    let d = NSMenu()
    MenuBuilder.fill(d, acts(dot: true, tray: false, phone: false), trayName: nil, count: 0)
    check(d.items.last?.title == MenuText.hideDot && !menuTitles(d).contains(MenuText.quit), "floating menu ends with Hide, no Quit (\(lang))")
    check(d.items[5].title == L("这一盘：空（下次截取开新盘）", "This tray: empty (the next capture starts one)") && !d.items[3].isEnabled && !d.items[6].isEnabled, "no tray: header says empty, copy items off")
    check(menuTitles(d.items[9].submenu!) == [MenuText.connectAgent], "public build: Connect › Agent… only")
}
Lang.forced = "zh"
menuLog = []
let mm = NSMenu(); MenuBuilder.fill(mm, acts(dot: false), trayName: "x", count: 1)
for i in [0, 1, 2, 3, 5, 6, 10, 11, 13] { (mm.items[i] as? ClosureItem)?.perform(Selector(("fire"))) }
(mm.items[9].submenu!.items[0] as? ClosureItem)?.perform(Selector(("fire")))
check(menuLog == ["capture \(HotkeyAction.copyText.rawValue)", "capture \(HotkeyAction.addToTray.rawValue)", "capture \(HotkeyAction.newTray.rawValue)", "whole", "open", "hand", "settings", "help", "quit", "agent"], "each item runs its action: \(menuLog)")
// Recent trays: current first with "(当前)", each with copy hand-off, copy whole, switch; All trays… last
let rdir = FileManager.default.temporaryDirectory.appendingPathComponent("tossover-menu-\(UUID().uuidString)")
setenv("TOSSOVER_ROOT", rdir.path, 1)
var rc = Capture(); rc.app = "Claude"; rc.windowTitle = "Plan A"; rc.text = "a"
let r1 = Tray(first: rc, now: t0); r1.add(rc, now: t0)
rc.windowTitle = "Plan B"
let r2 = Tray(first: rc, now: t0); r2.add(rc, now: t0)
var picked: [String] = []
let rm = MenuBuilder.recent([(TrayStore.info(r2.dir)!, true), (TrayStore.info(r1.dir)!, false)],
    copyHandOff: { picked.append("copy " + $0.meta.title) }, copyWhole: { picked.append("whole " + $0.meta.title) },
    switchTo: { picked.append("switch " + $0.meta.title) }, allTrays: { picked.append("all") }, now: t0)
check(rm.items.count == 4 && rm.items[0].title.contains("（当前）") && rm.items[0].title.contains("Plan B") && rm.items[3].title == "全部托盘…", "recent: current first, All trays… last: \(menuTitles(rm))")
check(menuTitles(rm.items[1].submenu!) == ["复制交接", "复制整盘（文字＋截图）", "切到这一盘"] && !rm.items[0].submenu!.items[2].isEnabled, "per tray: copy hand-off, copy whole, switch (off for the current one)")
for item in rm.items[1].submenu!.items + [rm.items[3]] { (item as? ClosureItem)?.perform(Selector(("fire"))) }
check(picked == ["copy \(r1.meta.title)", "whole \(r1.meta.title)", "switch \(r1.meta.title)", "all"], "recent actions: \(picked)")
unsetenv("TOSSOVER_ROOT")
try? FileManager.default.removeItem(at: rdir)

// Copy whole tray, one screenshot at a time (Casey, 2026-12-15)
let sepc = ChatClipboard.make(kt.text, sent: 0, count: 2, separate: true)
check(sepc.text.hasPrefix(L("（2 张截图按顺序贴在下面", "(The 2 screenshots follow below")) || sepc.images.count < 2, "separate: intro says they follow in order: \(sepc.text.prefix(40))")
check(ChatPaster.steps(ChatCopy(text: "t", images: ["/a.png", "/b.png"])) == [.text("t"), .image("/a.png"), .image("/b.png")], "paste steps: text, then each image")
check(!ChatPaster.canRun(ChatCopy(text: "t", images: ["/a.png"]), front: NSWorkspace.shared.frontmostApplication), "one screenshot: no paste run")
check(!ChatPaster.canRun(ChatCopy(text: "t", images: ["/a.png", "/b.png"]), front: nil), "no app in front: no paste run")
check(!ChatPaster.canRun(ChatCopy(text: "t", images: ["/a.png", "/b.png"]), front: NSRunningApplication.current), "TossOver itself in front: no paste run")
let sepSrc = try! String(contentsOfFile: "chatpaste.swift", encoding: .utf8)
check(!sepSrc.contains("virtualKey: 36") && !sepSrc.contains("virtualKey: 76"), "the paste run never presses Return")
check(ChatPaster.gap >= 0.08 && ChatPaster.gap <= 0.3, "gap between pastes within the tested 80–300 ms")

// ⌃⌥V pastes the whole tray (Casey, 2026-12-15)
check(HotkeyAction.pasteWhole.defaultShortcut.display == "⌃⌥V", "paste whole tray defaults to ⌃⌥V")
check(Set(HotkeyAction.allCases.map { $0.defaultShortcut.display }).count == HotkeyAction.allCases.count, "default shortcuts are all different")
let vClash = migrated { store($0, .copyText, HotkeyAction.pasteWhole.defaultShortcut) }   // the user put ⌃⌥V on copy text
check(vClash.data(forKey: HotkeyAction.pasteWhole.defaultsKey) == Data(), "clash with ⌃⌥V: paste whole tray starts switched off")
Lang.forced = "zh"
let vm = NSMenu(); MenuBuilder.fill(vm, acts(dot: false), trayName: "x", count: 1)
check(vm.items[3].title == "复制整盘（文字＋截图）  ⌃⌥V", "copy whole tray sits with the other shortcuts, showing ⌃⌥V: \(vm.items[3].title)")

// ⌃ / ⌥ read as "^" / "C" before a key letter, in Chinese text (Casey, 2026-12-15)
check(Formatter.cleanup("^CV快捷键") == "⌃⌥V 快捷键", "^CV before Chinese → ⌃⌥V, with the space back")
check(Formatter.cleanup("按 ^CB 放进这一盘，^N 新开") == "按 ⌃⌥B 放进这一盘，⌃N 新开", "^CB / ^N before Chinese")
check(Formatter.cleanup("按 ^C 停止") == "按 ⌃C 停止", "^C alone before Chinese → ⌃C")
check(Formatter.cleanup("x^2 平方；A^B 测试；^CV then") == "x^2 平方；A^B 测试；^CV then", "math, letters before ^ and no Chinese after stay")
check(Formatter.cleanup("press ^C to stop") == "press ^C to stop", "terminal ^C in English stays")

// OCR fixes from Casey's trays (2026-12-15)
check(Formatter.pickCandidate(["Power BI DAX) funnel", "Power BI DAX) funnel", "Power BI (DAX) funnel"], confidences: [1, 1, 1]) == "Power BI (DAX) funnel", "lost ( put back from a candidate")
check(Formatter.pickCandidate(["percentages and dates). PDF", "percentages and dates. PDF"], confidences: [1, 1]) == "percentages and dates). PDF", ") carried from the line before stays")
check(Formatter.pickCandidate(["page (the 1-2 page", "page the 1-2 page"], confidences: [1, 1]) == "page (the 1-2 page", "( carried to the next line stays")
check(Formatter.pickCandidate(["BI DAX) x", "BI (DAX) x"], confidences: [1, 0.5]) == "BI DAX) x", "a much less sure candidate is not taken")
let job = [OCRLine(text: "Data Analyst", box: CGRect(x: 0.017, y: 0.743, width: 0.099, height: 0.214), confidence: 1),
           OCRLine(text: "Apr 2026 - Present", box: CGRect(x: 0.836, y: 0.750, width: 0.141, height: 0.200), confidence: 1),
           OCRLine(text: "Developed and published a Power BI (DAX) funnel dashboard to Power BI Service with scheduled report refreshes for", box: CGRect(x: 0.033, y: 0.481, width: 0.891, height: 0.219), confidence: 1),
           OCRLine(text: "recurring monthly program reviews, revealing a 37% onboarding drop-off among young adults during a long interest survey and", box: CGRect(x: 0.048, y: 0.267, width: 0.933, height: 0.216), confidence: 1),
           OCRLine(text: "cutting it to 32% after streamlining the survey.", box: CGRect(x: 0.049, y: 0.067, width: 0.339, height: 0.216), confidence: 1)]
let jobText = Formatter.format(job, aspect: 1838.0 / 160)
check(jobText.components(separatedBy: "\n").count == 3 && jobText.components(separatedBy: "\n")[1] == "Apr 2026 - Present", "right-aligned date stays on its own line: \(jobText.prefix(80))")
check(jobText.hasSuffix("for recurring monthly program reviews, revealing a 37% onboarding drop-off among young adults during a long interest survey and cutting it to 32% after streamlining the survey."), "the wrapped bullet still joins")
check(Formatter.cleanup("全部托盘..") == "全部托盘…" && Formatter.cleanup("全部托盘...") == "全部托盘…" && Formatter.cleanup("v1.2.3 版本") == "v1.2.3 版本", ".. after Chinese → …")

check(MenuText.items(1) == "1 item" && MenuText.items(2) == "2 items" && MenuText.items(0) == "0 items", "1 item, 2 items")
let idir = FileManager.default.temporaryDirectory.appendingPathComponent("tossover-item-\(UUID().uuidString)")
setenv("TOSSOVER_ROOT", idir.path, 1)
Lang.forced = "en"
var ic = Capture(); ic.app = "Notes"; ic.windowTitle = "Single"; ic.text = "a"
let it1 = Tray(first: ic, now: t0); it1.add(ic, now: t0)
let oneRow = MenuBuilder.recent([(TrayStore.info(it1.dir)!, false)], copyHandOff: { _ in }, copyWhole: { _ in }, switchTo: { _ in }, allTrays: {}, now: t0)
check(oneRow.items[0].title.contains(" · 1 item · "), "recent row says 1 item: \(oneRow.items[0].title)")
Lang.forced = "zh"
unsetenv("TOSSOVER_ROOT")
try? FileManager.default.removeItem(at: idir)

print(failures == 0 ? "\nall passed" : "\n\(failures) failed")
exit(failures == 0 ? 0 : 1)
