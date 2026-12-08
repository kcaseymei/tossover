<img src="assets/icon-256.png" width="96" alt="TossOver icon">

# TossOver

**Box anything on your screen. Copy its text, or toss it over to your AI agent with a screenshot, the source link and your note, in one paste.**

TossOver is a small macOS menu-bar app for people who read articles, PDFs and apps and then hand material to Claude Code, Codex or a web chat. Instead of *screenshot → paste → explain where it came from*, you box the passage, optionally say or type a note, and paste one line.

[中文说明](README.zh-CN.md)

## Two ways to use it

| Shortcut | What happens | Use it when |
|---|---|---|
| **⌘⇧2 — copy the text** | Box an area; its text is on the clipboard, ready to paste anywhere. No tray, no card. | You just want the words. |
| **⌘⇧1 — note for your agent** | Box an area → add a note on the card → it joins a tray with the screenshot and source → paste one line to your agent. The card also has **Copy just this text**. | You are collecting material for Claude Code, Codex or a chat. |

## What it does

- **⌘⇧2 — just the text.** Box an area and its text goes straight to the clipboard, with wrapped lines joined and lists kept.
- **⌘⇧1 — add to the tray.** Box an area. TossOver reads the text on your Mac (Apple Vision, many languages), saves the screenshot and records where it came from: app, window title, browser URL, a link that jumps back to the passage, or the local file path.
- **A card for your note.** A small card appears bottom-right with the first recognized line. Its note field already has the keyboard, so you can type or use any dictation tool (macOS Dictation, [Handy](https://github.com/cjpais/Handy), …). Leave it alone and it closes after 6 seconds; the keyboard goes back to the app you were reading. **Copy just this text** on the card puts this capture's text on the clipboard instead of the hand-off line; the capture stays in the tray.
- **The clipboard is ready.** After every capture the clipboard holds one line that asks the agent to read the tray file — or the full text, if you switch that on in the menu.
- **One tray, started for you.** Captures collect in the current tray. A new tray starts when an agent fetched the current one, after 30 minutes without a capture, or when you press **⌘⇧N**. Trays are named after the first source and are never deleted automatically.
- **MCP server.** Agents can fetch the latest tray themselves, so you do not even paste.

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

1. Download `TossOver-0.3.2.zip` from the [Releases](https://github.com/kcaseymei/tossover/releases) page and unzip it.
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

**MCP.** Register the bundled server once, then ask the agent to "get my latest TossOver tray":

```bash
claude mcp add --scope user tossover -- "$HOME/Applications/TossOver.app/Contents/MacOS/tossover-mcp"
```

(If the app is in `/Applications`, use `/Applications/TossOver.app/Contents/MacOS/tossover-mcp`.)

Tools: `list_trays`, `get_tray` (marks the tray as fetched, so your next capture starts a new one), `mark_tray_fetched`. The server only reads `~/TossOver/trays`; it never deletes.

## Good to know

- The interface is in Chinese or English, following your system language; change it in the menu under 语言 / Language.
- The three shortcuts can be changed or switched off in the menu under Shortcuts…. They are global: while TossOver runs, other apps do not receive the same combination (by default ⌘⇧N: new folder in Finder, incognito window in Chrome).
- Jump links (`#:~:text=`) work in Chrome, Edge, Safari and other browsers that support text fragments.
- OCR cannot read keyboard symbols such as ⌘ and may miss a list number; the screenshot is always there for the agent to check.

## Development

`./build.sh --package` makes `dist/TossOver-<version>.zip` (universal binary, ad hoc signed). `./test.sh` checks the tray model, the text layout and the jump links without the screen.

## License

[MIT](LICENSE)
