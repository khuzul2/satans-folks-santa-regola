"""A goose quill, a dish of iron-gall ink and a sheet to draw on (M3-17, the journal's map and stamps).

Nothing here is a filter over a finished picture: every line is one pull of the quill. It is broad where the nib lies
across the way it goes and thin where it goes along the nib, it starts wet and ends dry, the quill empties while it
draws and is dipped again, and where two lines cross the ink lies twice. All lengths are centimetres on the page.

A sheet keeps three layers: how much ink lies at a pixel, which stroke put it there, and how far along that stroke the
pixel lies. From the last two the build gives every pixel its region of the map and its moment (`Sheet.moments`).
"""
from __future__ import annotations

import math
import random

import numpy as np
from PIL import Image, ImageDraw

NIB = math.radians(38.0)           # the nib's edge against the line of writing
FULL_CM = 26.0                     # what one dip draws before it runs dry
STEP_CM = 0.022                    # distance of the points along a stroke


def spline(pts, step: float = STEP_CM) -> np.ndarray:
    """Centripetal-looking Catmull-Rom through `pts`, evenly sampled."""
    p = np.asarray(pts, dtype=np.float64)
    if len(p) == 1:
        return p
    if len(p) > 2:
        ext = np.vstack([2 * p[0] - p[1], p, 2 * p[-1] - p[-2]])
        out = []
        for k in range(1, len(ext) - 2):
            a, b, c, d = ext[k - 1], ext[k], ext[k + 1], ext[k + 2]
            n = max(3, int(np.hypot(*(c - b)) / (step * 0.6)))
            t = np.linspace(0.0, 1.0, n, endpoint=False)[:, None]
            m1, m2 = (c - a) * 0.42, (d - b) * 0.42            # a little tighter than Catmull-Rom: no loops at uneven points
            lim = np.hypot(*(c - b)) * 1.1
            m1 *= min(1.0, lim / max(np.hypot(*m1), 1e-9))
            m2 *= min(1.0, lim / max(np.hypot(*m2), 1e-9))
            out.append((2 * t ** 3 - 3 * t ** 2 + 1) * b + (t ** 3 - 2 * t ** 2 + t) * m1 + (-2 * t ** 3 + 3 * t ** 2) * c + (t ** 3 - t ** 2) * m2)
        p = np.vstack(out + [p[-1][None]])
    return resample(p, step)


def resample(p: np.ndarray, step: float) -> np.ndarray:
    seg = np.hypot(*np.diff(p, axis=0).T)
    at = np.concatenate([[0.0], np.cumsum(seg)])
    if at[-1] < 1e-6:
        return p[:1]
    n = max(2, int(round(at[-1] / step)) + 1)
    s = np.linspace(0.0, at[-1], n)
    return np.stack([np.interp(s, at, p[:, 0]), np.interp(s, at, p[:, 1])], axis=1)


def length(p: np.ndarray) -> float:
    return float(np.hypot(*np.diff(p, axis=0).T).sum()) if len(p) > 1 else 0.0


def inside(poly, x: float, y: float) -> bool:
    hit = False
    n = len(poly)
    for i in range(n):
        x0, y0 = poly[i]
        x1, y1 = poly[(i + 1) % n]
        if (y0 > y) != (y1 > y) and x < (x1 - x0) * (y - y0) / (y1 - y0) + x0:
            hit = not hit
    return hit


def cut_by(poly, origin, way, lo: float = -99.0, hi: float = 99.0) -> list:
    """The parts of the line origin + t * way inside the polygon, as (t0, t1)."""
    ts = []
    ox, oy = origin
    dx, dy = way
    n = len(poly)
    for i in range(n):
        ax, ay = poly[i]
        bx, by = poly[(i + 1) % n]
        ex, ey = bx - ax, by - ay
        den = dx * ey - dy * ex
        if abs(den) < 1e-12:
            continue
        t = ((ax - ox) * ey - (ay - oy) * ex) / den
        u = ((ax - ox) * dy - (ay - oy) * dx) / den
        if 0.0 <= u < 1.0:
            ts.append(t)
    ts.sort()
    return [(max(a, lo), min(b, hi)) for a, b in zip(ts[::2], ts[1::2]) if min(b, hi) > max(a, lo)]


class Sheet:
    def __init__(self, w_cm: float, h_cm: float, ppc: float) -> None:
        self.ppc = ppc
        self.w, self.h = int(round(w_cm * ppc)), int(round(h_cm * ppc))
        self.ink = np.zeros((self.h, self.w), np.float32)
        self.sid = np.zeros((self.h, self.w), np.int32)
        self.along = np.zeros((self.h, self.w), np.float32)
        self.body = np.zeros((self.h, self.w), bool)          # what the drawing covers: its outlines' insides and its ink
        self.strokes: list = [None]                           # (region, cm, phase)

    def put(self, pts_cm: np.ndarray, radius_cm: np.ndarray, dens: np.ndarray, region: str, phase: float, hollow: float = 0.0) -> None:
        """One stroke: a chain of round-ended pieces of changing width, laid over what is there."""
        p = np.asarray(pts_cm) * self.ppc
        r = np.asarray(radius_cm) * self.ppc
        if len(p) == 1:
            p, r, dens = np.vstack([p, p + 0.01]), np.repeat(r, 2), np.repeat(dens, 2)
        self.strokes.append((region, max(length(np.asarray(pts_cm)), 0.05), phase))
        me = len(self.strokes) - 1
        pad = float(r.max()) + 1.5
        x0, y0 = max(0, int(p[:, 0].min() - pad)), max(0, int(p[:, 1].min() - pad))
        x1, y1 = min(self.w, int(p[:, 0].max() + pad) + 2), min(self.h, int(p[:, 1].max() + pad) + 2)
        if x0 >= x1 or y0 >= y1:
            return
        cov = np.zeros((y1 - y0, x1 - x0), np.float32)
        lay = np.zeros_like(cov)
        at = np.zeros_like(cov)
        n = len(p) - 1
        for k in range(0, n, 10):
            m = min(n, k + 10)
            a, b = p[k:m], p[k + 1:m + 1]
            ra, rb = r[k:m], r[k + 1:m + 1]
            q = np.vstack([a, b])
            pd = float(max(ra.max(), rb.max())) + 1.5
            u0, v0 = max(x0, int(q[:, 0].min() - pd)), max(y0, int(q[:, 1].min() - pd))
            u1, v1 = min(x1, int(q[:, 0].max() + pd) + 2), min(y1, int(q[:, 1].max() + pd) + 2)
            if u0 >= u1 or v0 >= v1:
                continue
            gx = np.arange(u0, u1, dtype=np.float32)[None, None, :] + 0.5
            gy = np.arange(v0, v1, dtype=np.float32)[None, :, None] + 0.5
            d = (b - a).astype(np.float32)
            L2 = np.maximum((d ** 2).sum(1), 1e-6)
            ax, ay = a[:, 0, None, None].astype(np.float32), a[:, 1, None, None].astype(np.float32)
            t = np.clip(((gx - ax) * d[:, 0, None, None] + (gy - ay) * d[:, 1, None, None]) / L2[:, None, None], 0.0, 1.0)
            dist = np.hypot(gx - ax - t * d[:, 0, None, None], gy - ay - t * d[:, 1, None, None])
            rad = ra[:, None, None] + (rb - ra)[:, None, None] * t
            c = np.clip(rad - dist + 0.5, 0.0, 1.0) * np.minimum(1.0, rad * 2.0)          # finer than a pixel: paler, not wider
            best = c.argmax(0)
            pick = np.take_along_axis(c, best[None], 0)[0]
            tt = np.take_along_axis(t, best[None], 0)[0]
            dd = dens[k:m][best] + (dens[k + 1:m + 1] - dens[k:m])[best] * tt
            if hollow > 0.0:
                rel = np.take_along_axis(dist, best[None], 0)[0] / np.maximum(np.take_along_axis(rad, best[None], 0)[0], 0.3)
                dd = dd * (1.0 - hollow * np.exp(-(rel * 2.4) ** 2))
            sub = (slice(v0 - y0, v1 - y0), slice(u0 - x0, u1 - x0))
            new = pick > cov[sub]
            cov[sub] = np.where(new, pick, cov[sub])
            lay[sub] = np.where(new, dd, lay[sub])
            at[sub] = np.where(new, (k + best + tt) / n, at[sub])
        box = (slice(y0, y1), slice(x0, x1))
        ink = self.ink[box]
        self.ink[box] = 1.0 - (1.0 - ink) * (1.0 - cov * lay)
        mine = cov > 0.25
        mine |= (cov > 0.02) & (self.sid[box] == 0)
        self.sid[box] = np.where(mine, me, self.sid[box])
        self.along[box] = np.where(mine, at, self.along[box])

    def wipe(self, poly_cm, soft_px: float = 0.0) -> None:
        """Leaves the paper bare inside the polygon: what stands in front was drawn first, so the hand stopped at it."""
        p = np.asarray(poly_cm) * self.ppc
        x0, y0 = max(0, int(p[:, 0].min()) - 2), max(0, int(p[:, 1].min()) - 2)
        x1, y1 = min(self.w, int(p[:, 0].max()) + 3), min(self.h, int(p[:, 1].max()) + 3)
        if x0 >= x1 or y0 >= y1:
            return
        im = Image.new("L", ((x1 - x0) * 3, (y1 - y0) * 3), 0)
        ImageDraw.Draw(im).polygon([((x - x0) * 3, (y - y0) * 3) for x, y in p], fill=255)
        m = np.asarray(im.resize((x1 - x0, y1 - y0), Image.Resampling.BOX), np.float32) / 255.0
        box = (slice(y0, y1), slice(x0, x1))
        self.ink[box] *= 1.0 - m
        gone = m > 0.6
        self.body[box] |= m > 0.4
        self.sid[box] = np.where(gone, 0, self.sid[box])

    def wipe_mask(self, mask: np.ndarray, x_px: int, y_px: int) -> None:
        """As `wipe`, with a mask 0..1 whose left upper corner lies at (x_px, y_px)."""
        h, w = mask.shape
        x0, y0, x1, y1 = max(0, x_px), max(0, y_px), min(self.w, x_px + w), min(self.h, y_px + h)
        if x0 >= x1 or y0 >= y1:
            return
        m = mask[y0 - y_px:y1 - y_px, x0 - x_px:x1 - x_px]
        box = (slice(y0, y1), slice(x0, x1))
        self.ink[box] *= 1.0 - m
        self.sid[box] = np.where(m > 0.6, 0, self.sid[box])

    def moments(self, regions: dict) -> tuple:
        """(region index, moment 0..1) per pixel. `regions`: name -> index from 1. In every region the strokes are drawn one after
        the other, by phase and then in the order they were made; the bare paper takes the values of the stroke next to it."""
        n = len(self.strokes)
        reg = np.zeros(n, np.int32)
        cm = np.zeros(n)
        phase = np.zeros(n)
        for i, s in enumerate(self.strokes):
            if s is not None:
                reg[i], cm[i], phase[i] = regions[s[0]], s[1] + 0.05, s[2]
        start = np.zeros(n)
        span = np.zeros(n)
        for r in set(reg[1:].tolist()):
            ids = np.nonzero(reg == r)[0]
            ids = ids[ids > 0]
            ids = ids[np.argsort(phase[ids], kind="stable")]
            c = np.cumsum(cm[ids])
            total = c[-1]
            start[ids] = (c - cm[ids]) / total
            span[ids] = cm[ids] / total
        sid, along = spread(self.sid, self.along, 5)
        return reg[sid].astype(np.uint8), np.clip(start[sid] + span[sid] * along, 0.0, 1.0)


def spread(sid: np.ndarray, along: np.ndarray, reach: int) -> tuple:
    """Gives the paper round every stroke the stroke's number, so that a soft edge never asks a neighbour."""
    sid, along = sid.copy(), along.copy()
    for k in range(reach):
        empty = sid == 0
        for dy, dx in ((0, 1), (0, -1), (1, 0), (-1, 0)):
            s2 = np.roll(sid, (dy, dx), (0, 1))
            a2 = np.roll(along, (dy, dx), (0, 1))
            take = empty & (s2 > 0) & (sid == 0)
            sid[take] = s2[take]
            along[take] = a2[take]
    return sid, along


class Quill:
    """The hand. `region` and `phase` are written with every stroke until they are changed."""

    def __init__(self, sheet: Sheet, seed: int) -> None:
        self.s = sheet
        self.r = random.Random(seed)
        self.region = "all"
        self.phase = 0.0
        self.load = 0.8                    # ink in the quill
        self.weight = 1.0                  # all widths times this
        self.pale = 1.0                    # all ink times this
        self.shift = (0.0, 0.0)
        self.dash = None                   # (drawn, left out) in cm: a line that isn't sure

    # -- one pull -------------------------------------------------------------------------------------------------
    def line(self, pts, w: float = 0.034, press=(0.75, 1.0, 0.6), shake: float = 1.0, blob: float = 0.10, straight: bool = False,
             flat: float = 0.0, dens: float = 1.0) -> np.ndarray:
        """`w` full width in cm, `press` pressure at the start, the middle and the end, `flat` 1: the nib's angle does not count."""
        r = self.r
        p = resample(np.asarray(pts, dtype=np.float64), STEP_CM) if straight else spline(pts)
        n = len(p)
        cm = length(p)
        if n < 2:
            self.dot(p[0][0], p[0][1], w * 0.6)
            return p
        if self.dash is not None and cm > self.dash[0] * 1.6:
            gaps, self.dash = self.dash, None
            p = p + self._sway(np.linspace(0.0, cm, n), cm) * shake
            s = 0.0
            while s < cm - 0.03:
                e = s + gaps[0] * r.uniform(0.6, 1.5)
                i, j = int(s / cm * (n - 1)), min(n - 1, int(e / cm * (n - 1)))
                if j > i:
                    self.line(p[i:j + 1], w, (0.9, 1.0, 0.7), shake=0.0, blob=0.0, straight=True, flat=flat, dens=dens)
                s = e + gaps[1] * r.uniform(0.6, 1.5)
            self.dash = gaps
            return p
        s = np.linspace(0.0, cm, n)
        if shake > 0.0:
            p = p + self._sway(s, cm) * shake
        d = np.gradient(p, axis=0)
        ang = np.arctan2(d[:, 1], d[:, 0])
        nib = 0.60 + 0.62 * np.abs(np.sin(ang + NIB))
        nib = nib * (1.0 - flat) + flat
        t = s / max(cm, 1e-6)
        peak = r.uniform(0.25, 0.6)
        pr = np.interp(t, [0.0, 0.08, peak, 0.9, 1.0], [press[0] * 0.8, press[0], press[1], press[2] + 0.25 * (press[1] - press[2]), press[2]])
        swell = np.interp(s, np.arange(0.0, cm + 1.2, 0.55), [r.uniform(0.86, 1.14) for _ in np.arange(0.0, cm + 1.2, 0.55)])
        wet0 = self.load
        wet = np.clip(wet0 - s / FULL_CM, 0.12, 1.0)
        rad = 0.5 * w * self.weight * nib * pr * swell * (0.80 + 0.28 * wet)
        den = (0.60 + 0.36 * wet) * (0.80 + 0.20 * pr) * self.pale * dens
        if r.random() < blob * wet0:                                                       # the quill rests before it goes
            k = max(1, int(0.05 / STEP_CM))
            rad[:k] *= np.linspace(1.45, 1.0, k)
            den[:k] = np.minimum(den[:k] * 1.25, 1.0)
        if r.random() < blob * 0.6 * wet0:                                                 # and before it is lifted
            k = max(1, int(0.045 / STEP_CM))
            rad[-k:] = np.maximum(rad[-k:], rad.mean() * np.linspace(1.0, 1.35, k))
            den[-k:] = np.minimum(den[-k:] * 1.3, 1.0)
        off = np.array(self.shift)
        self.s.put(p + off, rad, np.clip(den, 0.0, 1.0), self.region, self.phase, hollow=max(0.0, 0.45 - float(wet[-1])) * 0.9)
        self.load -= cm / FULL_CM + 0.0016
        if self.load < r.uniform(0.16, 0.34):
            self.load = r.uniform(0.86, 1.0)
        return p

    def _sway(self, s: np.ndarray, cm: float) -> np.ndarray:
        """A hand that leans, corrects itself, and now and then starts. Long lines lean, short ones hardly do."""
        r = self.r
        out = np.zeros((len(s), 2))
        reach = 0.010 * min(1.0, cm / 1.2) + 0.0035 * min(cm, 6.0) ** 0.5
        for ax in (0, 1):
            knots = np.arange(0.0, cm + 1.6, r.uniform(0.5, 0.9))
            vals = [r.gauss(0.0, 1.0) * r.choice((0.3, 0.6, 1.0, 1.5)) for _ in knots]
            x = np.interp(s, knots, vals)
            k = max(1, int(0.16 / STEP_CM))
            if len(x) > 2 * k:
                x = np.convolve(np.pad(x, k, mode="edge"), np.ones(2 * k + 1) / (2 * k + 1), "valid")
            out[:, ax] = x * reach
        if cm > 0.35 and r.random() < 0.30 + 0.08 * cm:                                    # a start: a short kink, not a wave
            at = r.uniform(0.15, 0.9) * cm
            a = r.uniform(0.0, math.tau)
            k = np.where(s < at, np.exp(-((s - at) / 0.03) ** 2), np.exp(-((s - at) / 0.14) ** 2))
            out += k[:, None] * np.array([math.cos(a), math.sin(a)]) * r.uniform(0.006, 0.015)
        fade = np.clip(np.minimum(s, cm - s) / max(0.12, cm * 0.1), 0.35, 1.0)
        return out * fade[:, None]

    def dot(self, x: float, y: float, d: float = 0.05, dens: float = 1.0) -> None:
        r = self.r
        a = r.uniform(0.0, math.tau)
        e = d * r.uniform(0.05, 0.35)
        pts = np.array([[x - math.cos(a) * e, y - math.sin(a) * e], [x + math.cos(a) * e, y + math.sin(a) * e]]) + np.array(self.shift)
        rad = np.array([d * 0.5, d * r.uniform(0.35, 0.5)]) * self.weight
        self.s.put(pts, rad, np.clip(np.array([0.95, 0.85]) * self.pale * dens, 0.0, 1.0), self.region, self.phase)

    def tick(self, x: float, y: float, ang: float, cm: float, w: float = 0.028, bend: float = 0.0) -> None:
        """A short flick: pressed at the start, lifted while it still moves. `ang` in degrees, 0 to the right, 90 down."""
        a = math.radians(ang)
        ex, ey = x + math.cos(a) * cm, y + math.sin(a) * cm
        mx, my = (x + ex) / 2 - math.sin(a) * bend * cm, (y + ey) / 2 + math.cos(a) * bend * cm
        self.line([(x, y), (mx, my), (ex, ey)], w, (1.0, 0.85, 0.25), shake=0.5, blob=0.05)

    # -- shapes ---------------------------------------------------------------------------------------------------
    def edges(self, pts, w: float = 0.034, over: float = 0.03, closed: bool = True, skip=(), **kw) -> None:
        """A shape side by side, as one draws a house: the corners overshoot or don't quite meet."""
        n = len(pts)
        for i in range(n if closed else n - 1):
            if i in skip:
                continue
            a, b = np.array(pts[i], float), np.array(pts[(i + 1) % n], float)
            L = float(np.hypot(*(b - a)))
            if L < 1e-6:
                continue
            u = (b - a) / L
            g = min(over, L * 0.18)
            a = a - u * self.r.uniform(-0.55, 1.0) * g
            b = b + u * self.r.uniform(-0.55, 1.0) * g
            mid = (a + b) / 2 + np.array([-u[1], u[0]]) * self.r.gauss(0.0, 0.008) * min(L, 2.0)
            if self.r.random() < 0.5:
                a, b = b, a
            self.line([a, mid, b], w, (0.85, 1.0, 0.7), shake=0.6, **kw)

    def hatch(self, poly, ang: float, gap: float, w: float = 0.024, keep: float = 1.0, short: float = 0.12, bend: float = 0.0, fan: float = 0.0,
              first: float = 1.0, both: bool = False, dens: float = 1.0) -> None:
        """Strokes side by side inside `poly`. `keep` how much of their way they go, `short` how unevenly they end, `first` < 1 thins them out
        towards the far side of the polygon."""
        r = self.r
        p = np.asarray(poly, float)
        a = math.radians(ang)
        way, across = np.array([math.cos(a), math.sin(a)]), np.array([-math.sin(a), math.cos(a)])
        c = p.mean(0)
        v = (p - c) @ across
        lo, hi = v.min(), v.max()
        at = lo + gap * r.uniform(0.2, 0.7)
        while at < hi:
            f = (at - lo) / max(hi - lo, 1e-6)
            tilt = math.radians(fan * (f - 0.5) + r.gauss(0.0, 1.6))
            wy = np.array([math.cos(a + tilt), math.sin(a + tilt)])
            for t0, t1 in cut_by(p.tolist(), c + across * at, wy):
                L = t1 - t0
                if L < gap * 0.35:
                    continue
                t0 += r.uniform(-0.2, 0.6) * short * min(L, 0.5)
                t1 = t0 + (t1 - t0) * keep * (1.0 - abs(r.gauss(0.0, short)))
                if t1 - t0 < 0.02:
                    continue
                q0, q1 = c + across * at + wy * t0, c + across * at + wy * t1
                m = (q0 + q1) / 2 + across * (bend * L + r.gauss(0.0, 0.006))
                if both and r.random() < 0.5:
                    q0, q1 = q1, q0
                self.line([q0, m, q1], w, (0.9, 1.0, 0.45), shake=0.5, blob=0.06, dens=dens)
            at += gap * r.uniform(0.72, 1.32) * (1.0 + (1.0 / max(first, 0.05) - 1.0) * f)

    def black(self, poly, ang: float = 78.0, w: float = 0.05) -> None:
        """A dark hole: filled stroke by stroke, a hair of paper left here and there, the ink pooled in the middle."""
        self.hatch(poly, ang, w * 0.62, w, short=0.05, both=True)
        p = np.asarray(poly, float)
        c = p.mean(0)
        self.hatch((c + (p - c) * 0.72).tolist(), ang + 11.0, w * 0.8, w, short=0.10)

    def curl(self, x: float, y: float, h: float, lean: float = 0.25, w: float = 0.022) -> None:
        """A thread of smoke."""
        r = self.r
        pts = [(x, y)]
        side = r.choice((-1.0, 1.0))
        for k in range(1, 6):
            f = k / 5.0
            pts.append((x + lean * h * f ** 1.4 + side * 0.10 * h * math.sin(f * 7.0) * (0.4 + f), y - h * f))
        end = pts[-1]
        pts += [(end[0] + 0.10 * h * side, end[1] - 0.02 * h), (end[0] + 0.07 * h * side, end[1] + 0.07 * h)]
        self.line(pts, w, (0.9, 0.75, 0.3), shake=0.5)

    def blot(self, x: float, y: float, d: float, drops: int = 5, tail=None) -> None:
        """Ink that fell from the quill."""
        r = self.r
        n = 11
        pts = np.array([[x + math.cos(math.tau * k / n) * d * 0.30 * r.uniform(0.55, 1.2), y + math.sin(math.tau * k / n) * d * 0.28 * r.uniform(0.55, 1.2)]
                        for k in range(n + 1)])
        q = spline(pts, 0.03) + np.array(self.shift)
        self.s.put(q, np.full(len(q), d * 0.24), np.full(len(q), 0.92 * self.pale), self.region, self.phase)
        if tail is not None:
            a, cm = math.radians(tail[0]), tail[1]
            self.line([(x, y), (x + math.cos(a) * cm * 0.5, y + math.sin(a) * cm * 0.5), (x + math.cos(a) * cm, y + math.sin(a) * cm)], d * 0.30, (1.0, 0.45, 0.05), shake=0.6, flat=0.8)
        for _ in range(drops):
            a, far = r.uniform(0.0, math.tau), d * (0.65 + abs(r.gauss(0.0, 0.7)))
            self.dot(x + math.cos(a) * far, y + math.sin(a) * far, d * r.choice((0.06, 0.08, 0.12, 0.2)))

    def strike(self, x: float, y: float, w: float, h: float, times: int = 4) -> None:
        """What was wrong is crossed out, angrily."""
        r = self.r
        pts = []
        for k in range(times * 2):
            f = k / (times * 2 - 1)
            pts.append((x - w / 2 + w * f + r.gauss(0.0, 0.03), y + (h / 2 if k % 2 == 0 else -h / 2) * r.uniform(0.75, 1.15)))
        self.line(pts, 0.036, (1.0, 1.0, 0.5), shake=0.8)


INK_THIN = np.array([104.0, 70.0, 42.0])            # where the quill ran dry
INK_FULL = np.array([30.0, 21.0, 16.0])             # where the ink stood


def tint(ink: np.ndarray) -> np.ndarray:
    """Ink 0..1 as RGBA: brown-black, browner where it lies thin."""
    a = np.clip(ink, 0.0, 1.0)
    f = np.clip((a - 0.35) / 0.6, 0.0, 1.0)[..., None]
    rgb = INK_THIN + (INK_FULL - INK_THIN) * f
    return np.dstack([rgb, a * 255.0]).round().astype(np.uint8)
