// Mac pickup against a running local relay (`cd relay && npx wrangler dev`). Run with relay/test/mac-pickup.sh.
// Registers a mailbox, gets a pairing code, has relay/test/e2e.mjs play the phone AI and save a note,
// then picks the note up into a temporary tray folder and checks the relay deleted it.
import Foundation

Lang.forced = "zh"
var failures = 0
func check(_ ok: Bool, _ what: String) { print(ok ? "ok   \(what)" : "FAIL \(what)"); if !ok { failures += 1 } }

let tmp = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("tossover-phone-\(UUID().uuidString)")
setenv("TOSSOVER_ROOT", tmp.appendingPathComponent("trays").path, 1)
setenv("TOSSOVER_PHONE_FILE", tmp.appendingPathComponent("phone.json").path, 1)
defer { try? FileManager.default.removeItem(at: tmp) }
let relayDir = CommandLine.arguments[1]
let text = "# 手机上的结论\n\n中转加密存放，Mac 取走后删除。✅"

func phoneSaves(_ code: String) -> Bool {
    let p = Process()
    p.executableURL = URL(fileURLWithPath: "/usr/bin/env")
    p.arguments = ["node", relayDir + "/test/e2e.mjs", "--phone", code, text]
    try? p.run(); p.waitUntilExit()
    return p.terminationStatus == 0
}

let sem = DispatchSemaphore(value: 0)
Task {
    defer { sem.signal() }
    do {
        let link = try await PhoneRelay.register()
        let mode = (try? FileManager.default.attributesOfItem(atPath: PhoneRelay.file.path))?[.posixPermissions] as? Int
        check(PhoneRelay.load()?.mailbox == link.mailbox && mode == 0o600, "key and mailbox saved, file mode 600")
        let (code, expires) = try await PhoneRelay.pairingCode(link)
        check(code.count == 9 && expires == 600, "pairing code \(code)")
        check(phoneSaves(code), "phone AI paired with the code and saved a note")
        let st = try await PhoneRelay.status(link)
        check(st.clients == ["Claude"] && st.pending == 1, "status: Claude connected, 1 note waiting")
        let trays = try await PhoneRelay.pickUp(link)
        check(trays.count == 1, "picked up one note")
        if let t = trays.first {
            let md = (try? String(contentsOf: t.file, encoding: .utf8)) ?? ""
            check(t.meta.title.hasSuffix(" · Phone note"), "tray title: \(t.meta.title)")
            check(md.contains("## 材料 1 · Claude（手机） · Phone note"), "item heading names the phone AI")
            check(md.contains("> # 手机上的结论\n>\n> 中转加密存放，Mac 取走后删除。✅"), "content intact")
            check(!md.contains("截图："), "no screenshot line")
            check(TrayStore.list().count == 1, "the tray is listed for agents (list_trays)")
        }
        check(try await PhoneRelay.pickUp(link).isEmpty, "nothing left on the relay after pickup")
        try await PhoneRelay.unpair(link)
        check(PhoneRelay.load() == nil, "unpair removes the key here")
        do { _ = try await PhoneRelay.status(link); check(false, "mailbox gone on the relay") }
        catch { check("\(error)" == "unauthorized", "mailbox gone on the relay") }
    } catch {
        check(false, "error: \(error)")
    }
}
sem.wait()
print(failures == 0 ? "\nall Mac pickup checks passed" : "\n\(failures) FAILED")
exit(failures == 0 ? 0 : 1)
