<img src="assets/icon-256.png" width="96" alt="TossOver icon">

# TossOver

**Box anything on your screen, add a note, and hand it to your AI agent: text, screenshot, source link and note, in one paste or fetched by the agent itself.**

TossOver is a small macOS menu-bar app for people who read articles, PDFs and apps and then hand material to Claude Code, Codex or a web chat. Instead of *screenshot → paste → explain where it came from*, you box the passage, optionally say or type a note, and paste one line.

[中文说明](README.zh-CN.md)

## How it works

1. **⌃⌥B** (or the floating button) — box a passage on screen. Box as many as you like, from any window: they all go into the same tray.
2. **Add a note** in the strip that appears next to the box: type it, dictate it, pick one from ▾, or skip it.
3. **Hand it over** — paste the one line on your clipboard into Claude Code, Codex or any chat, or let a connected agent fetch the tray itself.

Just need the words? **⌃⌥C** copies the text of any box, with no tray and no card.

## What it does

- **⌃⌥B — add to the tray.** Box an area. TossOver reads the text on your Mac (Apple Vision, many languages), saves the screenshot and records where it came from: app, window title, browser URL, a link that jumps back to the passage, or the local file path.
- **Buttons next to the box.** Right after a capture, a small strip appears next to the area you boxed, with the first recognized line and a note field that already has the keyboard. Type, or use any dictation tool (macOS Dictation, [Handy](https://github.com/cjpais/Handy), …); the strip stays open while a microphone is on.
  - **Return** saves the note and closes the strip; keep collecting. The strip says how many pieces the tray holds.
  - **Hand to AI**: the clipboard holds one line for your agent, for the whole tray. The tray stays open: later captures still join it. **▾** fills the note with a common request: summarize, explain, translate, find the source.
  - **Copy whole tray (text + screenshots)** (in **▾**, the floating button, the menu and the tray window): for ChatGPT or Claude in a browser, or the Claude desktop app, which cannot open a file. The clipboard gets the tray as clean text (sources, jump links, text, notes) plus the screenshots as one image, labelled image 1, 2, 3 top to bottom, so a single paste brings both.
  - **Copy**: just this capture's text goes on the clipboard, ready to paste anywhere.
  - Either way the capture is already in the tray: ⌃⌥B always adds it. Leave the strip alone and it closes after 6 seconds with the hand-off line ready; the keyboard goes back to the app you were reading.
- **Floating button.** A small round button stays at the edge of the screen. Click it to pick a capture (into this tray, copy text, or a new tray), hand the tray to AI, open the current tray or an earlier one; drag it anywhere, and it remembers the spot. It reacts a little: on hover it grows and the paper plane lifts and bobs; a click pulls the plane back like a slingshot; while you box, the plane shoots off with a dashed trail, and it glides back in with a small orange ring once the strip closes and the hand-off is ready to paste (no motion when *Reduce motion* is on). Hide or show it in Settings.
- **Charts and formulas are flagged.** When a box holds little text spread over a large area (a chart, diagram, table image), no text at all (a formula), or text Vision could barely read, the capture gets a "⚠ Read the screenshot for this one" line, and `get_tray` lists it, so the agent looks at the picture instead of trusting the text.
- **The clipboard is ready.** After every capture the clipboard holds one line that asks the agent to read the tray file — or the full text, if you switch that on in Settings.
- **One tray until you copy it out.** Every capture goes into the current tray, from whichever window, also after Hand to AI or an agent fetching it. Once **Copy whole tray (text + screenshots)** copies the whole tray out, the next capture starts a new tray. When you add to an earlier tray again, the next hand-off line tells the agent which items are new ("items 1–3 were handed off before; work on item 4 onward"). **⌃⌥N** starts a new tray and puts the previous tray's hand-off line on the clipboard, ready to paste. After 2 hours without a capture, the next one starts a new tray by itself. Earlier trays are under **Recent trays** in the menu and the floating button, each with **Copy hand-off** and **Switch to this tray**. Trays are named after the first source.
- **Old trays are cleaned up, your way.** Trays live only on your Mac, in `~/TossOver/trays`, one folder each (`tray.md` holds the text). By default, screenshots go to the Trash after 30 days (the text stays, so agents can still search it) and whole trays after a year. Settings → Trays lets you pick other times or keep everything, and says under each choice what you lose. The tray in use is never touched, and nothing is deleted outright: drag things back from the Trash until you empty it.
- **Settings.** *Settings…* (⌘,) in the menu, or on the floating button: start at login, floating button, language, what the clipboard gets, old-tray cleanup and the shortcuts.
- **One-click connect.** *Connect › Agent…* in the menu links Claude Code, the Claude desktop app, Codex or Cursor, so the agent fetches your trays and searches old ones itself.
- **⌃⌥V — copy whole tray into a chat.** With the cursor in ChatGPT's or Claude's box, it pastes the tray's text and then each screenshot with its own paste (needs Accessibility; it checks the same window is still in front before each paste and never presses Return). Without Accessibility, or outside a text box, it copies the text and one stitched image for you to paste.
- **⌃⌥C — just the text.** Box an area and its text goes straight to the clipboard, with wrapped lines joined and lists kept.

A tray is a plain markdown file:

```markdown
# 2026-12-07 · How to fix your entire life in 1 day

## Item 1 · Google Chrome · How to fix your entire life in 1 day
Source: https://example.com/life
Jump to passage: https://example.com/life#:~:text=You%20are%20not%20where,who%20would%20be%20there
Screenshot: /Users/you/TossOver/trays/2026-12-07 · How to fix your entire life in 1 day/1.png

> You are not where you want to be because you are not the person who would be there.

Note: use this as the opening quote

## My request
```

## Install

Requires macOS 13 or later, on an Apple silicon or Intel Mac.

**Download**

1. Download `TossOver-0.6.1.zip` from the [Releases](https://github.com/kcaseymei/tossover/releases) page and unzip it.
2. Move `TossOver.app` into your Applications folder and open it.
3. macOS blocks it the first time, because the app is not notarized by Apple. Click **Done** (not Move to Trash), then open **System Settings → Privacy & Security**, scroll down and click **Open Anyway**. (On macOS 14 and earlier you can also right-click the app and choose Open.)
4. TossOver explains the Screen Recording permission. Turn it on, then start TossOver again. Look for the paper-plane icon in the menu bar.

**Build from source** (needs the Xcode command line tools: `xcode-select --install`):

```bash
git clone https://github.com/kcaseymei/tossover.git && cd tossover && ./build.sh
```

This builds `~/Applications/TossOver.app` and starts it. Look for the paper-plane icon in the menu bar.

Without a signing certificate the app is signed ad hoc, and macOS asks for Screen Recording again after each rebuild. To avoid that, create a self-signed code signing certificate in Keychain Access and pass its name: `TOSSOVER_SIGN_IDENTITY="My Cert" ./build.sh`.

## Permissions

| Permission | Needed for | When |
|---|---|---|
| Screen Recording | capturing the area you box | required; TossOver explains it on first launch |
| Automation (per browser) | reading the page URL | asked the first time you capture in a browser |
| Accessibility | file path of PDFs, Word documents and others | optional, from the menu |

Text recognition runs on your Mac. Captures stay in `~/TossOver/trays`; TossOver sends nothing anywhere.

## Use it with an agent

**Paste.** After a capture, paste into Claude Code or Codex: the line points at the tray file, and the agent reads the text and the screenshots.

**Connect (MCP).** Choose **Connect › Agent…** in the menu. TossOver lists the agents it finds (Claude Code, the Claude desktop app, Codex, Cursor), shows exactly what it will change, and changes it only after you confirm. It backs up each config file first (`<file>.tossover-backup-<time>`), never replaces another tossover entry without asking, and has a Disconnect button. Then ask the agent to "get my latest TossOver tray".

| Agent | What changes |
|---|---|
| Claude Code | runs `claude mcp add --scope user tossover -- <app>/Contents/MacOS/tossover-mcp` (edits `~/.claude.json`) |
| Codex | adds a `[mcp_servers.tossover]` table to `~/.codex/config.toml` |
| Claude desktop app | adds `tossover` to `mcpServers` in `~/Library/Application Support/Claude/claude_desktop_config.json`; quit Claude (⌘Q) and open it again |
| Cursor | adds `tossover` to `mcpServers` in `~/.cursor/mcp.json` |

Move TossOver into Applications before connecting: a freshly downloaded app runs from a temporary copy until it is moved.

Tools:

- `list_trays` — recent trays with their capture counts.
- `get_tray` — one tray's markdown and screenshot paths; marks it as fetched (`mark_fetched: false` only peeks). The tray stays open; when it went on after a hand-off or fetch, it says which items are new.
- `search_trays` — search every tray, old ones included, for a word or phrase (case-insensitive). Each hit gives the tray, date, capture number, source and a snippet. Read-only.
- `mark_tray_fetched` — mark a tray's items so far as seen, without reading it.

The server only reads `~/TossOver/trays` (and the older `~/TossOver/baskets`); its only write is a `fetched` marker file per tray. It never deletes.

## Good to know

- The interface is in Chinese or English, following your system language; change it in Settings → General.
- The four shortcuts can be changed or switched off in Settings → Shortcuts. They are global: while TossOver runs, other apps do not receive the same combination. The defaults, ⌃⌥B, ⌃⌥N, ⌃⌥C and ⌃⌥V, stay clear of Chrome and Finder; window managers such as Rectangle or Magnet use ⌃⌥C to center a window, so change one of them if you use those. Before 0.7.0 the defaults were ⌘⇧1, ⌘⇧N and ⌘⇧2; if you had set your own, you keep it.
- Jump links (`#:~:text=`) work in Chrome, Edge, Safari and other browsers that support text fragments.
- A capture from a PDF (in Preview, or a local PDF open in the browser) records its page, e.g. `File: /…/report.pdf, page 12`. When the page carries a different printed number (a book whose page 1 is the 15th sheet), both are shown: `page 15 (printed page 1)`. The page is found by searching the recognized text in the PDF's own text, on your Mac. Scanned PDFs, very short captures and text that appears on two near-identical pages get no page rather than a guess. Clicking the line in the tray window opens the PDF at that page. PDFs on the web keep their URL only; nothing is downloaded.
- OCR cannot read keyboard symbols such as ⌘ and may miss a list number; the screenshot is always there for the agent to check.

## Development

`./build.sh --package` makes `dist/TossOver-<version>.zip` (universal binary, ad hoc signed). `./test.sh` checks the tray model, the text layout and the jump links without the screen.

## License

[MIT](LICENSE)
