"""How the craft's things look a hand away. Painters take the texels of one kind (`t`, arms/colour.py), places in metres of the thing's own frame. Everything is old,
greasy, sooted and dull; colours are kept under what the grade takes for blood or fire (art-direction.md 2.1)."""
import sys
from pathlib import Path

import numpy as np

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent / "arms"))
sys.path.insert(0, str(HERE.parent / "weapons"))
from colour import cells, fbm, lerp, rgb, sm, value  # noqa: E402
import finish  # noqa: E402

TAU = 2 * np.pi
f32 = finish.f32


def shut_in(t, low: float = 0.45) -> None:
    """Dirt and shade where a place is shut in."""
    t.mul(low + (1 - low) * sm(0.05, 0.85, t.ao))


def stone(t) -> None:
    """Grey tonalite, dressed with a point: pale feldspar, black flecks of mica. The bowl is ground smooth and stained by all it ever held."""
    Q, P, ao, e = t.Q, t.P, t.ao, t.edge
    r, y = np.hypot(P[:, 0], P[:, 2]), P[:, 1]
    inside = sm(0.0625, 0.0585, r) * sm(0.031, 0.034, y)
    big, mid, fine = fbm(Q, 26, 3, 1), fbm(Q, 120, 3, 2), value(Q, 1500, 3)
    t.col[:] = lerp(rgb("#57544d"), rgb("#7b766b"), (0.55 * big + 0.45 * mid)[:, None])
    d1, d2 = cells(Q, np.array([410.0, 520.0, 410.0]), 4)                              # crystals
    own = value(np.floor(Q * 460) / 460 + 0.001, 700, 5)
    t.mix("#a19a8a", 0.42 * sm(0.55, 0.85, own) * sm(0.02, 0.2, d2 - d1))
    b1, _ = cells(Q + 0.0006 * (fbm(Q, 500, 2, 6)[:, None] - 0.5), np.full(3, 300.0), 7)
    fleck = sm(0.30, 0.18, b1) * sm(0.40, 0.55, value(Q, 210, 8))
    t.mix("#1b1a19", 0.80 * fleck)
    # the point of the mason's pick: pits all over the outside, worn away where hands and pestle go
    p1, _ = cells(Q + 0.0012 * (fbm(Q, 150, 2, 9)[:, None] - 0.5), np.full(3, 205.0), 10)
    pit = sm(0.46, 0.10, p1) * (1 - inside) * (1 - 0.55 * sm(0.12, 0.4, e))
    t.h += -0.00075 * pit * (0.5 + 0.8 * big) + 0.00028 * (mid - 0.5) + 0.00005 * (fine - 0.5) - 0.00010 * fleck * inside
    t.rough[:] = 0.88 - 0.05 * mid
    # the bowl: smooth, scored in rings, stained green-black and brown, a tide line where the last thing stood
    a = np.arctan2(P[:, 0], P[:, 2])
    ring = sm(0.10, 0.0, abs(value(f32(a * 3, y * 1300, r * 900), 1.0, 11) - 0.5)) * sm(0.45, 0.65, value(Q, 90, 12))
    t.h -= 0.00008 * ring * inside
    stain = inside * sm(0.080, 0.052, y + 0.022 * (fbm(Q, 45, 3, 13) - 0.5))
    t.mix("#25231a", 0.66 * stain)
    t.mix("#3a2f1f", 0.40 * inside * np.exp(-((y - 0.076 + 0.012 * (fbm(Q, 60, 3, 14) - 0.5)) / 0.0035) ** 2))
    t.rough[:] = lerp(t.rough, 0.62 + 0.12 * mid, inside)
    # hands on the ribs, soot and table dirt at the foot, grey lime dust in the pits
    hand = sm(0.28, 0.72, fbm(Q, 36, 3, 15) + 0.18 * sm(0.02, 0.35, e) - 0.05) * (1 - inside) * sm(0.02, 0.05, y)
    t.mix("#2b2722", 0.42 * hand)
    t.rough[:] = lerp(t.rough, 0.70, 0.7 * hand)
    t.mix("#1f1b17", 0.60 * sm(0.030, 0.004, y + 0.016 * (fbm(Q, 50, 3, 16) - 0.5)))
    t.mix("#8b8474", 0.28 * pit * sm(0.5, 0.7, fbm(Q, 70, 3, 17)))
    # the flakes knocked off its rim are paler than the rest, but not new
    t.mix("#8d8779", 0.35 * sm(0.18, 0.42, e + 0.2 * (mid - 0.5)) * (1 - inside))
    # a crack runs down from the rim and is dark with grease
    for at, low, k in ((2.02, 0.036, 0), (4.4, 0.078, 1)):
        way = at + 0.16 * np.sin(y * 75 + k) + 0.22 * (value(f32(y * 260, 0 * y, 0 * y), 1.0, 20 + k) - 0.5)
        d = abs((a - way + np.pi) % TAU - np.pi) * np.maximum(r, 0.02)
        c = sm(0.0008, 0.00025, d) * sm(low, low + 0.012, y)
        t.h -= 0.0009 * c
        t.mix("#0d0b0a", 0.90 * c)
        t.mix("#2a241d", 0.40 * sm(0.0050, 0.0010, d) * sm(low, low + 0.02, y))
    shut_in(t, 0.42)


def pestle(t) -> None:
    y = t.P[:, 1]
    hand = np.clip(sm(0.062, 0.085, y) * sm(0.170, 0.150, y), 0, 1) * 0.9
    finish.wood(t, "#6d5338", "#38281a", hand, 0.8, seed=700, cracks=5)
    wet = sm(0.052, 0.020, y + 0.022 * (fbm(t.Q, 55, 3, 701) - 0.5))                    # soaked by what it crushed
    t.mix("#1c1a12", 0.72 * wet)
    t.mix("#4d4930", 0.35 * wet * sm(0.52, 0.70, fbm(t.Q, 260, 3, 702)) * sm(0.028, 0.006, y))        # green paste dried on it
    t.rough[:] = lerp(t.rough, 0.66, wet)
    fray = sm(0.012, 0.002, y)
    t.h += 0.00035 * fray * (fbm(t.Q * np.array([1, 0.2, 1], np.float32), 900, 2, 703) - 0.5)
    # a long split from the knob down
    a = np.arctan2(t.P[:, 2], t.P[:, 0])
    way = 0.7 + 1.6 * (y - 0.12) + 0.10 * (value(f32(y * 220, 0 * y, 0 * y), 1.0, 704) - 0.5)
    d = abs((a - way + np.pi) % TAU - np.pi) * 0.0125
    split = sm(0.0009, 0.0002, d) * sm(0.092, 0.115, y)
    t.h -= 0.0011 * split
    t.mix("#0c0907", 0.88 * split)


def dish(t, size: float = 1.0) -> None:
    """Iron that has stood in fire every day: scale, red-brown rust gone grey, ash in every corner. `size`: what it was made smaller by."""
    finish.iron(t, 0.50, 0.55, seed=720)
    P, Q, N = t.P / size, t.Q, t.N
    r, y = np.hypot(P[:, 0], P[:, 2]), P[:, 1]
    inside = sm(0.118, 0.112, r) * sm(0.2, 0.5, N[:, 1]) * sm(0.104, 0.096, y)
    ash = np.clip(inside * 0.9 + 0.55 * sm(0.45, 0.68, fbm(Q, 60, 4, 721)) * sm(0.35, 0.8, N[:, 1]), 0, 1)
    t.mix("#5d5852", 0.62 * ash * (0.6 + 0.6 * fbm(Q, 300, 3, 722)))
    burnt = sm(0.060, 0.090, y) * sm(0.128, 0.110, y) * sm(0.40, 0.62, fbm(Q, 38, 3, 723))
    t.mix("#2b1c14", 0.50 * burnt)
    # scale coming off in flakes where the straps lie in the heat
    d1, d2 = cells(Q + 0.002 * (fbm(Q, 120, 2, 724)[:, None] - 0.5), np.full(3, 150.0), 725)
    flake = sm(0.52, 0.60, fbm(Q, 85, 3, 726))
    t.h += 0.00030 * flake * sm(0.02, 0.10, d2 - d1)
    t.mix("#15120f", 0.45 * flake)
    t.metal *= 1 - np.clip(0.8 * ash + 0.4 * burnt + 0.35 * flake, 0, 1)
    t.rough[:] = lerp(t.rough, 0.95, np.clip(ash + 0.5 * burnt, 0, 1))
    shut_in(t, 0.35)


def copper(t) -> None:
    """Outside black with years of fires, brown copper where it was scoured; inside grey tin worn through to the copper, a burnt tide line, a green spot or two."""
    P, Q, N, ao, e = t.P, t.Q, t.N, t.ao, t.edge
    r, y = np.hypot(P[:, 0], P[:, 2]), P[:, 1]
    toward = (N[:, 0] * P[:, 0] + N[:, 2] * P[:, 2]) / np.maximum(r, 1e-4)
    inside = np.where(y > 0.0465, 0.5, np.where((toward < -0.1) | ((N[:, 1] > 0.5) & (y < 0.02)), 1.0, 0.0)).astype(np.float32)
    big, mid, fine = fbm(Q, 34, 3, 741), fbm(Q, 160, 3, 742), value(Q, 1400, 743)
    # beaten: flat shallow facets in rings
    d1, d2 = cells(Q, np.full(3, 118.0), 744)
    t.h += 0.00030 * d1 * d1 * sm(0.02, 0.30, d2 - d1) + 0.00007 * (mid - 0.5) + 0.00002 * (fine - 0.5)
    t.col[:] = lerp(rgb("#4a3023"), rgb("#79543c"), (0.5 * big + 0.5 * mid)[:, None])
    t.metal[:] = 0.85
    t.rough[:] = 0.44 + 0.20 * mid
    tarnish = sm(0.35, 0.65, fbm(Q, 70, 4, 745))
    t.mix("#3a2a20", 0.62 * tarnish)
    t.rough[:] = lerp(t.rough, 0.62, tarnish)
    # inside: tin
    tin = inside * sm(0.62, 0.50, fbm(Q, 52, 4, 746) + 0.18 * sm(0.030, 0.0, r) * (y < 0.01))
    t.mix("#6a665e", 0.86 * tin)
    t.mix("#3b3833", 0.50 * tin * sm(0.42, 0.65, fbm(Q, 110, 3, 747)))
    t.rough[:] = lerp(t.rough, 0.50 + 0.15 * mid, tin)
    burnt = inside * np.exp(-((y - 0.031 + 0.010 * (fbm(Q, 40, 3, 748) - 0.5)) / 0.0032) ** 2)
    crust = np.clip(burnt * 1.2 + inside * sm(0.63, 0.72, fbm(Q, 90, 3, 749)), 0, 1)
    t.mix("#191209", 0.85 * crust)
    t.metal *= 1 - 0.9 * crust
    t.rough[:] = lerp(t.rough, 0.90, crust)
    t.h += 0.00020 * crust * fbm(Q, 700, 2, 750)
    a = np.arctan2(P[:, 0], P[:, 2])
    run = inside * sm(0.030, 0.036, y) * sm(0.62, 0.74, value(f32(a * 7, 0 * a, 0 * a), 1.0, 751))
    t.mix("#2a1e10", 0.55 * run)
    # outside: soot, thickest below, wiped off the belly by a rag and off the rim by use
    soot = (1 - inside) * sm(0.24, 0.52, 0.70 + 0.50 * (fbm(Q, 44, 4, 752) - 0.5) - 0.55 * sm(0.018, 0.044, y) * sm(0.35, 0.65, fbm(Q, 24, 3, 753)) - 0.5 * sm(0.043, 0.047, y))
    t.mix("#0c0a09", 0.93 * soot)
    t.metal *= 1 - 0.92 * soot
    t.rough[:] = lerp(t.rough, 0.93, soot)
    t.h += 0.00014 * soot * fbm(Q, 500, 3, 754)
    rub = sm(0.15, 0.42, e + 0.25 * (fbm(Q, 220, 3, 755) - 0.5)) * (1 - 0.6 * soot) * sm(0.040, 0.046, y)
    t.mix("#8a6347", 0.55 * rub)
    t.rough[:] = lerp(t.rough, 0.36, 0.7 * rub)
    green = sm(0.70, 0.78, fbm(Q, 58, 4, 756)) * (1 - soot) * sm(0.8, 0.5, ao)
    t.mix("#4a5a4c", 0.55 * green)
    t.metal *= 1 - green
    t.rough[:] = lerp(t.rough, 0.95, green)
    shut_in(t, 0.45)


def strap(t) -> None:
    finish.iron(t, 0.28, 0.9, seed=760)
    soot = sm(0.105, 0.072, t.P[:, 2] + 0.016 * (fbm(t.Q, 60, 3, 761) - 0.5))
    t.mix("#0d0b0a", 0.80 * soot)
    t.metal *= 1 - 0.8 * soot
    t.rough[:] = lerp(t.rough, 0.93, soot)


def grip(t, middle, lean) -> None:
    """Ash wood round the strap; its grain runs along it, so it is painted with its length laid along y."""
    P, Q, pos = t.P, t.Q, t.P - middle
    side = np.array([1.0, 0, 0])
    b = np.stack([side, lean, np.cross(side, lean)], 1)
    t.P = pos @ b
    t.Q = t.P.astype(np.float32)
    along = t.P[:, 1]
    finish.wood(t, "#6b543b", "#36281b", 0.95 * sm(0.055, 0.035, abs(along)), 0.8, seed=770, cracks=6)
    t.mix("#0e0b09", 0.80 * sm(-0.020, -0.056, along + 0.018 * (fbm(t.Q, 70, 3, 771) - 0.5)))              # charred towards the pan
    for q in (-0.0515, 0.0480):
        g = np.exp(-((along - q) / 0.0008) ** 2)
        t.h -= 0.0004 * g
        t.mul(1 - 0.6 * g)
    t.P, t.Q = P, Q


def cork(t) -> None:
    Q = t.Q
    t.col[:] = lerp(rgb("#5c4a35"), rgb("#86704f"), fbm(Q, 260, 3, 780)[:, None])
    d1, _ = cells(Q * np.array([1, 0.55, 1], np.float32), np.full(3, 520.0), 781)
    pit = sm(0.32, 0.12, d1) * sm(0.45, 0.6, value(Q, 300, 782))
    t.h += -0.00050 * pit + 0.00012 * (fbm(Q, 900, 2, 783) - 0.5)
    t.mix("#1f1710", 0.80 * pit)
    t.mix("#1a1711", 0.70 * sm(-0.002, -0.009, t.P[:, 1] + 0.004 * (fbm(Q, 300, 2, 784) - 0.5)))             # soaked
    t.rough[:] = 0.90
    shut_in(t)


def clay(t) -> None:
    """Coarse red clay burnt grey-brown in a smoky kiln, grease soaked through its side."""
    P, Q, e = t.P, t.Q, t.edge
    r, y = np.hypot(P[:, 0], P[:, 2]), P[:, 1]
    big, mid, fine = fbm(Q, 38, 3, 790), fbm(Q, 170, 3, 791), value(Q, 1500, 792)
    t.col[:] = lerp(rgb("#4d3e33"), rgb("#7a6655"), (0.6 * big + 0.4 * mid)[:, None])
    t.mix("#2a2420", 0.60 * sm(0.45, 0.68, fbm(Q, 28, 3, 793)))                                             # smoke in the kiln
    g1, _ = cells(Q, np.full(3, 480.0), 794)                                                                       # grit
    grit = sm(0.26, 0.14, g1) * sm(0.5, 0.65, value(Q, 260, 795))
    t.mix("#94897a", 0.45 * grit)
    line = 0.5 + 0.5 * np.sin(y * 5200 + 2.5 * np.arctan2(P[:, 0], P[:, 2]) + 5 * mid)
    t.h += 0.00006 * line + 0.00018 * (mid - 0.5) + 0.00016 * grit + 0.00003 * (fine - 0.5)
    t.rough[:] = 0.88 - 0.05 * mid
    fat = sm(0.42, 0.62, fbm(Q, 46, 3, 796) + 0.20 * sm(0.030, 0.050, y) - 0.08)
    t.mix("#1f1813", 0.52 * fat)
    t.rough[:] = lerp(t.rough, 0.66, fat)
    paste = sm(0.0285, 0.0255, r) * sm(0.010, 0.02, y) + sm(0.62, 0.72, fbm(Q, 120, 3, 797)) * sm(0.047, 0.054, y)
    t.mix("#5b5648", 0.55 * np.clip(paste, 0, 1))                                                             # what was in it before
    t.mix("#8d7a66", 0.40 * sm(0.2, 0.45, e + 0.2 * (mid - 0.5)))
    shut_in(t, 0.40)


def linen(t) -> None:
    """Old linen: a coarse open weave, grey with washing, fat stains."""
    P, Q = t.P, t.Q
    u, v = P[:, 0] + 0.0009 * (fbm(Q, 90, 2, 800) - 0.5), P[:, 2] + 0.0009 * (fbm(Q, 90, 2, 801) - 0.5)
    su, sv = np.sin(u * TAU * 1050), np.sin(v * TAU * 1050)
    over = np.sign(np.sin(u * TAU * 525) * np.sin(v * TAU * 525))
    weave = np.where(over > 0, abs(su), abs(sv))
    t.h += 0.00010 * weave + 0.00020 * (fbm(Q, 240, 3, 802) - 0.5)
    t.col[:] = lerp(rgb("#6f6857"), rgb("#928a76"), fbm(Q, 60, 3, 803)[:, None]) * (0.78 + 0.26 * weave)[:, None]
    stain = sm(0.50, 0.60, fbm(Q, 34, 3, 804))
    t.mix("#3f3423", 0.52 * stain)
    t.mix("#2b2217", 0.40 * np.exp(-((fbm(Q, 34, 3, 804) - 0.52) / 0.012) ** 2))
    t.mix("#3a3227", 0.45 * sm(0.040, 0.049, np.hypot(P[:, 0], P[:, 2])))
    t.rough[:] = 0.95
    shut_in(t, 0.45)


def string(t) -> None:
    Q = t.Q
    t.col[:] = lerp(rgb("#4a3d2a"), rgb("#75644a"), fbm(Q, 500, 2, 810)[:, None])
    t.h += 0.00018 * np.sin((Q[:, 0] + Q[:, 1] + Q[:, 2]) * 5200)
    t.rough[:] = 0.95
    shut_in(t)


def tallow(t) -> None:
    """Fat that nobody rendered clean: yellow grey, bloomed white on its high places, dirt and short hairs set in it, a thumb's mark."""
    P, Q, ao, e = t.P, t.Q, t.ao, t.edge
    y, a = P[:, 1], np.arctan2(P[:, 0], P[:, 2])
    big, mid, fine = fbm(Q, 30, 3, 820), fbm(Q, 130, 3, 821), value(Q, 1300, 822)
    t.col[:] = lerp(rgb("#756b50"), rgb("#a0967a"), (0.55 * big + 0.45 * mid)[:, None])
    t.mix("#5a5442", 0.55 * sm(0.52, 0.70, fbm(Q, 48, 3, 823)))
    t.mix("#b4ac95", 0.42 * sm(0.10, 0.38, e + 0.3 * (fbm(Q, 200, 3, 824) - 0.5)) * sm(0.45, 0.6, big))
    vein = sm(0.045, 0.0, abs(fbm(Q * np.array([1, 0.45, 1], np.float32), 70, 3, 825) - 0.5)) * sm(0.45, 0.62, value(Q, 40, 826))
    t.mix("#4c3a35", 0.32 * vein)                                                                                  # grey red threads, as in meat fat
    t.h += 0.00030 * (mid - 0.5) + 0.00004 * (fine - 0.5)
    pores, _ = cells(Q, np.full(3, 420.0), 827)
    hole = sm(0.20, 0.09, pores) * sm(0.58, 0.68, value(Q, 120, 828))
    t.h -= 0.00055 * hole
    t.mul(1 - 0.55 * hole)
    rng = np.random.default_rng(829)
    for k in range(34):                                                                                            # hairs and chaff
        y0, a0, w = rng.uniform(0.010, 0.178), rng.uniform(0, TAU), rng.uniform(0, np.pi)
        u, v = ((a - a0 + np.pi) % TAU - np.pi) * 0.0165, y - y0
        s, d = u * np.cos(w) + v * np.sin(w), -u * np.sin(w) + v * np.cos(w)
        d = d + rng.uniform(-30, 30) * s * s
        on = sm(0.00030, 0.00012, abs(d)) * sm(rng.uniform(0.003, 0.012), 0.002, abs(s))
        t.mix("#241b14", 0.72 * on)
        t.h += 0.00006 * on
    for a0, y0 in ((0.25, 0.088), (3.6, 0.112)):                                                              # pressed by a thumb while it was soft
        u, v = ((a - a0 + np.pi) % TAU - np.pi) * 0.0165, y - y0
        m = np.exp(-((u / 0.0070) ** 2 + (v / 0.0095) ** 2) ** 2)
        rr = np.hypot(u * 1.3, v + 0.004)
        t.h += -0.0011 * m + 0.00005 * m * np.sin(rr * TAU / 0.00052 + 1.5 * np.sin(3 * np.arctan2(u, v)))
        t.mix("#4c4636", 0.35 * m)
    grime = sm(0.020, 0.0, y + 0.010 * (fbm(Q, 70, 3, 830) - 0.5))
    t.mix("#2f2a20", 0.62 * grime)
    char = sm(0.0078, 0.0030, np.hypot(P[:, 0] - 0.0005, P[:, 2]) + 0.002 * (mid - 0.5)) * sm(0.181, 0.1825, y)
    t.mix("#17120d", 0.75 * char)
    t.rough[:] = 0.52 + 0.20 * mid + 0.15 * grime
    shut_in(t, 0.50)


def wick(t) -> None:
    t.col[:] = rgb("#17120e")
    t.h += 0.00015 * np.sin((t.P[:, 1] * 1.4 + t.P[:, 0]) * 6500)
    t.mix("#5a4d38", 0.7 * sm(0.1865, 0.1840, t.P[:, 1]))
    t.rough[:] = 0.95


def wax(t) -> None:
    """Old beeswax: brown yellow, a grey bloom on what stands out, the broken sides rough and lighter, finger grease and chaff."""
    Q, e = t.Q, t.edge
    big, mid, fine = fbm(Q, 60, 3, 850), fbm(Q, 230, 3, 851), fbm(Q, 900, 2, 852)
    t.col[:] = lerp(rgb("#6b5226"), rgb("#957a42"), (0.6 * big + 0.4 * mid)[:, None])
    side = sm(0.75, 0.45, abs(t.N[:, 1]))
    t.mix("#a8905c", 0.35 * side * sm(0.4, 0.65, mid))
    t.mix("#8f8a78", 0.50 * sm(0.15, 0.45, e + 0.4 * (mid - 0.5)) * sm(0.42, 0.6, big))
    t.h += 0.00045 * (mid - 0.5) + 0.00022 * side * (fine - 0.5)
    t.mix("#2c2213", 0.55 * sm(0.62, 0.74, fbm(Q, 120, 3, 853)))
    t.mix("#1b140c", 0.7 * sm(0.80, 0.86, value(Q * np.array([1, 0.3, 1], np.float32), 700, 854)))
    t.rough[:] = 0.50 + 0.25 * mid
    shut_in(t, 0.55)


def comb(t) -> None:
    """Cells of five millimetres, capped, open or broken, honey standing in them and run over the rim."""
    P, Q = t.P, t.Q
    top = sm(0.45, 0.75, abs(t.N[:, 1]))
    x, z = P[:, 0] / 0.0050 + 0.25 * (fbm(Q, 90, 2, 860) - 0.5), P[:, 2] / 0.0050
    best, own = np.full(t.n, 9.0, np.float32), np.zeros(t.n, np.float32)
    row = np.round(z / 0.866)
    for k in (-1, 0, 1):
        c = row + k
        off = 0.5 * (c % 2)
        cx = np.round(x - off) + off
        for j in (-1, 0, 1):
            d = np.hypot(x - cx - j, z - c * 0.866)
            near = d < best
            best = np.where(near, d, best)
            own = np.where(near, np.modf(np.sin((cx + j) * 12.99 + c * 78.23) * 43758.5)[0] % 1.0, own)
    wall = sm(0.34, 0.46, best) * top
    open_ = sm(0.55, 0.60, own) * top * (1 - wall)
    big = fbm(Q, 70, 3, 861)
    t.col[:] = lerp(rgb("#7a5a26"), rgb("#a98949"), big[:, None])
    t.mix("#3a2009", 0.88 * open_)
    t.mix("#5a3410", 0.75 * (1 - top) * sm(0.35, 0.6, big))
    t.mix("#b39a63", 0.45 * wall)
    t.h += 0.0004 * wall - 0.0013 * open_ + 0.0003 * (fbm(Q, 300, 3, 862) - 0.5)
    honey = np.clip(open_ + sm(0.52, 0.66, fbm(Q, 45, 3, 863)), 0, 1)
    t.mix("#4f2c0b", 0.45 * honey * (1 - wall))
    t.rough[:] = lerp(0.62, 0.16, honey)
    shut_in(t, 0.5)


def bark(t) -> None:
    """Hazel: grey brown, freckled, scuffed; white wood where the knife made the point, muddy from the first scratch."""
    P, Q = t.P, t.Q
    y = P[:, 1]
    grain = fbm(Q * np.array([1, 0.12, 1], np.float32), 420, 3, 870)
    t.col[:] = lerp(rgb("#3a3026"), rgb("#6b5d4b"), (0.5 * grain + 0.5 * fbm(Q, 90, 3, 871))[:, None])
    t.mix("#8b7e69", 0.6 * sm(0.72, 0.80, value(Q * np.array([1, 0.4, 1], np.float32), 380, 872)))
    cut = sm(0.050, 0.042, y + 0.012 * (fbm(Q, 130, 2, 873) - 0.5))
    t.mix("#9c8a68", 0.90 * cut * (0.6 + 0.4 * grain))
    t.mix("#2a221a", 0.85 * sm(0.036, 0.012, y + 0.014 * (fbm(Q, 160, 3, 874) - 0.5)))
    t.h += 0.00035 * (grain - 0.5) * (1 - 0.6 * cut)
    t.rough[:] = 0.88
    shut_in(t, 0.55)


def split(t) -> None:
    P, Q = t.P, t.Q
    y = P[:, 1]
    grain = fbm(Q * np.array([1, 0.05, 1], np.float32), 1600, 3, 880)
    t.col[:] = lerp(rgb("#6e5535"), rgb("#a08358"), grain[:, None])
    t.h += 0.00010 * (grain - 0.5)
    burnt = sm(0.128, 0.150, y + 0.012 * (fbm(Q, 300, 2, 881) - 0.5))
    t.mix("#35210f", 0.8 * sm(0.105, 0.140, y))
    t.mix("#0d0b0a", 0.96 * burnt)
    t.rough[:] = 0.85
    shut_in(t, 0.6)


# ---------------------------------------------------------------------------------------------------------------- the page
def written(w: float, h: float, seed: int = 0):
    """The ink on the leaf as (picture, places per metre): lines in a quick hand that nobody has to read, a pestle in its mortar, a yarrow, a blade. Row 0 is the head."""
    from PIL import Image, ImageDraw, ImageFilter
    k = 16000                                     # places a metre
    W, H = int(w * k), int(h * k)
    img = Image.new("L", (W, H), 0)
    d = ImageDraw.Draw(img)
    rng = np.random.default_rng(840 + seed)
    px = lambda q: tuple(np.asarray(q, float) * k)      # noqa: E731

    def stroke(points, thick0: float, press: float = 0.5) -> None:
        q = np.asarray(points, float)
        t = np.linspace(0, len(q) - 1, max(4, 10 * len(q)))
        i = np.clip(t.astype(int), 0, len(q) - 2)
        f = (t - i)[:, None]
        a = lambda j: q[np.clip(j, 0, len(q) - 1)]          # noqa: E731
        c = 0.5 * (2 * a(i) + (a(i + 1) - a(i - 1)) * f + (2 * a(i - 1) - 5 * a(i) + 4 * a(i + 1) - a(i + 2)) * f ** 2 + (3 * a(i) - a(i - 1) - 3 * a(i + 1) + a(i + 2)) * f ** 3)
        way = np.gradient(c, axis=0)
        slant = abs(way @ np.array([0.62, 0.78])) / np.maximum(np.linalg.norm(way, axis=1), 1e-9)           # a broad quill held at a slant
        wide = thick0 * (1 - press + press * 1.5 * slant)
        for (p0, p1, b) in zip(c[:-1], c[1:], wide):
            d.line([px(p0), px(p1)], fill=255, width=max(1, int(b * k)))
            r = b / 2
            d.ellipse([*(np.asarray(px(p1)) - r * k), *(np.asarray(px(p1)) + r * k)], fill=255)

    def word(x: float, y: float, long: float, size: float) -> float:
        n = max(2, int(long / (size * 0.62)))
        pts, end = [], x
        tall = rng.random(n)
        for j in range(n):
            cx = x + (j + 0.5) * size * 0.62 + rng.normal(0, size * 0.05)
            up = size * (1.05 if tall[j] > 0.80 else 0.46) * rng.uniform(0.85, 1.1)
            down = size * (0.62 if tall[j] < 0.12 else 0.0)
            pts += [(cx - size * 0.24, y - up * 0.55), (cx - size * 0.02 + 0.16 * up, y - up), (cx + size * 0.02, y - up * 0.42), (cx - size * 0.06, y + down), (cx + size * 0.17, y - size * 0.05 + down * 0.35)]
            end = cx + size * 0.3
        stroke(pts, size * 0.135)
        return end
    top = 0.016
    end = word(0.014, top, 0.030, 0.0082)                                     # a head line, larger
    end = word(end + 0.004, top, 0.040, 0.0082)
    stroke([(0.013, top + 0.0045), (0.050, top + 0.0040), (end + 0.004, top + 0.0050)], 0.0005)
    y = top + 0.0125
    while y < h - 0.012:
        left, right = 0.012, w - 0.012 + rng.normal(0, 0.003)
        if 0.030 < y < 0.076:
            right = w - 0.052                                                      # room for the mortar
        if 0.104 < y < 0.150:
            left = 0.050                                                            # room for the plant
        x = left + rng.normal(0, 0.0008)
        if rng.random() < 0.25 and y > 0.09:
            right -= rng.uniform(0.02, 0.05)
        while x < right - 0.007:
            x = word(x, y + 0.0006 * np.sin(x * 60 + y * 90), min(rng.uniform(0.004, 0.017), right - x), 0.0046) + 0.0024
        y += 0.0072 * rng.uniform(0.95, 1.08) + (0.006 if 0.084 < y < 0.092 else 0)
    m = np.array([w - 0.031, 0.056])                                             # the mortar and its pestle
    for q in ([(-0.013, -0.008), (-0.011, 0.004), (-0.006, 0.010), (0.006, 0.010), (0.011, 0.004), (0.013, -0.008)], [(-0.013, -0.008), (0, -0.0105), (0.013, -0.008), (0, -0.0055), (-0.013, -0.008)],
              [(-0.007, 0.010), (-0.009, 0.014), (0.009, 0.014), (0.007, 0.010)], [(0.001, -0.007), (0.010, -0.021)], [(0.004, -0.006), (0.013, -0.020)], [(0.010, -0.021), (0.0125, -0.0225), (0.013, -0.020)]):
        stroke(m + np.array(q), 0.00055)
    for j in range(11):
        s = -0.010 + 0.0010 * j
        stroke(m + np.array([(0.011 - 0.0006 * j, s + 0.006), (0.004 + 0.0002 * j, s + 0.0085)]), 0.00028)
    f = np.array([0.030, 0.146])                                                # the yarrow
    stroke(f + np.array([(0, 0), (0.0015, -0.012), (-0.0005, -0.026)]), 0.0006)
    for j in range(7):
        s = -0.004 - 0.0028 * j
        for side in (-1, 1):
            long = 0.0115 - 0.0011 * j
            stroke(f + np.array([(0.0008, s), (side * long * 0.6, s - 0.0035), (side * long, s - 0.0045)]), 0.0004)
            for g in range(5):
                c = side * long * (0.3 + 0.15 * g)
                stroke(f + np.array([(c, s - 0.0026 - 0.0004 * g), (c + side * 0.0008, s - 0.0048 - 0.0004 * g)]), 0.0003)
                stroke(f + np.array([(c, s - 0.0026 - 0.0004 * g), (c + side * 0.0012, s - 0.0008 - 0.0004 * g)]), 0.0003)
    for j in range(17):
        c = f + np.array([-0.0105 + 0.0013 * j, -0.0330 - 0.0025 * np.sin(np.pi * j / 16)])
        stroke([f + np.array([-0.0005, -0.026]), (f + np.array([0, -0.030]) + c) / 2, c], 0.0003)
        stroke([c + (-0.0007, 0), c + (0, -0.0008), c + (0.0007, 0), c + (0, 0.0007), c + (-0.0007, 0)], 0.0004)
    return np.asarray(img.filter(ImageFilter.GaussianBlur(1.0)), np.float32) / 255, k


def page(t, w: float, h: float, back: bool = False) -> None:
    from scipy.ndimage import gaussian_filter, map_coordinates
    P, Q = t.P, t.Q
    x, z = P[:, 0] + w / 2, P[:, 2] + h / 2
    cloud, mid, fine = fbm(Q, 45, 4, 850), fbm(Q, 300, 4, 851), fbm(Q, 2400, 2, 852)
    t.col[:] = lerp(rgb("#8a7650"), rgb("#ab976c"), sm(0.25, 0.75, 0.6 * cloud + 0.4 * mid)[:, None]) * (0.92 + 0.16 * fine)[:, None]
    laid = np.sin(TAU * x / 0.00105 + 2 * cloud)
    chain = abs((z / 0.0255) % 1.0 - 0.5) * 0.0255
    t.h += 0.000012 * laid - 0.00003 * np.exp(-((chain - 0.0127) / 0.0004) ** 2) + 0.00008 * (mid - 0.5) + 0.00002 * (fine - 0.5)
    t.mul(1 + 0.022 * laid)
    t.rough[:] = 0.92
    edge = np.minimum(np.minimum(x, w - x), np.minimum(z, h - z))
    t.mix("#3c2c1a", 0.62 * sm(0.0075, 0.0, edge + 0.006 * (fbm(Q, 120, 3, 853) - 0.5)))
    t.mix("#1c140c", 0.60 * sm(0.0014, 0.0, edge + 0.0014 * (fbm(Q, 400, 2, 854) - 0.5)))
    for q in (abs(z - 0.48 * h), abs(x - 0.53 * w)):                        # where it was folded: dirt in the fold, the paper thin
        f = np.exp(-(q / 0.0007) ** 2)
        t.h -= 0.00010 * f
        t.mix("#4a3822", 0.50 * f + 0.20 * np.exp(-(q / 0.0035) ** 2) * mid)
    if not back:
        ink, k = written(w, h)
        at = [np.clip(z * k, 0, ink.shape[0] - 1), np.clip(x * k, 0, ink.shape[1] - 1)]
        i = map_coordinates(ink, at, order=1)
        halo = map_coordinates(gaussian_filter(ink, 5), at, order=1)
        thin = 0.45 + 0.75 * sm(0.3, 0.7, fbm(Q, 170, 3, 855))
        t.mix("#4b3216", 0.30 * halo * sm(0.4, 0.7, cloud))                                          # gall eating into the rag
        t.mix("#1e140b", np.clip(0.95 * i * thin, 0, 1))
        t.h -= 0.00001 * i
    # what it lay in: wax drops, grease that made it glassy, a ring of the pot, wine, a burnt corner, brown fingers
    def spot(cx, cz, r, seed, wob=0.35):
        d = np.hypot(x - cx, z - cz)
        w_ = np.arctan2(z - cz, x - cx)
        return d - r * (1 + wob * (value(f32(np.cos(w_) * 1.6, np.sin(w_) * 1.6, 0 * x), 1.0, seed) - 0.5) + 0.12 * (fbm(Q, 260, 3, seed + 1) - 0.5))
    for cx, cz, r, c, much, seed in ((0.086, 0.118, 0.026, "#4e3a1d", 0.34, 860), (0.030, 0.052, 0.017, "#5b4626", 0.26, 862), (0.108, 0.024, 0.014, "#3f3020", 0.42, 864), (0.060, 0.156, 0.010, "#33291a", 0.45, 866)):
        d = spot(cx, cz, r, seed)
        t.mix(c, much * sm(0.0012, -0.0012, d))
        t.mix("#2a1c0e", 0.55 * much * np.exp(-((d + 0.0005) / 0.0009) ** 2) * 1.5)
        t.rough[:] = lerp(t.rough, 0.72, 0.6 * sm(0.001, -0.001, d))
    pot = abs(np.hypot(x - 0.092, z - 0.142) - 0.0265 + 0.0009 * (fbm(Q, 140, 2, 870) - 0.5))
    t.mix("#2b1e10", 0.55 * sm(0.0013, 0.0003, pot) * sm(0.38, 0.55, fbm(Q, 60, 3, 871)))
    for cx, cz, r, seed in ((0.024, 0.098, 0.0042, 872), (0.031, 0.104, 0.0022, 874), (0.112, 0.082, 0.0034, 876)):       # tallow
        d = spot(cx, cz, r, seed, 0.25)
        on = sm(0.0004, -0.0004, d)
        t.mix("#9c9172", 0.70 * on)
        t.h += 0.0005 * np.clip(-d / 0.003, 0, 1) ** 0.5
        t.rough[:] = lerp(t.rough, 0.45, on)
    s = x + 0.80 * z                                                      # the bite of shapes.recipe_leaf, as far as the fire got
    way = np.arctan2(np.maximum(z, 0), np.maximum(x, 1e-6))
    burnt = (s - (0.0225 + 0.0050 * np.sin(5.1 * way + 0.6) + 0.0026 * np.sin(13 * way + 1.0) + 0.0012 * np.sin(29 * way))) * 0.78 - 0.0016 + 0.0030 * (fbm(Q, 230, 3, 878) - 0.5)
    t.mix("#3b2510", 0.75 * sm(0.0085, 0.0005, burnt))
    t.mix("#0d0906", 0.94 * sm(0.0030, 0.0004, burnt))
    t.mul(0.70 + 0.30 * sm(0.1, 0.8, t.ao))


def back(t, w: float, h: float) -> None:
    page(t, w, h, True)
