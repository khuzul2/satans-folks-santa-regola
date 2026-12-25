#!/usr/bin/env python3
"""Sums the parts written by village_day.sh: village_day_sum.py <out dir> [lines per kind]."""
import glob
import json
import os
import sys

parts = [json.load(open(p)) for p in glob.glob(os.path.join(sys.argv[1], "day_*.json"))]
lines = int(sys.argv[2]) if len(sys.argv) > 2 else 8
parts.sort(key=lambda r: (r["from"] - 5) % 24)
kinds = {}
for r in parts:
    for k, v in r["issues"].items():
        kinds[k] = kinds.get(k, 0) + int(v)
ticks = sum(r["ticks"] for r in parts)
print("parts %d, ticks %d, wall %.0f s, most bodies %d" % (len(parts), ticks, sum(r["wall_s"] for r in parts), max(r["most_bodies"] for r in parts)))
print("gap mean %.2f m, max %.2f m" % (sum(r["gap_mean"] * r["ticks"] for r in parts) / ticks, max(r["gap_max"] for r in parts)))
print("director us mean %.0f, p99 %d, max %d; tick us mean %.0f, p99 %d" % (
    sum(r["director_us_mean"] * r["ticks"] for r in parts) / ticks, max(r["director_us_p99"] for r in parts),
    max(r["director_us_max"] for r in parts), sum(r["tick_us_mean"] * r["ticks"] for r in parts) / ticks, max(r["tick_us_p99"] for r in parts)))
print("issues", kinds)
worst = sorted((w for r in parts for w in r["worst"]), key=lambda w: -w[0])[:8]
for w in worst:
    print("  gap max %.1f mean %.2f %s" % tuple(w))
for k in kinds:
    print("==", k)
    seen = [s for r in parts for s in r["log"].get(k, [])]
    for s in seen[:lines]:
        print("  ", s)
