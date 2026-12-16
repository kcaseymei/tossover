# TossOver · Music and effects

Casey selected **Tech House vibes** by **Alejandro Magaña (A. M.)** on 2026-12-15 after hearing three 15-second previews. All six cuts use that recording, Mixkit item 130.

| Audition | Credit | Catalogue and source | Local 15 s preview | Source in |
| --- | --- | --- | --- | --- |
| 1 · Tech House vibes | Alejandro Magaña (A. M.) | [Mixkit Electronica](https://mixkit.co/free-stock-music/electronica/) · [MP3 130](https://assets.mixkit.co/music/130/130.mp3) | [Listen](previews/1-tech-house-vibes.m4a) | 15.760 s |
| 2 · Coffee or Tea | Michael Ramir C. | [Mixkit Electronica](https://mixkit.co/free-stock-music/electronica/) · [MP3 1168](https://assets.mixkit.co/music/1168/1168.mp3) | [Listen](previews/2-coffee-or-tea.m4a) | 27.420 s |
| 3 · On a Breezy Day | Michael Ramir C. | [Mixkit Electropop](https://mixkit.co/free-stock-music/electropop/) · [MP3 931](https://assets.mixkit.co/music/931/931.mp3) | [Listen](previews/3-on-a-breezy-day.m4a) | 15.420 s |

## Licence checked 2026-12-15

All three are covered by the [Mixkit Stock Music Free License](https://mixkit.co/license/#musicFree) ([licence text](https://mixkit.co/license/modal/musicFree/)). It permits free commercial use in video for the web, social media and online advertising. [Mixkit Music FAQ](https://mixkit.co/free-stock-music/) confirms royalty-free use without attribution. See also [User Terms](https://mixkit.co/terms/).

Keep standalone sources and local audition files out of distribution. Use the music within the promo. No music-only release, remix, rights-management registration, television or radio broadcast, CD/DVD or video game use. The licence does not transfer ownership. Refer any platform claim to Mixkit.

## Rebuild

Save the linked MP3 130 as `assets/mixkit-130.mp3` before building. Its SHA-256 is `95972c602ff0686e298792f45b384f0e15477f3cf983f05dd98fd5e5d965eed6`. The input, previews and intermediate WAV files are ignored locally.

`src/build.py` fits the instrumental intro and the auditioned groove to a 120 BPM picture grid from an estimated 122 BPM, preserving pitch. At 28 s, the original closing hit near 94.46 s lands on the Download click. The tail fades out by 30 s. `src/sound.mjs` generates only the quiet switch and air effects. The 48 kHz stereo mix measures −18.1 LUFS integrated and −6.8 dBTP before AAC encoding.

The extended cuts keep the music continuous through each added hold. The closing hit moves to 46 s in the original and 54 s in the trial. The 56 s AAC export measures −17.4 LUFS integrated and −6.6 dBTP.
