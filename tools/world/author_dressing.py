"""Authors content_src/world/out/dressing.json (PM1-L2): the placed props of the village, the road and the inn.

Run: python tools/world/author_dressing.py        (deterministic; rewrites the output)
Read at runtime by src/world/dressing/dressing_field.gd. Positions are local to a POI (x east of the door, z towards the
lane, the building behind at -z, turned by the POI yaw) or world metres when the group's poi is "". Nothing here carries
a height: outdoor items are snapped to the terrain at load, indoor items sit on the POI ground plus their local y.
Placement rules: nothing on a road (margin by class), nothing inside another place's building, nothing in front of a door,
nothing in the walking corridors of the square, and no two big props overlap.
"""
import glob
import json
import math
import os
import random
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
sys.path.insert(0, HERE)
import glb_bbox  # noqa: E402

OUT = os.path.join(ROOT, "content_src", "world", "out", "dressing.json")
INDOOR, SOLID, FLOAT = 1, 2, 4

# ---------------------------------------------------------------------------------------------------- catalogue
# key -> dict(end, shadow, solid, box (solid collider size, unscaled), r (spacing radius), flat)
BIG = dict(end=120, shadow=True)
MID = dict(end=80, shadow=True)
SMALL = dict(end=48, shadow=False)
TINY = dict(end=24, shadow=False)
CLS = {
    "fp/barrel": dict(MID, solid=True, box=(0.7, 0.9, 0.7), r=0.4),
    "fp/barrel-apples": dict(MID, solid=True, box=(0.7, 0.9, 0.7), r=0.4),
    "fp/barrel-holder": dict(MID, solid=True, box=(1.3, 1.1, 0.7), r=0.7),
    "fp/crate-wooden": dict(MID, solid=True, box=(1.0, 1.1, 1.1), r=0.55),
    "fp/crate-metal": dict(MID, solid=True, box=(0.86, 0.87, 0.87), r=0.5),
    "fp/farm-crate-apple": dict(SMALL, r=0.3), "fp/farm-crate-carrot": dict(SMALL, r=0.3), "fp/farm-crate-empty": dict(SMALL, r=0.3),
    "fp/bucket-wooden-1": dict(SMALL, r=0.2), "fp/bucket-metal": dict(SMALL, r=0.2),
    "fp/cauldron": dict(MID, solid=True, box=(0.9, 0.8, 0.9), r=0.5),
    "fp/bench": dict(MID, solid=True, box=(2.7, 0.5, 0.5), r=0.9),
    "fp/stool": dict(SMALL, r=0.3), "fp/chair-1": dict(SMALL, r=0.35), "fp/table-large": dict(MID, solid=True, box=(2.8, 0.8, 1.1), r=1.3),
    "fp/stall-cart-empty": dict(BIG, solid=True, box=(2.8, 1.2, 1.0), r=1.3),
    "fp/anvil-log": dict(MID, solid=True, box=(0.9, 1.0, 0.8), r=0.5), "fp/anvil": dict(SMALL, r=0.4),
    "fp/chain-coil": dict(TINY, r=0.4), "fp/rope-1": dict(TINY, r=0.3), "fp/rope-2": dict(TINY, r=0.4),
    "fp/pot-1": dict(SMALL, r=0.3), "fp/vase-2": dict(SMALL, r=0.35), "fp/vase-4": dict(SMALL, r=0.2),
    "fp/bag": dict(SMALL, r=0.3), "fp/mug": dict(TINY, r=0.1), "fp/table-plate": dict(TINY, r=0.15), "fp/candle-1": dict(TINY, r=0.05),
    "fp/candle-stick": dict(TINY, r=0.08), "fp/carrot": dict(TINY, r=0.1), "fp/bottle-1": dict(TINY, r=0.06),
    "fp/pickaxe-bronze": dict(SMALL, r=0.3), "fp/axe-bronze": dict(SMALL, r=0.3), "fp/cage-small": dict(SMALL, r=0.4),
    "fp/dummy": dict(MID, solid=True, box=(0.8, 1.8, 0.6), r=0.5),
    "gy/hay-bale": dict(MID, solid=True, box=(0.61, 0.35, 0.4), r=0.5),
    "mk/prop-wagon": dict(BIG, solid=True, box=(1.9, 1.3, 3.6), r=1.8),
    "mk/prop-wooden-fence-single": dict(MID, solid=True, box=(2.06, 0.84, 0.14), r=0.0),
    "mk/prop-wooden-fence-extension1": dict(MID, solid=True, box=(2.05, 0.84, 0.14), r=0.0),
    "mk/prop-wooden-fence-extension2": dict(MID, solid=True, box=(2.03, 0.84, 0.14), r=0.0),
    "mk/prop-crate": dict(MID, solid=True, box=(1.0, 1.0, 1.0), r=0.55),
    "mk/prop-vine1": dict(SMALL), "mk/prop-vine2": dict(SMALL), "mk/prop-vine4": dict(SMALL), "mk/prop-vine5": dict(SMALL),
    "mk/prop-vine6": dict(SMALL), "mk/prop-vine9": dict(SMALL),
    "mk/prop-brick1": dict(TINY), "mk/prop-brick2": dict(TINY), "mk/prop-brick3": dict(TINY), "mk/prop-brick4": dict(TINY),
    "sn/bush-common": dict(SMALL, end=80, r=0.0), "sn/bush-common-flowers": dict(SMALL, end=70, r=0.0),
    "sn/plant-1": dict(SMALL, end=50), "sn/plant-1-big": dict(SMALL, end=60), "sn/plant-7": dict(SMALL, end=50), "sn/plant-7-big": dict(SMALL, end=50),
    "sn/flower-3-group": dict(SMALL, end=44), "sn/flower-4-group": dict(SMALL, end=44), "sn/mushroom-common": dict(TINY),
    "sn/pebble-round-1": dict(TINY), "sn/pebble-round-3": dict(TINY), "sn/pebble-square-2": dict(TINY), "sn/pebble-square-4": dict(TINY),
    "sn/rock-medium-1": dict(BIG, solid=True, box=(2.4, 1.2, 2.2), r=1.2), "sn/rock-medium-2": dict(BIG, solid=True, box=(2.4, 1.2, 2.2), r=1.2),
    "sn/common-tree-1": dict(BIG, end=200, solid=True, box=(0.55, 3.0, 0.55), r=0.9), "sn/common-tree-2": dict(BIG, end=200, solid=True, box=(0.55, 3.0, 0.55), r=0.9),
    "sn/common-tree-3": dict(BIG, end=200, solid=True, box=(0.55, 3.0, 0.55), r=0.9), "sn/common-tree-4": dict(BIG, end=200, solid=True, box=(0.55, 3.0, 0.55), r=0.9),
    "sn/common-tree-5": dict(BIG, end=200, solid=True, box=(0.55, 3.0, 0.55), r=0.9),
    "gy/gravestone-bevel": dict(SMALL), "gy/gravestone-debris": dict(SMALL), "gy/gravestone-broken": dict(SMALL), "gy/coffin": dict(SMALL),
    "dr/firewood_stack": dict(MID, solid=True, box=(1.4, 0.9, 0.5), r=0.9), "dr/firewood_stack_big": dict(MID, solid=True, box=(2.3, 1.3, 0.55), r=1.3),
    "dr/log_pile": dict(MID, solid=True, box=(1.4, 1.0, 2.2), r=1.2), "dr/fallen_log_1": dict(SMALL, end=70, r=0.0), "dr/fallen_log_2": dict(SMALL, end=70, r=0.0),
    "dr/stump_1": dict(MID, solid=True, box=(0.6, 0.5, 0.6), r=0.4), "dr/stump_2": dict(SMALL, r=0.3), "dr/branch_pile": dict(SMALL),
    "dr/straw_patch": dict(TINY, end=34, flat=True), "dr/straw_heap": dict(SMALL, end=55, r=0.0), "dr/trough": dict(MID, solid=True, box=(1.9, 0.8, 0.6), r=1.0),
    "dr/hurdle": dict(MID, solid=True, box=(2.0, 0.95, 0.12), r=0.0), "dr/laundry_line": dict(SMALL, end=70, r=0.0),
    "dr/garden_bed": dict(SMALL, end=60, r=0.0), "dr/wheelbarrow": dict(MID, solid=True, box=(1.3, 0.7, 0.6), r=0.7),
    "dr/sacks": dict(SMALL, r=0.5), "dr/sack_one": dict(SMALL, r=0.3), "dr/tool_pitchfork": dict(SMALL), "dr/tool_rake": dict(SMALL), "dr/tool_spade": dict(SMALL),
    "dr/sign_inn": dict(MID, end=90), "dr/sign_smith": dict(MID, end=90), "dr/droppings": dict(TINY, end=18, flat=True),
    "dr/crockery_shards": dict(TINY, end=18, flat=True), "dr/chamber_pot": dict(TINY, end=26), "dr/straw_mattress": dict(SMALL, end=30),
    "dr/inn_mug": dict(TINY, r=0.1), "dr/inn_table_plate": dict(TINY, r=0.15), "dr/inn_bucket": dict(SMALL, r=0.2),
    "dr/straw_floor": dict(TINY, end=34, flat=True), "dr/straw_clump": dict(TINY, end=34, flat=True),
    "dr/tallow_stub": dict(TINY, end=22), "dr/web_corner": dict(TINY, end=28), "dr/stain_1": dict(TINY, end=26, flat=True), "dr/stain_2": dict(TINY, end=26, flat=True),
    "dr/milestone": dict(MID, end=130, solid=True, box=(0.5, 1.0, 0.35), r=0.4), "dr/stile": dict(MID, solid=True, box=(1.6, 1.0, 0.7), r=0.0),
    "dr/coal_heap": dict(SMALL, end=40, r=0.5), "dr/drying_rack": dict(SMALL, end=70, r=0.0), "dr/wall_pegs": dict(SMALL, end=28),
    "dr/plank_stack": dict(SMALL, end=55, r=0.0), "dr/grave_mound": dict(SMALL, end=50, flat=True), "dr/low_wall": dict(MID, end=90, solid=True, box=(2.0, 0.7, 0.5), r=0.0),
    "dr/rubble": dict(SMALL, end=44, flat=True), "dr/cart_broken": dict(BIG, end=110, solid=True, box=(3.6, 1.0, 1.5), r=1.8),
    "dr/puddle_mud": dict(SMALL, end=40, flat=True), "dr/nettles": dict(SMALL, end=44), "dr/boards_leaning": dict(SMALL, end=44),
    "forged/hanging_bundles": dict(TINY, end=34),
}
FLATS = {k for k, v in CLS.items() if v.get("flat")}
meshes = []
mesh_index = {}


def mesh_path(key):
    alias, piece = key.split("/", 1)
    if alias == "dr":
        return "res://scenes/world/props/dressing/%s.tscn" % piece
    if alias == "forged":
        return "res://scenes/props/forged/%s.tscn" % piece
    p = glb_bbox.path_of(key)
    if not p:
        raise SystemExit("missing mesh " + key)
    rel = os.path.relpath(p, ROOT).replace("\\", "/")
    return "res://" + rel


def mi(key):
    if key not in mesh_index:
        c = CLS.get(key, SMALL)
        info = {"path": mesh_path(key), "end": c.get("end", 48), "shadow": bool(c.get("shadow", False)), "solid": bool(c.get("solid", False))}
        if "box" in c:
            info["solid_box"] = list(c["box"])
        mesh_index[key] = len(meshes)
        meshes.append(info)
    return mesh_index[key]


# ---------------------------------------------------------------------------------------------------- world model
POIS = {p["id"]: p for p in json.load(open(os.path.join(ROOT, "content_src/world/pois.json")))["pois"]}
ROADS = json.load(open(os.path.join(ROOT, "content_src/world/roads.json")))["roads"]


def catmull(points, step=1.0):
    n = len(points)
    ext = [(2 * points[0][0] - points[1][0], 2 * points[0][1] - points[1][1])] + [tuple(p) for p in points] + \
          [(2 * points[-1][0] - points[-2][0], 2 * points[-1][1] - points[-2][1])]
    out = []
    for k in range(1, len(ext) - 2):
        p0, p1, p2, p3 = ext[k - 1], ext[k], ext[k + 1], ext[k + 2]
        m = max(2, int(math.dist(p1, p2) / step))
        for j in range(m):
            t = j / m
            t2, t3 = t * t, t * t * t
            out.append(tuple(0.5 * ((2 * p1[i]) + (p2[i] - p0[i]) * t + (2 * p0[i] - 5 * p1[i] + 4 * p2[i] - p3[i]) * t2 + (3 * p1[i] - p0[i] - 3 * p2[i] + p3[i]) * t3) for i in range(2)))
    out.append(tuple(points[-1]))
    return out


ROAD_PTS = {r["id"]: catmull(r["points"]) for r in ROADS}
ROAD_HALF = {r["id"]: r["width"] * 0.5 for r in ROADS}
GRID = {}
for rid, pts in ROAD_PTS.items():
    for (x, z) in pts:
        GRID.setdefault((int(x // 8), int(z // 8)), []).append((rid, x, z))


def road_margin(x, z):
    """Distance from (x, z) to the nearest road edge (negative on the road)."""
    best = 1e9
    cx, cz = int(x // 8), int(z // 8)
    for ix in range(cx - 2, cx + 3):
        for iz in range(cz - 2, cz + 3):
            for (rid, rx, rz) in GRID.get((ix, iz), ()):
                d = math.hypot(x - rx, z - rz) - ROAD_HALF[rid]
                if d < best:
                    best = d
    return best


def road_x_at(z, rid="south_road"):
    pts = ROAD_PTS[rid]
    best = min(pts, key=lambda p: abs(p[1] - z))
    return best[0]


def to_world(poi, lx, lz):
    p = POIS[poi]
    t = math.radians(p.get("yaw", 0.0))
    return (p["x"] + lx * math.cos(t) + lz * math.sin(t), p["z"] - lx * math.sin(t) + lz * math.cos(t))


def to_local(poi, wx, wz):
    p = POIS[poi]
    t = math.radians(p.get("yaw", 0.0))
    dx, dz = wx - p["x"], wz - p["z"]
    return (dx * math.cos(t) - dz * math.sin(t), dx * math.sin(t) + dz * math.cos(t))


# Building footprints (local rects x0, z0, x1, z1) and door zones, per POI.
HOUSES = {  # poi: (w, d, front_z, door_i)
    "poi_baker": (6, 6, -1, 1), "poi_priest_house": (6, 6, -1, 1), "poi_housekeeper": (4, 6, -1, 1), "poi_rectory": (8, 10, -1, 2),
    "poi_square_row_1": (6, 8, -1, 1), "poi_square_row_2": (8, 6, -1, 2), "poi_square_row_3": (6, 6, -1, 1), "poi_square_row_4": (8, 8, -1, 1),
    "poi_square_row_5": (6, 6, -1, 2), "poi_house_1": (4, 6, -1, 0), "poi_house_2": (6, 8, -1, 2), "poi_house_3": (6, 6, -1, 0),
    "poi_house_4": (4, 4, -1, 1), "poi_house_5": (10, 6, -1, 3), "poi_house_6": (8, 8, -1, 1), "poi_house_7": (4, 8, -1, 1),
    "poi_house_8": (8, 6, -1, 1), "poi_herbalist": (6, 6, -7, 1),
}
FOOT = {}
NOGO = {}   # poi -> list of local rects that stay free (doors, paths)
for pid, (w, d, fz, di) in HOUSES.items():
    FOOT[pid] = [(-w / 2 - 0.5, fz - d - 0.5, w / 2 + 0.5, fz + 0.3)]
    dx = -w / 2 + 1 + 2 * di
    NOGO[pid] = [(dx - 1.5, fz - 0.3, dx + 1.5, fz + 3.8)]
FOOT["poi_smith"] = [(-3.6, -7.6, 3.6, -0.2)]
NOGO["poi_smith"] = [(-3.5, -1.2, 3.5, 3.0)]
FOOT["poi_church"] = [(-4.6, -15.6, 4.6, -0.3), (-8.5, -5.4, -3.6, -0.6)]
NOGO["poi_church"] = [(-2.6, -1.0, 2.6, 13.0)]
FOOT["poi_inn"] = [(-6.4, -8.4, 4.4, 0.4)]
NOGO["poi_inn"] = [(-3.0, -0.4, 0.2, 3.6), (1.7, 2.6, 2.7, 4.2)]
FOOT["poi_gate"] = [(-7.0, -1.2, 7.0, 1.2)]
NOGO["poi_herbalist"] = NOGO.get("poi_herbalist", []) + [(-1.4, -7.0, 1.4, 7.0)]
FOOT["poi_herbalist"] = FOOT["poi_herbalist"]
SQUARE_CORRIDOR = (-2.8, 2.8)   # x range kept free through the square (the PM1 route runs through the middle)


def blocked(wx, wz, radius=0.0, own=None, ignore_own_foot=False, ignore_road=False, road_extra=0.0, ignore_nogo=False):
    """True when (wx, wz) is on a road, in another place's building or in a door zone."""
    if not ignore_road and road_margin(wx, wz) < radius + 0.35 + road_extra:
        return True
    for pid, rects in FOOT.items():
        lx, lz = to_local(pid, wx, wz)
        for (x0, z0, x1, z1) in rects:
            if pid == own and ignore_own_foot:
                continue
            if x0 - radius < lx < x1 + radius and z0 - radius < lz < z1 + radius:
                return True
    if not ignore_nogo:
        for pid, rects in NOGO.items():
            lx, lz = to_local(pid, wx, wz)
            for (x0, z0, x1, z1) in rects:
                if x0 - radius < lx < x1 + radius and z0 - radius < lz < z1 + radius:
                    return True
    # the square: the middle corridor and the well area stay clear
    sx, sz = wx - POIS["poi_square"]["x"], wz - POIS["poi_square"]["z"]
    if SQUARE_CORRIDOR[0] - radius < sx < SQUARE_CORRIDOR[1] + radius and -24.0 < sz < 26.0:
        return True
    return False


SCALE_MUL = {"sn/plant-1": 0.6, "sn/plant-1-big": 0.45, "sn/flower-4-group": 0.4, "sn/flower-3-group": 0.35, "sn/plant-7": 0.9, "sn/bush-common": 0.9}
groups = {}      # poi -> list of items
placed = {}      # poi -> list of (x, z, r) of solid/big props, for overlap tests
stats = {"added": 0, "rejected": 0}
rng = random.Random(20261218)


def add(poi, key, x, z, yaw=0.0, s=1.0, y=0.0, flags=0, pitch=0.0, roll=0.0, check=True, radius=None, road_extra=0.0, own_foot=False, **kw):
    """Adds one item at local (x, z) of `poi` ("" = world). Returns True if placed."""
    c = CLS.get(key, SMALL)
    s = s * SCALE_MUL.get(key, 1.0)
    r = c.get("r", 0.0) * s if radius is None else radius
    if poi == "":
        wx, wz = x, z
    else:
        wx, wz = to_world(poi, x, z)
    if check and not (flags & INDOOR):
        if blocked(wx, wz, r, own=poi, ignore_own_foot=own_foot, road_extra=road_extra, **kw):
            stats["rejected"] += 1
            return False
        if r > 0.25:
            for (ox, oz, orr) in placed.get("world", ()):
                if math.hypot(ox - wx, oz - wz) < r + orr:
                    stats["rejected"] += 1
                    return False
    if key in FLATS and not (flags & INDOOR):
        flags |= FLOAT
        if y == 0.0:
            y = 0.02
    if c.get("solid") and not (flags & INDOOR if False else 0):
        flags |= SOLID
    if (flags & INDOOR) and c.get("solid") and key not in ("fp/barrel", "fp/crate-wooden"):
        flags &= ~SOLID    # indoor: the baked shell has its own colliders; solids only where authored
    item = [mi(key), round(x, 2), round(z, 2), round(y, 3), round(yaw, 1), round(s, 3), flags]
    if pitch or roll:
        item += [round(pitch, 1), round(roll, 1)]
    groups.setdefault(poi, []).append(item)
    if r > 0.25 and not (flags & INDOOR):
        placed.setdefault("world", []).append((wx, wz, r))
    stats["added"] += 1
    return True


def jitter(a, b):
    return rng.uniform(a, b)


# hash01 as the village authoring uses it (64-bit signed arithmetic)
def _s64(v):
    v &= (1 << 64) - 1
    return v - (1 << 64) if v >> 63 else v


def hash01(a, b=0, c=0, d=0):
    h = _s64(_s64(a * 73856093) ^ _s64(b * 19349663) ^ _s64(c * 83492791) ^ _s64(d * 2654435761))
    h = _s64((h ^ (h >> 13)) * 1274126177)
    h = h ^ (h >> 16)
    return float(h & 0xFFFF) / 65535.0


# ---------------------------------------------------------------------------------------------------- houses
WEEDS = ["sn/plant-1", "sn/plant-7", "sn/plant-7-big", "sn/plant-7", "sn/plant-1", "sn/flower-4-group", "sn/plant-1-big"]
BUSHES = ["sn/bush-common", "sn/bush-common-flowers"]
TOOLS = ["dr/tool_pitchfork", "dr/tool_rake", "dr/tool_spade"]
TREES = ["sn/common-tree-1", "sn/common-tree-2", "sn/common-tree-3", "sn/common-tree-4", "sn/common-tree-5"]


def dress_house(poi, idx):
    w, d, fz, di = HOUSES[poi]
    r = random.Random(hash(poi) & 0xFFFF if False else sum(ord(ch) * (i + 3) for i, ch in enumerate(poi)))
    side = 1 if r.random() < 0.5 else -1          # the side of my work yard (the door dressing uses a hash-chosen side)
    hw = w / 2
    door_x = -hw + 1 + 2 * di
    # --- front wall: tools leaning, a sack, weeds at the foot
    for dx in (-1.9, 1.9):
        x = door_x + dx
        if abs(x) < hw - 0.5 and r.random() < 0.7:
            add(poi, r.choice(TOOLS), x, fz + 0.2, 0.0, 1.0, own_foot=True, ignore_nogo=True)
    if r.random() < 0.6:
        add(poi, "dr/sack_one", door_x - 1.5 * (1 if r.random() < 0.5 else -1), fz + 0.45, r.uniform(0, 360), own_foot=True, ignore_nogo=True)
    for k in range(5):
        x = -hw + 0.4 + (w - 0.8) * r.random()
        add(poi, r.choice(WEEDS), x, fz + 0.5 + r.random() * 0.25, r.uniform(0, 360), r.uniform(0.35, 0.65), own_foot=True)
    # --- side yard: wood, a hurdle fence, a trough or a cart
    sx = side * (hw + 0.7)
    wood_z = fz - 1.2
    add(poi, "dr/firewood_stack_big" if r.random() < 0.35 else "dr/firewood_stack", sx + side * 0.05, wood_z, 90.0 * side, 1.0, own_foot=True)
    extra = r.choice(["trough", "wheelbarrow", "cart", "hay", "barrels", "logpile", "none"])
    ex, ez = side * (hw + 2.4), fz - 2.0 - r.random() * 1.5
    if extra == "trough":
        add(poi, "dr/trough", ex + side * 0.3, ez + 1.0, 90.0, own_foot=True)
    elif extra == "wheelbarrow":
        add(poi, "dr/wheelbarrow", ex, ez + 0.5, r.uniform(0, 360), own_foot=True)
        add(poi, "dr/straw_patch", ex, ez + 0.5, r.uniform(0, 360), 1.2, own_foot=True)
    elif extra == "cart":
        add(poi, "dr/cart_broken", side * (hw + 3.6), fz - d * 0.6, 90.0 + (20 if side > 0 else -20), 1.0, own_foot=True)
    elif extra == "hay":
        add(poi, "dr/straw_heap", ex, ez, r.uniform(0, 360), 1.3, own_foot=True)
        add(poi, "gy/hay-bale", ex + 1.0, ez + 0.7, r.uniform(0, 360), 1.6, own_foot=True)
    elif extra == "barrels":
        add(poi, "fp/barrel", ex, ez, 0, 1.0, own_foot=True)
        add(poi, "fp/barrel", ex + 0.8, ez - 0.2, 0, 1.0, own_foot=True)
        add(poi, "fp/bucket-wooden-1", ex + 0.4, ez + 0.7, 0, 1.0, own_foot=True)
    elif extra == "logpile":
        add(poi, "dr/log_pile", ex + side * 0.5, ez - 0.5, 0.0, 1.0, own_foot=True)
    # --- mud and straw in front of the door
    add(poi, "dr/puddle_mud", door_x + r.uniform(-0.8, 0.8) + 2.2 * side, fz + 2.8 + r.random(), r.uniform(0, 360), r.uniform(0.7, 1.3), own_foot=True, ignore_nogo=True)
    add(poi, "dr/straw_patch", door_x + r.uniform(-1.8, 1.8), fz + 1.6 + r.random() * 1.2, r.uniform(0, 360), r.uniform(0.8, 1.3), own_foot=True, ignore_nogo=True)
    # --- bushes and weeds at the sides and corners
    for sgn in (-1, 1):
        for k in range(2):
            z = fz - 0.8 - r.random() * (d - 1.2)
            add(poi, r.choice(BUSHES), sgn * (hw + 0.35 + r.random() * 0.25), z, r.uniform(0, 360), r.uniform(0.45, 0.85), own_foot=True)
        for k in range(3):
            z = fz - 0.5 - r.random() * (d - 1.0)
            add(poi, r.choice(WEEDS), sgn * (hw + 0.5 + r.random() * 0.4), z, r.uniform(0, 360), r.uniform(0.4, 0.8), own_foot=True)
    add(poi, "dr/nettles", -side * (hw + 0.7), fz - d - 0.6, r.uniform(0, 360), 1.1, own_foot=True)
    # --- back garden: beds, a hurdle fence, a tree, sometimes a laundry line
    bz = fz - d - 2.0
    for k in range(r.choice([1, 2, 2, 3])):
        add(poi, "dr/garden_bed", -hw + 1.6 + k * 3.0 - (0 if w > 4 else 0.3), bz - 0.2, 0.0, 1.0, own_foot=True)
    if r.random() < 0.55:
        add(poi, "dr/laundry_line", 0.0, bz - 3.6, 0.0, 1.0, own_foot=True)
    for k in range(-2, 3):
        add(poi, "dr/hurdle", k * 2.05, bz - 5.2 if r.random() < 2 else bz - 5.2, 0.0, 1.0, own_foot=True)
    if r.random() < 0.75:
        add(poi, r.choice(TREES), side * (hw + 0.5) + r.uniform(-1, 1), bz - 2.5 - r.random() * 1.5, r.uniform(0, 360), r.uniform(0.5, 0.75), own_foot=True)
    # --- vines up the walls
    if r.random() < 0.7:
        vine = r.choice(["mk/prop-vine1", "mk/prop-vine2", "mk/prop-vine4"])
        add(poi, vine, -side * (hw * 0.4), fz + 0.06, 0.0, 1.0, y=2.8, flags=FLOAT, own_foot=True, ignore_nogo=True, check=False)
    if r.random() < 0.5:
        vine = r.choice(["mk/prop-vine5", "mk/prop-vine6"])
        add(poi, vine, side * (hw + 0.05), fz - d * 0.5, 90.0 * side, 1.0, y=2.6, flags=FLOAT, check=False)


# ---------------------------------------------------------------------------------------------------- the square
STALLS = [(-9.5, -7.0, 25), (9.0, -8.0, -20), (-12.0, 4.5, 80), (12.8, 0.5, -85), (6.5, -12.5, 10), (-15.5, -9.5, 55),
          (15.0, -6.5, -60), (15.6, 11.5, -120), (-4.5, -16.5, 0)]
THEMES = ["grain", "veg", "apples", "pots", "wood", "grain", "veg", "pots", "apples"]


def stall_goods(poi, sx, sz, yaw, theme, i):
    t = math.radians(yaw)
    fwd = (math.sin(t), math.cos(t))
    rgt = (math.cos(t), -math.sin(t))

    def at(a, b):   # a along the stall's right, b along its front
        return sx + rgt[0] * a + fwd[0] * b, sz + rgt[1] * a + fwd[1] * b
    if theme == "grain":
        for k, (a, b) in enumerate([(-0.7, 0.9), (0.0, 1.0), (0.7, 0.85)]):
            x, z = at(a, b); add(poi, "dr/sack_one", x, z, yaw + 40 * k, 1.0, check=False)
        x, z = at(0.3, 1.9); add(poi, "dr/sacks", x, z, yaw + 20, 1.0, check=False)
    elif theme == "veg":
        x, z = at(-0.6, 1.0); add(poi, "fp/crate-wooden", x, z, yaw, 0.7, check=False)
        x, z = at(-0.6, 1.0); add(poi, "fp/farm-crate-carrot", x, z, yaw, 1.5, y=0.78, check=False)
        x, z = at(0.5, 1.1); add(poi, "fp/farm-crate-carrot", x, z, yaw + 10, 1.5, check=False)
        x, z = at(0.4, 1.9); add(poi, "fp/farm-crate-empty", x, z, yaw + 25, 1.5, check=False)
    elif theme == "apples":
        x, z = at(-0.5, 1.0); add(poi, "fp/barrel-apples", x, z, yaw, 1.0, check=False)
        x, z = at(0.4, 1.0); add(poi, "fp/farm-crate-apple", x, z, yaw, 1.7, check=False)
        x, z = at(0.9, 1.5); add(poi, "fp/farm-crate-apple", x, z, yaw + 30, 1.7, check=False)
        x, z = at(0.0, 2.0); add(poi, "fp/bucket-wooden-1", x, z, yaw, 1.0, check=False)
    elif theme == "pots":
        for k, (a, b, key) in enumerate([(-0.8, 1.0, "fp/vase-2"), (-0.2, 1.1, "fp/pot-1"), (0.5, 1.0, "fp/vase-4"), (0.9, 1.4, "fp/vase-2")]):
            x, z = at(a, b); add(poi, key, x, z, yaw + 25 * k, 1.1, check=False)
        x, z = at(0.2, 2.0); add(poi, "fp/cauldron", x, z, yaw, 0.9, check=False)
    elif theme == "wood":
        x, z = at(-0.4, 1.1); add(poi, "dr/firewood_stack", x, z, yaw + 180, 1.0, check=False)
        x, z = at(0.9, 1.5); add(poi, "dr/log_pile", x, z, yaw + 90, 0.6, check=False)


def dress_square():
    poi = "poi_square"
    r = random.Random(7)
    for i, (sx, sz, yaw) in enumerate(STALLS):
        stall_goods(poi, sx, sz, yaw, THEMES[i], i)
        t = math.radians(yaw)
        fx, fz_ = math.sin(t), math.cos(t)
        add(poi, "dr/straw_patch", sx + fx * 2.6, sz + fz_ * 2.6, r.uniform(0, 360), 1.4, check=False)
        add(poi, "dr/puddle_mud", sx + fx * 3.4 + 0.8, sz + fz_ * 3.4, r.uniform(0, 360), 1.0)
    # well: bucket, rope, mud
    add(poi, "fp/bucket-wooden-1", 1.35, 0.9, 30, 1.0, check=False)
    add(poi, "fp/rope-2", -1.35, 1.0, 20, 1.0, check=False)
    add(poi, "dr/puddle_mud", 0.0, 2.55, 0.0, 1.8, check=False)
    add(poi, "dr/puddle_mud", -2.0, -1.8, 70.0, 1.3, check=False)
    add(poi, "dr/straw_patch", 2.2, 1.9, 10.0, 1.3, check=False)
    # benches, troughs, barrels pairs and hurdles on the rim, tied to the houses around it
    rim = [(-14.5, 12.0, 100), (14.0, 15.0, 260), (-17.5, -3.0, 90), (17.0, 3.5, 270), (-2.0, -18.2, 0), (3.5, 20.0, 180)]
    for k, (x, z, yaw) in enumerate(rim):
        if k % 3 == 0:
            add(poi, "fp/bench", x, z, yaw)
        elif k % 3 == 1:
            add(poi, "dr/trough", x, z, yaw + 90)
        else:
            add(poi, "fp/barrel", x, z, 0); add(poi, "fp/barrel", x + 0.8, z + 0.1, 40); add(poi, "fp/bucket-wooden-1", x + 0.4, z + 0.9, 0)
    add(poi, "dr/wheelbarrow", -8.0, 14.0, 40.0)
    add(poi, "dr/sacks", -6.2, 13.2, 80.0)
    add(poi, "dr/stile", 0.0, 0.0, 0.0) if False else None
    # weeds and bushes round the rim of the cobble (the splat is cobble to 18 m), nothing in the middle
    for k in range(70):
        a = r.uniform(0, 2 * math.pi)
        rad = r.uniform(18.5, 22.5)
        x, z = math.cos(a) * rad, math.sin(a) * rad
        key = r.choice(WEEDS + WEEDS + ["sn/pebble-round-1", "sn/pebble-square-2", "dr/nettles"])
        add(poi, key, x, z, r.uniform(0, 360), r.uniform(0.35, 0.75))
    # a wall-foot weed line in front of the row houses
    for k in range(1, 6):
        pid = "poi_square_row_%d" % k
        w, d, fz, di = HOUSES[pid]
        for j in range(5):
            x = -w / 2 + 0.3 + (w - 0.6) * (j + r.random() * 0.6) / 5
            add(pid, r.choice(WEEDS + ["dr/nettles"]), x, fz + 0.45, r.uniform(0, 360), r.uniform(0.4, 0.7), own_foot=True, ignore_nogo=False)


# ---------------------------------------------------------------------------------------------------- church
def dress_church():
    poi = "poi_church"
    r = random.Random(11)
    # graves: a mound before each stone, the stones as VillageBuilder.hash01 places them
    for row in range(5):
        for col in range(9):
            sx = -11.0 + 2.6 * col + 0.5 * hash01(row, col, 1)
            sz = 10.0 - 2.4 * row + 0.5 * hash01(row, col, 2)
            if abs(sx) < 2.2 or hash01(row, col, 3) < 0.35 or (-9.0 < sx < 9.0 and sz < 0.0):
                continue
            add(poi, "dr/grave_mound", sx, sz - 1.0, 180.0 + (hash01(row, col, 5) - 0.5) * 24.0, 1.0, check=False)
            if r.random() < 0.4:
                add(poi, r.choice(["dr/nettles", "sn/flower-3-group", "sn/plant-1"]), sx + 0.5, sz - 0.3, r.uniform(0, 360), r.uniform(0.4, 0.7), check=False)
    for row in range(4):
        for col in range(3):
            tx = (-11.5 + 1.8 * col) if row % 2 == 0 else (10.0 - 1.8 * col)
            tz = -3.0 - 4.0 * row
            add(poi, "dr/grave_mound", tx, tz - 1.0, 180.0, 1.0, check=False)
    # the low stone wall behind and beside the fence, and lime trees
    for k in range(12):
        add(poi, "dr/low_wall", -14.8, 11.0 - 2.0 * k - 1.0, 90.0, 1.0, check=False)
        add(poi, "dr/low_wall", 14.8, 11.0 - 2.0 * k - 1.0, 90.0, 1.0, check=False)
    for k in range(-3, 4):
        add(poi, "dr/low_wall", k * 2.0, -10.5, 0.0, 1.0, check=False)
    for (x, z, key, sc) in [(-16.5, 10.0, "sn/common-tree-3", 1.45), (16.0, 6.0, "sn/common-tree-4", 1.3), (-17.0, -6.0, "sn/common-tree-1", 1.5),
                            (17.0, -9.0, "sn/common-tree-5", 1.35), (-5.0, -18.0, "sn/common-tree-2", 1.2)]:
        add(poi, key, x, z, r.uniform(0, 360), sc, check=False)
    # ivy on the nave walls and the tower
    for z in (-3.0, -7.0, -11.5):
        add(poi, "mk/prop-vine6", 4.35, z, 90.0, 1.0, y=3.4, flags=FLOAT, check=False)
        add(poi, "mk/prop-vine5", -4.35, z - 1.5, 270.0, 1.0, y=3.3, flags=FLOAT, check=False)
    add(poi, "mk/prop-vine9", -6.0, -5.4, 180.0, 1.2, y=3.2, flags=FLOAT, check=False)
    add(poi, "mk/prop-vine6", -8.3, -3.4, 270.0, 1.2, y=4.4, flags=FLOAT, check=False)
    # straw, mud, rubble, candles (offerings) at the doors
    for k in range(7):
        add(poi, "dr/straw_patch", r.uniform(-10, 10), r.uniform(-8, 11), r.uniform(0, 360), r.uniform(1.0, 1.6))
    add(poi, "dr/puddle_mud", 2.0, 13.8, 0.0, 1.3, check=False)
    add(poi, "dr/rubble", 5.5, -0.5, 30.0, 1.0)
    add(poi, "dr/rubble", -3.2, -0.2, 0.0, 1.0)
    for k in range(5):
        add(poi, "fp/candle-1", -1.2 + 0.6 * k, 0.7 + 0.12 * (k % 2), 0.0, 1.4, check=False, flags=FLOAT, y=0.17)
    add(poi, "dr/stain_1", 0.0, 0.9, 0.0, 1.0, check=False)
    # firewood and a bench at the yard gate, nettles along the fence outside
    add(poi, "fp/bench", -5.2, 13.2, 0.0)
    add(poi, "dr/firewood_stack", 9.0, 13.6, 180.0)
    for k in range(18):
        add(poi, "dr/nettles" if k % 2 else r.choice(WEEDS), r.uniform(-12, 12), r.choice([12.7, 13.0]), r.uniform(0, 360), r.uniform(0.7, 1.1))


# ---------------------------------------------------------------------------------------------------- smith, herbalist, inn
def dress_smith():
    poi = "poi_smith"
    r = random.Random(13)
    # inside: coal, a quench barrel with its bucket, sacks of charcoal, chain, tongs on the floor, soot-dark stain
    add(poi, "dr/coal_heap", -0.4, -6.2, 0.0, 1.0, flags=INDOOR, y=0.12)
    add(poi, "fp/barrel", 2.0, -6.0, 0.0, 1.0, flags=INDOOR, y=0.1)
    add(poi, "fp/bucket-metal", 1.0, -2.6, 0.0, 1.0, flags=INDOOR, y=0.1)
    add(poi, "dr/sacks", -2.4, -3.9, 30.0, 1.0, flags=INDOOR, y=0.1)
    add(poi, "fp/chain-coil", 2.2, -1.8, 10.0, 1.0, flags=INDOOR, y=0.12)
    add(poi, "dr/stain_2", 0.9, -3.8, 0.0, 1.0, flags=INDOOR | FLOAT, y=0.13)
    add(poi, "dr/stain_1", -1.0, -4.8, 40.0, 1.2, flags=INDOOR | FLOAT, y=0.13)
    add(poi, "dr/droppings", 2.6, -6.6, 0.0, 1.0, flags=INDOOR | FLOAT, y=0.13)
    add(poi, "fp/pickaxe-bronze", 3.1, -5.6, 90.0, 1.0, flags=INDOOR, y=1.5, pitch=0, roll=0) if False else None
    # the sign on the left post
    add(poi, "dr/sign_smith", -3.25, -0.9, 0.0, 1.25, y=2.75, flags=FLOAT, check=False)
    # yard
    add(poi, "dr/log_pile", -5.8, 3.2, 12.0, 1.0)
    add(poi, "dr/firewood_stack_big", 5.2, -3.0, 90.0, 1.0)
    add(poi, "dr/trough", 5.0, 3.0, 80.0, 1.0)
    add(poi, "dr/coal_heap", -4.0, 2.4, 0.0, 1.3)
    add(poi, "dr/sacks", -4.6, 3.6, 70.0, 1.0)
    add(poi, "dr/wheelbarrow", 4.0, 5.0, 130.0, 1.0)
    add(poi, "fp/anvil", 3.8, 1.2, 20.0, 1.1, y=0.0)
    add(poi, "dr/plank_stack", -5.5, -2.5, 90.0, 1.0)
    add(poi, "dr/rubble", 3.0, 6.5, 0.0, 1.2)
    add(poi, "dr/puddle_mud", -1.0, 4.2, 0.0, 1.6, ignore_nogo=True)
    add(poi, "dr/puddle_mud", 2.0, 3.6, 0.0, 1.1, ignore_nogo=True)
    for k in range(14):
        add(poi, "dr/straw_patch" if k % 2 else "dr/droppings", r.uniform(-7, 7), r.uniform(1, 8), r.uniform(0, 360), r.uniform(1.0, 1.5))
    for k in range(5):
        add(poi, "sn/bush-common", r.choice([-8, 8]) + r.uniform(-1, 1), r.uniform(-8, 6), r.uniform(0, 360), r.uniform(0.7, 1.1))
    add(poi, "sn/common-tree-4", -9.5, -6.0, 0.0, 1.4)


def dress_herbalist():
    poi = "poi_herbalist"
    r = random.Random(17)
    for sx in (-5.4, 5.4):
        add(poi, "dr/drying_rack", sx, -4.6, 0.0, 1.0)
    add(poi, "fp/barrel", -3.4, -8.0, 0.0, 1.0, own_foot=True)
    add(poi, "dr/sacks", 3.6, -6.0, 60.0, 1.0, own_foot=True)
    add(poi, "fp/farm-crate-carrot", -3.0, -6.2, 30.0, 1.4, own_foot=True)
    add(poi, "fp/vase-2", 3.0, -6.4, 0.0, 1.2, own_foot=True)
    add(poi, "fp/vase-4", 2.5, -6.2, 0.0, 1.4, own_foot=True)
    add(poi, "fp/pot-1", -2.4, -6.1, 0.0, 1.2, own_foot=True)
    add(poi, "fp/bucket-wooden-1", -6.8, 2.4, 0.0, 1.0)
    add(poi, "dr/puddle_mud", 0.0, 6.9, 0.0, 1.3, ignore_nogo=True)
    for k in range(10):
        add(poi, "sn/bush-common-flowers" if k % 3 == 0 else r.choice(["sn/flower-3-group", "sn/flower-4-group", "sn/plant-7-big"]),
            r.choice([-1, 1]) * r.uniform(8.6, 10.5), r.uniform(-6, 6), r.uniform(0, 360), r.uniform(0.5, 0.9))
    add(poi, "sn/common-tree-2", -9.0, -5.0, 0.0, 0.7)
    add(poi, "sn/common-tree-5", 9.5, 2.0, 0.0, 0.65)
    add(poi, "dr/firewood_stack", -4.6, -13.4, 180.0, 1.0, own_foot=True)
    add(poi, "dr/hurdle", 3.5, -14.4, 0.0, 1.0, own_foot=True)
    add(poi, "dr/laundry_line", 0.0, -16.0, 0.0, 1.0, own_foot=True)
    for z in (-9.0, -11.0):
        add(poi, "mk/prop-vine2", 3.05, z, 90.0, 1.0, y=2.7, flags=FLOAT, check=False)


def dress_inn_exterior():
    poi = "poi_inn"
    r = random.Random(19)
    add(poi, "dr/sign_inn", -0.4, 0.12, 0.0, 1.15, y=3.0, flags=FLOAT, check=False)
    add(poi, "fp/bench", -4.0, 0.5, 0.0, 1.0)
    add(poi, "fp/barrel", 4.75, -1.2, 0.0)
    add(poi, "fp/barrel", 4.7, -2.0, 50.0)
    add(poi, "fp/crate-wooden", 4.9, -3.0, 10.0, 0.9)
    add(poi, "dr/firewood_stack_big", 4.2, -5.8, 90.0, 1.0)
    add(poi, "dr/trough", 6.2, 1.2, 0.0, 1.0)
    add(poi, "dr/wheelbarrow", -7.4, 2.0, 70.0)
    add(poi, "dr/cart_broken", -9.0, -3.0, 80.0, 1.0)
    add(poi, "dr/straw_heap", -7.0, -6.0, 10.0, 1.3)
    add(poi, "gy/hay-bale", -5.3, 3.0, 20.0, 1.6)
    add(poi, "dr/sacks", 3.2, 2.6, 80.0, 1.0)
    add(poi, "dr/puddle_mud", -1.2, 2.4, 20.0, 1.5, ignore_nogo=True)
    add(poi, "dr/puddle_mud", -3.6, 3.4, 0.0, 1.1)
    add(poi, "dr/puddle_mud", 2.8, 5.0, 0.0, 1.3)
    for k in range(18):
        add(poi, "dr/straw_patch", r.uniform(-9, 7), r.uniform(0.8, 8.5), r.uniform(0, 360), r.uniform(1.0, 1.6), ignore_nogo=False)
    for k in range(8):
        add(poi, "dr/droppings" if k % 2 else "dr/crockery_shards", r.uniform(-6, 5), r.uniform(1.0, 5), r.uniform(0, 360), 1.2)
    for (x, z, key, sc) in [(-11.0, -1.0, "sn/common-tree-2", 1.3), (8.5, -7.0, "sn/common-tree-3", 1.15), (-3.0, -13.0, "sn/common-tree-5", 1.2)]:
        add(poi, key, x, z, r.uniform(0, 360), sc)
    for k in range(8):
        add(poi, r.choice(BUSHES + WEEDS), r.uniform(-8, 7), -8.9 - r.random() * 0.6, r.uniform(0, 360), r.uniform(0.5, 0.9))
    for z in (-2.5, -6.0):
        add(poi, "mk/prop-vine6", -6.05, z, 270.0, 1.0, y=3.6, flags=FLOAT, check=False)
    # hurdle fence of the backyard
    for k in range(-3, 3):
        add(poi, "dr/hurdle", k * 2.05 - 1.0, -10.5, 0.0, 1.0)


def dress_inn_interior():
    poi = "poi_inn"
    r = random.Random(23)
    FY, UY = 0.06, 3.0
    I = INDOOR

    def f(key, x, z, yaw=0.0, s=1.0, y=0.0, **kw):
        add(poi, key, x, z, yaw, s, y=y, flags=I | kw.pop("fl", 0), check=False, **kw)
    # ---- taproom (x -4..4, z -8..0, floor FY)
    for (x, z, sc) in [(-1.5, -1.0, 1.3), (-2.5, -2.2, 1.0), (-1.6, -3.9, 1.1), (1.4, -4.0, 1.0), (1.4, -6.2, 1.1), (2.4, -4.6, 1.0),
                       (-0.2, -2.6, 1.2), (0.4, -7.1, 1.0), (-3.3, -5.0, 1.0), (3.0, -2.0, 0.9), (-3.0, -0.8, 1.0), (0.8, -1.1, 0.9)]:
        f("dr/straw_floor", x, z, r.uniform(0, 360), sc, y=FY + 0.009, fl=FLOAT)
    f("dr/puddle_mud", -1.5, -0.7, 20.0, 0.6, y=FY + 0.012, fl=FLOAT)
    f("dr/puddle_mud", -2.3, -1.7, 90.0, 0.5, y=FY + 0.012, fl=FLOAT)
    f("dr/stain_2", 0.4, -4.1, 20.0, 1.1, y=FY + 0.012, fl=FLOAT)
    f("dr/stain_1", 2.4, -3.0, 0.0, 1.0, y=FY + 0.012, fl=FLOAT)
    f("dr/stain_1", -2.6, -4.6, 60.0, 1.2, y=FY + 0.012, fl=FLOAT)
    f("dr/stain_2", 1.1, -2.4, 80.0, 0.8, y=FY + 0.012, fl=FLOAT)
    f("dr/stain_1", -1.1, -3.6, 0.0, 0.7, y=FY + 0.83, fl=FLOAT)       # spilled ale on the table top
    f("dr/stain_2", 1.4, -5.1, 0.0, 0.6, y=FY + 0.83, fl=FLOAT)
    for (x, z) in [(-3.7, -7.6), (3.3, -7.7), (-3.9, -1.3), (3.8, -0.5), (0.2, -7.8), (-2.2, -7.8), (2.3, -7.8)]:
        f("dr/droppings", x, z, r.uniform(0, 360), 1.0, y=FY + 0.012, fl=FLOAT)
    for (x, z) in [(0.2, -4.2), (-2.7, -5.1), (2.2, -6.6), (-3.2, -2.8), (3.0, -1.6)]:
        f("dr/crockery_shards", x, z, r.uniform(0, 360), 1.0, y=FY + 0.012, fl=FLOAT)
    f("dr/firewood_stack", 3.84, -0.95, 270.0, 1.0, y=FY)
    f("dr/firewood_stack", 3.84, -7.1, 270.0, 1.0, y=FY, fl=0) if False else None
    f("dr/sacks", -3.3, -7.4, 15.0, 1.0, y=FY)
    f("dr/sack_one", -3.9, -6.6, 80.0, 1.0, y=FY)
    f("dr/inn_bucket", -3.6, -0.55, 0.0, 1.0, y=FY)
    f("dr/chamber_pot", -3.7, -1.5, 0.0, 1.0, y=FY)
    f("dr/wall_pegs", -2.3, -7.9, 0.0, 1.0, y=0.0)
    f("dr/wall_pegs", 1.4, 0.0 - 0.1, 180.0, 1.0, y=0.0)
    f("fp/rope-3", 3.3, -7.2, 30.0, 1.0, y=FY)
    # on the tables: tipped tankards, more tallow, a bone-plate
    f("dr/inn_mug", -1.0, -3.0, 40.0, 1.0, y=FY + 0.82, pitch=0.0, roll=90.0)
    f("dr/inn_mug", -2.2, -3.5, 10.0, 1.0, y=FY + 0.82)
    f("dr/inn_mug", 1.9, -5.7, 60.0, 1.0, y=FY + 0.82, roll=90.0)
    f("dr/inn_mug", 0.5, -5.1, 0.0, 1.0, y=FY + 0.82)
    f("dr/inn_table_plate", -1.2, -3.4, 0.0, 1.0, y=FY + 0.82)
    f("dr/tallow_stub", -2.1, -3.3, 0.0, 1.0, y=FY + 0.82)
    f("dr/tallow_stub", 0.6, -5.8, 0.0, 1.0, y=FY + 0.82)
    f("dr/inn_mug", -1.7, -2.3, 0.0, 1.0, y=FY + 0.54)     # on the bench
    f("fp/bottle-1", 1.0, -6.3, 0.0, 1.0, y=FY + 0.54, roll=85.0)
    # hanging herbs and garlic from the ceiling, a few strings of onions
    for (x, z) in [(-2.8, -1.2), (-0.6, -2.0), (2.0, -1.0), (-1.0, -7.3), (1.0, -7.4), (-3.3, -4.0)]:
        f("forged/hanging_bundles", x, z, 90.0 if x < 0 else 0.0, 0.8, y=UY - 0.12)
    # cobwebs in the corners and over the hearth
    for (x, z, yaw) in [(-3.9, -7.88, 0.0), (3.9, -7.88, 180.0), (-3.9, -0.12, 0.0), (3.9, -0.12, 180.0)]:
        f("dr/web_corner", x, z, yaw, 1.1, y=UY - 0.04)
    f("dr/web_corner", 3.88, -7.7, 90.0, 0.9, y=UY - 0.04)
    f("dr/web_corner", -3.9, -4.2, 270.0, 0.9, y=UY - 0.04)
    # ---- stair foot and landing
    f("dr/straw_floor", -4.6, -1.2, 40.0, 1.2, y=FY + 0.009, fl=FLOAT)
    f("dr/droppings", -5.5, -1.6, 0.0, 1.0, y=FY + 0.012, fl=FLOAT)
    f("dr/inn_bucket", -5.3, -0.7, 0.0, 1.0, y=FY)
    f("dr/web_corner", -5.9, -1.9, 270.0, 1.0, y=UY - 0.04)
    f("dr/straw_floor", -5.0, -6.9, 0.0, 1.0, y=UY + 0.009, fl=FLOAT)
    f("dr/droppings", -5.7, -7.5, 0.0, 1.0, y=UY + 0.012, fl=FLOAT)
    f("dr/web_corner", -5.9, -7.88, 0.0, 1.0, y=UY + 2.95)
    # ---- the player's room (x 0..4, z -6..0, floor UY)
    f("dr/straw_mattress", 2.75, -4.45, 0.0, 1.0, y=UY + 0.29)
    r2 = random.Random(231)          # R2-I: scattered straw under and around the bed, drifts against the walls (own stream: nothing above shifts)
    for (x, z, sc) in [(2.0, -3.6, 1.3), (3.45, -3.5, 1.1), (2.1, -5.3, 1.2), (3.5, -5.2, 1.0), (1.5, -4.5, 1.1), (2.75, -2.2, 1.0)]:
        f("dr/straw_floor", x + r2.uniform(-0.15, 0.15), z + r2.uniform(-0.15, 0.15), r2.uniform(0, 360), sc, y=UY + 0.009, fl=FLOAT)
    f("dr/straw_clump", 3.55, -5.55, 30.0, 0.9, y=UY)
    f("dr/straw_clump", 0.55, -3.1, 200.0, 0.7, y=UY)
    for (x, z, sc) in [(-3.4, -6.4, 1.2), (3.2, -7.0, 1.1), (-1.2, -0.5, 1.2)]:
        f("dr/straw_floor", x, z, r2.uniform(0, 360), sc, y=FY + 0.009, fl=FLOAT)
    f("dr/straw_clump", -3.5, -7.1, 60.0, 1.0, y=FY)
    f("dr/straw_clump", 3.3, -0.7, 250.0, 0.8, y=FY)
    for (x, z, yaw, sc) in [(2.75, -4.5, 0.0, 1.5), (2.75, -3.2, 20.0, 1.2), (1.6, -4.4, 80.0, 1.0), (3.6, -4.0, 10.0, 1.0), (0.8, -5.2, 0.0, 1.0), (3.2, -1.0, 40.0, 1.1)]:
        f("dr/straw_floor", x, z, yaw, sc, y=UY + 0.009, fl=FLOAT)
    f("dr/chamber_pot", 3.65, -2.6, 0.0, 1.0, y=UY)
    f("dr/droppings", 0.3, -0.4, 0.0, 1.0, y=UY + 0.012, fl=FLOAT)
    f("dr/droppings", 3.7, -5.7, 0.0, 1.0, y=UY + 0.012, fl=FLOAT)
    f("dr/droppings", 0.3, -5.7, 40.0, 1.0, y=UY + 0.012, fl=FLOAT)
    f("dr/crockery_shards", 1.4, -3.4, 0.0, 1.0, y=UY + 0.012, fl=FLOAT)
    f("dr/crockery_shards", 3.3, -5.6, 90.0, 1.0, y=UY + 0.012, fl=FLOAT)
    f("dr/stain_2", 1.1, -1.9, 0.0, 0.8, y=UY + 0.012, fl=FLOAT)
    f("dr/wall_pegs", 3.9, -1.5, 270.0, 1.0, y=UY)
    f("dr/tallow_stub", 1.6, -0.8, 0.0, 1.0, y=UY + 0.89)
    f("dr/stain_1", 1.7, -0.9, 0.0, 0.5, y=UY + 0.891, fl=FLOAT)
    f("dr/sack_one", 0.5, -0.45, 20.0, 1.0, y=UY)
    f("dr/inn_bucket", 3.55, -0.6, 0.0, 1.0, y=UY)
    for (x, z, yaw) in [(3.9, -5.85, 180.0), (0.12, -5.85, 0.0), (3.9, -0.12, 180.0), (0.12, -0.12, 0.0)]:
        f("dr/web_corner", x, z, yaw, 1.0, y=2 * UY - 0.04)
    f("forged/hanging_bundles", 1.0, -3.0, 0.0, 0.7, y=2 * UY - 0.12)
    # ---- corridor (z -8..-6) and the loft (x -6..0, z -6..0)
    for (x, z) in [(-1.0, -7.2), (1.5, -6.6), (3.2, -7.5), (-2.8, -6.8)]:
        f("dr/straw_floor", x, z, r.uniform(0, 360), 1.1, y=UY + 0.009, fl=FLOAT)
    f("dr/droppings", 2.0, -7.8, 0.0, 1.0, y=UY + 0.012, fl=FLOAT)
    f("dr/droppings", -3.0, -7.8, 0.0, 1.0, y=UY + 0.012, fl=FLOAT)
    f("dr/sacks", -1.0, -7.4, 60.0, 1.0, y=UY)
    f("dr/web_corner", 3.9, -7.85, 180.0, 1.0, y=2 * UY - 0.04)
    f("dr/web_corner", -3.9, -7.85, 0.0, 1.0, y=2 * UY - 0.04)
    for (x, z, sc) in [(-2.0, -3.0, 1.5), (-3.2, -1.8, 1.3), (-1.3, -4.4, 1.2), (-4.8, -4.8, 1.2)]:
        f("dr/straw_floor", x, z, r.uniform(0, 360), sc, y=UY + 0.009, fl=FLOAT)
    f("dr/straw_clump", -2.4, -4.4, 20.0, 1.2, y=UY)
    f("dr/sacks", -1.0, -1.4, 100.0, 1.0, y=UY)
    f("fp/rope-1", -3.0, -0.8, 10.0, 1.0, y=UY)
    f("dr/web_corner", -5.9, -0.12, 0.0, 1.0, y=2 * UY - 0.04)
    f("dr/web_corner", -0.1, -5.85, 0.0, 1.0, y=2 * UY - 0.04)
    f("dr/droppings", -5.7, -0.3, 0.0, 1.0, y=UY + 0.012, fl=FLOAT)


# ---------------------------------------------------------------------------------------------------- lanes and road
def lane_clutter():
    """Weeds, stones and bushes along both edges of every lane and of the village stretch of the south road."""
    r = random.Random(29)
    for rid, pts in ROAD_PTS.items():
        if rid in ("track_se", "track_west"):
            continue
        half = ROAD_HALF[rid]
        last = None
        acc = 0.0
        for i in range(1, len(pts)):
            seg = math.dist(pts[i - 1], pts[i])
            acc += seg
            if acc < 2.6:
                continue
            acc = 0.0
            x0, z0 = pts[i]
            if rid == "south_road" and z0 > 135.0:
                continue
            dx, dz = pts[i][0] - pts[i - 1][0], pts[i][1] - pts[i - 1][1]
            n = math.hypot(dx, dz) or 1.0
            nx, nz = -dz / n, dx / n
            for sgn in (-1, 1):
                off = half + 0.9 + r.random() * 1.9
                x, z = x0 + nx * off * sgn, z0 + nz * off * sgn
                roll = r.random()
                if roll < 0.12:
                    key, sc = r.choice(BUSHES), r.uniform(0.6, 1.1)
                elif roll < 0.3:
                    key, sc = r.choice(["sn/pebble-round-1", "sn/pebble-round-3", "sn/pebble-square-2", "sn/pebble-square-4"]), r.uniform(1.4, 2.4)
                elif roll < 0.38:
                    key, sc = "dr/nettles", r.uniform(0.9, 1.3)
                elif roll < 0.43:
                    key, sc = r.choice(["dr/stump_2", "dr/branch_pile", "dr/rubble"]), 1.0
                else:
                    key, sc = r.choice(WEEDS), r.uniform(0.45, 0.9)
                add("", key, x, z, r.uniform(0, 360), sc, road_extra=0.0)


def road_features():
    r = random.Random(31)
    pts = ROAD_PTS["south_road"]
    add_world = lambda key, z, off, yaw=0.0, s=1.0, **kw: add("", key, road_x_at(z) + off, z, yaw, s, road_extra=0.3, **kw)
    # milestones every ~90 m on the east edge, a wayside cart, woodpile and fallen logs
    for z, off in [(458.0, 4.4), (372.0, -4.6), (288.0, 4.4), (216.0, -4.6), (150.0, 4.4)]:
        add_world("dr/milestone", z, off, 90.0 if off > 0 else 270.0)
    add_world("dr/cart_broken", 396.0, -8.2, 285.0)
    add_world("dr/straw_heap", 392.0, -6.6, 10.0, 1.3)
    add_world("dr/firewood_stack_big", 322.0, 6.6, 270.0)
    add_world("dr/log_pile", 318.0, 9.0, 90.0)
    add_world("dr/stump_1", 326.0, 8.5, 0.0, 1.2)
    add_world("dr/fallen_log_1", 306.0, 8.0, 80.0, 1.2)
    add_world("dr/fallen_log_2", 440.0, -7.0, 100.0, 1.0)
    add_world("dr/branch_pile", 340.0, -6.0, 0.0, 1.5)
    add_world("fp/barrel", 245.0, 5.4, 0.0, 1.0); add_world("fp/barrel", 245.6, 6.0, 40.0, 1.0)
    add_world("dr/wheelbarrow", 238.0, -5.8, 160.0)
    # the field near the gate: fences along both sides of the road and a stile
    for side in (-1, 1):
        z = 124.0
        while z < 158.0:
            ox = side * 7.2
            add("", "mk/prop-wooden-fence-single", road_x_at(z) + ox, z + 1.0, 90.0, 1.0, road_extra=0.2)
            z += 2.06
    for z in (130.0, 142.0):
        add("", "dr/hurdle", road_x_at(z) + 12.0, z, 90.0, 1.0)
    add("", "dr/stile", road_x_at(146.0) - 7.2, 146.0, 90.0, 1.0)
    add("", "dr/garden_bed", road_x_at(134.0) + 9.5, 134.0, 90.0, 1.4)
    add("", "dr/garden_bed", road_x_at(140.0) + 9.5, 140.0, 90.0, 1.4)
    add("", "gy/hay-bale", road_x_at(150.0) + 9.0, 150.0, 20.0, 1.6)
    add("", "gy/hay-bale", road_x_at(151.0) + 9.6, 151.0, 80.0, 1.6)
    add("", "dr/straw_heap", road_x_at(148.0) + 10.5, 148.0, 0.0, 1.4)
    # the crossroads: ex-voto candles and offerings round the cross, fallen things, a cart, a woodpile. (CrossColumn untouched.)
    cx, cz = POIS["poi_crossroads"]["x"], POIS["poi_crossroads"]["z"]
    for k in range(7):
        a = k * 0.9 + 0.3
        add("", "fp/candle-1" if k % 2 else "dr/tallow_stub", cx + math.cos(a) * 1.7, cz + math.sin(a) * 1.7, 0.0, 1.5, y=0.1, flags=FLOAT, check=False)
    add("", "dr/rubble", cx + 1.0, cz + 2.0, 20.0, 1.3, check=False)
    add("", "dr/stain_2", cx + 0.4, cz + 1.4, 0.0, 1.0, check=False)
    add("", "dr/cart_broken", cx + 9.0, cz - 5.5, 40.0)
    add("", "dr/firewood_stack_big", cx - 9.5, cz - 6.0, 90.0)
    add("", "dr/fallen_log_1", cx - 8.0, cz + 7.0, 20.0, 1.3)
    add("", "dr/stump_1", cx + 7.0, cz + 8.5, 0.0, 1.3)
    add("", "dr/stump_1", cx - 6.0, cz + 3.0, 0.0, 1.0)
    add("", "dr/branch_pile", cx + 6.5, cz - 8.0, 30.0, 1.5)
    for k in range(12):
        a = r.uniform(0, 2 * math.pi)
        d = r.uniform(4.5, 9.5)
        add("", r.choice(["sn/bush-common", "sn/plant-1-big", "sn/flower-3-group", "dr/nettles", "sn/mushroom-common"]), cx + math.cos(a) * d, cz + math.sin(a) * d, r.uniform(0, 360), r.uniform(0.6, 1.1))
    # the gate: a woodpile and sacks inside, straw outside
    gx, gz = POIS["poi_gate"]["x"], POIS["poi_gate"]["z"]
    add("poi_gate", "dr/firewood_stack", 6.6, -0.4, 270.0)
    add("poi_gate", "dr/sacks", -6.0, 1.0, 20.0)
    add("poi_gate", "fp/barrel", -5.5, -0.8, 0.0)
    add("poi_gate", "dr/straw_patch", -3.0, 2.4, 0.0, 1.5)
    add("poi_gate", "dr/puddle_mud", 2.8, 3.2, 0.0, 1.8)
    # arrival: a cart and a milestone beside the start road
    ax, az = POIS["poi_arrival"]["x"], POIS["poi_arrival"]["z"]
    add("", "dr/milestone", ax + 4.6, az - 6.0, 90.0)
    add("", "dr/cart_broken", ax - 9.0, az + 4.0, 100.0)
    add("", "dr/stump_1", ax + 7.0, az + 3.0, 0.0, 1.2)
    add("", "dr/fallen_log_1", ax - 7.0, az - 8.0, 70.0, 1.3)


def lanes_between_plots():
    """Hurdle fences and kitchen-garden fragments between neighbouring plots, laundry lines, loose clusters."""
    r = random.Random(37)
    for pid in HOUSES:
        if pid in ("poi_herbalist",):
            continue
    # a few free-standing clusters at lane forks (woodpile + trough + hay): one per fork
    forks = [(22, 14), (-21, 4), (-1, 66), (-1, 88), (12, -33), (-12, -33), (22, -3), (44, 14), (-40, 20), (30, -8)]
    for k, (x, z) in enumerate(forks):
        kind = k % 4
        if kind == 0:
            add("", "dr/firewood_stack", x, z, r.uniform(0, 360)); add("", "dr/log_pile", x + 3.0, z + 1.0, r.uniform(0, 360))
        elif kind == 1:
            add("", "dr/trough", x, z, r.uniform(0, 360)); add("", "fp/bucket-wooden-1", x + 1.4, z, 0.0)
        elif kind == 2:
            add("", "gy/hay-bale", x, z, r.uniform(0, 360), 1.6); add("", "dr/straw_heap", x + 1.5, z + 0.6, 0.0, 1.2)
        else:
            add("", "fp/barrel", x, z, 0.0); add("", "dr/sacks", x + 1.4, z + 0.3, r.uniform(0, 360)); add("", "dr/wheelbarrow", x - 1.6, z, r.uniform(0, 360))


YARDS = {"poi_smith": (-8.5, -8.5, 8.5, 9.0), "poi_herbalist": (-9.5, -14.0, 9.5, 7.5), "poi_church": (-14.8, -16.5, 14.8, 13.5),
         "poi_inn": (-7.0, -9.0, 5.0, 4.5)}


def write_footprints():
    """World-space building footprints for the vegetation scatter (species with keepout "footprint")."""
    rects = []
    for pid, lst in FOOT.items():
        for (x0, z0, x1, z1) in lst:
            cx, cz = (x0 + x1) / 2, (z0 + z1) / 2
            wx, wz = to_world(pid, cx, cz)
            rects.append({"poi": pid, "x": round(wx, 2), "z": round(wz, 2), "hx": round((x1 - x0) / 2 + 0.6, 2), "hz": round((z1 - z0) / 2 + 0.6, 2), "yaw": POIS[pid].get("yaw", 0.0)})
    for pid, (x0, z0, x1, z1) in YARDS.items():
        cx, cz = (x0 + x1) / 2, (z0 + z1) / 2
        wx, wz = to_world(pid, cx, cz)
        rects.append({"poi": pid + "_yard", "x": round(wx, 2), "z": round(wz, 2), "hx": round((x1 - x0) / 2, 2), "hz": round((z1 - z0) / 2, 2), "yaw": POIS[pid].get("yaw", 0.0)})
    circles = [{"x": POIS["poi_square"]["x"], "z": POIS["poi_square"]["z"], "r": 23.0},
               {"x": POIS["poi_crossroads"]["x"], "z": POIS["poi_crossroads"]["z"], "r": 9.0},
               {"x": POIS["poi_arrival"]["x"], "z": POIS["poi_arrival"]["z"], "r": 10.0},
               {"x": POIS["poi_gate"]["x"], "z": POIS["poi_gate"]["z"], "r": 8.0}]
    with open(os.path.join(ROOT, "content_src", "world", "out", "footprints.json"), "w") as fh:
        json.dump({"_comment": "Generated by tools/world/author_dressing.py", "rects": rects, "circles": circles}, fh, separators=(",", ":"))


def drop_solids_on_roads():
    """Solid props (colliders) never stand within 0.6 m of a road edge, even those placed with check=False."""
    removed = 0
    for poi, items in groups.items():
        keep = []
        for it in items:
            m = meshes[it[0]]
            if m["solid"] and not (it[6] & INDOOR):
                wx, wz = (it[1], it[2]) if poi == "" else to_world(poi, it[1], it[2])
                if road_margin(wx, wz) < 0.6:
                    removed += 1
                    continue
            keep.append(it)
        groups[poi] = keep
    stats["added"] -= removed


def main():
    for i, pid in enumerate(HOUSES):
        if pid != "poi_herbalist":
            dress_house(pid, i)
    dress_square()
    dress_church()
    dress_smith()
    dress_herbalist()
    dress_inn_exterior()
    dress_inn_interior()
    lane_clutter()
    road_features()
    lanes_between_plots()
    drop_solids_on_roads()
    data = {"_comment": "Generated by tools/world/author_dressing.py. See src/world/dressing/dressing_field.gd for the layout.",
            "meshes": meshes,
            "groups": [{"poi": poi, "items": items} for poi, items in groups.items()]}
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    with open(OUT, "w") as fh:
        json.dump(data, fh, separators=(",", ":"))
    write_footprints()
    print("items=%d rejected=%d meshes=%d groups=%d bytes=%d" % (stats["added"], stats["rejected"], len(meshes), len(groups), os.path.getsize(OUT)))


if __name__ == "__main__":
    main()
