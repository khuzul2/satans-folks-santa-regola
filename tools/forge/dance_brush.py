"""The wall painter's brush for the Dance of Death (tools/forge/paint_dance.py): splines, flat washes and firm contour lines
of varying width, drawn with skia. A figure is drawn in its own units: 100 is the height of a grown person, x to the right,
y up from the ground line, the origin between the feet."""
import math

import numpy as np
import skia

SOOT = 20
BONE = 232


def grey(v, warm=0.0):
    """A grey of value v (0 to 255) with a breath of ochre."""
    return (int(np.clip(v * (1.0 + 0.05 * warm), 0, 255)), int(np.clip(v * (1.0 + 0.005 * warm), 0, 255)), int(np.clip(v * (1.0 - 0.10 * warm), 0, 255)))


def _catmull(p0, p1, p2, p3, n):
    d01, d12, d23 = (max(np.linalg.norm(b - a), 1e-6) ** 0.5 for a, b in ((p0, p1), (p1, p2), (p2, p3)))
    m1 = (p2 - p1) + d12 * ((p1 - p0) / d01 - (p2 - p0) / (d01 + d12))
    m2 = (p2 - p1) + d12 * ((p3 - p2) / d23 - (p3 - p1) / (d12 + d23))
    t = np.linspace(0.0, 1.0, n, endpoint=False)[:, None]
    return (2 * t ** 3 - 3 * t ** 2 + 1) * p1 + (t ** 3 - 2 * t ** 2 + t) * m1 + (-2 * t ** 3 + 3 * t ** 2) * p2 + (t ** 3 - t ** 2) * m2


def curve(points, closed=False, step=0.8):
    """A smooth line through the points; a point with a third number 1 is a corner."""
    pts = [np.array(p[:2], float) for p in points]
    corner = [len(p) > 2 and bool(p[2]) for p in points]
    n = len(pts)
    if n == 2:
        k = max(2, int(np.linalg.norm(pts[1] - pts[0]) / step) + 1)
        return np.linspace(pts[0], pts[1], k)
    out = []
    for i in range(n if closed else n - 1):
        a, b = pts[i], pts[(i + 1) % n]
        prev = pts[(i - 1) % n] if (closed or i > 0) and not corner[i] else a - (b - a) * 0.5
        j = (i + 2) % n
        nxt = pts[j] if (closed or i + 2 < n) and not corner[(i + 1) % n] else b + (b - a) * 0.5
        k = max(2, int(np.linalg.norm(b - a) / step) + 1)
        out.append(_catmull(prev, a, b, nxt, k))
    if not closed:
        out.append(pts[-1][None, :])
    return np.vstack(out)


def tube(points, widths, step=0.8, cap=None):
    """The outline of a limb or sleeve: a smooth middle line with a width at each of its points (full widths)."""
    mid = curve(points, step=step)
    base = np.array([p[:2] for p in points], float)
    # width along the line: by the nearest place of each given point
    at = [int(np.argmin(np.linalg.norm(mid - p, axis=1))) for p in base]
    at[0], at[-1] = 0, len(mid) - 1
    for i in range(1, len(at)):
        at[i] = max(at[i], at[i - 1] + 1)
    k = np.arange(len(mid))
    x = np.array(at, float)
    w = np.array(widths, float)
    i = np.clip(np.searchsorted(x, k, side="right") - 1, 0, len(x) - 2)
    t = np.clip((k - x[i]) / np.maximum(x[i + 1] - x[i], 1), 0, 1)
    t = t * t * (3 - 2 * t)
    half = (w[i] * (1 - t) + w[i + 1] * t) * 0.5
    tan = np.gradient(mid, axis=0)
    tan /= np.maximum(np.linalg.norm(tan, axis=1), 1e-6)[:, None]
    nor = np.stack([-tan[:, 1], tan[:, 0]], 1)
    left, right = mid + nor * half[:, None], mid - nor * half[:, None]
    if cap is None:      # a short wide piece, a cuff or a roll, has flat ends
        cap = 0.95 if np.linalg.norm(np.diff(mid, axis=0), axis=1).sum() > 1.4 * max(widths) else 0.3
    ends = []
    for c, d, h in ((mid[-1], tan[-1], half[-1]), (mid[0], -tan[0], half[0])):
        s = np.array([-d[1], d[0]])
        a = np.linspace(math.pi / 2, -math.pi / 2, 19)[1:-1]
        ends.append(c + h * (np.cos(a)[:, None] * d * cap + np.sin(a)[:, None] * s))
    return np.vstack([left, ends[0], right[::-1], ends[1]])


def ellipse(cx, cy, rx, ry, turn=0.0, n=40):
    a = np.linspace(0, 2 * math.pi, n, endpoint=False)
    p = np.stack([np.cos(a) * rx, np.sin(a) * ry], 1)
    c, s = math.cos(math.radians(turn)), math.sin(math.radians(turn))
    return p @ np.array([[c, s], [-s, c]]) + (cx, cy)


def _path(polys):
    path = skia.Path()
    for poly in polys:
        path.addPoly([skia.Point(float(x), float(y)) for x, y in poly], True)
    path.setFillType(skia.PathFillType.kWinding)
    return path


def _loops(path):
    out, cur = [], []
    for verb, pts in path:
        if verb == skia.Path.kMove_Verb:
            if len(cur) > 2:
                out.append(np.array(cur))
            cur = [(pts[0].x(), pts[0].y())]
        elif verb == skia.Path.kLine_Verb:
            cur.append((pts[1].x(), pts[1].y()))
    if len(cur) > 2:
        out.append(np.array(cur))
    return out


def _resample(p, step, closed):
    q = np.vstack([p, p[:1]]) if closed else p
    d = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(q, axis=0), axis=1))])
    if d[-1] < 1e-6:
        return q[:1]
    n = max(2, int(d[-1] / step) + 1)
    s = np.linspace(0, d[-1], n)
    return np.stack([np.interp(s, d, q[:, 0]), np.interp(s, d, q[:, 1])], 1)


class Wall:
    """The sheet all figures are painted on, px pixels to a metre."""

    def __init__(self, width_m, height_m, px):
        self.w, self.h, self.px = int(round(width_m * px)), int(round(height_m * px)), px
        self.surface = skia.Surface(self.w, self.h)
        self.canvas = self.surface.getCanvas()
        self.canvas.clear(skia.ColorTRANSPARENT)

    def array(self):
        return self.surface.makeImageSnapshot().toarray(colorType=skia.kRGBA_8888_ColorType).astype(np.float32)


class Figure:
    """One painted figure. x, ground in metres from the lower left corner of the wall; scale: metres of 100 units; flip: mirrored."""

    line = 1.05        # the usual width of a contour, in units

    def __init__(self, wall, x, ground, scale, flip=False, seed=1, lean=0.0, sway=0.0):
        self.wall, self.x, self.ground, self.k, self.flip = wall, x, ground, scale / 100.0 * wall.px, flip
        self.rng = np.random.default_rng(seed)
        self.lean, self.sway = lean, sway      # a leaning body, a swaying hip: units at the height of the head, of the hip

    # ---- places
    def px(self, pts):
        p = np.asarray(pts, float)[..., :2]
        sx = -1.0 if self.flip else 1.0
        up = np.clip(p[..., 1] / 100.0, 0.0, 1.3)
        across = p[..., 0] + self.lean * up + self.sway * np.sin(np.pi * np.clip(up, 0.0, 1.0))
        return np.stack([self.x * self.wall.px + sx * across * self.k, self.wall.h - self.ground * self.wall.px - p[..., 1] * self.k], -1)

    def metres(self, p):
        q = self.px(np.array([p]))[0]
        return float(q[0] / self.wall.px), float((self.wall.h - q[1]) / self.wall.px)

    def _paint(self, color, alpha=1.0):
        c = color if isinstance(color, tuple) else grey(color)
        return skia.Paint(AntiAlias=True, Color=skia.Color(c[0], c[1], c[2], int(255 * alpha)))

    # ---- strokes
    def _stroke_px(self, p, w, color, alpha, closed, taper, lean=0.75):
        p = _resample(p, 3.0, closed)
        if len(p) < 2:
            return
        n = len(p)
        # the hand trembles slowly, the brush presses and lifts
        kn = max(4, n // 24 + 3)
        x = np.linspace(0, kn - 1, n)
        wob = [np.interp(x, np.arange(kn), self.rng.normal(0, 1, kn)) for _ in range(3)]
        if closed:
            f = np.clip(np.minimum(np.arange(n), np.arange(n)[::-1]) / max(n * 0.1, 1), 0, 1)
            wob = [a * f for a in wob]
        tan = np.gradient(p, axis=0)
        tan /= np.maximum(np.linalg.norm(tan, axis=1), 1e-6)[:, None]
        nor = np.stack([tan[:, 1], -tan[:, 0]], 1)
        p = p + np.stack([wob[0], wob[1]], 1) * min(0.10 * self.k, w * self.k * 0.22)
        width = w * self.k * (1.0 + 0.16 * wob[2] + lean * np.abs(nor @ np.array([0.45, 0.89])) - lean * 0.5)
        if taper:
            t = np.linspace(0, 1, n)
            a, b = taper if isinstance(taper, tuple) else (taper, taper)
            f = np.ones(n)
            if a > 0:
                f *= np.clip(t / a, 0.14, 1) ** 0.7
            if b > 0:
                f *= np.clip((1 - t) / b, 0.14, 1) ** 0.7
            width = width * f
        paint = self._paint(color, alpha)
        paint.setStyle(skia.Paint.kStroke_Style)
        paint.setStrokeCap(skia.Paint.kRound_Cap)
        if alpha < 1.0:      # a thin wash must not pile up where the pieces of a stroke meet
            self.wall.canvas.saveLayerAlpha(None, int(alpha * 255))
            paint.setAlphaf(1.0)
        for i in range(n - 1):
            paint.setStrokeWidth(float(max(width[i], 0.8)))
            self.wall.canvas.drawLine(float(p[i][0]), float(p[i][1]), float(p[i + 1][0]), float(p[i + 1][1]), paint)
        if alpha < 1.0:
            self.wall.canvas.restore()

    def stroke(self, points, w=None, color=SOOT, alpha=1.0, taper=0.25, closed=False, smooth=True):
        """One free brush line."""
        p = curve(points, closed) if smooth else np.asarray(points, float)
        self._stroke_px(self.px(p), w if w is not None else self.line * 0.7, color, alpha, closed, taper)

    # ---- shapes
    def shape(self, polys, fill, w=None, line=SOOT, shade=None, shade_by=(1.6, 0.6), light=None, light_by=(1.2, 0.5), smooth=True, dark_alpha=1.0, hatch=True):
        """A closed form: washed flat, darker (`shade`, a value) along its right and lower side, lighter (`light`) along its left, then
        drawn round with a firm line. `polys`: spline points, or outlines when smooth is off, or a list of either; they are joined into one form."""
        if len(polys) and np.ndim(polys[0][0]) == 0:
            polys = [polys]
        outl = [self.px(curve(p, True) if smooth and not isinstance(p, np.ndarray) else p) for p in polys]
        # skia adds overlapping forms only when they run the same way round
        outl = [o if np.sum(o[:, 0] * np.roll(o[:, 1], -1) - np.roll(o[:, 0], -1) * o[:, 1]) > 0 else o[::-1] for o in outl]
        path = _path(outl)
        joined = skia.Simplify(path)
        path = joined if joined is not None and not joined.isEmpty() else path
        loops = _loops(path)
        size = [abs(np.sum(q[:, 0] * np.roll(q[:, 1], -1) - np.roll(q[:, 0], -1) * q[:, 1])) for q in loops]
        if len(loops) > 1 and min(size) < 0.03 * max(size):      # specks where a limb folds over itself
            path = _path([q if np.sum(q[:, 0] * np.roll(q[:, 1], -1) - np.roll(q[:, 0], -1) * q[:, 1]) > 0 else q[::-1] for q, s in zip(loops, size) if s >= 0.03 * max(size)])
        c = self.wall.canvas
        if fill is not None:
            c.drawPath(path, self._paint(fill))
        sx = -1.0 if self.flip else 1.0
        for tone, by, side in ((shade, shade_by, -1.0), (light, light_by, 1.0)):
            if tone is None:
                continue
            moved = skia.Path(path)
            moved.offset(float(side * by[0] * self.k), float(side * by[1] * self.k))
            crescent = skia.Op(path, moved, skia.PathOp.kDifference_PathOp)
            if crescent is not None:
                c.drawPath(crescent, self._paint(tone, dark_alpha))
            if tone == shade and hatch and by[0] >= 1.4:
                self._hatch(path, by, tone * 0.62)
        w = self.line if w is None else w
        if w > 0:
            for loop in _loops(path):
                self._stroke_px(loop, w, line, 1.0, True, None)
        return path

    def _hatch(self, path, by, tone):
        """The painter's second go over the shaded side: short slanting strokes with a dry brush."""
        box = path.getBounds()
        moved = skia.Path(path)
        moved.offset(float(-by[0] * 1.8 * self.k), float(-by[1] * 1.8 * self.k))
        side = skia.Op(path, moved, skia.PathOp.kDifference_PathOp)
        if side is None:
            return
        c = self.wall.canvas
        c.save()
        c.clipPath(side, doAntiAlias=True)
        gap, reach_ = 1.25 * self.k, box.width() + 4 * self.k
        y = box.top()
        while y < box.bottom() + reach_ * 0.5:
            w = self.k * self.rng.uniform(0.18, 0.42)
            p = self._paint(float(tone), 0.75)
            p.setStyle(skia.Paint.kStroke_Style)
            p.setStrokeWidth(float(w))
            j = self.rng.uniform(-0.3, 0.3, 2) * self.k
            c.drawLine(float(box.left()), float(y + j[0]), float(box.left() + reach_), float(y + j[1] - reach_ * 0.55), p)
            y += gap * self.rng.uniform(0.8, 1.25)
        c.restore()

    def clip(self, path):
        self.wall.canvas.save()
        self.wall.canvas.clipPath(path, doAntiAlias=True)

    def unclip(self):
        self.wall.canvas.restore()

    def limb(self, points, widths, fill, **kw):
        return self.shape([tube(points, widths)], fill, smooth=False, **kw)

    def dot(self, x, y, r, color=SOOT, ry=None):
        q = self.px(np.array([[x, y]]))[0]
        c = self.wall.canvas
        rx, ry = r * self.k, (ry or r) * self.k
        c.drawOval(skia.Rect.MakeLTRB(float(q[0] - rx), float(q[1] - ry), float(q[0] + rx), float(q[1] + ry)), self._paint(color))


def reach(a, target, l1, l2, bend):
    """Elbow or knee between a and a target; bend +1 or -1 chooses the side, "down" or "up" the lower or higher one. Returns (joint, end)."""
    if isinstance(bend, str):
        two = [reach(a, target, l1, l2, s) for s in (1, -1)]
        return min(two, key=lambda q: q[0][1]) if bend == "down" else max(two, key=lambda q: q[0][1])
    a, t = np.array(a, float), np.array(target, float)
    d = t - a
    r = float(np.linalg.norm(d))
    r2 = min(max(r, abs(l1 - l2) + 0.5), l1 + l2 - 0.15)
    d = d / max(r, 1e-6)
    x = (l1 * l1 - l2 * l2 + r2 * r2) / (2 * r2)
    y = math.sqrt(max(l1 * l1 - x * x, 0.0))
    n = np.array([-d[1], d[0]]) * bend
    return a + d * x + n * y, a + d * r2


def frame(a, b):
    """A function from (along 0..1, across in units) to the plane, for things laid along a line from a to b."""
    a, b = np.array(a, float), np.array(b, float)
    d = b - a
    n = np.array([-d[1], d[0]]) / max(np.linalg.norm(d), 1e-6)
    return lambda t, s=0.0: a + d * t + n * s


def turned(points, at, angle, size=1.0, mirror=False):
    """Points of a small drawing laid at `at`, turned by `angle` degrees (counter-clockwise) and scaled."""
    c, s = math.cos(math.radians(angle)), math.sin(math.radians(angle))
    out = []
    for p in points:
        x, y = (-p[0] if mirror else p[0]) * size, p[1] * size
        out.append((at[0] + c * x - s * y, at[1] + s * x + c * y) + tuple(p[2:]))
    return out
