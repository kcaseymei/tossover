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

Leaning (not decided): offer 3 by default and 2 for users who want "say it once".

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
- 2026-12-07, Casey: the Cloudflare account exists (the same one as pawtrona.com).
- 2026-12-07, Casey: the first version connects Claude and ChatGPT together, to try both.
- 2026-12-07, Casey: the relay is acceptable. The privacy promise changes to the wording under "Privacy wording": phone notes are encrypted, held until the Mac picks them up, then deleted. Protecting user privacy stays the main promise.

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
