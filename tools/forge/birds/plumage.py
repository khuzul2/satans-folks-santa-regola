"""Feathers as thin curved cards: flight feathers and their coverts on the wings' own bones, the tail, and loose ones all over the body.

A card is a strip of quads along the shaft, a little bent down towards its tip and roofed over the shaft. Its outline comes from the alpha of
the sheet (`paint.py`), where every kind of feather has its place (`SHEET`).
"""
from __future__ import annotations

import math

import numpy as np

from form import Form
from pose import Pose, rx, unit

# kind: (x, y, width along the shaft, height across) in pixels of a sheet of 1024, and how many stand side by side in it
SHEET = {"primary": (0, 736, 1024, 60, 1), "secondary": (0, 796, 1024, 76, 1), "tail": (0, 872, 1024, 72, 1), "covert": (0, 944, 1024, 80, 4),
         "contour": (736, 0, 288, 288, 4), "hackle": (736, 288, 288, 96, 4)}
SOLID = {"body": (0, 0, 736, 736), "beak": (736, 384, 144, 128), "beak_low": (880, 384, 144, 128), "leg": (736, 512, 224, 64), "claw": (736, 576, 96, 32),
         "eye": (832, 576, 64, 64), "mouth": (896, 576, 64, 32), "arm": (896, 608, 128, 128),
         "comb": (736, 608, 160, 128)}


def cell(kind: str, i: int):
    """Corner and size in uv (v up) of the i-th feather of a kind: along x, across y."""
    x, y, w, h, n = SHEET[kind]
    if kind == "contour":
        c, r = i % 2, i % n // 2
        x, y, w, h = x + c * 144, y + r * 144, 144, 144
    elif kind == "hackle":
        y, h = y + i % n * 24, 24
    elif kind == "covert":
        x, w = x + i % n * 256, 256
    return x / 1024, 1 - (y + h) / 1024, w / 1024, h / 1024


class Cards:
    """Collects cards: v, n, uv, col, and per vertex the bone or the weights of the body where it grows."""

    def __init__(self) -> None:
        self.v, self.n, self.uv, self.col, self.f, self.w = [], [], [], [], [], []
        self.count = 0

    def add(self, x, R, length, width, kind, i, along: int, w, tone=1.0, bend=.05, roof=.10, back=0.0, across: int = 2, root: float = .5, flip=False) -> None:
        """From x along R's first column; `back` curves it sideways, `bend` down, both as a share of the length; `root` is the width at the root."""
        u0, v0, du, dv = cell(kind, i)
        T, C = np.linspace(0, 1, along + 1), np.linspace(-1, 1, across + 1)
        V, N, U = [], [], []
        for t in T:
            g = root + (1 - root) * min(t / .22, 1.0)
            for c in C:
                hollow = -roof * width * abs(c) * g
                p = np.array((length * t, c * width * .5 * g + back * length * t * t, hollow - bend * length * t * t))
                q = unit(np.array((2 * bend * t, roof * np.sign(c) * (abs(c) > .1), 1.0)))
                V.append(x + R @ p)
                N.append(R @ q)
                U.append((u0 + du * (.004 + .992 * t), v0 + dv * (.5 + (.49 if not flip else -.49) * c * g)))
        k = self.count
        m = across + 1
        for a in range(along):
            for b in range(across):
                p, q, r, s = k + a * m + b, k + a * m + b + 1, k + (a + 1) * m + b + 1, k + (a + 1) * m + b
                self.f += [(p, s, r), (p, r, q)]
        self.v += V
        self.n += N
        self.uv += U
        self.col += [(tone,) * 3 if np.ndim(tone) == 0 else tuple(tone)] * len(V)
        self.w += [w] * len(V)
        self.count += len(V)

    def arrays(self) -> dict:
        return {"v": np.array(self.v), "n": np.array(self.n), "uv": np.array(self.uv), "col": np.array(self.col, float), "f": np.array(self.f), "w": self.w}


def wings(F: Form, C: Cards, lod: int, rng) -> None:
    """The left wing."""
    r, sk = F.r["wing"], F.sk
    fl = sk.flight
    vary = F.r["coat"]["spread"]
    for i, f in enumerate(fl):
        name = f["name"] + "L"
        R, x = sk.rest[name]
        prim = f["part"] == "primaries"
        tone = 1 + rng.uniform(-vary, vary) * .5
        R1 = R
        C.add(x - R[:, 0] * .010, R1, f["length"] + .010, f["width"], "primary" if prim else "secondary", 0, (6, 3, 1)[lod], {name: 1.0}, tone,
              bend=.045 if prim else .06, roof=.07, back=-.055 if prim and f["t"] < .75 else -.02, across=(2, 2, 1)[lod])
        if lod == 2:
            continue
        # coverts: rows over the root, each shorter and higher; one row below
        rows = r.get("coverts", [[0.004, 0.40, 1.05, 0.0008], [0.016, 0.235, 0.85, 0.0017], [0.027, 0.17, 0.72, 0.0025], [0.036, 0.13, 0.62, 0.0031]])
        full = float(np.mean([q["length"] for q in fl if q["part"] == "secondaries"]))
        for j, (fore, ln, wd, up) in enumerate(rows if lod == 0 else rows[:2]):
            far = .50 if prim else min(.42 + 1.3 * f["t"], 1.0) if f["part"] == "secondaries" else 1.0
            # narrow at the hand, or the coverts reach past the wrist of the closed wing
            if prim and j >= 2 and f["t"] < .5:
                continue
            p = x - R[:, 0] * (fore * far + .004) + R[:, 2] * (up * (.6 + .4 * far) - .0030) + R[:, 1] * rng.uniform(-.002, .002)
            R1 = R @ rx(-math.degrees(.0040 / (full * ln)))                         # the root dips under the row before it
            C.add(p, R1, full * ln * (1.08 if prim and j == 0 else 1) * rng.uniform(.94, 1.06), f["width"] * wd * (1.12 if prim else 1), "covert", int(rng.integers(4)),
                  (3, 1, 1)[lod] if j < 2 else 2 - lod, {name: 1.0}, 1 + rng.uniform(-vary, vary), bend=.05, roof=.10, root=.5)
        C.add(x - R[:, 0] * .012 - R[:, 2] * .0022, R, full * .5, f["width"] * 1.0, "covert", int(rng.integers(4)), 1, {name: 1.0}, .92 + rng.uniform(-vary, vary) * .5, bend=.01,
              roof=.04, root=.8)


def edge(F: Form, C: Cards, lod: int, rng) -> None:
    """The small coverts over the limb and the skin in front of it, laid on the open wing and carried by the limb's bones: above two rows, below one."""
    r, sk = F.r["wing"], F.sk
    P = Pose()
    P.fold = [0.0, 0.0]
    op = sk.frames(P)
    T = op["Body"][0]
    a, wrist = op["UpperL"][1], op["HandL"][1]
    tip = wrist + op["HandL"][0][:, 0] * r["hand"]["length"]
    ln = r["arm"]["length"]
    vary = F.r["coat"]["spread"]
    n = (11, 6, 4)[lod]
    up, back = T[:, 2], -T[:, 1]
    for row, (fore, long, off, side) in enumerate(((.10, .50, .0072, 1), (-.12, .46, .0058, 1), (.06, .60, -.0055, -1))[:(3, 2, 1)[lod]]):
        for i in range(n):
            u = (i + .5 * (row % 2)) / (n - .5) * 1.72                               # 0 shoulder, 1 wrist, then along the hand
            q = a + (wrist - a) * u if u <= 1 else wrist + (tip - wrist) * (u - 1)
            bone = "UpperL" if u < .42 else "ArmL" if u <= 1 else "HandL"
            hand = max(u - 1, 0) / .72
            size = ln * long * (1 - .45 * hand) * rng.uniform(.92, 1.08)
            d = unit(back + T[:, 0] * (.10 + .75 * hand) + up * side * -.02)
            z = unit(up * side - d * (up @ d) * side)
            x = q - d * ln * fore * (1 - .6 * hand) + up * off * (1 - .55 * hand)
            M = np.stack((d, np.cross(z, d), z), 1)
            Ro, xo = op[bone]
            Rr, xr = sk.rest[bone]
            C.add(xr + Rr @ Ro.T @ (x - xo), Rr @ Ro.T @ M, size, ln * 1.72 / n * 2.3, "contour", int(rng.integers(4)), (2, 1, 1)[lod], {bone: 1.0}, 1 + rng.uniform(-vary, vary),
                  bend=.05, roof=.10, root=.55)


def tail(F: Form, C: Cards, lod: int, rng) -> None:
    """Both halves."""
    q, sk = F.r["tail"], F.sk
    n = len(q["length"])
    vary = F.r["coat"]["spread"]
    for i in range(n - 1, -1, -1):
        for s in ("",) if i == 0 else ("L", "R"):
            name = "Tail" + (f"{i}{s}" if i else "")
            R, x = sk.rest[name]
            w = q["width"][0] + (q["width"][1] - q["width"][0]) * i / (n - 1)
            C.add(x, R, q["length"][i], w, "tail", 0, (5, 3, 1)[lod], {name: 1.0}, 1 + rng.uniform(-vary, vary) * .5, bend=q.get("bend", .03), roof=.06,
                  back=0.0, across=(2, 2, 1)[lod], flip=s == "R", root=.55)


def hue(F: Form, reg: dict) -> np.ndarray:
    """The tint that gives a card the colour of the body where it grows."""
    c = F.r["coat"]

    def rgb(h):
        v = np.array([int(h[i:i + 2], 16) for i in (1, 3, 5)]) / 255
        return np.where(v <= .04045, v / 12.92, ((v + .055) / 1.055) ** 2.4)
    base = rgb(c["body"])
    out = np.tile(base, (len(next(iter(reg.values()))), 1))
    for k, h in c.get("regions", {}).items():
        out += (rgb(h) - base) * reg[k][:, None]
    return np.clip(out / rgb(c.get("card", c["body"])), .3, 1.25)


def rump(F: Form, C: Cards, lod: int, rng) -> None:
    """Coverts over the root of the tail, on its bone: they close the step between the back and a tail that is carried high."""
    q = F.r["tail"].get("coverts")
    if not q or lod == 2:
        return
    R, x = F.sk.rest["Tail"]
    vary = F.r["coat"]["spread"]
    for back, out, ln, wd, n, lift in q:
        for i in range(n):
            a = (i + .5) / n * 2 - 1
            roof = math.radians(-62 * a)
            z = R[:, 2] * math.cos(roof) + R[:, 1] * math.sin(roof)
            d = unit(R[:, 0] + z * lift)
            z = unit(z - d * (z @ d))
            C.add(x + R[:, 0] * back + z * out, np.stack((d, np.cross(z, d), z), 1), ln * rng.uniform(.85, 1.12), wd, "contour", int(rng.integers(4)), 3 - lod, {"Tail": 1.0},
                  1 + rng.uniform(-vary, vary), bend=.10, roof=.14, root=.5)


def loose(F: Form, C: Cards, count: int, rng) -> None:
    """Feathers over the left half of the body that stand off a little: the outline gets an edge, and the joints of wing and tail are covered."""
    v, f = F.fine_v, F.fine_f
    a, b, c = v[f[:, 0]], v[f[:, 1]], v[f[:, 2]]
    m = (a + b + c) / 3
    area = np.linalg.norm(np.cross(b - a, c - a), axis=1)
    N = F.normal(m)
    reg = F.region(m)
    spec = F.r["feathers"]
    want = F.r["cards"].get("share", {"head": .25, "neck": 1.2, "throat": 2.4, "back": 1.0, "breast": .9, "belly": 1.1, "thigh": 1.0})
    p = area * sum(reg[k] * want[k] for k in want) * (reg["head"] < .12)
    pick = rng.choice(len(f), size=count * 6, p=p / p.sum())
    keep = []
    for i in pick:                                                                 # none on top of another
        if all(np.linalg.norm(m[i] - m[j]) > .0085 for j in keep):
            keep.append(i)
        if len(keep) >= count:
            break
    P, Nn = m[keep], N[keep]
    D = F.flow(P, Nn)
    W = F.weights(P)
    R = {k: x[keep] for k, x in reg.items()}
    vary = F.r["coat"]["spread"]
    order = np.argsort(P @ np.array((0, 1.0, .4)))
    tint = hue(F, {k: x[keep] for k, x in reg.items()})
    bare = F.r["thigh_r"][3][2] + .004                                              # none hang over the bare leg
    for i in order:
        kinds = np.array([R[k][i] for k in want])
        k = list(want)[int(np.argmax(kinds))]
        ln, wd = spec[k]
        if R["thigh"][i] > .2:
            ln = min(ln, (P[i][2] - bare) * 1.1)
            if ln < .012:
                continue
        long = k in F.r["cards"].get("hackles", ["throat"])
        d = unit(D[i] + np.cross(Nn[i], D[i]) * rng.normal(0, .10))
        lift = F.r["cards"].get("lift", {"throat": .26}).get(k, .13)
        d = unit(d * math.cos(lift) + Nn[i] * math.sin(lift))
        n = unit(Nn[i] - d * (Nn[i] @ d))
        M = np.stack((d, np.cross(n, d), n), 1)
        w = {b: float(x[i]) for b, x in W.items() if x[i] > .02}
        C.add(P[i] - Nn[i] * .0034, M, ln * 1.25 * rng.uniform(.85, 1.2), wd * 1.5 * rng.uniform(.9, 1.15), "hackle" if long else "contour", int(rng.integers(4)), 2, w,
              tint[i] * (1 + rng.uniform(-vary, vary)), bend=.05 if long else .14, roof=.12, root=.35)


def shoulder(F: Form, C: Cards, rng) -> None:
    """Shoulder and breast feathers that belong to the body and lie over the front of the closed wing, so that it grows out of the coat."""
    q = F.r["cards"].get("shoulder")
    if not q:
        return
    T, O = F.sk.rest["Body"]
    vary = F.r["coat"]["spread"]
    top = F.r["wing"]["shoulder_shut"][1]
    for row, (y, low0, low1, n, ln, wd, deep, off) in enumerate(q):
        for i in range(n):
            t = (i + .5 * (row % 2) + rng.uniform(-.15, .15)) / n
            low = low0 + (low1 - low0) * t
            a, na = F.sk.lay(y - top + rng.uniform(-.004, .004), low, deep)
            b, _ = F.sk.lay(y - top - ln * .8, low + rng.uniform(-.006, .008), off)
            d = unit(b - a)
            z = unit(na - d * (na @ d))
            C.add(O + T @ a, T @ np.stack((d, np.cross(z, d), z), 1), ln * rng.uniform(.88, 1.12), wd * rng.uniform(.92, 1.1), "contour", int(rng.integers(4)), 2, {"Body": 1.0},
                  1 + rng.uniform(-vary, vary), bend=.06, roof=.12, root=.35)


def bristles(F: Form, C: Cards, rng) -> None:
    """Stiff short feathers over the root of the beak, as ravens have; hens have none."""
    q = F.r["beak"]
    k = F.r["cards"].get("bristles", 0)
    if not k:
        return
    A = np.array(q["base"], float)
    for i in range(k):
        a = math.pi * (.10 + .80 * rng.uniform())
        x, z = math.cos(a), math.sin(a)
        if x < 0:
            x = -x
        p = A + np.array((x * q["half"] * .95, -.010 + rng.uniform(0, .008), z * q["up"] * .90))
        d = unit(np.array((x * .16, 1.0, .02 - .30 * z * 0 - .06)))
        n = unit(np.array((x, 0, z)) - d * (np.array((x, 0, z)) @ d))
        C.add(p, np.stack((d, np.cross(n, d), n), 1), q["length"] * rng.uniform(.34, .46), .0052, "hackle", int(rng.integers(4)), 2, {"Head": 1.0}, 1 + rng.uniform(-.2, .2), bend=-.02,
              roof=.1, root=.8)


def mirrored(a: dict) -> dict:
    """The other half of what was made for the left."""
    w = [{(k[:-1] + "R" if k[-1] == "L" and k not in ("Tail",) else k): x for k, x in d.items()} for d in a["w"]]
    return {**a, "v": a["v"] * (-1, 1, 1), "n": a["n"] * (-1, 1, 1), "f": a["f"][:, ::-1], "w": w}
