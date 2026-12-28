"""Builds the hand lantern: python3 tools/forge/lantern/lantern.py [look]
Writes assets/forged/held/hand_lantern.glb (iron in "hand_lantern", its foot in "Pan", horn in "Panes"), lantern_bail.glb, their reports and the maps in
assets/forged/textures/tex_lantern. Needs `pip install bpy scipy pillow`. `look` also saves /tmp/lantern/look.blend for a picture."""
import json
import sys
from pathlib import Path

import bpy
import numpy as np

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
sys.path.insert(0, str(HERE))
sys.path.insert(0, str(HERE.parent / "arms"))
sys.path.insert(0, str(HERE.parent / "people"))
import shape  # noqa: E402
from sheet import Mesh, open_sky, raster, spread  # noqa: E402
from stored import stored  # noqa: E402

HELD, MAPS = ROOT / "assets/forged/held", ROOT / "assets/forged/textures/tex_lantern"
IRON, HORN = 2048, 1024
GAP = 5
READ_IN_THE_GLB = ("grip_off", "string_top", "string_bottom")          # the marks the player's hands look for in the model itself, not in the thing that lies about


def pack(sizes: np.ndarray, side: int) -> tuple:
    """Shelves from the bottom: (pixels per metre, left and bottom of every rectangle)."""
    order = np.argsort(-sizes[:, 1])

    def lay(k: float):
        x = y = GAP
        shelf, at = 0, np.zeros((len(sizes), 2))
        for i in order:
            w, h = np.ceil(sizes[i] * k) + GAP
            if x + w > side:
                x, y, shelf = GAP, y + shelf, 0
            shelf = max(shelf, h)
            if x + w > side or y + h > side:
                return None
            at[i] = x, y
            x += w
        return at
    lo, hi = 10.0, 200000.0
    for _ in range(40):
        mid = (lo + hi) / 2
        lo, hi = (mid, hi) if lay(mid) is not None else (lo, mid)
    return lo, lay(lo)


def runs(p: np.ndarray) -> tuple:
    """Metres along the columns and along the rows of a grid, the longest of each."""
    u = np.linalg.norm(np.diff(p, axis=1), axis=2)
    v = np.linalg.norm(np.diff(p, axis=0), axis=2)
    return np.r_[0, np.cumsum(u[u.sum(1).argmax()])], np.r_[0, np.cumsum(np.maximum(v.mean(1), 2e-4))]


def lay_out(rows: list, side: int) -> list:
    """[(Mesh, kind, weld)] with its UVs on a sheet of `side` pixels."""
    span = [runs(p) for p, _, _ in rows]
    size = np.array([(u[-1], v[-1]) for u, v in span])
    turn = size[:, 1] > size[:, 0]
    size[turn] = size[turn][:, ::-1]
    k, at = pack(size, side)
    out = []
    for i, (p, kind, whole) in enumerate(rows):
        u, v = span[i]
        L, n = p.shape[:2]
        U, V = np.meshgrid(u, v)
        w = np.stack([V, u[-1] - U] if turn[i] else [U, V], -1) * k + at[i]
        ids = np.arange(L * n).reshape(L, n)
        f = np.stack([ids[:-1, :-1], ids[:-1, 1:], ids[1:, 1:], ids[1:, :-1]], -1).reshape(-1, 4)
        weld = ids.copy()
        if whole:
            weld[:, -1] = weld[:, 0]
        out.append((Mesh(p.reshape(-1, 3), f, (w.reshape(-1, 2) / side)[f]), kind, weld.reshape(-1)))
    print("sheet", side, "px, per mm", round(k / 1000, 2), "pieces", len(rows))
    return out


def sharpness(m: Mesh, n: np.ndarray) -> np.ndarray:
    """How far a vertex stands out from its neighbours (0 flat or hollow, 1 an edge)."""
    s, c = np.zeros(len(m.v)), np.zeros(len(m.v))
    for a, b in ((0, 1), (1, 2), (2, 3), (3, 0)):
        for i, j in ((a, b), (b, a)):
            d = m.v[m.f[:, i]] - m.v[m.f[:, j]]
            ln = np.linalg.norm(d, axis=1)
            q = np.where(ln > 1e-7, (d * n[m.f[:, i]]).sum(1) / np.maximum(ln, 1e-7), 0)
            np.add.at(s, m.f[:, i], q)
            np.add.at(c, m.f[:, i], 1)
    return (s / np.maximum(c, 1)).clip(0, 1)


def maps(parts: list, side: int, around: list, painters: dict = None, reach: float = 0.05) -> dict:
    """`painters`: by kind; the lantern's own when left out."""
    import colour
    out = {"A": np.zeros((side, side, 3), np.uint8), "N": np.full((side, side, 3), (128, 128, 255), np.uint8), "R": np.full((side, side), 220, np.uint8),
           "M": np.zeros((side, side), np.uint8), "O": np.full((side, side), 255, np.uint8), "T": np.zeros((side, side, 3), np.uint8)}
    out["A"][:] = (28, 25, 23)
    all_done = np.zeros((side, side), bool)
    for kind in dict.fromkeys(k for _, k, _ in parts):
        mine = [(m, w) for m, k, w in parts if k == kind]
        v, f, uv, val, k0 = [], [], [], [], 0
        for m, w in mine:
            n = m.normals(w)
            ao = open_sky(m.v, n, around, reach, 40)
            v.append(m.v)
            f.append(m.f + k0)
            uv.append(m.uv)
            val.append(np.concatenate([m.v, n, ao[:, None], sharpness(m, n)[:, None]], 1))
            k0 += len(m.v)
        m = Mesh(np.concatenate(v), np.concatenate(f), np.concatenate(uv))
        pic, done = raster(m, np.concatenate(val), side)
        B = np.zeros((side, side, 3), np.float32)
        B[..., 2] = 1
        t = colour.Texels(done, pic[..., :3], pic[..., :3], pic[..., 3:6], pic[..., 6], B)
        t.edge = pic[..., 7][t.yy, t.xx]
        t.metal = np.zeros(t.n, np.float32)
        t.clear = np.zeros((t.n, 3), np.float32)
        if painters is None:
            import skin
            getattr(skin, kind)(t)
        else:
            painters[kind](t)
        y, x = t.yy, t.xx
        out["N"][y, x] = (t.shade() * 0.5 + 0.5) * 255 + 0.5
        out["A"][y, x] = t.col.clip(0, 1) * 255 + 0.5
        out["R"][y, x] = t.rough.clip(0, 1) * 255
        out["M"][y, x] = t.metal.clip(0, 1) * 255
        out["O"][y, x] = t.ao * 255
        out["T"][y, x] = t.clear.clip(0, 1) * 255
        all_done |= done
        print("painted", kind, t.n)
    to, fr = spread(all_done, 6)
    for a in out.values():
        a[to] = a[fr]
    return out


def thing(name: str, parts: list, mat, only=None) -> object:
    """One object out of many pieces, in Blender's axes."""
    v, f, uv, n, k0 = [], [], [], [], 0
    for m, kind, w in parts:
        if only is not None and kind not in only:
            continue
        v.append(m.v)
        f.append(m.f + k0)
        uv.append(m.uv)
        n.append(m.normals(w))
        k0 += len(m.v)
    v, f, uv, n = (np.concatenate(a) for a in (v, f, uv, n))
    turn = lambda a: np.stack([a[:, 0], -a[:, 2], a[:, 1]], 1)            # noqa: E731
    me = bpy.data.meshes.new(name)
    me.from_pydata(turn(v).tolist(), [], f.tolist())
    me.uv_layers.new(name="UVMap").data.foreach_set("uv", uv.reshape(-1))
    me.polygons.foreach_set("use_smooth", [True] * len(f))
    me.normals_split_custom_set_from_vertices(turn(n).tolist())
    me.materials.append(mat)
    o = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(o)
    return o


def save(name: str, things: list, marks: dict, length: float, builder: str = "tools/forge/lantern/lantern.py", budget: int = 24000) -> None:
    bpy.ops.object.select_all(action="DESELECT")
    empties = [bpy.data.objects.new(k, None) for k in READ_IN_THE_GLB if k in marks]
    for e in empties:
        x, y, z = marks[e.name]
        e.location = (x, -z, y)
        bpy.context.scene.collection.objects.link(e)
    for o in things + empties:
        o.select_set(True)
    path = HELD / f"{name}.glb"
    bpy.ops.export_scene.gltf(filepath=str(path), export_format="GLB", use_selection=True, export_yup=True, export_tangents=True, export_animations=False)
    v = np.concatenate([np.array([tuple(q.co) for q in o.data.vertices]) for o in things])
    v = np.stack([v[:, 0], v[:, 2], -v[:, 1]], 1)
    old = json.loads((HELD / f"{name}.json").read_text(encoding="utf-8"))
    size = np.ptp(v, 0)
    old.update({"bounds": {"max": v.max(0).round(4).tolist(), "min": v.min(0).round(4).tolist(), "size": size.round(4).tolist()}, "bytes": path.stat().st_size, "budget_triangles": budget,
                "builder": builder, "materials": sorted({m.name for o in things for m in o.data.materials}), "triangles": sum(2 * len(o.data.polygons) for o in things),
                "source": f"made: {builder.rsplit('/', 1)[0]} (CC0, no third-party geometry)"})
    if "target_length_m" in old:
        old["length_m"] = round(float(size[1] if length is None else length), 4)
        old["length_error_pct"] = round(100 * (old["length_m"] / old["target_length_m"] - 1), 2)
        old["length_ok"] = abs(old["length_error_pct"]) <= old["tolerance_pct"]
    if marks:
        old["markers"] = marks
    (HELD / f"{name}.json").write_text(json.dumps(old, indent=2, sort_keys=True) + "\n", encoding="utf-8", newline="\n")
    print(name, old["triangles"], "triangles", old["bounds"]["size"])


def run(look: bool) -> None:
    from PIL import Image
    bpy.ops.wm.read_factory_settings(use_empty=True)
    body, panes, bail = shape.body(), shape.horn(), shape.bail()
    glow = [r for r in body.rows if r[1] == "glow"]
    iron = [r for r in body.rows if r[1] != "glow"]
    sheet = lay_out(iron + bail.rows, IRON)
    horn = lay_out(panes.rows + glow, HORN)
    around = [(m.v, m.f) for m, _, _ in sheet + horn]
    a, b = maps(sheet, IRON, around), maps(horn, HORN, around)
    MAPS.mkdir(parents=True, exist_ok=True)
    for name, pic in (("iron_albedo", a["A"]), ("iron_normal", a["N"]), ("horn_albedo", b["A"]), ("horn_normal", b["N"])):
        Image.fromarray(pic[::-1]).save(MAPS / f"{name}.webp", quality=95, method=4)
    for name, pic in (("iron_roughness", a["R"]), ("iron_metallic", a["M"]), ("iron_ao", a["O"]), ("horn_light", b["T"])):
        Image.fromarray(pic[::-1]).save(MAPS / f"{name}.png", optimize=True)
    m_iron, m_horn = bpy.data.materials.new("held_lantern"), bpy.data.materials.new("held_pane")
    n = len(iron)
    things = [thing("hand_lantern", sheet[:n], m_iron, {"iron", "sooty"}), thing("Pan", sheet[:n], m_iron, {"pan"}), thing("Panes", horn, m_horn)]
    ring = [thing("lantern_bail", sheet[n:], m_iron)]
    save("hand_lantern", things, {"flame": [0.0, -0.1244, 0.0], "grip_main": [0.0, 0.0, 0.0]}, None)
    save("lantern_bail", ring, {}, None)
    if look:
        for m, kind in ((m_iron, "iron"), (m_horn, "horn")):
            m.use_nodes = True
            t, s = m.node_tree, m.node_tree.nodes["Principled BSDF"]
            def pic(f, data):
                i = t.nodes.new("ShaderNodeTexImage")
                i.image = bpy.data.images.load(str(stored(MAPS / f)))
                i.image.colorspace_settings.name = "Non-Color" if data else "sRGB"
                return i.outputs[0]
            t.links.new(pic(f"{kind}_albedo.webp", False), s.inputs["Base Color"])
            nm = t.nodes.new("ShaderNodeNormalMap")
            t.links.new(pic(f"{kind}_normal.webp", True), nm.inputs["Color"])
            t.links.new(nm.outputs[0], s.inputs["Normal"])
            if kind == "iron":
                t.links.new(pic("iron_roughness.png", True), s.inputs["Roughness"])
                t.links.new(pic("iron_metallic.png", True), s.inputs["Metallic"])
            else:
                t.links.new(pic("horn_light.png", True), s.inputs["Emission Color"])
                s.inputs["Emission Strength"].default_value = 0.6
        Path("/tmp/lantern").mkdir(exist_ok=True)
        bpy.ops.wm.save_as_mainfile(filepath="/tmp/lantern/look.blend")


if __name__ == "__main__":
    run("look" in sys.argv[1:])
