"""Build the local screening page, with an integrity-pinned player and native feedback."""
from pathlib import Path
from base64 import b64encode
from hashlib import sha256
import subprocess

here = Path(__file__).resolve().parent
base = here.parent
target = base.parents[1] / "pages/tossover-promo-30s.html"
target.parent.mkdir(exist_ok=True)
for film in ("follow", "anchor", "flight", "flight-billing"):
    mp4 = base / f"renders/tossover-{film}.mp4"
    if not mp4.is_file():
        raise FileNotFoundError(mp4)
    poster = base / f"renders/{film}.jpg"
    if not poster.is_file() or poster.stat().st_mtime < mp4.stat().st_mtime:
        subprocess.run(["ffmpeg","-v","error","-y","-ss","14.86","-i",str(mp4),
                        "-frames:v","1","-vf","scale=1440:-2","-q:v","2",str(poster)],check=True)
subprocess.run([str(Path.home()/".agent-rules/bin/am-render"),"--no-open","--group","TossOver",str(here/"screening.md"),
                "-o", str(target)],check=True)
source = target.read_text()
script = (here / "player.js").read_text()
digest = b64encode(sha256(script.encode()).digest()).decode()
# Scope this page to local media and this exact player, leaving the tool and other pages untouched.
for key, replacement in [
    ("media-src data:", "media-src data: file:"),
    ("img-src data:", "img-src data: file:"),
    ("script-src 'sha256-", "script-src 'sha256-" + digest + "' 'sha256-"),
    ("</body>", "<script>" + script + "</script>\n</body>"),
]:
    if source.count(key) != 1:
        raise ValueError(f"Unexpected template at {key}")
    source = source.replace(key,replacement,1)
target.write_text(source)
print("Screening page:",target)
