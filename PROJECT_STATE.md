# TossOver project state

<!-- PHONE-HANDOFF-BEGIN PH-20261207-tossover-phone-01 -->
## Hand-off PH-20261207-tossover-phone-01 (2026-12-07 21:45 PST)

- Source session: local session b4f99cbb (TossOver dev, started by 【ideas】TossOver local_53169968). Auto-switch after 3 compactions (project-handoff rule).
- Hand-over status: materials checked, waiting for the new session to verify.
- Working directory: `/Users/caseymei/Desktop/workspace/projects/tossover`, branch `main`, clean after commit of this file. Latest release 0.6.1 (`aecb9f2`); plan commits `53a1ad7`, `65da4e8`.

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

### First step for the new session
Read `plans/phone-capture.md` and this block, confirm the decisions, then write the build plan (step 1).
<!-- PHONE-HANDOFF-END PH-20261207-tossover-phone-01 -->
