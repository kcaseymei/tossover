# TossOver

Mac menu-bar tool: box an area of the screen and get its text, or collect it into a basket for an agent.

## Use
- ⌘⇧2: box an area → text goes to the clipboard (Chinese layout tidied, Chinese punctuation fixed).
- ⌘⇧1: box an area → added to the basket window with text, screenshot and source (app, window title, browser URL, a link that jumps to the passage, local file path). The cursor waits after `批注：`; hold Right Option to dictate with Handy.
- Basket buttons: 复制路径 (⌘↩, for Claude Code / Codex), 复制全文 (for web chats), 新篮子, 打开文件夹.
- Baskets are saved in `~/TossOver/baskets/<time>/basket.md` with `1.png`, `2.png` … next to it.

## Build
`./build.sh` compiles into `~/Applications/TossOver.app`, signs it with the local "TextGrab Local Signing" certificate (so Screen Recording permission survives rebuilds) and restarts it.

## Permissions
- Screen Recording: required.
- Automation (per browser, asked on first use): browser URL.
- Accessibility (menu: 允许读取本地文件路径…): file path for Preview, Word, VS Code and others. Optional.

## Status (2026-12-07)
- Positioning (Casey, 2026-12-07): portfolio + personal use. Free and open source later; no paid version unless two weeks of own use and ~10 testers show steady weekly use.
- Target users: people who read, watch and research and hand material to agents — not developer bug reports (crowded: ScreenClip, ClipFix, PromptShot, ContextClip).
- Done: OCR + layout tidy, Chinese punctuation, start at login, stable signing, basket with source detection.
- Not tested on the real screen yet: browser URL lookup, jump link in a real page, Handy dictation into the basket window.
- Baskets are not written into kici-wiki automatically: Kici rules forbid automatic capture; save to Kici on request.
- Renamed TextGrab → 茶虫 (a mishearing of “查重”) → TossOver on 2026-12-07 ("Text Grab" exists on Windows; TossOver had no app or repo of the same name when checked; trademark and domain not checked). The bundle id stays `local.casey.textgrab` and the signing certificate keeps its old name, so granted permissions carry over.
- Ideas not started: built-in voice input (Swift rewrite of what Handy does), on-device summary button, continuous subtitle capture, custom hotkeys, card-style basket UI and permission onboarding.
- License: none yet (all rights reserved). Decide before making the repo public.
