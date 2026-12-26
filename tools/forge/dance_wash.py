"""How the paint lies on the lime of the Dance of Death (tools/forge/paint_dance.py): the direction of the brush at every place,
the drawing laid down again in thousands of single strokes along it, and the streaks its hairs leave in a thin wash."""
import numpy as np
from scipy import ndimage
import skia


def noise(rng, h, w, cell, octaves=4, gain=0.5, stretch=(1.0, 1.0)):
    """Smooth noise around 0, about -1 to 1; cell in pixels, stretch (rows, columns)."""
    out, amp, total = np.zeros((h, w), np.float32), 1.0, 0.0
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


def flow(rng, picture, drawn):
    """The way the brush went (radians, picture coordinates, y down): along the forms, and freely where nothing is `drawn` (0 to 1)."""
    h, w = picture.shape
    p = ndimage.gaussian_filter(picture, 1.4)
    gy, gx = np.gradient(p)
    free = 1.35 + 1.5 * noise(rng, h, w, 95, 2)
    k = 0.9 + 400.0 * (1 - drawn) ** 2      # weight of the free way against the forms
    a = ndimage.gaussian_filter((gx * gx - gy * gy) * drawn, 5) - k * np.cos(2 * free)      # doubled angle of the gradient; the brush goes across it
    b = ndimage.gaussian_filter(2 * gx * gy * drawn, 5) - k * np.sin(2 * free)
    return (0.5 * np.arctan2(b, a) + np.pi / 2).astype(np.float32)


def hairs(rng, way, length=13):
    """Fine streaks along the way of the brush, around 0 with a spread of 1."""
    h, w = way.shape
    grain = rng.normal(0, 1, (h, w)).astype(np.float32)
    grain = ndimage.gaussian_filter(grain, 0.6)
    ux, uy = np.cos(way), np.sin(way)
    total = grain.copy()
    y0, x0 = np.mgrid[0:h, 0:w].astype(np.float32)
    for s in (1.0, -1.0):
        x, y, px, py = x0.copy(), y0.copy(), ux * s, uy * s
        for _ in range(length):
            x += px
            y += py
            i, j = np.clip(np.rint(y), 0, h - 1).astype(np.int32), np.clip(np.rint(x), 0, w - 1).astype(np.int32)
            total += grain[i, j]
            nx, ny = ux[i, j], uy[i, j]
            f = np.where(nx * px + ny * py < 0, -1.0, 1.0)
            px, py = nx * f, ny * f
    return (total - total.mean()) / total.std()


def dabs(rng, picture, way, drawn):
    """The picture painted over again in single strokes, broad ones first; the bare ground criss-cross."""
    h, w = picture.shape
    surface = skia.Surface(w, h)
    c = surface.getCanvas()
    base = np.repeat(np.clip(picture, 0, 255).astype(np.uint8)[..., None], 4, 2)
    base[..., 3] = 255
    c.drawImage(skia.Image.fromarray(base.copy(), colorType=skia.kRGBA_8888_ColorType), 0, 0)
    paint = skia.Paint(AntiAlias=True)
    paint.setStyle(skia.Paint.kStroke_Style)
    paint.setStrokeCap(skia.Paint.kRound_Cap)
    detail = ndimage.gaussian_filter(np.hypot(*np.gradient(ndimage.gaussian_filter(picture, 1.0))), 5)
    for count, broad, long_, alpha, spread, limit in ((26000, (6, 13), (22, 60), 150, 7.0, 2.2), (60000, (3.0, 6.0), (12, 30), 165, 6.0, 5.0), (150000, (1.5, 2.8), (6, 15), 175, 6.0, 1e9)):
        x, y = rng.uniform(0, w - 1, count), rng.uniform(0, h - 1, count)
        i, j = y.astype(int), x.astype(int)
        ok = detail[i, j] < limit
        x, y, i, j = x[ok], y[ok], i[ok], j[ok]
        a = way[i, j] + rng.normal(0, 1, len(x)) * (0.75 - 0.60 * drawn[i, j])
        l = rng.uniform(*long_, len(x)) * 0.5
        value = np.clip(ndimage.gaussian_filter(picture, broad[0] * 0.25)[i, j] + rng.normal(0, 1, len(x)) * spread * (1.0 if broad[0] > 5 else 0.4 + 0.6 * drawn[i, j]), 8, 245).astype(int)
        dx, dy, wide = np.cos(a) * l, np.sin(a) * l, rng.uniform(*broad, len(x))
        for x0, y0, x1, y1, v, q in zip((x - dx).tolist(), (y - dy).tolist(), (x + dx).tolist(), (y + dy).tolist(), value.tolist(), wide.tolist()):
            paint.setColor(skia.Color(v, v, v, alpha))
            paint.setStrokeWidth(q)
            c.drawLine(x0, y0, x1, y1, paint)
    return surface.makeImageSnapshot().toarray(colorType=skia.kRGBA_8888_ColorType)[..., 0].astype(np.float32)
