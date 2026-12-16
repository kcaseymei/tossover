"""Run sequential HyperFrames checks and print the issues that need review."""
import collections
import json
from pathlib import Path
import subprocess
import sys

base = Path(__file__).resolve().parent.parent
out = base / ".hyperframes"
out.mkdir(exist_ok=True)
for version in sys.argv[1:] or ["follow", "anchor", "flight", "flight-billing", "flight-48s", "flight-56s"]:
    samples = "0,0.39,0.72,1.03,1.4,1.88,2.95,3.96,4.55,5.18,5.9,6.52,7.18,8.56,9.89,10.72,11.08,12.82,13.2,14.87,16.25,17.3,18.09,19.88,22.51,23.39,24.54,26.9,28.12,29.93"
    if version in ("flight", "flight-billing"):
        samples += ",6.3,7.5,15.45,15.8,18.8,20.2,21.1,22.33,23.08,23.9,24.5,25.65,26.5,27.65"
    if version in ("flight-48s", "flight-56s"):
        samples = ("0,0.75,1.7,2.92,3.3,3.87,4.43,5.27,5.88,6.74,7.23,7.57,8.55,9.37,9.95,10.86,11.66,"
                   "12.52,13.84,14.65,15.66,16.48,17.32,18.63,19.96,21.7,22.94,23.65,24.45,25.25,26.82,"
                   "27.67,28.65,29.58,30.49,31.83,32.84,33.33,34.29,35.57,36.6,37.32,37.85,38.35,38.72,"
                   "39.32,39.92,40.88,41.16,42.56,43.83,44.22,44.85,45.33,45.71,46.11,46.36,46.96,47.92")
    if version == "flight-56s":
        holds = json.loads((base / "src/story/holds.json").read_text())
        times = [t + sum(t >= h for h in holds) for t in map(float, samples.split(","))]
        times += [h + i + .5 for i, h in enumerate(holds)]
        times += [38.54, 39, 39.8, 40.8, 41.85, 42.45, 43.25, 44.25, 45.15, 46.15, 47.7, 54]
        samples = ",".join(f"{t:.2f}" for t in sorted(set(times)))
    with (out / f"{version}-check.json").open("w") as data, (out / f"{version}-check.log").open("w") as log:
        p = subprocess.run(["npx", "--yes", "hyperframes@0.10.43", "check", version, "--json",
                            "--at", samples],
                           cwd=base, stdout=data, stderr=log)
    result = json.loads((out / f"{version}-check.json").read_text())
    print(version, "ok", result["ok"], "skipped", result["browserSkipped"], flush=True)
    for k,v in result.items():
        if isinstance(v,dict) and v.get("findings"):
            warnings = [issue for issue in v["findings"] if issue["severity"]!="info"]
            print(k, dict(collections.Counter(i["code"] for i in warnings)), flush=True)
            for issue in warnings:
                if issue["severity"]=="error":
                    print(issue["message"], issue.get("time"), issue.get("selector"))
    if p.returncode or not result["ok"] or result["browserSkipped"]:
        sys.exit(1)
