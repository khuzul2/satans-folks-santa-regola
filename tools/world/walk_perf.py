"""Per-group table of a pm1_walk run.log: primitives max, draws max, GPU p95, frame p95 (PERF / PERF_SUMMARY lines), and STUCK/FALL counts.
Usage: python tools/world/walk_perf.py <run.log> [<run.log> ...]"""
import re
import sys

for path in sys.argv[1:]:
    prims, draws, summ = {}, {}, {}
    stuck = fall = 0
    for line in open(path, errors="replace"):
        m = re.search(r"PERF group=(\S+) .*draws=(\d+) prims=(\d+)", line)
        if m:
            g = m.group(1)
            prims[g] = max(prims.get(g, 0), int(m.group(3)))
            draws[g] = max(draws.get(g, 0), int(m.group(2)))
        m = re.search(r"PERF_SUMMARY group=(\S+) .*frame_ms p50=([\d.]+) p95=([\d.]+).*gpu_ms p50=([\d.]+) p95=([\d.]+)", line)
        if m:
            summ[m.group(1)] = (float(m.group(3)), float(m.group(5)))
        if "[PT] STUCK" in line:
            stuck += 1
        if "[PT] FALL" in line:
            fall += 1
    print(path)
    print("%-14s %10s %9s %10s %11s" % ("group", "prims_max", "draws_max", "gpu_p95_ms", "frame_p95_ms"))
    for g in sorted(summ):
        print("%-14s %10.2fM %9d %10.2f %11.2f" % (g, prims.get(g, 0) / 1e6, draws.get(g, 0), summ[g][1], summ[g][0]))
    print("STUCK=%d FALL=%d" % (stuck, fall))
