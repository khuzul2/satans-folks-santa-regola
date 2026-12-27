"""The wolf's body: a gaunt winter wolf, modelled as a distance field over the rig of assets/forged/creatures/en_wolf.glb."""
from __future__ import annotations

import sys
from pathlib import Path

import numpy as np

import coat
from coat import fbm, rgb, sm, unit
from field import Field

LOW, HIGH = (0.0, -1.02, -0.01), (0.20, 0.95, 0.99)
JAW = np.array([0.0, 0.705, 0.752])               # the jaw turns about the X axis through here
EYE, BALL = (0.0370, 0.7360, 0.7960), 0.0125      # one eye and its radius
GAPE = 34.0                                       # degrees the jaw stands open in the model: its base shape closes it


def trunk(F: Field) -> None:
    F.egg((0, 0.30, 0.600), (0.098, 0.170, 0.158), 0.02)                     # ribs, deep and narrow
    F.egg((0, 0.14, 0.612), (0.106, 0.170, 0.140), 0.05)
    F.egg((0, 0.00, 0.645), (0.088, 0.150, 0.100), 0.06)
    F.egg((0, -0.12, 0.672), (0.068, 0.150, 0.078), 0.05)                    # the drawn-in belly
    F.chain([(0, 0.40, 0.735, 0.050), (0, 0.32, 0.752, 0.042), (0, 0.20, 0.738, 0.036), (0, 0.05, 0.728, 0.034), (0, -0.08, 0.736, 0.036),
             (0, -0.17, 0.738, 0.040), (0, -0.27, 0.705, 0.040), (0, -0.33, 0.680, 0.032)], 0.05)      # the ridge of the back
    F.egg((0.030, -0.205, 0.680), (0.066, 0.120, 0.078), 0.04)               # croup
    F.egg((0.052, -0.120, 0.742), (0.020, 0.030, 0.018), 0.035)              # hip bones stand out
    F.egg((0.040, -0.318, 0.668), (0.024, 0.030, 0.030), 0.03)
    F.egg((0, 0.415, 0.545), (0.062, 0.070, 0.085), 0.05)                    # breast


def ribs(F: Field) -> None:
    """They show behind the elbow, on the finished flank."""
    for k in range(8):
        y = 0.190 - 0.036 * k
        path = [(y + 0.016 - 0.052 * t - 0.012 * t * t, 0.700 - (0.150 - 0.010 * k) * t) for t in np.linspace(0, 1, 6)]
        at = [(F.side(*q) - 0.0045, *q, 0.0020 + 0.0045 * np.sin(np.pi * (0.12 + 0.8 * t))) for q, t in zip(path, np.linspace(0, 1, 6))]
        if min(a[0] for a in at) > 0.03:
            F.chain(at, 0.013)


def fore(F: Field) -> None:
    F.bar((0.058, 0.300, 0.755), 0.026, (0.088, 0.385, 0.575), 0.040, 0.045, flat=(1.5, 1, 1))            # shoulder blade
    F.egg((0.080, 0.300, 0.640), (0.034, 0.075, 0.095), 0.04, (18, 0, 0))
    F.egg((0.090, 0.392, 0.545), (0.036, 0.045, 0.050), 0.035)                                            # point of the shoulder
    F.bar((0.092, 0.375, 0.540), 0.046, (0.100, 0.300, 0.440), 0.036, 0.04)                               # upper arm
    F.egg((0.092, 0.292, 0.500), (0.034, 0.052, 0.062), 0.035)
    F.egg((0.101, 0.262, 0.438), (0.016, 0.020, 0.024), 0.025)                                            # elbow
    F.chain([(0.102, 0.300, 0.420, 0.034), (0.104, 0.316, 0.330, 0.0255), (0.105, 0.330, 0.225, 0.0195), (0.106, 0.338, 0.160, 0.0195)], 0.02)
    F.egg((0.107, 0.342, 0.150), (0.0215, 0.022, 0.026), 0.015)                                           # wrist
    F.egg((0.106, 0.316, 0.143), (0.009, 0.010, 0.013), 0.012)                                            # its small pad behind
    F.chain([(0.107, 0.342, 0.140, 0.0205), (0.108, 0.358, 0.075, 0.0205), (0.108, 0.376, 0.044, 0.024)], 0.015)
    paw(F, 0.108, 0.398, 1.0)


def hind(F: Field) -> None:
    F.bar((0.070, -0.215, 0.665), 0.074, (0.098, -0.160, 0.500), 0.050, 0.05, flat=(1.35, 1, 1))          # thigh
    F.egg((0.080, -0.275, 0.600), (0.036, 0.062, 0.100), 0.045, (-14, 0, 0))                              # its back
    F.egg((0.100, -0.132, 0.478), (0.027, 0.032, 0.036), 0.03)                                            # knee
    F.chain([(0.100, -0.165, 0.465, 0.042), (0.101, -0.255, 0.400, 0.034), (0.102, -0.340, 0.338, 0.0215), (0.103, -0.390, 0.300, 0.0185)], 0.03, flat=(1.2, 1, 1))
    F.chain([(0.099, -0.285, 0.490, 0.020), (0.101, -0.345, 0.405, 0.0130), (0.103, -0.424, 0.318, 0.0085)], 0.034)                           # the sinew to the hock
    F.egg((0.103, -0.420, 0.305), (0.0145, 0.017, 0.021), 0.012)                                          # hock
    F.chain([(0.103, -0.400, 0.290, 0.0205), (0.104, -0.378, 0.170, 0.0165), (0.105, -0.352, 0.075, 0.0175), (0.106, -0.330, 0.045, 0.0205)], 0.015, flat=(1.1, 1, 1))
    paw(F, 0.106, -0.306, 0.92)


def paw(F: Field, x: float, y: float, m: float) -> None:
    F.egg((x, y - 0.010 * m, 0.036 * m), (0.030 * m, 0.036 * m, 0.024 * m), 0.012)
    F.egg((x, y - 0.012 * m, 0.013), (0.022 * m, 0.022 * m, 0.013), 0.006)                                # the big pad
    for a, dx, out in ((-1, 0.0295, 0.010), (-1, 0.0110, 0.034), (1, 0.0110, 0.034), (1, 0.0295, 0.010)):
        s = a * dx * m
        F.chain([(x + s * 0.75, y + 0.004, 0.040 * m, 0.0125 * m), (x + s, y + (out * 0.75) * m, 0.036 * m, 0.0135 * m), (x + s * 1.04, y + (out + 0.020) * m, 0.0195 * m, 0.0120 * m)], 0.006)
        F.egg((x + s * 1.04, y + (out + 0.014) * m, 0.0090), (0.0095 * m, 0.0135 * m, 0.0085), 0.004)     # toe pad


def tail(F: Field) -> None:
    """Thin: the brush is made of locks."""
    F.chain([(0, -0.300, 0.685, 0.034), (0, -0.350, 0.690, 0.027), (0, -0.466, 0.688, 0.026), (0, -0.592, 0.676, 0.030), (0, -0.700, 0.666, 0.032), (0, -0.800, 0.668, 0.028),
             (0, -0.880, 0.682, 0.019), (0, -0.945, 0.700, 0.007)], 0.03)


def neck(F: Field) -> None:
    F.chain([(0, 0.360, 0.660, 0.108), (0, 0.450, 0.690, 0.094), (0, 0.540, 0.725, 0.080), (0, 0.620, 0.762, 0.068)], 0.05, flat=(1.12, 1, 1))
    F.chain([(0, 0.430, 0.600, 0.060), (0, 0.540, 0.655, 0.050), (0, 0.630, 0.705, 0.042)], 0.05)         # throat
    F.egg((0.050, 0.590, 0.745), (0.034, 0.060, 0.066), 0.05)                                             # the ruff begins


def turned(p, deg: float = -GAPE) -> tuple:
    """A place of the closed jaw as it stands in the model."""
    a, q = np.radians(deg), np.asarray(p, float) - JAW
    return tuple(JAW + [q[0], q[1] * np.cos(a) - q[2] * np.sin(a), q[1] * np.sin(a) + q[2] * np.cos(a)])


def head(F: Field) -> None:
    F.egg((0, 0.655, 0.788), (0.056, 0.075, 0.052), 0.03)                                                 # brain case
    F.bar((0, 0.600, 0.822), 0.012, (0, 0.680, 0.834), 0.010, 0.035)                                      # crest
    F.egg((0.0235, 0.714, 0.812), (0.0200, 0.034, 0.0130), 0.026, (-26, 0, -14))                          # brows
    F.bar((0.0235, 0.7520, 0.8020), 0.0050, (0.0480, 0.7230, 0.8130), 0.0050, 0.012)
    F.egg((0.047, 0.690, 0.774), (0.021, 0.050, 0.019), 0.022, (0, 0, 14))                                # cheek bone
    F.egg((0.045, 0.650, 0.752), (0.027, 0.046, 0.043), 0.030)                                            # jaw muscle
    F.chain([(0, 0.715, 0.792, 0.039), (0, 0.762, 0.7770, 0.0310), (0, 0.818, 0.7710, 0.0260), (0, 0.868, 0.7675, 0.0205)], 0.026)        # bridge
    F.chain([(0.0225, 0.735, 0.762, 0.0240), (0.0205, 0.795, 0.7540, 0.0200), (0.0145, 0.857, 0.7520, 0.0165)], 0.014)                        # upper lips
    F.chain([(0.0250, 0.755, 0.7440, 0.0070), (0.0240, 0.800, 0.7395, 0.0080), (0.0190, 0.846, 0.7385, 0.0080), (0.0120, 0.866, 0.7420, 0.0070)], 0.010)                                        # they hang a little
    F.egg((0, 0.8840, 0.7710), (0.0175, 0.0135, 0.0135), 0.005)                                           # nose
    F.egg((0.0098, 0.8965, 0.7700), (0.0046, 0.0070, 0.0040), 0.003, (0, 0, 28), cut=True)                # nostril
    F.chain([(0.0140, 0.8920, 0.7665, 0.0018), (0.0175, 0.8840, 0.7650, 0.0016), (0.0195, 0.8760, 0.7660, 0.0009)], 0.002, cut=True)
    F.bar((0, 0.9010, 0.7670), 0.0013, (0, 0.8900, 0.7480), 0.0013, 0.002, cut=True)
    # eyes: lids round a ball, which is a part of its own
    F.egg(EYE, (BALL + 0.0032,) * 3, 0.010)
    F.egg((EYE[0] + 0.0072, EYE[1] + 0.0098, EYE[2] - 0.0006), (0.0128, 0.0060, 0.0046), 0.0020, (0, 0, -52), cut=True, lean=24)
    F.egg(EYE, (BALL + 0.0004,) * 3, 0.001, cut=True)
    F.bar((0.0215, 0.7640, 0.7890), 0.0015, (0.0245, 0.7560, 0.7935), 0.0022, 0.003, cut=True)            # the slit runs on to the nose
    # ears
    F.chain([(0.044, 0.640, 0.822, 0.0250), (0.052, 0.649, 0.850, 0.0260), (0.060, 0.654, 0.885, 0.0195), (0.066, 0.655, 0.918, 0.0085)], 0.014, flat=(1, 1.45, 1))
    F.chain([(0.050, 0.6740, 0.836, 0.0150), (0.0585, 0.6730, 0.868, 0.0165), (0.0650, 0.6700, 0.900, 0.0085)], 0.006, cut=True)


def jaw(F: Field) -> None:
    t = turned
    # the hollow of the mouth first, then the jaw in it
    F.chain([(0, 0.735, 0.744, 0.020), (0, 0.790, 0.738, 0.0170), (0, 0.850, 0.735, 0.0120)], 0.006, cut=True)
    F.chain([(*t((0.0270, 0.690, 0.742)), 0.0170), (*t((0.0225, 0.745, 0.728)), 0.0125), (*t((0.0165, 0.795, 0.728)), 0.0100), (*t((0.0100, 0.840, 0.7310)), 0.0090),
             (*t((0.0020, 0.856, 0.7320)), 0.0088)], 0.010)
    F.chain([(*t((0, 0.700, 0.722)), 0.016), (*t((0, 0.780, 0.7200)), 0.0130), (*t((0, 0.838, 0.7265)), 0.0085)], 0.012)
    F.chain([(*t((0, 0.735, 0.7400)), 0.0125), (*t((0, 0.790, 0.7385)), 0.0100), (*t((0, 0.835, 0.7400)), 0.0060)], 0.004)     # tongue


def body(step: float, low=LOW, high=HIGH) -> Field:
    F = Field(low, high, step)
    for part in (trunk, tail, neck, hind, fore, ribs, head, jaw):
        part(F)
    return F


# ---- what animal.py asks for
ROOT = Path(__file__).resolve().parents[3]
NAME, RIG = "en_wolf_film", "assets/forged/creatures/en_wolf.glb"
OUT = ROOT / "assets/forged/creatures/en_wolf_film/en_wolf_film"
STEP, TRIANGLES, SIZE = 0.0025, 19000, 2048
SADDLE, MID, PALE, UNDER = "#26292c", "#3d3f42", "#545556", "#6a6966"
CARDS = [("#17191b", "#35383b"), ("#25282a", "#484b4d"), ("#35373a", "#5d5f5f"), ("#4b4b4a", "#7c7a75")]
JAW_END = 0.735                                    # y of the corner of the mouth


def fine(p) -> np.ndarray:
    """1 where the small forms are: face, ears, paws."""
    x, y, z = p.T
    f = 0.75 * sm(0.60, 0.68, y) + 0.25 * sm(0.70, 0.74, y)
    f = np.maximum(f, 0.62 * sm(0.055, 0.035, z))
    f = np.maximum(f, 0.45 * sm(0.46, 0.40, z))                                        # legs
    return np.maximum(f, np.exp(-((np.abs(p - np.abs(EYE) * np.sign(np.c_[x, y, z])) ** 2).sum(1)) / 0.018 ** 2))


def dense(p) -> np.ndarray:
    """How much more texture a place gets."""
    x, y, z = p.T
    return 1 + 1.1 * sm(0.60, 0.70, y) + 0.2 * sm(0.08, 0.03, z) - 0.35 * sm(-0.32, -0.40, y) * (z > 0.6)


def inside(p, n) -> np.ndarray:
    """1 in the mouth: palate, tongue, the inner side of lips and jaw (the model with the jaw open)."""
    y, z = p[:, 1] - JAW[1], p[:, 2] - JAW[2]
    a = np.degrees(np.arctan2(z, y))
    mid = np.stack([0 * y, p[:, 1], JAW[2] + np.tan(np.radians(-GAPE / 2)) * y], 1)
    return sm(0.05, 0.40, (unit(mid - p) * n).sum(1)) * sm(-GAPE - 3.0, -GAPE + 3.0, a) * sm(9.0, 3.0, a) * sm(0.018, 0.030, y) * (np.abs(p[:, 0]) < 0.026) * np.where(a > -GAPE / 2, sm(0.866, 0.858, p[:, 1]), 1.0)


def jaw_share(p) -> np.ndarray:
    """How far a place goes with the jaw (the model with the jaw open)."""
    y, z = p[:, 1] - JAW[1], p[:, 2] - JAW[2]
    a, r = np.degrees(np.arctan2(z, y)), np.hypot(y, z)
    soft = 9.0 * sm(0.075, 0.035, r)                                                   # the corner of the mouth gives way
    return sm(-GAPE + 13.0 + soft, -GAPE + 5.0 - soft, a) * sm(-172, -75, a) * sm(0.010, 0.040, r) * sm(0.245, 0.205, r)


def swing(p, w, deg: float) -> np.ndarray:
    """Places turned with the jaw by `deg` (up is positive), each by its share."""
    a = np.radians(deg) * w
    y, z = p[:, 1] - JAW[1], p[:, 2] - JAW[2]
    return np.stack([p[:, 0], JAW[1] + y * np.cos(a) - z * np.sin(a), JAW[2] + y * np.sin(a) + z * np.cos(a)], 1)


def lie(p, n) -> np.ndarray:
    """The way the coat lies."""
    x, y, z = p.T
    s = np.sign(x)
    leg = sm(0.52, 0.40, z)
    rump = sm(-0.10, -0.24, y) * sm(0.74, 0.60, z) * (y > -0.45)
    face = sm(0.62, 0.70, y)
    ear = sm(0.838, 0.856, z) * (y > 0.6)
    tail_ = sm(-0.33, -0.38, y) * (z > 0.6)
    d = np.stack([0 * x, -np.ones_like(y), -0.35 - 0.45 * sm(0.72, 0.60, z) * sm(0.3, 0.5, y)], 1)
    d = d + (np.stack([0 * x, -0.45 * np.ones_like(y), -np.ones_like(y)], 1) - d) * rump[:, None]
    d = d + (np.stack([0 * x, -0.12 * np.ones_like(y), -np.ones_like(y)], 1) - d) * leg[:, None]
    d = d + (np.stack([0.30 * s, -np.ones_like(y), 0.10 - 0.55 * sm(0.79, 0.74, z)], 1) - d) * (face * (1 - ear))[:, None]
    d = d + (np.stack([0.25 * s, 0 * x, np.ones_like(y)], 1) - d) * ear[:, None]
    d = d + (np.stack([0 * x, -np.ones_like(y), -0.12 * np.ones_like(y)], 1) - d) * tail_[:, None]
    d = d - n * (d * n).sum(1, keepdims=True)
    return unit(d + 1e-4)


def tone(p, n) -> np.ndarray:
    """How pale the coat is: 0 the dark saddle, 3 the pale belly and cheeks."""
    x, y, z = p.T
    q = p.astype(np.float32)
    patch = fbm(q, 9, 3, 21) - .5
    trunk_ = 1.0 + 1.5 * sm(0.70, 0.52, z + 0.09 * patch) - 1.05 * sm(0.715, 0.765, z + 0.10 * patch) + 0.9 * patch
    t = trunk_
    legs = 1.45 + 0.35 * patch - 0.4 * sm(0.12, 0.03, z)
    t = t + (legs - t) * sm(0.47, 0.36, z)
    band = np.exp(-(((np.abs(x) - 0.104) / 0.011) ** 2)) * sm(0.32, 0.345, y) * sm(0.14, 0.20, z) * sm(0.42, 0.34, z)       # the dark line down the foreleg
    t = t - 1.7 * band
    neck_ = sm(0.42, 0.55, y)
    t = t + (1.15 - 1.0 * sm(0.74, 0.80, z) + 1.2 * sm(0.72, 0.62, z) + patch - t) * neck_
    face = sm(0.62, 0.68, y)
    cheek = sm(0.022, 0.040, np.abs(x)) * sm(0.800, 0.770, z)
    f = 0.95 + 1.8 * cheek + 1.5 * sm(0.760, 0.740, z) - 0.55 * sm(0.030, 0.0, np.abs(x)) * sm(0.70, 0.76, y) + 0.9 * patch
    eye = np.sqrt(((np.abs(x) - EYE[0]) / 1.0) ** 2 + (y - EYE[1]) ** 2 + (z - EYE[2]) ** 2)
    f = f - 1.6 * sm(0.024, 0.015, eye) + 0.9 * np.exp(-((np.abs(x) - 0.024) ** 2 + (y - 0.722) ** 2 + (z - 0.826) ** 2) / 0.011 ** 2)
    f = np.where(z > 0.850, 0.35 + 0.5 * patch, f)
    t = t + (f - t) * face
    tail_ = sm(-0.33, -0.40, y) * (z > 0.6)
    t = t + (1.0 + 1.1 * sm(0.70, 0.66, z) - 1.5 * sm(-0.80, -0.90, y) - 0.7 * np.exp(-((y + 0.47) / 0.05) ** 2) * (z > 0.69) + patch - t) * tail_
    return t.clip(0, 3)


def skin(F, p, n) -> tuple:
    """Colour, roughness, shade, class and slope of the painted body."""
    x, y, z = p.T
    q = p.astype(np.float32)
    d = lie(p, n)
    short = np.maximum.reduce([sm(0.64, 0.72, y) * 1.0, sm(0.30, 0.16, z)])
    n4, d4 = n.astype(np.float32), d.astype(np.float32)
    big, hair, slope, side = (np.zeros(len(p), np.float32) for _ in range(3)), None, None, np.zeros((len(p), 3), np.float32)
    big, hair, slope = big
    for coarse, seed, much, share in ((1.0, 11, 1.0, 1 - short), (0.45, 31, 0.8, short)):
        on = share > 0.01
        a, b, c, side[on] = coat.strands(q[on], n4[on], d4[on], coarse, seed)
        for to, v in ((big, a), (hair, b), (slope, c * much)):
            to[on] += v * share[on]
    t = tone(p, n) + (big - .5) * 1.1 + (hair - .5) * 0.7
    ramp = np.stack([rgb(c) for c in (SADDLE, MID, PALE, UNDER)])
    i = np.clip(np.floor(t), 0, 2).astype(int)
    f = np.clip(t - i, 0, 1)[:, None]
    col = ramp[i] * (1 - f) + ramp[i + 1] * f
    col = col * (0.62 + 0.42 * big + 0.22 * hair)[:, None]
    ao = 0.35 + 0.65 * F.open(p, n, 0.10)
    # mud on legs and belly, wet clumps
    mud = sm(0.52, 0.72, fbm(q, 24, 3, 3) + 0.42 * sm(0.30, 0.02, z) + 0.12 * sm(0.60, 0.45, z) - 0.10)
    col = col + (rgb("#2f3133") * (0.8 + 0.4 * hair)[:, None] - col) * (0.75 * mud)[:, None]
    # mange: bare grey skin with scabs on hip, flank and shoulder
    bald = 0
    for c, r in (((0.10, -0.20, 0.66), 0.060), ((-0.095, 0.16, 0.62), 0.050), ((-0.10, 0.40, 0.56), 0.038), ((0.05, 0.62, 0.79), 0.022)):
        far = np.sqrt(((p - c) ** 2).sum(1)) / r + 0.9 * (fbm(q, 55, 3, 7) - .5)
        bald = np.maximum(bald, sm(1.05, 0.80, far))
    scab = sm(0.60, 0.72, fbm(q, 160, 2, 13))
    hide = rgb("#56555a") * (0.85 + 0.3 * fbm(q, 300, 2, 4))[:, None]
    hide = hide + (rgb("#2e2422") - hide) * (0.8 * scab)[:, None]
    col = col + (hide - col) * bald[:, None]
    slope = slope * (1 - .8 * bald)
    # an old scar down the muzzle
    u, v = (x + 0.010) * 0.94 - (y - 0.80) * 0.34, (y - 0.80) * 0.94 + (x + 0.010) * 0.34
    scar = np.exp(-((u + 0.0012 * np.sin(v * 160)) / 0.0017) ** 2) * sm(0.046, 0.034, np.abs(v)) * (n[:, 2] > 0.1)
    col = col + (rgb("#6f6663") - col) * (0.7 * scar)[:, None]
    slope = slope * (1 - .8 * scar)
    # nose, lips, lids, ears, pads, claws
    nose = sm(0.0225, 0.0190, np.sqrt((x / 1.0) ** 2 + (y - 0.886) ** 2 + ((z - 0.7705) * 1.15) ** 2))
    wet = rgb("#17191b") * (0.8 + 0.5 * fbm(q, 700, 2, 5))[:, None]
    col = col + (wet - col) * nose[:, None]
    rough = np.full(len(p), 0.86, np.float32) - 0.45 * nose - 0.15 * bald
    w = inside(p, n)
    a = np.degrees(np.arctan2(p[:, 2] - JAW[2], p[:, 1] - JAW[1]))
    lip = np.maximum(sm(0.0085, 0.0035, z - 0.7325 - 0.05 * np.abs(y - 0.81)) * (a > -GAPE / 2), np.exp(-((a + GAPE - 0.2) / 1.7) ** 2)) * sm(JAW_END - 0.012, JAW_END + 0.006, y) * (1 - nose) * (z < 0.775)
    col = col + (rgb("#1d1b1c") - col) * (0.85 * lip * (1 - w))[:, None]
    meat = rgb("#5a2f2d") * (0.75 + 0.5 * fbm(q, 180, 3, 9))[:, None]
    tongue = sm(0.0125, 0.0095, np.abs(x)) * (a < -GAPE / 2)
    meat = meat + (rgb("#7a4543") - meat) * tongue[:, None]
    meat = meat * (0.35 + 0.65 * sm(JAW_END - 0.02, JAW_END + 0.09, y))[:, None]
    col, rough, slope = col + (meat - col) * w[:, None], rough + (0.35 - rough) * w, slope * (1 - w) * (1 - nose) * (1 - .8 * lip)
    eye = np.sqrt((np.abs(x) - EYE[0]) ** 2 + (y - EYE[1]) ** 2 + (z - EYE[2]) ** 2)
    lid = sm(BALL + 0.0055, BALL + 0.0030, eye)
    col, slope = col + (rgb("#161617") - col) * lid[:, None], slope * (1 - lid)
    rough = rough + (0.45 - rough) * lid
    cup = (z > 0.838) * (n[:, 1] > 0.15) * (y > 0.655) * sm(0.0, 0.35, n[:, 1])
    col = col + (rgb("#1f2329") * (0.55 + 0.6 * hair)[:, None] - col) * (0.8 * cup)[:, None]
    pad = sm(0.35, 0.75, -n[:, 2]) * (z < 0.014)
    col, slope = col + (rgb("#1c1b1c") - col) * pad[:, None], slope * (1 - pad)
    col = col * (1 + np.array([-0.10, -0.01, 0.10]) * (sm(0.46, 0.34, z) * (1 - pad))[:, None])      # short hair by the lantern turns to rust unless it is cold
    out = unit(n + side * (-slope)[:, None].clip(-1.1, 1.1))
    kls = np.zeros((len(p), 4), np.float32)
    kls[:, 0], kls[:, 3] = .35, .5
    return col, rough, ao * (0.82 + 0.18 * big), kls, out


# ---- teeth, claws, eyes
def _cone(root, tip, r, sides=6, rings=3, bend=(0, 0, 0)) -> tuple:
    root, tip = np.asarray(root, float), np.asarray(tip, float)
    ax = tip - root
    s = unit(np.cross(ax, [0.3, 1.0, 0.2]))
    t = unit(np.cross(ax, s))
    P = []
    for k in range(rings):
        f = k / rings
        c = root + ax * f + np.asarray(bend) * f * (1 - f) * 4
        P += [c + (s * np.cos(a) + t * np.sin(a)) * r * (1 - f ** 1.5) ** .8 for a in np.arange(sides) / sides * 2 * np.pi]
    P.append(tip)
    T = []
    for k in range(rings - 1):
        for i in range(sides):
            a, b = k * sides + i, k * sides + (i + 1) % sides
            T += [(a, b, b + sides), (a, b + sides, a + sides)]
    T += [((rings - 1) * sides + i, (rings - 1) * sides + (i + 1) % sides, rings * sides) for i in range(sides)]
    P, T = np.array(P), np.array(T)
    c = P[T].mean(1)
    n = np.cross(P[T[:, 1]] - P[T[:, 0]], P[T[:, 2]] - P[T[:, 0]])
    axis = root + ax * ((c - root) @ ax / (ax @ ax))[:, None]
    bad = (n * (c - axis)).sum(1) < 0
    T[bad] = T[bad][:, ::-1]
    f = np.r_[np.repeat(np.arange(rings) / rings, sides), 1.0]
    return P, T, f


def _pack(pieces, name: str, u0: float) -> dict:
    """Cones and balls as one part: their colour goes along v of one narrow strip."""
    P, T, f, J, k = [], [], [], [], 0
    for p, t, g in pieces:
        P.append(p), T.append(t + k), f.append(g)
        J.append(np.full(len(p), float(np.round(jaw_share(p[:5].mean(0)[None])[0])) if name == "teeth" else 0.0))
        k += len(p)
    P, T, f, J = (np.concatenate(q) for q in (P, T, f, J))
    N = np.zeros_like(P)
    g = np.cross(P[T[:, 1]] - P[T[:, 0]], P[T[:, 2]] - P[T[:, 0]])
    for c in range(3):
        np.add.at(N, T[:, c], g)
    N = unit(N)
    v = 0.8610 - 0.0125 + 0 * f
    uv = np.stack([np.stack([u0 + 0.05 * f[T[:, c]], v[T[:, c]] + 0.004 * (c == 1) + 0.002 * (c == 2)], 1) for c in range(3)], 1)
    tan = np.tile(np.array([1, 0, 0, 1], np.float32), (len(T), 3, 1))
    t = unit(np.cross(N, [0.31, 0.2, 0.93]))
    tan[..., :3] = t[T]
    return {"name": name, "P": P, "T": T, "N": N, "uv": uv.astype(np.float32), "tan": tan, "jaw": J}


def parts(F) -> list:
    """Teeth and claws where they stand in the model with the open jaw; the eyes."""
    P = []
    for s in (-1, 1):
        P.append(_cone((s * 0.0130, 0.8480, 0.7480), (s * 0.0150, 0.8560, 0.7190), 0.0040, 7, 4, (0, 0.0022, 0)))          # upper canine
        a, b = turned((s * 0.0098, 0.8480, 0.7330)), turned((s * 0.0128, 0.8460, 0.7575))
        P.append(_cone(a, b, 0.0036, 7, 4, (0, 0.0020, 0)))
        for k in range(3):
            P.append(_cone((s * (0.0022 + 0.0040 * k), 0.8740 - 0.0022 * k, 0.7475), (s * (0.0022 + 0.0042 * k), 0.8755 - 0.0022 * k, 0.7390 - 0.0008 * k), 0.0021, 5, 2))
            P.append(_cone(turned((s * (0.0018 + 0.0030 * k), 0.8570 - 0.0020 * k, 0.7365)), turned((s * (0.0018 + 0.0032 * k), 0.8585 - 0.0020 * k, 0.7450)), 0.0017, 5, 2))
        for k, (y, h) in enumerate(((0.839, 0.0050), (0.825, 0.0070), (0.809, 0.0085), (0.792, 0.0115), (0.776, 0.0080), (0.763, 0.0060))):
            x = 0.0155 + 0.0062 * (0.839 - y) / 0.086
            P.append(_cone((s * x, y, 0.7440), (s * (x + 0.0006), y - 0.001, 0.7420 - h), 0.0036 + 0.0010 * (k == 3), 5, 2))
            q = 0.0135 + 0.0075 * (0.839 - y) / 0.086
            P.append(_cone(turned((s * q, y - 0.007, 0.7345)), turned((s * (q + 0.0004), y - 0.008, 0.7390 + h * 0.9)), 0.0034 + 0.0010 * (k == 4), 5, 2))
    teeth = _pack(P, "teeth", 0.30)
    C = []
    for s in (-1, 1):
        for x, y, m in ((0.108, 0.398, 1.0), (0.106, -0.306, 0.92)):
            for dx, out in ((-0.0295, 0.010), (-0.0110, 0.034), (0.0110, 0.034), (0.0295, 0.010)):
                at = np.array([s * (x + dx * 1.04 * m), y + (out + 0.026) * m, 0.0225 * m])
                C.append(_cone(at, at + [0, 0.0210 * m, -0.0165 * m], 0.0042 * m, 6, 3, (0, 0.002, 0.0035)))
    claws = _pack(C, "claws", 0.36)
    eyes = []
    for s in (-1, 1):
        look_ = unit(np.array([s * 0.62, 0.78, 0.06]))
        a, b = unit(np.cross(look_, [0, 0, 1])), None
        b = np.cross(a, look_)
        p, t, g = [np.zeros(3) + look_ * BALL], [], [0.0]
        rings, sides = 7, 14
        for r in range(1, rings + 1):
            w = np.radians(100) * r / rings
            for i in range(sides):
                q = 2 * np.pi * i / sides
                p.append((look_ * np.cos(w) + (a * np.cos(q) + b * np.sin(q)) * np.sin(w)) * BALL)
                g.append(r / rings)
        for i in range(sides):
            t.append((0, 1 + i, 1 + (i + 1) % sides))
            for r in range(rings - 1):
                c, e = 1 + r * sides + i, 1 + r * sides + (i + 1) % sides
                t += [(c, c + sides, e + sides), (c, e + sides, e)]
        p, t = np.array(p), np.array(t)
        n = np.cross(p[t[:, 1]] - p[t[:, 0]], p[t[:, 2]] - p[t[:, 0]])
        bad = (n * p[t].mean(1)).sum(1) < 0
        t[bad] = t[bad][:, ::-1]
        eyes.append((p + np.array(EYE) * [s, 1, 1], t, np.array(g)))
    return [teeth, claws, _pack(eyes, "eyes", 0.42)]


def part(name: str, p, n, m: dict, y, x) -> tuple:
    """Colour of the narrow strips; how far along lies in u."""
    f = (((x + .5) / SIZE - m["uv"][..., 0].min()) / 0.05).clip(0, 1)
    if name == "teeth":
        col = rgb("#8f8468") + (rgb("#b8ae93") - rgb("#8f8468")) * sm(0.2, 0.7, f)[:, None]
        col = col * (0.42 + 0.58 * sm(0.0, 0.30, f))[:, None]
        rough = 0.35
    elif name == "claws":
        col, rough = rgb("#1b1a1a") + (rgb("#4a4642") - rgb("#1b1a1a")) * sm(0.3, 1.0, f)[:, None], 0.5
    else:                                                                             # pupil, iris, dark rim
        deg = f * 100
        col = rgb("#0a0a0a") + (rgb("#b89a4e") - rgb("#0a0a0a")) * sm(13, 17, deg)[:, None]
        col = col * (1 - 0.35 * sm(28, 42, deg))[:, None]
        col = col + (rgb("#141210") - col) * sm(41, 47, deg)[:, None]
        rough = 0.12
    kls = np.zeros((len(f), 4), np.float32)
    kls[:, 3] = .5
    return col, np.full(len(f), rough, np.float32), np.ones(len(f), np.float32), kls, n


# ---- the coat's locks
def locks(F, M: dict) -> coat.Locks:
    P, T, N = M["P"], M["T"], M["N"]
    L = coat.Locks(F)
    rng = L.rng
    area = np.linalg.norm(np.cross(P[T[:, 1]] - P[T[:, 0]], P[T[:, 2]] - P[T[:, 0]]), axis=1) / 2
    c = P[T].mean(1)

    def grow(share, many, long, wide, lift, sag=.35, segs=3, paler=0.0) -> None:
        w = area * share
        i = rng.choice(len(T), many, p=w / w.sum())
        r = np.sort(rng.random((many, 2)), 1)
        b = np.stack([r[:, 0], r[:, 1] - r[:, 0], 1 - r[:, 1]], 1)[..., None]
        p, n = (P[T[i]] * b).sum(1), unit((N[T[i]] * b).sum(1))
        d = unit(lie(p, n) + rng.normal(0, .16, (many, 3)))
        k = rng.uniform(.7, 1.25, many)
        t = np.clip(np.floor(tone(p, n) + paler + rng.random(many)), 0, 3).astype(int)              # tones mix, no hard borders
        L.grow(p, n, d, long(p) * k if callable(long) else long * k, wide * rng.uniform(.75, 1.25, many), np.clip(lift * rng.uniform(.5, 1.5, many), .03, .9), t, segs, sag)

    x, y, z = c.T
    ax, n = np.abs(x), unit(N[T].mean(1))
    trunk_ = (y > -0.34) * (y < 0.62) * sm(0.44, 0.52, z)
    tail_ = (y < -0.33) * (z > 0.60)
    grow(trunk_ * (1 - .5 * sm(0.70, 0.62, z)), 1000, 0.064, 0.028, 0.18)                                                # the whole trunk
    grow(trunk_ * sm(0.045, 0.02, ax) * (n[:, 2] > 0.4), 190, lambda p: 0.060 + 0.045 * sm(0.0, 0.40, p[:, 1]), 0.032, 0.62)     # the ridge bristles
    ruff = sm(0.36, 0.46, y) * sm(0.645, 0.600, y) * sm(0.46, 0.54, z)
    grow(ruff, 520, lambda p: 0.085 + 0.030 * sm(0.72, 0.62, p[:, 2]), 0.032, 0.38, .5)
    grow(trunk_ * (n[:, 2] < -0.35) * (z < 0.62), 170, 0.066, 0.032, 0.35, .9)                                          # belly
    grow((y < -0.24) * (y > -0.40) * (n[:, 1] < -0.2) * sm(0.44, 0.50, z) * sm(0.72, 0.66, z), 150, 0.085, 0.036, 0.35, .7)            # breeches
    grow((n[:, 1] < -0.2) * sm(0.16, 0.24, z) * sm(0.48, 0.42, z) * (y > 0.1), 90, 0.040, 0.020, 0.35, .6, 2)           # behind the forelegs
    grow((n[:, 1] < -0.1) * sm(0.30, 0.36, z) * sm(0.52, 0.46, z) * (y < 0.0), 70, 0.045, 0.022, 0.3, .6, 2)
    grow((z < 0.46) * sm(0.14, 0.24, z) * (n[:, 1] < 0.0), 110, 0.028, 0.010, 0.10, .2, 2)                              # short on the legs
    grow(tail_ * 1.0, 420, lambda p: 0.075 + 0.045 * sm(-0.36, -0.60, p[:, 1]) - 0.020 * sm(-0.80, -0.94, p[:, 1]), 0.036, 0.42, .9)
    cheek = sm(0.66, 0.62, y) * (y > 0.585) * (z < 0.81)
    grow(cheek * sm(0.02, 0.045, ax), 150, 0.060, 0.030, 0.45, .5, 3, .3)
    grow((y > 0.63) * (y < 0.72) * (z < 0.785) * (z > 0.70) * sm(0.03, 0.045, ax) , 120, 0.034, 0.018, 0.30, .4, 2, .3)
    under = np.degrees(np.arctan2(z - JAW[2], y - JAW[1])) < -GAPE - 5
    grow(under * (y > 0.64) * (n[:, 2] < 0.1), 90, 0.022, 0.011, 0.22, .3, 2, .3)                                      # under the jaw
    grow((y > 0.60) * (y < 0.70) * (z > 0.80) * (z < 0.848), 80, 0.032, 0.017, 0.3, .2, 2)
    grow((z > 0.835) * (z < 0.90) * (n[:, 1] > 0.1) * (y > 0.62), 34, 0.026, 0.009, 0.25, 0, 2, -1.7)                    # in the ears
    return L


# ---- bones and shapes
SHAPES = ["open", "snarl"]
BITE = {"Attack": [(0.0, 0.1, 0.5), (0.18, 0.9, 1.0), (0.30, 1.0, 1.0), (0.40, 0.05, 1.0), (0.62, 0.15, 0.9), (0.9, 0.45, 0.7), (1.33, 0.1, 0.5)],
        "Leap": [(0.0, 0.2, 0.7), (0.25, 1.0, 1.0), (0.62, 1.0, 1.0), (0.75, 0.1, 0.9), (0.92, 0.2, 0.6)],
        "Hit": [(0.0, 0.1, 0.5), (0.10, 0.75, 0.6), (0.35, 0.4, 0.5), (0.67, 0.1, 0.5)],
        "Hit_Heavy": [(0.0, 0.1, 0.5), (0.12, 0.9, 0.6), (0.45, 0.4, 0.4), (0.67, 0.15, 0.4)],
        "Death": [(0.0, 0.1, 0.5), (0.18, 0.8, 0.5), (0.6, 0.35, 0.2), (1.04, 0.28, 0.0)],
        "Run": [(0.0, 0.38, 0.35), (0.27, 0.55, 0.45), (0.54, 0.38, 0.35)],
        "Walk": [(0.0, 0.10, 0.25), (0.52, 0.16, 0.30), (1.04, 0.10, 0.25)],
        "Idle": [(0.0, 0.10, 0.35), (1.0, 0.16, 0.55), (2.2, 0.06, 0.45), (3.33, 0.10, 0.35)],
        "Idle_Look": [(0.0, 0.10, 0.35), (1.3, 0.05, 0.25), (3.33, 0.10, 0.35)],
        "Eat": [(0.0, 0.1, 0.2)] + [(0.7 + 0.24 * k, 0.55 if k % 2 == 0 else 0.10, 0.6) for k in range(6)] + [(2.5, 0.1, 0.2)]}      # seconds, jaw, lips


def weights(rig, p) -> np.ndarray:
    """Bones of places of the closed body."""
    W = rig.weights(p)
    J = {n: i for i, n in enumerate(rig.joints)}
    x, y, z = p.T

    def to(share, bones) -> None:
        w = np.zeros_like(W)
        for b, k in bones.items():
            w[:, J[b]] = k
        W[:] = W * (1 - share[:, None]) + w * share[:, None]

    neck_ = sm(0.44, 0.50, y) * sm(0.52, 0.60, z)
    a, b, c = sm(0.47, 0.54, y), sm(0.54, 0.61, y), sm(0.605, 0.675, y - 0.35 * (0.76 - z).clip(0, .2))
    to(neck_, {"Neck1": 1 - a, "Neck2": a * (1 - b), "Neck3": b * (1 - c), "Head": b * c})
    for s, n in ((-1, "L"), (1, "R")):
        e = sm(0.836, 0.852, z) * (y > 0.60) * (x * s > 0.02) * 0.55
        k = np.clip((z - 0.838) / 0.028, 0, 2.999)
        for i in range(4):
            on = np.clip(1 - np.abs(k - i), 0, 1)
            W[:, J[f"Ear{i + 1}.{n}"]] += e * on
        W[:, J["Head"]] -= e
    W = W.clip(0)
    return W / W.sum(1, keepdims=True)


def posed(p, n, w, deg: float, lips: float) -> tuple:
    """Places and normals with the jaw turned by `deg` from where it stands in the model, the upper lip raised by `lips`."""
    q = swing(p, w, deg)
    m = swing(p + n * 1e-3, w, deg) - q
    if lips:
        x, y, z = p.T
        up = (1 - w) * sm(0.762, 0.742, z) * sm(0.748, 0.780, y) * sm(0.882, 0.862, y) * sm(0.004, 0.012, np.abs(x)) * lips
        crease = (1 - w) * np.exp(-((z - 0.772) / 0.010) ** 2) * sm(0.775, 0.80, y) * sm(0.885, 0.86, y) * lips
        q = q + np.stack([np.sign(x) * (0.0030 * up + 0.0022 * crease), -0.0030 * up, 0.0110 * up + 0.0018 * crease], 1)
        low = w * sm(0.76, 0.80, y) * sm(0.006, 0.014, np.abs(x)) * lips
        q = q + np.stack([np.sign(x) * 0.0012 * low, 0 * x, -0.0035 * low], 1)
    return q, unit(m)


def build(F, M: dict, pieces: list, rig, write) -> None:
    from animal import split
    b = split(M)
    share = jaw_share(M["P"])[b["at"]]
    sets = [(b, share)]
    for m in pieces:
        c = split(m)
        sets.append((c, m["jaw"][c["at"]]))
    L = locks(F, M)
    V, N, UV, T, root, roots = L.done()
    t = unit(np.cross(np.cross(N, np.roll(V, -1, 0) - V + 1e-6), N))
    hair = {"P": V, "N": N, "uv": UV, "tan": np.c_[t, np.ones(len(V))], "T": T}
    rw = jaw_share(roots)
    sets.append((hair, rw[root]))
    P, NN, tan, uv, W, TT, D = [], [], [], [], [], [], {s: ([], []) for s in SHAPES}
    k = 0
    for i, (m, w) in enumerate(sets):
        p, n = posed(m["P"], m["N"], w, GAPE, 0)
        P.append(p), NN.append(n), uv.append(m["uv"]), TT.append(m["T"] + k)
        tan.append(np.c_[unit(swing(m["P"] + m["tan"][:, :3] * 1e-3, w, GAPE) - p), m["tan"][:, 3]])
        if m is hair:                                       # a lock goes with the place it is rooted in
            W.append(weights(rig, posed(roots, roots * 0 + [0, 0, 1], rw, GAPE, 0)[0])[root])
        elif i in (1, 3):
            h = np.zeros((len(p), len(rig.joints)))
            h[:, rig.joints.index("Head")] = 1
            W.append(h)
        else:
            W.append(weights(rig, p))
        for s, deg, lips in (("open", GAPE - 36.0, 0), ("snarl", GAPE, 1.0)):
            q, o = posed(m["P"], m["N"], w, deg, lips)
            if lips and i:
                q, o = p, n
            D[s][0].append(q - p), D[s][1].append(o - n)
        k += len(p)
    c = [np.concatenate(q) for q in (P, NN, tan, uv, W, TT)]
    n = len(c[0])
    prim = {"P": c[0], "N": c[1], "tan": c[2], "uv": c[3], "uv2": np.tile([0.5 / 16, 1.0], (n, 1)), "W": c[4], "T": c[5], "material": f"mat_{NAME}_plain",
            "D": {s: (np.concatenate(D[s][0]), np.concatenate(D[s][1])) for s in SHAPES}}
    tracks = {a["name"]: (np.array([q[0] for q in BITE[a["name"]]]), np.array([q[1:] for q in BITE[a["name"]]])) for a in rig.j["animations"]}
    write(rig, Path(f"{OUT}.glb"), NAME, [prim], SHAPES, tracks)
    np.savez("/tmp/beasts/wolf/prim.npz", **{q: prim[q] for q in ("P", "N", "uv", "W", "T")}, open=prim["D"]["open"][0], snarl=prim["D"]["snarl"][0])
    print("triangles", len(c[5]), "of them locks", len(T), "points", n)


def look(F: Field, axis: str) -> np.ndarray:
    """A quick picture along an axis: side, front, top."""
    d = np.concatenate([F.d[:0:-1], F.d[1:]], 0)
    d = {"side": d[::-1], "front": d[:, ::-1].swapaxes(0, 1), "top": d[:, :, ::-1].transpose(2, 0, 1), "under": d[::-1].transpose(2, 0, 1)}[axis]
    hit = d < 0
    i = hit.argmax(0)
    g = np.gradient(np.where(hit.any(0), i, np.nan) + np.take_along_axis(d, i[None], 0)[0] / F.step)
    n = np.stack([-np.nan_to_num(g[0]), -np.nan_to_num(g[1]), -np.ones_like(g[0])], -1) * [-1, -1, 1]
    n /= np.linalg.norm(n, axis=-1, keepdims=True)
    s = (n @ (np.array([0.35, 0.75, -0.55]) / 1.0)).clip(0.02, 1)
    im = np.where(hit.any(0), 40 + 200 * s, 20).astype(np.uint8)
    return im.T[::-1] if axis != "side" else im.T[::-1, ::-1]


if __name__ == "__main__":
    from PIL import Image
    import time
    t0 = time.time()
    if sys.argv[1] == "head":
        F = body(0.0012, (0, 0.55, 0.62), (0.12, 0.93, 0.96))
    else:
        F = body(0.004)
    print("field", F.n, round(time.time() - t0, 1), "s")
    ims = [Image.fromarray(look(F, a)) for a in ("side", "front", "top", "under")]
    k = 2.2 if sys.argv[1] == "body" else 2.0
    ims = [i.resize((int(i.width * k), int(i.height * k)), Image.BICUBIC) for i in ims]
    W = max(ims[0].width + ims[1].width, ims[2].width + ims[3].width)
    H = max(ims[0].height, ims[1].height)
    o = Image.new("L", (W, H + max(ims[2].height, ims[3].height)))
    o.paste(ims[0], (0, 0)), o.paste(ims[1], (ims[0].width, 0)), o.paste(ims[2], (0, H)), o.paste(ims[3], (ims[2].width, H))
    o.save(sys.argv[2])
    print(o.size, round(time.time() - t0, 1), "s")
