"""The wall painter's brush for the Dance of Death (tools/forge/paint_dance.py): splines, washes modelled in soft darks and lights,
and loose lines that swell, thin and break off, drawn with skia. A figure is drawn in its own units: 100 is the height of a grown
person, x to the right, y up from the ground line, the origin between the feet."""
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
    """The sheet the figures are painted on, px pixels to a metre: the washes, and over them the drawn lines on a sheet of their own,
    so that the weather can take one and leave the other."""

    def __init__(self, width_m, height_m, px):
        self.w, self.h, self.px = int(round(width_m * px)), int(round(height_m * px)), px
        self.sheets = [skia.Surface(self.w, self.h) for _ in range(2)]
        self.canvas, self.ink = (s.getCanvas() for s in self.sheets)
        for c in (self.canvas, self.ink):
            c.clear(skia.ColorTRANSPARENT)

    def array(self, which=0):
        """RGBA, 0 to 255, colours without the alpha in them; which: 0 the washes, 1 the lines."""
        return self.sheets[which].makeImageSnapshot().toarray(colorType=skia.kRGBA_8888_ColorType).astype(np.float32)


LIGHT = np.array([0.56, 0.83])      # where a contour is pressed hard: to the right and below (the light comes from the upper left)
INK = 30                            # the drawing's darkest: soot in lime, never black
THIN = 0.62                         # share of the widths that the figures ask for


class Figure:
    """One painted figure. x, ground in metres from the lower left corner of the wall; scale: metres of 100 units; flip: mirrored;
    slack: how far the hand strays from the plan (units); tone: what becomes of a grey on its way to the wall."""

    line = 1.05        # the usual width of a contour, in units

    def __init__(self, wall, x, ground, scale, flip=False, seed=1, lean=0.0, sway=0.0, slack=0.55, tone=None):
        self.wall, self.x, self.ground, self.k, self.flip = wall, x, ground, scale / 100.0 * wall.px, flip
        self.rng = np.random.default_rng(seed)
        self.lean, self.sway = lean, sway      # a leaning body, a swaying hip: units at the height of the head, of the hip
        self.tone = tone or (lambda v: v)
        r = np.random.default_rng(seed + 5000)
        # nothing is drawn as planned: slow waves push every place a little, and one side of a body comes out broader than the other
        self.waves = [(r.uniform(-1, 1, 2) * slack * g, r.uniform(-1, 1, 2) * 2 * np.pi / l, r.uniform(0, 2 * np.pi)) for l, g in ((60, 1.5), (45, 1.1), (24, 0.8), (17, 0.55), (11, 0.35))]

    # ---- places
    def px(self, pts):
        p = np.asarray(pts, float)[..., :2]
        for d, f, a in self.waves:
            p = p + d * np.sin(p @ f + a)[..., None]
        sx = -1.0 if self.flip else 1.0
        up = np.clip(p[..., 1] / 100.0, 0.0, 1.3)
        across = p[..., 0] + self.lean * up + self.sway * np.sin(np.pi * np.clip(up, 0.0, 1.0))
        return np.stack([self.x * self.wall.px + sx * across * self.k, self.wall.h - self.ground * self.wall.px - p[..., 1] * self.k], -1)

    def metres(self, p):
        q = self.px(np.array([p]))[0]
        return float(q[0] / self.wall.px), float((self.wall.h - q[1]) / self.wall.px)

    def _paint(self, color, alpha=1.0, blur=0.0):
        c = color if isinstance(color, tuple) else grey(float(np.clip(self.tone(color), 0, 255)))
        p = skia.Paint(AntiAlias=True, Color=skia.Color(c[0], c[1], c[2], int(255 * alpha)))
        if blur > 0.3:
            p.setMaskFilter(skia.MaskFilter.MakeBlur(skia.kNormal_BlurStyle, float(blur)))
        return p

    # ---- strokes
    def _waver(self, n, every):
        """Slow noise along a line of n places."""
        kn = max(4, int(n / every) + 3)
        x = np.linspace(0.5, kn - 1.5, n)
        g = self.rng.normal(0, 1, kn)
        i = np.floor(x).astype(int)
        t = x - i
        t = t * t * (3 - 2 * t)
        return g[i] * (1 - t) + g[np.minimum(i + 1, kn - 1)] * t

    def _ribbon(self, canvas, p, half, paint):
        """The mark of a brush along p, half as wide as `half` says; it is lifted where nothing is left of the width."""
        on = half > 0.22
        tan = np.gradient(p, axis=0)
        tan /= np.maximum(np.linalg.norm(tan, axis=1), 1e-6)[:, None]
        nor = np.stack([tan[:, 1], -tan[:, 0]], 1)
        edges = np.flatnonzero(np.diff(np.concatenate([[0], on.astype(int), [0]])))
        for a, b in zip(edges[::2], edges[1::2]):
            if b - a < 3:
                continue
            q, h, m = p[a:b], half[a:b, None], nor[a:b]
            path = skia.Path()
            path.addPoly([skia.Point(float(x), float(y)) for x, y in np.vstack([q + m * h, (q - m * h)[::-1]])], True)
            path.setFillType(skia.PathFillType.kWinding)
            canvas.drawPath(path, paint)

    def _stroke_px(self, p, w, color, alpha, closed, taper, lean=0.75):
        p = _resample(p, 2.6, closed)
        n = len(p)
        if n < 4:
            return
        value = color[0] if isinstance(color, tuple) else color
        line = value < 100
        u = 2.6 / self.k                             # units from one place to the next
        tan = np.gradient(p, axis=0)
        tan /= np.maximum(np.linalg.norm(tan, axis=1), 1e-6)[:, None]
        nor = np.stack([tan[:, 1], -tan[:, 0]], 1)
        slow, quick = self._waver(n, 9.0 / u), self._waver(n, 2.6 / u)
        q = p + nor * (0.30 * self._waver(n, 7.0 / u) + 0.10 * self._waver(n, 2.0 / u))[:, None] * self.k * min(w, 1.0)
        under = line and not closed and w > 1.4      # the dark bed of a pale line that follows
        width = w * (THIN if line and not under else 1.0) * self.k * (1.0 + (0.12 if under else 0.30) * slow + 0.14 * quick)
        if closed and line:      # pressed on the dark side, light or left out on the bright one
            if np.sum(p[:, 0] * np.roll(p[:, 1], -1) - np.roll(p[:, 0], -1) * p[:, 1]) < 0:
                nor = -nor
            side = nor @ LIGHT
            width = width * np.clip(0.62 + 0.34 * side + 0.30 * self._waver(n, 8.0 / u), 0.16, 1.25)
        if line and not under:   # the brush runs dry and is lifted
            dry = self._waver(n, 11.0 / u) + 0.25 * quick
            width = width * np.clip((dry + (1.25 if w >= 0.5 else 1.8)) / 0.6, 0, 1)
        if taper:
            t = np.linspace(0, 1, n)
            a, b = taper if isinstance(taper, tuple) else (taper, taper)
            f = np.ones(n)
            if a > 0:
                f *= np.clip(t / a, 0.10, 1) ** 0.7
            if b > 0:
                f *= np.clip((1 - t) / b, 0.10, 1) ** 0.7
            width = width * f
        if not line:
            self._ribbon(self.wall.canvas, q, width * 0.5, self._paint(color, alpha))
            rub = skia.Paint(AntiAlias=True)
            rub.setBlendMode(skia.BlendMode.kDstOut)
            self._ribbon(self.wall.ink, q, width * 0.5, rub)
            return
        c = INK + 0.7 * value + self.rng.uniform(-6, 14)
        self._ribbon(self.wall.ink, q, width * 0.5, self._paint((int(c * 1.03), int(c), int(c * 0.95)), alpha * self.rng.uniform(0.78, 1.0)))
        if w > 0.6 and n * u > 9 and self.rng.random() < 0.30:      # not found at the first go: a second, thinner line beside it
            a, b = sorted(self.rng.integers(0, n, 2))
            if b - a > 14:
                off = nor[a:b] * (self.rng.choice([-1, 1]) * self.rng.uniform(0.5, 1.1) * self.k * np.sin(np.linspace(0.3, 2.8, b - a)))[:, None]
                self._ribbon(self.wall.ink, q[a:b] + off, np.clip(width[a:b] * 0.25, 0.35, None) * np.sin(np.linspace(0.1, 3.0, b - a)), self._paint((int(c + 26), int(c + 24), int(c + 20)), 0.6))

    def stroke(self, points, w=None, color=SOOT, alpha=1.0, taper=0.25, closed=False, smooth=True):
        """One free brush line."""
        p = curve(points, closed) if smooth else np.asarray(points, float)
        self._stroke_px(self.px(p), w if w is not None else self.line * 0.7, color, alpha, closed, taper)

    def fold(self, points, w=0.7, deep=1.0):
        """A fold of cloth: a soft dark trough, a soft light ridge at its left, and a line that gets lost in it."""
        q = self.px(curve(points))
        q = _resample(q, 4.0, False)
        n = len(q)
        if n < 5:
            return
        t = np.linspace(0, 1, n)
        swell = np.sin(np.pi * np.clip(t * 0.9 + 0.1, 0, 1)) ** 0.7
        for off, half, v, al in ((0.75, 1.35, 0, 0.30), (0.25, 0.55, 0, 0.30), (-1.25, 0.8, 255, 0.16)):
            p = q + np.array([off * self.k, 0])
            paint = self._paint((v, v, v), al * deep, 0.55 * self.k)
            self._ribbon(self.wall.canvas, p, half * self.k * swell * (1 + 0.2 * self._waver(n, 12)), self._on(paint))
        self.stroke(points, w * 0.8, taper=(0.2, 0.6))

    def _on(self, paint):
        """Only where there is paint already."""
        paint.setBlendMode(skia.BlendMode.kSrcATop)
        return paint

    def soft(self, points, value, alpha=0.4, blur=1.0, smooth=True):
        """A breath of shadow or light on what is painted already."""
        p = curve(points, True) if smooth and not isinstance(points, np.ndarray) else np.asarray(points, float)
        self.wall.canvas.drawPath(_path([self.px(p)]), self._on(self._paint((value, value, value), alpha, blur * self.k)))

    # ---- shapes
    def shape(self, polys, fill, w=None, line=SOOT, shade=None, shade_by=(1.6, 0.6), light=None, light_by=(1.2, 0.5), smooth=True, hatch=True, flat=False):
        """A closed form: a wash, darker (`shade`, a value) towards its right and lower side, lighter (`light`) towards its left, then
        drawn round, not all the way; flat: only the wash. `polys`: spline points, or outlines when smooth is off, or a list of either; they are joined into one form."""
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
            rub = skia.Paint(AntiAlias=True)
            rub.setBlendMode(skia.BlendMode.kDstOut)
            self.wall.ink.drawPath(path, rub)
            if not flat:
                self._model(path, fill, shade, shade_by, light, light_by, hatch)
        w = self.line if w is None else w
        if w > 0:
            for loop in _loops(path):
                self._stroke_px(loop, w, line, 1.0, True, None)
        return path

    def _model(self, path, fill, shade, shade_by, light, light_by, hatch):
        """The form in the round: soft darks on one side in two goes, a soft light on the other, dry strokes over the shade."""
        box = path.getBounds()
        thick = min(box.width(), box.height()) / self.k
        if thick < 1.6 or isinstance(fill, tuple):
            return
        dark = shade if shade is not None else fill * 0.74
        pale = light if light is not None else fill + (255 - fill) * 0.16
        by = shade_by if shade is not None else (min(1.6, thick * 0.22), min(0.8, thick * 0.12))
        lb = light_by if light is not None else (min(1.5, thick * 0.20), 0.3)
        c = self.wall.canvas
        c.save()
        c.clipPath(path, doAntiAlias=True)
        for tone, b, side, grow, al in ((dark, by, -1.0, 1.9, 0.50), (dark * 0.86, by, -1.0, 0.9, 0.62), (pale, lb, 1.0, 1.3, 0.60)):
            d = np.array(b) * grow
            moved = skia.Path(path)
            moved.offset(float(side * d[0] * self.k), float(side * d[1] * self.k))
            try:
                rim = skia.Op(path, moved, skia.PathOp.kDifference_PathOp)
            except RuntimeError:      # skia gives up on a few knotted outlines
                continue
            if not rim.isEmpty():
                c.drawPath(rim, self._paint(tone, al, 0.42 * float(np.hypot(*d)) * self.k))
        if hatch and thick > 5:
            y, reach_ = box.top(), box.width() * 0.55
            while y < box.bottom():      # over the shade, with a nearly dry brush
                x0 = box.right() - reach_ * self.rng.uniform(0.35, 1.0)
                x = np.linspace(x0, box.right() + self.k, 9)
                bend = y + self.rng.uniform(1, 4) * self.k - (x - x0) * self.rng.uniform(0.15, 0.6)
                self._ribbon(c, np.stack([x, bend], 1), np.linspace(0.1, 1, 9) * self.k * self.rng.uniform(0.12, 0.42), self._paint(dark * 0.8, self.rng.uniform(0.10, 0.30)))
                y += self.k * self.rng.uniform(0.9, 3.0)
        c.restore()

    def clip(self, path):
        for c in (self.wall.canvas, self.wall.ink):
            c.save()
            c.clipPath(path, doAntiAlias=True)

    def unclip(self):
        self.wall.canvas.restore()
        self.wall.ink.restore()

    def limb(self, points, widths, fill, **kw):
        return self.shape([tube(points, widths)], fill, smooth=False, **kw)

    def dot(self, x, y, r, color=SOOT, ry=None):
        n = 14
        a = np.linspace(0, 2 * math.pi, n, endpoint=False)
        r = np.stack([r * np.cos(a), (ry or r) * np.sin(a)], 1) * self.rng.uniform(0.80, 1.15, (n, 1))
        q = self.px(np.array([[x, y]])) + r * self.k
        path = _path([curve([tuple(v) for v in q], True)])
        value = color[0] if isinstance(color, tuple) else color
        if value < 100:
            self.wall.ink.drawPath(path, self._paint(tuple(int(v) for v in ((INK + 0.7 * value) * np.array([1.03, 1, 0.95]))), 0.92))
        else:
            self.wall.canvas.drawPath(path, self._paint(color))
            rub = skia.Paint(AntiAlias=True)
            rub.setBlendMode(skia.BlendMode.kDstOut)
            self.wall.ink.drawPath(path, rub)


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
