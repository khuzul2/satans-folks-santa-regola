"""Goat and sheep as bones, muscles and skin (left half; metres; +Y forward, +Z up, +X the animal's left).

The numbers live in the recipe: `joints` (y, z, x of every joint of the left side), `trunk`, `neck` and `head` sections, `limb`
thicknesses. This file says how a hoofed animal is put together from them.
"""
from __future__ import annotations

import math

import numpy as np

from sdf import Body, CARVE


def V(*a):
    return np.array(a, float)


def lerp(a, b, t):
    return a + (b - a) * t


class Frame:
    """The head's own space: s from the occiput to the nose, u to the animal's left, v to the top of the skull."""

    def __init__(self, origin, pitch_deg: float) -> None:
        a = math.radians(pitch_deg)
        self.o = np.asarray(origin, float)
        self.s = V(0, math.cos(a), math.sin(a))
        self.v = V(0, -math.sin(a), math.cos(a))
        self.u = V(1, 0, 0)

    def __call__(self, s, u, v):
        return self.o + self.s * s + self.u * u + self.v * v

    def way(self, s, u, v):
        d = self.s * s + self.u * u + self.v * v
        return d / np.linalg.norm(d)

    def inv(self, P):
        d = np.asarray(P) - self.o
        return np.stack((d @ self.s, d @ self.u, d @ self.v), -1)


def _scaled(h: dict) -> dict:
    """The head block with every length multiplied by its `scale` (exponents and directions stay)."""
    k = h.get("scale", 1.0)
    out = dict(h)
    if h.get("done"):
        return h
    out["done"] = True
    out["scale"] = k
    out["sections"] = [[a * k for a in q[:4]] + q[4:] for q in h["sections"]]
    out["eye"] = [a * k for a in h["eye"]]
    out["forms"] = [{**f, "slit": [[a * k for a in p] for p in f["slit"]], "deep": f["deep"] * k, "open": f["open"] * k} if "slit" in f else
                    {**f, "at": [[a * k for a in p] for p in f["at"]], "r": [[a * k for a in p] for p in f["r"]], "k": f["k"] * k} for f in h["forms"]]
    e = h["ear"]
    out["ear"] = {**e, **{n: [[a * k for a in p] for p in e[n]] if n == "path" else [a * k for a in e[n]] for n in ("path", "half_width", "cup")}}
    return out


class Animal:
    def __init__(self, r: dict) -> None:
        self.r = r
        self.J = {k: V(v[2], v[0], v[1]) for k, v in r["joints"].items()}
        h = r["head"] = _scaled(r["head"])
        self.hs = h["scale"]
        self.H = Frame((0.0, h["at"][0], h["at"][1]), h["pitch"])
        self.eye_c = self.H(*h["eye"])
        self.eye_r = h["eye_r"]
        self.eye_out = self.H.way(*h["eye_way"])
        self.B = Body()

    # ------------------------------------------------------------------ trunk
    def trunk(self) -> None:
        path, rad = [], []
        for y, top, bot, hw, nu, nd in self.r["trunk"]:
            zc = bot + self.r.get("trunk_wide", 0.42) * (top - bot)
            path.append(V(0, y, zc))
            rad.append((hw, top - zc, zc - bot, nu, nd))
        n = 30
        ys = np.array([p[1] for p in path])
        t = np.linspace(ys[0], ys[-1], n)
        cz = _smooth(ys, np.array([p[2] for p in path]), t)
        cols = [_smooth(ys, np.array([q[c] for q in rad]), t) for c in range(5)]
        self.B.sweep([V(0, y, z) for y, z in zip(t, cz)], [tuple(c[i] for c in cols) for i in range(n)], 0.02, caps=(0.012, 0.012))

    def neck(self) -> None:
        n = self.r["neck"]
        pts = [V(0, a[0], a[1]) for a in n]
        t0 = np.linspace(0, 1, len(n))
        t = np.linspace(0, 1, 14)
        p = [np.array((0, _smooth(t0, np.array([q[1] for q in pts]), t)[i], _smooth(t0, np.array([q[2] for q in pts]), t)[i])) for i in range(14)]
        cols = [_smooth(t0, np.array([a[c] for a in n], float), t) for c in (2, 3, 4)]
        self.B.sweep(p, [(cols[0][i], cols[1][i], cols[2][i], 1.8, 2.0) for i in range(14)], 0.05, caps=(0.03, 0.02))

    # ------------------------------------------------------------------ fore quarter
    def fore(self) -> None:
        J, L, B = self.J, self.r["limb"], self.B
        top, sh, el, ca, fe = J["scapula"], J["shoulder"], J["elbow"], J["carpus"], J["fetlock_f"]
        m = L["muscle"]
        B.sweep([top, lerp(top, sh, .5), sh], [(.016 * m, .034), (.024 * m, .040), (.030 * m, .038)], .035, caps=(.02, .03))
        B.sweep([top + V(.012, .004, -.02), sh + V(.012, -.006, .03)], [(.006, .006), (.007, .007)], .018)               # spine of the shoulder blade
        B.blob(sh + V(.002, .010, .002), (.030 * m, .032, .036), .03)                                                   # point of the shoulder
        back = lerp(top, sh, .45) + V(.004, -.062, -.05)
        B.sweep([back, lerp(back, el, .55) + V(.012 * m, -.004, 0), el + V(.002, -.004, .012)],
                [(.022 * m, .042), (.030 * m, .046), (.022 * m, .026)], .035)                                          # triceps
        B.sweep([sh, el], [(.030 * m, .036), (.026 * m, .030)], .03)                                                    # humerus and brachialis
        B.blob(el + V(.002, -.022, .012), (.011, .013, .016), .014)                                                     # olecranon
        r = L["fore"]
        B.sweep([el + V(0, .002, .004), lerp(el, ca, .3) + V(.001, .004, 0), lerp(el, ca, .7), ca + V(0, 0, .012)],
                [(r * 1.55, r * 2.0), (r * 1.32, r * 1.62), (r * .98, r * 1.12), (r * .98, r * 1.10)], .02)             # forearm
        B.sweep([lerp(el, ca, .08) + V(.006, .014, 0), lerp(el, ca, .45) + V(.004, .010, 0)], [(r * .62, r * .6), (r * .42, r * .4)], .014)   # extensors
        B.blob(ca + V(0, .002, 0), (r * 1.10, r * 1.16, .024), .010, n=2.6)                                             # knee
        B.blob(ca + V(.002, -r * 1.15, .006), (r * .45, r * .5, .011), .008)                                            # accessory bone at the back of it
        self._cannon(ca, fe, L["cannon"], .92)
        self._foot(fe, J["pastern_f"], J["hoof_f"], L["cannon"], 1.0)

    # ------------------------------------------------------------------ hind quarter
    def hind(self) -> None:
        J, L, B = self.J, self.r["limb"], self.B
        hook, pin, hip, st, hk, fe = J["hook"], J["pin"], J["hip"], J["stifle"], J["hock"], J["fetlock_h"]
        m = L["muscle"]
        B.blob(hook, (.012, .020, .012), .028)
        B.blob(pin, (.012, .016, .013), .022)
        B.sweep([lerp(hook, pin, .15) + V(-.022, 0, -.018), hip + V(.006, 0, .02)], [(.030 * m, .045), (.036 * m, .055)], .035)    # gluteals
        B.sweep([pin + V(0, .012, -.012), lerp(pin, hk, .30) + V(.018 * m, .040, 0), lerp(st, hk, .34) + V(0, -.036, .012)],
                [(.024 * m, .034), (.032 * m, .044), (.017 * m, .026)], .035)                                           # hamstrings
        B.sweep([hook + V(-.008, .004, -.03), lerp(hook, st, .55) + V(.006 * m, .004, 0), st + V(0, .002, .014)],
                [(.022 * m, .034), (.030 * m, .042), (.024 * m, .027)], .035)                                           # quadriceps
        B.sweep([hip, lerp(hip, st, .6), st], [(.040 * m, .052), (.036 * m, .050), (.024 * m, .030)], .03)
        B.blob(st + V(.002, .016, .002), (.014, .010, .016), .014)                                                      # kneecap
        B.sweep([st + V(-.004, .010, .035), st + V(-.012, .075, .012)], [(.010, .030), (.006, .016)], .035)             # flank fold
        g = L["gaskin"]
        B.sweep([st, lerp(st, hk, .35) + V(.002, -.002, 0), lerp(st, hk, .75), hk + V(0, .004, .014)],
                [(g * 1.55, g * 2.25), (g * 1.40, g * 1.95), (g * .86, g * 1.05), (g * .92, g * 1.10)], .02)             # gaskin
        point = J["hock_point"]
        calf = lerp(st, hk, .30) + V(.002, -.034, .004)
        B.sweep([calf, lerp(calf, point, .5) + V(0, -.004, 0), point + V(0, .003, .006)], [(.014 * m, .020), (.0075, .009), (.0068, .0075)], .010)   # calf and heel string
        web = lerp(lerp(calf, point, .55), lerp(st, hk, .72), .5)
        B.sweep([lerp(calf, point, .15) + V(0, .012, 0), web, hk + V(0, -.014, .024)], [(.0065, .022), (.0042, .017), (.0050, .010)], .006)                     # the skin between string and shin
        B.blob(hk, (g * 1.06, g * 1.30, .024), .010, n=2.4)
        B.sweep([hk + V(0, -.004, -.018), point], [(g * .80, g * .95), (g * .72, g * .62)], .008)                       # heel bone
        self._cannon(hk + V(0, -.002, -.008), fe, L["cannon"], 1.0)
        self._foot(fe, J["pastern_h"], J["hoof_h"], L["cannon"], .95)
        if self.r.get("udder"):
            u = self.r["udder"]
            B.blob(V(u[2] * .5, u[0], u[1]), (u[2], u[3], u[4]), .03)
            B.sweep([V(u[2] * .62, u[0] + .012, u[1] - u[4] * .8), V(u[2] * .75, u[0] + .02, u[1] - u[4] * .8 - .032)], [(.009, .009), (.0055, .0055)], .012)

    def _cannon(self, a, b, r, w) -> None:
        B = self.B
        B.sweep([a + V(0, 0, -.01), lerp(a, b, .45), lerp(a, b, .9)], [(r * w * 1.12, r * 1.12), (r * w * .92, r * .95), (r * w * 1.12, r * 1.02)], .012)
        off = r * 1.28
        t = (b - a) / np.linalg.norm(b - a)
        back = np.cross(t, V(1, 0, 0))
        back = back if back[1] < 0 else -back
        B.sweep([lerp(a, b, .06) + back * off * .9, lerp(a, b, .5) + back * off * 1.05, lerp(a, b, 1.0) + back * off * 1.05],
                [(r * .55, r * .46), (r * .50, r * .42), (r * .72, r * .55)], .0055)                                      # flexor tendons, a groove before them

    def _foot(self, fe, pa, ho, r, size) -> None:
        B = self.B
        B.blob(fe + V(0, .001, .001), (r * 1.42, r * 1.38, r * 1.65), .010)
        for s in (-1.0, 1.0):
            B.sweep([fe + V(s * r * .70, -r * 1.20, -.003), fe + V(s * r * .80, -r * 1.62, -.014)], [(.0060, .0056), (.0044, .0042)], .005)    # dew claws
            split = r * .80
            d = pa + V(s * split, 0, 0)
            down = V(pa[0] + s * split * 1.02, lerp(pa[1], ho[1], .55), .022 * size)
            B.sweep([fe + V(s * r * .5, .001, -.004), lerp(fe, d, .55) + V(s * .001, 0, 0), d, down],
                    [(r * .74, r * .92), (r * .68, r * .88), (r * .80, r * 1.10), (r * .84, r * 1.25)], .005)
            # the claw: heel to toe along the ground, flat sole, steep front wall
            c = V(pa[0] + s * split * 1.04, ho[1], 0.0)
            L = .052 * size
            w = r * .84
            B.sweep([c + V(0, -.50 * L, .0), c + V(0, -.22 * L, 0), c + V(-s * .0005, .15 * L, 0), c + V(-s * .0015, .44 * L, 0), c + V(-s * .003, .60 * L, 0)],
                    [(w * .84, .026 * size, .01, 2.8, 2.6), (w * 1.0, .036 * size, .01, 2.6, 2.4), (w * 1.02, .039 * size, .01, 2.4, 2.2),
                     (w * .84, .025 * size, .01, 2.3, 2.2), (w * .50, .010 * size, .01, 2.2, 2)], .0035, caps=(.005, .003))

    # ------------------------------------------------------------------ head
    def head(self) -> None:
        h, F, B = self.r["head"], self.H, self.B
        sec = np.array(h["sections"], float)
        s = np.linspace(sec[0, 0], sec[-1, 0], 26)
        c = [_smooth(sec[:, 0], sec[:, i], s) for i in range(1, 6)]
        mid = [(c[0][i] + c[1][i] * 1.0) * .5 for i in range(len(s))]
        B.sweep([F(s[i], 0, mid[i]) for i in range(len(s))], [(c[2][i], c[0][i] - mid[i], mid[i] - c[1][i], c[3][i], c[4][i]) for i in range(len(s))],
                .022, caps=(.022, .006))
        for part in h["forms"]:                                             # cheek, jaw, brow, cheekbone, lips, chin ...
            if "slit" in part:                                              # the mouth: a flat cut that follows the lips, closed within
                q = [np.array(a) * 1.0 for a in part["slit"]]
                for a, b in zip(q[:-1], q[1:]):
                    for t in np.linspace(0, 1, 4)[:3]:
                        c, d = lerp(a, b, t), part["deep"]
                        B.blob(F(*c), (d, d, part["open"]), .0012, CARVE, along=F.s, n=2.0)
                continue
            op = CARVE if part.get("carve") else 0
            pts = [F(*p) for p in part["at"]]
            if len(pts) == 1:
                B.blob(pts[0], part["r"][0], part["k"], op, along=F.way(*part.get("along", (1, 0, 0))), across=F.way(*part.get("across", (0, 1, 0))), n=part.get("n", 2.0))
            else:
                B.sweep(pts, part["r"], part["k"], op, across=F.way(*part.get("across", (0, 1, 0))))
        self._eye()
        self._ear(h["ear"])

    def _eye(self) -> None:
        F, B, c, R, out = self.H, self.B, self.eye_c, self.eye_r, self.eye_out
        h = self.r["head"]
        along = F.way(1, 0, h.get("eye_tilt", -.1))
        along = along - out * np.dot(along, out)
        along /= np.linalg.norm(along)
        up = np.cross(out, along)
        if np.dot(up, F.v) < 0:
            up = -up
        level = V(0, 1, 0) - out * out[1]                                        # the pupil lies level when the head is carried high
        level /= np.linalg.norm(level)
        over = np.cross(out, level)
        self.pupil_axes = (level, over if over[2] > 0 else -over, out)
        self.eye_axes = (along, up, out)
        B.blob(c, (R * 1.30, R * 1.30, R * 1.22), .012, along=along, across=out)                                          # lids bulge over the ball
        w = R * h.get("eye_open", 0.52)
        B.sweep([c + out * R * .55, c + out * R * 1.8], [(R * .98, w, w * .92, 1.7, 1.9), (R * 1.12, w * 1.25, w * 1.15, 1.7, 1.9)], .003, CARVE, across=along)
        B.blob(c, (R * 1.045, R * 1.045, R * 1.045), .0008, CARVE)

    def _ear(self, e: dict) -> None:
        F, B = self.H, self.B
        pts = [F(*p) for p in e["path"]]
        open_ = F.way(*e["open"])                                              # the way the cup faces
        n = len(pts)
        t0, t = np.linspace(0, 1, n), np.linspace(0, 1, 12)
        path = [np.array([_smooth(t0, np.array([p[a] for p in pts]), t)[i] for a in range(3)]) for i in range(12)]
        wid = _smooth(t0, np.array(e["half_width"], float), t)
        thick = e.get("thick", .0024)
        cup = _smooth(t0, np.array(e["cup"], float), t)
        self.ear_path, self.ear_open = path, open_
        ax = (path[-1] - path[0]) / np.linalg.norm(path[-1] - path[0])
        side = np.cross(ax, open_)
        side /= np.linalg.norm(side)
        self.ear_side = side
        # outer hull, then the hollow, moved towards the open side
        B.sweep(path, [(wid[i], cup[i] + thick, cup[i] + thick) for i in range(12)], .010, across=side, caps=(.006, .003))
        inner = [p + open_ * (cup[i] * 1.05 + thick) for i, p in enumerate(path)]
        B.sweep(inner[1:], [(max(wid[i] - thick * .55, .0008), max(cup[i] * 1.55, .0008), max(cup[i] * 1.55, .0008)) for i in range(1, 12)], .002, CARVE, across=side, caps=(.010, .002))

    def build(self) -> Body:
        self.trunk()
        self.neck()
        self.fore()
        self.hind()
        self.head()
        for f in self.r.get("fleece", []):                                   # wool as a body of its own: over shoulder, thigh and breast
            self.B.sweep([V(*p) for p in f["at"]], f["r"], f["k"]) if len(f["at"]) > 1 else self.B.blob(V(*f["at"][0]), f["r"][0], f["k"])
        t = self.r.get("tail_body")
        if t:
            pts = [V(0, a[0], a[1]) for a in t]
            self.B.sweep(pts, [(a[2], a[3]) for a in t], .02)
        return self.B


def _smooth(x, y, t):
    """Monotone cubic (PCHIP): no overshoot between the sections of a body."""
    from scipy.interpolate import PchipInterpolator
    return PchipInterpolator(np.asarray(x, float), np.asarray(y, float))(np.asarray(t, float))
