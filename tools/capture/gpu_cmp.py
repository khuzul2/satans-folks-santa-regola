"""Print gpu_ms per shot of several capture report.json files side by side: python tools/capture/gpu_cmp.py a/report.json b/report.json"""
import json
import sys

reports = [json.load(open(p)) for p in sys.argv[1:]]
names = [s["name"] for s in reports[0]["shots"]]
tot = [0.0] * len(reports)
for n in names:
    row = []
    for i, r in enumerate(reports):
        v = next(s["gpu_ms"] for s in r["shots"] if s["name"] == n)
        tot[i] += v
        row.append("%6.2f" % v)
    print("%-32s %s" % (n, " ".join(row)))
print("%-32s %s" % ("MEAN", " ".join("%6.2f" % (t / len(names)) for t in tot)))
