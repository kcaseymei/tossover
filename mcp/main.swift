// tossover-mcp: a local MCP server (stdio, one JSON-RPC message per line) that lets an agent
// such as Claude Code read TossOver trays without the user pasting anything.
// It only reads ~/TossOver/trays and writes one marker file ("fetched") per tray; it never deletes.
import Foundation

let tools: [[String: Any]] = [
    [
        "name": "list_trays",
        "description": "List TossOver trays (batches of screen captures the user collected for an agent), most recently used first. Shows each tray's name, number of captures, last capture time and whether an agent already fetched it.",
        "inputSchema": [
            "type": "object",
            "properties": ["limit": ["type": "integer", "description": "How many trays to list (default 10)."]],
        ],
    ],
    [
        "name": "get_tray",
        "description": "Get one TossOver tray: its markdown (quoted source text, source app/URL/file, the user's notes on the 批注： / Note: lines, and the user's request under the last heading, ## 我的要求 / ## My request) plus the absolute paths of the screenshots. Read the screenshot files when the text alone is not enough; captures marked '⚠ 这段以截图为准' / '⚠ Read the screenshot for this one' (charts, formulas, diagrams, hard-to-read text) are listed at the top, and for those the screenshot is the source, not the text. Without a name it returns the latest tray. By default the tray is marked as fetched: it stays open for the user's next captures, and the items so far count as seen, so the next get_tray says which items are new.",
        "inputSchema": [
            "type": "object",
            "properties": [
                "name": ["type": "string", "description": "Tray folder name or title, or part of it. Omit for the latest tray."],
                "mark_fetched": ["type": "boolean", "description": "Mark the tray as fetched (default true). Pass false to only peek."],
            ],
        ],
    ],
    [
        "name": "search_trays",
        "description": "Search all of the user's TossOver trays, old ones included, for a word or phrase (case-insensitive). Searches the captured text, the user's notes, sources and tray titles. Returns, for each hit, the tray name, date, capture number, source and a snippet. Read-only: nothing is marked as fetched. Use get_tray with the tray name (and mark_fetched false) to read a whole tray.",
        "inputSchema": [
            "type": "object",
            "properties": [
                "query": ["type": "string", "description": "Word or phrase to look for."],
                "limit": ["type": "integer", "description": "Most hits to return (default 20)."],
            ],
            "required": ["query"],
        ],
    ],
    [
        "name": "mark_tray_fetched",
        "description": "Mark a TossOver tray as fetched without reading it: the items so far count as seen, and the next get_tray says which items are new. The tray stays open; the user starts a new one themselves. Nothing is deleted. Without a name it marks the latest tray.",
        "inputSchema": [
            "type": "object",
            "properties": ["name": ["type": "string", "description": "Tray folder name or title, or part of it. Omit for the latest tray."]],
        ],
    ],
]

func describe(_ t: TrayInfo) -> String {
    "\(t.meta.title)\n  folder: \(t.dir.path)\n  captures: \(t.meta.count) · last capture: \(TrayStore.fmt("yyyy-MM-dd HH:mm", t.meta.lastCapture)) · \(t.fetched ? "fetched" : "not fetched yet")"
}

/// Returns (text, isError).
func call(_ name: String, _ args: [String: Any]) -> (String, Bool) {
    let wanted = args["name"] as? String
    func missing() -> (String, Bool) {
        let all = TrayStore.list()
        if all.isEmpty { return ("No trays yet in \(TrayStore.root.path). The user adds captures with ⌘⇧1 in TossOver.", true) }
        return ("No tray matches \"\(wanted ?? "")\". Trays:\n" + all.prefix(10).map { "- " + $0.dir.lastPathComponent }.joined(separator: "\n"), true)
    }
    switch name {
    case "list_trays":
        let all = TrayStore.list()
        if all.isEmpty { return ("No trays yet in \(TrayStore.root.path).", false) }
        let limit = max(1, (args["limit"] as? Int) ?? 10)
        var out = all.prefix(limit).enumerated().map { "\($0.offset + 1). " + describe($0.element) }.joined(separator: "\n")
        if all.count > limit { out += "\n… \(all.count - limit) more" }
        return (out, false)
    case "get_tray":
        guard let t = TrayStore.find(wanted) else { return missing() }
        guard let text = try? String(contentsOf: t.file, encoding: .utf8) else { return ("Could not read \(t.file.path)", true) }
        let mark = (args["mark_fetched"] as? Bool) ?? true
        if mark { TrayStore.markFetched(t.dir) }
        let shots = t.screenshots
        var out = "Tray: \(t.meta.title)\nFile: \(t.file.path)\n"
        out += shots.isEmpty ? "Screenshots: none\n" : "Screenshots (read these files to see the originals):\n" + shots.map { "- " + $0 }.joined(separator: "\n") + "\n"
        if let sent = t.meta.sentCount, sent > 0, t.meta.count > sent {
            out += "Items 1–\(sent) were handed off before: treat them as context. Items \(sent + 1)–\(t.meta.count) are new.\n"
        }
        let pictures = TrayStore.imageFirstCaptures(text)
        if !pictures.isEmpty {
            out += "Read the screenshot instead of trusting the text for these captures (charts, formulas, diagrams or text that was hard to read):\n"
                + pictures.map { "- capture \($0.n): \($0.shot)" }.joined(separator: "\n") + "\n"
        }
        out += mark ? "Marked as fetched: the tray stays open; the user's next captures are added here, after the items you have now, and the next get_tray says which are new.\n" : "Not marked as fetched (peek only).\n"
        return (out + "\n---\n\n" + text, false)
    case "search_trays":
        let q = (args["query"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return ("Give a query to search for.", true) }
        let limit = max(1, (args["limit"] as? Int) ?? 20)
        let hits = TrayStore.search(q, limit: limit)
        if hits.isEmpty { return ("No tray contains \"\(q)\".", false) }
        let out = hits.enumerated().map { i, h -> String in
            var s = "\(i + 1). \(h.tray) · \(TrayStore.fmt("yyyy-MM-dd HH:mm", h.date))"
            s += h.capture > 0 ? " · capture \(h.capture)" : " · title or request"
            if !h.source.isEmpty { s += "\n   source: \(h.source)" }
            s += "\n   \(h.snippet)\n   file: \(h.file.path)"
            return s
        }.joined(separator: "\n")
        return ("\(hits.count) hit\(hits.count == 1 ? "" : "s") for \"\(q)\"" + (hits.count == limit ? " (limit reached)" : "") + ":\n" + out, false)
    case "mark_tray_fetched":
        guard let t = TrayStore.find(wanted) else { return missing() }
        TrayStore.markFetched(t.dir)
        return ("Marked as fetched: \(t.meta.title). The tray stays open; the user's next captures are added to it and count as new. Nothing was deleted.", false)
    default:
        return ("Unknown tool: \(name)", true)
    }
}

func send(_ obj: [String: Any]) {
    guard let d = try? JSONSerialization.data(withJSONObject: obj, options: [.withoutEscapingSlashes]) else { return }
    FileHandle.standardOutput.write(d)
    FileHandle.standardOutput.write(Data("\n".utf8))
}

while let line = readLine(strippingNewline: true) {
    guard !line.trimmingCharacters(in: .whitespaces).isEmpty else { continue }
    guard let msg = (try? JSONSerialization.jsonObject(with: Data(line.utf8))) as? [String: Any] else {
        send(["jsonrpc": "2.0", "id": NSNull(), "error": ["code": -32700, "message": "Parse error"]])
        continue
    }
    guard let id = msg["id"], !(id is NSNull) else { continue }   // notifications need no answer
    let method = msg["method"] as? String ?? ""
    let params = msg["params"] as? [String: Any] ?? [:]
    func reply(_ result: [String: Any]) { send(["jsonrpc": "2.0", "id": id, "result": result]) }
    switch method {
    case "initialize":
        reply([
            "protocolVersion": params["protocolVersion"] as? String ?? "2024-11-05",
            "capabilities": ["tools": [String: Any]()],
            "serverInfo": ["name": "tossover", "version": "0.6.1"],
        ])
    case "ping":
        reply([:])
    case "tools/list":
        reply(["tools": tools])
    case "tools/call":
        let (text, isError) = call(params["name"] as? String ?? "", params["arguments"] as? [String: Any] ?? [:])
        reply(["content": [["type": "text", "text": text]], "isError": isError])
    default:
        send(["jsonrpc": "2.0", "id": id, "error": ["code": -32601, "message": "Method not found: \(method)"]])
    }
}
