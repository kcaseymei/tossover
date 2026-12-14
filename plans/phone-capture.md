# Idea: save from phone AI chats into TossOver

Status: approved to build (2026-12-07): option 2, the relay, for Claude and ChatGPT.

## The idea

Casey chats with ChatGPT or Claude on her phone. Those chats never reach the coding agents on her Mac. She wants to say "TossOver 记下来" in the phone chat, and find the content in a TossOver tray when she sits down at the Mac, where agents read it with `list_trays` / `get_tray`.

Apple Notes was rejected: it is for personal notes. This should live in TossOver, and work for other users too, not only Casey.

## How it could work: a relay

A small web "mailbox" per user:

1. In the phone chat the user says "TossOver 记下来". Claude or ChatGPT calls a TossOver tool (for example `save_to_tossover(title, content)`).
2. The relay stores the note, encrypted with a key that only the user's Mac can open.
3. When the Mac is on, TossOver picks the note up, files it into a tray, and the relay deletes it.

To users, this is one connector in Claude and one app in ChatGPT. No iPhone app is needed. A pairing code in the Mac menu ("连接手机 AI") links the phone AI account to one Mac.

Why a public server is needed: Claude reaches custom connectors from Anthropic's cloud on every client, mobile included. The address must be public HTTPS with no custom port.

## Options compared

| Option | What the user does | Works with the Mac off | Privacy | Who runs what |
|---|---|---|---|---|
| 1. Mac is the server (Cloudflare Tunnel / Tailscale Funnel) | Sets up a tunnel: too hard for users | No | Best | Nothing; fine for Casey's own testing |
| 2. TossOver relay | Pairs once | Yes | Passes through the relay; encrypted at rest, deleted after pickup | Casey: accounts/pairing, privacy text, cost, abuse limits |
| 3. iOS Share sheet + Shortcut into iCloud Drive | Installs a Shortcut | Yes | iCloud only | A Shortcut; but it needs a share tap, not one spoken sentence |

Decided 2026-12-08: build option 2 (the relay) first; option 3 may come later.

## Claude and ChatGPT together

Both use MCP, so one relay serves both.

- Claude: add the connector once on web or desktop; it then works in the iOS/Android app. Pro and above can use custom connectors. For the free plan the help pages disagree (one says one custom connector, the FAQ says none).
- ChatGPT: publish TossOver in the ChatGPT app directory (Apps SDK, review). The directory is on iOS, Android and web for Free, Go, Plus and Pro, outside the EEA, Switzerland and the UK. Developer mode for testing before review is documented for Business/Enterprise/Edu; Plus is not checked.

## Cost

Users pay nothing. Cloudflare Workers free plan: 100,000 requests a day. KV free storage: 1,000 writes a day (about 1,000 saved notes a day across all users). Paid plan from $5 a month. A custom domain is optional.

## Privacy wording

TossOver today promises that it sends nothing anywhere. Option 2 changes that. Honest wording: notes from the phone are encrypted and held until your Mac picks them up, then deleted. The relay code sees the plain text for a moment when it arrives, because the AI sends plain text.

## Decided

- 2026-12-07, Casey: the relay runs on Cloudflare Workers (one provider, commercial use allowed on the free plan, built-in KV storage and OAuth provider). Vercel + Supabase was the alternative.
- 2026-12-07, Casey: no user accounts for now; a pairing code from the Mac stands in.
- 2026-12-08, Casey: the first version for users is the relay (option 2). Before building it, review the whole product direction.
- 2026-12-08, Casey, after the review: build in two steps. Step 1 is for Casey only (her own Cloudflare account, a long random URL as the key, no pairing, no multi-user); use it for one or two weeks. Step 2, for other users, comes only if step 1 is used often.
- 2026-12-08, Casey: the relay is off by default; users turn it on. TossOver keeps "only on your Mac by default".
- 2026-12-08, Casey: TossOver is a free open-source portfolio project and Casey's own tool for now; validate before anything paid.
- 2026-12-07, Casey: the Cloudflare account exists (the same one as pawtrona.com).
- 2026-12-07, Casey: the first version connects Claude and ChatGPT together, to try both.
- 2026-12-07, Casey: the relay is acceptable. The privacy promise changes to the wording under "Privacy wording": phone notes are encrypted, held until the Mac picks them up, then deleted. Protecting user privacy stays the main promise.
- ~~2026-12-07, Casey: phone capture ships as version 0.7.0~~ (replaced 2026-12-14, Casey: not in the public 0.7.0) (the public 0.6.1 has no phone feature; the local build also called 0.6.1 does). Release it only after the phone test works, together with the product page and privacy text update.
- 2026-12-08, Casey: D (PDF page numbers, branch pdf-page-numbers, commits 309240f and c564586) ships together with 0.7.0. Page numbers show both the sheet index and the printed label when they differ.
- 2026-12-14, Casey: the public 0.7.0 does NOT include phone capture (this replaces the 2026-12-07 line that it ships as 0.7.0). It stays on Casey's own Mac for about two weeks (to about 2026-12-28); she doubts she will use it much. The use she sees: save something on the phone, then have the agent on the Mac read it. Decide after the trial whether it ships to others.
- 2026-12-14, Casey: one-tray rules and ⌃⌥B/⌃⌥N/⌃⌥C shortcuts (branch one-tray, d89aeeb, decisions in plans/one-tray.md there) ship in 0.7.0. At the 0.7.0 step merge one-tray, which already contains pdf-page-numbers, instead of pdf-page-numbers alone.

## Build plan (2026-12-07, phone relay session)

Agent choices are marked *(agent)*; Casey can overturn them.

### Relay Worker (`relay/`)

- **One Worker, two kinds of callers.** Phone AIs call `/mcp` with an OAuth token. The Mac calls `/mac/*` with its own mailbox token.
- **MCP:** Streamable HTTP, stateless JSON replies, one tool `save_to_tossover(title, content)`. Handwritten JSON-RPC (initialize, tools/list, tools/call), no MCP SDK *(agent: fewer dependencies)*.
- **OAuth = pairing.** `@cloudflare/workers-oauth-provider` handles client registration, tokens and metadata. Its consent page is ours: it asks for the pairing code shown on the Mac. A valid code finishes the grant with the mailbox id in the token. No user accounts, no email, no password.
- **Mailbox:** one Durable Object (SQLite, free plan) per Mac *(agent: KV list costs 1 write-quota unit per call and is only eventually consistent; a Durable Object is consistent and cheap to poll)*. KV holds only OAuth data and pairing codes.
- **Encryption to a Mac key.** The Mac makes an X25519 key pair; only the public key goes to the relay. Each note is sealed on arrival: fresh X25519 key → HKDF-SHA256 → AES-256-GCM. The relay stores only the sealed box. Plain text exists only in memory while the request runs.
- **Delete after pickup.** The Mac fetches sealed notes, files them, then acknowledges; the mailbox deletes them. Notes not picked up within 30 days are deleted.
- **Abuse limits** *(agent numbers)*: title ≤ 200 characters, content ≤ 100 KB, ≤ 200 notes waiting, ≤ 300 saves a day per mailbox; pairing codes are 8 characters, valid 10 minutes, single use; 10 wrong codes per IP address per 10 minutes lock that address out; new mailboxes ≤ 20 a day per IP address.
- **Unpair:** the Mac deletes its mailbox; tokens that point to it stop working.

### Mac side

- `phone.swift` (Foundation + CryptoKit): key pair in `~/Library/Application Support/TossOver/phone.json` (mode 600) *(agent: a file, not the Keychain, so ad hoc signed updates don't trigger Keychain prompts)*; register, pairing code, fetch, open, file, acknowledge, unpair.
- Menu item **连接手机 AI…** opens a window: the connector address, a pairing code with a countdown, steps for Claude and ChatGPT; when connected, the last pickup and 断开.
- Pickup: every 60 seconds while connected, and when the menu opens. Each phone note becomes its own tray: title `<date> · <note title>`, source `Claude (手机)` / `ChatGPT (手机)`, no screenshot. Agents see it through `list_trays` / `get_tray` as usual.
- Relay address: built in after deploy; `TOSSOVER_RELAY` environment variable or the `relayURL` setting overrides it (local testing against `wrangler dev`).

### ChatGPT path (checked 2026-12-07)

OpenAI's developer docs list Plus and Pro as eligible for developer mode (web: Settings → Apps → Advanced settings → Developer mode). Community reports from Sep–Oct 2026 say the toggle is missing for some Plus/Pro accounts and that write tools may be limited outside Business/Enterprise/Edu. Not verified on Casey's account. Before relying on it, Casey opens that setting on her Plus account. If it is missing or the tool is greyed out, the ChatGPT path waits for the app directory submission (review).

### Status (2026-12-07)

- Done and tested locally under `npx wrangler dev`: the relay (`relay/`, `node relay/test/e2e.mjs`: 36 checks: pairing, OAuth, MCP, encryption, pickup and delete, separate mailboxes, unpair) and the Mac pickup (`relay/test/mac-pickup.sh`: CryptoKit opens what the Worker sealed; the note becomes a tray). The 连接手机 AI… window was run in demo mode (`TOSSOVER_DEMO=phone TOSSOVER_DEMO_CODE=1 TOSSOVER_RELAY=http://127.0.0.1:8787`): the code button, pairing and the 60-second pickup worked.
- Deployed 2026-12-07 after Casey's `wrangler login`: `https://tossover-relay.tossover-relay.workers.dev` (connector `…/mcp`). The same e2e (36 checks) and the Swift pickup pass against it. `PhoneRelay.builtIn` is set; the app is rebuilt and installed.
- Not done: adding the connectors in Claude and ChatGPT (Casey), a real phone test, the product page privacy text (when it ships).

### Order

1. Relay with tests under `wrangler dev` (no deploy).
2. Mac `phone.swift` with a test that picks a note up from the local relay into a temporary tray folder.
3. Menu item and window (app builds; not installed until Casey wants to try it).
4. Stop: Casey runs `npx wrangler login` and the deploy; she adds the connector in Claude and ChatGPT.
5. Product page privacy text changes when the feature ships.

## Open questions


## Sources

- https://support.claude.com/en/articles/11175166-get-started-with-custom-connectors-using-remote-mcp.md
- https://support.claude.com/en/articles/11176164-use-connectors-to-extend-claude-s-capabilities
- https://claude.com/docs/connectors/faq
- https://help.openai.com/en/articles/12584461-developer-mode-and-mcp-connectors
- https://openai.com/index/introducing-apps-in-chatgpt/
- https://openai.com/index/developers-can-now-submit-apps-to-chatgpt/
- https://developers.cloudflare.com/workers/platform/pricing/
- https://developers.cloudflare.com/kv/platform/pricing
