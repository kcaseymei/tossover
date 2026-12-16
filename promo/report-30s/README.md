# TossOver · Flight

[Local screening page](../../pages/tossover-promo-30s.html) · [Shot list](SPEC.md) · [Review](REVIEW.md) · [Selected music and licence](AUDIO.md)

## Extended cuts

[56 s trial](renders/tossover-flight-56s.mp4) · [48 s original](renders/tossover-flight-48s.mp4) · [Compare corresponding scenes](../../pages/tossover-flight-56s-vs-48s.html)

The trial keeps the opening and boarding pass at their original lengths. Each entry in `src/story/holds.json` inserts one second after a result on the 48 s timeline. Motion and sound use the same source clock. The ten chapters start at 0, 3, 8, 14, 21, 31, 38, 42, 48 and 52 seconds.

At 38 s the invoice moves to Recent trays. At 42 s a separate store app shows a failed CSV export. Only that error goes into the Orders tray. The chat and Codex prompts both stay unsent. In the product, copying a whole tray already starts a fresh tray on the next capture. The film shows the explicit New tray shortcut as an option.

Build and check the trial independently, inspect the snapshots, then render during the regular window.

```sh
python3 src/build.py flight-56s
CI=1 npm_config_offline=true python3 src/check.py flight-56s
npx --offline --yes hyperframes@0.10.43 snapshot flight-56s --at 0,2.3,6.7,12.7,19.4,22.9,30.4,34.57,37.57,38,38.55,39.68,40.8,41.9,42.65,43.94,44.76,45.62,46.1,47.5,50.7,52.48,53.79,54.09,55.92 --no-end -o .hyperframes/flight56/review
python3 src/render.py flight-56s
```

## 30 s cuts

[Black Flight · November invoice](renders/tossover-flight-billing.mp4) opens first on the screening page. [Orange Flight · Weekly sign-ups](renders/tossover-flight.mp4) shares its five chapters, shortcut recap and closing card. Both are 30 seconds at 1920 × 1080 and 30 fps. The titles and keycaps live in `src/flight.html` and `src/flight.css`. The invoice artwork and black desktop overrides live in `src/billing/`.

The chapter starts are 3.9, 7.5, 15.5, 20 and 22.5 seconds. The four shortcuts appear together from 25.25 seconds, followed by the card at 26.5 and the Download click at 28. The older screening page has approximate jump times for the original cuts.

The original three 30 s HyperFrames cuts share the same opening, orange desktop and Tech House vibes soundtrack. Each MP4 is 1920 × 1080 at 30 fps.

- [Follow](renders/tossover-follow.mp4) tracks the active app horizontally.
- [Anchor](renders/tossover-anchor.mp4) holds the tray on the right during capture and paste.
- [Flight](renders/tossover-flight.mp4) follows the cards into a horizontal tray.

The local page preserves playback time, volume, speed and pause state across versions. Keep the page and the renders in their relative locations. The link under the player downloads the selected MP4.

## Rebuild from this directory

Use Node, Python 3.9+, FFmpeg and HyperFrames 0.10.43. The source uses the existing GSAP 3.15.0 reference, the repository SVG mark and the HyperFrames config from the 20-second project. Restore the licensed local MP3 as described in [AUDIO.md](AUDIO.md) before building. The source music, audition clips, derived folders and audio stems are ignored by Git.

```sh
python3 src/build.py flight flight-billing
CI=1 python3 src/check.py flight flight-billing
for name in flight flight-billing; do
  npx --yes hyperframes@0.10.43 snapshot "$name" --at 0,0.74,1.87,4.34,5.22,6.12,6.4,7.23,7.9,9.8,11.05,13.12,14.9,15.45,16.33,17.4,18.17,19.55,20.85,22.22,23.14,23.8,24.5,25.1,25.89,26.5,26.91,27.61,28.1,29.8 --no-end -o ".hyperframes/round3/$name"
done
```

Inspect the frames before rendering. Build, check and render accept cut names. Omitting cut names selects all six compositions. The 30 s screening page needs the four short MP4s.

```sh
python3 src/render.py flight-billing flight
python3 src/screening.py
```

The render helper runs one cut at a time with two workers within 10:30–22:50 Pacific. Close any remaining HyperFrames warm check process from your own run. The page builder uses Casey's local am-render, permits local media and pins the player script by SHA-256. It replaces the generated review page in place. No preview server is required.
