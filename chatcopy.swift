// "Copy for chat": the tray for ChatGPT / Claude in a browser or the Claude desktop app, which cannot open
// a file path. The clipboard gets clean text (sources, jump links, recognized text, notes; no screenshot paths)
// and the screenshots as images, so one paste brings both.
//
// Paste experiment (2026-12-14, a local test page; see plans/one-tray.md "Copy for chat"): WebKit (Safari)
// takes text + several images in one paste, Chromium (Chrome, the Claude desktop app) only text + the first image.
// So (Casey, 2026-12-14) several screenshots are stitched into one image, labelled 附图 1…n top to bottom:
// the clipboard holds one item with the text and one PNG item.
import AppKit

struct ChatCopy: Equatable {
    var text: String
    var images: [String]   // screenshot paths, in the order "image 1, image 2 …" in the text
}

enum ChatClipboard {
    /// The tray's markdown made into chat text. Each screenshot line becomes "（截图：附图 k）";
    /// when part of the tray was handed off before, only the new items' screenshots are attached.
    /// separate: the screenshots are pasted one by one after the text (chatpaste.swift), not stitched.
    static func make(_ trayText: String, sent: Int = 0, count: Int = 0, separate: Bool = false,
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
            let intro = separate && images.count > 1
                ? L("（\(images.count) 张截图按顺序贴在下面，是附图 1–\(images.count)。）",
                    "(The \(images.count) screenshots follow below in order: image 1–\(images.count).)")
                : images.count == 1
                ? L("（截图作为图片一起贴上了。）", "(The screenshot is pasted along with this text as an image.)")
                : L("（\(images.count) 张截图拼成了一张图一起贴上，从上到下是附图 1–\(images.count)。）",
                    "(\(images.count) screenshots are pasted along with this text as one image, top to bottom: image 1–\(images.count).)")
            text = intro + "\n\n" + text
        }
        return ChatCopy(text: text, images: images)
    }

    /// One item with the text, then one PNG item: the screenshot, or all of them stitched together.
    static func items(_ c: ChatCopy) -> [NSPasteboardItem] {
        let t = NSPasteboardItem()
        t.setString(c.text, forType: .string)
        var items = [t]
        if let d = c.images.count == 1 ? png(c.images[0]) : stitch(c.images) {
            let it = NSPasteboardItem()
            it.setData(d, forType: .png)
            items.append(it)
        }
        return items
    }

    /// Screenshots one under another on white, each under a "附图 k" label. Wider ones are scaled down to
    /// `maxWidth`; narrower ones keep their size. nil when none can be read.
    static func stitch(_ paths: [String], maxWidth: CGFloat = 1600) -> Data? {
        let reps = paths.compactMap { p -> (Int, NSBitmapImageRep)? in
            guard let d = FileManager.default.contents(atPath: p), let r = NSBitmapImageRep(data: d) else { return nil }
            return (paths.firstIndex(of: p)! + 1, r)
        }
        guard !reps.isEmpty else { return nil }
        let pad: CGFloat = 16, label: CGFloat = 40
        let width = min(maxWidth, reps.map { CGFloat($0.1.pixelsWide) }.max()!)
        let sizes = reps.map { (_, r) -> NSSize in
            let w = CGFloat(r.pixelsWide), h = CGFloat(r.pixelsHigh), k = min(1, width / w)
            return NSSize(width: (w * k).rounded(), height: (h * k).rounded())
        }
        let height = sizes.reduce(pad) { $0 + label + $1.height + pad }
        guard let out = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(width + 2 * pad), pixelsHigh: Int(height),
                                         bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                         colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { return nil }
        out.size = NSSize(width: width + 2 * pad, height: height)   // 1 point = 1 pixel
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: out)
        NSColor.white.setFill()
        NSRect(x: 0, y: 0, width: out.size.width, height: height).fill()
        var top = pad   // from the top; AppKit draws from the bottom
        let attrs: [NSAttributedString.Key: Any] = [.font: NSFont.boldSystemFont(ofSize: 24), .foregroundColor: NSColor.black]
        for ((n, r), size) in zip(reps, sizes) {
            (L("附图 \(n)", "Image \(n)") as NSString).draw(at: NSPoint(x: pad, y: height - top - 32), withAttributes: attrs)
            top += label
            r.draw(in: NSRect(x: pad, y: height - top - size.height, width: size.width, height: size.height))
            top += size.height + pad
        }
        NSGraphicsContext.restoreGraphicsState()
        return out.representation(using: .png, properties: [:])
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
