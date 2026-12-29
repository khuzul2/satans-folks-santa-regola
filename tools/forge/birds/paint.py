"""The one sheet of a bird: its left half laid flat and covered in painted feathers, strips of single feathers for the cards, and beak, scales,
claws and eyes. Everything is drawn at its real size from a height, so light finds the edge of every feather."""
from __future__ import annotations

import math

import numpy as np
from numba import njit, prange
from scipy import ndimage
from scipy.spatial import cKDTree

from form import Form
from plumage import SHEET, SOLID

N = 1024


def rgb(h: str) -> np.ndarray:
    return np.array([int(h[i:i + 2], 16) for i in (1, 3, 5)]) / 255.0


@njit(cache=True)
def _raster(tri, uv, size, out_t, out_b):
    for f in range(len(uv)):
        x0, y0 = uv[f, 0]
        x1, y1 = uv[f, 1]
        x2, y2 = uv[f, 2]
        d = (y1 - y2) * (x0 - x2) + (x2 - x1) * (y0 - y2)
        if abs(d) < 1e-12:
            continue
        for j in range(max(int(min(y0, y1, y2)) - 1, 0), min(int(max(y0, y1, y2)) + 2, size)):
            for i in range(max(int(min(x0, x1, x2)) - 1, 0), min(int(max(x0, x1, x2)) + 2, size)):
                a = ((y1 - y2) * (i + .5 - x2) + (x2 - x1) * (j + .5 - y2)) / d
                b = ((y2 - y0) * (i + .5 - x2) + (x0 - x2) * (j + .5 - y2)) / d
                c = 1 - a - b
                if a < -.02 or b < -.02 or c < -.02:
                    continue
                out_t[j, i] = f
                out_b[j, i, 0], out_b[j, i, 1], out_b[j, i, 2] = a, b, c


@njit(parallel=True, cache=True)
def _lay(P, near, R, D, S, L, W, shape, seed, out):
    """For every place the topmost of the feathers near it: the one that reaches it with its farthest part. out: height, along, across, which, edge."""
    for i in prange(len(P)):
        best = -1.0
        for m in range(near.shape[1]):
            k = near[i, m]
            dx, dy, dz = P[i, 0] - R[k, 0], P[i, 1] - R[k, 1], P[i, 2] - R[k, 2]
            a = (dx * D[k, 0] + dy * D[k, 1] + dz * D[k, 2]) / L[k]
            if a < 0 or a > 1:
                continue
            b = (dx * S[k, 0] + dy * S[k, 1] + dz * S[k, 2]) / (W[k] * .5)
            q = shape[k]
            half = min(1.0, a / .25 + .45) * max(1 - max((a - (1 - q)) / q, 0.0) ** 2.2, 0.0) ** .5
            half *= 1 + .06 * math.sin(a * 31 + seed[k] * 40) * (a > .5)
            e = half - abs(b)
            if e < 0:
                continue
            if a > best:
                best = a
                out[i, 0] = a * L[k]
                out[i, 1], out[i, 2], out[i, 3] = a, b / max(half, 1e-3), k
                out[i, 4] = min(e * W[k] * .5, (1 - a) * L[k])


def noise(shape, cells, rng, octaves=3):
    out, amp = np.zeros(shape), 1.0
    for o in range(octaves):
        c = tuple(max(int(x * 2 ** o), 1) for x in cells)
        g = rng.normal(size=(c[0] + 3, c[1] + 3))
        yy = np.linspace(0, c[0], shape[0])
        xx = np.linspace(0, c[1], shape[1])
        out += amp * ndimage.map_coordinates(g, np.meshgrid(yy + 1, xx + 1, indexing="ij"), order=3, mode="nearest")
        amp *= .5
    return out / 1.4


class Sheet:
    def __init__(self, F: Form, q, t, uv, rng) -> None:
        self.F, self.rng = F, rng
        self.c = F.r["coat"]
        self.albedo = np.zeros((N, N, 3)) + rgb(self.c["body"])
        self.alpha = np.ones((N, N))
        self.height = np.zeros((N, N))                                             # metres
        self.texel = np.full((N, N, 2), 2.0e-4)                                    # metres a texel, along u and v
        self.rough = np.full((N, N), self.c["rough"])
        self.ao = np.ones((N, N))
        self.seen = np.zeros((N, N), bool)
        self.body(q, t, uv)
        self.strips()
        self.solids()

    # -- the body -----------------------------------------------------------------------------------------------------------------------------
    def body(self, q, t, uv) -> None:
        F, rng = self.F, self.rng
        x0, y0, w, h = SOLID["body"]
        px = np.stack((x0 + 3 + uv[..., 0] * (w - 6), y0 + 3 + (1 - uv[..., 1]) * (h - 6)), -1)
        self.body_uv = np.stack((px[..., 0] / N, 1 - px[..., 1] / N), -1)
        T, B = np.full((N, N), -1), np.zeros((N, N, 3))
        _raster(t, px, N, T, B)
        on = T >= 0
        f, b = T[on], B[on]
        P = (q[t[f]] * b[..., None]).sum(1)
        # how large a texel is, from each triangle's own map
        e1, e2 = q[t[:, 1]] - q[t[:, 0]], q[t[:, 2]] - q[t[:, 0]]
        d1, d2 = px[:, 1] - px[:, 0], px[:, 2] - px[:, 0]
        det = d1[:, 0] * d2[:, 1] - d2[:, 0] * d1[:, 1]
        det = np.where(np.abs(det) < 1e-9, 1e-9, det)
        du = (e1 * d2[:, 1:2] - e2 * d1[:, 1:2]) / det[:, None]
        dv = (e2 * d1[:, 0:1] - e1 * d2[:, 0:1]) / det[:, None]
        self.texel[on] = np.stack((np.linalg.norm(du, axis=1), np.linalg.norm(dv, axis=1)), 1)[f]
        # roots, denser where feathers are small
        v, ff = F.fine_v, F.fine_f
        c = v[ff].mean(1)
        area = .5 * np.linalg.norm(np.cross(v[ff[:, 1]] - v[ff[:, 0]], v[ff[:, 2]] - v[ff[:, 0]]), axis=1)
        reg = F.region(c)
        ln = sum(reg[k] * s[0] for k, s in F.r["feathers"].items())
        wd = sum(reg[k] * s[1] for k, s in F.r["feathers"].items())
        p = area / (.26 * ln * .52 * wd)
        n = int(p.sum())
        i = rng.choice(len(ff), size=n, p=p / p.sum())
        a = rng.uniform(size=(n, 2))
        a = np.where(a.sum(1, keepdims=True) > 1, 1 - a, a)
        R = v[ff[i, 0]] + a[:, :1] * (v[ff[i, 1]] - v[ff[i, 0]]) + a[:, 1:] * (v[ff[i, 2]] - v[ff[i, 0]])
        Nn = F.normal(R)
        D = F.flow(R, Nn)
        L, W = ln[i] * rng.uniform(.82, 1.18, n), wd[i] * rng.uniform(.85, 1.2, n)
        R = R - D * L[:, None] * .35
        m = np.tile(R, (2, 1)) * np.repeat(((1.0, 1, 1), (-1.0, 1, 1)), n, 0)       # those of the other half reach over the middle
        ang = rng.normal(0, .12, n)
        Sd = np.cross(Nn, D)
        D, Sd = D * np.cos(ang)[:, None] + Sd * np.sin(ang)[:, None], Sd * np.cos(ang)[:, None] - D * np.sin(ang)[:, None]
        D2, S2 = np.r_[D, D * (-1, 1, 1)], np.r_[Sd, Sd * (-1, 1, 1)]
        L2, W2 = np.r_[L, L], np.r_[W, W]
        long = np.r_[reg["throat"][i], reg["throat"][i]]
        shape = .42 + .45 * long
        seed = rng.uniform(size=2 * n)
        mid = m + D2 * L2[:, None] * .62
        k = min(42, len(mid))
        near = cKDTree(mid).query(P, k=k)[1]
        out = np.zeros((len(P), 5))
        out[:, 3] = -1
        _lay(P, near.astype(np.int64), m, D2, S2, L2, W2, shape, seed, out)
        have = out[:, 3] >= 0
        k = np.maximum(out[:, 3].astype(int), 0)
        a, b = out[:, 1], out[:, 2]
        barb = np.sin((out[:, 0] * .8 - np.abs(b) * W2[k] * .5) / .0011 * math.pi + seed[k] * 9)
        split = (np.sin(b * 9 + seed[k] * 50) * np.sin(a * 13 + seed[k] * 70) > .82) * (a > .55)
        self.height[on] = np.where(have, out[:, 0] * .085 - np.abs(b) ** 2 * W2[k] * .035 + barb * 1.1e-5 - split * 1.2e-4, 0)
        base, edge = rgb(self.c["body"]), rgb(self.c["edge"])
        P_reg = F.region(P)
        base = self.pattern(P, P_reg, a, b, out[:, 0], seed[k], base, edge)
        tone = 1 + (seed[k] - .5) * 2 * self.c["spread"]
        rim = np.exp(-out[:, 4] / .0010)
        col = base * (tone * (1 + .07 * barb))[:, None]
        col = col + (edge - col) * (rim * .55 * self.c.get("rim", 1.0))[:, None]
        col *= (1 - .35 * split)[:, None]
        self.albedo[on] = np.where(have[:, None], col, base * .7)
        self.rough[on] = self.c["rough"] + .12 * (1 - rim) * (np.abs(b)) + .05 * barb
        self.seen[on] = True
        self.shade(on, 9)
        self.eye_ring(P, on)

    def pattern(self, P, reg, a, b, along, seed, base, edge) -> np.ndarray:
        """Colours by region and, for hens, dark bars and pale shafts."""
        c = self.c
        out = np.tile(base, (len(P), 1))
        for k, h in c.get("regions", {}).items():
            out += (rgb(h) - base) * reg[k][:, None]
        q = c.get("bars")
        if q:
            m = (reg["back"] + reg["breast"] * q.get("breast", .4))[:, None]
            bar = .5 + .5 * np.sin(along / q["pitch"] * 2 * math.pi + np.abs(b) * 1.4)
            out = out * (1 - m * (q["depth"] * np.clip(bar * 1.6 - .5, 0, 1))[:, None])
            tip = np.clip((a - .80) / .1, 0, 1) * q.get("lace", 0)
            out = out * (1 - (tip * (reg["neck"] * .2 + reg["breast"]))[:, None])
        return out

    def eye_ring(self, P, on) -> None:
        q = self.F.r["eye"]
        at = np.array(q["at"], float)
        at[0] = self.F.side(at[1], at[2])
        e = np.linalg.norm(P - at, axis=1) / q["r"]
        ring = np.clip(1.9 - e, 0, 1)
        self.albedo[on] = self.albedo[on] * (1 - .6 * ring[:, None]) + rgb(self.c.get("lid", "#0c0b0c")) * .6 * ring[:, None]
        self.height[on] *= 1 - ring * .9

    def shade(self, on, r) -> None:
        """Hollows: what lies lower than its surroundings."""
        w = ndimage.gaussian_filter(on.astype(float), r)
        m = ndimage.gaussian_filter(np.where(on, self.height, 0), r) / np.maximum(w, 1e-3)
        d = (m - self.height) / .0011
        self.ao = np.where(on, np.minimum(self.ao, 1 - .55 * np.clip(d, 0, 1)), self.ao)

    # -- single feathers ----------------------------------------------------------------------------------------------------------------------
    def strips(self) -> None:
        r = self.F.r
        w = r["wing"]
        size = {"primary": (max(w["primaries"]["length"]), max(w["primaries"]["width"])), "secondary": (max(w["secondaries"]["length"]), max(w["secondaries"]["width"])),
                "tail": (max(r["tail"]["length"]), max(r["tail"]["width"])), "covert": (.07, .036), "contour": (r["feathers"]["back"][0], r["feathers"]["back"][1] * 1.4),
                "hackle": (r["feathers"]["throat"][0], r["feathers"]["throat"][1] * 1.3)}
        for kind, (x, y, wd, hg, n) in SHEET.items():
            for i in range(n):
                if kind == "contour":
                    X, Y, w1, h1 = x + i % 2 * 144, y + i // 2 * 144, 144, 144
                elif kind == "hackle":
                    X, Y, w1, h1 = x, y + i * 24, wd, 24
                elif kind == "covert":
                    X, Y, w1, h1 = x + i * 256, y, 256, hg
                else:
                    X, Y, w1, h1 = x, y, wd, hg
                self.feather(kind, X, Y, w1, h1, *size[kind])

    def feather(self, kind, X, Y, w, h, length, width) -> None:
        rng, c = self.rng, self.c
        t, s = np.meshgrid((np.arange(w) + .5) / w, 1 - (np.arange(h) + .5) / h * 2)     # t along, s across: +1 the leading edge, up in the sheet
        tip = {"primary": .20, "secondary": .13, "tail": .15, "covert": .34, "contour": .62, "hackle": .80}[kind]
        lead = np.ones_like(t)
        trail = np.ones_like(t)
        round_ = np.sqrt(np.clip(1 - np.clip((t - (1 - tip)) / tip, 0, 1) ** 2.1, 0, 1))
        if kind == "primary":                                                      # narrow in front of the shaft and cut back towards the tip: fingers
            shaft = .42
            lead = 1 - .30 * np.clip((t - .42) / .2, 0, 1)
            trail = 1 - .36 * np.clip((t - .50) / .2, 0, 1)
        elif kind == "secondary":
            shaft = .34
        elif kind == "tail":
            shaft = .10
        else:
            shaft = 0.0
        root = np.clip(t / .06 + .12, 0, 1) if kind in ("primary", "secondary", "tail") else np.clip(t / .16 + .25, 0, 1)
        up = (1 - shaft) * lead * round_ * root
        dn = (1 + shaft) * trail * round_ * root
        q = np.where(s > shaft, (s - shaft) / np.maximum(up, 1e-3), (shaft - s) / np.maximum(dn, 1e-3))      # 0 at the shaft, 1 at the edge
        tx, ty = length / w, width / h
        # barbs run from the shaft outwards and forwards; here and there they part
        along = t * length - np.abs(s - shaft) * width * .5 * 1.05
        ragged = {"primary": .05, "secondary": .06, "tail": .07, "covert": .10, "contour": .22, "hackle": .16}[kind]
        fine = noise((1, 4096), (1, 700), rng, 2)[0]
        part = noise((1, 4096), (1, {"contour": 26, "hackle": 30, "covert": 34}.get(kind, 46)), rng, 2)[0]
        side = np.where(s > shaft, 0, 1700)
        at = (np.clip(along / length * .5 + .1, 0, .58) * 4095 + side).astype(int) % 4096
        cut = np.clip((part[at] - 1.45) * 2.2, 0, 1) * np.clip((q - .35) * 2, 0, 1)
        edge = 1 - ragged * (.5 + .5 * np.clip(fine[at], -1, 1)) - cut * .8
        a = np.clip((edge - q) * np.maximum(np.where(s > shaft, up, dn), .05) * h * .5 + .5, 0, 1)
        if kind in ("contour", "hackle"):                                          # loose barbs at the end
            loose = np.clip((t - .50) / .45, 0, 1)
            a *= np.clip(1.25 - loose * (.55 + .65 * np.clip(fine[at] + .2, 0, 1)) * np.clip(q * 1.4, 0, 1), 0, 1)
        barb = np.sin(along / .0013 * 2 * math.pi)
        quill = np.exp(-((s - shaft) * width * .5 / (.0011 * (1.25 - t))) ** 2) * (kind != "contour" and kind != "hackle") * (t < .98)
        H = -q ** 2 * width * .035 + barb * 1.6e-5 + quill * .0006 * (1.1 - t) - cut * .0005
        base = rgb(c["wing"] if kind in ("primary", "secondary", "tail", "covert") else c.get("card", c["body"]))
        e = rgb(c["edge"])
        col = np.tile(base, (h, w, 1)) * (1 + .10 * barb + .10 * fine[at])[..., None]
        bars = c.get("wing_bars")
        if bars and kind != "hackle":
            wob = noise((h, w), (3, 14), rng)
            b = np.clip(np.sin((t * length + wob * bars.get("wave", .003) + q * .004) / bars["pitch"] * 2 * math.pi) * 1.8 - .2, 0, 1)
            col *= (1 - bars["depth"] * b)[..., None]
        rim = np.clip((q - .72) / .28, 0, 1) ** 1.5 * c.get("rim", 1.0)
        col += (e - col) * (rim * .5)[..., None]
        col += (rgb(c.get("quill", c["edge"])) - col) * (quill * .7)[..., None]
        box = (slice(Y, Y + h), slice(X, X + w))
        self.albedo[box], self.alpha[box], self.height[box] = col, a, H
        self.texel[box] = (tx, ty)
        self.rough[box] = c["rough"] - .06 + .10 * q + .04 * barb
        self.ao[box] = np.clip(.42 + t / (.42 if kind in ("covert", "contour", "hackle") else .30), 0, 1) if kind not in ("hackle",) else np.clip(.6 + t, 0, 1)
        self.seen[box] = True

    # -- horn, scales, eyes ---------------------------------------------------------------------------------------------------------------------
    def solids(self) -> None:
        r, c, rng = self.F.r, self.c, self.rng

        def put(kind, col, H, tex, rough, ao=1.0):
            x, y, w, h = SOLID[kind]
            box = (slice(y, y + h), slice(x, x + w))
            self.albedo[box], self.height[box], self.texel[box], self.rough[box], self.ao[box], self.alpha[box] = col, H, tex, rough, ao, 1
            self.seen[box] = True
        q = r["beak"]
        for kind in ("beak", "beak_low"):
            x, y, w, h = SOLID[kind]
            t, s = np.meshgrid((np.arange(w) + .5) / w, np.abs((np.arange(h) + .5) / h * 2 - 1))        # s: 0 the ridge, 1 the gape
            n = noise((h, w), (10, 5), rng, 4)
            streak = noise((h, w), (40, 3), rng, 2)
            col = rgb(q["color"]) * (1 + .10 * n + .12 * streak)[..., None]
            pale = np.clip((t - .55) / .45, 0, 1) * .35 + np.clip((s - .82) / .18, 0, 1) * .35
            col += (rgb(q.get("tip", "#3a373a")) - col) * (pale * .5)[..., None]
            H = streak * 4e-5 + n * 3e-5
            if kind == "beak":                                                     # the nostril
                H -= .0011 * np.exp(-((t - q.get("nostril", .20)) / .035) ** 2 - ((s - .52) / .10) ** 2)
                col *= (1 - .8 * np.exp(-((t - q.get("nostril", .20)) / .03) ** 2 - ((s - .52) / .08) ** 2))[..., None]
            put(kind, col, H, (q["length"] / w, .03 / h), .34 + .12 * np.clip(n, -1, 1) + .2 * np.clip(.25 - t, 0, 1))
        x, y, w, h = SOLID["leg"]
        t, s = np.meshgrid((np.arange(w) + .5) / w, (np.arange(h) + .5) / h)
        rows = np.where(t < .5, 13, 26)
        k = t * rows * 2
        fr = k - np.floor(k)
        front = np.cos((s - .25) * 2 * math.pi)                                    # broad shields in front, small scales behind
        net = np.sin(t * 380) * np.sin(s * 60)
        plate = np.minimum(fr, 1 - fr) * 2
        H = np.where(front > -.2, .0005 * np.clip(plate * 3, 0, 1) + .0001 * fr, .00022 * (net > 0))
        col = rgb(c["leg"]) * (1 + .22 * noise((h, w), (8, 24), rng) + .25 * (np.clip(plate * 3, 0, 1) - .7) * (front > -.2))[..., None]
        col = col * (1 - .35 * np.clip((t - .6) * 2, 0, 1) * np.clip(noise((h, w), (6, 9), rng), 0, 1))[..., None]
        put("leg", col, H, (.09 / w, .028 / h), .62)
        x, y, w, h = SOLID["claw"]
        t, s = np.meshgrid((np.arange(w) + .5) / w, (np.arange(h) + .5) / h)
        put("claw", rgb(c.get("claw", "#1b191a")) * (1 + .3 * noise((h, w), (12, 3), rng))[..., None], np.zeros((h, w)), (.017 / w, .01 / h), .38)
        x, y, w, h = SOLID["eye"]
        a, b = np.meshgrid((np.arange(w) + .5) / w * 2 - 1, (np.arange(h) + .5) / h * 2 - 1)
        d = np.sqrt(a * a + b * b)
        iris = rgb(c["eye"]) * (1 + .3 * noise((h, w), (20, 20), rng))[..., None]
        col = np.where((d < c.get("pupil", .30))[..., None], .004, np.where((d < .62)[..., None], iris * np.clip(1.5 - d, .3, 1.2)[..., None], rgb("#0a0909")))
        put("eye", col, np.zeros((h, w)), (.012 / w,) * 2, .06)
        x, y, w, h = SOLID["mouth"]
        t, s = np.meshgrid((np.arange(w) + .5) / w, (np.arange(h) + .5) / h)
        put("mouth", (rgb(c.get("mouth", "#2a1416")) * np.clip(1.15 - .8 * t, .3, 1)[..., None]), np.zeros((h, w)), (.07 / w, .02 / h), .45, np.clip(.45 + t * .6, 0, 1))
        q = r.get("comb")
        if q:                                                                      # warty flesh, darker at the root and dry at the points
            x, y, w, h = SOLID["comb"]
            up = 1 - np.repeat(((np.arange(h) + .5) / h)[:, None], w, 1)
            wart = np.clip(noise((h, w), (22, 30), rng, 2), -.4, 1.6)
            col = rgb(q["color"]) * (.62 + .38 * up + .16 * wart)[..., None]
            col += (rgb(q.get("dry", "#2a1512")) - col) * (np.clip((up - .72) / .28, 0, 1) * .55)[..., None]
            put("comb", col, wart * .00035, (.055 / w, .022 / h), .58)
        x, y, w, h = SOLID["arm"]
        put("arm", rgb(c["body"]) * .8, noise((h, w), (16, 16), rng) * 2e-4, (.1 / w, .06 / h), c["rough"] + .1)

    # -- pictures --------------------------------------------------------------------------------------------------------------------------------
    def maps(self) -> dict:
        i = ndimage.distance_transform_edt(~self.seen, return_distances=False, return_indices=True)
        for k in ("albedo", "height", "rough", "ao"):                              # islands bleed outwards
            a = getattr(self, k)
            setattr(self, k, a[i[0], i[1]])
        tx = self.texel[i[0], i[1]]
        gx = (np.roll(self.height, -1, 1) - np.roll(self.height, 1, 1)) / (2 * np.maximum(tx[..., 0], 2e-5))
        gy = (np.roll(self.height, -1, 0) - np.roll(self.height, 1, 0)) / (2 * np.maximum(tx[..., 1], 2e-5))
        gx, gy = (np.clip(g, -1.6, 1.6) for g in (gx, gy))
        n = np.stack((-gx, gy, np.ones_like(gx)), -1)                              # green points up in the picture
        n /= np.linalg.norm(n, axis=-1, keepdims=True)

        def b(a):
            return np.clip(a * 255 + .5, 0, 255).astype(np.uint8)
        rgba = np.dstack((b(self.albedo), b(self.alpha)))
        return {"albedo": rgba, "normal": b(n * .5 + .5), "rough": b(np.clip(self.rough, .04, 1)), "ao": b(self.ao)}
