#!/usr/bin/env python3
"""The ground's own pictures: the terrain's trodden mud, 8 m to the tile, and the height of the paving.

    python -I tools/forge/ground/mud.py <folder of the scans> [--out <folder>] [--size 4096]

The folder holds four Poly Haven scans (CC0) at 2K, as <id>_<Map>_2k.jpg with the maps Diffuse, nor_gl, Displacement, AO and Rough, of
brown_mud_03, brown_mud_02, brown_mud_rocks_01 and forest_ground_04; they are not part of the repository.
Writes <out>/tex_ground_mud/{albedo,normal,relief}.webp (relief: r occlusion, g height, b roughness) and <out>/tex_cobble/height.png;
<out> is assets/forged/textures unless said otherwise. shaders/master_world.gdshader draws both with parallax.

Irregular patches of the four scans, each turned and shifted and blended by height, make one tile that shows no repeat. Its brightness, colour
and contrast are matched to tex_mud, the painted mud the game was lit with. numpy, Pillow and scipy; deterministic.
"""
from __future__ import annotations

import argparse
import sys
from pathlib import Path

import numpy as np
from PIL import Image
from scipy import ndimage as nd

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from stored import stored  # noqa: E402

TEXTURES = Path(__file__).resolve().parents[3] / "assets/forged/textures"
TILE_M = 8.0
# scan and how many metres of ground its picture covers
SCANS = (("brown_mud_03", 1.45), ("brown_mud_02", 1.45), ("brown_mud_rocks_01", 1.35), ("forest_ground_04", 2.6))
SHARES = (0.60, 0.86, 0.94)          # up to these shares of the patches the first, second and third scan; the rest the fourth
PATCHES = (10, 12)                   # across and down; rows are offset by half a patch, so an even count closes the torus
TURN_PX = 4096                       # range of the random shift of a scan inside its patch
LUMA = np.array([.2126, .7152, .0722], np.float32)
COBBLE_PERIODS = 3.0                 # the paving's height keeps what repeats more often than this across the tile: its normal map drifts


def load(folder: Path, scan: str, what: str, size: int, mode: str) -> np.ndarray:
    image = Image.open(folder / f"{scan}_{what}_2k.jpg").convert(mode).resize((size, size), Image.LANCZOS)
    return np.asarray(image, dtype=np.float32) / 255


def broad(a: np.ndarray, sigma: float, size: int) -> np.ndarray:
    """What of a square picture varies slowly, found on a copy 256 across (sigma in that copy's pixels)."""
    k = max(size // 256, 1)
    q = a[:k * 256, :k * 256].reshape(256, k, 256, k, *a.shape[2:]).mean((1, 3))
    q = nd.gaussian_filter(q, (sigma, sigma, 0)[:q.ndim], mode="wrap")
    channels = [q] if q.ndim == 2 else [q[..., c] for c in range(q.shape[2])]
    big = [np.asarray(Image.fromarray(c).resize((size, size), Image.BICUBIC)) for c in channels]
    return big[0] if q.ndim == 2 else np.stack(big, -1)


def even_colour(d: np.ndarray, size: int, px: float) -> np.ndarray:
    """Takes broad patches of light and colour out (0.3 m and up), so no patch of the tile reads as a stain; the grain stays.

    All four scans get one brown.
    """
    brown = np.array([1.30, .96, .66], np.float32)
    brown /= brown @ np.array([.2126, .7152, .0722])
    d = d / np.maximum(broad(d, 0.16 * 256 / (size / px), size), 1e-3)
    l = (d @ LUMA)[..., None]
    c = d / np.maximum(l, 1e-3)
    return (np.clip(l, 0, 4) * (c * .45 + .55) * brown * 0.09).astype(np.float32)


def prepare(folder: Path, scan: str, wide: float, px: float) -> tuple:
    """One scan at the tile's pixel size: colour, normal, height in metres, occlusion and roughness, flattened; and its width."""
    size = int(round(wide * px))
    colour = load(folder, scan, "Diffuse", size, "RGB") ** 2.2
    nor = load(folder, scan, "nor_gl", size, "RGB") * 2 - 1
    h = load(folder, scan, "Displacement", size, "L")
    ao = load(folder, scan, "AO", size, "L")
    rough = load(folder, scan, "Rough", size, "L")
    nor[..., :2] -= nor[..., :2].mean((0, 1))
    # The displacement's unit is unknown: fit it to the slopes of the normal map, which is in the scan's real size.
    g = nd.gaussian_filter(h, 2, mode="wrap")
    gx = (np.roll(g, -1, 1) - np.roll(g, 1, 1)) / 2 * px
    gy = (np.roll(g, -1, 0) - np.roll(g, 1, 0)) / 2 * px
    sx = nd.gaussian_filter(-nor[..., 0] / np.maximum(nor[..., 2], .2), 2, mode="wrap")
    sy = nd.gaussian_filter(nor[..., 1] / np.maximum(nor[..., 2], .2), 2, mode="wrap")
    metres = float((gx * sx + gy * sy).sum() / (gx * gx + gy * gy).sum())
    fit = float((gx * sx + gy * sy).sum() / np.sqrt((gx * gx + gy * gy).sum() * (sx * sx + sy * sy).sum()))
    h = (h - np.median(h)) * metres
    # Level the ground under the clods and rein in the few tall things, so that patches of different scans meet at one height.
    h = h - broad(h, .22 * 256 / wide, size)
    lim = np.percentile(np.abs(h), 97)
    h = lim * 1.3 * np.tanh(h / (lim * 1.3))
    colour = even_colour(colour, size, px)
    print(scan, size, "amp %.3f m corr %.2f, height p2 %.3f p98 %.3f" % (metres, fit, *np.percentile(h, (2, 98))))
    return colour.reshape(-1, 3), nor.reshape(-1, 3), h.ravel(), ao.ravel(), rough.ravel(), size


def fbm(n: int, cells: int, octaves: int, seed: int) -> np.ndarray:
    """Smooth noise 0..1 that closes on itself, n across."""
    r = np.random.default_rng(seed)
    o = np.zeros((n, n), np.float32)
    a = 1.0
    total = 0.0
    for k in range(octaves):
        c = cells * 2 ** k
        g = r.random((c, c)).astype(np.float32)
        zoomed = nd.zoom(np.pad(g, 3, mode="wrap"), n / c, order=3, mode="nearest", grid_mode=True)
        o += a * zoomed[3 * n // c:3 * n // c + n, 3 * n // c:3 * n // c + n]
        total += a
        a *= .5
    return o / total


def bilinear(a: np.ndarray, iu: np.ndarray, iv: np.ndarray, fu: np.ndarray, fv: np.ndarray, size: int) -> np.ndarray:
    """A flattened square picture, repeating, read between its pixels."""
    a2 = a if a.ndim == 2 else a[:, None]
    i00 = (iv % size) * size + iu % size
    i10 = (iv % size) * size + (iu + 1) % size
    i01 = ((iv + 1) % size) * size + iu % size
    i11 = ((iv + 1) % size) * size + (iu + 1) % size
    return (a2[i00] * (1 - fu) + a2[i10] * fu) * (1 - fv) + (a2[i01] * (1 - fu) + a2[i11] * fu) * fv


def compose(folder: Path, n: int, kinds: tuple = SCANS, shares: tuple = SHARES, ragged: float = 0.34, even: bool = False) -> dict[str, np.ndarray]:
    """The tile before grading: d colour (linear), n normal, h height in metres, a occlusion, r roughness.

    `ragged` is how far (metres) the borders of the patches wander; `even` brings the occlusion of all scans to one level.
    """
    px = n / TILE_M
    rng = np.random.default_rng(66)
    scans = [prepare(folder, scan, wide, px) for scan, wide in kinds]
    if even:
        scans = [(*s[:3], .6 + .14 * (s[3] - s[3].mean()) / s[3].std(), *s[4:]) for s in scans]
    yy, xx = np.mgrid[0:n, 0:n].astype(np.float32)

    # patch centres: a jittered hex grid on the torus
    across, down = PATCHES
    cx, cy = [], []
    for r in range(down):
        for c in range(across):
            cx.append((c + .5 * (r % 2) + rng.uniform(-.18, .18)) * n / across)
            cy.append((r + rng.uniform(-.18, .18)) * n / down)
    cx = np.array(cx, np.float32)
    cy = np.array(cy, np.float32)
    count = len(cx)
    wx = (fbm(n, 24, 2, 5) - .5) * ragged * px      # ragged borders
    wy = (fbm(n, 24, 2, 6) - .5) * ragged * px
    # which scan: by slow noise, so that like patches lie together, in the shares asked for
    kind = fbm(n, 4, 2, 11)
    rank = np.argsort(np.argsort(kind[cy.astype(int) % n, cx.astype(int) % n] + rng.uniform(-.03, .03, count))) / count
    which = np.where(rank < shares[0], 0, np.where(rank < shares[1], 1, np.where(rank < shares[2], 2, 3)))
    turn = rng.uniform(0, 2 * np.pi, count)
    ox = rng.uniform(0, TURN_PX, count)
    oy = rng.uniform(0, TURN_PX, count)
    flip = rng.random(count) < .5

    out = {key: np.zeros((n, n, 3) if key in ("d", "n") else (n, n), np.float32) for key in "dnhar"}
    block = 512                                      # in blocks, for memory's sake
    for y0 in range(0, n, block):
        for x0 in range(0, n, block):
            s = np.s_[y0:y0 + block, x0:x0 + block]
            x = (xx[s] + wx[s]).ravel()
            y = (yy[s] + wy[s]).ravel()
            dx = (x[:, None] - cx[None] + n / 2) % n - n / 2
            dy = (y[:, None] - cy[None] + n / 2) % n - n / 2
            dist = np.hypot(dx, dy)
            near = np.argpartition(dist, 4, 1)[:, :4]
            dn = np.take_along_axis(dist, near, 1)
            w = np.clip(1 - (dn - dn.min(1, keepdims=True)) / (0.32 * px), 0, 1)
            here_x = xx[s].ravel()
            here_y = yy[s].ravel()
            colour = np.zeros((4, here_x.size, 3), np.float32)
            normal = colour.copy()
            height = np.zeros((4, here_x.size), np.float32)
            occlusion = height.copy()
            rough = height.copy()
            for j in range(4):
                q = near[:, j]
                for k in np.unique(q):
                    m = (q == k) & (w[:, j] > 0)
                    if not m.any():
                        continue
                    d_scan, n_scan, h_scan, a_scan, r_scan, size = scans[which[k]]
                    c, si = np.cos(turn[k]), np.sin(turn[k])
                    f = -1. if flip[k] else 1.
                    lx = (here_x[m] - cx[k] + n / 2) % n - n / 2
                    ly = (here_y[m] - cy[k] + n / 2) % n - n / 2
                    u = (c * lx + si * ly) * f + ox[k]
                    v = -si * lx + c * ly + oy[k]
                    iu = np.floor(u).astype(np.int64)
                    iv = np.floor(v).astype(np.int64)
                    at = (iu, iv, (u - iu)[:, None], (v - iv)[:, None], size)
                    colour[j, m] = bilinear(d_scan, *at)
                    nn = bilinear(n_scan, *at)
                    nx = nn[:, 0] * f
                    ny = -nn[:, 1]                   # image space, y down
                    normal[j, m, 0] = c * nx - si * ny
                    normal[j, m, 1] = -(si * nx + c * ny)
                    normal[j, m, 2] = nn[:, 2]
                    height[j, m] = bilinear(h_scan, *at)[:, 0]
                    occlusion[j, m] = bilinear(a_scan, *at)[:, 0]
                    rough[j, m] = bilinear(r_scan, *at)[:, 0]
            # blend by height: within a border the higher of two patches wins, so clods stay whole instead of fading
            ww = w.T
            hh = height / 0.05 + ww * 3.0
            hh[ww <= 0] = -9
            b = np.clip(hh - (hh.max(0) - .7), 0, None) * (ww > 0)
            b /= b.sum(0)
            shape = xx[s].shape
            out["d"][s] = (colour * b[..., None]).sum(0).reshape(*shape, 3)
            out["n"][s] = (normal * b[..., None]).sum(0).reshape(*shape, 3)
            for key, a in (("h", height), ("a", occlusion), ("r", rough)):
                out[key][s] = (a * b).sum(0).reshape(shape)
    print("height", np.percentile(out["h"], (0.5, 5, 50, 95, 99.5)).round(3))
    return out


def srgb(c: np.ndarray) -> np.ndarray:
    return np.where(c <= .0031308, c * 12.92, 1.055 * np.clip(c, 1e-6, None) ** (1 / 2.4) - .055)


def linear(c: np.ndarray) -> np.ndarray:
    return np.where(c <= .04045, c / 12.92, ((c + .055) / 1.055) ** 2.4)


def bytes_of(a: np.ndarray) -> np.ndarray:
    return (a * 255 + .5).astype(np.uint8)


def half(a: np.ndarray) -> np.ndarray:
    return a.reshape(a.shape[0] // 2, 2, a.shape[0] // 2, 2).mean((1, 3))


def old_mud(name: str) -> np.ndarray:
    return np.asarray(Image.open(stored(TEXTURES / "tex_mud" / f"{name}.png")).convert("RGB"), np.float32) / 255


def export_mud(z: dict[str, np.ndarray], out: Path) -> None:
    """Writes the three pictures, matched to the statistics of tex_mud so that the ground's tuned look holds."""
    out.mkdir(parents=True, exist_ok=True)
    old = linear(old_mud("albedo"))
    old_luma = old @ LUMA
    old_colour = old.mean((0, 1))
    mean = old_luma.mean()
    # colour: tex_mud's mean brightness and hue; its contrast times 1.25, but never stretched past 1.6 times our own
    d = z["d"]
    l = d @ LUMA
    r = l / l.mean()
    stretch = min(1.25 * old_luma.std() / mean / r.std(), 1.6)
    r = np.clip(1 + (r - 1) * stretch, .25, 2.6)
    c = d / np.maximum(l, 1e-4)[..., None]
    cm = (c * r[..., None]).mean((0, 1))
    c = c * (old_colour / mean / cm) * .6 + (old_colour / mean) * .4
    d = c * r[..., None] * mean
    d *= mean / (d @ LUMA).mean()
    # the grain under 2 cm stands out more: the game's grade is dark and flat
    lg = np.log(np.maximum(d @ LUMA, 1e-4))
    fine = lg - nd.gaussian_filter(lg, 6, mode="wrap")
    d *= np.exp(np.clip(fine * .5, -.6, .6))[..., None]
    d *= mean / (d @ LUMA).mean()
    Image.fromarray(bytes_of(np.clip(srgb(d), 0, 1))).save(out / "albedo.webp", quality=88, method=4)
    export_relief(z, out, 1.45, "mud")


def export_relief(z: dict[str, np.ndarray], out: Path, lean: float, what: str, quality: tuple[int, int] = (90, 92)) -> None:
    """Writes normal and relief of a tile, each at its WebP quality; `lean` strengthens the slopes of the normal."""
    h = z["h"]
    lo, hi = np.percentile(h, (.3, 99.7))
    level = np.clip((h - lo) / (hi - lo), 0, 1)
    print(what, "height range %.3f m" % (hi - lo), "mean", level.mean().round(3))
    n = z["n"]
    n = n / np.linalg.norm(n, axis=2, keepdims=True)
    n[..., :2] *= lean
    n /= np.linalg.norm(n, axis=2, keepdims=True)
    Image.fromarray(bytes_of(np.clip(n * .5 + .5, 0, 1))).save(out / "normal.webp", quality=quality[0], method=4)

    # relief, at half the size. Occlusion: the scans' own, plus the hollows of the composed ground (its height under a broad average).
    q = half(half(half(h)))
    b = nd.gaussian_filter(q, .05 * q.shape[0] / 8, mode="wrap")
    b = np.asarray(Image.fromarray(b).resize((h.shape[0] // 2, h.shape[0] // 2), Image.BICUBIC))
    cavity = half(h) - b
    cavity /= cavity.std()
    a = half(z["a"])
    a = (a - a.mean()) / a.std() + .8 * np.tanh(cavity)
    a = (a - a.mean()) / a.std()
    ao = np.clip(.59 + .14 * a, .22, .97)
    rough = half(z["r"])
    rough = (rough - rough.mean()) / rough.std()
    rough = np.clip(.53 + .07 * rough - .03 * np.tanh(-cavity), .3, .85)
    Image.fromarray(bytes_of(np.stack([ao, half(level), rough], -1))).save(out / "relief.webp", lossless=False, quality=quality[1], method=4)


def cobble_height(normal: Path) -> np.ndarray:
    """The paving has no height picture: it is integrated from its normal map (least squares, in the frequencies, so it still tiles)."""
    n = np.asarray(Image.open(normal).convert("RGB"), np.float64) / 255 * 2 - 1
    z = np.maximum(n[..., 2], .2)
    u, v = np.meshgrid(*[2 * np.pi * np.fft.fftfreq(n.shape[0])] * 2)
    den = u * u + v * v
    den[0, 0] = np.inf
    spectrum = -1j * (u * np.fft.fft2(-n[..., 0] / z) + v * np.fft.fft2(n[..., 1] / z)) / den
    periods = np.hypot(u, v) * n.shape[0] / (2 * np.pi)
    h = np.real(np.fft.ifft2(spectrum * (1 - np.exp(-(periods / COBBLE_PERIODS) ** 2))))
    lo, hi = np.percentile(h, (1, 99))
    return bytes_of(np.clip((h - lo) / (hi - lo), 0, 1))


def main() -> None:
    args = argparse.ArgumentParser(description="The terrain's mud and the paving's height.")
    args.add_argument("scans", type=Path, help="folder of the Poly Haven scans")
    args.add_argument("--out", type=Path, default=TEXTURES, help="folder of the texture sets")
    args.add_argument("--size", type=int, default=4096, help="pixels across the mud's colour and normal, 2048 or more")
    a = args.parse_args()
    (a.out / "tex_cobble").mkdir(parents=True, exist_ok=True)
    Image.fromarray(cobble_height(stored(TEXTURES / "tex_cobble/normal.png"))).save(a.out / "tex_cobble/height.png")
    export_mud(compose(a.scans, a.size), a.out / "tex_ground_mud")


if __name__ == "__main__":
    main()
