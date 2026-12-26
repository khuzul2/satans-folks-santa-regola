"""Ground weights for the valley (architecture.md 8.2).

Writes content_src/world/out/splat.png, RGBA 8-bit, 1024 x 1024, pixel (px, py)
centred at x = -512 + px + 0.5, z = -512 + py + 0.5.
Channels: R mud, G forest floor, B rock, A cobble. The four weights sum to 255.
R "mud" is the wet track: roads, lanes and the POI yards only. Everything else that is not rock or cobble is
"forest floor", which the shader tints per place (meadow, scree, forest) from ground_ctl.png.

The game's maps are in assets/forged/world, and the two that are sources there were approved by eye (VIS-38):
  ground_ctl.png  the control map (RGBA, 1024 x 1024, same pixel layout, linear), never written here:
                    R  signed distance to the nearest road edge, (edge_m + 3) / 8 (0.375 = the edge, below = on the road)
                    G  half width of that road / 4 m (the shader puts the wheel ruts at a share of it)
                    B  meadow share 0..1 (alpine grass .. bare scree/dry earth)
                    A  forest share 0..1 (dark needle floor under the pines)
  splat.png       the ground weights the game draws with, an earlier bake of the land than out/splat.png, which only
                  tints the far chunk meshes (tools/world/build_terrain.gd). Never copy the one over the other.
                  This script makes one change to it: the arrival's yard is forest floor (arrival_yard, P3-86).
This script builds the day's two road maps from ground_ctl.png and writes them there when a pixel differs:
ground_road.png (the turf's) and road_mud.png (the mud's). A plain run gives exactly the committed maps.

Run:  python content_src/world/splat.py          (then python tools/gd.py import)
      python content_src/world/splat.py --check  (writes nothing; fails if a committed map is out of date)
"""
import json
import math
import sys
from pathlib import Path

import numpy as np
from PIL import Image

import height_base as hb

GAME_MAPS = Path(__file__).resolve().parents[2] / "assets/forged/world"

VILLAGE_RADIUS = 125.0
ROCK_SLOPE_LOW = 38.0   # degrees where rock starts to show
ROCK_SLOPE_HIGH = 54.0  # degrees where the ground is fully rock
SQUARE_COBBLE_RADIUS = 15.0
CHURCHYARD_CENTRE = (0.0, -34.0)
CHURCHYARD_RADIUS = 13.0


def disc(cx, cz, radius, fade):
    d = np.hypot(hb.XX - cx, hb.ZZ - cz)
    return 1.0 - hb.smoothstep(radius, radius + fade, d)


def road_edge(res):
    """Distance to the nearest road edge in metres (negative on the road)."""
    edge = np.full(hb.XX.shape, 99.0)
    reach = 6.0
    for road in res["roads"]:
        pts = hb.catmull(road["points"], 0.5)
        half = road["width"] / 2.0
        m = int(reach + half) + 2
        for px, pz in pts[::2]:
            ci, cj = int(round(px - hb.ORIGIN)), int(round(pz - hb.ORIGIN))
            i0, i1 = max(0, ci - m), min(hb.N, ci + m + 1)
            j0, j1 = max(0, cj - m), min(hb.N, cj + m + 1)
            if i0 >= i1 or j0 >= j1:
                continue
            e = np.hypot(hb.XX[j0:j1, i0:i1] - px, hb.ZZ[j0:j1, i0:i1] - pz) - half
            np.minimum(edge[j0:j1, i0:i1], e, out=edge[j0:j1, i0:i1])
    return edge


DOOR_YARD_RADIUS = 3.2


def worn_earth(res):
    """Worn ground (0..1): a ragged apron round the cobble square, lane mouths, and a doorstep on the road side
    of every house (R2-T). The edge is noisy, never a clean circle."""
    X, Z = hb.XX, hb.ZZ
    n1 = hb.fbm(hb.SEED + 51, X, Z, 5.0, 2)
    n2 = hb.fbm(hb.SEED + 52, X, Z, 2.2, 2)
    wear = np.zeros_like(X)
    # Apron round the square: starts at the cobble edge, 2..4 m wide, ragged.
    d = np.hypot(X, Z)
    reach = SQUARE_COBBLE_RADIUS + 3.0 + 1.4 * n1 + 0.5 * n2
    apron = 1.0 - hb.smoothstep(SQUARE_COBBLE_RADIUS + 0.5, reach + 1.2, d)
    wear = np.maximum(wear, apron * (0.85 + 0.15 * n2))
    # Same round the churchyard.
    dc = np.hypot(X - CHURCHYARD_CENTRE[0], Z - CHURCHYARD_CENTRE[1])
    reach_c = CHURCHYARD_RADIUS + 2.6 + 1.2 * n1
    wear = np.maximum(wear, (1.0 - hb.smoothstep(CHURCHYARD_RADIUS + 0.5, reach_c + 1.0, dc)) * 0.8)
    spots = []
    # Lane mouths: both ends of every lane.
    for road in res["roads"]:
        if road["id"].startswith("lane_"):
            spots.append((road["points"][0][0], road["points"][0][1], 5.0))
            spots.append((road["points"][-1][0], road["points"][-1][1], 4.0))
    # Doorsteps: the footprint edge midpoint that faces the nearest road, lane or the square.
    feet = hb.load_feet()
    pts_all = []
    for road in res["roads"]:
        if road["id"] == "south_road" or road["id"].startswith("lane_"):
            pts_all.append(hb.catmull(road["points"], 2.0))
    pts_all.append(np.array([[0.0, 0.0]]))
    pts_all = np.vstack(pts_all)
    for poi in res["pois"]:
        foot = feet.get(poi["id"])
        if foot is None or poi["id"] in ("poi_square", "poi_crossroads"):
            continue
        a = math.radians(float(poi.get("yaw", 0.0)))
        cx, cz = (foot["x0"] + foot["x1"]) * 0.5, (foot["z0"] + foot["z1"]) * 0.5
        ca, sa = math.cos(a), math.sin(a)
        wx = poi["x"] + cx * ca + cz * sa
        wz = poi["z"] - cx * sa + cz * ca
        k = int(np.argmin(np.hypot(pts_all[:, 0] - wx, pts_all[:, 1] - wz)))
        dx, dz = pts_all[k, 0] - wx, pts_all[k, 1] - wz
        ln = math.hypot(dx, dz)
        if ln < 1e-6:
            continue
        # Distance from the centre to the footprint edge along that direction (rotate into the local frame).
        lx = dx * ca - dz * sa
        lz = dx * sa + dz * ca
        ex = (foot["x1"] - foot["x0"]) * 0.5
        ez = (foot["z1"] - foot["z0"]) * 0.5
        t = min(ex / max(abs(lx), 1e-6) * ln, ez / max(abs(lz), 1e-6) * ln) + 0.8
        t = min(t, ln)
        spots.append((wx + dx / ln * t, wz + dz / ln * t, DOOR_YARD_RADIUS))
    for sx, sz, rad in spots:
        dd = np.hypot(X - sx, Z - sz)
        rr = rad + 1.2 * n1 + 0.5 * n2
        wear = np.maximum(wear, (1.0 - hb.smoothstep(rr * 0.45, rr, dd)) * 0.9)
    return np.clip(wear, 0.0, 1.0)


def weights(res, edge):
    h = res["height"].astype(np.float64)
    masks = res["masks"]
    gz, gx = np.gradient(h)
    slope = np.degrees(np.arctan(np.hypot(gx, gz)))
    r = np.hypot(hb.XX, hb.ZZ)

    village = 1.0 - hb.smoothstep(VILLAGE_RADIUS - 15.0, VILLAGE_RADIUS + 15.0, r)
    track = 1.0 - hb.smoothstep(-0.3, 1.0, edge)                  # the whole width of every road and lane
    wear = worn_earth(res)
    mud = np.maximum.reduce([village * 0.18, track, masks["poi"] * 0.55, wear * 0.9])
    forest = 1.0 - mud
    rock = hb.smoothstep(ROCK_SLOPE_LOW, ROCK_SLOPE_HIGH, slope)
    rock = np.maximum(rock, hb.smoothstep(110.0, 230.0, h) * 0.6)
    mud *= 1.0 - rock
    forest *= 1.0 - rock
    # The cobble edge is ragged too: a stone or two missing, a little spill into the apron.
    rag = 1.1 * hb.fbm(hb.SEED + 53, hb.XX, hb.ZZ, 4.0, 2)
    cobble = np.maximum(disc(0.0, 0.0, SQUARE_COBBLE_RADIUS + rag, 2.0),
                        disc(CHURCHYARD_CENTRE[0], CHURCHYARD_CENTRE[1], CHURCHYARD_RADIUS + rag, 2.0))
    mud *= 1.0 - cobble
    forest *= 1.0 - cobble
    rock *= 1.0 - cobble
    return np.stack([mud, forest, rock, cobble], axis=-1)  # N x N x 4, sums to 1


def to_pixels(w):
    # Vertices (1025) to pixel centres (1024): average the four corners.
    p = 0.25 * (w[:-1, :-1] + w[1:, :-1] + w[:-1, 1:] + w[1:, 1:])
    p /= np.maximum(p.sum(axis=-1, keepdims=True), 1e-9)
    q = np.floor(p * 255.0 + 0.5).astype(np.int32)
    diff = 255 - q.sum(axis=-1)
    big = np.argmax(q, axis=-1)
    rows, cols = np.indices(big.shape)
    q[rows, cols, big] += diff
    return q.astype(np.uint8)


# VIS-36. ground_road.png is the turf's road map, not a distance map: in the areas below its edge distance carries
# DAY_EDGE_SHIFT_M (+0.55 m) on top of the true one. By day the turf and the tint under it read it. It holds what the game really reads from
# ground_ctl.png (Godot's import rewrites colours under a low alpha, which is most of every road), so the approved
# layout stays, and the true road only in these areas: x from, x to, z from, z to (m), blended over DAY_BLEND_M.
# The one switch for the day's roads (turf, ground tint and whatever else reads ground_road.png): False keeps the approved
# narrow layout and corrects only the areas below; True takes the true road everywhere (the wide roads).
# Decided by the owner: the roads stay narrow, as in the approved meadow, so False is the decided state.
TRUE_ROAD_EVERYWHERE = False
DAY_TRUE_ROAD = {
    "gate_junction": (-7.0, 10.0, 100.0, 111.0),
    "square_way": (-5.0, 5.0, 12.0, 27.0),
    "forest_road": (-10.0, 10.0, 245.0, 345.0),
}
DAY_BLEND_M = 2.5
# MOOD-6, VIS-38: the road from the gate past the crossroads to the forest road, which the imported ground_ctl.png loses
# almost wholly: by day it is closed again as a narrow track along the south road's line. x from, x to, z from, z to, half width (m); nothing
# that is already road is narrowed or widened.
# To take this road out alone: empty the dictionary, run this script, then adapt tests/unit/render/test_sward_ground.gd
# and test_road_mud.gd and art-direction.md (the "Mud is the normal ground" point).
DAY_CLOSED_ROAD = {
    "gate_to_crossroads": (-6.0, 8.0, 138.0, 198.0, 1.125),
    "crossroads_to_forest_road": (-10.0, 5.0, 196.0, 245.0, 1.125),
}
# added to the true road distance, so the turf rules made for the imported data break the rim up where it looks right
DAY_EDGE_SHIFT_M = 0.55
# the south road's line ends short of the square's paving: the way in is carried on down to here
SQUARE_WAY_END_Z, SOUTH_ROAD_END_Z, SOUTH_ROAD_HALF_M = 12.0, 26.0, 2.5


def fix_alpha_border(rgba):
    """Godot's Image::fix_alpha_edges: a texel with alpha below 20 takes the colour of the nearest one with 20 or more
    within 4 texels (rows first on a tie)."""
    out = rgba.copy()
    filled = rgba[..., 3] >= 20
    offsets = sorted(((dy * dy + dx * dx, dy, dx) for dy in range(-4, 5) for dx in range(-4, 5) if dy or dx))
    height, width = filled.shape
    padded = np.pad(rgba, ((4, 4), (4, 4), (0, 0)))
    for _, dy, dx in offsets:
        near = padded[4 + dy:4 + dy + height, 4 + dx:4 + dx + width]
        take = ~filled & (near[..., 3] >= 20)
        out[..., :3][take] = near[..., :3][take]
        filled |= take
    return out


def area_share(xx, zz, x0, x1, z0, z1):
    """1 inside the area, falling to 0 over DAY_BLEND_M outside it."""
    away = np.hypot(np.maximum(np.maximum(x0 - xx, xx - x1), 0.0), np.maximum(np.maximum(z0 - zz, zz - z1), 0.0))
    return np.clip(1.0 - away / DAY_BLEND_M, 0.0, 1.0)


def south_road_distance(xx, zz):
    """Distance in metres from each texel to the south road's line."""
    roads = json.loads((Path(__file__).with_name("roads.json")).read_text(encoding="utf-8"))["roads"]
    line = next(r for r in roads if r["id"] == "south_road")
    pts = np.asarray(hb.catmull(line["points"], 0.25), dtype=np.float32)
    lo, hi = zz.min(axis=1), zz.max(axis=1)
    out = np.full(xx.shape, 99.0, dtype=np.float32)
    for row in range(xx.shape[0]):
        near = pts[(pts[:, 1] > lo[row] - 8.0) & (pts[:, 1] < hi[row] + 8.0)]
        if len(near):
            out[row] = np.hypot(xx[row][:, None] - near[:, 0], zz[row][:, None] - near[:, 1]).min(axis=1)
    return out


def day_roads(ctl, edge_shift):
    """The day's road as ground_ctl.png's pixels: RGBA as imported, R and G true inside DAY_TRUE_ROAD (edge_shift added
    to the distance) and the closed track of DAY_CLOSED_ROAD. Also returns each texel's share of those areas."""
    out = fix_alpha_border(ctl).astype(np.float32)
    size = ctl.shape[0]
    # a texel's centre lies half a metre past its corner; the areas are judged on the corner, as tested
    zz, xx = np.mgrid[0:size, 0:size].astype(np.float32) - size / 2
    edge = ctl[..., 0].astype(np.float32) / 255.0 * 8.0 - 3.0
    width = ctl[..., 1].astype(np.float32)
    on_way = (zz >= SQUARE_WAY_END_Z) & (zz <= SOUTH_ROAD_END_Z) & (np.abs(xx) < SOUTH_ROAD_HALF_M + 2.0)
    edge = np.where(on_way, np.minimum(edge, np.abs(xx) - SOUTH_ROAD_HALF_M), edge)
    width = np.where(on_way, np.maximum(width, 159.0), width)
    share = np.zeros_like(edge)
    for x0, x1, z0, z1 in DAY_TRUE_ROAD.values():
        share = np.maximum(share, area_share(xx, zz, x0, x1, z0, z1))
    if TRUE_ROAD_EVERYWHERE:
        share = np.ones_like(edge)
    true_r = np.clip((edge + edge_shift + 3.0) / 8.0 * 255.0, 0.0, 255.0)
    out[..., 0] += (true_r - out[..., 0]) * share
    out[..., 1] += (width - out[..., 1]) * share
    for x0, x1, z0, z1, half in DAY_CLOSED_ROAD.values():
        closed = area_share(xx, zz, x0, x1, z0, z1)
        rows, cols = np.nonzero(closed.any(axis=1))[0], np.nonzero(closed.any(axis=0))[0]
        box = np.ix_(rows, cols)
        track = south_road_distance(xx[box] + 0.5, zz[box] + 0.5) - half
        here_r, here_g = out[..., 0][box], out[..., 1][box]
        # decided on the true distance, so turf and mud take the same texels
        k = np.where((track < here_r / 255.0 * 8.0 - 3.0) & (track < 1.0), closed[box], 0.0)
        track_r = np.minimum(np.clip((track + edge_shift + 3.0) / 8.0 * 255.0, 0.0, 255.0), here_r)
        out[..., 0][box] = here_r + (track_r - here_r) * k
        out[..., 1][box] = here_g + (half / 4.0 * 255.0 - here_g) * k
        share[box] = np.maximum(share[box], closed[box])
    return np.floor(out + 0.5).astype(np.uint8), share


def road_values(ctl):
    """ground_road.png, the turf's road map: the day's roads with DAY_EDGE_SHIFT_M in the areas."""
    return day_roads(ctl, DAY_EDGE_SHIFT_M)[0]


def mud_road_values(ctl):
    """road_mud.png, the mud's road map by day: the same roads without the turf's shift. RGB, no alpha for an import to
    rewrite colours under: R signed distance (m+3)/8, G half width/4, B the share of the named areas."""
    out, share = day_roads(ctl, 0.0)
    return np.dstack([out[..., 0], out[..., 1], np.floor(share * 255.0 + 0.5).astype(np.uint8)])


def write_preview(px, path):
    colours = np.array([[78, 56, 38], [40, 52, 26], [118, 112, 104], [128, 122, 112]], dtype=np.float64)
    img = (px.astype(np.float64) / 255.0) @ colours
    Image.fromarray(img.astype(np.uint8)).save(path)


# P3-86: the game's splat.png (an earlier bake) holds the arrival's mud yard and, along its south side, a crescent of bare
# rock. Seen back from the road they were a flat pale oval where the road stops, so both are forest floor again; the road
# keeps its mud (it comes from the road maps, and the splat under its line stays).
ARRIVAL_X, ARRIVAL_Z = 0.0, 470.0
ARRIVAL_CLEAR_M, ARRIVAL_FADE_M = 20.5, 2.5
ARRIVAL_ROAD_KEEP_M = 3.0


def arrival_yard(px):
    """splat.png's pixels with the arrival's yard turned to forest floor; the same pixels when it already is."""
    size = px.shape[0]
    zz, xx = np.mgrid[0:size, 0:size].astype(np.float64) - size / 2 + 0.5
    share = 1.0 - np.clip((np.hypot(xx - ARRIVAL_X, zz - ARRIVAL_Z) - ARRIVAL_CLEAR_M) / ARRIVAL_FADE_M, 0.0, 1.0)
    on_road = (zz <= ARRIVAL_Z) & (south_road_distance(xx, zz) < ARRIVAL_ROAD_KEEP_M)
    share = np.where(on_road, 0.0, share)
    # raised to the share, the other weights in proportion: a second run finds the share reached and changes nothing
    forest = np.maximum(px[..., 1], np.floor(255.0 * share + 0.5))
    keep = (255.0 - forest) / np.maximum(255.0 - px[..., 1], 1.0)
    out = np.floor(px * keep[..., None] + 0.5).astype(np.int32)
    out[..., 1] = 255 - out[..., 0] - out[..., 2] - out[..., 3]
    out = np.where((forest > px[..., 1])[..., None], out, px.astype(np.int32))
    return out.astype(np.uint8)


def clear_arrival(check_only=False):
    """Applies arrival_yard to the game's splat.png. Returns True when it differed."""
    path = GAME_MAPS / "splat.png"
    px = np.asarray(Image.open(path).convert("RGBA"))
    out = arrival_yard(px.astype(np.float64))
    if np.array_equal(out, px):
        return False
    if not check_only:
        Image.fromarray(out, "RGBA").save(path)
    return True


def road_maps(check_only=False):
    """Builds ground_road.png and road_mud.png from the approved ground_ctl.png. A file whose pixels are already right is
    left alone, so a run makes no new bytes. Returns the names of the maps that differed."""
    ctl = np.asarray(Image.open(GAME_MAPS / "ground_ctl.png").convert("RGBA"))
    stale = []
    for name, mode, build in (("ground_road.png", "RGBA", road_values), ("road_mud.png", "RGB", mud_road_values)):
        values = build(ctl)
        path = GAME_MAPS / name
        if path.exists() and np.array_equal(np.asarray(Image.open(path).convert(mode)), values):
            continue
        stale.append(name)
        if not check_only:
            Image.fromarray(values, mode).save(path)
    return stale


def main():
    if "--check" in sys.argv[1:]:
        stale = road_maps(check_only=True)
        print("road maps out of date:", ", ".join(stale) or "none")
        yard = clear_arrival(check_only=True)
        print("arrival yard in splat.png:", "still painted" if yard else "clear")
        sys.exit(1 if stale or yard else 0)
    print("arrival yard cleared:", clear_arrival())
    print("road maps rebuilt:", ", ".join(road_maps()) or "none")
    hb.OUT.mkdir(exist_ok=True)
    res = hb.generate()
    px = to_pixels(weights(res, road_edge(res)))
    Image.fromarray(px, "RGBA").save(hb.OUT / "splat.png")
    write_preview(px, hb.OUT / "preview_splat.png")
    print("splat means (mud, forest, rock, cobble):", (px.reshape(-1, 4).mean(axis=0) / 255.0).round(3))


if __name__ == "__main__":
    main()
