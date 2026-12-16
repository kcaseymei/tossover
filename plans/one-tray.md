# One tray until you start a new one (0.7.0)

Decided by Casey on 2026-12-14 in the 【ideas】TossOver session. Ships with 0.7.0, together with phone capture and PDF page numbers (`plans/phone-capture.md`). Built on branch `one-tray` (based on `pdf-page-numbers`); not merged, released or installed before the 0.7.0 step.

## Problem

Casey gathers captures from several windows into one tray. Enter / Hand to AI on the strip handed the tray off, so the next capture from another window opened a new tray and the pieces were split.

## Rules

1. Capture-to-tray always adds to the current tray. Enter on the strip saves the note and closes the strip; it does not hand the tray off. The strip says how many pieces the tray holds ("这一盘已有 3 段").
2. ~~Hand to AI (strip button, floating-button menu, menu bar, tray window) copies the hand-off line for the whole tray and keeps the tray open. Later captures still join it, and the next hand-off says which pieces are new (the existing `sentCount` note).~~ Replaced by Casey on 2026-12-15: captures still go into the current tray by default, and ⌃⌥N starts a new one. ~~Once the tray is copied (Hand to AI, Copy for web chat, or Copy path in the tray window), the next capture starts a new tray automatically.~~ Corrected the same day: the clipboard holds the hand-off line after every capture anyway, so Hand to AI and Copy path don't count. Only copying the whole tray out (Copy for web chat) makes the next capture start a new tray. An agent fetching the tray does not count. Recent trays › "Add to this tray again" continues an old tray, and its next hand-off still says which pieces are new.
3. New tray starts a new tray and puts the previous tray's hand-off line on the clipboard, with a short notice ("上一盘已复制，可以贴给 AI"). The capture into the new tray keeps that line on the clipboard; the capture after it puts the new tray's line there as usual.
4. ~~Trays no longer split on hand-off, on copying the line or text in the tray window, or when an agent fetches the tray.~~ (2026-12-15: Copy for web chat now starts a new tray on the next capture, see rule 2; hand-off, copy path and agent fetches still don't.) Those still mark the items so far as sent. The idle rule stays, at 2 hours without a capture (was 30 minutes).
5. Earlier trays stay reachable: "最近的盘" in the floating-button menu and the menu bar lists the recent trays, each with "复制交接" and "接着放这一盘". Agents use `list_trays` / `search_trays`.
6. New default shortcuts (right-hand letters, ⌃⌥ to avoid Chrome and Finder: ⌘⇧N is incognito and New Folder, ⌘⇧B / ⌘⇧M are Chrome too):
   - ⌃⌥B: capture into the current tray (B = box), was ⌘⇧1
   - ⌃⌥N: new tray (and copy the previous tray's line), was ⌘⇧N
   - ⌃⌥C: capture and copy the text only (C = copy), was ⌘⇧2
   Users who set their own shortcut keep it. Users on the old defaults (nothing stored, or a stored value equal to the old default) move to the new ones, once. If a new default is already one of the user's own shortcuts, that action keeps its old default.
7. README (en/zh), in-app texts, menus and the product page copy are updated on the branch; the product page goes live only with the 0.7.0 release.

## Public build without phone capture

Casey, 2026-12-14: the public 0.7.0 does not include phone capture; it stays on her own Mac for about two weeks. `build.sh` builds phone capture only with `PHONE=1`: on by default for the local install (`./build.sh`), off by default for `./build.sh --package` (the public build). Without it, `phone.swift` and `phonewindow.swift` are left out, both "连接手机 AI…" menu items are compiled out, and nothing contacts the relay. `--package` stops with an error if the app or MCP binary contains the relay address or the phone menu text. The product page keeps "makes no network connection" and has no phone section.

## Better tray names (Casey, 2026-12-14)

Recent Trays showed many trays named "Claude" (Claude desktop's window title) and one named after an image file in Preview ("HYTu01NWoAAiA8Z (2700×2183)").

- A window title is weak when, after cleaning, it is empty, equals the app name, or is an image file name (with a "(W×H)" size or an image extension).
- With a weak title the tray is named from the first note; with no note, from the first words of the recognized text (6 words, at most 30 characters); otherwise app + time.
- A better name replaces a weaker one when it arrives later: recognized text replaces app + time, and a note replaces both. A name typed by hand (rename) is never replaced.
- Only the name and the heading change. The folder keeps its first name, because screenshots are still being written there. Casey confirmed this on 2026-12-15: only a name she types herself moves the folder. A " 2" folder suffix only means another tray with the same app and time already exists.
- `TrayMeta.nameFrom` records where the name came from ("app", "text", "chip", "note"; nil = window title). Older tray.json files read fine.

Changes after the first test round (Casey, 2026-12-15):
- A note made only of chip requests ("Summarize", "总结一下", including the old "… this" wording) is not a typed note and never names a tray on its own.
- With a chip on the first capture, the name is the chip, then "：", then the first words of the text, cut at 20 characters (English on a whole word). Example: "Summarize：原来已经换好了…". Order: app + time < words < chip + words < words typed in the note. A later capture's chip does not rename the tray. A tray with a window-title name keeps it.
- ⌘ misread before Q or Z in Chinese text is fixed for 8, °, 36 and 38, as in "36Q 退出".

## Copy for chat and the Claude desktop app (Casey, 2026-12-14)

Audience: people who use ChatGPT / Claude in a browser or the Claude desktop app, where a file path cannot be opened.

Paste experiment (2026-12-14). A local test page logged what each browser's paste event received. WebKit was tested through WKWebView (Safari's engine) and Chromium through a throwaway Chrome with a temporary profile (the Claude desktop app is also Chromium).

| Pasteboard shape | WebKit (Safari) | Chromium (Chrome, Claude app) |
|---|---|---|
| one item: text + PNG | text + 1 image | text + 1 image |
| items: text, PNG, PNG | text + 2 images | text + 1 image (first) |
| text + file URLs | text only | text only |
| file URLs / Finder filenames only | 2 files | 1 file |
| text + HTML with data-URI images | text + HTML (2 img tags), no files | same |

How chatgpt.com and claude.ai treat a paste that has both text and files was not tested (that needs Casey's accounts).

Casey's choice (2026-12-14): (A) several screenshots are stitched into one image, labelled 附图 1…n top to bottom, and pasted together with the text in one go. It is wired into the strip ▾, the floating button, the menu bar, recent trays and the tray window (it replaces “复制全文”).

Later experiments (2026-12-14):
- Drag-out of several files could not be driven by a script; it is not verified.
- Auto-paste in sequence (text + image 1, ⌘V, image 2, ⌘V …, then the clipboard is restored) worked in 9 of 9 Chrome runs at 80–300 ms between pastes and failed at 30 ms.
  - It needs Accessibility.
  - It must check before every ⌘V that the same app is still frontmost.
  - A test run whose window failed to come forward pasted test images into the Claude app's input; nothing was sent.
  - It is not built: parked until Casey tries it by hand in the real chat sites (Casey, 2026-12-14). The test paste into the Claude app was found and cleared by Casey; nothing was sent.

Built:
- `chatcopy.swift`: clean text without screenshot paths ("（截图：附图 k）"), only the new items' screenshots after a hand-off, and the pasteboard as a text item plus one PNG item per screenshot.
- Connect: the Claude desktop app is a fourth agent. It writes `mcpServers.tossover` in `~/Library/Application Support/Claude/claude_desktop_config.json`, keeps the other settings, and makes a backup first; the app must be quit (⌘Q) and reopened.

## PDF file path without Accessibility (Casey, 2026-12-15)

Casey's resume captures in Preview had no file or page line: TossOver's Accessibility permission was off, so it could not read Preview's document path. She turns it on herself, and the app also gets a fallback without the permission:
- When the app is Preview and the window title is a .pdf file name, Spotlight (`mdfind -name`) looks for files with exactly that name, leaving out the Trash and paths that no longer exist. Exactly one: that path gives the File and page lines. None or several: no lines, as before. It gives up after 1.5 s.
- Accessibility, when granted, is asked first and always wins.
- Checked on her files: "…Resume_Stryker_Data Analyst.pdf" resolves to ~/Downloads (0.16 s). "…Mei_Stryker_Data Analyst.pdf" exists twice, so it gets no line.

## How the app asks for permissions (Casey, 2026-12-15: checklist and hint)

- First launch (or Screen Recording still off): a "Permissions TossOver uses" window. Each row says what the permission is for, whether it is required, and whether it is on. Screen Recording is required and turns orange when off. Accessibility is optional. Automation has no button, since macOS asks once per browser. The menu item "Permissions…" opens it again and replaces "Allow reading local file paths…".
- Before macOS's own Accessibility dialog, our explanation comes first: it is used for one thing, never clicks or types, and macOS calls it "control this computer" for every app. Only "Continue" opens the system prompt.
- A one-time hint on the card: a capture from a document app (Preview, Word, Pages, Acrobat, or a .pdf/.doc/.docx/.pages title) that got no file path, with Accessibility off. Answering it or closing the card ends it for good.
- Pictures were sent to Casey in chat (PNGs are not kept in git). Looks are Casey's call.


## Menus (Casey, 2026-12-15)

The menu-bar menu and the floating-button menu share one layout (`menus.swift`):
- 框选复制文字 ⌃⌥C · 放进这一盘 ⌃⌥B · 新开一盘 ⌃⌥N. The "Box →" prefixes and "then box" are gone.
- 这一盘：<name>（N） opens the tray, with 交给 AI（路径） and 复制整盘（文字＋截图） indented under it. "复制整盘" replaces "Copy for web chat" everywhere.
- 最近的托盘 › lists 8 trays, current first. Each has 复制交接 / 复制整盘 / 切到这一盘, and 全部托盘… at the bottom opens ~/TossOver/trays.
- 连接 › 连接 Agent… / 连接手机 AI… (the phone item only in PHONE builds; its text lives in main.swift so the public build has none). Then 设置… ⌘, and 帮助和权限…, which merges the guide and the permissions checklist (the guide has a 权限… button).
- The menu bar ends with 退出 TossOver ⌘Q; the floating button ends with 隐藏悬浮按钮.
- Not in this round: pasting screenshots one by one with ⌘V (needs Accessibility, a frontmost-app check before each ⌘V, never Return). Copy whole tray still pastes one stitched image.

## Copy whole tray, one screenshot at a time (Casey, 2026-12-15)

Chromium takes only the first image of a multi-image paste. With Accessibility on, Copy whole tray chosen from the menu bar or floating-button menu pastes the text, then each screenshot with its own ⌘V, 0.3 s apart (`chatpaste.swift`).

It runs only when:
- there is more than one screenshot;
- another app is in front;
- that app's focused element takes text (Chromium apps get AXManualAccessibility so they answer).

Before every ⌘V it checks the same app is in front and a text box still has the keyboard, and stops otherwise. It never presses Return. Afterwards the clipboard holds the usual text + stitched image.

From the card ▾ or the tray window, or when the checks fail, it copies the stitched version as before. Casey tries it by hand on `pages/paste-test.html` (a local page that counts pasted images) before using it in a real chat.

## ⌃⌥V: copy whole tray (Casey, 2026-12-15)

Copy whole tray gets the shortcut ⌃⌥V and moves up into the shortcut group at the top of both menus (Casey: it has a shortcut, so it sits with the others). Under the tray header only 交给 AI（路径） stays.
- With the cursor in a chat box, ⌃⌥V pastes the text and every screenshot, even when there are only 0–1 of them.
- It waits for ⌃⌥ to be released before the first ⌘V.
- The guards are the same as from the menu. Without them it copies the stitched version.
- The shortcut can be changed in Settings → Shortcuts. If a user already had ⌃⌥V on another action when shortcuts were migrated, this one starts switched off.

## OCR fixes for 0.7.0 (Casey, 2026-12-15)

Three misreads from Casey's trays are fixed. On all 48 of her saved captures, only those spots changed, compared with the previous build.
- **"Power BI DAX)":** Vision's top candidate lost the "(", but a lower candidate had it. When the top candidate has a ")" with no "(" before it, and a candidate about as sure is the same text with the "(" put back, that candidate is taken. Brackets carried over from the line before or after are left alone.
- **"Apr 2026 - Present" merged into the next bullet:** a line that starts far left of the line above (more than 0.3 of the width, such as a right-aligned date beside a job title) starts a new paragraph.
- **"全部托" / "盘…" read as "脑..":** a short (≤ 4 characters) low-confidence line is read again at 2x together with the line above. The new read is kept only if the line above comes back unchanged. ".." or "..." right after Chinese becomes "…".
- **Tried and rejected:** OCR of every capture at 2x, and re-reading every low-confidence line at 2x. On her captures, both changed many lines, some for the worse (for example "Disconnect，然后 8Q 退出" came back as garbage).
