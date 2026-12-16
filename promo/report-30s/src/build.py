"""Compile independent, seekable HyperFrames projects from shared artwork."""
from pathlib import Path
from shutil import copyfile
from hashlib import sha256
import json
import subprocess
import sys

src = Path(__file__).resolve().parent
root = src.parent
assets = root / "assets"
assets.mkdir(exist_ok=True)
music = assets / "mixkit-130.mp3"
if not music.is_file() or sha256(music.read_bytes()).hexdigest() != "95972c602ff0686e298792f45b384f0e15477f3cf983f05dd98fd5e5d965eed6":
    raise SystemExit("Expected the licensed Tech House vibes source. See AUDIO.md.")

def mix_audio(duration):
    # The first downbeat is 36 ms in. Crossfade the final hit onto the button press.
    subprocess.run(["node", str(src / "sound.mjs"), str(duration)], cwd=root, check=True)
    hit = duration - 2
    source_end = {30: 27.65, 48: 45.37, 56: 53.24}[duration]
    mix = (
        "[0:a]asplit=2[body][ending];"
        f"[body]atrim=start=0.036:end={source_end},asetpts=PTS-STARTPTS,atempo=0.983606557,"
        f"atrim=duration={hit+.01:.2f},afade=t=in:d=0.009[verse];"
        "[ending]atrim=start=94.452:end=96.65,asetpts=PTS-STARTPTS[hit];"
        f"[verse][hit]acrossfade=d=0.02,aresample=48000,atrim=duration={duration},"
        f"afade=t=out:st={duration-.9:.2f}:d=0.9,volume=-7.5dB[music];"
        "[music][1:a]amix=inputs=2:duration=first:normalize=0"
    )
    suffix = "" if duration == 30 else f"-{duration}"
    output = assets / f"promo{suffix}.wav"
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", str(music), "-i", str(assets / f"actions{suffix}.wav"),
                    "-filter_complex", mix, "-ar", "48000", "-ac", "2", str(output)], check=True)
    return output


mixes = {}
template = (src / "stage.html").read_text()
versions = ("follow", "anchor", "flight", "flight-billing", "flight-48s", "flight-56s")
story = src / "story"
report = dict(story="Check a report", subject="Sign-ups drop, week 47",
              ask="Why did sign-ups drop last week?", detail="Need a short answer for Monday.",
              edit="ads", note="2–3 sentences, review 9:30", count=59, chartName="Weekly sign-ups",
              chartText="Weekly sign-ups &nbsp; W44 1,184 &nbsp; W45 1,206 &nbsp; W46 1,242 &nbsp; W47 864")
billing = dict(story="Explain an invoice", subject="November invoice",
               ask="Why did our bill go up by $180?", detail="We’re still on the same plan.",
               edit="fees", note="Draft an email explaining the $180", count=62, chartName="November API usage",
               chartText="118,000 calls · 100,000 included · 18,000 extra × $0.01")
for name in sys.argv[1:] or versions:
    if name not in versions:
        raise SystemExit("Unknown composition")
    folder = root / name
    (folder / "assets").mkdir(parents=True, exist_ok=True)
    trial = name == "flight-56s"
    extended = name == "flight-48s" or trial
    duration = 56 if trial else 48 if extended else 30
    if duration not in mixes:
        mixes[duration] = mix_audio(duration)
    copyfile(mixes[duration], folder / "assets/promo.wav")
    # Tint only the promo tile. Preserve the product mark and the original SVG.
    icon = (root.parents[1] / "assets/icon.svg").read_text()
    (folder / "assets/icon.svg").write_text(icon.replace("#1b1a18", "#29144c"))
    copyfile(root.parent / "report-20s/hyperframes.json", folder / "hyperframes.json")
    invoice = name == "flight-billing" or extended
    flight = invoice or name == "flight"
    style = (src / "stage.css").read_text()
    if flight:
        style += (src / "flight.css").read_text()
    if invoice:
        style += (src / "billing/stage.css").read_text()
    holds = json.loads((story / "holds.json").read_text()) if trial else []
    motion = (src / "motion.js").read_text().replace("@holds", json.dumps(holds))
    variant = "flight billing" if invoice else name
    scenes = ""
    mark = '<img src="assets/icon.svg" alt="">'
    if extended:
        variant += " extended"
        scenes = (src / "story/scenes.html").read_text()
        scenes = scenes.replace("@issueApp", "Store admin" if trial else "Metabase")
        scenes = scenes.replace("@issueName", "Orders" if trial else "November API usage")
        scenes = scenes.replace("@exportBody", (story / "orders.html").read_text().strip() if trial else "@plot")
        style += (src / "story/scenes.css").read_text()
        if trial:
            style += (story / "orders.css").read_text()
        style += (src / "story/pass.css").read_text()
        motion += (src / "story/scenes.js").read_text()
        mark = '<div id="endMark">' + icon.replace("#1b1a18", "#29144c") + '</div>'
    page = template.replace("@style", style).replace("@motion", motion).replace("@variant", variant)
    page = page.replace("@duration", str(duration)).replace("@scenes", scenes).replace("@endMark", mark)
    caret = '<i id="caret"></i>'
    page = page.replace("@replyCaret", "" if flight else caret)
    if flight:
        chapters = (story / "chapters.html" if trial else src / "flight.html").read_text()
        chapters += (story / "recap.html").read_text()
        page = page.replace("@newTray", "New tray").replace("@agentLabel", "")
        page = page.replace("@handoff", '<div id="handoff">Hand to AI (path)</div>')
        page = page.replace("@corners", '<div id="corners"><i></i><i></i><i></i></div>')
        page = page.replace("@ripple", '<span class="pressMask"><i id="ripple"></i></span>')
    else:
        chapters = """@keyC @keyB @keyV @keyN
      <div id="summary" class="chapter">@subject <span>· 2 items</span></div>
      <div id="receipt" class="chapter">Pasted the text and 2 screenshots</div>"""
        page = page.replace("@newTray", "Start a new tray").replace("@agentLabel", '<span>For agents</span><b>Hand to AI (path)</b>')
        page = page.replace("@corners", "").replace("@ripple", "").replace("@handoff", "")
    if extended:
        page = page.replace('<i id="ripple">', '<i id="glint"></i><i id="ripple">')
        page = page.replace("@stub", (src / "story/pass.html").read_text())
        page = page.replace("@tagline", "Box it. Add a note.<br>Hand it to <b>your AI.</b>")
    else:
        page = page.replace("@stub", "").replace("@tagline", "Box it. Add a note. Hand it to your AI.")
    page = page.replace("@chapters", chapters)
    for part in ("switcher", "avatar", "plot", "ticket1", "ticket2", "question", "table", "tools", "plane"):
        artwork = src / ("billing" if invoice and part in {"plot", "table", "ticket2"} else "") / (part + ".html")
        fragment = artwork.read_text().strip()
        if part == "table":
            # Only the reply is editable. Keep the source and all its previews intact.
            if flight:
                label = "Overage" if invoice else "Paid"
                reply = fragment.replace(f"<span>{label}</span>",
                    f'<span contenteditable="true" spellcheck="false">{label}<span id="edit"></span>{caret}</span>')
            else:
                reply = fragment
            page = page.replace("@replyTable", reply)
        page = page.replace("@" + part, fragment)
    page = page.replace("@hook", "Still switching<br>between apps and AI?" if trial else
                        "How many times a day do you<br>switch between apps and AI?")
    copy = billing if invoice else report
    if trial:
        copy = dict(billing, ask="Why the extra $180?", detail="Our plan hasn’t changed.", note="Draft a reply")
    for key, value in copy.items():
        page = page.replace("@" + key, str(value))
    for action, letter in [("Copy text from screen","C"), ("Add to this tray","B"),
                           ("Copy whole tray","V"), ("New tray","N")]:
        keys = "".join(f"<kbd>{key}</kbd>" for key in "⌃⌥" + letter)
        page = page.replace("@keys" + letter, f'<span class="keys">{keys}</span>')
        page = page.replace("@key" + letter, f'<div id="key{letter}" class="chapter">{action}<div>{keys}</div></div>')
    assert all(token not in page for token in ("@key", "@plot", "@question", "@edit", "@reply"))
    if flight:
        assert page.count('id="edit"') == 1 and page.count('id="caret"') == 1
    (folder / "index.html").write_text(page)
    print("Built", name)
