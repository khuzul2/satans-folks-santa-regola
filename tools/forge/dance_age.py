"""Three and more decades of weather for the Dance of Death (tools/forge/paint_dance.py): lime plaster, worn paint, cracks,
fallen patches, runs of rain, soot; then the normal and roughness maps and the broken outline of the plaster."""
import json
import os

import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage, spatial
import skia

from dance_brush import _loops

WARM = np.array([1.030, 1.000, 0.945])


def noise(rng, h, w, cell, octaves=4, gain=0.5, stretch=(1.0, 1.0)):
    """Smooth noise around 0, about -1 to 1; cell in pixels, stretch (rows, columns)."""
    out, amp, total = np.zeros((h, w)), 1.0, 0.0
    for o in range(octaves):
        ch, cw = max(cell * stretch[0] / 2 ** o, 1.0), max(cell * stretch[1] / 2 ** o, 1.0)
        gh, gw = int(h / ch) + 5, int(w / cw) + 5
        grid = rng.uniform(-1, 1, (gh, gw))
        y, x = np.arange(h) / ch + 1.0, np.arange(w) / cw + 1.0
        out += amp * ndimage.map_coordinates(grid, np.meshgrid(y, x, indexing="ij"), order=3, mode="nearest", prefilter=False)
        total += amp
        amp *= gain
    return out / total * 1.8


def smooth(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def outline(rng, width, height):
    """The broken edge of the plaster, metres from the lower left corner, counter-clockwise: four torn sides, cut with each other."""
    def side(length, bites):
        t, pts = -0.1, []
        while t < length + 0.1:
            depth = abs(rng.normal(0, 0.008)) + 0.004
            for c, r, d in bites:
                k = 1 - abs((t - c) / r) ** 2.4
                if k > 0:
                    depth = max(depth, d * k ** 0.6 * rng.uniform(0.72, 1.12))
            pts.append((t, depth))
            t += rng.uniform(0.020, 0.070)
        return pts
    bottom = side(width, [(0.02, 0.26, 0.11), (0.42, 0.15, 0.06), (3.02, 0.30, 0.13), (3.36, 0.12, 0.07), (6.62, 0.17, 0.05), (9.50, 0.34, 0.20), (9.0, 0.16, 0.07)])
    top = side(width, [(0.05, 0.34, 0.07), (1.35, 0.20, 0.05), (5.20, 0.26, 0.10), (5.55, 0.12, 0.05), (9.62, 0.30, 0.10)])
    left = side(height, [(0.02, 0.16, 0.10), (0.92, 0.10, 0.025), (2.10, 0.22, 0.07)])
    right = side(height, [(0.05, 0.30, 0.12), (1.45, 0.12, 0.03), (2.08, 0.20, 0.06)])
    far = 1.0
    parts = [
        [(t, d) for t, d in bottom] + [(width + far, height + far), (-far, height + far)],
        [(t, height - d) for t, d in top] + [(width + far, -far), (-far, -far)],
        [(d, t) for t, d in left] + [(width + far, height + far), (width + far, -far)],
        [(width - d, t) for t, d in right] + [(-far, height + far), (-far, -far)],
    ]
    path = None
    for part in parts:
        p = skia.Path()
        p.addPoly([skia.Point(float(x), float(y)) for x, y in part], True)
        path = p if path is None else skia.Op(path, p, skia.PathOp.kIntersect_PathOp)
    loop = max(_loops(path), key=len)
    area = np.sum(loop[:, 0] * np.roll(loop[:, 1], -1) - np.roll(loop[:, 0], -1) * loop[:, 1])
    loop = loop if area > 0 else loop[::-1]
    keep = [loop[0]]
    for p in loop[1:]:
        if np.linalg.norm(p - keep[-1]) > 0.008:
            keep.append(p)
    return [[round(float(x), 4), round(float(y), 4)] for x, y in keep]


def craquelure(rng, h, w, cell):
    """The fine net in the lime skin: the borders between scattered points."""
    n = int(h * w / cell ** 2)
    tree = spatial.cKDTree(np.stack([rng.uniform(0, h, n), rng.uniform(0, w, n)], 1))
    y, x = np.mgrid[0:h, 0:w].astype(float)
    y += 5 * noise(rng, h, w, 16, 2)
    x += 5 * noise(rng, h, w, 16, 2)
    d, _ = tree.query(np.stack([y.ravel(), x.ravel()], 1), k=2)
    return smooth(1.5, 0.3, (d[:, 1] - d[:, 0]).reshape(h, w))


def crack_mask(rng, h, w, count):
    img = Image.new("L", (w, h), 0)
    d = ImageDraw.Draw(img)

    def run(x, y, a, length, width):
        while length > 0 and -20 < x < w + 20 and -20 < y < h + 20:
            step = rng.uniform(7, 20)
            a += rng.normal(0, 0.32)
            nx, ny = x + np.cos(a) * step, y + np.sin(a) * step
            d.line([(x, y), (nx, ny)], fill=int(np.clip(110 + 45 * width, 0, 255)), width=max(1, int(round(width))))
            if rng.random() < 0.05 and length > 90:
                run(nx, ny, a + rng.choice([-1, 1]) * rng.uniform(0.5, 1.2), length * rng.uniform(0.25, 0.5), width * 0.6)
            x, y, length = nx, ny, length - step
            width = max(width * 0.988, 0.8)
    for _ in range(count):
        side = rng.integers(0, 4)
        if side == 0:
            run(rng.uniform(0, w), 0, rng.uniform(1.1, 2.0), rng.uniform(250, 800), rng.uniform(1.6, 3.0))
        elif side == 1:
            run(rng.uniform(0, w), h, -rng.uniform(1.0, 2.1), rng.uniform(200, 600), rng.uniform(1.6, 3.2))
        else:
            run(rng.uniform(0, w), rng.uniform(0, h), rng.uniform(-0.5, 0.5), rng.uniform(200, 700), rng.uniform(1.0, 2.0))
    return np.asarray(img, float) / 255.0


# fallen patches: u, v (metres), size across and up; none lies on a face, a breast or the book
FALLEN = [(0.10, 1.88, 0.26, 0.13), (3.46, 0.30, 0.26, 0.17), (3.72, 0.40, 0.12, 0.09), (4.72, 1.93, 0.30, 0.16), (4.50, 1.80, 0.12, 0.07), (5.30, 0.13, 0.17, 0.13), (6.62, 0.50, 0.09, 0.15), (6.70, 0.34, 0.14, 0.08),
          (7.70, 0.20, 0.26, 0.15), (7.92, 0.34, 0.12, 0.08), (8.70, 1.90, 0.24, 0.12), (1.04, 0.30, 0.20, 0.11), (2.36, 1.93, 0.15, 0.10), (9.50, 0.30, 0.20, 0.22), (4.06, 0.60, 0.045, 0.08), (0.05, 0.95, 0.09, 0.20)]


def finish(ground, figs, marks, out, size, width, height, seed, preview=None):
    w, h = size
    px = w / width
    rng = np.random.default_rng(seed)
    a = figs[..., 3:4] / 255.0
    big = ground[..., :3] * (1 - a) + figs[..., :3] * a      # skia hands the colours out without the alpha in them
    k = big.shape[0] // h
    img = big.reshape(h, k, w, k, 3).mean(axis=(1, 3))
    alpha = a.reshape(h, k, w, k).mean(axis=(1, 3))
    # the wall is not flat and the lime drew the brush: every line trembles a little
    at = np.mgrid[0:h, 0:w].astype(float)
    at += np.stack([noise(rng, h, w, 17, 2), noise(rng, h, w, 17, 2)]) * 1.25
    img = np.stack([ndimage.map_coordinates(img[..., c], at, order=1, mode="nearest") for c in range(3)], -1)
    alpha = ndimage.map_coordinates(alpha, at, order=1, mode="nearest")
    vv, uu = np.meshgrid((h - 0.5 - np.arange(h)) / px, (np.arange(w) + 0.5) / px, indexing="ij")

    # ---- the plaster itself
    cloud = noise(rng, h, w, 420, 5)
    fine = noise(rng, h, w, 9, 3)
    trowel = noise(rng, h, w, 60, 3, stretch=(0.5, 3.0))
    plaster = 186 + 11 * cloud + 4 * fine + 6 * trowel
    # ---- the paint: washes that dried unevenly, thinner where the brush ran out
    brush = noise(rng, h, w, 34, 3, stretch=(3.2, 0.5))
    value = img.mean(axis=2)
    dark = smooth(200, 60, value)
    value = value * (1 + 0.10 * brush * dark + 0.10 * cloud * dark + 0.035 * fine)
    value = 24 + value * (218 - 24) / 236.0                  # soot is never black, lime never pure white
    # round dark clothes the painter left a rim of paler ground, or they would sink into it
    solid = ndimage.gaussian_filter(alpha, 9) + 1e-3
    near = ndimage.gaussian_filter(alpha * img.mean(axis=2), 9) / solid
    away = ndimage.distance_transform_edt(alpha < 0.5)
    rim = smooth(11, 4, away + 2.0 * fine) * (1 - alpha) * smooth(92, 60, near) * smooth(150, 110, img.mean(axis=2)) * smooth(0.45, 0.60, vv)
    value += (142 - value) * 0.80 * rim
    # ---- how much of it is left
    low = smooth(0.72, 0.12, vv)                             # splashed and washed out near the ground
    worn = noise(rng, h, w, 150, 5, 0.6)
    keep = 0.975 - 0.05 * smooth(-0.1, 0.9, worn) - 0.44 * low * smooth(-0.65, 0.65, worn + 0.15)
    specks = noise(rng, h, w, 5, 2)
    keep -= 0.55 * smooth(0.80, 1.12, specks + 0.30 * worn + 0.32 * low)
    # runs of rain, from the top and from the hat of every ledge
    columns = noise(rng, 1, w, 26, 3)[0]
    start = ndimage.gaussian_filter1d(rng.uniform(0.0, 1.0, w), 30)
    start = (start - start.min()) / (np.ptp(start) + 1e-9)
    runs = smooth(0.62, 1.15, columns)[None, :] * smooth(0.0, 0.5, (height - vv) - start[None, :] * 0.7)
    runs *= 0.7 + 0.3 * noise(rng, h, w, 90, 2, stretch=(4.0, 0.3))
    runs = np.clip(runs, 0, 1)
    keep -= 0.30 * runs
    keep -= 0.20 * smooth(0.25, 1.0, noise(rng, h, w, 11, 3)) * smooth(110, 45, value)      # the soot has flaked in grains
    keep = np.clip(keep, 0.10, 0.985)
    v = plaster * (1 - keep) + value * keep
    dirty = noise(rng, 1, w, 40, 3)[0]
    grime = smooth(0.55, 1.2, dirty)[None, :] * smooth(0.0, 0.25, height - vv) * smooth(1.7, 0.5, height - vv)
    v *= 1 - 0.26 * grime
    # soot under the eaves, green-black damp low down (kept grey)
    v *= 1 - 0.24 * smooth(1.86, 2.10, vv + 0.05 * cloud) - 0.16 * smooth(0.22, 0.0, vv + 0.05 * cloud)
    v *= 1 + 0.05 * cloud
    # salt blooming out of the wall
    bloom = smooth(0.55, 1.1, noise(rng, h, w, 210, 4) + 0.35 * low)
    v += (196 - v) * 0.24 * bloom

    # ---- cracks and fallen patches
    guard = np.ones((h, w))      # 0 on faces and breasts: the wall has spared them
    for m in marks:
        for (y, r) in ((m["v_m"], 0.13), (0.41 + m["height_m"] * 0.90, 0.17)):
            guard = np.minimum(guard, smooth(r * 0.7, r * 1.3, np.hypot(uu - m["u_m"], vv - y)))
    cracks = np.maximum(crack_mask(rng, h, w, 26), 0)
    net = craquelure(rng, h, w, 46) * smooth(-0.05, 0.55, noise(rng, h, w, 260, 4)) * 0.42
    crack = np.clip(np.maximum(cracks * (0.25 + 0.75 * guard), net * (0.5 + 0.5 * guard)), 0, 1)
    lip = ndimage.gaussian_filter(crack, 1.6)
    v = v * (1 - 0.72 * crack) + 6 * (lip - crack).clip(0, 1)
    field = np.full((h, w), -9.0)
    jag = 0.85 * noise(rng, h, w, 60, 6, 0.66)
    for u, y, rx, ry in FALLEN:
        field = np.maximum(field, 1.0 - np.hypot((uu - u) / rx, (vv - y) / ry) + jag)
    small = noise(rng, h, w, 40, 4, 0.55) + 0.30 * low + 0.18 * smooth(1.7, 2.0, vv)
    field = np.maximum(field, (small - 1.18) * 2.0)
    field = np.where(guard < 0.5, np.minimum(field, -1), field)
    gone = smooth(0.0, 0.05, field)
    rim = smooth(-0.085, 0.0, field) * (1 - gone)
    coarse = 112 + 15 * noise(rng, h, w, 22, 4, 0.7) + 9 * noise(rng, h, w, 3, 2) + 10 * cloud
    shadow = ndimage.shift(gone, (-5, 4), order=1, mode="nearest")      # lit from above: the upper rim throws a shadow into the hole
    coarse *= 1 - 0.38 * np.clip(gone - shadow, 0, 1)
    v = v * (1 - 0.62 * rim) + (190 + 5 * fine) * 0.62 * rim
    v = v * (1 - gone) + coarse * gone

    # ---- the outline: the paint is chipped along it
    edge = outline(np.random.default_rng(seed + 9), width, height)
    big_mask = Image.new("L", (w, h), 0)
    ImageDraw.Draw(big_mask).polygon([(x * px, h - y * px) for x, y in edge], fill=255)
    inside = np.asarray(big_mask) > 0
    dist = ndimage.distance_transform_edt(inside)
    chip = smooth(16, 5, dist + 7 * noise(rng, h, w, 26, 3))
    v = v * (1 - 0.75 * chip) + (178 + 6 * fine + 8 * cloud) * 0.75 * chip

    v = np.clip(v, 12, 226)
    tint = 1 + (WARM - 1) * (0.55 + 0.45 * smooth(0, 1, cloud))[..., None]
    albedo = np.clip(v[..., None] * tint, 0, 255)
    Image.fromarray(albedo.round().astype(np.uint8)).save(os.path.join(out, "albedo.png"), optimize=True)

    # ---- height in metres, then the normals (y up in the picture, as Godot reads them)
    lum = ndimage.gaussian_filter(value, 0.8)
    hm = 0.0022 * noise(rng, h, w, 260, 3) + 0.0007 * trowel + 0.00018 * fine
    hm += 0.00012 * smooth(60, 160, lum) * keep
    hm -= 0.0022 * ndimage.gaussian_filter(crack, 0.7)
    hm -= 0.0075 * ndimage.gaussian_filter(gone, 1.1)
    hm += gone * (0.0024 * noise(rng, h, w, 20, 3, 0.6) + 0.0009 * noise(rng, h, w, 4, 2))
    gy, gx = np.gradient(ndimage.gaussian_filter(hm, 0.6), 1.0 / px)
    n = np.stack([-gx, gy, np.ones_like(gx)], -1)
    n /= np.linalg.norm(n, axis=-1, keepdims=True)
    Image.fromarray(((n * 0.5 + 0.5) * 255).round().astype(np.uint8)).save(os.path.join(out, "normal.png"), optimize=True)
    rough = 0.90 + 0.04 * cloud + 0.02 * fine - 0.05 * keep * dark
    rough = np.where(gone > 0.5, 0.97, rough)
    half = Image.fromarray((np.clip(rough, 0.6, 1.0) * 255).round().astype(np.uint8)).resize((w // 2, h // 2), Image.BOX)
    half.save(os.path.join(out, "roughness.png"), optimize=True)

    with open(os.path.join(out, "edge.json"), "w", encoding="utf-8", newline="\n") as fh:
        json.dump({"outline_m": edge}, fh)
        fh.write("\n")
    linear = (np.clip(v, 0, 255) / 255.0) ** 2.2
    bones = (alpha > 0.95) & (img.mean(axis=2) > 220) & (gone < 0.1)
    behind = (alpha < 0.02) & (vv > 0.56) & (vv < 1.85) & (gone < 0.1)
    report = {
        "size": [w, h], "metres": [width, height], "pixels_per_metre": round(px, 1),
        "albedo_mean": round(float(v.mean()), 1), "bones_mean": round(float(v[bones].mean()), 1), "field_mean": round(float(v[behind].mean()), 1),
        "contrast_bones_to_field_linear": round(float(linear[bones].mean() / linear[behind].mean()), 2),
        "fallen_share": round(float(gone[inside].mean()), 4), "outline_points": len(edge),
        "max_chroma": int((albedo.max(axis=2) - albedo.min(axis=2)).max()), "figures": len(marks),
    }
    with open(os.path.join(out, "report.json"), "w", encoding="utf-8", newline="\n") as fh:
        json.dump(report, fh, indent=1)
        fh.write("\n")
    print(json.dumps(report))
    if preview:
        flat = np.where(inside[..., None], albedo, 70.0)
        Image.fromarray(flat.round().astype(np.uint8)).save(os.path.join(preview, "aged.png"))
