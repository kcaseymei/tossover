// "连接手机 AI…": connect Claude or ChatGPT on the phone, so "TossOver 记下来" there lands in a tray here.
// Shows the connector address, a pairing code (one per AI app, 10 minutes), the AI apps connected so far,
// and Disconnect. The relay and the encryption are in phone.swift.
import AppKit

final class PhoneWindow: NSObject, NSWindowDelegate {
    private var panel: NSPanel?
    private var stack: NSStackView!
    private var code: (text: String, until: Date)?
    private var clients: [String] = []
    private var error: String?
    private var working = false
    private var timer: Timer?
    private weak var codeLabel: NSTextField?
    var onConnected: (() -> Void)?   // pick up right away
    private let width: CGFloat = 440

    func show() {
        if panel == nil { build() }
        refresh()
        NSApp.activate(ignoringOtherApps: true)
        panel?.center()
        panel?.makeKeyAndOrderFront(nil)
        loadStatus()
    }

    /// After a language change.
    func reset() { panel?.close(); panel = nil }

    func windowWillClose(_ notification: Notification) { timer?.invalidate(); timer = nil }

    private func build() {
        let p = NSPanel(contentRect: NSRect(x: 0, y: 0, width: width + 36, height: 200),
                        styleMask: [.titled, .closable], backing: .buffered, defer: false)
        p.title = L("连接手机 AI", "Connect phone AI")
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
            stack.widthAnchor.constraint(equalToConstant: width + 36),
        ])
        p.contentView = content
        panel = p
    }

    private func label(_ s: String, size: CGFloat = 13, weight: NSFont.Weight = .regular, color: NSColor = .labelColor) -> NSTextField {
        let t = NSTextField(wrappingLabelWithString: s)
        t.font = .systemFont(ofSize: size, weight: weight)
        t.textColor = color
        t.preferredMaxLayoutWidth = width
        return t
    }

    private func button(_ title: String, _ sel: Selector) -> NSButton {
        let b = NSButton(title: title, target: self, action: sel)
        b.bezelStyle = .rounded
        b.isEnabled = !working
        return b
    }

    private func refresh() {
        guard stack != nil else { return }
        stack.arrangedSubviews.forEach { $0.removeFromSuperview() }
        stack.addArrangedSubview(label(L(
            "在手机上的 Claude 或 ChatGPT 里说“TossOver 记下来”，内容会存成这台 Mac 上的一个收集盘，agent 用 list_trays 就能读到。",
            "Say \"save this to TossOver\" in Claude or ChatGPT on your phone; it becomes a tray on this Mac that agents read with list_trays.")))

        if PhoneRelay.baseURL.isEmpty {
            stack.addArrangedSubview(label(L("手机中转服务还没上线，这一版还不能连接。", "The phone relay is not online yet; this version cannot connect."), color: .systemOrange))
            fit(); return
        }

        // 1. The connector address.
        stack.addArrangedSubview(label(L("1. 在 Claude 或 ChatGPT 里添加连接器，地址：", "1. Add a connector in Claude or ChatGPT with this address:"), weight: .semibold))
        let url = NSTextField(labelWithString: PhoneRelay.connectorURL)
        url.font = .monospacedSystemFont(ofSize: 12, weight: .regular)
        url.isSelectable = true
        let copy = button(L("拷贝", "Copy"), #selector(copyURL))
        let row = NSStackView(views: [url, NSView(), copy])
        row.widthAnchor.constraint(equalToConstant: width).isActive = true
        stack.addArrangedSubview(row)
        stack.addArrangedSubview(label(L(
            "Claude：在网页或桌面版 设置 → 连接器 → 添加自定义连接器（手机 App 会跟着能用）。ChatGPT：网页版 设置 → 应用 → 高级设置 → 开发者模式，再新建应用。",
            "Claude: on the web or desktop, Settings → Connectors → Add custom connector (the phone app then has it too). ChatGPT: on the web, Settings → Apps → Advanced settings → Developer mode, then create an app."),
            size: 11, color: .secondaryLabelColor))

        // 2. The pairing code.
        stack.addArrangedSubview(label(L("2. 连接时会打开一个页面，填这个配对码：", "2. A page opens while connecting; enter this pairing code:"), weight: .semibold))
        if let c = code, c.until > Date() {
            let big = NSTextField(labelWithString: c.text)
            big.font = .monospacedSystemFont(ofSize: 26, weight: .semibold)
            big.isSelectable = true
            let left = NSTextField(labelWithString: "")
            left.textColor = .secondaryLabelColor
            codeLabel = left
            tick()
            let codeRow = NSStackView(views: [big, left, NSView(), button(L("换一个", "New code"), #selector(newCode))])
            codeRow.widthAnchor.constraint(equalToConstant: width).isActive = true
            stack.addArrangedSubview(codeRow)
            stack.addArrangedSubview(label(L("一个配对码只能连一个 App；连第二个 App 时再生成一个。", "Each code connects one app; make another for a second app."), size: 11, color: .secondaryLabelColor))
        } else {
            stack.addArrangedSubview(button(L("生成配对码", "Make a pairing code"), #selector(newCode)))
        }

        // Connected apps.
        if PhoneRelay.load() != nil {
            let names = clients.isEmpty ? L("还没有", "none yet") : clients.joined(separator: L("、", ", "))
            let state = NSTextField(labelWithString: L("已连接：", "Connected: ") + names)
            state.textColor = clients.isEmpty ? .secondaryLabelColor : .systemGreen
            let bottom = NSStackView(views: [state, NSView(), button(L("全部断开…", "Disconnect all…"), #selector(disconnect))])
            bottom.widthAnchor.constraint(equalToConstant: width).isActive = true
            stack.addArrangedSubview(bottom)
        }
        if let e = error { stack.addArrangedSubview(label(e, size: 12, color: .systemRed)) }
        stack.addArrangedSubview(label(L(
            "隐私：手机上存的内容经过 TossOver 中转，到达时加密，只有这台 Mac 能打开；Mac 取走后中转端立即删除。中转在内容到达的一瞬间能看到明文，因为 AI 发来的是明文。",
            "Privacy: phone notes pass through the TossOver relay. They are encrypted on arrival so only this Mac can open them, and deleted once the Mac picks them up. The relay sees the plain text for a moment on arrival, because the AI sends plain text."),
            size: 11, color: .secondaryLabelColor))
        fit()
    }

    private func fit() { panel?.setContentSize(stack.fittingSize) }

    private func tick() {
        guard let c = code else { return }
        let s = Int(c.until.timeIntervalSinceNow)
        if s <= 0 { code = nil; timer?.invalidate(); timer = nil; refresh(); return }
        codeLabel?.stringValue = L("还剩 \(s / 60):\(String(format: "%02d", s % 60))", "\(s / 60):\(String(format: "%02d", s % 60)) left")
        if timer == nil {
            timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in self?.tick() }
        }
    }

    /// Who is connected; while a code is showing, also notices a new connection.
    private func loadStatus() {
        guard let link = PhoneRelay.load() else { return }
        Task { @MainActor in
            if let s = try? await PhoneRelay.status(link) {
                let added = s.clients.count > clients.count
                clients = s.clients
                if added && code != nil { code = nil; onConnected?() }
                refresh()
            }
        }
    }

    @objc private func copyURL() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(PhoneRelay.connectorURL, forType: .string)
    }

    @objc private func newCode() {
        working = true; error = nil; refresh()
        Task { @MainActor in
            defer { working = false; refresh() }
            do {
                let link: PhoneLink
                if let l = PhoneRelay.load() { link = l } else { link = try await PhoneRelay.register() }
                let c = try await PhoneRelay.pairingCode(link)
                code = (c.code, Date().addingTimeInterval(TimeInterval(c.expiresIn)))
                // Watch for the app connecting while the code is up.
                Task { @MainActor in
                    for _ in 0..<60 {
                        try? await Task.sleep(nanoseconds: 10_000_000_000)
                        guard self.code != nil, self.panel?.isVisible == true else { return }
                        self.loadStatus()
                    }
                }
            } catch {
                self.error = L("没连上中转服务：", "Could not reach the relay: ") + "\(error)"
            }
        }
    }

    @objc private func disconnect() {
        let a = NSAlert()
        a.messageText = L("断开所有手机 AI？", "Disconnect all phone AI apps?")
        a.informativeText = L("中转端的邮箱和还没取走的内容会删掉，Claude / ChatGPT 里的连接器会失效。以后要用再重新配对。",
                              "The mailbox on the relay and anything not picked up yet are deleted; the connectors in Claude / ChatGPT stop working. Pair again to use it later.")
        a.addButton(withTitle: L("断开", "Disconnect"))
        a.addButton(withTitle: L("取消", "Cancel"))
        guard a.runModal() == .alertFirstButtonReturn, let link = PhoneRelay.load() else { return }
        working = true; refresh()
        Task { @MainActor in
            defer { working = false; refresh() }
            do { try await PhoneRelay.unpair(link); clients = []; code = nil }
            catch { self.error = L("没断开：", "Not disconnected: ") + "\(error)" }
        }
    }
}
