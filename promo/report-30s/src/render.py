"""Render checked compositions locally, one at a time in the permitted window."""
import datetime as dt
import json
from pathlib import Path
import subprocess
import sys
from zoneinfo import ZoneInfo

base = Path(__file__).resolve().parent.parent
zone = ZoneInfo("America/Los_Angeles")
(base / "renders").mkdir(exist_ok=True)
versions = ("follow", "anchor", "flight", "flight-billing", "flight-48s", "flight-56s")
for name in sys.argv[1:] or versions:
    if name not in versions:
        raise SystemExit("Unknown composition")
    checks = base / ".hyperframes" / f"{name}-check.json"
    scene = base / name / "index.html"
    if not checks.is_file() or checks.stat().st_mtime < scene.stat().st_mtime:
        raise SystemExit(f"Check {name} first")
    results = json.loads(checks.read_text())
    if not results["ok"] or results["browserSkipped"]:
        raise SystemExit(f"Review {name} check results")
    now = dt.datetime.now(zone)
    start = now.replace(hour=10,minute=30,second=0,microsecond=0)
    end = now.replace(hour=22,minute=50,second=0,microsecond=0)
    if now < start or now >= end:
        raise SystemExit("Render window is 10:30–22:50 America/Los_Angeles")
    video = base / "renders" / f"tossover-{name}.mp4"
    print(now.isoformat(), "rendering", video.name, flush=True)
    with (base / ".hyperframes" / f"{name}-render.log").open("w") as log:
        subprocess.run(["npx","--yes","hyperframes@0.10.43","render",name,"-w","2",
                        "--fps","30","--quality","looks","--strict","-o",str(video)],
                       cwd=base, stdout=log, stderr=subprocess.STDOUT, check=True,
                       timeout=(end-now).total_seconds())
    print(video.name, video.stat().st_size, "bytes", flush=True)
