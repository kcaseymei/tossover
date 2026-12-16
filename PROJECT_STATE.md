# TossOver project state

## Current release (2026-12-15)

- Latest release **0.7.0**: tag `v0.7.0` on `main` at `5aae135`, https://github.com/kcaseymei/tossover/releases/tag/v0.7.0. The public zip has no phone capture. The `one-tray` branch is merged into `main` (`7adc0e1`), and the release notes are in `release-notes/0.7.0.md`.
- Casey's own install is 0.7.0 built with `PHONE=1`.
- Product page with the 48-second demo video is live (`27fda67`); its source is in `promo/report-30s/`.

<!-- PHONE-HANDOFF-BEGIN PH-20261207-tossover-phone-01 -->
## Hand-off PH-20261207-tossover-phone-01 (2026-12-07 21:45 PST)

- Source session: local session b4f99cbb (TossOver dev, started by 【ideas】TossOver local_53169968). Auto-switch after 3 compactions (project-handoff rule).
- Hand-over status: taken over 2026-12-07 by the relay-build side session (started from local_f35ef249 "小卡片、托盘和 MCP", now top level). Read-only check passed (directory, commit 007324c, decisions, first step).
- Working directory: `/Users/caseymei/Desktop/workspace/projects/tossover`, branch `main`, clean after commit of this file. Latest release at hand-off time 0.6.1 (`aecb9f2`; now 0.7.0, see above); plan commits `53a1ad7`, `65da4e8`.

### Goal
Build the phone-capture relay described in `plans/phone-capture.md`: from Claude and ChatGPT on the phone, save into a TossOver tray on the Mac.

### Decided by Casey (do not re-ask)
- Option 2: Cloudflare Workers + KV. First version covers Claude AND ChatGPT together.
- The Cloudflare account exists (the pawtrona.com one). Casey signs in herself; never enter credentials.
- A relay is acceptable. Privacy wording = the "Privacy wording" section of the plan (encrypted at rest, held until the Mac picks it up, then deleted; the relay sees plain text briefly on arrival). Privacy stays the main promise.
- Casey's approval covers commit, push and release in this repo.

### Steps (from the ideas session, 2026-12-07)
1. Write a short build plan into `plans/phone-capture.md` first: relay Worker (remote MCP tool `save_to_tossover`, OAuth/pairing, per-user encryption to a Mac key, delete after pickup, abuse limits); Mac side (menu item 连接手机 AI with a pairing code, pickup into a tray); ChatGPT path (check whether developer mode works on Plus before relying on it).
2. Build and test locally with `wrangler dev` as far as possible without deploying. `wrangler` is not installed globally; node v24 and npx exist.
3. Deploying needs `wrangler login` (an OAuth grant): stop and ask Casey to run it herself. Adding the connector in Claude / ChatGPT is also hers.
4. Update the product page privacy text only when the feature ships.
- Report back in English to the ideas session (local_53169968) at step 3 or at any decision. Reply to Casey in Chinese.

### Standing limits
- Do not modify Handy or read its database. No automatic writes into Kici.
- Ask before changing bundle id or signing, or requesting new macOS permissions. Installed app is signed with "TextGrab Local Signing".
- Delete `.claude/launch.json` before commits; commits end with `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`.
- Pages for Casey: `~/.agent-rules/bin/am-render --group TossOver -`.

### Not verified on a real machine (carry-over)
Light mode and Reduce motion for the floating dot; dot at the left edge and on multiple displays.

### Progress (2026-12-07)
- Step 1 done: build plan in `plans/phone-capture.md` ("Build plan", "Status").
- Step 2 done locally: `relay/` Worker (MCP + OAuth pairing + Durable Object mailbox + X25519/AES-GCM sealing), `phone.swift`, `phonewindow.swift`, menu item 连接手机 AI…. Tests: `node relay/test/e2e.mjs` (36 checks), `relay/test/mac-pickup.sh`, `./test.sh`, all passing against `npx wrangler dev`. Installed app not rebuilt.
- Step 3 done 2026-12-07: Casey ran `wrangler login`; KV namespace created, relay deployed at `https://tossover-relay.tossover-relay.workers.dev`, PUBLIC_URL set, `PhoneRelay.builtIn` set, app rebuilt and installed. e2e (36 checks) and Swift pickup pass against the public address. Deploy also registered the account's workers.dev subdomain `tossover-relay` (wrangler did it non-interactively).
- Pushed 007324c..96c59e4 to origin/main (Casey: push after deploy). Cloudflare account c24c0368… confirmed as the pawtrona.com account; keep the `tossover-relay` subdomain unless Casey asks to rename.

### Next step
Casey adds the connector `https://tossover-relay.tossover-relay.workers.dev/mcp` in Claude (Settings → Connectors) and, if developer mode shows on Plus, in ChatGPT, with a pairing code from 连接手机 AI…; then a test from the phone. Privacy text on the product page changes when it ships.
<!-- PHONE-HANDOFF-END PH-20261207-tossover-phone-01 -->
