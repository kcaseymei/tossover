// "Connect to an agent…": one row per installed agent (Claude Code, Claude desktop app, Codex, Cursor) with its state
// and a Connect / Disconnect button. Every change is shown in full and needs a confirm first.
import AppKit

final class ConnectWindow: NSObject, NSWindowDelegate {
    private var panel: NSPanel?
    private var stack: NSStackView!

    func show() {
        if panel == nil { build() }
        refresh()
        NSApp.activate(ignoringOtherApps: true)
        panel?.center()
        panel?.makeKeyAndOrderFront(nil)
    }

    /// After a language change.
    func reset() { panel?.close(); panel = nil }

    private func build() {
        let p = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 460, height: 200),
                        styleMask: [.titled, .closable], backing: .buffered, defer: false)
        p.title = L("连接到 agent", "Connect to an agent")
        p.isReleasedWhenClosed = false
        p.delegate = self
        stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 10
        stack.edgeInsets = NSEdgeInsets(top: 16, left: 18, bottom: 16, right: 18)
        stack.translatesAutoresizingMaskIntoConstraints = false
        let content = NSView()
        content.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            stack.topAnchor.constraint(equalTo: content.topAnchor),
            stack.bottomAnchor.constraint(equalTo: content.bottomAnchor),
            stack.widthAnchor.constraint(equalToConstant: 460),
        ])
        p.contentView = content
        panel = p
    }

    private func refresh() {
        stack.arrangedSubviews.forEach { $0.removeFromSuperview() }
        let intro = NSTextField(wrappingLabelWithString: L(
            "接上以后，agent 可以自己来取最新的收集盘，也能搜索以前的盘。每次改动前都会先给你看要改什么。",
            "Once connected, the agent can fetch your latest tray itself and search older ones. You see every change before it is made."))
        intro.preferredMaxLayoutWidth = 424
        stack.addArrangedSubview(intro)

        if AgentConnect.serverPathIsTemporary {
            let warn = NSTextField(wrappingLabelWithString: L(
                "TossOver 现在是从临时位置运行的。请先把它拖进“应用程序”文件夹，重新打开后再连接。",
                "TossOver is running from a temporary location. Move it into Applications, open it again, then connect."))
            warn.textColor = .systemOrange
            warn.preferredMaxLayoutWidth = 424
            stack.addArrangedSubview(warn)
            panel?.setContentSize(stack.fittingSize)
            return
        }

        let agents = AgentConnect.installed
        if agents.isEmpty {
            stack.addArrangedSubview(NSTextField(wrappingLabelWithString: L(
                "没有找到 Claude Code、Claude 桌面版、Codex 或 Cursor。装好其中一个后再打开这里。",
                "Claude Code, the Claude desktop app, Codex or Cursor was not found. Open this again after installing one.")))
        }
        for a in agents {
            let name = NSTextField(labelWithString: a.name)
            name.font = .systemFont(ofSize: 13, weight: .semibold)
            name.widthAnchor.constraint(equalToConstant: 100).isActive = true
            let state = NSTextField(labelWithString: "")
            state.lineBreakMode = .byTruncatingMiddle
            state.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
            let button = NSButton(title: "", target: self, action: #selector(pressed(_:)))
            button.bezelStyle = .rounded
            button.tag = Agent.allCases.firstIndex(of: a)!
            switch AgentConnect.link(a) {
            case .connected:
                state.stringValue = L("已连接", "Connected"); state.textColor = .systemGreen
                button.title = L("断开", "Disconnect")
            case .notConnected:
                state.stringValue = L("未连接", "Not connected"); state.textColor = .secondaryLabelColor
                button.title = L("连接", "Connect")
            case .other(let cmd):
                state.stringValue = L("已有别的 tossover 条目", "Another tossover entry")
                state.textColor = .systemOrange
                state.toolTip = cmd
                button.title = L("替换…", "Replace…")
            }
            let row = NSStackView(views: [name, state, NSView(), button])
            row.orientation = .horizontal
            row.widthAnchor.constraint(equalToConstant: 424).isActive = true
            stack.addArrangedSubview(row)
        }
        let foot = NSTextField(wrappingLabelWithString: L(
            "连接后，在 agent 里说“读我最新的 TossOver 收集盘”即可。改过的配置文件旁边会留一份 .tossover-backup 备份。",
            "Then ask the agent to \"read my latest TossOver tray\". Each changed config file keeps a .tossover-backup copy next to it."))
        foot.font = .systemFont(ofSize: 11)
        foot.textColor = .secondaryLabelColor
        foot.preferredMaxLayoutWidth = 424
        stack.addArrangedSubview(foot)
        panel?.setContentSize(stack.fittingSize)
    }

    @objc private func pressed(_ sender: NSButton) {
        let a = Agent.allCases[sender.tag]
        let connect = AgentConnect.link(a) != .connected
        let plan = AgentConnect.plan(a, connect: connect)

        let alert = NSAlert()
        alert.messageText = connect ? L("连接 \(a.name)？", "Connect \(a.name)?") : L("断开 \(a.name)？", "Disconnect \(a.name)?")
        alert.informativeText = L("会做下面这些改动：", "This is exactly what will change:")
        let text = NSTextView(frame: NSRect(x: 0, y: 0, width: 420, height: 10))
        text.string = plan.summary
        text.font = .monospacedSystemFont(ofSize: 11, weight: .regular)
        text.isEditable = false
        text.drawsBackground = false
        text.textContainer?.widthTracksTextView = true
        text.layoutManager?.ensureLayout(for: text.textContainer!)
        let h = min(260, (text.layoutManager?.usedRect(for: text.textContainer!).height ?? 80) + 8)
        let scroll = NSScrollView(frame: NSRect(x: 0, y: 0, width: 420, height: h))
        scroll.documentView = text
        scroll.hasVerticalScroller = true
        scroll.drawsBackground = false
        text.frame.size.height = max(h, text.frame.height)
        alert.accessoryView = scroll
        alert.addButton(withTitle: connect ? L("连接", "Connect") : L("断开", "Disconnect"))
        alert.addButton(withTitle: L("取消", "Cancel"))
        guard alert.runModal() == .alertFirstButtonReturn else { return }

        do {
            _ = try plan.apply()
            let done = NSAlert()
            done.messageText = connect ? L("\(a.name) 已连接", "\(a.name) is connected") : L("\(a.name) 已断开", "\(a.name) is disconnected")
            done.informativeText = connect
                ? a == .claudeDesktop ? AgentConnect.restartDesktop : L("如果 \(a.name) 正在运行，重开一个新对话（或重启它）后生效。", "If \(a.name) is running, start a new session (or restart it) to pick this up.")
                : L("备份在 \(plan.file.path) 旁边。", "The backup is next to \(plan.file.path).")
            done.runModal()
        } catch {
            let fail = NSAlert()
            fail.alertStyle = .warning
            fail.messageText = L("没有改成", "That did not work")
            fail.informativeText = "\(error)"
            fail.runModal()
        }
        refresh()
    }
}
