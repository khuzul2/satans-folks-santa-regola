"""What the hand knows how to draw: hills, firs, houses, water, stones. Side views on the page, as on the woodcut maps of the time:
light from the left, so the right side takes the hatching. x to the right, y down, lengths in centimetres."""
from __future__ import annotations

import math

import numpy as np

import quill


def at(x: float, y: float, s: float, pts, mirror: bool = False) -> list:
    m = -1.0 if mirror else 1.0
    return [(x + px * s * m, y + py * s) for px, py in pts]


# -- land ---------------------------------------------------------------------------------------------------------

def hill(q: quill.Quill, x: float, y: float, w: float, h: float, wild: float = 0.5, shade: str | None = None, bare: bool = False, wipe: bool = True, deep: float = 1.0) -> list:
    """One hump with its foot at (x, y). `wild` 0: a rounded knoll, 1: a crag. `shade`: the region its hatching belongs to. `bare`: outline only.
    Returns its outline."""
    r = q.r
    lean = r.gauss(0.0, 0.10 + 0.05 * wild)
    top = (x + lean * w, y - h)
    left, right = x - w / 2 * r.uniform(0.92, 1.1), x + w / 2 * r.uniform(0.92, 1.1)

    def side(foot: float) -> list:
        n = r.choice((2, 3, 3, 4, 5)) if wild > 0.35 else r.choice((1, 2))
        pts = []
        for k in range(n):
            f = (k + r.uniform(0.35, 0.75)) / n                      # 0 top, 1 foot
            bulge = (0.20 if wild < 0.35 else 0.07) * math.sin(f * math.pi)
            ledge = (0.060 if k % 2 else -0.050) * wild * r.uniform(0.2, 1.7)
            px = top[0] + (foot - top[0]) * min(max(f + ledge + bulge * 0.4, 0.05), 0.98)
            py = top[1] + h * min(max(f ** (1.15 - 0.25 * wild) - bulge - ledge * 0.8, 0.02), 0.97)
            pts.append((px, py))
        return sorted(pts, key=lambda c: c[1])

    ls, rs = side(left), side(right)
    foot_l = (left - w * 0.03, y + r.uniform(-0.02, 0.05) * h)
    foot_r = (right + w * 0.04, y + r.uniform(-0.02, 0.06) * h)
    kind = "knoll" if wild < 0.35 else r.choice(("crag", "crag", "crag", "crag", "twin", "twin", "cliff")) if h > 0.75 else "crag"
    if kind == "knoll":
        crown = [(top[0] - w * 0.09, top[1] + h * 0.035), top, (top[0] + w * 0.09, top[1] + h * 0.05)]
    elif kind == "twin":                                              # two heads, one always lower
        gap, low = w * r.uniform(0.18, 0.28), h * r.uniform(0.08, 0.24)
        if r.random() < 0.5:
            crown = [(top[0] - gap, top[1] + low), (top[0] - gap * 0.45, top[1] + low + h * r.uniform(0.08, 0.16)), top]
        else:
            crown = [top, (top[0] + gap * 0.5, top[1] + low + h * r.uniform(0.06, 0.14)), (top[0] + gap, top[1] + low)]
    elif kind == "cliff":                                             # a wall with a long brow
        half, tip = w * r.uniform(0.14, 0.22), r.choice((-1.0, 1.0)) * r.uniform(0.05, 0.12) * h
        crown = [(top[0] - half, top[1] + 0.09 * h - tip), (top[0] - half * r.uniform(0.2, 0.6), top[1] + h * r.uniform(-0.04, 0.02)), (top[0] + half * r.uniform(0.1, 0.5), top[1] + h * r.uniform(0.05, 0.12)), (top[0] + half, top[1] + 0.09 * h + tip)]
    else:
        crown = [top]
    if len(crown) > 1 and kind != "knoll":
        ls = [p for p in ls if p[1] > crown[0][1] + 0.04 * h and p[0] < crown[0][0]]
        rs = [p for p in rs if p[1] > crown[-1][1] + 0.04 * h and p[0] > crown[-1][0]]
    shape = [foot_l] + ls[::-1] + crown + rs + [foot_r]
    if wipe:
        q.s.wipe([(a + q.shift[0], b + q.shift[1]) for a, b in quill.spline(shape, 0.06).tolist()] + [(foot_r[0] + q.shift[0], foot_r[1] + 0.05 * h + q.shift[1]), (foot_l[0] + q.shift[0], foot_l[1] + 0.05 * h + q.shift[1])])
    own = q.region
    # the outline: up the light side thin, down the dark side heavy, in one pull or in two
    q.line([foot_l] + ls[::-1] + crown, 0.036, (0.4, 0.9, 0.95))
    q.line(crown[-1:] + rs + [foot_r], 0.052, (1.05, 1.15, 0.4))
    if r.random() < 0.16:                                             # the dark side a second time
        a = quill.spline(crown[-1:] + rs, 0.05)
        k = len(a)
        q.line((a[int(k * 0.15):max(int(k * r.uniform(0.5, 0.95)), int(k * 0.15) + 3)] + np.array([0.018, 0.012])).tolist(), 0.034, (0.7, 1.0, 0.4))
    if bare:
        return shape
    if shade is not None:
        q.region = shade
    ph = q.phase
    q.phase = ph + 0.3
    rr = quill.spline(crown[-1:] + rs + [foot_r], 0.03)
    if kind == "knoll":                                               # a knoll: strokes hang from the dark side, following the round
        n = max(4, int(length_of(rr) / 0.090))
        for k in range(n):
            f = (k + r.uniform(0.2, 0.8)) / n
            if f > 0.9 or (f < 0.04):
                continue
            a = rr[int(f * (len(rr) - 1))]
            L = h * r.uniform(0.24, 0.52) * (1.0 - 0.45 * f) * deep
            q.tick(a[0] - 0.012 * w, a[1] + 0.03 * h, 98.0 + 26.0 * (0.5 - f) + r.gauss(0.0, 4.0), min(L, y - a[1] + 0.02), 0.026, 0.06)
        for k in range(r.choice((0, 1, 2, 3))):
            a = quill.spline([foot_l] + ls[::-1] + crown, 0.03)
            b = a[int(r.uniform(0.25, 0.8) * (len(a) - 1))]
            q.tick(b[0] + 0.05 * w, b[1] + 0.10 * h, r.uniform(100.0, 125.0), h * r.uniform(0.08, 0.16), 0.02)
    elif kind == "cliff":                                             # strokes hang from the brow like water, longer where the wall is dark
        brow = quill.spline(crown + rs, 0.03)
        x0, x1 = crown[0][0], max(p[0] for p in [crown[-1]] + rs)
        bx = x0 + 0.05 * w
        while bx < x1:
            f = (bx - x0) / max(x1 - x0, 1e-6)
            by = float(np.interp(bx, brow[:, 0], brow[:, 1]))
            L = h * r.uniform(0.16, 0.34) * (0.8 + 1.1 * f) * deep
            if r.random() < 0.72 + 0.25 * f:
                q.line([(bx, by + 0.025 * h), (bx + r.gauss(0.0, 0.010), by + L * 0.5), (bx + r.gauss(0.012, 0.014), min(by + L, y - 0.03 * h))], 0.027 if f < 0.5 else 0.032, (0.9, 1.0, 0.35), shake=0.7)
            bx += r.uniform(0.060, 0.115) * (1.25 - 0.45 * f)
        ly = top[1] + h * r.uniform(0.40, 0.55)                       # a ledge under it, and scree
        q.line([(x0 + 0.02 * w, ly), ((x0 + x1) / 2, ly + 0.06 * h), (x1 - 0.02 * w, ly + 0.02 * h)], 0.026, (0.4, 0.9, 0.3), shake=1.4)
        for k in range(r.choice((2, 3, 5))):
            q.tick(r.uniform(x0, x1), ly + h * r.uniform(0.14, 0.30), r.uniform(58.0, 100.0), h * r.uniform(0.06, 0.14), 0.024)
    else:                                                             # a crag: a rib runs down from the top, the dark lies to its right
        rib = [top]
        cx, cy = top
        if kind == "twin":
            rr = quill.spline(crown[crown.index(top):] + rs + [foot_r], 0.03)
        down = r.uniform(0.62, 0.92) * h
        n = r.choice((3, 4, 5, 6))
        for k in range(1, n + 1):
            cx += w * (0.075 if k % 2 else -0.045) * r.uniform(0.4, 1.7) - lean * w * 0.12 + w * 0.006
            cy = top[1] + down * k / n * r.uniform(0.92, 1.06)
            rib.append((cx, cy))
        q.line(rib, 0.036, (1.0, 0.95, 0.35))
        rp = quill.spline(rib, 0.03)
        face = rp.tolist() + [(min(rp[-1, 0] + 0.10 * w, foot_r[0]), y - 0.02 * h), ((rp[-1, 0] + foot_r[0]) / 2, y)] + rr[::-1].tolist()
        ang = math.degrees(math.atan2(h, w * 0.5)) + r.uniform(-6.0, 6.0)
        q.hatch(face, ang, r.uniform(0.074, 0.098), 0.031, keep=min(1.0, 0.60 + 0.36 * deep * r.random()), short=0.22, fan=r.uniform(-8.0, 10.0), first=1.0)
        if r.random() < 0.68 * deep:                                  # the darkest corner under the top gets a second layer
            k = int(len(rp) * r.uniform(0.35, 0.65))
            j = int(np.argmin(np.abs(rr[:, 1] - rp[k, 1])))
            q.hatch(rp[: k + 1].tolist() + rr[: j + 1][::-1].tolist(), ang + r.uniform(30.0, 44.0), 0.080, 0.026, short=0.25, keep=0.85)
        for k in range(r.choice((1, 2, 3, 4))):                       # cracks and ledges on the light side
            f = r.uniform(0.18, 0.80)
            i = int(f * (len(rp) - 1))
            lx = np.interp(rp[i, 1], [top[1], y], [top[0], left])
            bx = rp[i, 0] + (lx - rp[i, 0]) * r.uniform(0.2, 0.7)
            q.tick(bx, rp[i, 1], 180.0 - ang + r.gauss(0.0, 8.0), h * r.uniform(0.10, 0.24), 0.024, 0.08)
            if r.random() < 0.5:
                q.tick(bx + 0.05, rp[i, 1] + 0.03, 180.0 - ang + r.gauss(0.0, 8.0), h * r.uniform(0.06, 0.14), 0.022, 0.08)
    q.phase = ph
    q.region = own
    return shape


def length_of(p: np.ndarray) -> float:
    return quill.length(p)


def fir(q: quill.Quill, x: float, y: float, h: float, kind: int | None = None) -> None:
    """A fir as the hand draws the hundredth of them: a stem and boughs that hang, or a zigzag in one pull."""
    r = q.r
    lean = r.gauss(0.0, 0.05) * h
    kind = r.choice((0, 0, 0, 1, 2)) if kind is None else kind
    wide = h * r.uniform(0.40, 0.56)
    q.s.wipe([(x + lean + q.shift[0], y - h + q.shift[1]), (x + wide * 0.42 + q.shift[0], y - h * 0.16 + q.shift[1]), (x - wide * 0.42 + q.shift[0], y - h * 0.16 + q.shift[1])])
    if kind == 0:
        q.line([(x + lean, y - h), (x + lean * 0.5, y - h * 0.5), (x, y)], 0.030, (0.5, 0.9, 1.1), shake=0.5)
        n = max(3, int(round(h / 0.105)))
        for k in range(n):
            f = (k + 0.7 + r.uniform(-0.12, 0.12)) / (n + 0.55)
            half = wide * 0.5 * (0.22 + 0.86 * f) * r.uniform(0.8, 1.18)
            by = y - h * (1.0 - 0.86 * f)
            bx = x + lean * (1.0 - f)
            drop = h * 0.075 * r.uniform(0.6, 1.4)
            if r.random() < 0.93:
                q.line([(bx + 0.005, by), (bx + half * 0.55, by + drop * 0.5), (bx + half, by + drop * 1.3)], 0.034, (1.0, 1.0, 0.45), shake=0.3, blob=0.02)
            if r.random() < 0.88:
                q.line([(bx - 0.005, by + 0.008), (bx - half * 0.5, by + drop * 0.5), (bx - half * 0.94, by + drop * 1.3)], 0.024, (0.9, 0.9, 0.4), shake=0.3, blob=0.02)
    elif kind == 1:
        q.line([(x + lean, y - h), (x + lean * 0.4, y - h * 0.5), (x, y)], 0.032, (0.6, 0.9, 1.1), shake=0.4)      # in haste: the stem, then boughs that all hang one way
        n = max(3, int(round(h / 0.12)))
        for k in range(n):
            f = (k + 0.8 + r.uniform(-0.15, 0.15)) / (n + 0.5)
            half = wide * 0.5 * (0.25 + 0.85 * f) * r.uniform(0.8, 1.2)
            by, bx = y - h * (1.0 - 0.80 * f), x + lean * (1.0 - f)
            q.line([(bx - half, by + 0.06 * h), (bx, by - 0.015 * h), (bx + half, by + 0.075 * h)], 0.036, (0.6, 1.0, 0.9), shake=0.4, blob=0.03)
    else:                                                             # a narrow spire, dark on the right
        side = [(x + lean, y - h), (x + wide * 0.13, y - h * 0.62), (x + wide * 0.30, y - h * 0.18)]
        q.line(side, 0.036, (0.6, 1.1, 0.8), shake=0.5)
        q.line([(x + lean, y - h), (x - wide * 0.12, y - h * 0.6), (x - wide * 0.27, y - h * 0.17)], 0.024, (0.6, 0.9, 0.6), shake=0.5)
        for k in range(max(3, int(h / 0.12))):
            f = 0.22 + 0.62 * (k + r.random()) / max(3, int(h / 0.12))
            q.tick(x + lean * (1 - f) + 0.004, y - h * (1 - f), r.uniform(28.0, 50.0), wide * 0.30 * (0.35 + f), 0.024)
        q.line([(x, y - h * 0.17), (x, y)], 0.034, (1.0, 1.0, 0.8), shake=0.2)


def bare_tree(q: quill.Quill, x: float, y: float, h: float, lean: float = 0.1) -> None:
    r = q.r
    tip = (x + lean * h, y - h)
    trunk = [(x, y), (x + lean * h * 0.15, y - h * 0.4), (x + lean * h * 0.7, y - h * 0.7), tip]
    q.line(trunk, 0.055, (1.1, 0.85, 0.25), shake=0.6, flat=0.5)
    p = quill.spline(trunk, 0.02)
    for k, (f, side, L) in enumerate(((0.42, -1, 0.36), (0.52, 1, 0.42), (0.66, -1, 0.30), (0.76, 1, 0.26), (0.86, -1, 0.18))):
        a = p[int(f * (len(p) - 1))]
        L = L * h * r.uniform(0.8, 1.2)
        e = (a[0] + side * L * 0.75, a[1] - L * 0.62)
        q.line([tuple(a), (a[0] + side * L * 0.42, a[1] - L * 0.18), e], 0.032, (1.0, 0.8, 0.25), shake=0.6, flat=0.4)
        q.line([(a[0] + side * L * 0.42, a[1] - L * 0.18), (a[0] + side * L * 0.40, a[1] - L * 0.62)], 0.022, (0.9, 0.7, 0.25), shake=0.5)


def tuft(q: quill.Quill, x: float, y: float, s: float = 0.10) -> None:
    for a, L in ((-118.0, 0.8), (-92.0, 1.0), (-64.0, 0.75)):
        if q.r.random() < 0.85:
            q.tick(x + q.r.gauss(0.0, 0.01), y, a + q.r.gauss(0.0, 7.0), s * L * q.r.uniform(0.8, 1.2), 0.022, 0.08)


def water(q: quill.Quill, pts, wide: float, combs: int = 3, spring: float = 1.0) -> None:
    """A stream: two banks that don't match and the water combed between them."""
    r = q.r
    p = quill.spline(pts, 0.05)
    d = np.gradient(p, axis=0)
    nrm = np.stack([-d[:, 1], d[:, 0]], 1) / np.maximum(np.hypot(d[:, 0], d[:, 1]), 1e-9)[:, None]
    n = len(p)
    s = np.linspace(0.0, quill.length(p), n)
    vary = np.interp(s, np.arange(0, s[-1] + 1.0, 0.8), [r.uniform(0.75, 1.25) for _ in np.arange(0, s[-1] + 1.0, 0.8)])
    vary = vary * np.clip(spring + (1.0 - spring) * s / 1.6, 0.0, 1.0)

    def pull(off, a, b, w, press):
        i, j = int(a * (n - 1)), int(b * (n - 1))
        if j - i > 3:
            q.line((p[i:j + 1] + nrm[i:j + 1] * (off * wide * vary[i:j + 1])[:, None])[::4].tolist() + [tuple(p[j] + nrm[j] * off * wide * vary[j])], w, press, shake=0.7)

    for side in (-0.5, 0.5):
        f = r.uniform(0.0, 0.30) / max(s[-1], 0.5)
        while f < 1.0 - r.uniform(0.01, 0.25) / max(s[-1], 0.5):                                              # the banks in pulls of a hand's reach, with gaps
            L = r.uniform(1.4, 2.8) / max(s[-1], 0.5)
            pull(side, f, min(1.0, f + L), 0.034 if side < 0 else 0.042, (0.7, 1.0, 0.55))
            f += L + r.uniform(0.0, 0.05) / max(s[-1], 0.5)
    for k in range(combs):
        off = -0.5 + (k + 1.0) / (combs + 1.0)
        f = r.uniform(0.0, 0.45) / max(s[-1], 0.5)
        while f < 0.97:
            L = r.uniform(0.35, 1.3) / max(s[-1], 0.5)
            pull(off + r.gauss(0.0, 0.03), f, min(1.0, f + L), 0.021, (0.7, 0.9, 0.35))
            f += L + r.uniform(0.10, 0.45) / max(s[-1], 0.5)


def road(q: quill.Quill, pts, wide: float, kind: str = "road") -> None:
    """`road`: two lines and what the carts left; `lane`: two thin broken lines; `path`: single short strokes, as steps."""
    r = q.r
    p = quill.spline(pts, 0.03)
    d = np.gradient(p, axis=0)
    nrm = np.stack([-d[:, 1], d[:, 0]], 1) / np.maximum(np.hypot(d[:, 0], d[:, 1]), 1e-9)[:, None]
    total = quill.length(p)
    n = len(p)
    if kind == "path":
        s = r.uniform(0.0, 0.05)
        while s < total - 0.05:
            L = r.uniform(0.09, 0.19)
            i, j = int(s / total * (n - 1)), min(n - 1, int((s + L) / total * (n - 1)))
            o = r.gauss(0.0, 0.012)
            if j > i:
                q.line([tuple(p[i] + nrm[i] * o), tuple(p[j] + nrm[j] * o)], 0.038, (1.0, 1.0, 0.6), shake=0.3, blob=0.05)
            s += L + r.uniform(0.09, 0.17)
        return
    w = 0.036 if kind == "road" else 0.027
    step = (1.1, 2.6) if kind == "road" else (0.35, 1.1)
    hole = (0.0, 0.10) if kind == "road" else (0.04, 0.16)
    lines = {-0.5: r.uniform(0.0, 0.05), 0.5: r.uniform(0.0, 0.05)}
    vary = np.interp(np.linspace(0, total, n), np.arange(0, total + 0.8, 0.7), [r.uniform(0.82, 1.2) for _ in np.arange(0, total + 0.8, 0.7)])
    while min(lines.values()) < total - 0.05:                         # both sides grow together, so the road is drawn from its beginning to its end
        side = min(lines, key=lines.get)
        s = lines[side]
        L = r.uniform(*step)
        i, j = int(s / total * (n - 1)), min(n - 1, int((s + L) / total * (n - 1)))
        if j - i > 2:
            seg = p[i:j + 1] + nrm[i:j + 1] * (side * wide * vary[i:j + 1])[:, None]
            q.line(np.vstack([seg[::5], seg[-1:]]), w * (1.12 if side > 0 else 0.95), (0.8, 1.0, 0.6), shake=0.8)
        if kind == "road":
            for _ in range(int(L / 0.5)):
                k = r.randint(i, j)
                o = r.uniform(-0.24, 0.24) * wide
                a = p[k] + nrm[k] * o
                if r.random() < 0.6:
                    b = p[min(k + r.randint(3, 6), n - 1)] + nrm[min(k + 4, n - 1)] * o
                    q.line([tuple(a), tuple(b)], 0.022, (0.8, 0.9, 0.3), shake=0.3)
                else:
                    q.dot(a[0], a[1], r.uniform(0.018, 0.03))
        lines[side] = s + L + r.uniform(*hole)


# -- what people built --------------------------------------------------------------------------------------------

def thatch(q: quill.Quill, eave_l, ridge_l, ridge_r, eave_r, gap: float = 0.095, ragged: bool = True, dark: bool = False) -> None:
    """A roof of straw: the outline, the eaves cut unevenly, strokes that fall with the straw and crowd on the right."""
    r = q.r
    q.line([eave_l, ((eave_l[0] + ridge_l[0]) / 2 - 0.015, (eave_l[1] + ridge_l[1]) / 2 - 0.01), ridge_l], 0.036, (0.7, 1.0, 0.9), shake=0.6)
    q.line([ridge_l, ((ridge_l[0] + ridge_r[0]) / 2, (ridge_l[1] + ridge_r[1]) / 2 + 0.012), ridge_r], 0.040, (0.8, 1.0, 0.9), shake=0.6)
    q.line([ridge_r, ((eave_r[0] + ridge_r[0]) / 2 + 0.015, (eave_r[1] + ridge_r[1]) / 2 - 0.01), eave_r], 0.046, (1.0, 1.1, 0.8), shake=0.6)
    wide = eave_r[0] - eave_l[0]
    if ragged:
        k, x = 0, eave_l[0]
        pts = [eave_l]
        while x < eave_r[0] - 0.05:
            x += r.uniform(0.05, 0.10)
            k += 1
            f = min(1.0, (x - eave_l[0]) / wide)
            pts.append((min(x, eave_r[0]), eave_l[1] + (eave_r[1] - eave_l[1]) * f + (0.018 if k % 2 else -0.012) * r.uniform(0.4, 1.5)))
        q.line(pts + [eave_r], 0.034, (0.8, 1.0, 0.8), shake=0.2)
    else:
        q.line([eave_l, eave_r], 0.036, shake=0.6)
    n = max(4, int(wide / gap))
    for k in range(n):
        f = (k + r.uniform(0.25, 0.75)) / n
        if not dark and f < 0.62 and r.random() < 0.45:
            continue
        top = (ridge_l[0] + (ridge_r[0] - ridge_l[0]) * f, ridge_l[1] + (ridge_r[1] - ridge_l[1]) * f)
        low = (eave_l[0] + wide * f, eave_l[1] + (eave_r[1] - eave_l[1]) * f)
        a = r.uniform(0.02, 0.45) if f < 0.62 else r.uniform(0.0, 0.15)
        b = min(1.0, a + (r.uniform(0.25, 0.5) if f < 0.62 else r.uniform(0.6, 0.95)))
        q.line([(top[0] + (low[0] - top[0]) * t, top[1] + (low[1] - top[1]) * t) for t in (a, (a + b) / 2, b)], 0.023, (0.9, 0.9, 0.4), shake=0.4, blob=0.03)


def chimney(q: quill.Quill, x: float, y: float, w: float, h: float, smoke: float = 0.0) -> None:
    q.s.wipe([(x - w / 2 + q.shift[0], y - h + q.shift[1]), (x + w / 2 + q.shift[0], y - h + q.shift[1]), (x + w / 2 + q.shift[0], y + q.shift[1]), (x - w / 2 + q.shift[0], y + q.shift[1])])
    q.edges([(x - w / 2, y), (x - w / 2, y - h), (x + w / 2, y - h), (x + w / 2, y)], 0.032, closed=False, over=0.02)
    q.line([(x - w * 0.72, y - h), (x + w * 0.72, y - h)], 0.042, shake=0.3)
    q.hatch([(x, y - h), (x + w / 2, y - h), (x + w / 2, y), (x, y)], 90.0, 0.06, 0.022)
    if smoke > 0.0:
        q.curl(x, y - h - 0.03, smoke)
        q.curl(x + 0.03, y - h - 0.04, smoke * 0.55, 0.45, 0.018)


def door(q: quill.Quill, x: float, y: float, w: float, h: float, arch: bool = False) -> None:
    if arch:
        pts = [(x - w / 2, y)] + [(x - math.cos(a) * w / 2, y - h + w / 2 - math.sin(a) * w / 2) for a in np.linspace(0.0, math.pi, 7)] + [(x + w / 2, y)]
        q.line(pts, 0.030, shake=0.4)
    else:
        pts = [(x - w / 2, y), (x - w / 2, y - h), (x + w / 2, y - h), (x + w / 2, y)]
        q.edges(pts, 0.030, closed=False, over=0.015)
    c = np.array([x, y - h / 2])
    q.black((c + (np.array(pts) - c) * 0.80).tolist(), 84.0, 0.036)


def window(q: quill.Quill, x: float, y: float, w: float, h: float, arch: bool = False, lit: bool = False) -> None:
    if arch:
        pts = [(x - w / 2, y)] + [(x - math.cos(a) * w / 2, y - h + w / 2 - math.sin(a) * w / 2) for a in np.linspace(0.0, math.pi, 6)] + [(x + w / 2, y)]
    else:
        pts = [(x - w / 2, y), (x - w / 2, y - h), (x + w / 2, y - h), (x + w / 2, y)]
    if lit:
        q.edges(pts, 0.026, over=0.012)
        q.line([(x, y), (x, y - h)], 0.020, shake=0.2)
        q.line([(x - w / 2, y - h * 0.5), (x + w / 2, y - h * 0.5)], 0.020, shake=0.2)
    else:
        q.black(pts, 88.0, 0.030)


def ground(q: quill.Quill, x0: float, x1: float, y: float, w: float = 0.030) -> None:
    """The line a thing stands on: it runs out, breaks off and gets a few strokes under it."""
    r = q.r
    q.line([(x0, y + r.gauss(0, 0.01)), ((x0 + x1) / 2, y + r.uniform(-0.01, 0.025)), (x1, y + r.gauss(0, 0.01))], w, (0.35, 1.0, 0.3), shake=0.9)
    for _ in range(r.choice((1, 2, 3))):
        a = r.uniform(x0 + (x1 - x0) * 0.45, x1)
        q.line([(a, y + r.uniform(0.04, 0.07)), (a + r.uniform(0.10, 0.26), y + r.uniform(0.035, 0.075))], 0.022, (0.8, 0.8, 0.3), shake=0.4)


def cottage(q: quill.Quill, x: float, y: float, w: float, h: float, side: int = 1, roof: str = "thatch", smoke: float = 0.0, chim: float | None = None, gable: float = 0.38,
            doorway: bool = True, windows: int = 1, wall: float = 0.32) -> dict:
    """A house seen from a little above and to one side: its gable or hip, then its long side. `side` 1: the long side goes to the right."""
    r = q.r
    sx = float(side)
    g = w * gable
    x0 = x - sx * w / 2
    c = x0 + sx * g                                                  # the corner between the two walls
    x1 = x + sx * w / 2
    wh = h * wall
    up = 0.045 * w                                                   # the far ends stand a little higher on the page
    ridge_y = y - h
    peak = x0 + sx * g * 0.5 + (0.0 if roof != "thatch" else sx * g * 0.16)
    far = x1 - sx * (0.02 * w if roof != "thatch" else 0.20 * w)
    ov = 0.045 * w
    body = [(x0, y - up * 0.4), (x0 - sx * ov, y - wh - up * 0.3 + 0.02), (peak, ridge_y), (far, ridge_y + 0.01), (x1 + sx * ov, y - wh - up), (x1, y - up), (c, y)]
    q.s.wipe([(a + q.shift[0], b + q.shift[1]) for a, b in body])
    # walls
    q.edges([(x0, y - up * 0.4), (x0, y - wh - up * 0.3)], 0.034, closed=False)
    q.edges([(c, y), (c, y - wh)], 0.036, closed=False, over=0.015)
    q.edges([(x1, y - up), (x1, y - wh - up)], 0.040 if side > 0 else 0.034, closed=False)
    q.line([(x0 - sx * 0.03, y - up * 0.4), (c, y)], 0.034, shake=0.6)
    q.line([(c, y), (x1 + sx * 0.05, y - up)], 0.034, (0.9, 1.0, 0.5), shake=0.6)
    # roof
    el, er = (x0 - sx * ov, y - wh - up * 0.3 + 0.02), (x1 + sx * ov, y - wh - up + 0.01)
    ec = (c + sx * ov * 0.2, y - wh + 0.03)
    if roof == "thatch":                                             # hipped, heavy, hanging low
        a, b = (ec, (peak, ridge_y)), ((far, ridge_y + 0.01), er)
        if side > 0:
            thatch(q, a[0], a[1], b[0], b[1])
            q.line([el, ((el[0] + peak) / 2 - 0.02 * sx, (el[1] + ridge_y) / 2 - 0.012), (peak, ridge_y)], 0.036, (0.8, 1.0, 0.8), shake=0.6)
            q.line([el, ((el[0] + ec[0]) / 2, (el[1] + ec[1]) / 2 + 0.012), ec], 0.034, shake=0.4)
            q.hatch([el, (peak, ridge_y), ec], 104.0, 0.13, 0.021, keep=0.55, short=0.3)
        else:
            thatch(q, er, (far, ridge_y + 0.01), (peak, ridge_y), ec)
            q.line([(peak, ridge_y), ((el[0] + peak) / 2 + 0.02, (el[1] + ridge_y) / 2 - 0.012), el], 0.044, (0.9, 1.1, 0.8), shake=0.6)
            q.line([ec, ((el[0] + ec[0]) / 2, (el[1] + ec[1]) / 2 + 0.012), el], 0.034, shake=0.4)
            q.hatch([ec, (peak, ridge_y), el], 72.0, 0.075, 0.024, keep=0.95)
    else:                                                            # a gable of stone and a roof of boards or slabs
        q.line([el, (peak, ridge_y)], 0.038, shake=0.5)
        q.line([(peak, ridge_y), ec], 0.040, shake=0.5)
        q.line([(peak, ridge_y), (far + sx * ov, ridge_y + 0.01)], 0.040, shake=0.6)
        q.line([(far + sx * ov, ridge_y + 0.01), er], 0.042, shake=0.5)
        q.line([ec, er], 0.038, shake=0.6)
        slab = [(peak, ridge_y), (far + sx * ov, ridge_y + 0.01), er, ec]
        lines = 3 if roof == "shingle" else 0
        for k in range(1, lines + 1):
            f = k / (lines + 1.0)
            a = (peak + (ec[0] - peak) * f, ridge_y + (ec[1] - ridge_y) * f)
            b = (far + sx * ov + (er[0] - far - sx * ov) * f, ridge_y + 0.01 + (er[1] - ridge_y) * f)
            q.line([a, ((a[0] + b[0]) / 2, (a[1] + b[1]) / 2 + 0.01), b], 0.022, (0.8, 0.9, 0.4), shake=0.5)
            m = max(3, int(abs(b[0] - a[0]) / 0.13))
            for j in range(m):
                t = (j + r.uniform(0.2, 0.8)) / m
                if r.random() < (0.5 if t * sx < 0.5 * sx else 0.85):
                    q.tick(a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t - h * 0.10, 84.0 + r.gauss(0, 5), h * 0.095, 0.020)
        if side > 0:
            q.hatch([((peak + far) / 2 + 0.2 * w, ridge_y), slab[1], slab[2], ((ec[0] + er[0]) / 2 + 0.2 * w, ec[1])], 80.0, 0.085, 0.022)
        else:
            q.hatch([el, (peak, ridge_y), ec, (c, y), (x0, y - up * 0.4)], 82.0, 0.080, 0.022, keep=0.9)
    # holes
    out = {"c": c, "wh": wh, "up": up, "x0": x0, "x1": x1, "ridge": (peak, ridge_y), "far": (far, ridge_y)}
    long = abs(x1 - c)
    if doorway:
        dx = c + sx * long * 0.28
        door(q, dx, y - up * 0.28 - 0.005, max(0.12, w * 0.11), wh * 0.78)
    for k in range(windows):
        wx = c + sx * long * (0.62 + 0.24 * k)
        window(q, wx, y - wh * 0.42 - up * 0.6, max(0.075, w * 0.062), wh * 0.32)
    if side < 0:
        q.hatch([(x0, y - up * 0.4), (x0, y - wh - up * 0.3), (c, y - wh), (c, y)], 80.0, 0.080, 0.022, keep=0.92)
    else:
        q.hatch([(x1 - 0.16 * w, y - wh - up), (x1, y - wh - up), (x1, y - up), (x1 - 0.12 * w, y - up)], 86.0, 0.065, 0.021, keep=0.9)
    if chim is not None:
        cx = peak + (far - peak) * chim
        chimney(q, cx, ridge_y + 0.05, max(0.12, w * 0.085), h * 0.24, smoke)
    ground(q, min(x0, x1) - 0.12, max(x0, x1) + 0.16, y + 0.035)
    return out


def fence(q: quill.Quill, pts, h: float = 0.16, gap: float = 0.12) -> None:
    r = q.r
    p = quill.resample(np.asarray(pts, float), 0.02)
    total = quill.length(p)
    s = 0.0
    while s <= total:
        a = p[min(len(p) - 1, int(s / total * (len(p) - 1)))]
        q.line([(a[0] + r.gauss(0, 0.012), a[1] - h * r.uniform(0.85, 1.2)), (a[0], a[1] + 0.01)], 0.028, (0.9, 1.0, 0.8), shake=0.2, blob=0.05)
        s += gap * r.uniform(0.75, 1.3)
    for f in (0.35, 0.72):
        q.line([(a[0], a[1] - h * f + r.gauss(0, 0.008)) for a in p[:: max(1, len(p) // 5)]], 0.024, (0.8, 1.0, 0.6), shake=0.7)


def cross(q: quill.Quill, x: float, y: float, h: float, w: float = 0.05, lean: float = 0.0) -> None:
    q.line([(x + lean * h, y - h), (x, y)], w, (1.0, 1.0, 1.0), shake=0.4, flat=0.6)
    q.line([(x + lean * h * 0.68 - h * 0.27, y - h * 0.70), (x + lean * h * 0.68 + h * 0.27, y - h * 0.68)], w, (1.0, 1.0, 0.8), shake=0.4, flat=0.6)
