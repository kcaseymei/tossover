// The menu-bar menu and the floating-button menu share one layout (Casey, 2026-12-15):
//   框选复制文字 ⌃⌥C · 放进这一盘 ⌃⌥B · 新开一盘 ⌃⌥N
//   ─ 这一盘：<name>（N）  › 交给 AI（路径） › 复制整盘（文字＋截图） · 最近的托盘 ›
//   ─ 连接 › · 设置… · 帮助和权限…
//   ─ 退出 TossOver (menu bar) or 隐藏悬浮按钮 (floating button)
import AppKit

/// A menu item that runs a closure, so both menus can share one builder.
final class ClosureItem: NSMenuItem {
    private var run: (() -> Void)?
    convenience init(_ title: String, key: String = "", _ run: (() -> Void)?) {
        self.init(title: title, action: run == nil ? nil : #selector(fire), keyEquivalent: key)
        self.run = run
        target = self
        isEnabled = run != nil
    }
    @objc private func fire() { run?() }
}

enum MenuText {
    static var handOff: String { L("交给 AI（路径）", "Hand to AI (path)") }
    static var copyWhole: String { L("复制整盘（文字＋截图）", "Copy whole tray (text + screenshots)") }
    static var recent: String { L("最近的托盘", "Recent trays") }
    static var copyHandOff: String { L("复制交接", "Copy hand-off") }
    static var switchTo: String { L("切到这一盘", "Switch to this tray") }
    static var allTrays: String { L("全部托盘…", "All trays…") }
    static var connect: String { L("连接", "Connect") }
    /// "1 item", "2 items" (Casey, 2026-12-15).
    static func items(_ n: Int) -> String { n == 1 ? "1 item" : "\(n) items" }
    static var connectAgent: String { L("连接 Agent…", "Agent…") }
    static var settings: String { L("设置…", "Settings…") }
    static var help: String { L("帮助和权限…", "Help & permissions…") }
    static var quit: String { L("退出 TossOver", "Quit TossOver") }
    static var hideDot: String { L("隐藏悬浮按钮", "Hide floating button") }

    /// "这一盘：部署步骤…（3）"; note: why the next capture starts a new tray, if it does.
    static func trayHeader(_ name: String?, count: Int, note: String = "") -> String {
        guard let name else { return L("这一盘：空（下次截取开新盘）", "This tray: empty (the next capture starts one)") }
        return L("这一盘：\(name)（\(count)）", "This tray: \(name) (\(count))") + note
    }
}

struct MenuActions {
    var capture: (HotkeyAction) -> Void
    var openTray: () -> Void
    var handOff: (() -> Void)?        // nil: no tray yet
    var copyWhole: (() -> Void)?
    var recent: () -> NSMenu
    var connectAgent: (() -> Void)?   // nil: not offered here
    var connectPhone: (title: String, run: () -> Void)?   // PHONE builds only; the title lives in main.swift so the public build has no phone text
    var settings: () -> Void
    var help: () -> Void
    var last: (title: String, key: String, run: () -> Void)   // Quit, or Hide floating button
}

enum MenuBuilder {
    /// Fills `menu` with the shared layout. trayName nil: no current tray.
    static func fill(_ menu: NSMenu, _ a: MenuActions, trayName: String?, count: Int, note: String = "") {
        menu.removeAllItems()
        menu.autoenablesItems = false
        // Everything with a shortcut sits together at the top (Casey, 2026-12-15).
        for action in [HotkeyAction.copyText, .addToTray, .newTray] {
            let key = Hotkeys.shared.display(action)
            menu.addItem(ClosureItem(key.isEmpty ? action.title : action.title + "  " + key) { a.capture(action) })
        }
        let kv = Hotkeys.shared.display(.pasteWhole)
        menu.addItem(ClosureItem(kv.isEmpty ? MenuText.copyWhole : MenuText.copyWhole + "  " + kv, a.copyWhole))
        menu.addItem(.separator())
        menu.addItem(ClosureItem(MenuText.trayHeader(trayName, count: count, note: note), a.openTray))
        let hand = ClosureItem(MenuText.handOff, a.handOff)
        hand.indentationLevel = 1
        menu.addItem(hand)
        let recent = NSMenuItem(title: MenuText.recent, action: nil, keyEquivalent: "")
        recent.submenu = a.recent()
        menu.addItem(recent)
        menu.addItem(.separator())
        let connect = NSMenuItem(title: MenuText.connect, action: nil, keyEquivalent: "")
        let sub = NSMenu()
        sub.autoenablesItems = false
        if let agent = a.connectAgent { sub.addItem(ClosureItem(MenuText.connectAgent, agent)) }
        if let phone = a.connectPhone { sub.addItem(ClosureItem(phone.title, phone.run)) }
        if !sub.items.isEmpty { connect.submenu = sub; menu.addItem(connect) }
        menu.addItem(ClosureItem(MenuText.settings, key: ",", a.settings))
        menu.addItem(ClosureItem(MenuText.help, a.help))
        menu.addItem(.separator())
        menu.addItem(ClosureItem(a.last.title, key: a.last.key, a.last.run))
    }

    /// One row per recent tray (current first), each with copy hand-off, copy whole tray and switch;
    /// "All trays…" at the bottom opens the folder.
    static func recent(_ trays: [(info: TrayInfo, isCurrent: Bool)],
                       copyHandOff: @escaping (TrayInfo) -> Void, copyWhole: @escaping (TrayInfo) -> Void,
                       switchTo: @escaping (TrayInfo) -> Void, allTrays: @escaping () -> Void, now: Date = Date()) -> NSMenu {
        let menu = NSMenu()
        menu.autoenablesItems = false
        if trays.isEmpty { menu.addItem(ClosureItem(L("还没有托盘", "No trays yet"), nil)) }
        for (info, isCurrent) in trays {
            let when = TrayStore.fmt(Calendar.current.isDate(info.meta.lastCapture, inSameDayAs: now) ? "HH:mm" : "M/d HH:mm", info.meta.lastCapture)
            let title = short(info.meta.title) + L(" · \(info.meta.count) 段 · \(when)", " · \(MenuText.items(info.meta.count)) · \(when)")
                + (isCurrent ? L("（当前）", " (current)") : "")
            let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
            let sub = NSMenu()
            sub.autoenablesItems = false
            sub.addItem(ClosureItem(MenuText.copyHandOff) { copyHandOff(info) })
            sub.addItem(ClosureItem(MenuText.copyWhole) { copyWhole(info) })
            sub.addItem(ClosureItem(MenuText.switchTo, isCurrent ? nil : { switchTo(info) }))
            item.submenu = sub
            menu.addItem(item)
        }
        menu.addItem(.separator())
        menu.addItem(ClosureItem(MenuText.allTrays, allTrays))
        return menu
    }

    /// A tray name short enough for a menu row.
    static func short(_ s: String, max: Int = 28) -> String { s.count > max ? String(s.prefix(max)) + "…" : s }
}
