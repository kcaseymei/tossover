# TossOver phone relay

A Cloudflare Worker that lets Claude and ChatGPT on the phone save notes into TossOver on the Mac.
Plan and decisions: `../plans/phone-capture.md`.

- `/mcp`: remote MCP server (Streamable HTTP, JSON replies), OAuth-protected, one tool `save_to_tossover(title, content)`.
- `/authorize`: the OAuth consent page. The user types the pairing code from TossOver → 连接手机 AI…; the code decides which Mac's mailbox the AI app may write to.
- `/mac/register`, `/mac/pair`, `/mac/notes`, `/mac/ack`, `/mac/status`, `DELETE /mac/mailbox`: the Mac app (`../phone.swift`).
- Each Mac has a mailbox (a Durable Object). Notes are sealed to the Mac's X25519 key on arrival (HKDF-SHA256, AES-256-GCM) and deleted once the Mac acknowledges them, or after 30 days.

## Local

```bash
npm install
npx wrangler dev            # http://127.0.0.1:8787, no Cloudflare login needed
node test/e2e.mjs           # plays the Mac and the phone AI: 36 checks
test/mac-pickup.sh          # the real Swift pickup code against the local relay
```

## Deployed

`https://tossover-relay.tossover-relay.workers.dev` (connector: `…/mcp`), Cloudflare account of caseymei66@gmail.com, KV namespace `77fcbe0c87b84b838e178244a041142e`. Deployed 2026-12-07. Check it with `RELAY=https://tossover-relay.tossover-relay.workers.dev node test/e2e.mjs`.
`.dev.vars` points `PUBLIC_URL` back at `127.0.0.1` for `wrangler dev`.

## Deploy steps (done once, 2026-12-07)

1. `npx wrangler login` (opens the browser; Casey signs in).
2. `npx wrangler kv namespace create OAUTH_KV` and put the id into `wrangler.jsonc`.
3. `npx wrangler deploy`, then set `PUBLIC_URL` in `wrangler.jsonc` to the printed `https://tossover-relay.<subdomain>.workers.dev` and deploy again.
4. Put that address into `PhoneRelay.builtIn` in `../phone.swift` and rebuild the app.
5. Add the connector `<address>/mcp` in Claude (Settings → Connectors) and ChatGPT (developer mode), entering a pairing code from the Mac.
