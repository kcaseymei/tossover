// "Copy for chat": the tray for ChatGPT / Claude in a browser or the Claude desktop app, which cannot open
// a file path. The clipboard gets clean text (sources, jump links, recognized text, notes; no screenshot paths)
// and the screenshots as images, so one paste brings both.
//
// Paste experiment (2026-12-14, a local test page; see plans/one-tray.md "Copy for chat"):
// one pasteboard item with the text, then one PNG item per screenshot.
// WebKit (Safari) gives the page the text and every image; Chromium (Chrome, the Claude desktop app) gives
// the text and only the first image. File URLs give Chrome no text at all, so they are not used.
import AppKit

struct ChatCopy: Equatable {
    var text: String
    var images: [String]   // screenshot paths, in the order "image 1, image 2 …" in the text
}

enum ChatClipboard {
    /// The tray's markdown made into chat text. Each screenshot line becomes "（截图：附图 k）";
    /// when part of the tray was handed off before, only the new items' screenshots are attached.
    static func make(_ trayText: String, sent: Int = 0, count: Int = 0,
                     exists: (String) -> Bool = { FileManager.default.fileExists(atPath: $0) }) -> ChatCopy {
        var out: [String] = [], images: [String] = []
        var n = 0
        for line in trayText.components(separatedBy: "\n") {
            if line.hasPrefix("## ") {
                n = line.range(of: "^## (?:材料|Item) (\\d+) · ", options: .regularExpression)
                    .flatMap { Int(line[$0].filter(\.isNumber)) } ?? 0
            }
            if line.hasPrefix("截图：") || line.hasPrefix("Screenshot: ") {
                let path = String(line.drop(while: { $0 != "：" && $0 != ":" }).dropFirst()).trimmingCharacters(in: .whitespaces)
                if !path.isEmpty, n > sent, exists(path) {
                    images.append(path)
                    out.append(L("（截图：附图 \(images.count)）", "(Screenshot: attached image \(images.count))"))
                }
                continue   // a path means nothing to a web chat
            }
            out.append(line)
        }
        var text = out.joined(separator: "\n")
        if let note = TrayStore.sentNote(sent: sent, count: count) { text = note + "\n\n" + text }
        if !images.isEmpty {
            let intro = images.count == 1
                ? L("（截图作为图片一起贴上了。）", "(The screenshot is pasted along with this text as an image.)")
                : L("（\(images.count) 张截图作为图片一起贴上了，按附图 1–\(images.count) 的顺序。）",
                    "(\(images.count) screenshots are pasted along with this text as images, in order: image 1–\(images.count).)")
            text = intro + "\n\n" + text
        }
        return ChatCopy(text: text, images: images)
    }

    /// One item with the text, then one PNG item per screenshot (unreadable files are left out).
    static func items(_ c: ChatCopy) -> [NSPasteboardItem] {
        let t = NSPasteboardItem()
        t.setString(c.text, forType: .string)
        var items = [t]
        for path in c.images {
            guard let d = png(path) else { continue }
            let it = NSPasteboardItem()
            it.setData(d, forType: .png)
            items.append(it)
        }
        return items
    }

    static func write(_ c: ChatCopy, to pb: NSPasteboard = .general) {
        pb.clearContents()
        pb.writeObjects(items(c))
    }

    /// The file's bytes when it is a PNG already, otherwise converted.
    static func png(_ path: String) -> Data? {
        guard let d = FileManager.default.contents(atPath: path) else { return nil }
        if d.starts(with: [0x89, 0x50, 0x4E, 0x47]) { return d }
        return NSBitmapImageRep(data: d)?.representation(using: .png, properties: [:])
    }
}
