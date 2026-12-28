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
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
sys.path.insert(0, HERE)
import glb_bbox  # noqa: E402

OUT = os.path.join(ROOT, "content_src", "world", "out", "dressing.json")
INDOOR, SOLID, FLOAT = 1, 2, 4


def _thatched() -> dict:
    """The houses under thatch -> the width of their front in metres, read from the scripts that build them."""
    with open(os.path.join(HERE, "village_houses.gd"), encoding="utf-8") as f:
        table = f.read().split("const THATCHED", 1)[1].split("\n}", 1)[0]
    with open(os.path.join(HERE, "author_village.gd"), encoding="utf-8") as f:
        wide = {m[0]: int(m[1]) for m in re.findall(r'make\("(\w+)", (\d+),', f.read())}
    return {poi: wide[poi] for poi in re.findall(r'"(poi_\w+)"', table)}


THATCHED = _thatched()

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
    "dr/hurdle": dict(SMALL, end=70, solid=True, box=(2.0, 0.95, 0.12), r=0.0), "dr/laundry_line": dict(SMALL, end=70, r=0.0),
    "dr/garden_bed": dict(SMALL, end=50, r=0.0), "dr/wheelbarrow": dict(MID, solid=True, box=(1.3, 0.7, 0.6), r=0.7),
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
    "forged/hide_bed": dict(SMALL, end=26, shadow=True), "forged/hide_bench": dict(SMALL, end=26, shadow=True),      # tools/forge/furs
    "forged/hide_stool": dict(SMALL, end=26, shadow=True), "forged/hide_floor": dict(SMALL, end=26),
    "dr/hen_coop": dict(SMALL, end=60, solid=True, box=(1.6, 1.0, 0.9), r=0.7), "dr/midden": dict(SMALL, end=50, r=0.0),
    "dr/dirt_path": dict(TINY, end=40, flat=True), "dr/dirt_path_long": dict(TINY, end=40, flat=True),
    "dr/bean_poles": dict(SMALL, end=50, r=0.0), "dr/cabbage_rows": dict(SMALL, end=44, r=0.0),
    "dr/woodshed": dict(MID, end=80, solid=True, box=(2.9, 1.8, 1.3), r=1.2),
    # LOOK-3 and LOOK-7: branch fences, dry stone wall, sheds and fallen trunks (tools/forge/forge_village.py)
    "forged/wattle_fence_a": dict(SMALL, end=80, solid=True, box=(2.0, 1.15, 0.14), r=0.0),
    "forged/wattle_fence_b": dict(SMALL, end=80, solid=True, box=(2.0, 1.05, 0.14), r=0.0),
    "forged/wattle_fence_broken": dict(SMALL, end=80, solid=True, box=(2.0, 0.95, 0.14), r=0.0),
    "forged/wattle_fence_end": dict(SMALL, end=80, solid=True, box=(2.0, 1.05, 0.14), r=0.0),
    "forged/dry_wall_a": dict(MID, end=95, solid=True, box=(2.0, 1.1, 0.6), r=0.0),
    "forged/dry_wall_b": dict(MID, end=95, solid=True, box=(2.0, 1.0, 0.6), r=0.0),
    "forged/dry_wall_broken": dict(MID, end=95, solid=True, box=(2.0, 0.8, 0.6), r=0.0),
    "forged/dry_wall_end": dict(MID, end=95, solid=True, box=(2.0, 1.0, 0.6), r=0.0),
    "forged/shed_lean": dict(BIG, solid=True, box=(3.7, 2.2, 2.0), r=1.9),
    "forged/shed_byre": dict(BIG, solid=True, box=(4.5, 2.4, 2.7), r=2.4),
    # a fourth number in a box is where its middle lies along the model's X
    "forged/fallen_trunk_a": dict(BIG, end=110, solid=True, box=(9.8, 0.7, 0.6, -0.5), r=0.0),
    # trunk b rises from its root end: solid as far as it is below the chest, one walks under the rest
    "forged/fallen_trunk_b": dict(BIG, end=110, solid=True, box=(4.9, 1.3, 0.5, -1.65), r=0.0),
}
# The village's fences and walls are written as "dr/hurdle" and "dr/low_wall" below; each 2 m piece becomes one of these,
# picked by its place in the world, so that the same model rarely stands twice in a row.
FENCE_LOOKS = {
    "dr/hurdle": (("forged/wattle_fence_a", 0.45), ("forged/wattle_fence_b", 0.35), ("forged/wattle_fence_broken", 0.12), ("forged/wattle_fence_end", 0.08)),
    "dr/low_wall": (("forged/dry_wall_a", 0.46), ("forged/dry_wall_b", 0.42), ("forged/dry_wall_broken", 0.12)),
}


def fence_look(key, wx, wz):
    u = hash01(int(round(wx * 10.0)), int(round(wz * 10.0)), 77)
    for look, share in FENCE_LOOKS[key]:
        if u < share:
            return look
        u -= share
    return FENCE_LOOKS[key][0][0]
FLATS = {k for k, v in CLS.items() if v.get("flat")}
meshes = []
mesh_index = {}


def mesh_path(key):
    alias, piece = key.split("/", 1)
    if alias == "dr":
        return "res://scenes/world/props/dressing/%s.tscn" % piece
    if alias == "forged" and not piece.startswith(("wattle_", "dry_wall_", "shed_", "fallen_trunk_", "hide_b", "hide_s", "hide_fl")):
        return "res://scenes/props/forged/%s.tscn" % piece
    if alias == "forged":
        return "res://assets/forged/props/%s.glb" % piece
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
# The real footprints of the baked buildings (tools/world/report_footprints.tscn) and their door leaves (report_zones.tscn).
REAL_FEET = json.load(open(os.path.join(ROOT, "content_src/world/footprints.json")))["feet"]
DOORS = json.load(open(os.path.join(ROOT, "content_src/world/out/doors.json")))["doors"]
FOOT = {}
NOGO = {}   # poi -> list of local rects that stay free (doors, paths)
for pid, (w, d, fz, di) in HOUSES.items():
    ft = REAL_FEET[pid]
    FOOT[pid] = [(ft["x0"] - 0.3, ft["z0"] - 0.3, ft["x1"] + 0.3, ft["z1"] + 0.3)]
    dx = DOORS[pid][0][0]
    NOGO[pid] = [(dx - 1.5, DOORS[pid][0][1] - 0.3, dx + 1.5, DOORS[pid][0][1] + 3.8)]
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


DOOR_POINTS = []     # world (x, z) of every door leaf, filled below once to_world exists
for _pid, _lst in DOORS.items():
    for _d in _lst:
        DOOR_POINTS.append(to_world(_pid, _d[0], _d[1]))
DOOR_CLEAR = 2.0     # solid dressing keeps this far (plus its own half-size) from every door


for _poi, _x, _z in (("poi_inn", -1.4, 0.0), ("poi_church", 0.0, -0.3), ("poi_smith", 0.0, -0.2)):
    DOOR_POINTS.append(to_world(_poi, _x, _z))


def near_door(wx, wz, reach):
    return any(math.hypot(wx - dx, wz - dz) < DOOR_CLEAR + reach for (dx, dz) in DOOR_POINTS)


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


import array as _array
_HF = _array.array("f")
_HF.frombytes(open(os.path.join(ROOT, "content_src/world/out/height.r32"), "rb").read())
RELIEF_KEYS = {"dr/hurdle": 0.45, "dr/low_wall": 0.45, "dr/garden_bed": 0.4, "dr/cabbage_rows": 0.4, "dr/bean_poles": 0.5,
               "dr/hen_coop": 0.4, "dr/woodshed": 0.4, "dr/midden": 0.5, "forged/shed_lean": 0.5, "forged/shed_byre": 0.5}


def ground_h(x, z):
    """The game's HeightField.height_at: sample (i, j) at x = i - 512, the quad split along its anti-diagonal."""
    u = min(max(x + 512.0, 0.0), 1023.999)
    v = min(max(z + 512.0, 0.0), 1023.999)
    i, j = int(u), int(v)
    fu, fv = u - i, v - j
    a = _HF[j * 1025 + i]
    b = _HF[j * 1025 + i + 1]
    c = _HF[(j + 1) * 1025 + i]
    d = _HF[(j + 1) * 1025 + i + 1]
    if fu + fv <= 1.0:
        return a + (b - a) * fu + (c - a) * fv
    return d + (c - d) * (1.0 - fu) + (b - d) * (1.0 - fv)


FENCE_KEYS = ("dr/hurdle", "dr/low_wall")
FENCE_HALF = 1.0      # panels are 2 m long (local X)
FENCE_BURY = 0.02     # the base of a fitted panel sits this far under the ground at its ends


def fence_fit(wx, wz, yaw_total_deg, half=FENCE_HALF):
    """Roll (deg, about the panel's local Z) and y offset that lay a 2 m panel along the slope under it, so both ends meet
    the ground. The panel's local +X points along (cos yaw, -sin yaw) in world x, z (Godot rotation about Y)."""
    t = math.radians(yaw_total_deg)
    dx, dz = math.cos(t), -math.sin(t)
    reach = half
    for _ in range(3):
        ha = ground_h(wx - dx * reach, wz - dz * reach)
        hb = ground_h(wx + dx * reach, wz + dz * reach)
        roll = math.atan2(hb - ha, 2.0 * reach)
        reach = half * math.cos(roll)
    ly = (ha + hb) / 2.0 - ground_h(wx, wz) + 0.04 - FENCE_BURY    # 0.04: the game sinks every item that much
    return math.degrees(roll), ly


def too_steep(key, wx, wz):
    """True when a fence panel, bed or shed would float at one end and sink at the other (terraces and ditch risers)."""
    lim = RELIEF_KEYS.get(key)
    if lim is None:
        return False
    hs = [ground_h(wx + dx, wz + dz) for dx, dz in ((0, 0), (1, 0), (-1, 0), (0, 1), (0, -1), (.75, .75), (-.75, -.75), (.75, -.75), (-.75, .75))]
    return max(hs) - min(hs) > lim


# The ground's own shader draws the mud outdoors: the old flat discs lay over it as soft black blots that belonged to nothing (P3-87, P3-104).
# Indoors it draws none, so the taproom's spills stay. In the square and the churchyard the discs take no place either; elsewhere
# they still keep their place free, so nothing else moves into it.
POOLS_IN_GROUND = ("poi_square", "poi_church")

CHURCHYARD = (-14.6, -55.4, 14.6, -25.6)      # world x0, z0, x1, z1 inside the churchyard wall


def in_churchyard(wx, wz):
    return CHURCHYARD[0] <= wx <= CHURCHYARD[2] and CHURCHYARD[1] <= wz <= CHURCHYARD[3]


def add(poi, key, x, z, yaw=0.0, s=1.0, y=0.0, flags=0, pitch=0.0, roll=0.0, check=True, radius=None, road_extra=0.0, own_foot=False, **kw):
    """Adds one item at local (x, z) of `poi` ("" = world). Returns True if placed."""
    if key == "dr/puddle_mud" and poi in POOLS_IN_GROUND:
        return False
    is_fence = key in FENCE_KEYS
    if is_fence:
        key = fence_look(key, *((x, z) if poi == "" else to_world(poi, x, z)))
    c = CLS.get(key, SMALL)
    s = s * SCALE_MUL.get(key, 1.0)
    r = c.get("r", 0.0) * s if radius is None else radius
    if poi == "":
        wx, wz = x, z
    else:
        wx, wz = to_world(poi, x, z)
    if is_fence and poi.startswith("poi_square_row_") and in_churchyard(wx, wz):      # no house yard's fence runs among the graves
        stats["rejected"] += 1
        return False
    if is_fence and not (flags & INDOOR):
        # PM1-R3-W: a fence panel is pitched to follow the slope under it (stepped down a terrace riser), never dropped
        py = (POIS[poi].get("yaw", 0.0) if poi else 0.0) + yaw
        fr, fy = fence_fit(wx, wz, py)
        if abs(fr) > 40.0:
            stats["rejected"] += 1
            return False
        roll, y = fr, y + fy
    elif key.startswith("forged/fallen_trunk_"):
        roll, fy = fence_fit(wx, wz, (POIS[poi].get("yaw", 0.0) if poi else 0.0) + yaw, 3.4)      # it lies along the slope
        y += fy
    elif not (flags & INDOOR) and too_steep(key, wx, wz):
        stats["rejected"] += 1
        return False
    if check and not (flags & INDOOR):
        if blocked(wx, wz, r, own=poi, ignore_own_foot=own_foot, road_extra=road_extra, **kw):
            stats["rejected"] += 1
            return False
        if r > 0.25:
            for (ox, oz, orr) in placed.get("world", ()):
                if math.hypot(ox - wx, oz - wz) < r + orr:
                    stats["rejected"] += 1
                    return False
    if c.get("solid") and not (flags & INDOOR) and check:
        box = c.get("box", (0.0, 0.0, 0.0))
        if near_door(wx, wz, max(r, 0.5 * max(box[0], box[2])) * s):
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
    if r > 0.25 and not (flags & INDOOR):
        placed.setdefault("world", []).append((wx, wz, r))
    if key == "dr/puddle_mud" and not (flags & INDOOR):
        return False
    groups.setdefault(poi, []).append(item)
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


VILLAGE_TREES = []   # [species, wx, wz, yaw, scale] authored trees, consumed by the vegetation scatter
OUT_TREES = os.path.join(ROOT, "content_src", "world", "out", "village_trees.json")
GNARLED = ["gnarled-tree-1", "gnarled-tree-2", "gnarled-tree-3", "gnarled-tree-4", "gnarled-tree-5"]
PINES = ["pine-1", "pine-2", "pine-3", "pine-4", "pine-5"]
SNAGS = ["dead-tree-1", "dead-tree-2", "dead-tree-3", "dead-tree-4", "dead-tree-5"]
TREE_R = {"gnarled": 1.6, "orchard": 1.8, "pollard": 1.0, "pine": 1.1, "snag": 1.0}


def tree(poi, kind, x, z, rng, scale=None, check=True, radius=None):
    """Plants one authored tree at (x, z) local to `poi` ("" = world). kind: gnarled, orchard, pollard, pollard-bare, pine, snag."""
    wx, wz = (x, z) if poi == "" else to_world(poi, x, z)
    if kind == "gnarled":
        sp, sc = rng.choice(GNARLED), rng.uniform(0.34, 0.5)
    elif kind == "orchard":
        sp, sc = rng.choice(GNARLED), rng.uniform(0.19, 0.25)
    elif kind in ("pollard", "pollard-bare"):
        sp, sc = kind, rng.uniform(0.95, 1.35)
    elif kind == "pine":
        sp, sc = rng.choice(PINES), rng.uniform(0.8, 1.25)
    else:
        sp, sc = rng.choice(SNAGS), rng.uniform(0.75, 1.1)
    if scale:
        sc = scale
    rr = TREE_R.get(kind.split("-")[0], 1.2) * (sc if kind == "gnarled" else 1.0) if radius is None else radius
    if check:
        if blocked(wx, wz, rr * 0.6, ignore_nogo=False) or road_margin(wx, wz) < 2.1:
            stats["rejected"] += 1
            return False
        for (ox, oz, orr) in placed.get("world", ()):
            if math.hypot(ox - wx, oz - wz) < rr + orr:
                stats["rejected"] += 1
                return False
    placed.setdefault("world", []).append((wx, wz, rr))
    VILLAGE_TREES.append([sp, round(wx, 2), round(wz, 2), round(rng.uniform(0, 6.28), 3), round(sc, 3)])
    return True


def fence_line(poi, x0, z0, x1, z1, rng, key="dr/hurdle", gap_at=None):
    """A row of 2 m panels from (x0, z0) to (x1, z1) local to poi; `gap_at` (0..1) leaves a gate-wide gap."""
    length = math.hypot(x1 - x0, z1 - z0)
    n = max(1, int(length / 2.04))
    yaw = -math.degrees(math.atan2(z1 - z0, x1 - x0))
    for i in range(n):
        t = (i + 0.5) / n
        if gap_at is not None and abs(t - gap_at) < 0.9 / max(n, 1):
            continue
        add(poi, key, x0 + (x1 - x0) * t, z0 + (z1 - z0) * t, yaw + rng.uniform(-2, 2), 1.0, own_foot=True)


PLOT_KINDS = ["kitchen", "orchard", "husbandry", "kitchen", "husbandry", "orchard"]


def dress_house(poi, idx):
    """One plot per house: a fenced yard, a kitchen garden behind, a woodpile at the wall, a worn path from the door,
    and by the plot's kind an orchard, or hens and a midden. Fewer, placed items; weeds only where the garden meets the fence."""
    ft = REAL_FEET[poi]
    fz = DOORS[poi][0][1]
    cx = (ft["x0"] + ft["x1"]) / 2.0     # the baked building is not centred on its door: every x below is relative to cx
    w = ft["x1"] - ft["x0"] - 0.6
    d = fz - (ft["z0"] + 0.3)
    r = random.Random(sum(ord(ch) * (i + 3) for i, ch in enumerate(poi)))
    kind = PLOT_KINDS[idx % len(PLOT_KINDS)]
    side = 1 if r.random() < 0.5 else -1
    hw = w / 2
    door_x = DOORS[poi][0][0] - cx
    back = fz - d                        # z of the back wall
    _g = globals()
    _add, _tree, _fence = _g["add"], _g["tree"], _g["fence_line"]

    def add(p_, key_, x_, *a_, **k_):
        return _add(p_, key_, x_ + cx, *a_, **k_)

    def tree(p_, kind_, x_, *a_, **k_):
        return _tree(p_, kind_, x_ + cx, *a_, **k_)

    def fence_line(p_, x0_, z0_, x1_, z1_, *a_, **k_):
        return _fence(p_, x0_ + cx, z0_, x1_ + cx, z1_, *a_, **k_)
    fence_x = hw + 3.6
    depth = 8.5 if kind != "orchard" else 15.0
    zb = back - depth                    # the back fence
    zf = fz + 0.6                        # the front corners of the yard
    # --- the worn path from the door to the lane, tools at the wall, a sack
    add(poi, "dr/dirt_path", door_x, fz + 0.1, r.uniform(-6, 6), r.uniform(0.9, 1.15), own_foot=True, check=False)
    for dx in (-1.7, 1.7):
        x = door_x + dx
        if abs(x) < hw - 0.5 and r.random() < 0.6:
            add(poi, r.choice(TOOLS), x, fz + 0.2, 0.0, 1.0, own_foot=True, ignore_nogo=True)
    if r.random() < 0.5:
        add(poi, "dr/sack_one", door_x + 1.6 * (1 if r.random() < 0.5 else -1), fz + 0.45, r.uniform(0, 360), own_foot=True, ignore_nogo=True)
    # --- the fence: both sides and the back, the front left open, a gate gap at the back; low stone wall on some plots
    key = "dr/low_wall" if idx % 5 == 3 else "dr/hurdle"
    fence_line(poi, -fence_x, zf, -fence_x, zb, r, key)
    fence_line(poi, fence_x, zf, fence_x, zb, r, key)
    fence_line(poi, -fence_x, zb, fence_x, zb, r, key, gap_at=r.choice([0.25, 0.75]))
    for sx in (-1, 1):
        fence_line(poi, sx * fence_x, zf, sx * (hw + 1.2), zf, r, key)
    # --- woodpile against the side wall, sometimes a lean-to shed
    sx = side * (hw + 0.7)
    if r.random() < 0.4:
        add(poi, "dr/woodshed", side * (hw + 1.9), fz - 2.0, 90.0 * side + 90.0 * (1 if side < 0 else -1), 1.0, own_foot=True)
    else:
        add(poi, "dr/firewood_stack_big" if r.random() < 0.35 else "dr/firewood_stack", sx, fz - 1.4, 90.0 * side, 1.0, own_foot=True)
    # --- kitchen garden behind the house: beds, cabbage rows, bean poles, a stake or two
    gz = back - 2.2
    add(poi, "dr/garden_bed", -hw + 1.6, gz, 0.0, 1.0, own_foot=True)
    add(poi, "dr/garden_bed", -hw + 4.4, gz, 0.0, 1.0, own_foot=True)
    add(poi, "dr/cabbage_rows", hw - 1.0 - 0.4, gz - 2.6, 0.0, 1.0, own_foot=True)
    add(poi, "dr/bean_poles", -hw + 2.2, gz - 2.6, r.uniform(-8, 8), 1.0, own_foot=True)
    if r.random() < 0.5:
        add(poi, "dr/laundry_line", side * 1.0, gz - 4.6, 0.0, 1.0, own_foot=True)
    # --- by kind
    if kind == "husbandry":
        add(poi, "dr/hen_coop", -side * (hw + 1.6), fz - 1.8, 90.0 * -side, 1.0, own_foot=True)
        for k in range(3):
            add(poi, "dr/droppings" if k else "dr/straw_patch", -side * (hw + 1.6) + r.uniform(-0.8, 0.8), fz - 0.5 + r.uniform(-0.4, 0.8), r.uniform(0, 360), r.uniform(0.9, 1.3), own_foot=True)
        add(poi, "dr/midden", side * (hw + 2.0), zb + 2.0, r.uniform(0, 360), r.uniform(0.9, 1.2), own_foot=True)
        add(poi, r.choice(["dr/trough", "dr/wheelbarrow", "gy/hay-bale"]), -side * (hw + 1.8), back + 0.6, r.uniform(0, 360), own_foot=True)
    elif kind == "orchard":
        # two staggered rows of old fruit trees behind the garden
        for row in range(2):
            for col in range(3):
                tx = -hw + 1.0 + col * 4.6 + (2.3 if row else 0.0) + r.uniform(-0.6, 0.6)
                tz = back - 8.2 - row * 4.2 + r.uniform(-0.5, 0.5)
                tree(poi, "orchard", tx, tz, r)
        add(poi, "dr/straw_patch", 0.0, back - 9.0, r.uniform(0, 360), 1.3, own_foot=True)
    else:
        add(poi, "dr/midden", -side * (hw + 2.2), zb + 2.0, r.uniform(0, 360), 1.0, own_foot=True)
        add(poi, "fp/barrel", side * (hw + 1.0), back + 0.5, 0.0, 1.0, own_foot=True)
        add(poi, "fp/bucket-wooden-1", side * (hw + 1.0) + 0.7, back + 0.9, 0.0, 1.0, own_foot=True)
    # --- trees: a pair or a small grove at one back corner, a pollard at a front corner of some plots
    corner = side * (fence_x + 2.2)
    roll = r.random()
    if roll < 0.35:
        tree(poi, "pine", corner, zb + 1.0, r); tree(poi, "snag", corner + side * 2.6, zb + 3.2, r)
    elif roll < 0.6:
        tree(poi, "gnarled", corner, zb + 2.5, r); tree(poi, "pine", corner + side * 3.0, zb + 0.5, r)
    elif roll < 0.8:
        tree(poi, "snag", corner, zb + 2.0, r); tree(poi, "snag", corner - side * 0.6, zb + 5.0, r, scale=0.8)
    if r.random() < 0.45:
        tree(poi, r.choice(["pollard", "pollard-bare"]), -side * (fence_x + 1.0), fz + 2.0, r)
    # --- bushes only where they have a reason: the two fence corners at the lane
    for sgn in (-1, 1):
        if r.random() < 0.6:
            add(poi, r.choice(BUSHES), sgn * (fence_x - 0.7), zf - 0.6, r.uniform(0, 360), r.uniform(0.55, 0.85), own_foot=True)
    for k in range(3):                  # a few weeds at the wall foot, in a bunch
        add(poi, r.choice(WEEDS), door_x + 2.6 * side + r.uniform(-0.5, 0.5), fz + 0.5 + r.random() * 0.2, r.uniform(0, 360), r.uniform(0.4, 0.65), own_foot=True, ignore_nogo=True)
    add(poi, "dr/puddle_mud", door_x + r.uniform(-0.8, 0.8) + 1.4 * side, fz + 3.0 + r.random(), r.uniform(0, 360), r.uniform(0.7, 1.2), own_foot=True, ignore_nogo=True)
    # --- vines up the walls
    half = THATCHED.get(poi, 0) / 2.0    # low thatch has no verge for a vine to follow: flat ones on the wall itself, under the eave
    if r.random() < 0.7:
        vine = r.choice(["mk/prop-vine1", "mk/prop-vine2", "mk/prop-vine4"])
        x = -side * (hw * 0.4)
        if half:
            x = max(-half + 0.85, min(half - 0.95, x + cx)) - cx
        add(poi, vine, x, fz + 0.06, 0.0, 1.0, y=2.8, flags=FLOAT, own_foot=True, ignore_nogo=True, check=False)
    if r.random() < 0.5:
        vine = r.choice(["mk/prop-vine5", "mk/prop-vine6"])
        if half:
            flat = "mk/prop-vine1" if vine == "mk/prop-vine5" else "mk/prop-vine2"
            _add(poi, flat, side * (half + 0.06), fz - d * 0.5, 90.0 * side, 1.0, y=2.5, flags=FLOAT, check=False)
        else:
            add(poi, vine, side * (hw + 0.05), fz - d * 0.5, -90.0 * side, 1.0, y=2.6, flags=FLOAT, check=False)   # PM1-R5-F: the ivy hung inside the wall


# ---------------------------------------------------------------------------------------------------- the square
STALLS = [(-9.5, -7.0, 25), (9.0, -8.0, -20), (-12.0, 1.8, 80), (12.8, 0.5, -85), (6.5, -12.5, 10), (-15.5, -9.5, 55),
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
    # under the hides (HIDES in author_village.gd): trodden mud, and a bucket where the first skin is scraped
    rh = random.Random(8)
    for x, z in ((-6.4, -7.4), (11.9, -7.2), (-12.9, -1.5), (4.3, -11.3), (13.7, -2.6), (-7.4, -14.7), (-13.7, -5.7)):
        add(poi, "dr/puddle_mud", x + rh.uniform(-0.3, 0.3), z + 0.5, rh.uniform(0, 360), rh.uniform(0.8, 1.15), check=False)
    add(poi, "fp/bucket-wooden-1", -5.3, -8.2, 70, 1.0, check=False)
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
    for c in range(6):                       # a handful of weedy corners instead of an even sprinkle
        ca = r.uniform(0, 2 * math.pi)
        for k in range(5):
            a = ca + r.uniform(-0.12, 0.12)
            rad = r.uniform(18.8, 21.5)
            x, z = math.cos(a) * rad, math.sin(a) * rad
            add(poi, r.choice(WEEDS + ["sn/pebble-round-1", "dr/nettles"]), x, z, r.uniform(0, 360), r.uniform(0.4, 0.75))
    # the square's old trees: a lime pollard by the well side and a gnarled pair at the north-west corner
    tree(poi, "pollard", -21.5, 7.5, r); tree(poi, "pollard", 22.0, -6.0, r); tree(poi, "gnarled", -24.0, -9.0, r, scale=0.4)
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
    # graves (content_src/world/graves.json, shared with author_village.gd): weeds, puddles between the rows
    for row in range(5):        # the draws of the former stone rows: trees, straw and weeds below stay as they were approved
        for col in range(9):
            sx, sz = -11.0 + 2.6 * col + 0.5 * hash01(row, col, 1), 10.0 - 2.4 * row + 0.5 * hash01(row, col, 2)
            if not (abs(sx) < 2.2 or hash01(row, col, 3) < 0.35 or (-9.0 < sx < 9.0 and sz < 0.0)) and r.random() < 0.4:
                r.choice((0, 1, 2)), r.uniform(0, 1), r.uniform(0, 1)
    rg = random.Random(39)
    yard = json.load(open(os.path.join(ROOT, "content_src/world/graves.json")))
    for g in yard["graves"]:
        if rg.random() < 0.35:
            add(poi, rg.choice(["dr/nettles", "sn/plant-1", "dr/nettles"]), g["x"] + rg.choice([-0.55, 0.55]), g["z"] - 0.2, rg.uniform(0, 360), rg.uniform(0.4, 0.7), check=False)
    for x, z, sc in ((-4.6, 3.6, 1.7), (-9.6, 7.9, 1.3), (-3.2, 8.2, 1.2), (4.2, 1.4, 1.6), (7.6, 3.7, 1.3), (10.4, 5.8, 1.5), (4.6, 5.9, 1.1), (9.0, -3.9, 1.6),
                     (6.3, -6.6, 1.2), (-6.6, -1.6, 1.5), (0.9, 6.6, 1.2), (-0.8, 2.6, 1.0), (6.0, 10.9, 1.3)):
        add(poi, "dr/puddle_mud", x, z, rg.uniform(0, 360), sc, check=False)
    # the low stone wall behind and beside the fence, and lime trees
    for k in range(12):
        add(poi, "dr/low_wall", -14.8, 11.0 - 2.0 * k - 1.0, 90.0, 1.0, check=False)
        add(poi, "dr/low_wall", 14.8, 11.0 - 2.0 * k - 1.0, 90.0, 1.0, check=False)
    for k in range(15):                      # behind the nave, from one side wall to the other (LOOK-3)
        add(poi, "dr/low_wall", -14.0 + 2.0 * k, -17.2, 0.0, 1.0, check=False)
    for k in range(2):
        add(poi, "dr/low_wall", -14.8, -14.0 - 2.0 * k, 90.0, 1.0, check=False)
        add(poi, "dr/low_wall", 14.8, -14.0 - 2.0 * k, 90.0, 1.0, check=False)
    # old trees at the churchyard: a gnarled yew-like pair west, a lime (pollard) and a snag east, a grove of pines behind
    tree(poi, "gnarled", -16.8, 9.0, r, scale=0.52, check=False); tree(poi, "pollard", -15.8, 5.2, r, check=False)
    tree(poi, "gnarled", 16.5, 7.0, r, scale=0.46, check=False); tree(poi, "snag", 17.5, 3.5, r, check=False)
    tree(poi, "pine", -17.0, -8.0, r, check=False); tree(poi, "pine", -18.5, -11.0, r, check=False); tree(poi, "snag", -15.0, -12.0, r, check=False)
    tree(poi, "pollard", 16.0, -9.5, r, check=False); tree(poi, "pine", 18.0, -12.5, r, check=False)
    tree(poi, "pine", -5.0, -19.0, r, check=False); tree(poi, "pine", -2.5, -21.0, r, check=False); tree(poi, "snag", 3.0, -19.5, r, check=False)
    # ivy on the nave walls and the tower
    for z in (-3.0, -7.0, -11.5):
        add(poi, "mk/prop-vine6", 4.35, z, 90.0, 1.0, y=3.4, flags=FLOAT, check=False)
        if z < -4.0:   # the first bay of the north wall is where the tower meets the nave: ivy there hangs inside the tower
            add(poi, "mk/prop-vine5", -4.35, z - 1.5, 270.0, 1.0, y=3.3, flags=FLOAT, check=False)
    # the bell tower has no ledge for a vine that bends over one: flat ones, on the stone itself
    add(poi, "mk/prop-vine1", -6.0, -5.08, 180.0, 1.2, y=3.2, flags=FLOAT, check=False)
    add(poi, "mk/prop-vine2", -8.12, -3.4, 270.0, 1.2, y=4.4, flags=FLOAT, check=False)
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
    tree(poi, "pine", -9.5, -6.0, r); tree(poi, "snag", -11.5, -4.0, r); tree(poi, "pollard-bare", 9.5, 7.5, r)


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
    tree(poi, "gnarled", -9.5, -6.0, r, scale=0.36); tree(poi, "pollard", -8.0, -3.0, r)
    tree(poi, "pollard-bare", 9.8, 3.0, r)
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
    tree(poi, "gnarled", -11.0, -1.0, r, scale=0.42); tree(poi, "pine", -13.0, -3.5, r)
    tree(poi, "pollard", 8.5, 5.0, r); tree(poi, "snag", 9.0, -7.0, r); tree(poi, "pine", -3.0, -13.0, r); tree(poi, "pine", -0.5, -14.5, r)
    for k in range(8):
        add(poi, r.choice(BUSHES + WEEDS), r.uniform(-8, 7), -8.9 - r.random() * 0.6, r.uniform(0, 360), r.uniform(0.5, 0.9))
    for z in (-2.5, -6.0):
        add(poi, "mk/prop-vine6", -6.5, z, 270.0, 1.0, y=3.6, flags=FLOAT, check=False)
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
    # shaggy hides, each fallen over just this piece of furniture (tools/forge/furs/build.py): where nobody sits, and by the fire
    f("forged/hide_bench", 1.2, -4.5, 0.0, 1.0, y=FY)
    f("forged/hide_bench", -1.25, -4.2, 180.0, 1.0, y=FY)
    f("forged/hide_stool", 2.2, -1.5, -20.0, 1.0, y=FY)
    f("forged/hide_floor", 2.0, -2.95, 70.0, 1.0, y=FY + 0.015, fl=FLOAT)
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
    f("forged/hide_bed", 2.75, -4.45, 0.0, 1.0, y=UY + 0.29)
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
            if acc < 3.2:
                continue
            acc = 0.0
            # clumps: a stretch of verge carries weeds and stones, the next one is clean
            if hash01(int(pts[i][0] // 9), int(pts[i][1] // 9), 41) < 0.45:
                continue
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
    add_world("dr/cart_broken", 396.5, -9.0, 285.0)      # between the tall pines, no trunk in it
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
            add("", "dr/hurdle", road_x_at(z) + ox, z + 1.0, 90.0, 1.0, road_extra=0.2)      # LOOK-7: a dark branch fence before the field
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
    # the wayside cross stands at local (4.2, -4.2) (poi_crossroads.tscn): the ex-voto candles at its foot, on the side facing the ruts
    kx, kz = cx + 4.2, cz - 4.2
    for k in range(7):
        a = math.radians(15 + k * 22.0)
        add("", "fp/candle-1" if k % 2 else "dr/tallow_stub", kx + math.cos(a) * 1.05, kz + math.sin(a) * 1.05, 0.0, 1.5, y=0.1, flags=FLOAT, check=False)
    add("", "dr/stain_2", kx + 0.2, kz + 0.9, 0.0, 0.9, check=False)
    add("", "dr/rubble", cx + 8.0, cz + 6.5, 20.0, 1.3)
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


# LOOK-3: low sheds and branch fences between the row houses and the lanes, so that the square closes in. (x, z, yaw, model);
# a shed's open side looks along its local +z. None may lie on an enemy's way out of the square (test_village_closing.gd).
SQUARE_SHEDS = [(-17.0, 5.5, 108.0, "forged/shed_byre"), (-33.5, -5.0, 85.0, "forged/shed_lean"), (-22.6, -15.0, 53.0, "forged/shed_lean"),
                (22.5, -10.5, -65.0, "forged/shed_byre")]
# from (x, z) to (x, z), in the gaps between a shed and the next yard or lane
SQUARE_FENCES = [(-24.4, -12.0, -28.6, -10.6), (24.0, -9.8, 30.0, -9.6)]


def close_the_square():
    for x, z, yaw, key in SQUARE_SHEDS:
        if not add("", key, x, z, yaw):
            print("no room for", key, x, z)
    r = random.Random(43)
    for x0, z0, x1, z1 in SQUARE_FENCES:
        fence_line("", x0, z0, x1, z1, r)


# LOOK-7: fallen trunks and roots that frame the ways into the wood at night: (x, z, model). The way to the cave has no
# road and winds up a steep slope: past the old graveyard at (-20, -150), then over the shoulder at z -350.
TRUNKS = [(-20.0, -78.0, "a"), (-23.0, -97.0, "b"), (-5.0, -136.0, "a"), (-14.0, -146.0, "b"), (-27.0, -158.0, "a"), (-34.0, -346.0, "a"),
          (-10.0, -372.0, "b"), (5.0, -389.0, "a"), (57.0, 214.5, "a"), (109.5, 220.6, "b"), (156.5, 235.0, "a")]


def fallen_trunks():
    r = random.Random(47)
    for x, z, kind in TRUNKS:
        # a trunk comes to rest across the slope: the turn with the least roll, one of its two ends at random
        yaw = min(range(0, 180, 5), key=lambda a: abs(fence_fit(x, z, a, 3.4)[0])) + r.choice([0.0, 180.0]) + r.uniform(-4.0, 4.0)
        if not add("", "forged/fallen_trunk_" + kind, x, z, yaw, r.uniform(0.92, 1.08)):
            print("no room for a trunk", x, z)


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


KEPT_FREE_MARGIN = 0.9                      # metres: half a mound or puddle
YARD_INSIDE = (-13.3, -10.2, 13.3, 12.3)    # inside the iron fence, in the frame of poi_church


def drop_solids_among_the_graves():
    """The garden fences of the neighbouring plots end at the churchyard: no hurdle runs over the graves (MOOD-9)."""
    x0, z0, x1, z1 = YARD_INSIDE
    for poi, items in groups.items():
        if poi == "poi_church":
            continue
        keep = []
        for it in items:
            wx, wz = (it[1], it[2]) if poi == "" else to_world(poi, it[1], it[2])
            lx, lz = to_local("poi_church", wx, wz)
            if x0 < lx < x1 and z0 < lz < z1 and meshes[it[0]]["solid"]:
                stats["added"] -= 1
                continue
            keep.append(it)
        groups[poi] = keep


def clear_the_burial_place():
    """Nothing lies on the place of graves.json where the people of a burial stand, or reaches into it."""
    free = json.load(open(os.path.join(ROOT, "content_src/world/graves.json")))["kept_free"]
    for poi, items in groups.items():
        keep = []
        for it in items:
            wx, wz = (it[1], it[2]) if poi == "" else to_world(poi, it[1], it[2])
            lx, lz = to_local("poi_church", wx, wz)
            if it[3] < 2.0 and any(x0 - KEPT_FREE_MARGIN < lx < x1 + KEPT_FREE_MARGIN and z0 - KEPT_FREE_MARGIN < lz < z1 + KEPT_FREE_MARGIN for x0, z0, x1, z1 in free):
                stats["added"] -= 1
                continue
            keep.append(it)
        groups[poi] = keep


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


def leave_out_kit_vines():
    """The ivy is grown on each wall by itself now (content_src/world/ivy.json, tools/forge/build_ivy.py). The kit's vines are still dealt
    above, so that every random number after them, and with it every other prop, stays as it is; here they go."""
    kept = [i for i, m in enumerate(meshes) if "prop-vine" not in m["path"]]
    new = {old: i for i, old in enumerate(kept)}
    for items in groups.values():
        stats["added"] -= sum(it[0] not in new for it in items)
        items[:] = [[new[it[0]]] + it[1:] for it in items if it[0] in new]
    meshes[:] = [meshes[i] for i in kept]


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
    close_the_square()
    fallen_trunks()
    drop_solids_on_roads()
    drop_solids_among_the_graves()
    clear_the_burial_place()
    leave_out_kit_vines()
    data = {"_comment": "Generated by tools/world/author_dressing.py. See src/world/dressing/dressing_field.gd for the layout.",
            "meshes": meshes,
            "groups": [{"poi": poi, "items": items} for poi, items in groups.items()]}
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    with open(OUT, "w") as fh:
        json.dump(data, fh, separators=(",", ":"))
    write_footprints()
    with open(OUT_TREES, "w") as fh:
        json.dump({"_comment": "Generated by tools/world/author_dressing.py: authored village trees [species, x, z, yaw, scale]", "trees": VILLAGE_TREES}, fh, separators=(",", ":"))
    print("authored trees=%d" % len(VILLAGE_TREES))
    print("items=%d rejected=%d meshes=%d groups=%d bytes=%d" % (stats["added"], stats["rejected"], len(meshes), len(groups), os.path.getsize(OUT)))


if __name__ == "__main__":
    main()
