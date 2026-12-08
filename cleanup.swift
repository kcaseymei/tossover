// Old trays: screenshots and then whole trays go to the Trash after a set time (Settings → Trays).
// Defaults: screenshots after 30 days, the whole tray after a year, sent or not.
// "Age" is the time since the tray's last capture. The tray in use is never touched.
// Nothing is deleted: everything goes to the Trash, where it can be dragged back until the Trash is emptied.
import Foundation

struct CleanupSettings: Equatable {
    var shotDays: Int?        // nil = keep screenshots
    var trayDays: Int?        // nil = keep trays
    var includeUnsent: Bool   // also trays that were never handed off or fetched

    static let shotChoices: [Int?] = [7, 30, 90, 365, nil]
    static let trayChoices: [Int?] = [90, 365, nil]
    static let defaults = CleanupSettings(shotDays: 30, trayDays: 365, includeUnsent: true)

    /// Stored in UserDefaults; 0 means "keep".
    static var current: CleanupSettings {
        get {
            let d = UserDefaults.standard
            func days(_ key: String, _ fallback: Int?) -> Int? {
                guard d.object(forKey: key) != nil else { return fallback }
                let v = d.integer(forKey: key)
                return v > 0 ? v : nil
            }
            return CleanupSettings(shotDays: days("cleanup.shotDays", defaults.shotDays),
                                   trayDays: days("cleanup.trayDays", defaults.trayDays),
                                   includeUnsent: d.object(forKey: "cleanup.includeUnsent") as? Bool ?? defaults.includeUnsent)
        }
        set {
            let d = UserDefaults.standard
            d.set(newValue.shotDays ?? 0, forKey: "cleanup.shotDays")
            d.set(newValue.trayDays ?? 0, forKey: "cleanup.trayDays")
            d.set(newValue.includeUnsent, forKey: "cleanup.includeUnsent")
        }
    }

    /// A tray never keeps its text for a shorter time than its screenshots.
    var fixed: CleanupSettings {
        var s = self
        if let t = s.trayDays, let p = s.shotDays, t < p { s.trayDays = p }
        if s.trayDays != nil && s.shotDays == nil { s.shotDays = s.trayDays }
        return s
    }
}

enum Cleanup {
    struct Plan: Equatable {
        var shots: [URL] = []   // screenshots to move to the Trash
        var trays: [URL] = []   // whole tray folders to move to the Trash
        var isEmpty: Bool { shots.isEmpty && trays.isEmpty }
    }

    static func isSent(_ dir: URL) -> Bool {
        let fm = FileManager.default
        return fm.fileExists(atPath: dir.appendingPathComponent("fetched").path)
            || fm.fileExists(atPath: dir.appendingPathComponent("handed-off").path)
    }

    static func plan(_ s: CleanupSettings, trays: [TrayInfo], keep: URL? = nil, now: Date = Date()) -> Plan {
        let s = s.fixed
        var p = Plan()
        for t in trays {
            if let k = keep, t.dir.resolvingSymlinksInPath().path == k.resolvingSymlinksInPath().path { continue }
            if !s.includeUnsent && !isSent(t.dir) { continue }
            let age = now.timeIntervalSince(t.meta.lastCapture) / 86400
            if let d = s.trayDays, age > Double(d) {
                p.trays.append(t.dir)
            } else if let d = s.shotDays, age > Double(d) {
                let files = (try? FileManager.default.contentsOfDirectory(at: t.dir, includingPropertiesForKeys: nil)) ?? []
                p.shots += files.filter { $0.pathExtension.lowercased() == "png" }.sorted { $0.path < $1.path }
            }
        }
        return p
    }

    /// The marker written in place of a cleared screenshot's path.
    static let clearedNotes = ["（截图已清理，移到了废纸篓）", "(screenshot cleared; moved to the Trash)"]

    /// Moves the plan to the Trash and notes cleared screenshots in each tray's markdown.
    /// `remove` is the Trash by default; tests pass a plain delete.
    @discardableResult
    static func run(_ p: Plan, remove: (URL) throws -> Void = { try FileManager.default.trashItem(at: $0, resultingItemURL: nil) }) -> (shots: Int, trays: Int) {
        var shots = 0, trays = 0
        var touched = Set<URL>()
        for f in p.shots where (try? remove(f)) != nil {
            shots += 1
            touched.insert(f.deletingLastPathComponent())
        }
        for dir in touched { noteCleared(in: dir) }
        for d in p.trays where (try? remove(d)) != nil { trays += 1 }
        return (shots, trays)
    }

    /// Rewrites "截图：<path>" / "Screenshot: <path>" lines whose file is gone, so an agent does not go looking for it.
    static func noteCleared(in dir: URL) {
        let file = dir.appendingPathComponent(TrayStore.fileName)
        guard var text = try? String(contentsOf: file, encoding: .utf8) else { return }
        var lines = text.components(separatedBy: "\n")
        var changed = false
        for (i, line) in lines.enumerated() {
            for (prefix, note) in [("截图：", clearedNotes[0]), ("Screenshot: ", clearedNotes[1])] where line.hasPrefix(prefix) {
                let path = String(line.dropFirst(prefix.count)).trimmingCharacters(in: .whitespaces)
                if !path.isEmpty, !clearedNotes.contains(path), !FileManager.default.fileExists(atPath: path) {
                    lines[i] = prefix + note
                    changed = true
                }
            }
        }
        guard changed else { return }
        text = lines.joined(separator: "\n")
        try? text.write(to: file, atomically: true, encoding: .utf8)
    }

    // MARK: words for the settings window

    static func dayLabel(_ d: Int?) -> String {
        switch d {
        case nil: return L("一直留着", "Keep")
        case 365?: return L("一年后", "After a year")
        case let n?: return L("\(n) 天后", "After \(n) days")
        }
    }

    static func summary(_ p: Plan) -> String {
        if p.isEmpty { return L("按现在的设置，下次清理不会移走任何东西。", "With these settings, the next cleanup moves nothing.") }
        return L("按现在的设置，下次清理会把 \(p.shots.count) 张截图、\(p.trays.count) 盘移到废纸篓。",
                 "With these settings, the next cleanup moves \(p.shots.count) screenshots and \(p.trays.count) trays to the Trash.")
    }
}
