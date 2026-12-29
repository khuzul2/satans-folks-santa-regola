"""The village dog's coat: where it lies, how pale it is, the painted hide and the rough locks that stand out from it."""
from __future__ import annotations

import numpy as np

import coat
import dog_form as form
import wolf
from coat import fbm, rgb, sm, unit
from dog_form import BALL, EYE

# from the saddle to the belly: the painted hide's four colours, and the cards' (dark, light) for the same four
COATS = {
    "dun": {"ramp": ("#2b2824", "#4a443b", "#6b6458", "#837c70"), "mask": "#1e1c1a",
            "cards": [("#1d1a17", "#403a32"), ("#312c26", "#5f574b"), ("#4a443b", "#7d7566"), ("#5f594f", "#968e80")]},
    "dark": {"ramp": ("#17181a", "#1f2022", "#2b2b2c", "#665c4e"), "mask": "#141415",
             "cards": [("#0e0f10", "#26282a"), ("#141516", "#303133"), ("#1c1c1d", "#444342"), ("#453e35", "#83786a")]},
    "pied": {"ramp": ("#29292a", "#77736b", "#8e8a82", "#9a968e"), "mask": "#4a4641",
             "cards": [("#19191a", "#3d3d3e"), ("#57534d", "#8f8b83"), ("#6b6761", "#a5a198"), ("#75716a", "#aeaaa1")]},
}


def lie(p, n) -> np.ndarray:
    """The way the coat lies."""
    x, y, z = p.T
    s = np.sign(x)
    leg, rump = sm(0.52, 0.40, z), sm(-0.10, -0.24, y) * sm(0.74, 0.60, z) * (y > -0.45)
    face, ear = sm(0.62, 0.70, y), on_ear(p)
    tail_ = sm(-0.33, -0.38, y) * (z > 0.5)
    k = np.gradient(np.array(form.TAIL)[:, 1], np.array(form.TAIL)[:, 0])
    way = np.stack([0 * x, -np.ones_like(y), -np.interp(-y, -np.array(form.TAIL)[:, 0], k)], 1)
    d = np.stack([0 * x, -np.ones_like(y), -0.35 - 0.45 * sm(0.72, 0.60, z) * sm(0.3, 0.5, y)], 1)
    for to, share in ((np.stack([0 * x, -0.45 * np.ones_like(y), -np.ones_like(y)], 1), rump), (np.stack([0 * x, -0.12 * np.ones_like(y), -np.ones_like(y)], 1), leg),
                      (np.stack([0.30 * s, -np.ones_like(y), 0.10 - 0.75 * sm(0.79, 0.74, z)], 1), face), (np.stack([0.2 * s, 0.35 * np.ones_like(y), -np.ones_like(y)], 1), ear),
                      (way, tail_)):
        d = d + (to - d) * np.asarray(share)[:, None]
    d = d - n * (d * n).sum(1, keepdims=True)
    return unit(d + 1e-4)


def on_ear(p) -> np.ndarray:
    x, y, z = np.abs(p[:, 0]), p[:, 1], p[:, 2]
    return np.maximum(sm(0.836, 0.850, z + 0.25 * (x - 0.05)), sm(0.068, 0.074, x) * (z > 0.765)) * (y > 0.60)


def tone(p, n) -> np.ndarray:
    """How pale the coat is: 0 saddle, ears and the patches of a pied dog, 3 belly, feet and the points of a dark one."""
    x, y, z = p.T
    q = p.astype(np.float32)
    patch = fbm(q, 8, 3, 41) - .5
    ax = np.abs(x)
    t = 0.35 + 1.5 * sm(0.70, 0.56, z + 0.16 * patch) + 1.0 * sm(0.58, 0.47, z + 0.10 * patch) + 0.8 * patch
    legs = 1.9 + 1.1 * sm(0.34, 0.16, z + 0.10 * patch) + 0.4 * patch
    t = t + (legs - t) * sm(0.47, 0.36, z)
    neck_ = sm(0.38, 0.52, y)
    t = t + (0.9 - 0.8 * sm(0.74, 0.80, z) + 1.9 * sm(0.70, 0.60, z) + 1.2 * patch - t) * neck_
    face = sm(0.62, 0.68, y)
    f = 0.7 + 1.5 * sm(0.030, 0.046, ax) * sm(0.790, 0.760, z) + 1.9 * sm(0.772, 0.748, z) + 0.7 * sm(0.74, 0.80, y) * sm(0.012, 0.024, ax) + 0.8 * patch
    f = f + 2.4 * np.exp(-((ax - 0.024) ** 2 + (y - 0.722) ** 2 + (z - 0.826) ** 2) / 0.0085 ** 2)                          # the spot over each eye
    f = f - 1.2 * sm(0.014, 0.0, ax) * sm(0.70, 0.76, y) * (z > 0.77)
    t = t + (f - t) * face
    t = t + (0.25 + 0.5 * patch - t) * on_ear(p)
    tail_ = sm(-0.33, -0.40, y) * (z > 0.5)
    under = sm(0.0, -0.6, n[:, 2])
    t = t + (0.7 + 1.3 * under + 2.0 * sm(-0.70, -0.735, y) + patch - t) * tail_
    return t.clip(0, 3)


def skin(F, p, n, which: str) -> tuple:
    """Colour, roughness, shade, class and slope of the painted body."""
    x, y, z = p.T
    c = COATS[which]
    q, w3 = p.astype(np.float32), form.as_wolf(p)
    d = lie(p, n)
    ear = on_ear(p)
    short = np.maximum.reduce([sm(0.66, 0.74, y), sm(0.30, 0.16, z), ear])
    n4, d4 = n.astype(np.float32), d.astype(np.float32)
    big, hair, slope, side = np.zeros(len(p), np.float32), np.zeros(len(p), np.float32), np.zeros(len(p), np.float32), np.zeros((len(p), 3), np.float32)
    for coarse, seed, much, share in ((1.25, 11, 1.0, 1 - short), (0.5, 31, 0.8, short)):
        on = share > 0.01
        a, b, s, side[on] = coat.strands(q[on], n4[on], d4[on], coarse, seed)
        for to, v in ((big, a), (hair, b), (slope, s * much)):
            to[on] += v * share[on]
    t = tone(p, n) + (big - .5) * 0.9 + (hair - .5) * 0.7
    ramp = np.stack([rgb(k) for k in c["ramp"]])
    i = np.clip(np.floor(t), 0, 2).astype(int)
    f = np.clip(t - i, 0, 1)[:, None]
    col = (ramp[i] * (1 - f) + ramp[i + 1] * f) * (0.62 + 0.42 * big + 0.22 * hair)[:, None]
    ao = 0.35 + 0.65 * F.open(p, n, 0.10)
    # a dark muzzle and eye rims; mud on the feet and under the belly
    eye = np.sqrt((np.abs(x) - EYE[0]) ** 2 + (y - EYE[1]) ** 2 + (z - EYE[2]) ** 2)
    mask = np.maximum(sm(0.79, 0.84, y) * 0.8, sm(0.024, 0.016, eye) * 0.75) * (0.7 + 0.6 * hair)
    col = col + (rgb(c["mask"]) - col) * mask.clip(0, 1)[:, None]
    mud = sm(0.50, 0.70, fbm(q, 24, 3, 3) + 0.50 * sm(0.24, 0.02, z) + 0.10 * sm(0.55, 0.45, z) - 0.10)
    col = col + (rgb("#302c28") * (0.8 + 0.4 * hair)[:, None] - col) * (0.80 * mud)[:, None]
    # an old bite on the shoulder and one bare elbow
    bare = 0
    for at, r in (((-0.095, 0.33, 0.60), 0.022), ((0.100, 0.262, 0.438), 0.024), ((-0.100, 0.262, 0.438), 0.022)):
        bare = np.maximum(bare, sm(1.05, 0.75, np.sqrt(((p - at) ** 2).sum(1)) / r + 0.9 * (fbm(q, 70, 3, 7) - .5)))
    col = col + (rgb("#4b4644") * (0.85 + 0.3 * fbm(q, 300, 2, 4))[:, None] - col) * (0.85 * bare)[:, None]
    slope = slope * (1 - .8 * bare)
    # nose, lips, lids, the inside of the mouth and of the ears, pads
    nose = sm(0.0245, 0.0205, np.sqrt(x ** 2 + ((y - float(form.near(0.886)))) ** 2 + ((z - 0.7720) * 1.10) ** 2)) * (y > 0.845)
    col = col + (rgb("#141414") * (0.8 + 0.5 * fbm(q, 700, 2, 5))[:, None] - col) * nose[:, None]
    rough = np.full(len(p), 0.88, np.float32) - 0.48 * nose - 0.12 * bare
    w = wolf.inside(w3, n)
    a = np.degrees(np.arctan2(z - form.JAW[2], y - form.JAW[1]))
    lip = np.maximum(sm(0.0075, 0.0030, z - 0.7290 - 0.05 * np.abs(y - 0.80)) * (a > -form.GAPE / 2), np.exp(-((a + form.GAPE - 0.2) / 1.9) ** 2)) * sm(form.CORNER - 0.012, form.CORNER + 0.006, y) * (1 - nose) * (z < 0.775)
    col = col + (rgb("#1a1818") - col) * (0.85 * lip * (1 - w))[:, None]
    meat = rgb("#5e3431") * (0.75 + 0.5 * fbm(q, 180, 3, 9))[:, None]
    tongue = sm(0.0140, 0.0105, np.abs(x)) * (a < -form.GAPE / 2)
    meat = (meat + (rgb("#7d4a47") - meat) * tongue[:, None]) * (0.35 + 0.65 * sm(form.CORNER - 0.02, form.CORNER + 0.08, y))[:, None]
    col, rough, slope = col + (meat - col) * w[:, None], rough + (0.35 - rough) * w, slope * (1 - w) * (1 - nose) * (1 - .8 * lip)
    lid = sm(BALL + 0.0055, BALL + 0.0030, eye)
    col, slope, rough = col + (rgb("#141313") - col) * lid[:, None], slope * (1 - lid), rough + (0.45 - rough) * lid
    pad = sm(0.35, 0.75, -n[:, 2]) * (z < 0.014)
    col, slope = col + (rgb("#1a1919") - col) * pad[:, None], slope * (1 - pad)
    out = unit(n + side * (-slope)[:, None].clip(-1.1, 1.1))
    kls = np.zeros((len(p), 4), np.float32)
    kls[:, 0], kls[:, 3] = .35, .5
    return col, rough, ao * (0.82 + 0.18 * big), kls, out


def locks(F, M: dict) -> coat.Locks:
    """Rough and never combed: long on back, throat, breeches and tail, a beard and brows, short on legs and face."""
    P, T, N = M["P"], M["T"], M["N"]
    L = coat.Locks(F, 17)
    rng = L.rng
    area = np.linalg.norm(np.cross(P[T[:, 1]] - P[T[:, 0]], P[T[:, 2]] - P[T[:, 0]]), axis=1) / 2
    c = P[T].mean(1)

    def grow(share, many, long, wide, lift, sag=.35, segs=3, paler=0.0, wild=.24) -> None:
        w = area * share
        i = rng.choice(len(T), many, p=w / w.sum())
        r = np.sort(rng.random((many, 2)), 1)
        b = np.stack([r[:, 0], r[:, 1] - r[:, 0], 1 - r[:, 1]], 1)[..., None]
        p, n = (P[T[i]] * b).sum(1), unit((N[T[i]] * b).sum(1))
        d = unit(lie(p, n) + rng.normal(0, wild, (many, 3)))
        k = rng.uniform(.65, 1.35, many)
        t = np.clip(np.floor(tone(p, n) + paler + rng.random(many)), 0, 3).astype(int)
        L.grow(p, n, d, long * k, wide * rng.uniform(.75, 1.25, many), np.clip(lift * rng.uniform(.5, 1.5, many), .03, .9), t, segs, sag)

    x, y, z = c.T
    ax, n = np.abs(x), unit(N[T].mean(1))
    ear = on_ear(c)
    trunk_ = (y > -0.32) * (y < 0.62) * sm(0.44, 0.52, z) * (ear < .1)
    tail_ = (y < -0.34) * (z > 0.50) * (np.abs(x) < 0.05)
    grow(trunk_ * (1 - .5 * sm(0.66, 0.58, z)), 1150, 0.056, 0.030, 0.26)
    grow(trunk_ * sm(0.050, 0.02, ax) * (n[:, 2] > 0.4), 170, 0.062, 0.030, 0.50, .5)
    grow(sm(0.36, 0.46, y) * sm(0.64, 0.60, y) * sm(0.46, 0.54, z), 420, 0.066, 0.030, 0.34, .55)                        # neck
    grow((n[:, 2] < -0.15) * (y > 0.34) * (y < 0.60) * (z < 0.68) * (z > 0.45), 150, 0.078, 0.032, 0.36, .9)             # throat and breast
    grow(trunk_ * (n[:, 2] < -0.35) * (z < 0.63), 200, 0.074, 0.032, 0.34, .95)                                          # belly
    grow((y < -0.23) * (y > -0.40) * (n[:, 1] < -0.2) * sm(0.44, 0.50, z) * sm(0.72, 0.66, z), 170, 0.082, 0.034, 0.36, .75)       # breeches
    grow((n[:, 1] < -0.1) * sm(0.14, 0.22, z) * sm(0.50, 0.44, z) * (y > 0.1), 150, 0.050, 0.020, 0.34, .65, 2)          # feathers behind the forelegs
    grow((n[:, 1] < -0.1) * sm(0.30, 0.36, z) * sm(0.52, 0.46, z) * (y < 0.0), 90, 0.048, 0.022, 0.32, .6, 2)
    grow((z < 0.46) * sm(0.10, 0.18, z), 240, 0.030, 0.013, 0.20, .3, 2)
    grow(tail_ * 1.0, 330, 0.074, 0.032, 0.40, .7)
    grow(tail_ * (n[:, 2] < 0), 120, 0.098, 0.034, 0.45, .9)                                                             # the flag under it
    face = (y > 0.64) * (ear < .1)
    grow(face * (y < 0.72) * sm(0.02, 0.04, ax) * (z < 0.80), 150, 0.042, 0.022, 0.40, .55, 3, .2)                       # cheeks
    grow((y > 0.60) * (y < 0.70) * (z > 0.80) * (ear < .1), 80, 0.036, 0.018, 0.36, .2, 2)
    grow(np.exp(-(((ax - 0.030) / .012) ** 2 + ((y - 0.732) / .010) ** 2 + ((z - 0.812) / .008) ** 2)), 34, 0.024, 0.010, 0.75, .25, 2, .4)   # brows
    grow((y > 0.755) * (y < 0.845) * (z > 0.735) * (z < 0.770) * sm(0.014, 0.024, ax), 120, 0.024, 0.011, 0.36, .65, 2, .3)    # the moustache hangs over the lips
    under = np.degrees(np.arctan2(z - form.JAW[2], y - form.JAW[1])) < -form.GAPE - 5
    grow(under * (y > 0.70) * (n[:, 2] < 0.1), 130, 0.034, 0.014, 0.34, .8, 2, .3)                                       # beard, grown from the lower jaw
    grow(ear * (n[:, 0] * np.sign(x) > -0.3), 130, 0.030, 0.015, 0.18, .5, 2)
    return L
