// Phone capture: notes saved from Claude or ChatGPT on the phone reach this Mac through the
// TossOver relay (relay/ in this repo, a Cloudflare Worker). The relay seals each note to this
// Mac's X25519 public key on arrival; only this Mac holds the private key. TossOver picks the
// notes up, files each one as its own tray, then tells the relay to delete them.
// Foundation + CryptoKit only, so tests can run it against `npx wrangler dev`.
import CryptoKit
import Foundation

struct PhoneLink: Codable {
    var relay: String          // base URL the mailbox lives on
    var mailbox: String
    var token: String          // the Mac's secret for its mailbox
    var privateKey: String     // X25519, raw, base64; never leaves this Mac
}

struct PhoneNote: Codable {
    var title: String
    var content: String
    var client: String
    var savedAt: String
}

struct PhoneError: Error, CustomStringConvertible { var description: String }

enum PhoneRelay {
    /// The deployed relay (relay/, deployed 2026-12-07).
    static let builtIn = "https://tossover-relay.tossover-relay.workers.dev"
    static let info = "tossover-phone-v1"

    /// TOSSOVER_RELAY (tests, local `wrangler dev`) or the "relayURL" setting, else the built-in address.
    static var baseURL: String {
        if let e = ProcessInfo.processInfo.environment["TOSSOVER_RELAY"], !e.isEmpty { return e }
        if let d = UserDefaults.standard.string(forKey: "relayURL"), !d.isEmpty { return d }
        return builtIn
    }
    static var connectorURL: String { baseURL + "/mcp" }

    /// ~/Library/Application Support/TossOver/phone.json (mode 600). TOSSOVER_PHONE_FILE overrides it (tests).
    static var file: URL {
        if let f = ProcessInfo.processInfo.environment["TOSSOVER_PHONE_FILE"], !f.isEmpty { return URL(fileURLWithPath: f) }
        return FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/TossOver/phone.json")
    }

    static func load() -> PhoneLink? {
        guard let d = try? Data(contentsOf: file), let l = try? JSONDecoder().decode(PhoneLink.self, from: d) else { return nil }
        return l
    }

    static func store(_ l: PhoneLink?) throws {
        let fm = FileManager.default
        guard let l else { try? fm.removeItem(at: file); return }
        try fm.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(l).write(to: file, options: .atomic)
        try fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path)
    }

    // MARK: talking to the relay

    static func request(_ link: PhoneLink?, _ method: String, _ path: String, body: Any? = nil, base: String? = nil) async throws -> Any {
        guard let url = URL(string: (base ?? link?.relay ?? baseURL) + path), url.scheme != nil else {
            throw PhoneError(description: L("还没有中转服务地址", "No relay address yet"))
        }
        var r = URLRequest(url: url, timeoutInterval: 20)
        r.httpMethod = method
        if let link { r.setValue("Bearer \(link.mailbox).\(link.token)", forHTTPHeaderField: "Authorization") }
        if let body {
            r.setValue("application/json", forHTTPHeaderField: "Content-Type")
            r.httpBody = try JSONSerialization.data(withJSONObject: body)
        }
        let (data, resp) = try await URLSession.shared.data(for: r)
        let status = (resp as? HTTPURLResponse)?.statusCode ?? 0
        let json = (try? JSONSerialization.jsonObject(with: data)) ?? [:]
        if status == 401 { throw PhoneError(description: "unauthorized") }
        guard (200..<300).contains(status) else {
            throw PhoneError(description: "relay \(status): \((json as? [String: Any])?["error"] ?? "")")
        }
        return json
    }

    /// A new key pair and mailbox. Saved to `file`.
    static func register(base: String = baseURL) async throws -> PhoneLink {
        let key = Curve25519.KeyAgreement.PrivateKey()
        let j = try await request(nil, "POST", "/mac/register",
                                  body: ["publicKey": key.publicKey.rawRepresentation.base64EncodedString()], base: base)
        guard let d = j as? [String: Any], let mb = d["mailbox"] as? String, let tok = d["token"] as? String else {
            throw PhoneError(description: "relay: bad register reply")
        }
        let link = PhoneLink(relay: base, mailbox: mb, token: tok, privateKey: key.rawRepresentation.base64EncodedString())
        try store(link)
        return link
    }

    /// A pairing code for one AI app ("ABCD-2345"), valid for `expiresIn` seconds.
    static func pairingCode(_ link: PhoneLink) async throws -> (code: String, expiresIn: Int) {
        let d = try await request(link, "POST", "/mac/pair") as? [String: Any] ?? [:]
        guard let c = d["code"] as? String else { throw PhoneError(description: "relay: no code") }
        return (c, d["expiresIn"] as? Int ?? 600)
    }

    /// Names of the AI apps connected so far, and notes waiting.
    static func status(_ link: PhoneLink) async throws -> (clients: [String], pending: Int) {
        let d = try await request(link, "GET", "/mac/status") as? [String: Any] ?? [:]
        let clients = (d["clients"] as? [[String: Any]] ?? []).compactMap { $0["name"] as? String }
        return (clients, d["pending"] as? Int ?? 0)
    }

    /// Deletes the mailbox on the relay (connected AIs stop working) and the key here.
    static func unpair(_ link: PhoneLink) async throws {
        do { _ = try await request(link, "DELETE", "/mac/mailbox") }
        catch let e as PhoneError where e.description == "unauthorized" {}   // already gone
        try store(nil)
    }

    // MARK: pickup

    static func open(_ box: String, with privateKey: String) throws -> PhoneNote {
        struct Sealed: Codable { var v: Int; var epk: String; var nonce: String; var ct: String }
        guard let bd = box.data(using: .utf8), let s = try? JSONDecoder().decode(Sealed.self, from: bd), s.v == 1,
              let epk = Data(base64Encoded: s.epk), let nonce = Data(base64Encoded: s.nonce), let ct = Data(base64Encoded: s.ct),
              ct.count >= 16, let kd = Data(base64Encoded: privateKey) else {
            throw PhoneError(description: "unreadable note")
        }
        let priv = try Curve25519.KeyAgreement.PrivateKey(rawRepresentation: kd)
        let shared = try priv.sharedSecretFromKeyAgreement(with: Curve25519.KeyAgreement.PublicKey(rawRepresentation: epk))
        let key = shared.hkdfDerivedSymmetricKey(using: SHA256.self, salt: epk + priv.publicKey.rawRepresentation,
                                                 sharedInfo: Data(info.utf8), outputByteCount: 32)
        let sealed = try AES.GCM.SealedBox(nonce: AES.GCM.Nonce(data: nonce), ciphertext: ct.dropLast(16), tag: ct.suffix(16))
        return try JSONDecoder().decode(PhoneNote.self, from: AES.GCM.open(sealed, using: key))
    }

    /// One tray per note: "<date> · <title>", source "Claude (手机)", the note as its only item, no screenshot.
    @discardableResult
    static func file(_ note: PhoneNote) -> Tray {
        let when = ISO8601DateFormatter.withFraction.date(from: note.savedAt)
            ?? ISO8601DateFormatter().date(from: note.savedAt) ?? Date()
        var c = Capture()
        c.app = L("\(note.client)（手机）", "\(note.client) (phone)")
        c.windowTitle = note.title
        c.text = note.content
        let tray = Tray(first: c, now: when)
        tray.add(c, now: when, withShot: false)
        return tray
    }

    /// Fetches waiting notes, files them, and has the relay delete the ones filed. Returns the new trays.
    static func pickUp(_ link: PhoneLink) async throws -> [Tray] {
        let d = try await request(link, "GET", "/mac/notes") as? [String: Any] ?? [:]
        var trays: [Tray] = [], done: [String] = []
        for n in d["notes"] as? [[String: Any]] ?? [] {
            guard let id = n["id"] as? String, let box = n["box"] as? String else { continue }
            guard let note = try? open(box, with: link.privateKey) else {
                done.append(id)   // sealed to another key (an old pairing): it can never be opened here
                continue
            }
            trays.append(file(note))
            done.append(id)
        }
        if !done.isEmpty { _ = try await request(link, "POST", "/mac/ack", body: ["ids": done]) }
        return trays
    }
}

extension ISO8601DateFormatter {
    static let withFraction: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter(); f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]; return f
    }()
}
