// TossOver phone relay: phone AIs (Claude, ChatGPT) save notes; the user's Mac picks them up.
//   /mcp          remote MCP server, OAuth-protected, one tool: save_to_tossover
//   /authorize    the OAuth consent page; the user types the pairing code shown on the Mac
//   /mac/*        the Mac app: register a mailbox, get a pairing code, fetch and acknowledge notes, unpair
// Notes are sealed to the Mac's public key on arrival; plain text exists only while a request runs.
import { OAuthProvider, AuthorizationError, CimdFetchError } from "@cloudflare/workers-oauth-provider";
import { Mailbox, LIMITS } from "./mailbox";
import { seal, sha256, randomToken, isPublicKey } from "./crypto";

export { Mailbox };

export interface Env {
  OAUTH_KV: KVNamespace;
  MAILBOX: DurableObjectNamespace<Mailbox>;
  OAUTH_PROVIDER: any;
  PUBLIC_URL: string;
}

const VERSION = "0.1.0";
export const MAX = {
  title: 200,
  content: 100_000,           // characters
  registerPerIpPerDay: 20,
  pairFailuresPerIp: 10,      // per 10 minutes
  pairCodeSeconds: 600,
};
const CODE_ALPHABET = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789";   // no 0/O, 1/I

type Props = { mailbox: string; client: string };

const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), { status, headers: { "Content-Type": "application/json" } });
const escape = (v: string) => v.replace(/[&<>"']/g, (c) => `&#${c.charCodeAt(0)};`);
const ip = (req: Request) => req.headers.get("CF-Connecting-IP") ?? "local";
const box = (env: Env, mailbox: string) => env.MAILBOX.get(env.MAILBOX.idFromName(mailbox));

/** Counts in KV with expiry; approximate (KV is eventually consistent), fine for abuse limits. */
async function bump(env: Env, key: string, ttl: number): Promise<number> {
  const n = Number((await env.OAUTH_KV.get(key)) ?? 0) + 1;
  await env.OAUTH_KV.put(key, String(n), { expirationTtl: ttl });
  return n;
}

// ---------- MCP ----------

const SAVE_TOOL = {
  name: "save_to_tossover",
  title: "Save to TossOver",
  description:
    "Save text into TossOver on the user's Mac, where it becomes a tray their coding agents can read. " +
    "Use it when the user asks to save, keep or send something to TossOver (for example \"TossOver 记下来\", " +
    "\"save this to TossOver\"). Put everything worth keeping in content, as markdown: the summary, the passage, " +
    "the decision, with enough context to make sense later on a computer. The note is encrypted and held " +
    "until the Mac picks it up, then deleted from the relay.",
  inputSchema: {
    type: "object",
    properties: {
      title: { type: "string", description: `A short title (under ${MAX.title} characters).` },
      content: { type: "string", description: "The text to save, in markdown." },
    },
    required: ["title", "content"],
  },
  annotations: { readOnlyHint: false, destructiveHint: false, idempotentHint: false, openWorldHint: false },
};

const PROTOCOLS = ["2025-11-25", "2025-06-18", "2025-03-26", "2024-11-05"];

async function saveNote(env: Env, props: Props, args: any): Promise<{ text: string; isError: boolean }> {
  const title = typeof args?.title === "string" ? args.title.trim() : "";
  const content = typeof args?.content === "string" ? args.content : "";
  if (!content.trim()) return { text: "Nothing to save: content is empty.", isError: true };
  if (content.length > MAX.content)
    return { text: `Too long: content is limited to ${MAX.content} characters. Save it in parts.`, isError: true };
  const mb = box(env, props.mailbox);
  const key = await mb.publicKey();
  if (!key) return { text: "This TossOver connection was removed on the Mac. Connect again from the TossOver menu.", isError: true };
  const note = { title: title.slice(0, MAX.title) || "Untitled", content, client: props.client, savedAt: new Date().toISOString() };
  const r = await mb.save(await seal(key, JSON.stringify(note)));
  if (!r.ok) {
    const why: Record<string, string> = {
      not_connected: "This TossOver connection was removed on the Mac. Connect again from the TossOver menu.",
      mailbox_full: `TossOver is holding ${LIMITS.pending} notes the Mac has not picked up yet. Open TossOver on the Mac first.`,
      daily_limit: `Daily limit reached (${LIMITS.perDay} notes). Try again tomorrow.`,
    };
    return { text: why[r.error] ?? "Could not save.", isError: true };
  }
  return { text: `Saved "${note.title}" to TossOver. It will appear as a tray on the user's Mac when TossOver is running.`, isError: false };
}

async function mcp(request: Request, env: Env, ctx: ExecutionContext & { props: Props }): Promise<Response> {
  if (request.method !== "POST") return new Response("Method not allowed", { status: 405, headers: { Allow: "POST" } });
  let msg: any;
  try { msg = await request.json(); } catch { return json({ jsonrpc: "2.0", id: null, error: { code: -32700, message: "Parse error" } }, 400); }
  if (Array.isArray(msg)) return json({ jsonrpc: "2.0", id: null, error: { code: -32600, message: "Batches are not supported" } }, 400);
  const { id, method, params } = msg ?? {};
  if (id === undefined || id === null) return new Response(null, { status: 202 });   // a notification
  const ok = (result: unknown) => json({ jsonrpc: "2.0", id, result });
  switch (method) {
    case "initialize": {
      const asked = params?.protocolVersion;
      return ok({
        protocolVersion: PROTOCOLS.includes(asked) ? asked : PROTOCOLS[1],
        capabilities: { tools: {} },
        serverInfo: { name: "TossOver", version: VERSION },
        instructions: "When the user asks to save something to TossOver, call save_to_tossover with a title and the full content.",
      });
    }
    case "ping": return ok({});
    case "tools/list": return ok({ tools: [SAVE_TOOL] });
    case "tools/call": {
      if (params?.name !== SAVE_TOOL.name) return json({ jsonrpc: "2.0", id, error: { code: -32602, message: `Unknown tool: ${params?.name}` } });
      const r = await saveNote(env, ctx.props, params?.arguments);
      return ok({ content: [{ type: "text", text: r.text }], isError: r.isError });
    }
    case "resources/list": return ok({ resources: [] });
    case "prompts/list": return ok({ prompts: [] });
    default: return json({ jsonrpc: "2.0", id, error: { code: -32601, message: `Method not found: ${method}` } });
  }
}

// ---------- consent page: the pairing code ----------

function page(client: string, redirectHost: string, loopback: boolean, handle: string, error = ""): string {
  const name = escape(client);
  return `<!doctype html><html lang="zh"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>连接 TossOver</title>
<style>
:root{color-scheme:light dark;--fg:#1d1d1f;--bg:#fff;--muted:#6e6e73;--line:#d2d2d7;--accent:#0a66ff;--err:#c62828}
@media (prefers-color-scheme:dark){:root{--fg:#f5f5f7;--bg:#1c1c1e;--muted:#a1a1a6;--line:#3a3a3c;--accent:#4c8dff;--err:#ff6b6b}}
body{font:16px/1.5 -apple-system,system-ui,sans-serif;color:var(--fg);background:var(--bg);margin:0;padding:24px 16px}
main{max-width:420px;margin:0 auto}h1{font-size:22px;margin:0 0 8px}p{color:var(--muted);margin:8px 0}
input{font:600 24px ui-monospace,monospace;letter-spacing:.15em;text-transform:uppercase;width:100%;box-sizing:border-box;padding:12px;border:1px solid var(--line);border-radius:10px;background:transparent;color:var(--fg);margin:16px 0 8px}
button{font:600 16px -apple-system,system-ui;padding:12px 18px;border-radius:10px;border:1px solid var(--line);background:transparent;color:var(--fg)}
button.go{background:var(--accent);border-color:var(--accent);color:#fff}.err{color:var(--err)}.row{display:flex;gap:8px;margin-top:8px}
</style><main>
<h1>把 ${name} 连到 TossOver</h1>
<p>在 Mac 上点菜单栏的 TossOver 图标 →「连接手机 AI…」，把那里显示的配对码填在下面。<br>Enter the pairing code shown in TossOver on your Mac (menu → Connect phone AI…).</p>
<p>连好以后，${name} 可以把内容存进你 Mac 上的 TossOver。授权会发给 <strong>${escape(redirectHost)}</strong>。</p>
${loopback ? "<p class=err>这会把授权交给本机上的一个程序。只有你刚从它发起连接时才继续。</p>" : ""}
<form method="post">
<input type="hidden" name="handle" value="${escape(handle)}">
<input name="code" autocomplete="one-time-code" autocapitalize="characters" maxlength="12" placeholder="ABCD-2345" required autofocus>
${error ? `<p class=err>${escape(error)}</p>` : ""}
<div class=row><button class=go name="decision" value="approve">连接 Connect</button><button name="decision" value="deny" formnovalidate>取消 Cancel</button></div>
</form></main></html>`;
}

const html = (body: string, headers: Headers, status = 200) => {
  headers.set("Content-Type", "text/html; charset=utf-8");
  return new Response(body, { status, headers });
};

async function authorize(request: Request, env: Env): Promise<Response> {
  const oauth = env.OAUTH_PROVIDER;
  try {
    if (request.method === "GET") {
      const req = await oauth.parseAuthRequest(request);
      const d = await oauth.describeConsent(req);
      const consent = await oauth.beginConsent(req);
      return html(page(d.clientName, d.redirectHost, d.redirectIsLoopback, consent.handle), consent.headers);
    }
    if (request.method !== "POST") return new Response("Method not allowed", { status: 405 });
    const form = await request.formData();
    const handle = String(form.get("handle") ?? "");
    if (form.get("decision") !== "approve") {
      const denied = await oauth.denyConsent(request, handle);
      return new Response(null, { status: 302, headers: denied.headers });
    }
    const code = String(form.get("code") ?? "").toUpperCase().replace(/[^A-Z0-9]/g, "");
    const failKey = `pairfail:${ip(request)}`;
    const fails = Number((await env.OAUTH_KV.get(failKey)) ?? 0);
    const pairing = fails < MAX.pairFailuresPerIp && code.length === 8
      ? await env.OAUTH_KV.get<{ mailbox: string }>(`pair:${code}`, "json") : null;
    if (!pairing) {
      if (fails < MAX.pairFailuresPerIp) await bump(env, failKey, MAX.pairCodeSeconds);
      const msg = fails >= MAX.pairFailuresPerIp ? "试错次数太多，请 10 分钟后再试。Too many tries; wait 10 minutes."
        : "配对码不对或已过期，请在 Mac 上重新生成。Wrong or expired code; make a new one on the Mac.";
      // The handle is still unused, so the same form can be shown again.
      return html(page("AI", "", false, handle, msg), new Headers({ "X-Frame-Options": "DENY", "Content-Security-Policy": "frame-ancestors 'none'" }), 400);
    }
    await env.OAUTH_KV.delete(`pair:${code}`);   // single use
    const approved = await oauth.approveConsent(request, handle, {});
    const client = (await oauth.lookupClient(approved.request.clientId))?.clientName ?? "AI";
    await box(env, pairing.mailbox).addClient(client);
    const { redirectTo } = await oauth.completeAuthorization({
      request: approved.request,
      userId: pairing.mailbox,
      metadata: { client },
      scope: approved.request.scope,
      props: { mailbox: pairing.mailbox, client } satisfies Props,
      revokeExistingGrants: false,
    });
    approved.headers.set("Location", redirectTo);
    return new Response(null, { status: 302, headers: approved.headers });
  } catch (e) {
    if (e instanceof AuthorizationError && (e as any).redirectTo) return Response.redirect((e as any).redirectTo, 302);
    if (e instanceof AuthorizationError || e instanceof CimdFetchError) {
      const m = e instanceof AuthorizationError ? (e as any).description ?? "Invalid request" : "This app could not be verified.";
      return new Response(`${m}\n请回到 AI 应用重新连接。Start again from the AI app.`, { status: 400, headers: { "Content-Type": "text/plain; charset=utf-8" } });
    }
    throw e;
  }
}

// ---------- the Mac ----------

async function macAuth(request: Request, env: Env): Promise<string | null> {
  const m = /^Bearer ([0-9a-f]{32})\.([0-9a-f]{64})$/.exec(request.headers.get("Authorization") ?? "");
  if (!m) return null;
  return (await box(env, m[1]).checkMac(await sha256(m[2]))) ? m[1] : null;
}

async function mac(request: Request, env: Env, path: string): Promise<Response> {
  if (path === "/mac/register" && request.method === "POST") {
    const body: any = await request.json().catch(() => null);
    if (!isPublicKey(body?.publicKey)) return json({ error: "publicKey must be 32 bytes, base64" }, 400);
    const day = new Date().toISOString().slice(0, 10);
    if ((await bump(env, `reg:${ip(request)}:${day}`, 86400)) > MAX.registerPerIpPerDay) return json({ error: "too_many" }, 429);
    const mailbox = randomToken(16), token = randomToken(32);
    if (!(await box(env, mailbox).init(body.publicKey, await sha256(token)))) return json({ error: "retry" }, 500);
    return json({ mailbox, token });
  }
  const mailbox = await macAuth(request, env);
  if (!mailbox) return json({ error: "unauthorized" }, 401);
  const mb = box(env, mailbox);
  if (path === "/mac/pair" && request.method === "POST") {
    const bytes = crypto.getRandomValues(new Uint8Array(8));
    const code = [...bytes].map((b) => CODE_ALPHABET[b % CODE_ALPHABET.length]).join("");
    await env.OAUTH_KV.put(`pair:${code}`, JSON.stringify({ mailbox }), { expirationTtl: MAX.pairCodeSeconds });
    return json({ code: `${code.slice(0, 4)}-${code.slice(4)}`, expiresIn: MAX.pairCodeSeconds });
  }
  if (path === "/mac/notes" && request.method === "GET") return json({ notes: await mb.list() });
  if (path === "/mac/ack" && request.method === "POST") {
    const body: any = await request.json().catch(() => null);
    const ids = Array.isArray(body?.ids) ? body.ids.filter((x: unknown) => typeof x === "string") : [];
    await mb.ack(ids);
    return json({ ok: true });
  }
  if (path === "/mac/status" && request.method === "GET") return json(await mb.status());
  if (path === "/mac/mailbox" && request.method === "DELETE") {
    await mb.wipe();
    await env.OAUTH_PROVIDER.listUserGrants?.(mailbox).then(async (r: any) => {
      for (const g of r?.items ?? []) await env.OAUTH_PROVIDER.revokeGrant(g.id, mailbox);
    }).catch(() => {});
    return json({ ok: true });
  }
  return json({ error: "not_found" }, 404);
}

const defaultHandler = {
  async fetch(request: Request, env: Env): Promise<Response> {
    const path = new URL(request.url).pathname;
    if (path === "/authorize") return authorize(request, env);
    if (path.startsWith("/mac/")) return mac(request, env, path);
    if (path === "/") return new Response("TossOver relay " + VERSION, { headers: { "Content-Type": "text/plain" } });
    return new Response("Not found", { status: 404 });
  },
};

// The public address comes from PUBLIC_URL (wrangler.jsonc vars), so the provider is made on first use.
let provider: OAuthProvider<Env> | undefined;
export default {
  fetch(request: Request, env: Env, ctx: ExecutionContext): Promise<Response> {
    provider ??= new OAuthProvider<Env>({
      apiRoute: "/mcp",
      apiHandler: { fetch: mcp as any },
      defaultHandler: defaultHandler as any,
      authorizeEndpoint: "/authorize",
      tokenEndpoint: "/token",
      clientRegistrationEndpoint: "/register",
      scopesSupported: ["tossover:save"],
      resourceMetadata: { resource: `${env.PUBLIC_URL}/mcp`, authorization_servers: [env.PUBLIC_URL] },
    });
    return provider.fetch(request, env, ctx);
  },
};
