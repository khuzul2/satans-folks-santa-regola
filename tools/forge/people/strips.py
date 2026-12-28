"""The strip above the parts in every atlas: hair and beard cards, brows and lashes, and the eye (read by head.py)."""
from base import *

import mantle
from noise3 import value

S0, ROW = 0.895, 0.0244                       # where the cards start, and their height
SOLID = (0.8885, 0.8915)                      # one tone: u 0.05-0.45 brows, 0.55-0.80 lashes
EYE = (0.935, 0.945, 0.047)                   # centre and radius of the eye
BLIND = (0.8715, 0.945, 0.0145)               # the same of a second one, clouded and coarser (eyes.blind: its side)
MOUTH = (0.858, 0.9315, 0.027)                # corner and side of the mouth's colours (face.py), in the same place ...
MOUTH_BLIND = (0.854, 0.962, 0.027)           # ... and above it for who has a blind eye


def cell(kind: str, k: int) -> tuple:
    """Rectangle (u0, u1, v0, v1) of card `k`; strands run along u."""
    if kind == "hair":
        r, c = k % 3, k // 3
        return .002 + c * .427, .002 + c * .427 + .423, S0 + ROW * (r + 1) + .0006, S0 + ROW * (r + 2) - .0006
    return .002 + k * .1425, .002 + k * .1425 + .139, S0 + .0006, S0 + ROW - .0006


def rgb(c):
    return np.array([int(c[i:i + 2], 16) for i in (1, 3, 5)], np.float32) / 255


def paint(p) -> np.ndarray:
    """Paints into the arrays of the Painter `p` and returns the alpha."""
    S, A, N, R, M, O = p.S, p.A, p.Nm, p.R, p.M, p.O
    hair = {"colour": "#342a22", "grey": 0.25, "grey_colour": "#4d463e", **p.rec.get("hair", {})}
    beard = {"grey": hair["grey"], **(p.rec.get("beard") or {})}
    alpha = np.full((S, S), 255, np.uint8)
    rng = np.random.default_rng(p.seed + 2)
    fine = S / 4096

    def card(rect, ns, clumps, wave, amp, tip, grey, thick, tones=None, root=.38, point=0.0) -> None:
        dark, light = tones or (hair["colour"], hair["grey_colour"])
        x0, x1, y0, y1 = [int(round(q * S)) for q in rect]
        W, H = x1 - x0, y1 - y0
        x = np.arange(W) / (W - 1)
        yy = np.arange(H)[:, None]
        D = np.full((H, W), -1, np.float32)
        T = np.zeros((H, W, 3), np.float32)
        Ht, a = np.zeros((H, W), np.float32), np.zeros((H, W), np.float32)
        cc = (np.arange(clumps) + .5) / clumps + rng.normal(0, .05, clumps)
        cp, cw = rng.uniform(0, 6.28, (clumps, 3)), rng.uniform(*wave, clumps)
        for _ in range(ns):
            c, r0, o = rng.integers(clumps), rng.uniform(.03, .97), rng.normal(0, .055)
            conv = .35 + .65 * np.clip(x * 1.5, 0, 1)
            path = r0 * (1 - conv) + (cc[c] + o * (1 + .9 * x ** 2)) * conv
            path = path + amp * np.clip(x * 2.2, 0, 1) * (np.sin(6.283 * cw[c] * x + cp[c, 0]) * .8 + .35 * np.sin(6.283 * cw[c] * 2.1 * x + cp[c, 1]))
            path = path + rng.normal(0, .012) * np.sin(6.283 * rng.uniform(2, 6) * x + rng.uniform(0, 6.28))
            L, r1 = rng.beta(5, 1.6) * (1 - tip) + tip, rng.beta(1.2, 4) * .16
            path = .5 + (path - .5) * (1 - point * x ** 1.6)
            path = .04 + .92 * np.clip(path, 0, 1)
            w = max(.42, thick * fine) * rng.uniform(.6, 1.25) * np.clip((L - x) / .18, 0, 1) ** .6 * np.clip((x - r1) / .05, 0, 1)
            d = abs(yy - path * H)
            cov = np.clip(w + .5 - d, 0, 1) * (x < L) * (x > r1)
            z = rng.random()
            m = (cov > .25) & (z > D)
            base = rgb(light) if rng.random() < grey else rgb(dark)
            sh = (.55 + .55 * np.clip(1 - d / (w + .6), 0, 1)) * rng.uniform(.78, 1.2)
            D[m] = z
            T[m] = (base[None, None] * sh[..., None])[m]
            Ht[m] = (z * .6 + np.clip(1 - d / (w + .6), 0, 1) * .5)[m]
            a = np.maximum(a, cov)
        for _ in range(6):                      # colour under the clear parts
            if not (D < 0).any():
                break
            for q in (1, -1):
                sh, dq = np.roll(T, q, 0), np.roll(D, q, 0)
                m = (D < 0) & (dq >= 0)
                T[m], D[m] = sh[m], 0
        T[D < 0] = rgb(dark) * .5
        T *= (root + (1 - root) * ss(0, .22, x))[None, :, None]
        gy = np.gradient(Ht, axis=0) * .45
        n = np.stack([0 * gy, -gy.clip(-1, 1), np.ones_like(gy)], -1)
        n /= np.linalg.norm(n, axis=-1)[..., None]
        s = np.s_[y0:y1, x0:x1]
        alpha[s] = a.clip(0, 1) * 255
        A[s] = (T * 255).clip(0, 255)
        N[s] = (n * .5 + .5) * 255
        R[s] = .70 * 255
        O[s] = (.4 + .6 * ss(0, .25, x))[None, :] * (.6 + .4 * np.clip(D, 0, 1)) * 255
        M[s] = [int(255 * 2.1 / 6), 0, 0, 128]

    y = int(.885 * S)
    A[y:], M[y:], N[y:], R[y:], O[y:] = rgb(hair["colour"]) * 255 * .55, [51, 0, 0, 128], [128, 128, 255], 180, 255
    A[y:, int(.5 * S):] = [24, 19, 16]
    # Brows let the skin through: as dark as the hair they look inked on by day.
    A[y:, :int(.5 * S)] = (rgb(hair["grey_colour"]) * .7 if hair["grey"] > .6 else rgb(hair["colour"]) * .75) * 255 * .6 + p.brow_skin * 255 * .4
    for k in range(6):
        card(cell("hair", k), [170, 145, 125, 105, 85, 60][k], [5, 4, 5, 3, 4, 3][k], (1.6, 3.2), .085, [.45, .4, .35, .3, .25, .2][k], hair["grey"], .62)
        card(cell("beard", k), [105, 92, 82, 72, 58, 44][k], [5, 4, 4, 3, 3, 3][k], (1.0, 2.6), .09, .25, beard["grey"], .68)
    if p.rec.get("straw"):
        import straw
        p.alpha = alpha
        straw.strips(p, [cell("hair", k) for k in range(6)])
    if mantle.has(p.rec):
        p.alpha = alpha
        mantle.strips(p, card)
    e = {"iris": "#494744", "ring": "#4d361f", "white": "#807362", "red": 1.0, **p.rec.get("eyes", {})}
    eye(p, EYE, e)
    if e.get("blind"):
        eye(p, BLIND, {**e, "iris": "#9a9c96", "ring": "#8d8f8a", "white": "#7d7263", "red": 1.5, "cloud": 0.86})
    return alpha


def eye(p, at, e) -> None:
    S = p.S
    cu, cv, cr = at
    w, h = cr * .06 / .047, cr * .05 / .047
    yy, xx = np.mgrid[int((cv - h) * S):int((cv + h) * S), int((cu - w) * S):int((cu + w) * S)]
    dx, dy = (xx / S - cu) / cr * 1.6, (yy / S - cv) / cr * 1.6
    r, an = np.hypot(dx, dy).astype(np.float32), np.arctan2(dy, dx)
    P = np.stack([np.cos(an).ravel(), np.sin(an).ravel(), r.ravel()], 1).astype(np.float32)
    fib = (value(P, [14, 14, 2.2], 1) * .6 + value(P, [30, 30, 4], 2) * .4).reshape(r.shape)
    P2 = np.stack([dx.ravel(), dy.ravel(), 0 * dx.ravel()], 1).astype(np.float32)
    white = rgb(e["white"]) * (1 - .28 * ss(.45, 1.1, r))[..., None]
    v1 = ss(.035, .0, abs(value(P2, [5, 5, 1], 5) - .5)).reshape(r.shape) * ss(.5, .95, r)
    v2 = ss(.05, .0, abs(value(P2, [11, 11, 1], 6) - .5)).reshape(r.shape) * ss(.45, .8, r)
    white = white * (1 - (.55 * v1 + .3 * v2)[..., None] * e["red"] * np.array([.15, .75, .8]))
    white = white * (1 - ss(.6, 1.2, abs(dx))[..., None] * np.array([.05, .35, .4]))
    iris = rgb(e["iris"]) * (.45 + 1.05 * fib)[..., None]
    inner = np.exp(-((r - .17) / .05) ** 2)
    iris = iris * (1 - inner[..., None] * .35) + rgb(e["ring"]) * (inner * .35 * fib)[..., None]
    iris = iris * (1 - .75 * ss(.30, .40, r))[..., None]
    t = ss(.42, .385, r)[..., None]
    out = white * (1 - t) + iris * t
    pupil = ss(.135, .12, r + .008 * (fib - .5))[..., None]
    out = out * (1 - pupil) + .012 * pupil
    if e.get("cloud"):                      # milky, the iris still to be made out below
        k = (e["cloud"] * ss(.50, .30, r + .05 * (fib - .5)))[..., None]
        out = out * (1 - k) + rgb("#a3a59d") * (.80 + .35 * fib)[..., None] * k
    s = np.s_[yy.min():yy.max() + 1, xx.min():xx.max() + 1]
    p.A[s] = (out * 255).clip(0, 255)
    p.Nm[s], p.R[s], p.M[s] = [128, 128, 255], 38, [0, 0, 0, 128]
    p.O[s] = 255 * np.clip(1 - .65 * ss(.25, .85, dy), 0, 1) * np.clip(1 - .35 * ss(.6, 1.2, abs(dx)), 0, 1)


def mouth_at(rec: dict) -> tuple:
    return MOUTH_BLIND if rec.get("eyes", {}).get("blind") else MOUTH


def mouth_uv(at: tuple, kind: str, u: float, v: float, shade: float = 0.0) -> tuple:
    """A place in the patch: teeth in the lower half (`shade` picks a cleaner or a browner column), gum and tongue above."""
    x, y, s = at
    u, v = min(max(u, 0.0), 1.0), min(max(v, 0.0), 1.0)
    if kind == "tooth":
        return x + s * (.04 + .92 * ((shade * 7 // 1) + .2 + .6 * u) / 7), y + s * (.04 + .42 * v)
    return x + s * ((.04 if kind == "gum" else .54) + .42 * u), y + s * (.54 + .42 * v)


def mouth_patch(a: np.ndarray, kind: str, at: tuple) -> None:
    """Paints the patch into one texture of any size, rows from the bottom up; `kind`: albedo, normal, rough, ao or mask."""
    S = a.shape[0]
    x, y, s = at
    x0, x1, y0, y1 = int(x * S), int((x + s) * S) + 1, int(y * S), int((y + s) * S) + 1
    yy, xx = np.mgrid[y0:y1, x0:x1]
    u, v = (xx / S - x) / s, (yy / S - y) / s
    P = np.stack([xx.ravel() / S * 900, yy.ravel() / S * 900, 0 * xx.ravel()], 1).astype(np.float32)
    grain = value(P, [1, 1, 1], 9).reshape(u.shape)
    tooth, gum = v < .5, (v >= .5) & (u < .5)
    if kind == "albedo":
        t = np.clip(v / .5, 0, 1)[..., None]                  # 0 the biting edge, 1 the root
        column = np.array([.92, .70, 1.0, .55, .82, .38, .75])[np.clip((u * 7).astype(int), 0, 6)][..., None]
        c = rgb("#b3a078") * (1 - t) + rgb("#80663c") * t
        c = c * (.35 + .65 * column) * (.86 + .28 * grain[..., None])
        c = np.where(gum[..., None], rgb("#42302c") * (.8 + .4 * grain[..., None]), c)
        c = np.where((~tooth & ~gum)[..., None], rgb("#4a3632") * (.75 + .5 * grain[..., None]), c)
        a[y0:y1, x0:x1, :3] = (c * 255).clip(0, 255)
        if a.shape[2] == 4:
            a[y0:y1, x0:x1, 3] = 255
    elif kind == "normal":
        a[y0:y1, x0:x1] = [128, 128, 255]
    elif kind == "rough":
        w = np.where(tooth, 120, 165).astype(np.uint8)
        a[y0:y1, x0:x1] = w if a.ndim == 2 else np.dstack([w, 0 * w, w])
    elif kind == "ao":
        a[y0:y1, x0:x1] = np.where(tooth, 255 * (.98 - .16 * np.clip(v / .5, 0, 1)), 200)          # below .75 the skin shader inks a surface black
    else:
        a[y0:y1, x0:x1] = [51, 0, 0, 128]
