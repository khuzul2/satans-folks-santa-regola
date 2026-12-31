"""Builds the things of the bench and of the first rite: python3 tools/forge/craft/craft.py [names]   (mortar fire vessels page candle hand; without names: all)
Writes assets/forged/craft/<thing>.glb with a report beside it, its sheet in assets/forged/textures/tex_craft_<sheet> and its material in
assets/forged/materials/craft. The scenes with the names the code knows are scenes/props/craft/*.tscn (scenes.py). Needs `pip install bpy scipy pillow`."""
import json
import sys
import time
from pathlib import Path

import numpy as np
from PIL import Image

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
sys.path.insert(0, str(HERE))
sys.path.insert(1, str(HERE.parent))
import look  # noqa: E402
import shapes as sh  # noqa: E402
from colour import Texels  # noqa: E402
from glb import Glb, tangents  # noqa: E402
from lantern import lay_out, sharpness  # noqa: E402
from sheet import Mesh, open_sky, raster, spread  # noqa: E402

OUT, TEXTURES, MATERIALS = ROOT / "assets/forged/craft", ROOT / "assets/forged/textures", ROOT / "assets/forged/materials/craft"
MAPS = (("albedo", "A"), ("normal", "N"), ("roughness", "R"), ("metallic", "M"), ("ao", "O"))
FLOOR = 0.03                  # nothing a thing stands on is baked into it but a little shade


def paint(groups: list, side: int) -> dict:
    """`groups`: [(parts, painters by kind, reach of the shade)], each in its own frame, all on one sheet of `side`."""
    out = {"A": np.zeros((side, side, 3), np.uint8), "N": np.full((side, side, 3), (128, 128, 255), np.uint8), "R": np.full((side, side), 220, np.uint8), "M": np.zeros((side, side), np.uint8),
           "O": np.full((side, side), 255, np.uint8)}
    out["A"][:] = (28, 25, 23)
    drawn = np.zeros((side, side), bool)
    for parts, painters, reach in groups:
        around = [(m.v, m.f) for m, _, _ in parts]
        for kind in dict.fromkeys(k for _, k, _ in parts):
            v, f, uv, val, k0 = [], [], [], [], 0
            for m, w in [(m, w) for m, k, w in parts if k == kind]:
                n = m.normals(w)
                ao = open_sky(m.v, n, around, reach, 40)
                v.append(m.v)
                f.append(m.f + k0)
                uv.append(m.uv)
                val.append(np.concatenate([m.v, n, ao[:, None], sharpness(m, n)[:, None]], 1))
                k0 += len(m.v)
            pic, done = raster(Mesh(np.concatenate(v), np.concatenate(f), np.concatenate(uv)), np.concatenate(val), side)
            flat = np.zeros((side, side, 3), np.float32)
            flat[..., 2] = 1
            t = Texels(done, pic[..., :3], pic[..., :3], pic[..., 3:6], pic[..., 6], flat)
            t.edge, t.metal = pic[..., 7][t.yy, t.xx], np.zeros(t.n, np.float32)
            painters[kind](t)
            y, x = t.yy, t.xx
            out["N"][y, x] = (t.shade() * 0.5 + 0.5) * 255 + 0.5
            out["A"][y, x] = t.col.clip(0, 1) * 255 + 0.5
            out["R"][y, x], out["M"][y, x], out["O"][y, x] = t.rough.clip(0, 1) * 255, t.metal.clip(0, 1) * 255, t.ao * 255
            drawn |= done
            print("painted", kind, t.n)
    to, fr = spread(drawn, 6)
    for a in out.values():
        a[to] = a[fr]
    return out


def import_file(path: Path, body: str) -> None:
    """What Godot is to do with a file; its uid, if it has one, is kept."""
    q = path.with_suffix(path.suffix + ".import")
    head = ""
    if q.exists():
        old = q.read_text(encoding="utf-8")
        head = old[:old.index("[params]")]
    else:
        head = '[remap]\n\nimporter="%s"\ntype="%s"\n\n' % (("scene", "PackedScene") if path.suffix == ".glb" else ("texture", "CompressedTexture2D"))
    q.write_text(head + body, encoding="utf-8", newline="\n")


def texture_settings(path: Path, normal: bool = False, alpha: bool = False) -> None:
    like = TEXTURES / "tex_lantern" / ("iron_normal.webp.import" if normal else "iron_albedo.webp.import")
    text = like.read_text(encoding="utf-8")
    import_file(path, text[text.index("[params]"):])


def material(sheet: str, more: dict) -> str:
    """The .tres of a sheet on the world's own shader; returns its path."""
    folder = f"tex_craft_{sheet}"
    files = {"albedo": "albedo.webp", "roughness": "roughness.webp", "normal": "normal.webp", "ao": "ao.webp"}
    if (TEXTURES / folder / "metallic.webp").exists():
        files["metallic"] = "metallic.webp"
    out = [f'[gd_resource type="ShaderMaterial" load_steps={len(files) + 3} format=3]', "", '[ext_resource type="Shader" path="res://shaders/master_world.gdshader" id="1"]',
           '[ext_resource type="Texture2D" path="res://assets/forged/textures/tex_hatch/hatch.webp" id="2"]']
    out += [f'[ext_resource type="Texture2D" path="res://assets/forged/textures/{folder}/{f}" id="{i}"]' for i, f in enumerate(files.values(), 3)]
    out += ["", "[resource]", f'resource_name = "mat_craft_{sheet}"', 'shader = ExtResource("1")', 'shader_parameter/tex_hatch = ExtResource("2")']
    out += [f'shader_parameter/{k}_tex = ExtResource("{i}")' for i, k in enumerate(files, 3)]
    values = {"puddle_amount": 0.0, "macro_variation": 0.0, "roughness": 1.0, "normal_scale": 1.0, "grime_amount": 0.0, "rough_floor": 0.0, "tint": "Color(0.72, 0.71, 0.70, 1)", "saturation": 0.55,
              "metallic": 1.0 if "metallic" in files else 0.0, "specular": 0.35, "roughness_min": 0.34, **more}
    out += [f"shader_parameter/{k} = {v}" for k, v in values.items()]
    MATERIALS.mkdir(parents=True, exist_ok=True)
    path = MATERIALS / f"mat_craft_{sheet}.tres"
    path.write_text("\n".join(out) + "\n", encoding="utf-8", newline="\n")
    return "res://" + path.relative_to(ROOT).as_posix()


def write_sheet(sheet: str, maps: dict, more: dict = {}) -> None:
    folder = TEXTURES / f"tex_craft_{sheet}"
    folder.mkdir(parents=True, exist_ok=True)
    side = len(maps["A"])
    for f, key in MAPS:
        if key == "M" and not maps[key].any():
            continue
        p = Image.fromarray(maps[key][::-1])
        if key == "O" and side > 1024:
            p = p.resize((side // 2, side // 2), Image.BOX)
        p.save(folder / f"{f}.webp", quality=95 if key in "AN" else 90, method=4)
        texture_settings(folder / f"{f}.webp", key == "N")
    material(sheet, more)


def surface(parts: list, slot: str, off=(0, 0, 0)) -> dict:
    """The arrays of some pieces; `off` is taken from their places."""
    v, n, uv, f, k0 = [], [], [], [], 0
    for m, _, w in parts:
        by = np.zeros((len(m.v), 2))
        by[m.f.reshape(-1)] = m.uv.reshape(-1, 2)
        v.append(m.v - off)
        n.append(m.normals(w))
        uv.append(by)
        f.append(m.tris()[0] + k0)
        k0 += len(m.v)
    v, n, uv, f = (np.concatenate(a) for a in (v, n, uv, f))
    area = np.linalg.norm(np.cross(v[f[:, 1]] - v[f[:, 0]], v[f[:, 2]] - v[f[:, 0]]), axis=1)
    f = f[area > 1e-12]
    return {"v": v, "n": n, "t": tangents(v, n, uv, f), "uv": np.stack([uv[:, 0], 1 - uv[:, 1]], 1), "f": f, "material": slot}


def slots(path: Path, use: dict) -> None:
    """The .glb's own import file: its slots from the .tres files."""
    like = (ROOT / "assets/forged/held/hand_lantern.glb.import").read_text(encoding="utf-8")
    like = like[like.index("[params]"):]
    a, b = like.index("_subresources="), like.index("gltf/naming_version")
    inner = ",\n".join('"%s": {\n"use_external/enabled": true,\n"use_external/fallback_path": "%s",\n"use_external/path": "%s"\n}' % (k, p, p) for k, p in use.items())
    body = like[:a] + ('_subresources={\n"materials": {\n' + inner + "\n}\n}\n" if use else "_subresources={}\n") + like[b:]
    import_file(path, body)


def finish(g: Glb, name: str, use: dict, budget: int, marks: dict = {}, builder: str = "craft.py", folder: Path = OUT) -> None:
    folder.mkdir(parents=True, exist_ok=True)
    path = folder / f"{name}.glb"
    size = g.save(path)
    slots(path, use)
    lo, hi = np.min([b[0] for b in g.box.values()], 0), np.max([b[1] for b in g.box.values()], 0)
    total = sum(g.count.values())
    rep = {"name": name, "builder": f"tools/forge/craft/{builder}", "source": "made: tools/forge/craft (CC0, no third-party geometry)", "triangles": total, "triangles_by_node": g.count, "budget_triangles": budget,
           "bounds": {"min": lo.round(4).tolist(), "max": hi.round(4).tolist(), "size": (hi - lo).round(4).tolist()}, "bytes": size, "materials": sorted(m["name"] for m in g.doc["materials"]), "markers": marks}
    path.with_suffix(".json").write_text(json.dumps(rep, indent=2, sort_keys=True) + "\n", encoding="utf-8", newline="\n")
    assert total <= budget, (name, total, budget)
    print(name, total, "triangles", rep["bounds"]["size"], size // 1024, "KB")


def mat(sheet: str) -> dict:
    return {f"craft_{sheet}": f"res://assets/forged/materials/craft/mat_craft_{sheet}.tres"}


def turned(axis, w: float) -> np.ndarray:
    a = np.asarray(axis, float) / np.linalg.norm(axis)
    K = np.array([[0, -a[2], a[1]], [a[2], 0, -a[0]], [-a[1], a[0], 0]])
    return np.eye(3) + np.sin(w) * K + (1 - np.cos(w)) * K @ K


def lean_of_pestle() -> tuple:
    """How it rests: its foot in the bowl, its shaft on the rim at the back on the right. (its foot, columns)"""
    way = np.array([0.80, 0, -0.60])
    b = turned(np.cross((0, 1, 0), way), 0.60)
    return np.array([0, 0.0425, 0]) - way * 0.016, b


# ------------------------------------------------------------------------------------------------------------------------------------------
def build_mortar() -> None:
    a, b = sh.mortar().rows, sh.pestle().rows
    parts = lay_out(a + b, 2048)
    one, two = parts[:len(a)], parts[len(a):]
    write_sheet("mortar", paint([(one, {"stone": look.stone}, 0.07), (two, {"pestle": look.pestle}, 0.03)], 2048), {"specular": 0.30})
    g = Glb("Mortar")
    g.mesh("Mortar", [surface(one, "craft_mortar")])
    at, basis = lean_of_pestle()
    g.mesh("Pestle", [surface(two, "craft_mortar")], at=at, basis=basis)
    g.node("Grip", (0, sh.PESTLE_GRIP, 0), parent="Pestle")
    g.node("Hold", (-0.0738, 0.080, 0), np.stack([(0, 0, 1), (0, 1, 0), (-1, 0, 0)], 1))
    P, C, U, F = sh.grist()
    n = np.zeros_like(P)
    c = np.cross(P[F[:, 1]] - P[F[:, 0]], P[F[:, 2]] - P[F[:, 0]])
    for k in range(3):
        np.add.at(n, F[:, k], c)
    n /= np.maximum(np.linalg.norm(n, axis=1), 1e-12)[:, None]
    g.mesh("Grist", [{"v": P, "n": n, "uv": U, "colour": C, "f": F, "material": "craft_grist"}])
    finish(g, "mortar", {**mat("mortar"), "craft_grist": "res://assets/forged/materials/craft/mat_craft_grist.tres"}, 24000,
           {"Pestle/Grip": "where the fist closes, on its own +Y", "Hold": "the other hand on the wall (pose mortar_hold)", "Pestle rests leaning": "0.60 rad towards (0.8, 0, -0.6); upright for the work: its own +Y up"})


def heat_of(P, N, F, parts) -> np.ndarray:
    """How shut in every place of the coals lies: that is where the red stays."""
    quads = np.concatenate([F, F[:, 2:]], 1)
    return 1 - open_sky(P, N, [(P, quads)], 0.022, 48)


def build_fire() -> None:
    a, b = sh.coals_dish().rows, sh.brew_pan().rows
    parts = lay_out(a + b, 2048)
    dish, pan = parts[:len(a)], parts[len(a):]
    lean = np.array([0, np.sin(sh.PAN_RISE), np.cos(sh.PAN_RISE)])
    write_sheet("fire", paint([(dish, {"iron": lambda t: look.dish(t, sh.DISH)}, 0.05), (pan, {"copper": look.copper, "iron": look.strap, "grip": lambda t: look.grip(t, sh.PAN_GRIP, lean)}, 0.05)], 2048))
    g = Glb("CoalsDish")
    g.mesh("Dish", [surface(dish, "craft_fire")])
    P, C, F = sh.coals()
    n = np.zeros_like(P)
    c = np.cross(P[F[:, 1]] - P[F[:, 0]], P[F[:, 2]] - P[F[:, 0]])
    for k in range(3):
        np.add.at(n, F[:, k], c)
    n /= np.maximum(np.linalg.norm(n, axis=1), 1e-12)[:, None]
    C[:, 1] = heat_of(P, n, F, None)
    g.mesh("Coals", [{"v": P, "n": n, "uv": np.zeros((len(P), 2)), "colour": C, "f": F, "material": "craft_coals"}])
    g.node("PanSeat", (0, sh.PAN_SEAT, 0))
    finish(g, "coals_dish", {**mat("fire"), "craft_coals": "res://assets/forged/materials/craft/mat_craft_coals.tres"}, 24000, {"PanSeat": [0, sh.PAN_SEAT, 0]})
    g = Glb("BrewPan")
    turn = turned((0, 1, 0), sh.PAN_TURN)                                                  # it is built with its grip to +Z
    body = surface(pan, "craft_fire")
    body["v"], body["n"], body["t"] = body["v"] @ turn.T, body["n"] @ turn.T, np.concatenate([body["t"][:, :3] @ turn.T, body["t"][:, 3:]], 1)
    g.mesh("Pan", [body])
    fluid(g, "Liquid", sh.PAN_IN, "craft_pan_liquid")
    # the fist's frame (fp_pose_table): Y along the grip to the thumb (the pan's side), Z out of the back of the hand, which looks up and a little to the right:
    # so the wrist of a right hand that reaches from the player's side (+Z) stays straight
    y = -turn @ lean
    z = np.array([0, 0.966, 0]) + 0.259 * turn @ (1, 0, 0)
    z -= y * (z @ y)
    z /= np.linalg.norm(z)
    grip = turn @ sh.PAN_GRIP
    g.node("Handle", grip, np.stack([np.cross(y, z), y, z], 1))
    p, a = sh.ring_of([(0.0660, 0.0485)], 72)
    g.node("Lip", turn @ min(sh.pan_lip(p, a)[0], key=lambda q: float((turn @ q)[0])) + (0.0015, 0.0, 0))
    finish(g, "brew_pan", {**mat("fire"), "craft_pan_liquid": "res://assets/forged/materials/craft/mat_craft_pan_liquid.tres"}, 24000, {"Handle": grip.round(4).tolist(), "Lip": "at -X"})


FLUIDS = {}


def fluid(g: Glb, name: str, inside, slot: str, **how) -> None:
    P, N, uv, f, table, y0, high = sh.fluid(inside, **how)
    g.mesh(name, [{"v": P, "n": N, "uv": uv, "f": f, "material": slot}])
    FLUIDS[slot] = {"profile": [round(float(q), 5) for q in table], "foot": round(float(y0), 5), "height": round(float(high), 5)}


def build_vessels() -> None:
    glass, stop, pot = sh.vial().rows, sh.cork().rows, sh.paste_pot().rows
    lying, on = sh.Pieces(), sh.Pieces()
    sh.lid(lying, True)
    sh.lid(on, False)
    parts = lay_out(stop + pot + lying.rows + on.rows, 2048)
    k = np.cumsum([0, len(stop), len(pot), len(lying.rows), len(on.rows)])
    c, p, l, o = (parts[k[i]:k[i + 1]] for i in range(4))
    cloth = {"linen": look.linen, "string": look.string}
    write_sheet("vessels", paint([(c, {"cork": look.cork}, 0.01), (p, {"clay": look.clay}, 0.05), (l, cloth, 0.02), (o, cloth, 0.02)], 2048), {"specular": 0.25})
    g = Glb("Vial")
    fluid(g, "Liquid", sh.VIAL_IN, "craft_vial_liquid")
    g.mesh("Glass", [surface(lay_out(glass, 1024), "craft_glass")])

    b = turned((0, 1, 0), -0.7) @ np.stack([(0, 0, 1.0), (1.0, 0, 0), (0, 1.0, 0)], 1)
    g.mesh("Cork", [surface(c, "craft_vessels")], at=(0.036, 0.0077, 0.022), basis=b)
    g.node("Mouth", (0.0011, 0.0962, 0))
    finish(g, "vial", {**mat("vessels"), "craft_glass": "res://assets/forged/materials/craft/mat_craft_glass.tres", "craft_vial_liquid": "res://assets/forged/materials/craft/mat_craft_vial_liquid.tres"}, 9000,
           {"Mouth": [0.0011, 0.0962, 0], "Cork": "its origin is the plane that sits flush in Mouth: Cork.transform = Mouth.transform stops the vial", "line": sh.LINE})
    g = Glb("PastePot")
    g.mesh("Pot", [surface(p, "craft_vessels")])
    fluid(g, "Fill", sh.POT_IN, "craft_pot_fill", shrink=0.995)
    g.mesh("Lid", [surface(l, "craft_vessels")], at=(0.066, 0, 0.030), basis=turned((0, 1, 0), 0.6))
    g.mesh("LidOn", [surface(o, "craft_vessels")])
    g.node("Mouth", (0, 0.0555, 0))
    finish(g, "paste_pot", {**mat("vessels"), "craft_pot_fill": "res://assets/forged/materials/craft/mat_craft_pot_fill.tres"}, 24000,
           {"Mouth": [0, 0.0555, 0], "Lid": "the linen lid thrown down beside it", "LidOn": "the same tied over the mouth, hidden until it is shown"})


def build_page() -> None:
    rows = sh.recipe_leaf().rows
    parts = lay_out(rows, 2048)
    write_sheet("page", paint([(parts, {"page": lambda t: look.page(t, sh.LEAF_W, sh.LEAF_H), "back": lambda t: look.back(t, sh.LEAF_W, sh.LEAF_H)}, 0.02)], 2048), {"specular": 0.2})
    g = Glb("RecipeLeaf")
    g.mesh("Leaf", [surface(parts, "craft_page")])
    finish(g, "recipe_leaf", mat("page"), 6000)


def build_candle() -> None:
    a, b = sh.corpse_candle().rows, sh.wick().rows
    parts = lay_out(a + b, 1024)
    write_sheet("candle", paint([(parts, {"tallow": look.tallow, "wick": look.wick}, 0.03)], 1024))
    g = Glb("CorpseCandle")
    g.mesh("Tallow", [surface(parts[:len(a)], "craft_candle")])
    g.mesh("Thread", [surface(parts[len(a):], "craft_thread")])
    g.node("Wick", sh.WICK_TOP)
    finish(g, "corpse_candle", {"craft_candle": "res://assets/forged/materials/craft/mat_craft_tallow.tres", "craft_thread": "res://assets/forged/materials/craft/mat_craft_candle.tres"}, 24000,
           {"Wick": [round(q, 5) for q in sh.WICK_TOP]})


def build_hand() -> None:
    """What the fingers bring to the bench and to the ring: beeswax, comb honey, the stick that scratches, the spill that lights."""
    of = {"wax_cake": (sh.wax_cake(), "Cake", "wax"), "honeycomb": (sh.honeycomb(), "Comb", "comb"), "ring_stick": (sh.ring_stick(), "Stick", "bark"), "candle_spill": (sh.spill(), "Spill", "split")}
    rows = [r for o, _, _ in of.values() for r in o.rows]
    parts = lay_out(rows, 2048)
    groups, k = [], 0
    for o, _, kind in of.values():
        groups.append((parts[k:k + len(o.rows)], {kind: getattr(look, kind)}, 0.03))
        k += len(o.rows)
    write_sheet("hand", paint(groups, 2048), {"specular": 0.30})
    marks = {"ring_stick": {"Grip": (0.0, 0.60, 0.0), "Tip": (0.0, 0.0, 0.0)}, "candle_spill": {"Grip": (0.0, 0.030, 0.0), "Tip": (0.0, sh.SPILL_LONG, 0.0022)}}
    k = 0
    for name, (o, node, _) in of.items():
        g = Glb("".join(w.title() for w in name.split("_")))
        g.mesh(node, [surface(parts[k:k + len(o.rows)], "craft_hand")])
        k += len(o.rows)
        for mark, at in marks.get(name, {}).items():
            g.node(mark, at)
        finish(g, name, mat("hand"), 6000, {m: list(at) for m, at in marks.get(name, {}).items()})


BUILD = {"mortar": build_mortar, "fire": build_fire, "vessels": build_vessels, "page": build_page, "candle": build_candle, "hand": build_hand}

if __name__ == "__main__":
    for which in sys.argv[1:] or list(BUILD):
        t0 = time.time()
        BUILD[which]()
        print(which, round(time.time() - t0), "s")
    if FLUIDS:
        path = OUT / "fluids.json"
        had = json.loads(path.read_text(encoding="utf-8")) if path.exists() else {}
        path.write_text(json.dumps({**had, **FLUIDS}, indent=1, sort_keys=True) + "\n", encoding="utf-8", newline="\n")
