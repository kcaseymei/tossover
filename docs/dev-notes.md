# Development notes

Working notes: decisions, what was checked and how. The user-facing description is in the README.

## Status (2026-12-07)
- Positioning (Casey, 2026-12-07): portfolio + personal use. Free and open source later; no paid version unless two weeks of own use and ~10 testers show steady weekly use.
- Target users: people who read, watch and research and hand material to agents — not developer bug reports (crowded: ScreenClip, ClipFix, PromptShot, ContextClip).
- Done: OCR + layout tidy, Chinese punctuation, start at login, stable signing, source detection.
- Done 2026-12-07 (v0.2): capture card with note field, single tray with automatic clipboard, automatic new tray (fetched / 30 min / ⌘⇧N), automatic naming, 上一盘, MCP server.
- Checked without the real screen: tray model (`./test.sh`), card appearance and automatic close with a made-up capture, same tray reused and new tray after a fetch, MCP tools by hand and from a real Claude Code client.
- Confirmed by Casey on the real screen (2026-12-07): ⌘⇧1 capture into the tray, the card with the first recognized line, Handy dictation into the card's note field, editing the text from the card, browser URL in Chrome, heading gaining `等 N 个来源`, pasting the path line into Claude Code, the jump link highlighting the passage in Chrome (after the safe-stretch fix), a new Claude Code session fetching the latest tray through MCP (the tray got its `fetched` marker) and the next capture starting a new tray, ⌘⇧N starting a new tray, the keyboard returning to the app being read after the card closes.
- Known limits: the folder keeps the name from the first capture (only the heading gains `等 N 个来源`), so a path already pasted stays valid; renaming the title in the tray window does rename the folder. A block edited by hand in the tray window can no longer be changed from the card.
- Trays are not written into kici-wiki automatically: Kici rules forbid automatic capture; save to Kici on request.
- Renamed TextGrab → 茶虫 (a mishearing of “查重”) → TossOver on 2026-12-07 ("Text Grab" exists on Windows; TossOver had no app or repo of the same name when checked; trademark and domain not checked). The bundle id was `local.casey.textgrab` until 2026-12-07 and is now `app.tossover.TossOver` (Casey, before going public; permissions had to be granted again once). The signing certificate keeps its old name, "TextGrab Local Signing".
- Ideas not started: built-in voice input (Swift rewrite of what Handy does), on-device summary button, continuous subtitle capture, custom hotkeys, multiple named trays, video notes, Windows version (would be a rewrite).
- License: MIT (Casey, 2026-12-07).
- Distribution (Casey, 2026-12-07): public source + free download (ad hoc signed), Chinese and English interface following the system language. Still open before going public: new bundle id, release zip, demo recording, product page.
- 2026-12-07 (v0.3): customizable shortcuts (menu: Shortcuts…), universal binary with macOS 13 as the minimum, `./build.sh --package`. Checked: compiles for arm64 and x86_64 against macOS 13 with no availability errors; the x86_64 MCP binary answers under Rosetta; the package passes `codesign --verify`. Not checked: running on a real Intel Mac or on macOS 13/14/15 (only Casey's Mac was available), the Gatekeeper "Open Anyway" steps on a downloaded copy, recording a new shortcut on the real screen.
- Product page: `docs/index.html` (one self-contained file, English and Chinese, animated illustration of box → note → paste). Checked in a browser in both languages. Not published: GitHub Pages needs the repo to be public and Pages switched on for the `docs/` folder (Casey's step). Its download button points at the Releases page, which has no release yet.
