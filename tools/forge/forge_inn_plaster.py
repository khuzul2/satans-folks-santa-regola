"""PM1-R4-F: tex_inn_plaster, an aged lime-plaster wall texture for the inn interior. Procedural (numpy/PIL), deterministic, no source image.
The texture is 6 m x 6 m (1024 px): two storeys of 3 m, so what it paints depends on HEIGHT, which a tiling plaster cannot do:
  damp and green-grey salt rot in the lowest 60 cm, scuffs at bench height, yellowed and smoke-stained plaster that darkens
  towards the ceiling with drips, vertical water stains, cracks, and a few patches where the plaster has fallen and the wattle
  (hazel wands woven between laths, dark clay) shows through.
The inn is baked at a fixed place, so mat_inn_plaster (triplanar, world space, tile_metres 6) lines the texture up with its walls:
the ground-floor wall starts at world y = INN_GROUND_Y (terrain at poi_inn), the upper floor 3 m above. If the inn moves in y,
change INN_GROUND_Y here and rerun.
Usage: python tools/forge/forge_inn_plaster.py   -> assets/forged/textures/tex_inn_plaster/{albedo,normal,roughness,ao}.png"""
import json
import math
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "assets" / "forged" / "textures" / "tex_inn_plaster"
S = 2048   # PM1-R5-F: 2048 px over 6 m (341 px/m, was 171): the plaster holds up at arm's length
TILE_M = 6.0
STOREY_M = 3.0
INN_GROUND_Y = -7.824709415435791   # terrain height at poi_inn (x 18, z 92); the wall modules stand on it
PX_M = S / TILE_M                   # 341 px per metre
K = PX_M / 170.6667                 # scale of every pixel constant written for the old 1024 px tile
OUT_RG = 1024                       # roughness and AO are smooth: half resolution is enough
SH = int(STOREY_M * PX_M)           # rows of one storey


def vnoise(rng, cx, cy, octaves=4, shape=(SH, S)):
    """Periodic (horizontally) value noise 0..1, cx x cy cells at the first octave."""
    out = np.zeros(shape, np.float32)
    amp = tot = 1.0
    tot = 0.0
    a = 1.0
    for o in range(octaves):
        gx, gy = cx * 2 ** o, cy * 2 ** o
        g = rng.random((gy + 1, gx)).astype(np.float32)
        g = np.concatenate([g, g[:, :1]], 1)
        im = Image.fromarray((g * 255).astype(np.uint8)).resize((shape[1] + int(shape[1] / gx), shape[0]), Image.BICUBIC)
        out += np.asarray(im, np.float32)[:, :shape[1]] / 255.0 * a
        tot += a
        a *= 0.5
    return out / tot


def blur(a, r):
    r = r * K
    big = np.concatenate([a, a, a], 1)
    im = Image.fromarray(np.clip(big * 255, 0, 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(r))
    return np.asarray(im, np.float32)[:, a.shape[1]:2 * a.shape[1]] / 255.0


def draw_wrapped(img, fn):
    d = ImageDraw.Draw(img)
    for dx in (-S, 0, S):
        fn(d, dx)


def storey(seed):
    """One storey, 3 m tall: returns (albedo rgb 0..1, height 0..1, roughness, ao). Row 0 is the FLOOR, increasing rows go UP."""
    rng = np.random.default_rng(seed)
    H = SH
    yy = (np.arange(H, dtype=np.float32) / PX_M)[:, None] * np.ones((1, S), np.float32)   # metres above the floor
    n_big = vnoise(rng, 3, 2, 4)
    n_mid = vnoise(rng, 10, 6, 3)
    n_fine = vnoise(rng, 128, 80, 2)
    # base: old lime wash, yellowed and uneven (linear-ish sRGB 0..1)
    base = np.array([0.60, 0.55, 0.45], np.float32)
    plaster = base[None, None, :] * (0.78 + 0.5 * n_big[..., None]) * (0.92 + 0.16 * n_mid[..., None])
    n_grain = vnoise(rng, 440, 260, 2)
    plaster *= (0.9 + 0.2 * n_fine[..., None]) * (0.92 + 0.16 * n_grain[..., None])
    # trowel / brush marks: soft arcs of lighter and darker
    marks = blur(vnoise(rng, 5, 14, 2), 5)
    plaster *= (0.93 + 0.14 * marks)[..., None]
    height = 0.55 + 0.25 * n_mid + 0.1 * n_fine
    rough = 0.88 - 0.05 * n_mid
    ao = np.ones((H, S), np.float32)

    # smoke: the ceiling band is brown-black, ragged edge, drips
    drip = vnoise(rng, 40, 1, 2) ** 1.6
    smoke_edge = 2.45 - 0.45 * n_mid - 0.7 * drip + 0.3 * (n_big - 0.5)
    smoke = np.clip((yy - smoke_edge) / 0.35, 0, 1)
    plaster *= (1.0 - 0.55 * smoke)[..., None] * np.array([1.0, 0.96, 0.9], np.float32)[None, None, :]
    # general soot haze over the whole wall, more up high
    haze = np.clip(0.06 + 0.16 * (yy / 3.0) + 0.2 * (n_big - 0.5), 0, 0.6)
    plaster *= (1.0 - haze)[..., None]
    # vertical water stains
    st = vnoise(rng, 14, 1, 3)
    st = np.clip((st - 0.58) * 3.0, 0, 1) * np.clip((yy - 0.3) / 1.2, 0, 1) * np.clip((3.0 - yy) / 0.8, 0, 1)
    st = blur(st, 2.0)
    plaster *= (1.0 - 0.38 * st)[..., None] * np.array([1.0, 0.93, 0.82], np.float32)[None, None, :]
    # damp: low band, green-grey, salt rim
    d_edge = 0.30 + 0.4 * n_mid + 0.25 * (n_big - 0.5) + 0.2 * drip
    damp = np.clip((d_edge - yy) / 0.25, 0, 1)
    plaster = plaster * (1 - 0.5 * damp[..., None]) + np.array([0.18, 0.2, 0.15], np.float32) * (0.5 * damp[..., None])
    salt = np.clip(1.0 - np.abs(yy - d_edge) / 0.04, 0, 1) * (0.4 + 0.6 * n_fine)
    plaster = plaster * (1 - 0.25 * salt[..., None]) + np.array([0.62, 0.6, 0.52], np.float32) * (0.25 * salt[..., None])
    rough -= 0.1 * damp
    # scuffs at bench and elbow height (0.7 .. 1.1 m): grey-brown smears
    sc = np.clip(1.0 - np.abs(yy - 0.9) / 0.25, 0, 1) * np.clip((vnoise(rng, 18, 3, 3) - 0.5) * 3.0, 0, 1)
    plaster *= (1.0 - 0.3 * sc)[..., None]

    # cracks (PM1-R5-F): hairlines only. Sixteen per storey, 10-45 cm long, one texel wide (3 mm), a short fork now and then;
    # the old 1.2-2.5 m branching cracks read as black rivers at arm's length.
    crack = Image.new("L", (S, H), 0)
    crack_w = Image.new("L", (S, H), 0)   # the few slightly wider spots

    def f_cracks(d, dx):
        for k in range(16):
            x = float(rng.integers(0, S))
            y = float(rng.integers(int(0.3 * PX_M), int(2.7 * PX_M)))
            ang = rng.uniform(0, math.tau)
            n_steps = int(rng.integers(8, 24))
            pts = [(x, y)]
            for i in range(n_steps):
                ang += rng.uniform(-0.55, 0.55)
                x += math.cos(ang) * rng.uniform(0.007, 0.02) * PX_M
                y += math.sin(ang) * rng.uniform(0.007, 0.02) * PX_M
                pts.append((x, y))
                if rng.random() < 0.06:
                    bx, by, ba = x, y, ang + rng.choice([-1, 1]) * 0.9
                    bp = [(bx, by)]
                    for j in range(int(rng.integers(3, 7))):
                        ba += rng.uniform(-0.5, 0.5)
                        bx += math.cos(ba) * rng.uniform(0.006, 0.014) * PX_M
                        by += math.sin(ba) * rng.uniform(0.006, 0.014) * PX_M
                        bp.append((bx, by))
                    d.line([(px + dx, py) for px, py in bp], fill=255, width=1)
            d.line([(px + dx, py) for px, py in pts], fill=255, width=1)
            ImageDraw.Draw(crack_w).line([(px + dx, py) for px, py in pts[:3]], fill=255, width=2)

    draw_wrapped(crack, f_cracks)
    cr = np.maximum(np.asarray(crack, np.float32), np.asarray(crack_w, np.float32) * 0.6) / 255.0
    crb = blur(cr, 0.5)
    plaster *= (1.0 - 0.5 * np.clip(crb * 1.5, 0, 1))[..., None]
    height -= 0.18 * np.clip(crb * 2.0, 0, 1)
    ao -= 0.2 * np.clip(crb * 2.0, 0, 1)

    # fallen plaster: wattle and daub showing. Irregular blob mask, lath grid inside, a raised lip around.
    patch = Image.new("L", (S, H), 0)
    wattle = np.zeros((H, S, 3), np.float32)
    lath = Image.new("L", (S, H), 0)

    def f_patch(d, dx):
        pass

    n_patches = 4
    patches = []
    for k in range(n_patches):
        w = rng.uniform(0.12, 0.28) * PX_M
        h = rng.uniform(0.09, 0.2) * PX_M
        cx = float(rng.integers(0, S))
        cy = rng.uniform(0.7, 2.0) * PX_M
        patches.append((cx, cy, w, h))
    for cx, cy, w, h in patches:
        for dx in (-S, 0, S):
            pts = []
            for i in range(26):
                a = i / 26 * math.tau
                rr = 1.0 + 0.28 * math.sin(a * 3 + cx) + 0.18 * math.sin(a * 7 + cy) + rng.uniform(-0.08, 0.08)
                pts.append((cx + dx + math.cos(a) * w * 0.5 * rr, cy + math.sin(a) * h * 0.5 * rr))
            ImageDraw.Draw(patch).polygon(pts, fill=255)
    pm = np.asarray(patch, np.float32) / 255.0
    pm_soft = blur(pm, 1.4)
    # lath and wands inside: horizontal laths every ~11 cm, vertical wands every ~4 cm
    ly = np.arange(H)[:, None] * np.ones((1, S))
    lx = np.arange(S)[None, :] * np.ones((H, 1))
    lath_m = (np.mod(ly, 0.11 * PX_M) < 0.053 * PX_M).astype(np.float32)
    wand_m = (np.mod(lx + 0.03 * PX_M * np.sin(ly * 0.05 / K), 0.041 * PX_M) < 0.019 * PX_M).astype(np.float32)
    clay = np.array([0.20, 0.145, 0.095], np.float32)
    wood = np.array([0.30, 0.215, 0.13], np.float32)
    wat = clay[None, None, :] * (0.7 + 0.6 * n_fine[..., None])
    wat = np.where(wand_m[..., None] > 0.5, wood[None, None, :] * (0.75 + 0.5 * n_fine[..., None]), wat)
    wat = np.where(lath_m[..., None] > 0.5, wood[None, None, :] * 0.7 * (0.8 + 0.4 * n_mid[..., None]), wat)
    inner_dark = blur(pm, 5.0)   # shadow near the rim
    wat *= (0.55 + 0.45 * np.clip(inner_dark * 1.3, 0, 1))[..., None]
    plaster = plaster * (1 - pm_soft[..., None]) + wat * pm_soft[..., None]
    rim = np.clip(blur(pm, 3.0) - pm_soft, -1, 1)
    lip = np.clip(1.0 - np.abs(blur(pm, 2.0) - 0.5) / 0.5, 0, 1) * (1 - pm_soft)
    plaster *= (1.0 + 0.18 * lip)[..., None]
    height = height * (1 - pm_soft) + (0.15 + 0.2 * lath_m * (1 - wand_m * 0.0)) * pm_soft + 0.08 * lip
    rough = rough * (1 - pm_soft) + 0.95 * pm_soft
    ao -= 0.5 * pm_soft * (1.0 - np.clip(inner_dark * 1.2, 0, 1)) + 0.2 * pm_soft
    ao *= 1.0 - 0.35 * smoke

    plaster = np.clip(plaster, 0, 1)
    return plaster, np.clip(height, 0, 1), np.clip(rough, 0.3, 1), np.clip(ao, 0.2, 1)


def compose():
    """Fill the 6 m tile from two storeys at the phase of the baked inn."""
    v0 = (INN_GROUND_Y / TILE_M) % 1.0   # tile v (0..1) of the first floor level
    v1 = (v0 + STOREY_M / TILE_M) % 1.0
    st = [storey(101), storey(202)]
    alb = np.zeros((S, S, 3), np.float32)
    hgt = np.zeros((S, S), np.float32)
    rgh = np.zeros((S, S), np.float32)
    aoo = np.zeros((S, S), np.float32)
    rows = (np.arange(S) + 0.5) / S
    for r in range(S):
        v = rows[r]
        # which storey, and how many metres above its floor (the texture's v grows with world y, the image row with v)
        h1 = ((v - v0) % 1.0) * TILE_M
        h2 = ((v - v1) % 1.0) * TILE_M
        if h1 < STOREY_M:
            s, h = 0, h1
        elif h2 < STOREY_M:
            s, h = 1, h2
        else:
            s, h = 0, min(h1, STOREY_M - 1e-3)
        k = min(int(h * PX_M), SH - 1)
        a, hh, rg, ao = st[s]
        alb[r], hgt[r], rgh[r], aoo[r] = a[k], hh[k], rg[k], ao[k]
    return alb, hgt, rgh, aoo


def main():
    alb, hgt, rgh, ao = compose()
    # normal from the height field (tangent space, +Y up in the image = decreasing row; h grows with world y = image down)
    gx = np.gradient(blur(hgt, 0.6), axis=1) * 14.0 / K
    gy = np.gradient(hgt, axis=0) * 14.0 / K
    nx, ny = -gx, gy
    nz = np.sqrt(np.clip(1 - nx ** 2 - ny ** 2, 0.05, 1))
    nrm = np.stack([nx * 0.5 + 0.5, ny * 0.5 + 0.5, nz * 0.5 + 0.5], -1)
    OUT.mkdir(parents=True, exist_ok=True)
    Image.fromarray((np.clip(alb, 0, 1) * 255 + 0.5).astype(np.uint8)).save(OUT / "albedo.png")
    Image.fromarray((np.clip(nrm, 0, 1) * 255 + 0.5).astype(np.uint8)).save(OUT / "normal.png")
    Image.fromarray((rgh * 255 + 0.5).astype(np.uint8), "L").resize((OUT_RG, OUT_RG), Image.LANCZOS).save(OUT / "roughness.png")
    Image.fromarray((ao * 255 + 0.5).astype(np.uint8), "L").resize((OUT_RG, OUT_RG), Image.LANCZOS).save(OUT / "ao.png")
    luma = float((alb @ np.array([0.299, 0.587, 0.114])).mean())
    rep = {"size": S, "tile_m": TILE_M, "mean_luma": round(luma, 3), "ground_y": INN_GROUND_Y}
    (OUT / "report.json").write_text(json.dumps(rep, indent=1) + "\n")
    print("[inn plaster]", rep)


if __name__ == "__main__":
    main()
