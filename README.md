# TossOver

Mac menu-bar tool: box an area of the screen and get its text, or collect it into a tray for an agent.

## Use
- ⌘⇧2: box an area → text goes to the clipboard (Chinese layout tidied, Chinese punctuation fixed).
- ⌘⇧1: box an area → it goes into the current tray with text, screenshot and source (app, window title, browser URL, a link that jumps to the passage, local file path).
  - A card appears bottom-right at once; the first recognized line shows up as soon as recognition (in the background) is done. Click the line to edit the text.
  - The card's note field has the keyboard: hold Right Option to dictate with Handy, or type. Return or Esc closes it; left alone it closes after 6 seconds and the keyboard returns to the app you were reading.
  - The clipboard is filled automatically after every capture and note: by default one line asking the agent to read the tray file; the menu item 剪贴板放全文 switches it to the whole markdown.
- One tray at a time. The next capture starts a new tray when an agent fetched the current one through MCP, when 30 minutes passed without a capture, or when you press ⌘⇧N instead (this takes ⌘⇧N away from other apps while TossOver runs: new folder in Finder, incognito window in Chrome).
- Trays are named from the first source: `2026-12-07 · <page or window title>`, with `等 N 个来源` in the heading once there are several, or `<app> HH:mm` without a title. The tray window (menu: 打开收集盘) edits the title and the text and keeps 复制路径 / 复制全文 as a backup. Menu 上一盘 goes back to the previous tray.
- Trays live in `~/TossOver/trays/<name>/`: `tray.md`, screenshots `1.png`, `2.png` …, `tray.json` (title and dates) and `fetched` (marker written by the MCP server). Nothing is deleted automatically. Baskets from the first version stay in `~/TossOver/baskets/`.

## MCP (for Claude Code and other agents)
`build.sh` also builds `tossover-mcp` (stdio) inside the app. Register it once:

```bash
claude mcp add --scope user tossover -- "$HOME/Applications/TossOver.app/Contents/MacOS/tossover-mcp"
```

Tools: `list_trays`, `get_tray` (latest or by name; returns the markdown and the screenshot paths, and marks the tray as fetched unless `mark_fetched` is false), `mark_tray_fetched`. The server only reads `~/TossOver/trays` and writes the `fetched` marker; it never deletes.

## Build
`./test.sh` checks the tray model (naming, markdown, new-tray rules) without the screen. `TOSSOVER_DEMO=1` shows the card with a made-up capture and `TOSSOVER_ROOT=<folder>` moves the trays folder (both for development).

`./build.sh` compiles into `~/Applications/TossOver.app`, signs it with the local "TextGrab Local Signing" certificate (so Screen Recording permission survives rebuilds) and restarts it.

## Permissions
- Screen Recording: required.
- Automation (per browser, asked on first use): browser URL.
- Accessibility (menu: 允许读取本地文件路径…): file path for Preview, Word, VS Code and others. Optional.

## Status (2026-12-07)
- Positioning (Casey, 2026-12-07): portfolio + personal use. Free and open source later; no paid version unless two weeks of own use and ~10 testers show steady weekly use.
- Target users: people who read, watch and research and hand material to agents — not developer bug reports (crowded: ScreenClip, ClipFix, PromptShot, ContextClip).
- Done: OCR + layout tidy, Chinese punctuation, start at login, stable signing, source detection.
- Done 2026-12-07 (v0.2): capture card with note field, single tray with automatic clipboard, automatic new tray (fetched / 30 min / ⌘⇧N), automatic naming, 上一盘, MCP server.
- Checked without the real screen: tray model (`./test.sh`), card appearance and automatic close with a made-up capture, same tray reused and new tray after a fetch, MCP tools by hand and from a real Claude Code client.
- Confirmed by Casey on the real screen (2026-12-07): ⌘⇧1 capture into the tray, the card with the first recognized line, Handy dictation into the card's note field, editing the text from the card, browser URL in Chrome, heading gaining `等 N 个来源`, pasting the path line into Claude Code, the jump link highlighting the passage in Chrome (after the safe-stretch fix), a new Claude Code session fetching the latest tray through MCP (the tray got its `fetched` marker) and the next capture starting a new tray, ⌘⇧N starting a new tray.
- Not tested on the real screen yet: keyboard returning to the reading app after the card closes.
- Known limits: the folder keeps the name from the first capture (only the heading gains `等 N 个来源`), so a path already pasted stays valid; renaming the title in the tray window does rename the folder. A block edited by hand in the tray window can no longer be changed from the card.
- Trays are not written into kici-wiki automatically: Kici rules forbid automatic capture; save to Kici on request.
- Renamed TextGrab → 茶虫 (a mishearing of “查重”) → TossOver on 2026-12-07 ("Text Grab" exists on Windows; TossOver had no app or repo of the same name when checked; trademark and domain not checked). The bundle id stays `local.casey.textgrab` and the signing certificate keeps its old name, so granted permissions carry over.
- Ideas not started: built-in voice input (Swift rewrite of what Handy does), on-device summary button, continuous subtitle capture, custom hotkeys, multiple named trays, video notes, permission onboarding.
- License: none yet (all rights reserved). Decide before making the repo public.
