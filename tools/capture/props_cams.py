"""P3-99: writes tools/capture/props_cams.json, the cameras of the small village props for r4r_tour: eyes at 1.7 m, a few metres off.
The eye goes to the clearest side of the prop: no house, no solid prop and no tree between them. Run: python tools/capture/props_cams.py"""
import json
import math
import os

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
EYE = 1.7
# view, prop, place, which of them, distance, height looked at, sides it may be seen from (degrees from its own front), lights
VIEWS = [
    ("square_firewood", "firewood_stack", "poi_square", 0, 3.0, 0.45, range(-60, 61, 20), ("noon", "lantern")),
    ("square_trough", "trough", "poi_square", 0, 3.0, 0.5, range(0, 360, 20), ("noon",)),
    ("smithy_coal", "coal_heap", "poi_smith", 0, 2.4, 0.15, range(-60, 61, 20), ("noon", "lantern")),
    ("smithy_yard", "log_pile", "poi_smith", 0, 4.0, 0.4, range(0, 360, 20), ("noon",)),
    ("smithy_sign", "sign_smith", "poi_smith", 0, 4.0, 2.4, range(-60, 61, 20), ("noon",)),
    ("house_garden", "garden_bed", "poi_house_3", 0, 3.4, 0.2, range(0, 360, 20), ("noon", "lantern")),
    ("house_cabbage", "cabbage_rows", "poi_house_3", 0, 3.6, 0.2, range(0, 360, 20), ("noon",)),
    ("house_laundry", "laundry_line", "poi_house_3", 0, 4.4, 1.2, (*range(-40, 41, 20), *range(140, 221, 20)), ("noon",)),
    ("house_woodshed", "woodshed", "poi_house_2", 0, 3.0, 0.8, range(-40, 41, 20), ("noon",)),
    ("inn_cart", "cart_broken", "poi_inn", 0, 4.0, 0.5, range(0, 360, 20), ("noon",)),
    ("wood_log", "fallen_log_1", "wood", 0, 3.4, 0.35, range(0, 360, 20), ("noon", "lantern")),
    ("church_pollard", "pollard", "wood", 0, 5.0, 1.9, range(0, 360, 20), ("noon",)),
]
OPEN_HOUSE = "poi_smith"      # its forge is an open shed: one may stand inside its footprint
SLIM = ("nettles", "bush", "fern", "flower", "mushroom", "pebble", "plant", "branch")      # plants one looks over


def load(path: str) -> dict:
    with open(os.path.join(ROOT, path), encoding="utf-8") as fh:
        return json.load(fh)


def turned(place: tuple, x: float, z: float) -> tuple:
    a = math.radians(place[2])
    return place[0] + x * math.cos(a) + z * math.sin(a), place[1] - x * math.sin(a) + z * math.cos(a)


def main() -> None:
    places = {p["id"]: (p["x"], p["z"], p.get("yaw", 0.0)) for p in load("content_src/world/pois.json")["pois"]}
    dressing, plants = load("content_src/world/out/dressing.json"), load("content_src/world/out/vegetation.json")
    found: dict = {}
    solid: list = []
    for group in dressing["groups"]:
        place = places.get(group["poi"], (0.0, 0.0, 0.0))
        for item in group["items"]:
            mesh = dressing["meshes"][item[0]]
            x, z = turned(place, item[1], item[2])
            found.setdefault((mesh["path"].split("/")[-1].rsplit(".", 1)[0], group["poi"]), []).append((x, z, place[2] + item[4]))
            if mesh["solid"]:
                solid.append((x, z, 0.9))
    for cell in plants["cells"]:
        d = cell["d"]
        for i in range(0, len(d), 6):
            name = plants["species"][int(d[i])]
            found.setdefault((name.replace("-", "_"), "wood"), []).append((d[i + 1], d[i + 3], math.degrees(d[i + 4])))
            if not name.startswith(SLIM):
                solid.append((d[i + 1], d[i + 3], 0.7))
    rects = load("content_src/world/out/footprints.json")["rects"]
    rects = [r for r in rects if r["poi"] != OPEN_HOUSE and not r["poi"].endswith("_yard")]

    def clear(x: float, z: float, own: tuple) -> float:
        near = 5.0
        for r in rects:
            a = math.radians(r["yaw"])
            dx, dz = x - r["x"], z - r["z"]
            lx, lz = dx * math.cos(a) - dz * math.sin(a), dx * math.sin(a) + dz * math.cos(a)
            near = min(near, max(abs(lx) - r["hx"], abs(lz) - r["hz"]))
        for sx, sz, wide in solid:
            if math.hypot(sx - own[0], sz - own[1]) > 1.3:
                near = min(near, math.hypot(x - sx, z - sz) - wide)
        return near

    cams = []
    for view, prop, place, which, away, high, sides, lights in VIEWS:
        spots = found[(prop, place)]
        if place == "wood":
            spots = sorted(spots, key=lambda s: math.hypot(s[0], s[1]))
        own = spots[which]
        best = None
        for side in sides:
            a = math.radians(own[2] + side)
            eye = (own[0] + math.sin(a) * away, own[1] + math.cos(a) * away)
            free = min(clear(own[0] + (eye[0] - own[0]) * t, own[1] + (eye[1] - own[1]) * t, own) for t in (0.4, 0.6, 0.8, 1.0))
            if best is None or free > best[0] + 0.05:
                best = (free, side, eye)
        print("%-16s side %4d, %.1f m free" % (view, best[1], best[0]))
        for light in lights:
            cams.append({"name": "%s__%s" % (view, light), "hour": 12 if light == "noon" else 23, "lantern": light == "lantern", "fov": 70, "agl": EYE,
                         "position": [round(best[2][0], 2), EYE, round(best[2][1], 2)], "look_at": [round(own[0], 2), high, round(own[1], 2)],
                         "weather": "clear", "frames": 20})
    for hour, light in ((12, "noon"), (23, "night")):                                # the approved square, as one walks up to it
        cams.append({"name": "square_wide__" + light, "hour": hour, "fov": 70, "agl": EYE, "position": [0.0, EYE, 14.0], "look_at": [-1.0, 0.2, -12.0],
                     "weather": "clear", "frames": 20})
    with open(os.path.join(ROOT, "tools/capture/props_cams.json"), "w", encoding="utf-8", newline="\n") as fh:
        json.dump(cams, fh, indent=1)
        fh.write("\n")
    print("%d pictures" % len(cams))


if __name__ == "__main__":
    main()
