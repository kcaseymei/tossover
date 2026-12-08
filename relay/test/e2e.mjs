// End-to-end check against a running `npx wrangler dev` (default http://127.0.0.1:8787).
//   node test/e2e.mjs                    full run: this script plays both the Mac and the phone AI
//   node test/e2e.mjs --phone CODE TEXT  only the phone side: pair with CODE, save TEXT (for the Swift pickup test)
import { webcrypto as crypto, createHash, randomBytes } from "node:crypto";

const BASE = process.env.RELAY ?? "http://127.0.0.1:8787";
const REDIRECT = "https://claude.ai/api/mcp/auth_callback";
let failures = 0;
const check = (ok, what) => { console.log(`${ok ? "ok  " : "FAIL"} ${what}`); if (!ok) failures++; };
const b64 = (u) => Buffer.from(u).toString("base64");
const b64url = (u) => Buffer.from(u).toString("base64url");

async function post(path, body, headers = {}) {
  return fetch(BASE + path, { method: "POST", headers: { "Content-Type": "application/json", ...headers }, body: JSON.stringify(body) });
}

// ---------- the phone AI: OAuth with the pairing code, then MCP ----------
async function connectPhone(code, clientName = "Claude", wrongFirst = false) {
  const reg = await post("/register", { client_name: clientName, redirect_uris: [REDIRECT], token_endpoint_auth_method: "none", grant_types: ["authorization_code", "refresh_token"], response_types: ["code"] });
  const client = await reg.json();
  check(reg.status === 201 && client.client_id, `${clientName}: dynamic client registration`);
  const verifier = b64url(randomBytes(32));
  const challenge = b64url(createHash("sha256").update(verifier).digest());
  const q = new URLSearchParams({ response_type: "code", client_id: client.client_id, redirect_uri: REDIRECT, code_challenge: challenge, code_challenge_method: "S256", state: "s1", scope: "tossover:save", resource: `${BASE}/mcp` });
  const page = await fetch(`${BASE}/authorize?${q}`);
  const html = await page.text();
  const handle = /name="handle" value="([^"]+)"/.exec(html)?.[1];
  check(page.status === 200 && handle && html.includes(clientName), `${clientName}: consent page asks for the pairing code`);
  const cookie = (page.headers.getSetCookie?.() ?? []).map((c) => c.split(";")[0]).join("; ");
  const submit = (c) => fetch(`${BASE}/authorize`, { method: "POST", redirect: "manual", headers: { "Content-Type": "application/x-www-form-urlencoded", Cookie: cookie }, body: new URLSearchParams({ handle, code: c, decision: "approve" }) });
  if (wrongFirst) {
    const bad = await submit("ZZZZ-ZZZZ");
    check(bad.status === 400 && (await bad.text()).includes(handle), "wrong code: page shown again, same form");
  }
  const ok = await submit(code);
  const loc = ok.headers.get("Location") ?? "";
  const authCode = new URL(loc, BASE).searchParams.get("code");
  check(ok.status === 302 && loc.startsWith(REDIRECT) && authCode, `${clientName}: right code redirects back with an authorization code`);
  const tok = await fetch(`${BASE}/token`, { method: "POST", headers: { "Content-Type": "application/x-www-form-urlencoded" }, body: new URLSearchParams({ grant_type: "authorization_code", code: authCode, redirect_uri: REDIRECT, client_id: client.client_id, code_verifier: verifier, resource: `${BASE}/mcp` }) });
  const t = await tok.json();
  check(tok.status === 200 && t.access_token, `${clientName}: token exchange`);
  return t.access_token;
}

async function rpc(token, method, params, id = 1) {
  const r = await fetch(`${BASE}/mcp`, { method: "POST", headers: { "Content-Type": "application/json", Accept: "application/json, text/event-stream", Authorization: `Bearer ${token}` }, body: JSON.stringify({ jsonrpc: "2.0", id, method, params }) });
  return { status: r.status, body: r.status === 200 ? await r.json() : await r.text() };
}

async function save(token, title, content) {
  const r = await rpc(token, "tools/call", { name: "save_to_tossover", arguments: { title, content } });
  return r.body?.result;
}

// ---------- the Mac ----------
async function macRegister() {
  const keys = await crypto.subtle.generateKey({ name: "X25519" }, true, ["deriveBits"]);
  const pub = new Uint8Array(await crypto.subtle.exportKey("raw", keys.publicKey));
  const r = await post("/mac/register", { publicKey: b64(pub) });
  const j = await r.json();
  return { keys, pub, auth: { Authorization: `Bearer ${j.mailbox}.${j.token}` }, mailbox: j.mailbox };
}

async function open(mac, boxJSON) {
  const b = JSON.parse(boxJSON);
  const epk = Buffer.from(b.epk, "base64");
  const pubKey = await crypto.subtle.importKey("raw", epk, { name: "X25519" }, false, []);
  const shared = await crypto.subtle.deriveBits({ name: "X25519", public: pubKey }, mac.keys.privateKey, 256);
  const hk = await crypto.subtle.importKey("raw", shared, "HKDF", false, ["deriveKey"]);
  const key = await crypto.subtle.deriveKey({ name: "HKDF", hash: "SHA-256", salt: Buffer.concat([epk, Buffer.from(mac.pub)]), info: Buffer.from("tossover-phone-v1") }, hk, { name: "AES-GCM", length: 256 }, false, ["decrypt"]);
  const pt = await crypto.subtle.decrypt({ name: "AES-GCM", iv: Buffer.from(b.nonce, "base64") }, key, Buffer.from(b.ct, "base64"));
  return JSON.parse(Buffer.from(pt).toString("utf8"));
}

if (process.argv[2] === "--phone") {
  const token = await connectPhone(process.argv[3], "Claude");
  const r = await save(token, "Phone note", process.argv[4] ?? "hello from the phone");
  check(r && !r.isError, "phone: saved");
  process.exit(failures ? 1 : 0);
}

// ---------- full run ----------
const mac = await macRegister();
check(/^[0-9a-f]{32}$/.test(mac.mailbox), "mac: mailbox registered");
check((await post("/mac/register", { publicKey: "short" })).status === 400, "mac: bad public key refused");
check((await fetch(`${BASE}/mac/notes`, { headers: { Authorization: `Bearer ${"0".repeat(32)}.${"0".repeat(64)}` } })).status === 401, "mac: unknown token refused");

const pair = await (await post("/mac/pair", {}, mac.auth)).json();
check(/^[A-Z2-9]{4}-[A-Z2-9]{4}$/.test(pair.code) && pair.expiresIn === 600, `mac: pairing code ${pair.code}`);

const token = await connectPhone(pair.code, "Claude", true);
const reuse = await (await post("/mac/pair", {}, mac.auth)).json();   // codes are single use: a second AI needs a new one
const gptToken = await connectPhone(reuse.code, "ChatGPT");

check((await fetch(`${BASE}/mcp`, { method: "POST", body: "{}" })).status === 401, "mcp: no token, 401");
const init = await rpc(token, "initialize", { protocolVersion: "2025-06-18", capabilities: {}, clientInfo: { name: "test", version: "1" } });
check(init.body?.result?.protocolVersion === "2025-06-18" && init.body.result.capabilities.tools, "mcp: initialize");
check((await rpc(token, "notifications/initialized", undefined, null)).status === 202, "mcp: notification gets 202");
const list = await rpc(token, "tools/list", {});
check(list.body?.result?.tools?.[0]?.name === "save_to_tossover", "mcp: tools/list has save_to_tossover");

const content = "# 结论\n\n用 relay，**加密**存放，Mac 取走后删除。\nEmoji ✅ and 中文 survive.";
const s1 = await save(token, "手机里的想法", content);
check(s1 && !s1.isError && s1.content[0].text.includes("Saved"), "save from Claude");
const s2 = await save(gptToken, "From ChatGPT", "second note");
check(s2 && !s2.isError, "save from ChatGPT");
check((await save(token, "x", "   ")).isError, "empty content refused");
check((await save(token, "x", "a".repeat(100_001))).isError, "content over 100,000 characters refused");

const status = await (await fetch(`${BASE}/mac/status`, { headers: mac.auth })).json();
check(status.pending === 2 && status.clients.map((c) => c.name).join(",") === "Claude,ChatGPT", `mac: status ${JSON.stringify(status)}`);

const got = await (await fetch(`${BASE}/mac/notes`, { headers: mac.auth })).json();
check(got.notes.length === 2, "mac: two sealed notes waiting");
check(!got.notes[0].box.includes("结论") && !got.notes[0].box.includes("想法"), "stored notes are not plain text");
const n1 = await open(mac, got.notes[0].box);
check(n1.title === "手机里的想法" && n1.content === content && n1.client === "Claude", "mac: opens note 1 with its private key");
const n2 = await open(mac, got.notes[1].box);
check(n2.client === "ChatGPT", "mac: note 2 says it came from ChatGPT");

await post("/mac/ack", { ids: got.notes.map((n) => n.id) }, mac.auth);
const after = await (await fetch(`${BASE}/mac/notes`, { headers: mac.auth })).json();
check(after.notes.length === 0, "deleted from the relay after pickup");

// Another Mac's key cannot open these notes.
const other = await macRegister();
const p3 = await (await post("/mac/pair", {}, other.auth)).json();
const otherToken = await connectPhone(p3.code, "Claude");
await save(otherToken, "for the other mac", "secret");
const theirs = await (await fetch(`${BASE}/mac/notes`, { headers: other.auth })).json();
let opened = true;
try { await open(mac, theirs.notes[0].box); } catch { opened = false; }
check(!opened, "a different Mac's key cannot open the note");
check((await (await fetch(`${BASE}/mac/notes`, { headers: mac.auth })).json()).notes.length === 0, "mailboxes are separate");
await fetch(`${BASE}/mac/mailbox`, { method: "DELETE", headers: other.auth });   // leave nothing behind

// Unpair: the mailbox goes, and the phone's tokens stop working.
check((await fetch(`${BASE}/mac/mailbox`, { method: "DELETE", headers: mac.auth })).status === 200, "mac: unpair");
const afterUnpair = await rpc(token, "tools/call", { name: "save_to_tossover", arguments: { title: "x", content: "y" } });
check(afterUnpair.status === 401 || afterUnpair.body?.result?.isError, `after unpair, saving fails (${afterUnpair.status})`);
check((await fetch(`${BASE}/mac/notes`, { headers: mac.auth })).status === 401, "after unpair, the Mac token is gone");

console.log(failures ? `\n${failures} FAILED` : "\nall relay checks passed");
process.exit(failures ? 1 : 0);
