"""The confessional of the village church: a new joiner's box from Trento that the valley has already worked on.

    python3 tools/forge/forge_confessional.py [--work=DIR] [--steps=cloth,bake,paint,export]

Needs the Blender module and Pillow (`pip install bpy==5.3.1 numpy pillow`), no graphics card, about 3 minutes. Writes
assets/forged/props/confessional.glb + .json and assets/forged/props/confessional/{wood,cloth}_*. Deterministic (fixed seeds).

Metres in Godot's axes: x to the right seen from the front, y up, front +Z; the origin lies at the middle of the back, on the floor.
The player's half is the left one (x < 0). Meshes: Body, CurtainOpen, CurtainShut, ShutterOpen, ShutterShut; two materials,
`confessional_wood` (2048) and `confessional_cloth` (1024). Collision, markers and game materials: scenes/props/forged/confessional_model.tscn.

Everything of wood is a `plank`: a board with a rounded section, unrolled into one strip of the texture with the grain upright.
Texels go where the player looks: he stands for a minute half a metre from the lattice, so the wall round it has about 1.2 texels to
the millimetre across the grain and the backs of the boards almost none. Along the grain half as many do. The painting itself is in
paint_confessional.py.
"""
from __future__ import annotations

import json
import math
import sys
import zlib
from dataclasses import dataclass, field
from pathlib import Path
from typing import Callable

import bpy
import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
import paint_confessional as pc  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "assets" / "forged" / "props"
TEX = OUT / "confessional"
BUDGET = 12000
RES = 2048
CLOTH_RES = 1024
PAD = 3

X, Y, Z = np.eye(3)

# ---------------------------------------------------------------------------------------------- the box, in metres
HALF_W = 1.00
FRONT = 1.05                       # face of the posts
TOP = 2.35
IN_X = 0.962                       # inner faces of the side walls
IN_Z0, IN_Z1 = 0.034, 0.990        # inner face of the back wall, back of the front posts
WALL = 0.016                       # half the thickness of the wall between the halves
CEIL = 2.10
OPEN_Z = (0.325, 0.675)            # the lattice's opening
OPEN_Y = (1.40, 1.80)
DOOR_X = (0.046, 0.919)
CROSS = (0.4825, 2.108)            # the cross cut out over the priest's door
ROD = (1.905, 0.952)               # y, z of the curtain's rod
CLOTH_W, CLOTH_H = 1.30, 1.800


def seed_of(name: str) -> int:
    return zlib.crc32(name.encode()) & 0xFFFFF


@dataclass
class Strip:
    """A profile swept along a line: one island of the texture. prof rows: a, t, normal a, normal t."""
    name: str
    O: np.ndarray
    A: np.ndarray
    T: np.ndarray
    L: np.ndarray
    prof: np.ndarray
    ls: np.ndarray
    dens_a: float
    dens_l: list[tuple[float, float, float]]             # (from l, to l, texels per metre)
    tag: str
    kind: str = "wood"
    wood: dict = field(default_factory=dict)
    flip: float = 0.0                                    # thickness: this strip is the back of a board (a and t of the wood are mirrored)
    deform: Callable | None = None                       # (a, t, l) -> (da, dt, dl), metres in the board's frame
    nails: list = field(default_factory=list)
    nail_r: float = 0.0048
    bevels: list = field(default_factory=list)           # places along the section where a rounded edge lies
    holes: list = field(default_factory=list)            # (a0, a1, l0, l1) cut out, with reveals `hole_depth` deep
    hole_depth: float = 0.0
    planed: bool = True
    cut: bool = False                                    # an end cap: prof is across, ls along the thickness, painted as end grain
    rect: tuple = (0, 0, 0, 0)
    scale: float = 1.0

    def cum(self) -> np.ndarray:
        d = np.hypot(np.diff(self.prof[:, 0]), np.diff(self.prof[:, 1]))
        return np.concatenate([[0.0], np.cumsum(d)])

    def cum_l(self) -> tuple[np.ndarray, np.ndarray]:
        ls = [self.dens_l[0][0]] + [d[1] for d in self.dens_l]
        px = np.concatenate([[0.0], np.cumsum([(b - a) * d for a, b, d in self.dens_l])])
        return np.array(ls), px

    def size(self, k: float) -> tuple[int, int]:
        return max(2, round(self.cum()[-1] * self.dens_a * k)) + 2 * PAD, max(2, round(self.cum_l()[1][-1] * k)) + 2 * PAD


STRIPS: list[Strip] = []


def wood_of(name: str, tone: float = 1.0, knots: list | None = None, length: float = 2.0, width: float = 0.2, sp: float | None = None) -> dict:
    r = np.random.default_rng(seed_of(name))
    if knots is None:
        knots = [(float(r.uniform(-0.4, 0.4) * width), float(r.uniform(0.05, length - 0.05)), float(r.uniform(0.005, 0.012)))
                 for _ in range(int(r.poisson(0.55 * length * width / 0.2)))]
    cracks = []
    if r.random() < 0.5:
        cracks.append((float(r.uniform(-0.3, 0.3) * width), 0.0, float(r.uniform(0.10, 0.32)), float(r.uniform(0.0004, 0.0011))))
    return {"seed": seed_of(name) % 100000, "a0": float(r.uniform(-0.5, 0.5) * max(width, 0.06)), "d": float(r.uniform(0.02, 0.10)),
            "slope": float(r.choice([-1, 1]) * r.uniform(0.010, 0.040)), "sp": sp or float(r.uniform(0.0026, 0.0043)),
            "tone": tone * float(r.uniform(0.86, 1.14)), "knots": knots, "cracks": cracks}


def rounded(w: float, depth: float, bl: float, br: float, mid: int = 0, seg: int = 1) -> tuple[np.ndarray, list[float]]:
    """Section of a board: side, rounded edge, face, rounded edge, side. The normals of the flats meet over the edge."""
    p: list[tuple[float, float, float, float]] = [(-w / 2, -depth, -1, 0)]
    for k in range(seg + 1):
        q = math.pi / 2 * k / seg
        p.append((-w / 2 + bl * (1 - math.cos(q)), -bl * (1 - math.sin(q)), -math.cos(q), math.sin(q)))
    for k in range(1, mid + 1):
        p.append((-w / 2 + bl + (w - bl - br) * k / (mid + 1), 0.0, 0, 1))
    for k in range(seg + 1):
        q = math.pi / 2 * k / seg
        p.append((w / 2 - br * (1 - math.sin(q)), -br * (1 - math.cos(q)), math.sin(q), math.cos(q)))
    p.append((w / 2, -depth, 1, 0))
    prof = np.array(p, float)
    cum = np.concatenate([[0.0], np.cumsum(np.hypot(np.diff(prof[:, 0]), np.diff(prof[:, 1])))])
    ends = [(cum[1] + cum[1 + seg]) / 2, (cum[2 + seg + mid] + cum[2 + 2 * seg + mid]) / 2]
    return prof, ends


def plank(name: str, O, L, T, w: float, length: float, th: float, dens=(500, 200), tag: str = "in", back=None, bevel=0.0022, mid: int = 0,
          seg: int = 1, rings: int = 1, ls=None, ends=(False, False), wood: dict | None = None, deform=None, nails=None, nail_r: float = 0.0048,
          dens_l=None, tone: float = 1.0, kind: str = "wood", planed: bool = True, holes=None, prof=None, depth: float | None = None) -> None:
    """A board. O: middle of its front face at the lower end. L: along the grain, T: out of the front face; its width lies along L x T.
    back: (tag, dens) paints the other side too."""
    L, T = np.asarray(L, float), np.asarray(T, float)
    A = np.cross(L, T)
    O = np.asarray(O, float)
    bl, br = bevel if isinstance(bevel, tuple) else (bevel, bevel)
    d = depth if depth is not None else (th / 2 if back else th)
    sec, ends_s = (rounded(w, d, bl, br, mid, seg) if prof is None else prof)
    ls = np.linspace(0, length, rings + 1) if ls is None else np.asarray(ls, float)
    if dens_l:                                                                   # a ring where the density changes, or the texture slides along the board
        ls = np.unique(np.round(np.concatenate([ls, [q[1] for q in dens_l[:-1]]]), 6))
    wd = wood or wood_of(name, tone, length=length, width=w)
    STRIPS.append(Strip(name, O, A, T, L, sec, ls, dens[0], dens_l or [(0.0, length, dens[1])], tag, kind, wd, deform=deform,
                        nails=nails or [], nail_r=nail_r, bevels=ends_s, planed=planed, holes=holes or [], hole_depth=th))
    if back:
        btag, bd = back
        sec2, e2 = rounded(w, th / 2, br, bl, 0, 1)
        STRIPS.append(Strip(name + "_b", O - T * th, -A, -T, L, sec2, ls, bd[0], [(0.0, length, bd[1])], btag, kind, wd, flip=th, deform=deform,
                            nails=[], bevels=e2, planed=planed))
    for k, on in enumerate(ends):
        if not on:
            continue
        # the cut end: across the board and through its thickness
        nl = L if k else -L
        a_dir = A if k else -A                                                        # keeps a_dir x thickness = outward
        sgn = 1.0 if k else -1.0
        p = np.array([(-w / 2, 0, 0, 1), (w / 2, 0, 0, 1)], float)
        STRIPS.append(Strip(f"{name}_e{k}", O + L * (length * k) - T * th, a_dir, nl, T, p, np.array([0.0, th - min(bl, br) * 0.5]), dens[0], [(0.0, th, dens[0] * 0.7)],
                            tag, kind, dict(wd, end=(sgn, length * k, th)), deform=deform, cut=True, planed=False))


def quad(name: str, O, A, L, w: float, h: float, kind: str = "dark") -> None:
    """A plain sheet, both sides, for what must be tight and is never seen: behind the joints of the boards."""
    A, L = np.asarray(A, float), np.asarray(L, float)
    T = np.cross(A, L)
    p = np.array([(-w / 2, 0, 0, 1), (w / 2, 0, 0, 1)], float)
    for s in (1, -1):
        STRIPS.append(Strip(f"{name}{s}", np.asarray(O, float), A * s, T * s, L, p, np.array([0.0, h]), 4 / w, [(0.0, h, 4 / h)], "dark", kind,
                            {"seed": 1}, planed=False))


# ---------------------------------------------------------------------------------------------------- the pieces

def warp(a, t, l):
    """The board that has thrown itself: its foot has pulled the nails and stands out, twisted, one edge more than the other."""
    k = np.clip((0.95 - l) / 0.95, 0, 1) ** 1.9
    return np.zeros_like(a), k * (0.040 + a * 0.24) - 0.55 * a * a * np.clip(1.3 - l, 0, 1), np.zeros_like(a)


def side_walls() -> None:
    cuts = [0.052, 0.236, 0.428, 0.604, 0.801, 0.990]
    for side, sx in (("l", -1), ("r", 1)):
        T = X * sx
        for i in range(5):
            z0, z1 = cuts[i] + 0.0012, cuts[i + 1] - 0.0012
            r = np.random.default_rng(seed_of(f"side{side}{i}"))
            foot = float(r.uniform(0.004, 0.022))
            bad = side == "l" and i == 3
            nails = [] if side == "r" else [(q * (z1 - z0) * 0.30, y - foot) for q in (-1, 1) for y in (0.42, 1.72)]
            if side == "r":
                nails = [(q * (z1 - z0) * 0.30, y - foot) for q in (-1, 1) for y in (0.40, 1.74)]
            if bad:
                nails = [(q * (z1 - z0) * 0.30, 1.72 - foot) for q in (-1, 1)]
            inner = ("in", (560, 210)) if side == "l" else ("priest", (110, 50))
            kn = [(-0.030, 1.18, 0.0105), (0.052, 0.55, 0.007)] if bad else None
            wd = wood_of(f"side{side}{i}", knots=kn, length=2.18, width=z1 - z0)
            if bad:
                wd["cracks"] = [(-0.045, 0.0, 0.62, 0.0016)]
            plank(f"side{side}{i}", (sx * (IN_X + 0.024 + float(r.uniform(-0.001, 0.001))), foot, (z0 + z1) / 2), Y, T, z1 - z0, 2.198 - foot, 0.024,
                  (420, 165), "out", inner, 0.0026, rings=9 if bad else 1, mid=2 if bad else 0, wood=wd, deform=warp if bad else None, nails=nails,
                  ends=(bad, False))
        mid = sx * (IN_X + 0.0034)                                                # close behind the inner faces: no lamp outside may light the joints
        for k, (z0, z1, y0) in enumerate(((0.03, 0.604, 0.0), (0.604, 0.801, 1.0), (0.801, 1.0, 0.0)) if side == "l" else ((0.03, 1.0, 0.0),)):
            quad(f"core{side}{k}", (mid, y0, (z0 + z1) / 2), Z, Y, z1 - z0, 2.19 - y0)
        plank(f"backpost{side}", (sx * HALF_W, 0.0, 0.0265), Y, T, 0.053, 2.198, 0.036, (330, 130), "post", None, 0.004)
    # ledges that hold the boards of the player's side wall together, seen from inside behind him
    for y in (0.42, 1.72):
        plank(f"ledge{y}", (-IN_X + 0.021, y, IN_Z0), Z, X, 0.072, IN_Z1 - IN_Z0, 0.021, (460, 200), "in", bevel=0.004,
              nails=[(q * 0.012, z) for z, q in ((0.07, 1), (0.30, -1), (0.48, 1), (0.88, -1))])


def back_wall() -> None:
    cuts = [-IN_X, -0.795, -0.598, -0.402, -0.196, -WALL]
    for i in range(5):
        x0, x1 = cuts[i] + 0.0012, cuts[i + 1] - 0.0012
        plank(f"back{i}", ((x0 + x1) / 2, 0.012, IN_Z0 + (0.0012 if i % 2 else 0.0)), Y, Z, x1 - x0, CEIL - 0.012, 0.020, tag="in", bevel=0.0024,
              dens=(760, 0), dens_l=[(0.0, 0.95, 190), (0.95, 1.90, 430), (1.90, CEIL - 0.012, 200)],
              nails=[(q * (x1 - x0) * 0.31, y) for q in (-1, 1) for y in (0.30, 1.86)])
    for i in range(3):
        w = (IN_X - WALL) / 3
        plank(f"pback{i}", (WALL + w * (i + 0.5), 0.0, IN_Z0), Y, Z, w - 0.003, CEIL, 0.02, (120, 60), "priest")
    quad("coreb", (0.0, 0.0, 0.018), X, Y, 1.93, 2.19)
    plank("backplain", (0.0, 0.0, 0.004), Y, -Z, 1.93, 2.33, 0.004, (60, 40), "out", bevel=0.001, depth=0.002)


def middle_wall() -> None:
    """The wall between the halves: what the player looks at."""
    zs = [IN_Z0, 0.158, 0.302, 0.503, 0.698, 0.846, IN_Z1]
    # the knots are placed: one beside the lattice, at the height of the eyes, looks back
    knots = {0: [(0.02, 0.62, 0.008)], 1: [(-0.012, 1.615, 0.0125), (0.03, 0.35, 0.007)], 2: [(0.03, 0.88, 0.008)], 3: [(-0.045, 1.93, 0.0075)],
             4: [(0.026, 1.24, 0.0085)], 5: [(-0.010, 1.83, 0.007), (0.02, 0.5, 0.010)]}
    for i in range(6):
        z0, z1 = zs[i] + 0.0010, zs[i + 1] - 0.0010
        w = z1 - z0
        wd = wood_of(f"mid{i}", knots=knots[i], length=2.07, width=w, tone=1.04)
        wd["cracks"] = {1: [(0.034, 0.0, 0.46, 0.0009)], 4: [(-0.028, 1.52, 2.07, 0.0011)]}.get(i, [])
        pieces = [(0.03, CEIL)] if i not in (2, 3) else [(0.03, OPEN_Y[0] + 0.005), (OPEN_Y[1] - 0.005, CEIL)]
        for k, (y0, y1) in enumerate(pieces):
            here = dict(wd, knots=[(a, l - (y0 - 0.03), r) for a, l, r in wd["knots"]],
                        cracks=[(a, l0 - (y0 - 0.03) if l0 else 0.0, l1 - (y0 - 0.03), q) for a, l0, l1, q in wd["cracks"]], d=wd["d"] + wd["slope"] * (y0 - 0.03))
            dl = [(0.0, min(y1, 1.05) - y0, 260)] if y0 < 1.05 else []
            if y1 > 1.05:
                dl.append((max(y0, 1.05) - y0, y1 - y0, 640))
            face = -WALL - (0.0011 if i % 2 else 0.0)
            nails = [(q * w * 0.31, y - y0) for q in (-1, 1) for y in (0.235, 1.10, 2.045) if y0 < y - 0.02 and y1 > y + 0.02]
            plank(f"mid{i}{'ab'[k]}", (face, y0, (z0 + z1) / 2), Y, -X, w, y1 - y0, WALL * 2, (1240, 0), "part", ("priest", (110, 50)), 0.0026,
                  dens_l=dl, wood=here, nails=nails, nail_r=0.0042)
    # the frame round the lattice
    fw = 0.046
    z0, z1, y0, y1 = OPEN_Z[0], OPEN_Z[1], OPEN_Y[0], OPEN_Y[1]
    face = -0.036
    dens = (1400, 700)
    plank("frame_l", (face, y0 - fw + 0.001, z0 - fw / 2), Y, -X, fw, y1 - y0 + 2 * fw, 0.052, dens, "frame", None, (0.0035, 0.0070), seg=2, nails=[(0, 0.022), (0, y1 - y0 + fw * 1.5)], nail_r=0.0030, tone=0.86)
    plank("frame_r", (face, y0 - fw + 0.001, z1 + fw / 2), Y, -X, fw, y1 - y0 + 2 * fw, 0.052, dens, "frame", None, (0.0070, 0.0035), seg=2, nails=[(0, 0.022), (0, y1 - y0 + fw * 1.5)], nail_r=0.0030, tone=0.86)
    # Z runs along; the width axis is Z x -X = -Y, so the first edge is the upper one
    plank("frame_t", (face + 0.0015, y1 + fw / 2, z0 - 0.002), Z, -X, fw, z1 - z0 + 0.004, 0.050, dens, "frame", None, (0.0035, 0.0070), seg=2, tone=0.86)
    plank("frame_b", (face + 0.0015, y0 - fw / 2 + 0.0005, z0 - 0.002), Z, -X, fw, z1 - z0 + 0.004, 0.050, dens, "frame", None, (0.0070, 0.0035), seg=2, tone=0.86)
    lattice()
    # the sill: hands and elbows have rounded its nose
    top = y0 - fw + 0.0012

    def rest(a, t, l):
        q = np.clip((a - 0.004) / 0.055, 0, 1) ** 2 * (1 + t / 0.030)
        d = 0.0062 * np.exp(-((l - 0.175) / 0.070) ** 2) + 0.0050 * np.exp(-((l - 0.36) / 0.065) ** 2)
        return -q * d * 0.6, -q * d, np.zeros_like(a)
    plank("sill", (-WALL - 0.060, top, 0.24), Z, Y, 0.120, 0.52, 0.030, (1250, 700), "sill", None, (0.001, 0.0095), mid=3, seg=3, rings=14, deform=rest,
          ends=(True, True), tone=1.05, wood=wood_of("sill", knots=[(-0.02, 0.44, 0.006)], length=0.52, width=0.12, sp=0.0042))
    plank("sill_u", (-WALL - 0.060, top - 0.030, 0.76), -Z, -Y, 0.118, 0.52, 0.002, (300, 150), "in", bevel=0.0005)
    for z in (0.300, 0.700):
        h, deep = 0.150, 0.092

        def curve(a, t, l, h=h, deep=deep):
            f = 0.016 + (deep - 0.016) * (0.5 - 0.5 * np.cos(np.clip(l / h * 1.25 - 0.18, 0, 1) * math.pi)) ** 0.9
            return np.zeros_like(a), (f - deep) * (1 + t / deep), np.zeros_like(a)
        plank(f"bracket{z}", (-WALL - deep, top - 0.030 - h, z), Y, -X, 0.030, h, deep, (700, 420), "bracket", None, 0.003, rings=8, deform=curve, ends=(True, False))
    # the kneeling board, hollowed by knees that did not want to be there
    kw = 0.270

    def hollow(a, t, l):
        d = 0.013 * np.exp(-((l - 0.371) / 0.095) ** 2) + 0.0135 * np.exp(-((l - 0.571) / 0.090) ** 2) + 0.003 * np.exp(-((l - 0.47) / 0.20) ** 2)
        d = d * np.exp(-((a - 0.014) / 0.085) ** 2)
        return np.zeros_like(a), -d * (1 + t / 0.036), np.zeros_like(a)
    plank("kneel", (-WALL - kw / 2, 0.172, IN_Z0), Z, Y, kw, IN_Z1 - IN_Z0, 0.036, (640, 330), "kneel", None, (0.001, 0.009), mid=6, seg=2, rings=22, deform=hollow, ends=(False, True),
          nails=[(q, l) for l in (0.05, 0.905) for q in (-0.07, 0.075)], wood=wood_of("kneel", knots=[(0.07, 0.80, 0.011)], length=0.95, width=kw, sp=0.0052))
    plank("kneel_f", (-WALL - kw + 0.018, 0.083, IN_Z0), Z, -X, 0.106, IN_Z1 - IN_Z0, 0.02, (420, 170), "in", bevel=0.002)

    plank("kneel_e", (-WALL - kw + 0.018, 0.083, IN_Z1 - 0.004), X, Z, 0.106, kw - 0.018, 0.012, (420, 170), "in", bevel=0.002)

def lattice() -> None:
    """Two layers of thin laths, crossed on the slant and pinned where they meet; one lath is broken."""
    z0, z1, y0, y1 = OPEN_Z[0] - 0.004, OPEN_Z[1] + 0.004, OPEN_Y[0] - 0.004, OPEN_Y[1] + 0.004
    pitch, wl, th = 0.0395, 0.0142, 0.0058
    r = np.random.default_rng(1563)
    lines: list[list[tuple[float, float]]] = [[], []]                # per layer: offset c, angle
    for layer, s in ((0, 1.0), (1, -1.0)):
        step = pitch * math.sqrt(2)
        mid = (y0 + y1) / 2 - s * (z0 + z1) / 2
        for k in range(-7, 8):
            lines[layer].append((mid + (k + 0.5 * layer) * step + float(r.uniform(-0.0013, 0.0013)), s * (math.pi / 4 + float(r.uniform(-0.011, 0.011)))))
    ends = []
    for layer in (0, 1):
        for c, ang in lines[layer]:
            m = math.tan(ang)
            pts = []
            for z in (z0, z1):
                if y0 <= m * z + c <= y1:
                    pts.append((z, m * z + c))
            for y in (y0, y1):
                if z0 < (y - c) / m < z1:
                    pts.append(((y - c) / m, y))
            pts = sorted(set((round(p[0], 6), round(p[1], 6)) for p in pts))
            if len(pts) >= 2 and math.dist(pts[0], pts[-1]) > 0.030:
                ends.append((layer, pts[0], pts[-1]))
    fronts = [e for e in ends if e[0] == 0]
    backs = [e for e in ends if e[0] == 1]

    def crossing(p, q, u, v):
        d1, d2 = (q[0] - p[0], q[1] - p[1]), (v[0] - u[0], v[1] - u[1])
        det = d1[0] * d2[1] - d1[1] * d2[0]
        k = ((u[0] - p[0]) * d2[1] - (u[1] - p[1]) * d2[0]) / det
        n = ((u[0] - p[0]) * d1[1] - (u[1] - p[1]) * d1[0]) / det
        return k if 0.01 < k < 0.99 and 0.01 < n < 0.99 else None

    broken = max(range(len(fronts)), key=lambda i: -abs(i - 0.62 * len(fronts)))
    for layer, group in ((0, fronts), (1, backs)):
        for i, (_, p, q) in enumerate(group):
            ln = math.dist(p, q)
            d = np.array([0.0, (q[1] - p[1]) / ln, (q[0] - p[0]) / ln])
            face = -0.0140 + layer * th + float(r.uniform(-0.0004, 0.0004))
            nails = [(0.0, crossing(p, q, u, v) * ln) for _, u, v in backs if crossing(p, q, u, v) is not None] if layer == 0 else []
            parts = [(0.0, ln)]
            if layer == 0 and i == broken:
                parts = [(0.0, ln * 0.40), (ln * 0.40 + 0.052, ln)]
            for k, (a, b) in enumerate(parts):
                name = f"lath{layer}_{i}_{k}"
                tip = None
                if len(parts) > 1:
                    lb = b - a

                    def tip(a_, t_, l_, k=k, lb=lb):
                        e = (l_ - (lb - 0.016)) / 0.016 if k == 0 else (0.016 - l_) / 0.016        # torn off on the slant, bent outwards
                        e = np.clip(e, 0, 1)
                        return -(a_ - 0.003) * e * 0.75, e * e * 0.0035, (a_ / 0.014) * e * 0.010
                ls = None if len(parts) == 1 else ([0, lb - 0.016, lb - 0.008, lb] if k == 0 else [0, 0.008, 0.016, lb])
                plank(name, (face, p[1] + d[1] * a, p[0] + d[2] * a), d, -X, wl * float(r.uniform(0.94, 1.05)), b - a, th, (1500, 620), "lath", None, 0.0014,
                      nails=[(n, l - a) for n, l in nails if a + 0.02 < l < b - 0.02], nail_r=0.0017, ls=ls, deform=tip, planed=False, tone=0.92,
                      wood=wood_of(name, knots=[], length=ln, width=wl, sp=0.0026), ends=(len(parts) > 1 and k == 1, len(parts) > 1 and k == 0))


def floors() -> None:
    cuts = [IN_Z0, 0.225, 0.42, 0.61, 0.80, 1.0]
    for i in range(5):
        z0, z1 = cuts[i] + 0.0015, cuts[i + 1] - 0.0015
        plank(f"floor{i}", (-IN_X, 0.030, (z0 + z1) / 2), X, Y, z1 - z0, IN_X - WALL, 0.02, (430, 190), "floor", bevel=0.003, nails=[(q * 0.05, l) for q in (-1, 1) for l in (0.04, 0.60)])
        plank(f"ceil{i}", (-IN_X, CEIL, (z0 + z1) / 2), X, -Y, z1 - z0, IN_X - WALL, 0.02, (360, 160), "ceil", bevel=0.003)
    quad("corefloor", (-0.49, 0.012, 0.03), X, Z, 0.95, 0.97)
    quad("coreceil", (0.0, CEIL + 0.012, 0.03), X, Z, 1.93, 0.98)
    plank("pfloor", (WALL, 0.030, 0.51), X, Y, 0.955, IN_X - WALL, 0.02, (90, 50), "priest")
    plank("pceil", (WALL, CEIL, 0.51), X, -Y, 0.955, IN_X - WALL, 0.02, (90, 50), "priest")
    plank("lid", (-HALF_W, TOP - 0.001, 0.525), X, Y, 1.05, 2 * HALF_W, 0.02, (90, 60), "lid", bevel=0.001)


def front() -> None:
    for name, x, w in (("post_l", -0.9625, 0.075), ("post_m", 0.0, 0.080), ("post_r", 0.9625, 0.075)):
        plank(name, (x, 0.0, FRONT), Y, Z, w, 2.198, 0.060, tag="post", back=("in" if x < 0.5 else "priest", (300, 130) if x < 0.5 else (90, 40)), bevel=0.0055, seg=2,
              dens=(820, 0), dens_l=[(0.0, 0.80, 210), (0.80, 1.65, 420), (1.65, 2.198, 260)], nails=[(0.004, 0.035), (-0.006, 1.965)] if x else [(0.0, 1.965)], nail_r=0.0055)
    for side, x0, x1 in (("a", -0.925, -0.040), ("b", 0.040, 0.925)):
        ln = x1 - x0

        def tread(a, t, l, ln=ln):                                             # worn down where one steps in
            d = 0.012 * np.exp(-((l - ln * 0.52) / 0.20) ** 2) * (1 + t / 0.070) * np.clip(0.5 + a / 0.05, 0, 1)
            return np.zeros_like(a), -d, np.zeros_like(a)
        plank(f"threshold{side}", (x0, 0.070, 1.019), X, Y, 0.066, ln, 0.070, (620, 230), "threshold", None, (0.003, 0.007), seg=2, mid=1, rings=10 if side == "a" else 1,
              deform=tread if side == "a" else None)
        plank(f"head{side}", (x0, 1.9675, FRONT - 0.003), X, Z, 0.078, ln, 0.052, (640, 240), "head", ("in", (300, 130)) if side == "a" else None, 0.0040)
    ln = 0.885
    plank("frieze_a", (-0.925, 2.1005, 1.037), X, Z, 0.190, ln, 0.026, (520, 210), "frieze", ("in", (260, 120)), 0.002)
    # over the priest's door the same board with a small cross cut through it
    cx, cy = CROSS[0] - 0.040, 2.1005 - CROSS[1]                                # along the board, across it (its width axis runs down)
    v, arm, bar, up = 0.0115, 0.043, 0.0115, 0.022
    acs = [-0.063 + cy, -up - bar + cy, -up + bar + cy, 0.063 + cy]
    lcs = [cx - arm, cx - v, cx + v, cx + arm]
    prof, e = rounded(0.190, 0.026, 0.002, 0.002)
    extra = [(q, 0.0, 0.0, 1.0) for q in acs]
    prof = np.array(sorted([tuple(p) for p in prof[1:-1]] + extra, key=lambda p: p[0]))
    prof = np.vstack([[-0.095, -0.026, -1, 0], prof, [0.095, -0.026, 1, 0]])
    holes = [(acs[0], acs[1], lcs[1], lcs[2]), (acs[1], acs[2], lcs[0], lcs[1]), (acs[1], acs[2], lcs[1], lcs[2]), (acs[1], acs[2], lcs[2], lcs[3]), (acs[2], acs[3], lcs[1], lcs[2])]
    plank("frieze_b", (0.040, 2.1005, 1.037), X, Z, 0.190, ln, 0.026, (900, 420), "frieze", None, 0.002, prof=(prof, e), ls=[0, *lcs, ln], holes=holes,
          wood=wood_of("frieze_b", knots=[(0.03, 0.14, 0.007)], length=ln, width=0.19))
    prof_b = np.array([(-p[0], 0.0, 0.0, 1.0) for p in prof[::-1]][1:-1])
    plank("frieze_bi", (0.040, 2.1005, 1.011), X, -Z, 0.190, ln, 0.002, (90, 50), "priest", prof=(prof_b, []), ls=[0, *lcs, ln], holes=[(-b, -a, c, d) for a, b, c, d in holes])
    STRIPS[-1].hole_depth = 0.0
    cornice()
    door()
    # rod of the curtain, a plain peeled stick
    n = 7
    pr = np.array([(0.0125 * math.sin(-q * math.tau / n), 0.0125 * (math.cos(q * math.tau / n) - 1), math.sin(-q * math.tau / n), math.cos(q * math.tau / n)) for q in range(n, -1, -1)])
    plank("rod", (-IN_X, ROD[0] + 0.0125, ROD[1]), X, Y, 0.026, IN_X - WALL, 0.02, (420, 160), "head", prof=(pr, []), planed=False)


def cornice() -> None:
    """Plain: a fascia, one hollow, a fillet. Runs round three sides with mitred corners."""
    pts = [(TOP, -0.02), (TOP, 0.056), (TOP - 0.032, 0.056), (TOP - 0.036, 0.050), (TOP - 0.052, 0.0485), (TOP - 0.074, 0.039), (TOP - 0.092, 0.024),
           (TOP - 0.100, 0.013), (TOP - 0.124, 0.013), (TOP - 0.130, 0.006), (TOP - 0.156, 0.004), (TOP - 0.156, -0.014)]
    smooth = {4, 5, 6}                                                          # the hollow is shaded round
    mid = TOP - 0.078
    rows: list[tuple[float, float, float, float]] = []
    seg_n = []
    for (ya, oa), (yb, ob) in zip(pts, pts[1:]):
        da, dt = ya - yb, ob - oa                                              # the width axis runs down
        ln = math.hypot(da, dt)
        seg_n.append((-dt / ln, da / ln))
    for i in range(len(pts) - 1):
        for j in (i, i + 1):
            n = np.array(seg_n[i])
            other = i - 1 if j == i else i + 1
            if 0 <= other < len(seg_n) and i in smooth | {3, 7} and other in smooth | {3, 7} and (i in smooth or other in smooth):
                n = n + np.array(seg_n[other])
                n = n / np.linalg.norm(n)
            rows.append((mid - pts[j][0], pts[j][1], float(n[0]), float(n[1])))
    prof = np.array(rows)
    cum = np.concatenate([[0.0], np.cumsum(np.hypot(np.diff(prof[:, 0]), np.diff(prof[:, 1])))])
    edges = [cum[2], cum[4], cum[14], cum[18]]
    for name, O, L, T, ln, both in (("corn_f", (-HALF_W, mid, FRONT), X, Z, 2 * HALF_W, True), ("corn_l", (-HALF_W, mid, 0.0), Z, -X, FRONT, False),
                                    ("corn_r", (HALF_W, mid, FRONT), -Z, X, FRONT, False)):
        def mitre(a, t, l, ln=ln, name=name, both=both):
            at0, at1 = both or name == "corn_r", both or name == "corn_l"
            return np.zeros_like(a), np.zeros_like(a), (np.where(l > ln / 2, t, 0.0) if at1 else 0.0) + (np.where(l <= ln / 2, -t, 0.0) if at0 else 0.0)
        plank(name, O, L, T, 0.156, ln, 0.02, (480, 150), "cornice", prof=(prof, edges), deform=mitre, wood=wood_of(name, length=ln, width=0.156, knots=[]))


def door() -> None:
    x0, x1 = DOOR_X
    y0, y1 = 0.076, 1.925
    zf, th, sw = 1.038, 0.034, 0.094
    ix0, ix1 = x0 + sw, x1 - sw
    for n, xc in (("dstile_l", x0 + sw / 2), ("dstile_r", x1 - sw / 2)):
        plank(n, (xc, y0, zf), Y, Z, sw, y1 - y0, th, (760, 0), "door", None, 0.0038, dens_l=[(0.0, 0.8, 220), (0.8, 1.849, 360)])
    for n, yc, h in (("drail_b", 0.158, 0.164), ("drail_m", 1.020, 0.112), ("drail_t", 1.873, 0.104)):
        plank(n, (ix0 - 0.001, yc, zf - 0.0012), X, Z, h, ix1 - ix0 + 0.002, th, (640, 260), "door", None, 0.0038, nails=[(0.0, 0.018)] if n == "drail_m" else [])
    pz = 1.022
    third = (ix1 - ix0) / 3
    for i in range(3):
        plank(f"dlow{i}", (ix0 + third * (i + 0.5), 0.236, pz + 0.001 * (i % 2)), Y, Z, third - 0.0024, 0.732, 0.016, (520, 210), "door", None, 0.0030)
    g0, g1, gy0, gy1 = 0.385, 0.580, 1.425, 1.655                                 # the small grille
    wd = wood_of("dupper", length=0.75, width=g1 - g0)
    plank("dup_l", ((ix0 + g0) / 2, 1.074, pz), Y, Z, g0 - ix0 - 0.0024, 0.750, 0.016, (520, 240), "door", None, 0.0030)
    plank("dup_r", ((g1 + ix1) / 2, 1.074, pz), Y, Z, ix1 - g1 - 0.0024, 0.750, 0.016, (520, 240), "door", None, 0.0030)
    plank("dup_u", ((g0 + g1) / 2, gy1, pz + 0.001), Y, Z, g1 - g0 - 0.0024, 1.823 - gy1, 0.016, (520, 240), "door", None, 0.0030, wood=wd)
    plank("dup_d", ((g0 + g1) / 2, 1.074, pz + 0.001), Y, Z, g1 - g0 - 0.0024, gy0 - 1.074, 0.016, (520, 240), "door", None, 0.0030, wood=dict(wd, d=wd["d"] + 0.02))
    fw = 0.026
    for n, O, L, w, ln in (("gf_l", (g0 + 0.004, gy0 - 0.018, pz + 0.013), Y, fw, gy1 - gy0 + 0.036), ("gf_r", (g1 - 0.004, gy0 - 0.018, pz + 0.013), Y, fw, gy1 - gy0 + 0.036),
                           ("gf_t", (g0 + 0.010, gy1 + 0.005, pz + 0.012), X, fw, g1 - g0 - 0.020), ("gf_b", (g0 + 0.010, gy0 - 0.005, pz + 0.012), X, fw, g1 - g0 - 0.020)):
        plank(n, O, L, Z, w, ln, 0.034, (760, 330), "door", None, 0.0035, tone=0.88)
    for i in range(4):
        x = g0 + (g1 - g0) * (i + 1) / 5
        r = 0.0062
        c = [(-r, -r), (0.0, 0.0), (r, -r)]                                    # a square bar set on its edge: only the two front faces show
        pr = np.array([(c[0][0], c[0][1], -0.7071, 0.7071), (0, 0, -0.7071, 0.7071), (0, 0, 0.7071, 0.7071), (c[2][0], c[2][1], 0.7071, 0.7071)])
        plank(f"bar{i}", (x, gy0 - 0.004, pz + 0.004), Y, Z, r * 2, gy1 - gy0 + 0.008, 0.01, (500, 200), "iron", prof=(pr, []), kind="iron", planed=False)
    plank("bar_h", (g0, (gy0 + gy1) / 2, pz - 0.001), X, Z, 0.012, g1 - g0, 0.004, (420, 160), "iron", bevel=0.001, kind="iron", planed=False)
    # a latch plate with a ring, two strap ends of the hinges
    plank("plate", (x0 + 0.040, 0.955, zf + 0.0025), Y, Z, 0.036, 0.120, 0.003, (520, 300), "iron", bevel=0.0010, kind="iron", planed=False)
    m, tube, big = 14, 0.0032, 0.021
    ring = np.array([(tube * math.cos(q), tube * math.sin(q), math.cos(q), math.sin(q)) for q in np.linspace(math.pi, 0, 4)])
    ln = math.tau * big

    def bend(a, t, l):
        q = l / big
        rr = big + a
        return rr * np.sin(q) - a, np.zeros_like(a), -rr * np.cos(q) - l + big
    plank("ring", (x0 + 0.040, 1.018 - 2 * big, zf + 0.008), Y, Z, 2 * tube, ln, 0.004, (380, 190), "iron", prof=(ring, []), ls=np.linspace(0, ln, m + 1), deform=bend, kind="iron", planed=False)
    for i, y in enumerate((0.300, 1.700)):
        plank(f"hinge{i}", (x1 + 0.002, y, zf + 0.007), Y, Z, 0.017, 0.092, 0.012, (420, 200), "iron", bevel=0.005, kind="iron", planed=False)
        plank(f"strap{i}", (x1 - 0.004, y + 0.046, zf + 0.0030), -X, Z, 0.030, 0.150, 0.0035, (420, 200), "iron", bevel=0.001, kind="iron", planed=False,
              deform=lambda a, t, l: (-a * 0.45 * np.clip((l - 0.05) / 0.10, 0, 1), np.zeros_like(a), np.zeros_like(a)))
    # the door's inside, plain and tight
    zi = zf - th
    for n, a0, a1, b0, b1 in (("di_a", 0.04, 0.925, 0.0, gy0), ("di_b", 0.04, 0.925, gy1, 2.10), ("di_c", 0.04, g0, gy0, gy1), ("di_d", g1, 0.925, gy0, gy1)):
        plank(n, ((a0 + a1) / 2, b0, zi), Y, -Z, a1 - a0, b1 - b0, 0.002, (80, 40), "priest", bevel=0.0005)


def priest_side() -> None:
    # a high seat along the outer wall: he sits above the one who kneels, his ear at the lattice
    plank("seat", (0.760, 0.740, IN_Z0), Z, Y, 0.40, IN_Z1 - IN_Z0, 0.034, (160, 80), "priest", bevel=(0.008, 0.001))
    plank("seat_f", (0.580, 0.365, IN_Z0), Z, -X, 0.68, IN_Z1 - IN_Z0, 0.02, (90, 50), "priest")
    plank("seat_back", (0.915, 1.262, IN_Z0), Z, -X, 0.150, IN_Z1 - IN_Z0, 0.034, (420, 200), "bench", bevel=(0.010, 0.006), seg=2)
    for z in (0.281, 0.719):
        plank(f"groove{z}", (WALL, 0.93, z), Y, X, 0.030, 0.94, 0.0, (140, 60), "priest", prof=(np.array([(-0.015, 0, -1, 0), (-0.015, 0.024, 0, 1), (0.015, 0.024, 0, 1), (0.015, 0, 1, 0)]), []))
    # the burnt-down tallow candle on the sill
    n, rows = 16, [(0.024, 0.0), (0.021, 0.0035), (0.0125, 0.0055), (0.0110, 0.0150), (0.0070, 0.0165), (0.0, 0.0125)]
    base = np.array([-WALL - 0.069, OPEN_Y[0] - 0.0448, 0.285])
    pr = [(0.0, 0.0, 0.0, 0.0)]
    del pr
    cum = np.concatenate([[0.0], np.cumsum([math.dist(rows[i], rows[i + 1]) for i in range(len(rows) - 1)])])

    def turn(a, t, l):                                                            # bends a flat strip into a small lathe body with uneven runs
        q = l / 0.020 + 0.0
        s = np.interp(a, cum - cum[-1] / 2, [p[0] for p in rows])
        y = np.interp(a, cum - cum[-1] / 2, [p[1] for p in rows])
        s = s * (1 + 0.30 * np.sin(q * 2 + 0.7) * np.clip(s / 0.024, 0, 1) ** 2 + 0.10 * np.sin(q * 5))
        return s * np.sin(q) - a, y - t, -s * np.cos(q) - l
    pr = np.array([(c - cum[-1] / 2, 0.0, 0.0, 1.0) for c in cum])
    plank("wax", base, Z, Y, cum[-1], 0.020 * math.tau, 0.002, (900, 500), "wax", prof=(pr[::-1] * np.array([1, 1, 1, 1]), []), ls=np.linspace(0, 0.020 * math.tau, n + 1),
          deform=turn, kind="wax", planed=False)


def shutter() -> list[Strip]:
    keep = STRIPS[:]
    STRIPS.clear()
    plank("shutter", (WALL + 0.004, 0.0, 0.5), Y, -X, 0.402, 0.436, 0.012, (900, 430), "shutter", ("priest", (90, 40)), 0.002,
          wood=wood_of("shutter", knots=[(0.07, 0.30, 0.009)], length=0.44, width=0.40, sp=0.0050), ends=(False, True))
    out = STRIPS[:]
    STRIPS.clear()
    STRIPS.extend(keep)
    return out


# ------------------------------------------------------------------------------------------------- strips to meshes

def place(s: Strip, a: np.ndarray, t: np.ndarray, l: np.ndarray) -> np.ndarray:
    """World position of points of a strip, bent by its deform (which speaks the front frame of the board)."""
    if s.cut:
        return cut_place(s, a, t, l)
    if s.deform is not None:
        fa, ft = (-a, -s.flip - t) if s.flip else (a, t)
        da, dt, dl = s.deform(fa, ft, l)
        if s.flip:
            da, dt = -da, -dt
        a, t, l = a + da, t + dt, l + dl
    return s.O + a[..., None] * s.A + t[..., None] * s.T + l[..., None] * s.L


def cut_place(s: Strip, a, t, l):
    sgn, at, th = s.wood["end"]
    # back to the board: its own width axis, thickness from the front face, its length
    fa, ft, fl = a * sgn, l - th, np.full_like(a, at)
    A, T, L = s.A * sgn, s.L, s.T * sgn
    O = s.O - L * at + T * th
    if s.deform is not None:
        da, dt, dl = s.deform(fa, ft, fl)
        fa, ft, fl = fa + da, ft + dt, fl + dl
    return O + fa[..., None] * A + ft[..., None] * T + fl[..., None] * L


def to_uv(s: Strip, sa: np.ndarray, l: np.ndarray) -> tuple[np.ndarray, np.ndarray]:
    x, y, w, h = s.rect
    ls, px = s.cum_l()
    u = x + PAD + sa / s.cum()[-1] * (w - 2 * PAD)
    v = y + PAD + (1 - np.interp(l, ls, px) / px[-1]) * (h - 2 * PAD)                # rows run down the image
    return u / RES, 1 - v / RES


def mesh_strip(s: Strip) -> tuple[np.ndarray, np.ndarray, np.ndarray, list]:
    prof, ls = s.prof, s.ls
    a, l = np.meshgrid(prof[:, 0], ls, indexing="ij")
    t = np.meshgrid(prof[:, 1], ls, indexing="ij")[0]
    P = place(s, a, t, l)
    na, nt = np.meshgrid(prof[:, 2], ls, indexing="ij")[0], np.meshgrid(prof[:, 3], ls, indexing="ij")[0]
    N = na[..., None] * s.A + nt[..., None] * s.T
    if s.deform is not None:
        e = 2e-4
        J = np.stack([(place(s, a + e, t, l) - place(s, a - e, t, l)) / (2 * e), (place(s, a, t + e, l) - place(s, a, t - e, l)) / (2 * e) if not s.cut else np.broadcast_to(s.T, P.shape),
                      (place(s, a, t, l + e) - place(s, a, t, l - e)) / (2 * e)], -1)
        if s.kind == "wax" or s.name == "ring":                                   # surfaces of their own: the normal is the cross of the tangents
            N = np.cross(J[..., 0] * na[..., None] * 0 + J[..., 0], J[..., 2]) if s.kind == "wax" else np.einsum("...ij,...j->...i", J, np.stack([na, nt, na * 0], -1))
        else:
            det = np.linalg.det(J)
            good = np.abs(det) > 0.05
            JI = np.linalg.inv(np.where(good[..., None, None], J, np.broadcast_to(np.stack([s.A, s.T, s.L], -1), J.shape)))
            local = np.stack([na, nt, na * 0], -1)
            N = np.einsum("...ji,...j->...i", JI, local)
    N = N / np.maximum(np.linalg.norm(N, axis=-1, keepdims=True), 1e-9)
    if s.kind == "wax":
        out = P - (s.O + np.array([0, 0.004, 0]))
        N = np.where((np.sum(N * out, -1) < 0)[..., None], -N, N)
    cum = s.cum()
    U = np.stack(to_uv(s, np.meshgrid(cum, ls, indexing="ij")[0], l), -1)
    n, m = a.shape
    V, NN, UU = list(P.reshape(-1, 3)), list(N.reshape(-1, 3)), list(U.reshape(-1, 2))
    faces = []
    gone = set()
    for i in range(n - 1):
        if cum[i + 1] - cum[i] < 1e-7:
            continue
        for j in range(m - 1):
            ca, cl = (prof[i, 0] + prof[i + 1, 0]) / 2, (ls[j] + ls[j + 1]) / 2
            if any(h[0] < ca < h[1] and h[2] < cl < h[3] for h in s.holes):
                gone.add((i, j))
                continue
            f = [i * m + j, (i + 1) * m + j, (i + 1) * m + j + 1, i * m + j + 1]
            faces.append(f)
    if s.holes and s.hole_depth:                                                 # reveals, textured from the area cut out
        for i, j in gone:
            for di, dj, k0, k1 in ((-1, 0, 0, 3), (1, 0, 2, 1), (0, -1, 1, 0), (0, 1, 3, 2)):
                if (i + di, j + dj) in gone:
                    continue
                q = [i * m + j, (i + 1) * m + j, (i + 1) * m + j + 1, i * m + j + 1]
                va, vb = q[k0], q[k1]
                inward = -di * s.A - dj * s.L
                off = 0.0085
                base = len(V)
                for idx, deep in ((va, 0), (vb, 0), (vb, 1), (va, 1)):
                    V.append(P.reshape(-1, 3)[idx] - s.T * s.hole_depth * deep)
                    NN.append(inward)
                    ai, lj = a.reshape(-1)[idx], l.reshape(-1)[idx]
                    du, dv = to_uv(s, np.array([np.interp(ai, prof[:, 0], cum) - di * off * deep]), np.array([lj - dj * off * deep]))
                    UU.append(np.array([du[0], dv[0]]))
                faces.append([base, base + 1, base + 2, base + 3])
    V, NN, UU = np.array(V), np.array(NN), np.array(UU)
    # every face looks where its normals look
    for f in faces:
        g = np.cross(V[f[1]] - V[f[0]], V[f[2]] - V[f[0]]) + np.cross(V[f[2]] - V[f[0]], V[f[3]] - V[f[0]])
        if np.dot(g, NN[f].sum(0)) < 0:
            f.reverse()
    return V, NN, UU, faces


def pack(strips: list[Strip]) -> float:
    """Skyline packing; every density is scaled by the largest common factor that fits."""
    def attempt(k: float) -> bool:
        order = sorted(strips, key=lambda s: (-s.size(k)[1], -s.size(k)[0], s.name))
        sky = [(0, 0, RES)]                                                      # x, y, width
        for s in order:
            w, h = s.size(k)
            best = None
            for i in range(len(sky)):
                x = sky[i][0]
                if x + w > RES:
                    break
                y, j, left = 0, i, w
                while left > 0:
                    y = max(y, sky[j][1])
                    left -= sky[j][2]
                    j += 1
                if y + h <= RES and (best is None or (y + h, x) < (best[1] + h, best[0])):
                    best = (x, y)
            if best is None:
                return False
            x, y = best
            s.rect = (x, y, w, h)
            new = []
            for sx, sy, sw in sky:
                if sx + sw <= x or sx >= x + w:
                    new.append((sx, sy, sw))
                    continue
                if sx < x:
                    new.append((sx, sy, x - sx))
                if sx + sw > x + w:
                    new.append((x + w, sy, sx + sw - x - w))
            new.append((x, y + h, w))
            sky = sorted(new)
        return True
    lo, hi = 0.2, 2.0
    for _ in range(18):
        mid = (lo + hi) / 2
        lo, hi = (mid, hi) if attempt(mid) else (lo, mid)
    attempt(lo)
    for s in strips:
        s.scale = lo
    return lo


def join(strips: list[Strip]) -> tuple[np.ndarray, np.ndarray, np.ndarray, list]:
    V, N, U, Fs, off = [], [], [], [], 0
    for s in strips:
        v, n, u, f = mesh_strip(s)
        V.append(v)
        N.append(n)
        U.append(u)
        Fs += [[i + off for i in q] for q in f]
        off += len(v)
    return np.concatenate(V), np.concatenate(N), np.concatenate(U), Fs


def to_blender(P: np.ndarray) -> np.ndarray:
    return np.stack([P[..., 0], -P[..., 2], P[..., 1]], -1)


def make_object(name: str, V, N, U, faces, mat: bpy.types.Material) -> bpy.types.Object:
    me = bpy.data.meshes.new(name)
    me.from_pydata(to_blender(V).tolist(), [], faces)
    uv = me.uv_layers.new(name="UVMap")
    idx = np.empty(len(me.loops), dtype=np.int32)
    me.loops.foreach_get("vertex_index", idx)
    uv.data.foreach_set("uv", U[idx].astype(np.float32).reshape(-1))
    me.polygons.foreach_set("use_smooth", np.ones(len(me.polygons), dtype=bool))
    me.normals_split_custom_set_from_vertices(to_blender(N).tolist())
    me.materials.append(mat)
    me.update()
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    return ob


# ------------------------------------------------------------------------------------------------------- curtains

def simulate(state: str) -> tuple[np.ndarray, np.ndarray]:
    """Heavy wool hung from the rod by cloth loops, gathered and let fall until it hangs still. Returns the grid of points (Godot axes)."""
    nu, nv = 90, 64
    r = np.random.default_rng(66 if state == "open" else 7)
    shut = state == "shut"
    x_fixed, x_lead = -0.948, (-0.088 if shut else -0.655)                      # it is drawn towards the outer post
    folds = 6
    # uneven folds: a path in the plan whose length is the cloth's width
    s = np.linspace(0, 1, nu)
    knots = np.concatenate([[0], np.cumsum(r.uniform(0.6, 1.5, folds))])
    ph = np.interp(s, np.linspace(0, 1, folds + 1), knots / knots[-1] * folds)
    depth = np.interp(s, np.linspace(0, 1, folds + 1), r.uniform(0.70, 1.25, folds + 1))

    def path(amp: float) -> np.ndarray:
        x = x_lead + (x_fixed - x_lead) * s
        z = amp * depth * np.sin(ph * math.tau)
        if not shut:
            x = x + 0.012 * np.sin(ph * math.tau * 2 + 0.6)
        return np.stack([x, z], -1)
    lo, hi = 0.0, 0.2
    for _ in range(40):
        mid = (lo + hi) / 2
        ln = np.sum(np.linalg.norm(np.diff(path(mid), axis=0), axis=1))
        lo, hi = (mid, hi) if ln < CLOTH_W else (lo, mid)
    p = path(lo)
    y = np.linspace(0, CLOTH_H, nv)
    top = ROD[0] - 0.022
    G = np.zeros((nu, nv, 3))
    G[..., 1] = top - CLOTH_H + y[None, :]
    for j in range(nv):                                                         # the folds wander and open towards the hem, no two alike
        k = 1 - y[j] / CLOTH_H
        drift = (1.0 if shut else 0.0) * 0.42 * k * np.sin(s * folds * 2.1 + 2.6 * k + (0.4 if shut else 1.9)) + (0.25 if shut else 0.05) * k * k * np.sin(s * 11.0 + 5.0)
        q = lo * depth * np.sin((ph + drift * 0.5) * math.tau) * (1 - 0.16 * k * np.sin(s * 7.0 + 1.0))
        G[:, j, 0] = p[:, 0] + (0.006 * k * np.sin(s * 9.0) if shut else 0.0)
        if not shut:                                                            # gathered: the bundle narrows where it was last taken hold of, and opens below
            G[:, j, 0] = x_fixed + (p[:, 0] - x_fixed) * (1 - 0.10 * math.sin(min(k * 1.7, 1.0) * math.pi) + 0.16 * k ** 3)
        G[:, j, 2] = ROD[1] + q * (0.72 + 0.28 * min(k * 5, 1.0)) - (0.0 if shut else 0.012)
    G += r.normal(0, 0.0005, G.shape)
    flat = np.zeros_like(G)
    flat[..., 0] = np.linspace(0, -CLOTH_W, nu)[:, None]
    flat[..., 1] = y[None, :] + top - CLOTH_H
    faces = [[i * nv + j, i * nv + j + 1, (i + 1) * nv + j + 1, (i + 1) * nv + j] for i in range(nu - 1) for j in range(nv - 1)]
    me = bpy.data.meshes.new("sim")
    me.from_pydata(to_blender(flat).reshape(-1, 3).tolist(), [], faces)
    ob = bpy.data.objects.new("sim", me)
    bpy.context.scene.collection.objects.link(ob)
    ob.shape_key_add(name="Basis")
    key = ob.shape_key_add(name="Hung")
    key.data.foreach_set("co", to_blender(G).reshape(-1).astype(np.float32))
    key.value = 1.0
    frames = 60
    grp = ob.vertex_groups.new(name="pin")
    loops = loop_columns(nu)
    held = []
    for c in loops:
        held += [int(i) * nv + nv - 1 for i in range(max(c - 1, 0), min(c + 2, nu))]
    grp.add(held, 1.0, "REPLACE")
    solid = []
    for x0, x1, z0, z1 in ((-1.35, -0.957, 0.4, 1.5), (-1.35, -0.924, 0.992, 1.5)):               # the side wall and the post keep it in
        c = [(x, yy, z) for x in (x0, x1) for yy in (-0.5, 2.5) for z in (z0, z1)]
        wm = bpy.data.meshes.new("solid")
        wm.from_pydata([(q[0], -q[2], q[1]) for q in c], [], [[0, 1, 3, 2], [4, 6, 7, 5], [0, 4, 5, 1], [2, 3, 7, 6], [0, 2, 6, 4], [1, 5, 7, 3]])
        wo = bpy.data.objects.new("solid", wm)
        bpy.context.scene.collection.objects.link(wo)
        wo.modifiers.new("hit", "COLLISION")
        wo.collision.thickness_outer = 0.004
        solid.append(wo)
    mod = ob.modifiers.new("cloth", "CLOTH")
    cs, col = mod.settings, mod.collision_settings
    cs.quality = 6
    cs.mass = 0.55
    cs.tension_stiffness = cs.compression_stiffness = 28
    cs.shear_stiffness = 14
    cs.bending_stiffness = 1.6
    cs.tension_damping = cs.compression_damping = cs.shear_damping = 12
    cs.bending_damping = 2.0
    cs.air_damping = 2.2 if shut else 4.0
    cs.vertex_group_mass = "pin"
    cs.rest_shape_key = ob.data.shape_keys.key_blocks["Basis"]
    col.use_collision = True
    col.use_self_collision = True
    col.self_distance_min = 0.0045
    col.self_friction = 0.5
    col.collision_quality = 2
    mod.point_cache.frame_end = frames
    sc = bpy.context.scene
    sc.frame_end = frames
    for f in range(1, frames + 1):
        sc.frame_set(f)
    ev = ob.evaluated_get(bpy.context.evaluated_depsgraph_get())
    co = np.empty(nu * nv * 3, dtype=np.float32)
    ev.data.vertices.foreach_get("co", co)
    co = co.reshape(nu, nv, 3)
    P = np.stack([co[..., 0], co[..., 2], -co[..., 1]], -1).astype(float)
    for o in (ob, *solid):
        bpy.data.objects.remove(o)
    UV = np.stack(np.meshgrid(np.linspace(0, 1, nu), np.linspace(0, 1, nv), indexing="ij"), -1)
    return P, UV


def loop_columns(nu: int) -> list[int]:
    return [int(round(q)) for q in np.linspace(2, nu - 3, 8)]


def curtain(name: str, P: np.ndarray, UV: np.ndarray, target: int, mat: bpy.types.Material) -> bpy.types.Object:
    """The simulated sheet reduced to `target` triangles a side, given a back and a rim, shaded with the normals of the fine one."""
    from mathutils import Vector
    from mathutils.kdtree import KDTree
    nu, nv = P.shape[:2]
    du, dv = np.gradient(P, axis=0), np.gradient(P, axis=1)
    N = np.cross(dv, du)
    N /= np.maximum(np.linalg.norm(N, axis=-1, keepdims=True), 1e-9)
    if N[:, nv // 2, 2].mean() < 0:                                              # the front looks to the church
        N = -N
    faces = [[i * nv + j, i * nv + j + 1, (i + 1) * nv + j + 1, (i + 1) * nv + j] for i in range(nu - 1) for j in range(nv - 1)]
    a = P.reshape(-1, 3)
    g = np.cross(a[faces[0][1]] - a[faces[0][0]], a[faces[0][2]] - a[faces[0][0]])
    if np.dot(g, N.reshape(-1, 3)[faces[0][0]]) < 0:
        faces = [f[::-1] for f in faces]
    me = bpy.data.meshes.new("fine")
    me.from_pydata(P.reshape(-1, 3).tolist(), [], faces)
    uv = me.uv_layers.new(name="UVMap")
    idx = np.empty(len(me.loops), dtype=np.int32)
    me.loops.foreach_get("vertex_index", idx)
    uv.data.foreach_set("uv", UV.reshape(-1, 2)[idx].astype(np.float32).reshape(-1))
    ob = bpy.data.objects.new("fine", me)
    bpy.context.scene.collection.objects.link(ob)
    mod = ob.modifiers.new("less", "DECIMATE")
    mod.ratio = target / (2 * len(faces))
    mod.use_collapse_triangulate = True
    ev = ob.evaluated_get(bpy.context.evaluated_depsgraph_get())
    lo = ev.to_mesh()
    V = np.array([v.co[:] for v in lo.vertices])
    T = [list(p.vertices) for p in lo.polygons]
    lu = lo.uv_layers[0].data
    U = np.zeros((len(V), 2))
    for p in lo.polygons:
        for li in p.loop_indices:
            U[lo.loops[li].vertex_index] = lu[li].uv[:]
    edge_n: dict[tuple[int, int], int] = {}
    rim: list[tuple[int, int]] = []
    for f in T:
        for k in range(3):
            e = (f[k], f[(k + 1) % 3])
            edge_n[(min(e), max(e))] = edge_n.get((min(e), max(e)), 0) + 1
    for f in T:
        for k in range(3):
            e = (f[k], f[(k + 1) % 3])
            if edge_n[(min(e), max(e))] == 1:
                rim.append(e)
    kd = KDTree(nu * nv)
    flat = P.reshape(-1, 3)
    for i, q in enumerate(flat):
        kd.insert(Vector(q), i)
    kd.balance()
    NL = np.array([N.reshape(-1, 3)[kd.find(Vector(v))[1]] for v in V])
    ev.to_mesh_clear()
    bpy.data.objects.remove(ob)
    half = 0.0022
    n = len(V)
    VV = np.concatenate([V + NL * half, V - NL * half])
    NN = np.concatenate([NL, -NL])
    UU = np.concatenate([U, U])
    FF = T + [[f[2] + n, f[1] + n, f[0] + n] for f in T]
    # rim, with normals of its own
    extra_v, extra_n, extra_u = [], [], []
    for i, j in rim:
        side = np.cross(V[j] - V[i], NL[i] + NL[j])
        side /= max(np.linalg.norm(side), 1e-9)
        b = len(VV) + len(extra_v)
        for q, s in ((i, 1), (j, 1), (j, -1), (i, -1)):
            extra_v.append(V[q] + NL[q] * half * s)
            extra_n.append(side)
            extra_u.append(np.clip(U[q], 0.002, 0.998))
        FF.append([b, b + 3, b + 2, b + 1])
    sheet = len(FF)                                                              # both sides and the rim run round the cloth the same way already
    # loops of the same cloth over the rod
    for c in loop_columns(nu):
        q = P[c, nv - 1]
        w = 0.013
        turn_ = P[min(c + 1, nu - 1), nv - 1] - P[max(c - 1, 0), nv - 1]
        turn_[1] = 0
        ax = turn_ / max(np.linalg.norm(turn_), 1e-9)
        ax = ax * (1 if ax[0] > 0 else -1) * 0.6 + X * 0.6                       # it sits askew on the stick
        ax[1] = 0
        ax /= np.linalg.norm(ax)
        up = np.cross(ax, Y)
        pts = [(-0.0035, -0.028), (-0.0145, 0.004), (-0.0165, 0.022), (-0.0095, 0.0365), (0.0, 0.0405), (0.0095, 0.0365), (0.0165, 0.022), (0.0145, 0.004), (0.0035, -0.028)]
        centre = np.array([q[0], ROD[0] - 0.0225, ROD[1]])
        low = q - np.array([0, 0.0, 0])
        ring = []
        for k, (dz, dy) in enumerate(pts):
            base = centre + up * dz + Y * dy
            if k in (0, len(pts) - 1):
                base = np.array([low[0], low[1] - 0.016, low[2]]) + up * dz
            ring.append(base)
        ring = np.array(ring)
        tan = np.gradient(ring, axis=0)
        nrm = np.cross(ax, tan)
        nrm /= np.linalg.norm(nrm, axis=1, keepdims=True)
        out = ring - centre - Y * 0.0225
        nrm = np.where((np.sum(nrm * out, 1) < 0)[:, None], -nrm, nrm)
        for s in (1, -1):
            b = len(VV) + len(extra_v)
            for k in range(len(pts)):
                for e in (-1, 1):
                    extra_v.append(ring[k] + ax * w * e + nrm[k] * 0.0012 * s)
                    extra_n.append(nrm[k] * s)
                    extra_u.append(np.array([0.30 + 0.010 * e + 0.05 * (c % 7), 0.40 + 0.055 * k / len(pts)]))
            for k in range(len(pts) - 1):
                FF.append([b + 2 * k, b + 2 * k + 1, b + 2 * k + 3, b + 2 * k + 2])
    VV = np.concatenate([VV, np.array(extra_v)])
    NN = np.concatenate([NN, np.array(extra_n)])
    UU = np.concatenate([UU, np.array(extra_u)])
    for f in FF[sheet:]:                                                         # turned one by one, the tight folds of the sheet would be torn
        g = np.cross(VV[f[1]] - VV[f[0]], VV[f[2]] - VV[f[0]])
        if np.dot(g, NN[f].sum(0)) < 0:
            f.reverse()
    return make_object(name, VV, NN, UU, FF, mat)


# ------------------------------------------------------------------------------------------------- marks and world data

def world_marks() -> dict:
    """What people did to it. Axes: the two world axes of the mark's plane."""
    part = {"tag": "part", "axes": (2, 1)}
    r = np.random.default_rng(13)
    nails: list = []
    for (z, y, ln, lean, n) in ((0.755, 1.565, 0.082, -0.30, 4), (0.775, 1.475, 0.060, -0.22, 3), (0.232, 1.31, 0.055, 0.35, 3)):    # finger nails, beside the frame
        for k in range(n):
            z0 = z + k * 0.0125 + r.uniform(-0.002, 0.002)
            y0 = y - abs(k - 1.4) * 0.007
            q = ln * r.uniform(0.75, 1.1)
            nails.append(((z0, y0), (z0 + math.sin(lean) * q + r.uniform(-0.002, 0.002), y0 - math.cos(lean) * q)))
    tally = [((0.198 + 0.0088 * k + r.uniform(-0.0012, 0.0012), 1.505 + r.uniform(-0.002, 0.002)), (0.198 + 0.0088 * k + r.uniform(-0.002, 0.002), 1.480 + r.uniform(-0.002, 0.002))) for k in range(6)]
    joiner = []
    for z, y, count in ((0.085, 2.010, 1), (0.215, 2.010, 2), (0.375, 2.010, 3), (0.585, 2.010, 4), (0.755, 2.010, 5), (0.905, 2.010, 6)):           # I II III IIII V VI
        strokes = {5: ["V"], 6: ["V", "I"]}.get(count, ["I"] * count)
        x = z
        for st in strokes:
            if st == "I":
                joiner.append(((x, y + 0.016), (x + 0.001, y - 0.016)))
                x += 0.0095
            else:
                joiner += [((x, y + 0.016), (x + 0.008, y - 0.016)), ((x + 0.016, y + 0.016), (x + 0.008, y - 0.016))]
                x += 0.024
    # the six-petalled circle that people in the Alps cut against evil: on the outside, by the way in
    cz, cy, R = 0.905, 1.335, 0.041
    arcs = [(cz + R * math.cos(q), cy + R * math.sin(q), R, cz, cy, R) for q in np.arange(6) * math.pi / 3 + 0.12] + [(cz, cy, R, cz, cy, R + 0.002)]
    def box(segs, pad=0.02):
        z = [p[0] for s in segs for p in s]
        y = [p[1] for s in segs for p in s]
        return (min(z) - pad, min(y) - pad, max(z) + pad, max(y) + pad)
    return {
        "marks": [
            dict(part, segments=nails, box=box(nails), width=0.0014, depth=0.0007, pale=0.8, taper=True, strength=0.8),
            dict(part, segments=tally, box=box(tally), width=0.0014, depth=0.0008, pale=0.7),
            dict(part, segments=joiner, box=box(joiner), width=0.0019, depth=0.0014, pale=0.2),
            {"tag": "out", "only": "sidel4", "axes": (2, 1), "segments": [], "arcs": arcs, "box": (cz - 0.06, cy - 0.06, cz + 0.06, cy + 0.06), "width": 0.0019, "depth": 0.0010, "pale": 0.7},
        ],
        # x of the edge people take hold of, and how much paler it has become
        "grips": [(-0.040, 1.0), (-0.925, 0.75)],
        "soot": [(-0.075, 1.375, 0.285, "x", 1.15), (0.004, 1.560, FRONT, "z", 1.0)],
        "damp": {"sidel3": 1.5, "sidel1": 1.25, "sider2": 1.4, "post_l": 1.25, "dlow1": 0.8, "mid4a": 1.3, "back1": 1.5},
    }


def grids(s: Strip) -> tuple[dict, tuple[slice, slice]]:
    """Every texel of a strip's rectangle with its place in the board and in the world."""
    x, y, w, h = s.rect
    cum = s.cum()
    ls, px = s.cum_l()
    sa = np.clip((np.arange(w) + 0.5 - PAD) / (w - 2 * PAD), 0, 1) * cum[-1]
    lv = np.interp(np.clip(1 - (np.arange(h) + 0.5 - PAD) / (h - 2 * PAD), 0, 1) * px[-1], px, ls)
    keep = np.concatenate([[True], np.diff(cum) > 1e-7])
    a1, t1 = np.interp(sa, cum[keep], s.prof[keep, 0]), np.interp(sa, cum[keep], s.prof[keep, 1])
    a, l = np.broadcast_to(a1[None, :], (h, w)), np.broadcast_to(lv[:, None], (h, w))
    t = np.broadcast_to(t1[None, :], (h, w))
    P = s.O + a[..., None] * s.A + t[..., None] * s.T + l[..., None] * s.L
    if s.name in ("wax", "ring"):
        P = place(s, a, t, l)
    edge = np.zeros(w)
    for e in s.bevels:
        edge = np.maximum(edge, np.exp(-((sa - e) / (0.0032 if s.tag != "lath" else 0.0016)) ** 2))
    nt = np.interp(sa, cum, s.prof[:, 3])
    wa, wt, wl = (-a, -s.flip - t, l) if s.flip else (a, t, l)
    if s.cut:
        sgn, at, th = s.wood["end"]
        wa, wt, wl = a * sgn, l - th, np.full_like(a, at)
    dens_row = np.interp(lv, [q for d in s.dens_l for q in (d[0] + 1e-6, d[1] - 1e-6)], [d[2] for d in s.dens_l for _ in (0, 1)]) * s.scale
    up = np.clip(np.interp(sa, cum, s.prof[:, 2] * s.A[1] + s.prof[:, 3] * s.T[1]), 0, 1)
    isl = {"name": s.name, "a": wa, "t": wt, "l": wl, "P": P, "tag": s.tag, "wood": s.wood, "edge": np.broadcast_to(edge[None, :], (h, w)), "face": np.broadcast_to((nt > 0.95).astype(np.float32)[None, :], (h, w)),
           "nails": s.nails, "nail_r": s.nail_r, "down": float(np.sign(round(s.L[1], 2))), "planed": s.planed, "T": s.T, "up": np.broadcast_to(up[None, :], (h, w)),
           "px_a": s.dens_a * s.scale, "px_l": dens_row[:, None]}
    return isl, (slice(y, y + h), slice(x, x + w))


def paint_wood_set(strips: list[Strip], ao: np.ndarray) -> dict[str, np.ndarray]:
    alb = np.zeros((RES, RES, 3), np.float32) + 0.01
    nor = np.zeros((RES, RES, 3), np.float32) + np.array([0, 0, 1], np.float32)
    rough = np.ones((RES, RES), np.float32) * 0.9
    world = world_marks()
    for s in strips:
        isl, at = grids(s)
        col, h, r = pc.PAINTERS[s.kind](isl, ao[at], world)
        alb[at], rough[at] = col, r
        nor[at] = pc.normal_from_height(np.asarray(h, np.float32), isl["px_a"], isl["px_l"], 1.6 if s.tag != "priest" else 0.6)
    return {"albedo": pc.srgb(alb), "normal": nor * 0.5 + 0.5, "rough": rough}


# --------------------------------------------------------------------------------------------------------- phases

def plain(name: str, colour) -> bpy.types.Material:
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    b.inputs["Base Color"].default_value = (*colour, 1.0)
    b.inputs["Roughness"].default_value = 0.8
    return m


def bake_ao(body: bpy.types.Object, shut: bpy.types.Object, mat: bpy.types.Material) -> np.ndarray:
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.device = "CPU"
    sc.cycles.samples = 96
    sc.cycles.seed = 1
    sc.world = sc.world or bpy.data.worlds.new("w")
    sc.world.light_settings.distance = 0.45
    img = bpy.data.images.new("ao", RES, RES, float_buffer=True)
    node = mat.node_tree.nodes.new("ShaderNodeTexImage")
    node.image = img
    mat.node_tree.nodes.active = node
    extra = []
    for V in ([(-3, 0, 0), (3, 0, 0), (3, 3, 0), (-3, 3, 0)][::-1], [(-3, 0, 0), (3, 0, 0), (3, 0, 4), (-3, 0, 4)]):               # the church's floor and wall
        me = bpy.data.meshes.new("room")
        me.from_pydata([(x, -y, z) for x, y, z in V], [], [[0, 1, 2, 3]])
        ob = bpy.data.objects.new("room", me)
        sc.collection.objects.link(ob)
        extra.append(ob)
    for target, clear, hidden in ((body, True, shut), (shut, False, None)):
        for o in (body, shut):
            o.hide_render = o is hidden
            o.select_set(o is target)
        bpy.context.view_layer.objects.active = target
        bpy.ops.object.bake(type="AO", margin=3, use_clear=clear)
    for o in extra:
        bpy.data.objects.remove(o)
    mat.node_tree.nodes.remove(node)
    a = np.empty(RES * RES * 4, dtype=np.float32)
    img.pixels.foreach_get(a)
    return a.reshape(RES, RES, 4)[::-1, :, 0].copy()


def save(img: np.ndarray, path: Path, quality: int | None = None) -> None:
    from PIL import Image
    im = Image.fromarray(np.clip(np.round(img * 255), 0, 255).astype(np.uint8))
    path.parent.mkdir(parents=True, exist_ok=True)
    if quality:
        im.save(path, quality=quality, method=4)
    else:
        im.save(path, optimize=True)


def tris(ob: bpy.types.Object) -> int:
    ob.data.calc_loop_triangles()
    return len(ob.data.loop_triangles)


def main() -> None:
    opt = dict(a[2:].split("=", 1) for a in sys.argv[1:] if a.startswith("--") and "=" in a)
    work = Path(opt.get("work", "/tmp/confessional/work"))
    steps = opt.get("steps", "cloth,bake,paint,export").split(",")
    work.mkdir(parents=True, exist_ok=True)
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o)
    wood, cloth = plain("confessional_wood", (0.08, 0.07, 0.06)), plain("confessional_cloth", (0.06, 0.055, 0.05))
    side_walls()
    back_wall()
    middle_wall()
    floors()
    front()
    priest_side()
    sh = shutter()
    k = pack(STRIPS + sh)
    print(f"[confessional] {len(STRIPS)} strips, density x{k:.3f}")
    body = make_object("Body", *join(STRIPS), wood)
    V, N, U, faces = join(sh)
    shut_at, open_at = np.array([0.0, OPEN_Y[0] - 0.018, 0.0]), np.array([0.0, OPEN_Y[0] - 0.436 + 0.010, 0.0])
    shut = make_object("ShutterShut", V + shut_at, N, U, faces, wood)
    slid = make_object("ShutterOpen", V + open_at, N, U, faces, wood)
    slid.hide_render = True
    if "bake" in steps or not (work / "ao.npy").exists():
        np.save(work / "ao.npy", bake_ao(body, shut, wood))
    ao = np.load(work / "ao.npy")
    objs = [body]
    for name, state, target in (("CurtainOpen", "open", 1050), ("CurtainShut", "shut", 900)):
        f = work / f"{state}.npz"
        if "cloth" in steps or not f.exists():
            P, UV = simulate(state)
            np.savez(f, P=P, UV=UV)
        d = np.load(f)
        ob = curtain(name, d["P"], d["UV"], target, cloth)
        objs.append(ob)
    objs += [slid, shut]
    if "paint" in steps:
        t = paint_wood_set(STRIPS + sh, ao)
        save(t["albedo"], TEX / "wood_albedo.webp", 93)
        save(t["normal"], TEX / "wood_normal.webp", 93)
        save(t["rough"], TEX / "wood_rough.png")
        save(np.clip(ao, 0, 1), TEX / "wood_ao.png")
        c = pc.paint_cloth(CLOTH_RES, CLOTH_W, CLOTH_H, 0.030)
        save(c["albedo"], TEX / "cloth_albedo.webp", 93)
        save(c["normal"], TEX / "cloth_normal.webp", 93)
        save(c["rough"], TEX / "cloth_rough.png")
    if "export" in steps:
        counts = {o.name: tris(o) for o in objs}
        bpy.ops.object.select_all(action="DESELECT")
        for o in objs:
            o.hide_render = False
            o.select_set(True)
        glb = OUT / "confessional.glb"
        bpy.ops.export_scene.gltf(filepath=str(glb), export_format="GLB", use_selection=True, export_image_format="NONE", export_yup=True, export_apply=True,
                                  export_materials="EXPORT", export_cameras=False, export_lights=False, export_extras=False, export_animations=False)
        co = np.concatenate([np.array([v.co[:] for v in o.data.vertices]) for o in objs])
        lo, hi = co.min(0), co.max(0)
        gmin, gmax = [lo[0], lo[2], -hi[1]], [hi[0], hi[2], -lo[1]]
        report = {"id": "confessional", "budget_triangles": BUDGET, "triangles": sum(counts.values()), "triangles_per_object": counts,
                  "bounds": {"min": [round(float(v), 3) for v in gmin], "max": [round(float(v), 3) for v in gmax], "size": [round(float(b - a), 3) for a, b in zip(gmin, gmax)]},
                  "player_half_inside": {"width": round(IN_X - WALL, 3), "depth": round(IN_Z1 - IN_Z0, 3), "height": round(CEIL - 0.03, 3)},
                  "lattice": {"opening": [round(OPEN_Z[1] - OPEN_Z[0], 3), round(OPEN_Y[1] - OPEN_Y[0], 3)], "middle_height": round(sum(OPEN_Y) / 2, 3)},
                  "materials": ["confessional_wood", "confessional_cloth"], "textures": {"wood": RES, "cloth": CLOTH_RES},
                  "units": "metres, Y up, origin at the middle of the back on the floor, front +Z", "file": glb.relative_to(ROOT).as_posix(), "bytes": glb.stat().st_size,
                  "script": "tools/forge/forge_confessional.py"}
        (OUT / "confessional.json").write_text(json.dumps(report, indent=2, sort_keys=True) + "\n", encoding="utf-8", newline="\n")
        print("[confessional]", counts, report["bounds"]["size"])
    bpy.ops.wm.save_as_mainfile(filepath=str(work / "confessional.blend"))


main()
