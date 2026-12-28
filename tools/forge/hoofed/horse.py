"""The carter's mare as bones, muscles and skin: a heavy old workhorse, one hoof to a leg where goat and sheep have two.

Her recipe is in metres. The other parts of this forge (coat regions, weights, gaits) think in the size of a goat, so everything is divided
by `unit_m` here and the finished animal is multiplied by it again (forge_horse.py).
"""
from __future__ import annotations

import copy
import math

import numpy as np

import mesh
from anatomy import Animal, Frame, V, _smooth, lerp
from sdf import CARVE, UNION, Body

GOAT_HEAD = 0.217                                             # what the coat regions take for the length of a head


class Metres(Body):
    """A body that is told metres and keeps goat-sized units."""

    def __init__(self, unit: float) -> None:
        super().__init__()
        self.u = 1.0 / unit

    def _r(self, r):
        return tuple(q * self.u for q in r[:3]) + tuple(r[3:])

    def sweep(self, path, rad, k=0.05, op=UNION, across=(1.0, 0.0, 0.0), caps=(None, None), name="") -> None:
        super().sweep([np.asarray(p, float) * self.u for p in path], [self._r(q) for q in rad], k * self.u, op, across,
                      tuple(None if c is None else c * self.u for c in caps), name)

    def blob(self, c, r, k=0.05, op=UNION, along=(0.0, 1.0, 0.0), across=(1.0, 0.0, 0.0), n=2.0) -> None:
        super().blob(np.asarray(c, float) * self.u, tuple(q * self.u for q in r), k * self.u, op, along, across, n)


def goat_sized(r: dict) -> dict:
    """The recipe with the lengths that the other parts read in units."""
    u, out = 1.0 / r["unit_m"], copy.deepcopy(r)
    out["joints"] = {k: [a * u for a in v] for k, v in r["joints"].items()}
    out["trunk"] = [[a * u for a in q[:4]] + q[4:] for q in r["trunk"]]
    for k in ("neck", "tail_body"):
        out[k] = [[a * u for a in q] for q in r[k]]
    out["neck_root"] = [a * u for a in r["neck_root"]]
    h = out["head"]
    h["at"] = [a * u for a in h["at"]]
    h["sections"] = [[a * u for a in q[:4]] + q[4:] for q in h["sections"]]
    h["eye"], h["eye_r"] = [a * u for a in h["eye"]], h["eye_r"] * u
    e = h["ear"]
    e["path"] = [[a * u for a in p] for p in e["path"]]
    e["half_width"], e["cup"], e["thick"] = [a * u for a in e["half_width"]], [a * u for a in e["cup"]], e["thick"] * u
    k = GOAT_HEAD / r["head"]["length"]
    h["lip_line"] = [[a * k for a in q] for q in r["head"]["lip_line"]]
    h["done"] = True
    return out


class Horse(Animal):
    def __init__(self, r: dict) -> None:
        self.m = r                                                                 # the recipe in metres
        self.unit = r["unit_m"]
        self.throat = np.array((0, 1.125, 1.44)) / self.unit, .05 / self.unit      # the crook behind the jaw, and how softly head goes over into neck
        g = goat_sized(r)
        g["head"]["scale"] = r["head"]["length"] / self.unit / GOAT_HEAD
        super().__init__(g)
        self.B = Metres(self.unit)
        self.M = {k: V(v[2], v[0], v[1]) for k, v in r["joints"].items()}
        self.HM = Frame((0.0, r["head"]["at"][0], r["head"]["at"][1]), r["head"]["pitch"])

    # ------------------------------------------------------------------ trunk and neck
    def trunk(self) -> None:
        r, B = self.m, self.B
        path, rad = [], []
        for y, top, bot, hw, nu, nd in r["trunk"]:
            zc = bot + r["trunk_wide"] * (top - bot)
            path.append(zc)
            rad.append((hw, top - zc, zc - bot, nu, nd))
        ys = np.array([q[0] for q in r["trunk"]])
        t = np.linspace(ys[0], ys[-1], 34)
        cz = _smooth(ys, np.array(path), t)
        cols = [_smooth(ys, np.array([q[c] for q in rad]), t) for c in range(5)]
        B.sweep([V(0, y, z) for y, z in zip(t, cz)], [tuple(c[i] for c in cols) for i in range(len(t))], .04, caps=(.03, .03))
        self._skin = (ys, r["trunk"])
        B.sweep([V(0, .62, 1.40), V(0, .48, 1.485), V(0, .30, 1.465), V(0, .10, 1.405)], [(.030, .050), (.036, .040), (.030, .030), (.022, .022)], .07)   # withers
        B.sweep([V(0, .05, 1.405), V(0, -.15, 1.435), V(0, -.34, 1.488)], [(.018, .018), (.020, .018), (.022, .020)], .05)                                  # the backbone shows
        B.blob(V(.100, -.355, 1.455), (.045, .070, .030), .10)                       # the croup's corner beside the spine
        for i in range(8):                                                           # ribs, she works more than she eats
            self._rib(.155 - .066 * i - .006 * math.sin(i * 2.1), (.0040, .0062, .0074, .0092, .0080, .0096, .0078, .0060)[i], i)
        B.sweep([V(0, .30, .735), V(0, .62, .845), V(0, .74, .93)], [(.045, .030), (.040, .040), (.030, .040)], .06)                                         # breastbone

    def _side(self, y: float, a: float):
        """The trunk's skin at `a` degrees from the widest line: up +, down -."""
        ys, tr = self._skin
        q = [float(_smooth(ys, np.array([t[c] for t in tr]), np.array([y]))[0]) for c in range(1, 6)]
        top, bot, hw, nu, nd = q
        zc = bot + self.m["trunk_wide"] * (top - bot)
        s, c = math.sin(math.radians(a)), math.cos(math.radians(a))
        n, h = (nu, top - zc) if a >= 0 else (nd, zc - bot)
        return V(hw * abs(c) ** (2 / n), y, zc + math.copysign(h * abs(s) ** (2 / n), s))

    def _rib(self, y: float, r: float, i: int) -> None:
        pts, rad = [], []
        for a, deep in ((40 - 2 * i, 2.6), (26, 1.2), (9, .72), (-8, .66), (-24, .9), (-36, 1.5), (-46 + 3 * i, 2.8)):       # sinks under the skin at both ends
            p = self._side(y - .115 * ((40 - a) / 80) ** 1.25 - .01, a)
            pts.append(p - V(p[0], 0, p[2] - 1.08) / np.linalg.norm((p[0], p[2] - 1.08)) * r * deep)
            rad.append((r * 1.15, r))
        self.B.sweep(pts, rad, .040, across=(0, 1, 0))

    def neck(self) -> None:
        n, B = self.m["neck"], self.B
        t0, t = np.linspace(0, 1, len(n)), np.linspace(0, 1, 16)
        c = [_smooth(t0, np.array([a[i] for a in n], float), t) for i in range(5)]
        B.sweep([V(0, y, z) for y, z in zip(c[0], c[1])], [(c[2][i], c[3][i], c[4][i], 1.75, 2.0) for i in range(16)], .10, caps=(.06, .05))
        way = V(0, n[-1][0] - n[0][0], n[-1][1] - n[0][1])
        up = V(0, -way[2], way[1]) / np.linalg.norm(way)
        q = [V(0, a[0], a[1]) for a in n]
        B.sweep([q[i] + up * (n[i][3] - .018) for i in range(5)], [(.026, .030), (.028, .034), (.025, .030), (.022, .026), (.022, .022)], .05)              # crest
        B.sweep([V(.150, .40, 1.40), V(.110, .60, 1.49), V(.082, .84, 1.575), V(.064, 1.04, 1.665)], [(.030, .085), (.034, .085), (.030, .070), (.022, .045)], .06)  # upper neck muscle
        B.sweep([V(.175, .60, 1.13), V(.125, .75, 1.26), V(.092, .92, 1.40), V(.078, 1.09, 1.545)], [(.045, .070), (.040, .060), (.030, .050), (.022, .038)], .05)   # from the shoulder to the jaw
        B.sweep([V(.045, .76, 1.06), V(.045, .87, 1.215), V(.044, 1.00, 1.36), V(.050, 1.10, 1.49)], [(.050, .055), (.044, .048), (.038, .042), (.030, .034)], .075)  # along the windpipe
        B.sweep([V(.105, .70, 1.12), V(.082, .82, 1.255), V(.068, .95, 1.40), V(.062, 1.07, 1.53)], [(.062, .085), (.056, .074), (.046, .060), (.034, .044)], .09)   # between the two; the groove for the vein stays shallow

    # ------------------------------------------------------------------ fore quarter
    def fore(self) -> None:
        J, B = self.M, self.B
        top, sh, el, ca, fe = J["scapula"], J["shoulder"], J["elbow"], J["carpus"], J["fetlock_f"]
        B.sweep([top + V(.02, 0, -.02), lerp(top, sh, .5) + V(.035, .01, 0), sh + V(0, -.01, .02)], [(.050, .085), (.062, .115), (.066, .100)], .08, caps=(.05, .06))
        B.sweep([top + V(.062, .01, -.07), lerp(top, sh, .5) + V(.082, .015, 0), sh + V(.040, -.01, .07)], [(.014, .014), (.016, .016), (.014, .014)], .04)   # spine of the shoulder blade
        B.sweep([top + V(.050, .055, -.10), lerp(top, sh, .62) + V(.060, .065, .02)], [(.020, .030), (.022, .034)], .05)                                        # muscle before it
        B.blob(sh + V(.022, .012, .002), (.048, .050, .062), .06)                                                                                               # point of the shoulder
        B.sweep([V(.170, .235, 1.225), V(.205, .335, 1.06), V(.215, .425, .935), el + V(.012, -.03, .03)],
                [(.040, .080), (.052, .110), (.052, .085), (.034, .050)], .07)                                                                                   # triceps
        B.sweep([V(.200, .42, 1.13), V(.222, .52, .985)], [(.028, .040), (.024, .034)], .05)                                                                    # deltoid
        B.sweep([sh + V(0, -.02, -.02), el + V(0, .02, .02)], [(.060, .075), (.058, .070)], .06)                                                                # upper arm
        B.sweep([V(.085, .735, 1.06), V(.090, .725, .955), V(.105, .62, .865), V(.120, .50, .835)], [(.070, .055), (.072, .062), (.060, .060), (.045, .045)], .045)   # breast
        B.blob(el + V(.006, -.058, .030), (.024, .028, .040), .035)                                                                                             # point of the elbow
        B.sweep([el + V(0, .006, .02), lerp(el, ca, .22) + V(.003, .004, 0), lerp(el, ca, .5) + V(.001, .002, 0), lerp(el, ca, .78), ca + V(0, .002, .05)],
                [(.066, .094), (.063, .087), (.050, .065), (.040, .049), (.042, .046)], .05)                                                                    # forearm
        B.sweep([lerp(el, ca, .08) + V(.018, .050, 0), lerp(el, ca, .32) + V(.018, .045, 0), lerp(el, ca, .62) + V(.010, .030, 0)],
                [(.026, .028), (.026, .028), (.014, .016)], .03)                                                                                                 # extensors
        B.sweep([lerp(el, ca, .12) + V(.024, -.045, 0), lerp(el, ca, .42) + V(.014, -.034, 0), lerp(el, ca, .72) + V(.006, -.022, 0)],
                [(.020, .024), (.018, .020), (.010, .012)], .025)                                                                                                # flexors
        B.blob(lerp(el, ca, .52) + V(-.040, -.016, 0), (.006, .014, .026), .006)                                                                                # chestnut
        B.blob(ca + V(0, .004, .006), (.053, .049, .066), .026, n=2.6)                                                                                          # knee
        B.blob(ca + V(0, .030, .022), (.036, .014, .020), .014)
        B.blob(ca + V(0, .030, -.022), (.034, .013, .018), .014)
        B.blob(ca + V(.006, -.048, .020), (.017, .020, .034), .020)                                                                                             # the bone at the back of it
        self._cannon(ca + V(0, .002, -.03), fe, .0300, .054)
        self._foot(fe, J["pastern_f"], J["hoof_f"], 1.0, 0)

    # ------------------------------------------------------------------ hind quarter
    def hind(self) -> None:
        J, B = self.M, self.B
        hook, pin, hip, st, hk, po, fe = J["hook"], J["pin"], J["hip"], J["stifle"], J["hock"], J["hock_point"], J["fetlock_h"]
        B.blob(hook + V(.006, 0, 0), (.026, .046, .034), .060, along=(0, .8, .6))
        B.blob(pin, (.034, .040, .045), .050)
        B.sweep([V(.135, -.24, 1.375), V(.140, -.42, 1.400), V(.165, -.58, 1.330), V(.180, -.66, 1.22)], [(.070, .075), (.092, .098), (.082, .110), (.060, .095)], .075)   # croup
        B.sweep([pin + V(.012, .012, -.02), V(.178, -.725, 1.06), V(.192, -.640, .895), V(.182, -.600, .77)],
                [(.058, .070), (.076, .100), (.064, .098), (.042, .068)], .07)                                                                                                # hamstrings
        B.sweep([V(.115, -.765, 1.17), V(.135, -.755, 1.00), V(.150, -.690, .84), V(.160, -.650, .765)], [(.044, .044), (.052, .056), (.046, .056), (.026, .036)], .06)     # the inner of them
        B.sweep([V(.235, -.655, 1.10), V(.245, -.590, .96), V(.225, -.535, .84)], [(.022, .050), (.024, .056), (.014, .040)], .04)                                          # biceps, a furrow behind it
        B.sweep([hook + V(-.018, .010, -.09), V(.228, -.335, 1.07), st + V(.010, .012, .045)], [(.046, .078), (.058, .100), (.046, .062)], .070)                             # quadriceps
        B.sweep([hip + V(.02, 0, 0), lerp(hip, st, .5) + V(.012, 0, 0), st + V(0, -.02, 0)], [(.090, .130), (.092, .150), (.058, .085)], .07)
        B.blob(st + V(.008, .036, .012), (.030, .024, .042), .030)                                                                                                          # kneecap
        B.sweep([st + V(-.015, .020, .10), st + V(-.030, .120, .095), st + V(-.045, .235, .055)], [(.022, .085), (.014, .055), (.008, .028)], .09)                            # flank fold
        B.sweep([st + V(0, .010, .01), lerp(st, hk, .25) + V(.004, .006, 0), lerp(st, hk, .52) + V(.002, .006, 0), lerp(st, hk, .80), hk + V(0, .012, .045)],
                [(.066, .100), (.066, .098), (.054, .072), (.040, .049), (.040, .048)], .05)                                                                                 # gaskin
        B.sweep([lerp(st, hk, .10) + V(.026, .040, 0), lerp(st, hk, .40) + V(.022, .036, 0), lerp(st, hk, .70) + V(.010, .026, 0)], [(.026, .030), (.026, .030), (.012, .015)], .028)
        calf = V(.186, -.545, .815)
        B.sweep([calf, V(.180, -.655, .755), V(.170, -.745, .715), po + V(0, .006, .006)], [(.040, .060), (.026, .040), (.015, .021), (.018, .020)], .03)                    # calf and heel string
        B.sweep([V(.180, -.60, .760), V(.170, -.690, .690), hk + V(0, -.040, .055)], [(.016, .050), (.0095, .036), (.012, .022)], .014)                                       # skin between string and shin
        B.blob(hk + V(0, .006, .002), (.050, .060, .066), .026, n=2.5)
        B.blob(hk + V(-.026, .026, -.018), (.020, .024, .030), .018)
        B.sweep([hk + V(0, -.018, -.035), hk + V(0, -.052, .012), po], [(.028, .030), (.024, .026), (.021, .022)], .020)                                                      # heel bone
        self._cannon(hk + V(0, -.006, -.035), fe, .0310, .056)
        self._foot(fe, J["pastern_h"], J["hoof_h"], .95, 1)
        B.blob(V(.045, -.44, .880), (.050, .080, .050), .06)                                                                                                                 # udder
        B.sweep([V(.055, -.405, .845), V(.060, -.400, .815)], [(.015, .015), (.009, .009)], .02)

    def _cannon(self, a, b, r, off) -> None:
        B = self.B
        B.sweep([a, lerp(a, b, .45), lerp(a, b, .92)], [(r * 1.12, r * 1.15), (r * .92, r), (r * 1.15, r * 1.10)], .020)
        t = (b - a) / np.linalg.norm(b - a)
        back = np.cross(t, V(1, 0, 0))
        back = back if back[1] < 0 else -back
        B.sweep([lerp(a, b, .02) + back * off * .92, lerp(a, b, .5) + back * off * .96, lerp(a, b, 1.0) + back * off], [(.0190, .017), (.0175, .016), (.022, .020)], .016)   # tendons
        for s in (-1, 1):
            B.sweep([lerp(a, b, .05) + back * off * .50 + V(s * .015, 0, 0), lerp(a, b, .62) + back * off * .48 + V(s * .013, 0, 0), lerp(a, b, 1.0) + back * off * .46 + V(s * .010, 0, 0)],
                    [(.0095, .015), (.0085, .013), (.014, .018)], .024)      # splint bones

    def _foot(self, fe, pa, ho, size, hindleg) -> None:
        B = self.B
        B.blob(fe + V(0, .004, .002), (.045, .045, .050), .026)
        for s in (-1, 1):
            B.blob(fe + V(s * .017, -.034, -.004), (.018, .017, .026), .016)
        d = pa - fe
        B.sweep([fe + d * .15, fe + d * .55, pa + V(0, 0, .012)], [(.0370, .0400), (.0365, .0380), (.0430, .0440)], .034)                                                         # pastern
        B.sweep([fe + d * .30 + V(0, -.028, -.012), pa + V(0, -.040, .000)], [(.020, .016), (.028, .020)], .028)
        # hoof: a cone cut flat, toe forward, wall flaring to the ground
        c = V(pa[0], ho[1], 0.0)
        w, L = .076 * size, (.088 if not hindleg else .086) * size
        B.sweep([c + V(0, .002, -.03), c + V(0, 0, .002), c + V(0, -.012, .040), c + V(0, -.028, .078)],
                [(w * 1.06, L * 1.10, L * .92, 2.1, 2.7), (w, L, L * .88, 2.1, 2.7), (w * .90, L * .82, L * .80, 2.1, 2.6), (w * .76, L * .60, L * .70, 2.1, 2.4)],
                .010, across=(1, 0, 0), caps=(.004, .010))
        B.sweep([c + V(0, -L * .98, -.03), c + V(0, -L * .90, .012)], [(.013, .020), (.006, .012)], .010, CARVE)                                                                     # cleft of the heels
        z = pa[2] - .004
        B.sweep([V(pa[0], c[1] - .034, z - .010), V(pa[0], c[1] - .028, z + .004)], [(w * .84, L * .70, L * .76, 2.1, 2.4), (w * .78, L * .60, L * .70, 2.1, 2.4)], .010, caps=(.006, .008))   # coronet

    # ------------------------------------------------------------------ head
    def head(self) -> None:
        h, F, B = self.m["head"], self.HM, self.B
        sec = np.array(h["sections"], float)
        s = np.linspace(sec[0, 0], sec[-1, 0], 30)
        c = [_smooth(sec[:, 0], sec[:, i], s) for i in range(1, 6)]
        mid = [(c[0][i] + c[1][i]) * .5 for i in range(len(s))]
        B.sweep([F(s[i], 0, mid[i]) for i in range(len(s))], [(c[2][i], c[0][i] - mid[i], mid[i] - c[1][i], c[3][i], c[4][i]) for i in range(len(s))], .045, caps=(.05, .014))
        q = lambda *a: [F(*p) for p in a]
        B.blob(F(.120, .070, -.105), (.030, .078, .080), .040, along=F.s)                                                                                         # chewing muscle
        B.sweep(q((.055, .066, -.055), (.050, .064, -.125), (.085, .058, -.185), (.150, .048, -.205), (.230, .038, -.186), (.330, .026, -.138), (.430, .020, -.104)),
                [(.016, .024), (.016, .024), (.016, .026), (.016, .024), (.014, .020), (.012, .016), (.012, .014)], .026)                                          # lower jaw
        B.sweep(q((.095, 0, -.170), (.170, 0, -.196), (.260, 0, -.175), (.360, 0, -.128)), [(.026, .040), (.028, .040), (.022, .034), (.012, .022)], .022, CARVE)     # hollow between the jaws
        B.sweep(q((.120, .098, -.004), (.190, .101, -.012), (.260, .091, -.022), (.330, .073, -.026), (.372, .062, -.026)),
                [(.008, .011), (.009, .011), (.009, .010), (.007, .009), (.004, .006)], .030)                                                                       # the ridge of the cheek
        B.sweep(q((.155, .066, .064), (.185, .086, .064), (.215, .091, .056), (.240, .083, .046)), [(.010, .010), (.011, .009), (.010, .009), (.007, .008)], .035)   # brow
        B.blob(F(.128, .072, .052), (.017, .026, .017), .022, CARVE, along=F.s)                                                                                      # hollow above an old eye
        B.sweep(q((.255, .088, .012), (.320, .072, .008)), [(.013, .026), (.008, .020)], .030, CARVE)                                                                 # below and before the eye
        B.sweep(q((.200, .0, .080), (.330, .0, .058), (.450, .0, .036)), [(.040, .012), (.034, .012), (.026, .011)], .035)                                             # bridge of the nose
        B.sweep(q((.300, .040, .030), (.380, .034, .012), (.440, .034, -.004)), [(.010, .012), (.010, .013), (.010, .012)], .014)
        B.blob(F(.535, .040, -.020), (.018, .040, .030), .020, along=F.s)                                                                                             # wing of the nostril
        B.sweep(q((.502, .036, .012), (.535, .046, .010), (.568, .046, -.008), (.580, .038, -.028)), [(.008, .009), (.0085, .009), (.0085, .009), (.007, .008)], .010)
        B.sweep(q((.512, .054, -.002), (.542, .058, -.012), (.560, .050, -.030)), [(.020, .0085), (.024, .0125), (.016, .0075)], .008, CARVE, across=F.u)               # nostril
        B.sweep(q((.540, .046, -.014), (.500, .034, -.012)), [(.010, .012), (.006, .007)], .006, CARVE)
        B.blob(F(.585, .000, -.040), (.040, .034, .030), .022, along=F.s)                                                                                             # upper lip
        B.sweep(q((.480, .043, -.052), (.530, .044, -.058), (.575, .034, -.064)), [(.010, .017), (.012, .018), (.012, .014)], .016)
        B.sweep(q((.490, .032, -.092), (.545, .028, -.096), (.585, .012, -.094)), [(.014, .013), (.015, .014), (.014, .012)], .014)                                    # lower lip, it hangs
        B.blob(F(.552, .000, -.110), (.026, .030, .018), .018, along=F.s)                                                                                             # chin
        lips = q((.462, .052, -.076), (.500, .053, -.079), (.545, .049, -.082), (.580, .038, -.083), (.606, .018, -.082), (.612, .0, -.082))
        for a, b in zip(lips[:-1], lips[1:]):
            for t in np.linspace(0, 1, 11)[:10]:
                B.blob(lerp(a, b, t), (.016, .016, .0030), .003, CARVE, along=F.s)
        for path, r in ((((.300, .078, -.060), (.345, .066, -.030), (.395, .054, -.012)), .0040), (((.330, .068, -.055), (.375, .057, -.045), (.430, .050, -.036)), .0034)):
            B.sweep(q(*path), [(r, r)] * 3, .006)                                                                                                                    # veins
        self._eye_m()
        self._ear_m(h["ear"])

    def _eye_m(self) -> None:
        """`_eye` of the goat with the numbers of a horse; the pupil's axes come from there."""
        F, B, u = self.HM, self.B, self.unit
        super_b, self.B = self.B, Body()
        self._eye()
        self.B = super_b
        c, R, out = self.eye_c * u, self.eye_r * u, self.eye_out
        along, up, _ = self.eye_axes
        B.blob(c, (R * 1.30, R * 1.38, R * 1.26), .020, along=along, across=out)
        w = R * self.m["head"]["eye_open"]
        B.sweep([c + out * R * .55, c + out * R * 1.9], [(R * 1.02, w, w * .90, 1.7, 1.9), (R * 1.18, w * 1.25, w * 1.15, 1.7, 1.9)], .006, CARVE, across=along)
        B.blob(c, (R * 1.045,) * 3, .0016, CARVE)
        B.sweep([c + along * R * -1.25 + up * R * .62 + out * R * .72, c + up * R * 1.02 + out * R * .80, c + along * R * 1.15 + up * R * .55 + out * R * .62],
                [(.0040, .0040), (.0060, .0050), (.0035, .0035)], .008)                                                                                               # fold of the upper lid
        B.sweep([c + along * R * -1.1 - up * R * .95 + out * R * .62, c - up * R * 1.12 + out * R * .68, c + along * R * 1.1 - up * R * .70 + out * R * .60], [(.0030, .0032)] * 3, .008)
        del F

    def _ear_m(self, e: dict) -> None:
        super_b, self.B = self.B, Body()
        self._ear(self.r["head"]["ear"])                                             # sets ear_path, ear_open and ear_side in units
        self.B = super_b
        B, path, side, open_ = self.B, [p * self.unit for p in self.ear_path], self.ear_side, self.ear_open
        n = len(e["path"])
        t0, t = np.linspace(0, 1, n), np.linspace(0, 1, 12)
        wid, cup = (_smooth(t0, np.array(e[k], float), t) for k in ("half_width", "cup"))
        th = e["thick"]
        B.sweep(path, [(wid[i], cup[i] + th, cup[i] + th) for i in range(12)], .018, across=side, caps=(.014, .006))
        inner = [p + open_ * (cup[i] * 1.05 + th) for i, p in enumerate(path)]
        B.sweep(inner[2:], [(max(wid[i] - th * .8, .002), max(cup[i] * 1.55, .002), max(cup[i] * 1.55, .002)) for i in range(2, 12)], .004, CARVE, across=side, caps=(.020, .004))

    # ------------------------------------------------------------------ what hangs from her
    hair_bones = ("Mane1", "Mane2", "Mane3", "Forelock", "TailHair1", "TailHair2", "TailHair3")

    def crest(self) -> np.ndarray:
        """The line the mane grows from, withers to poll, in metres."""
        n = self.m["neck"]
        way = np.array((n[-1][0] - n[0][0], n[-1][1] - n[0][1]))
        up = np.array((-way[1], way[0])) / np.linalg.norm(way)
        pts = np.array([(0, a[0] + up[0] * (a[3] + .02), a[1] + up[1] * (a[3] + .02)) for a in n])
        q, s = np.linspace(0, 1, 60), np.linspace(0, 1, len(pts))
        return np.stack([np.interp(q, s, pts[:, k]) for k in range(3)], 1)

    def chin(self) -> np.ndarray:
        """Under the jaw, where the halter is tied."""
        return self.HM(.392, 0, -.150)

    def own_bones(self, b: dict) -> dict:
        u, c, out = 1 / self.unit, self.crest(), {}
        for i, (at, par) in enumerate(((.28, "Neck1"), (.58, "Neck2"), (.88, "Neck3"))):
            p = c[int(at * 59)]
            out[f"Mane{i + 1}"] = (p * u, (p + V(-.06, 0, -.25)) * u, par)
        out["Forelock"] = (self.HM(.0, 0, .085) * u, self.HM(.18, 0, .11) * u, "Head")
        t, par = b["Tail3"][1] * self.unit, "Tail3"
        for i in range(3):
            q = t + V(0, -.012, -.20)
            out[f"TailHair{i + 1}"] = (t * u, q * u, par)
            t, par = q, f"TailHair{i + 1}"
        out["Beard"] = (self.chin() * u, (self.chin() + V(0, 0, -.5)) * u, "Head")                # the halter's end
        return out

    def build(self) -> Body:
        self.trunk()
        self.neck()
        self.fore()
        self.hind()
        self.head()
        t = self.m["tail_body"]
        self.B.sweep([V(0, a[0], a[1]) for a in t], [(a[2], a[3]) for a in t], .05)
        return self.B


def fine(A: Horse, h: float):
    """The fine mesh in metres, with the steps of the sweeps rubbed out where she is one smooth hide; eyes, nostrils, lips and hooves stay."""
    P, F = mesh.fine(A, h, 3)
    u = A.unit
    q = np.stack((np.abs(P[:, 0]), P[:, 1], P[:, 2]), 1)
    H = A.HM.inv(q * u)
    step = lambda a, b, x: np.clip((x - a) / (b - a), 0, 1)
    near = (H[:, 0] > -.10) & (H[:, 2] > -.26) & (q[:, 1] * u > 1.0)
    eye = step(1.75, 1.35, np.linalg.norm(q - A.eye_c, axis=1) / A.eye_r)                                       # 1: untouched
    nose = step(.42, .48, H[:, 0]) * near
    ear = step(.062, .050, np.min(np.linalg.norm(q[:, None] - np.array(A.ear_path)[None], axis=2), 1) * u)
    z = q[:, 2] * u
    hoof = step(.092, .080, z)
    cheek = near * step(.02, .06, H[:, 0]) * step(.42, .34, H[:, 0]) * step(.02, -.02, H[:, 2])
    trunk = step(.98, 1.12, z) * (1 - near) + step(1.12, .98, z) * step(.40, .30, q[:, 1] * u) * step(-.36, -.26, q[:, 1] * u) * step(.60, .72, z)
    W = mesh.adjacency(F, len(P))
    for reach, free in ((.004, 1 - np.maximum.reduce([eye, nose * .7, hoof])), (.0095, 1 - np.maximum.reduce([eye, nose, ear, hoof])), (.019, np.clip(np.maximum(trunk, cheek * .75) - eye - ear, 0, 1))):
        n, Q = max(1, int(round((reach / (h * u)) ** 2 * 4))), P
        for _ in range(n):
            Q = Q + (W @ Q - Q) * (.5 * free)[:, None]
        lost = P - Q                                                                # give back what the thin parts lost as a whole
        for _ in range(n):
            lost = lost + (W @ lost - lost) * .5
        P = Q + lost
    P[:, 2] = np.maximum(P[:, 2], 0.0)
    return P * u, F
