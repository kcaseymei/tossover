// Connecting tossover-mcp to agents: Claude Code, Codex, Cursor and the Claude desktop app.
// The app shows the exact change and asks first (connectwindow.swift); this file only plans and applies.
// Every config file is copied to "<file>.tossover-backup-<time>" before it is changed.
// Foundation only, so tests can run it against a temporary home folder (TOSSOVER_HOME).
import Foundation

enum Agent: String, CaseIterable {
    case claudeCode, claudeDesktop, codex, cursor

    var name: String {
        switch self {
        case .claudeCode: return "Claude Code"
        case .claudeDesktop: return L("Claude 桌面版", "Claude desktop app")
        case .codex: return "Codex"
        case .cursor: return "Cursor"
        }
    }
}

enum Link: Equatable {
    case notConnected
    case connected               // a tossover entry that runs this app's tossover-mcp
    case other(String)           // a tossover entry that runs something else (shown, never replaced silently)
}

/// A change ready to show the user and then apply.
struct Plan {
    var agent: Agent
    var connect: Bool
    var summary: String          // what the user reads before confirming
    var file: URL                // the config file that changes (backed up first)
    var apply: () throws -> String
}

struct ConnectError: Error, CustomStringConvertible { var description: String }

enum AgentConnect {
    static let serverName = "tossover"

    static var home: URL {
        if let h = ProcessInfo.processInfo.environment["TOSSOVER_HOME"], !h.isEmpty { return URL(fileURLWithPath: h) }
        return FileManager.default.homeDirectoryForCurrentUser
    }

    /// The MCP server next to the running app binary.
    static var serverPath: String {
        if let p = ProcessInfo.processInfo.environment["TOSSOVER_MCP_PATH"], !p.isEmpty { return p }   // development
        return Bundle.main.bundleURL.appendingPathComponent("Contents/MacOS/tossover-mcp").path
    }

    /// macOS runs a downloaded app from a temporary copy until it is moved; that path would not last.
    static var serverPathIsTemporary: Bool { serverPath.contains("/AppTranslocation/") }

    static func configFile(_ a: Agent) -> URL {
        switch a {
        case .claudeCode: return home.appendingPathComponent(".claude.json")
        case .codex: return home.appendingPathComponent(".codex/config.toml")
        case .cursor: return home.appendingPathComponent(".cursor/mcp.json")
        // Claude desktop app, local MCP servers (support.claude.com 10949351; checked 2026-12-14)
        case .claudeDesktop: return home.appendingPathComponent("Library/Application Support/Claude/claude_desktop_config.json")
        }
    }

    // MARK: which agents are installed

    /// Apps started from the Dock have no shell PATH, so look in the usual install places.
    static func claudeBinary() -> String? {
        let h = home.path
        let candidates = ["\(h)/.local/bin/claude", "\(h)/.claude/local/claude", "/opt/homebrew/bin/claude",
                          "/usr/local/bin/claude", "\(h)/.npm-global/bin/claude", "\(h)/.bun/bin/claude", "\(h)/.volta/bin/claude"]
        return candidates.first { FileManager.default.isExecutableFile(atPath: $0) }
    }

    static func isInstalled(_ a: Agent) -> Bool {
        let fm = FileManager.default
        let h = home.path
        switch a {
        case .claudeCode:
            return claudeBinary() != nil
        case .codex:
            return fm.fileExists(atPath: "\(h)/.codex")
                || ["/opt/homebrew/bin/codex", "/usr/local/bin/codex", "\(h)/.local/bin/codex"].contains { fm.isExecutableFile(atPath: $0) }
        case .claudeDesktop:
            return fm.fileExists(atPath: "/Applications/Claude.app") || fm.fileExists(atPath: "\(h)/Applications/Claude.app")
                || fm.fileExists(atPath: "\(h)/Library/Application Support/Claude")
        case .cursor:
            return fm.fileExists(atPath: "/Applications/Cursor.app") || fm.fileExists(atPath: "\(h)/Applications/Cursor.app")
                || fm.fileExists(atPath: "\(h)/.cursor")
        }
    }

    static var installed: [Agent] { Agent.allCases.filter(isInstalled) }

    // MARK: current state

    static func link(_ a: Agent, server: String = serverPath) -> Link {
        guard let command = currentCommand(a) else { return .notConnected }
        return command == server ? .connected : .other(command)
    }

    /// The command of the existing tossover entry, if there is one.
    static func currentCommand(_ a: Agent) -> String? {
        let file = configFile(a)
        switch a {
        case .claudeCode, .cursor, .claudeDesktop:
            guard let d = try? Data(contentsOf: file),
                  let obj = (try? JSONSerialization.jsonObject(with: d)) as? [String: Any],
                  let servers = obj["mcpServers"] as? [String: Any],
                  let entry = servers[serverName] as? [String: Any] else { return nil }
            return entry["command"] as? String ?? (entry["url"] as? String) ?? "(an entry without a command)"
        case .codex:
            guard let text = try? String(contentsOf: file, encoding: .utf8),
                  let range = TOML.tableRange(text, "mcp_servers.\(serverName)") else { return nil }
            return TOML.stringValue(String(text[range]), key: "command") ?? "(an entry without a command)"
        }
    }

    // MARK: plans

    static func plan(_ a: Agent, connect: Bool, server: String = serverPath) -> Plan {
        let file = configFile(a)
        let backupNote = L("改之前会先备份到 \(file.lastPathComponent).tossover-backup-<时间>。",
                           "The file is first backed up to \(file.lastPathComponent).tossover-backup-<time>.")
        let replacing = currentCommand(a).map { old in
            L("会替换现有的 tossover 条目（现在运行的是 \(old)）。", "This replaces the existing tossover entry (it now runs \(old)).")
        }
        switch a {
        case .claudeCode:
            let bin = claudeBinary() ?? "claude"
            var steps: [[String]] = []
            if connect {
                if replacing != nil { steps.append([bin, "mcp", "remove", "--scope", "user", serverName]) }
                steps.append([bin, "mcp", "add", "--scope", "user", serverName, "--", server])
            } else {
                steps.append([bin, "mcp", "remove", "--scope", "user", serverName])
            }
            let shown = steps.map { $0.map(shellQuote).joined(separator: " ") }.joined(separator: "\n")
            let summary = [L("会运行：", "Runs:"), shown, "", L("它会修改 \(file.path) 里的 mcpServers。", "It changes mcpServers in \(file.path)."),
                           connect ? (replacing ?? "") : "", backupNote].filter { !$0.isEmpty }.joined(separator: "\n")
            return Plan(agent: a, connect: connect, summary: summary, file: file) {
                try backup(file)
                var out = ""
                for s in steps { out += try run(s) }
                return out
            }
        case .codex:
            let block = "[mcp_servers.\(serverName)]\ncommand = \(TOML.quote(server))\nargs = []\n"
            let summary: String
            if connect {
                summary = [L("会在 \(file.path) 末尾加上：", "Adds to the end of \(file.path):"), "", block,
                           replacing ?? "", backupNote].filter { !$0.isEmpty }.joined(separator: "\n")
            } else {
                summary = [L("会从 \(file.path) 删除 [mcp_servers.\(serverName)] 这一段（含它的子表）。",
                             "Removes the [mcp_servers.\(serverName)] table (and its sub-tables) from \(file.path)."),
                           backupNote].joined(separator: "\n")
            }
            return Plan(agent: a, connect: connect, summary: summary, file: file) {
                try backup(file)
                var text = (try? String(contentsOf: file, encoding: .utf8)) ?? ""
                text = TOML.removeTable(text, "mcp_servers.\(serverName)")
                if connect {
                    if !text.isEmpty && !text.hasSuffix("\n") { text += "\n" }
                    if !text.isEmpty { text += "\n" }
                    text += block
                }
                try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
                try text.write(to: file, atomically: true, encoding: .utf8)
                return ""
            }
        case .cursor, .claudeDesktop:
            let entry = "\"\(serverName)\": { \"command\": \"\(server)\", \"args\": [] }"
            let summary: String
            if connect {
                summary = [L("会在 \(file.path) 的 mcpServers 里加上：", "Adds to mcpServers in \(file.path):"), "", entry, "",
                           L("文件会重新排版，其他条目保持不变。", "The file is re-formatted; other entries stay as they are."),
                           replacing ?? "", backupNote, a == .claudeDesktop ? restartDesktop : ""].filter { !$0.isEmpty }.joined(separator: "\n")
            } else {
                summary = [L("会从 \(file.path) 的 mcpServers 删除 \"\(serverName)\"。", "Removes \"\(serverName)\" from mcpServers in \(file.path)."),
                           backupNote].joined(separator: "\n")
            }
            return Plan(agent: a, connect: connect, summary: summary, file: file) {
                try backup(file)
                var obj: [String: Any] = [:]
                if let d = try? Data(contentsOf: file), !d.isEmpty {
                    guard let o = (try? JSONSerialization.jsonObject(with: d)) as? [String: Any] else {
                        throw ConnectError(description: L("\(file.path) 不是有效的 JSON，没有改动。", "\(file.path) is not valid JSON; nothing was changed."))
                    }
                    obj = o
                }
                var servers = obj["mcpServers"] as? [String: Any] ?? [:]
                if connect { servers[serverName] = ["command": server, "args": [String]()] } else { servers[serverName] = nil }
                obj["mcpServers"] = servers
                let d = try JSONSerialization.data(withJSONObject: obj, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
                try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
                try d.write(to: file, options: .atomic)
                return ""
            }
        }
    }

    /// The desktop app reads its config only at start.
    static let restartDesktop = L("改完要完全退出 Claude 桌面版（⌘Q）再打开，才会生效。",
                                  "Quit the Claude desktop app completely (⌘Q) and open it again to pick this up.")

    // MARK: helpers

    /// Copies the file next to itself; returns the copy, or nil when there was nothing to copy.
    @discardableResult
    static func backup(_ file: URL, now: Date = Date()) throws -> URL? {
        guard FileManager.default.fileExists(atPath: file.path) else { return nil }
        let copy = file.deletingLastPathComponent()
            .appendingPathComponent(file.lastPathComponent + ".tossover-backup-" + TrayStore.fmt("yyyyMMdd-HHmmss", now))
        try? FileManager.default.removeItem(at: copy)
        try FileManager.default.copyItem(at: file, to: copy)
        return copy
    }

    static func run(_ args: [String]) throws -> String {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: args[0])
        p.arguments = Array(args.dropFirst())
        var env = ProcessInfo.processInfo.environment
        env["PATH"] = "/opt/homebrew/bin:/usr/local/bin:\(home.path)/.local/bin:/usr/bin:/bin:" + (env["PATH"] ?? "")
        p.environment = env
        let pipe = Pipe()
        p.standardOutput = pipe; p.standardError = pipe
        try p.run()
        let out = String(data: pipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
        p.waitUntilExit()
        guard p.terminationStatus == 0 else {
            throw ConnectError(description: out.trimmingCharacters(in: .whitespacesAndNewlines))
        }
        return out
    }

    static func shellQuote(_ s: String) -> String {
        s.range(of: "^[A-Za-z0-9_./=-]+$", options: .regularExpression) != nil ? s : "'" + s.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }
}

/// Just enough TOML for one table of Codex's config.
enum TOML {
    static func quote(_ s: String) -> String {
        "\"" + s.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"") + "\""
    }

    private static func header(_ line: Substring) -> String? {
        let t = line.trimmingCharacters(in: .whitespaces)
        guard t.hasPrefix("["), let end = t.firstIndex(of: "]") else { return nil }
        return t[t.index(after: t.startIndex)..<end].trimmingCharacters(in: CharacterSet(charactersIn: "[] "))
    }

    /// From the table's header line to the next table that is not one of its sub-tables.
    static func tableRange(_ text: String, _ name: String) -> Range<String.Index>? {
        var start: String.Index?
        var i = text.startIndex
        while i < text.endIndex {
            let lineEnd = text[i...].firstIndex(of: "\n").map { text.index(after: $0) } ?? text.endIndex
            if let h = header(text[i..<lineEnd]) {
                if start == nil {
                    if h == name { start = i }
                } else if h != name && !h.hasPrefix(name + ".") {
                    return start!..<i
                }
            }
            i = lineEnd
        }
        return start.map { $0..<text.endIndex }
    }

    static func stringValue(_ table: String, key: String) -> String? {
        for line in table.split(separator: "\n") {
            let parts = line.split(separator: "=", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespaces) }
            guard parts.count == 2, parts[0] == key else { continue }
            var v = parts[1]
            if v.hasPrefix("\""), let end = v.dropFirst().firstIndex(of: "\"") { v = String(v[v.index(after: v.startIndex)..<end]) }
            else if v.hasPrefix("'"), let end = v.dropFirst().firstIndex(of: "'") { v = String(v[v.index(after: v.startIndex)..<end]) }
            return v.replacingOccurrences(of: "\\\\", with: "\\")
        }
        return nil
    }

    /// The text without that table (and its sub-tables); blank lines it leaves behind are tidied.
    static func removeTable(_ text: String, _ name: String) -> String {
        guard let r = tableRange(text, name) else { return text }
        var before = String(text[..<r.lowerBound])
        let after = String(text[r.upperBound...])
        while before.hasSuffix("\n\n") { before.removeLast() }
        if after.isEmpty { while before.hasSuffix("\n\n") { before.removeLast() } ; return before }
        return before + (before.isEmpty || before.hasSuffix("\n\n") ? "" : "\n") + after
    }
}
