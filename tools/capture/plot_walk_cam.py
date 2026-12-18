"""Plots walk_cam CSVs (camera y/x over time per segment) and prints dip rate, size, max frame jump.
usage: python tools/capture/plot_walk_cam.py out.png a.csv [b.csv ...]"""
import csv, sys
import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt


def load(p):
    with open(p) as f:
        return [(float(r["t"]), r["segment"], float(r["speed"]), float(r["cam_y"]), float(r["cam_x"]), float(r["roll_deg"])) for r in csv.DictReader(f)]


def stats(rows, seg):
    r = [x for x in rows if x[1] == seg]
    ys = [x[3] for x in r]
    if len(ys) < 10:
        return None
    # skip the first 0.6 s (ease in): dip count by local minima of y
    r2 = [x for x in r if x[0] - r[0][0] > 0.6]
    y2 = [x[3] for x in r2]
    mean = sum(y2) / len(y2)
    mins = sum(1 for i in range(1, len(y2) - 1) if y2[i] < y2[i - 1] and y2[i] <= y2[i + 1] and y2[i] < mean)
    dur = r2[-1][0] - r2[0][0]
    k0 = next(i for i, x in enumerate(r) if x[0] - r[0][0] > 0.1)
    jump = max(abs(ys[i] - ys[i - 1]) for i in range(k0, len(ys)))
    return mins / dur, (max(y2) - min(y2)) * 1000, jump * 1000


out = sys.argv[1]
files = sys.argv[2:]
segs = ["walk", "sprint", "crouch"]
fig, ax = plt.subplots(len(segs), len(files), figsize=(7 * len(files), 8), squeeze=False)
for j, fpath in enumerate(files):
    rows = load(fpath)
    for i, s in enumerate(segs):
        r = [x for x in rows if x[1] == s]
        t0 = r[0][0]
        t = [x[0] - t0 for x in r]
        a = ax[i][j]
        a.plot(t, [(x[3] - r[0][3]) * 100 for x in r], label="cam y (cm)")
        a.plot(t, [x[4] * 100 for x in r], label="cam x (cm)")
        st = stats(rows, s)
        a.set_title("%s %s  dips/s=%.1f  y p-p=%.1f mm  max frame jump=%.2f mm" % (fpath.split("/")[-1], s, *st), fontsize=9)
        a.set_xlabel("s")
        a.legend()
        print(fpath, s, "dips/s %.2f, y peak-peak %.1f mm, max frame step %.2f mm" % st)
    for s in ["stop", "stop2", "stop3", "jump"]:
        st = stats(rows, s)
        if st:
            print(fpath, s, "max frame step %.2f mm" % st[2])
plt.tight_layout()
plt.savefig(out, dpi=90)
