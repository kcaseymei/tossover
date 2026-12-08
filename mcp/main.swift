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
        "description": "Get one TossOver tray: its markdown (quoted source text, source app/URL/file, the user's notes on the 批注： / Note: lines, and the user's request under the last heading, ## 我的要求 / ## My request) plus the absolute paths of the screenshots. Read the screenshot files when the text alone is not enough. Without a name it returns the latest tray. By default the tray is marked as fetched, so the user's next capture starts a new tray.",
        "inputSchema": [
            "type": "object",
            "properties": [
                "name": ["type": "string", "description": "Tray folder name or title, or part of it. Omit for the latest tray."],
                "mark_fetched": ["type": "boolean", "description": "Mark the tray as fetched (default true). Pass false to only peek."],
            ],
        ],
    ],
    [
        "name": "mark_tray_fetched",
        "description": "Mark a TossOver tray as fetched (done) without reading it, so the user's next capture starts a new tray. Nothing is deleted. Without a name it marks the latest tray.",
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
        out += mark ? "Marked as fetched: the user's next capture starts a new tray.\n" : "Not marked as fetched (peek only).\n"
        return (out + "\n---\n\n" + text, false)
    case "mark_tray_fetched":
        guard let t = TrayStore.find(wanted) else { return missing() }
        TrayStore.markFetched(t.dir)
        return ("Marked as fetched: \(t.meta.title). The user's next capture starts a new tray. Nothing was deleted.", false)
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
            "serverInfo": ["name": "tossover", "version": "0.2"],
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
