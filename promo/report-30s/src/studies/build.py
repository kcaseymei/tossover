"""Prepare four independent four-second end card studies for a single HyperFrames render."""
from pathlib import Path
from shutil import copyfile

src = Path(__file__).resolve().parent
root = src.parents[1]
out = root / ".hyperframes/flight48/studies"
out.mkdir(exist_ok=True, parents=True)
(out / "assets").mkdir(exist_ok=True)
copyfile(root / "flight-48s/assets/icon.svg", out / "assets/icon.svg")
copyfile(root / "flight-48s/hyperframes.json", out / "hyperframes.json")
page = (src / "index.html").read_text()
buttons = """<div class="actions">
  <div class="primary"><svg viewBox="0 0 24 24"><path class="drop" d="M12 3v12m-5-5 5 5 5-5"/><path d="M3 16v4h18v-4"/></svg>Download for Mac<i></i></div>
  <div class="secondary"><svg viewBox="0 0 24 24"><path d="m12 2 3 6.4 7 1-5 5 .9 7.1L12 18l-6.1 3.5 1.1-7-5-5 7-1Z"/></svg>Star on GitHub</div>
</div>"""
page = page.replace("@brand", '<img class="brand" src="assets/icon.svg" alt="">')
page = page.replace("@choices", buttons).replace("@line", "Box it. Add a note. Hand it to your AI.")
for token, path in [("@plane", src.parent/"plane.html"),("@css",src/"cards.css"),("@script",src/"cards.js")]:
    page = page.replace(token, path.read_text().strip())
(out/"index.html").write_text(page)
print(out)
