"""What the lantern's pieces look like up close: black scaled iron rusted where it stays wet and rubbed bright on its edges, horn, ash wood."""
import numpy as np

from colour import cells, fbm, lerp, rgb, sm, value


def iron(t) -> None:
    Q, x, y, z, N, ao, e = t.Q, t.P[:, 0], t.P[:, 1], t.P[:, 2], t.N, t.ao, t.edge
    big, mid, fine = fbm(Q, 28, 3, 1), fbm(Q, 130, 3, 2), value(Q, 1500, 3)
    t.col[:] = lerp(rgb("#1e1b1a"), rgb("#403a35"), sm(0.25, 0.75, big)[:, None]) * (0.62 + 0.76 * mid)[:, None]
    t.metal[:] = 0.62
    t.rough[:] = 0.56 + 0.22 * mid + 0.06 * fine
    # the hammer: shallow dimples, close together
    d1, d2 = cells(Q, np.full(3, 165.0), 4)
    t.h += 0.00042 * sm(0.0, 0.75, d1) + 0.00022 * (mid - 0.5) + 0.000035 * (fine - 0.5)
    # rust: in the corners, below the cap's edge, on the pan that stands in wet grass
    wet = np.clip(sm(-0.225, -0.262, y) * 0.55 + sm(0.75, 0.30, ao) * 0.55 + 0.30, 0, 1)
    rust = sm(0.60, 0.74, fbm(Q, 60, 4, 5) * 0.62 + 0.42 * wet + 0.10 * (value(Q, 600, 6) - 0.5))
    t.mix("#3d2617", 0.80 * rust)
    t.mix("#5a3a22", 0.45 * rust * sm(0.55, 0.75, value(Q, 420, 7)))
    t.metal *= 1 - 0.85 * rust
    t.rough[:] = lerp(t.rough, 0.93, rust)
    pit = rust * sm(0.45, 0.15, cells(Q, np.full(3, 700.0), 8)[0])
    t.h += 0.00012 * rust * (value(Q, 900, 9) - 0.2) - 0.00016 * pit
    # edges rubbed bright by coat and saddle
    bare = sm(0.16, 0.42, e + 0.34 * (fbm(Q, 220, 3, 10) - 0.5)) * (1 - 0.55 * rust)
    t.mix("#6a635b", 0.62 * bare)
    t.metal[:] = lerp(t.metal, 0.92, bare)
    t.rough[:] = lerp(t.rough, 0.42, 0.8 * bare)
    # soot over the cuts of the cap and under the hat, tallow run over the pan and the lower hoop
    soot = sm(0.018, 0.050, y + 0.016 * (big - 0.5)) * 0.75 * sm(0.066, 0.058, y)
    t.mix("#0b0a09", 0.8 * soot)
    t.rough[:] = lerp(t.rough, 0.95, soot)
    t.metal *= 1 - 0.7 * soot
    q = Q + 0.006 * np.stack([fbm(Q, 55, 2, 12 + k) - 0.5 for k in range(3)], 1).astype(np.float32)
    d1, _ = cells(q, np.array([62.0, 30.0, 62.0]), 13)
    wax = sm(0.27, 0.20, d1 + 0.12 * (fbm(Q, 120, 2, 16) - 0.5)) * sm(0.50, 0.58, value(Q, 24, 14)) * sm(-0.236, -0.246, y) * sm(-0.2, 0.3, N[:, 1] + 0.4)
    t.mix("#8d8367", 0.85 * wax)
    t.h += 0.0007 * wax
    t.metal *= 1 - wax
    t.rough[:] = lerp(t.rough, 0.48, wax)
    t.mul(0.60 + 0.40 * sm(0.1, 0.8, ao))


def pan(t) -> None:
    iron(t)
    mud = sm(0.42, 0.62, fbm(t.Q, 48, 4, 51))
    t.mix("#2a2119", 0.7 * mud)
    t.metal *= 1 - 0.8 * mud
    t.rough[:] = lerp(t.rough, 0.95, mud)


def sooty(t) -> None:
    iron(t)
    t.mix("#070606", np.full(t.n, 0.85, np.float32))
    t.metal *= 0.2
    t.rough[:] = 0.95


def ash(t) -> None:
    Q, x, ao = t.Q, t.P[:, 0], t.ao
    r = np.hypot(t.P[:, 1] - 0.186, t.P[:, 2])
    S = np.stack([x * 0.10, t.P[:, 1], t.P[:, 2]], 1).astype(np.float32)          # the grain runs along the bar
    grain = fbm(S, 420, 3, 21)
    ring = fbm(S, 120, 2, 22)
    t.col[:] = lerp(rgb("#4b3926"), rgb("#7a6243"), (0.55 * grain + 0.45 * ring)[:, None])
    t.mul(1 - 0.35 * sm(0.62, 0.74, fbm(S, 900, 2, 23)))
    hand = sm(0.066, 0.040, abs(x) + 0.012 * (fbm(Q, 60, 3, 24) - 0.5))
    t.mix("#2c2017", (0.30 + 0.34 * fbm(Q, 90, 3, 25)) * hand)                     # sweat and lamp black
    t.rough[:] = 0.74 - 0.24 * hand + 0.10 * (grain - 0.5)
    t.h += 0.00016 * (grain - 0.5) * (1 - 0.5 * hand)
    crack = sm(0.022, 0.0, abs(value(S, [6, 60, 60], 26) - 0.5)) * sm(0.03, 0.06, abs(x))
    t.h -= 0.0006 * crack
    t.mul(1 - 0.6 * crack)
    t.mul(1 - 0.5 * sm(0.0172, 0.0164, r) * (abs(x) > 0.06))
    t.mul(0.65 + 0.35 * sm(0.1, 0.8, ao))


def horn(t) -> None:
    """`clear`: how much light a place lets through, its dirt, and 1 where there is no horn at all."""
    Q, y, ao = t.Q, t.P[:, 1], t.ao
    a = np.arctan2(t.P[:, 0], t.P[:, 2])
    S = np.stack([a * 0.066, y * 0.16, 0 * a + np.floor(a / (np.pi / 2) + 0.5) * 0.7], 1).astype(np.float32)      # fibres run up the sheet
    cloud, fibre = fbm(Q, 26, 3, 31), fbm(S, 260, 3, 32)
    dark = sm(0.56, 0.78, fbm(S * np.array([1, 2.2, 1], np.float32), 46, 3, 33))                                     # the brown clouds in the horn
    clear = 0.92 - 0.34 * cloud - 0.22 * (fibre - 0.5) - 0.52 * dark
    t.col[:] = lerp(rgb("#6b5534"), rgb("#8f7a52"), cloud[:, None])
    t.mix("#33220f", 0.7 * dark)
    soot = np.clip(sm(-0.070, -0.012, y + 0.030 * (fbm(Q, 40, 3, 34) - 0.5)) * 0.85 + 0.75 * sm(0.80, 0.35, ao), 0, 0.92)
    grease = sm(0.55, 0.75, fbm(Q, 70, 4, 35)) * 0.30
    t.mix("#120d08", np.clip(soot + grease, 0, 0.9))
    clear *= 1 - soot
    clear *= 1 - 0.55 * grease
    scr = sm(0.030, 0.0, abs(value(np.stack([Q[:, 1] * 0.25 + a * 0.02, a * 0.066, 0 * a], 1).astype(np.float32), 330, 36) - 0.5)) * sm(0.55, 0.75, value(Q, 50, 37))
    crack = sm(0.010, 0.0, abs(value(S * np.array([1, 3, 1], np.float32) + 0.004 * (value(Q, 120, 39)[:, None] - 0.5), 34, 38) - 0.5)) * sm(0.58, 0.68, value(Q, 30, 40))
    clear *= 1 - 0.6 * crack
    t.mul(1 - 0.5 * crack)
    t.h += 0.00010 * (fibre - 0.5) - 0.00010 * scr - 0.0004 * crack
    t.rough[:] = 0.46 + 0.30 * np.clip(soot + grease, 0, 1) + 0.15 * scr
    t.clear[:, 0] = np.clip(clear, 0.03, 1)
    t.clear[:, 1] = t.rough


def glow(t) -> None:
    t.col[:] = rgb("#0a0705")
    t.rough[:] = 0.95
    t.clear[:] = np.array([1.0, 0.95, 1.0])
