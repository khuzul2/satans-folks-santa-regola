"""Builds the player's journal: python3 tools/forge/journal/journal.py [mesh]
Writes assets/forged/held/journal_book.glb with its report, the maps of its binding in assets/forged/textures/tex_held_journal and the material that reads them, and the
bare arrays in /tmp/journal/book.npz for the hands. `mesh`: the .glb alone. The paper is made by paper.py, the hands and the moves by moves.py. Needs `pip install bpy scipy pillow`."""
import json
import sys
from pathlib import Path

import numpy as np

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
for d in ("..", "../lantern", "../people", "../arms", "."):                    # the last one is looked in first
    sys.path.insert(0, str((HERE / d).resolve()))
import book  # noqa: E402
from glb import Writer  # noqa: E402
from lantern import GAP, pack, runs, sharpness  # noqa: E402
from sheet import Mesh, open_sky, raster, spread  # noqa: E402

SIDE = 2048
DENSE = {"edge": 1.9, "lip": 0.9, "folds": 1.5, "thread": 1.5, "tie": 1.3, "spine": 1.15, "board": 1.0}
TEXTURES, MATERIALS, HELD = ROOT / "assets/forged/textures", ROOT / "assets/forged/materials/held", ROOT / "assets/forged/held"
WORK = Path("/tmp/journal")
BUDGET = 12000


def lay_out(rows: list) -> list:
    """[(Mesh, weld, own measures 0..1 along rows and columns in metres)] with UVs on one sheet; what is seen closest gets more of it."""
    span = [runs(q.p) for q in rows]
    k0 = np.array([DENSE[q.kind] for q in rows])
    size = np.array([(u[-1], v[-1]) for u, v in span]) * k0[:, None]
    turn = size[:, 1] > size[:, 0]
    size[turn] = size[turn][:, ::-1]
    k, at = pack(size, SIDE)
    out = []
    for i, q in enumerate(rows):
        u, v = span[i]
        L, n = q.p.shape[:2]
        U, V = np.meshgrid(u, v)
        w = np.stack([V, u[-1] - U] if turn[i] else [U, V], -1) * k * k0[i] + at[i]
        ids = np.arange(L * n).reshape(L, n)
        f = np.stack([ids[:-1, :-1], ids[:-1, 1:], ids[1:, 1:], ids[1:, :-1]], -1).reshape(-1, 4)
        weld = ids.copy()
        if q.whole:
            weld[:, -1] = weld[:, 0]
        m = Mesh(q.p.reshape(-1, 3), f, (w.reshape(-1, 2) / SIDE)[f])
        m.by_vertex = w.reshape(-1, 2) / SIDE
        out.append((m, weld.reshape(-1), np.stack([V / v[-1], U], -1).reshape(-1, 2)))
    print("sheet", SIDE, "px, per mm", round(k / 1000, 2), "pieces", len(rows))
    return out


def around(rows: list) -> list:
    return [(m.v, m.f) for m, _, _ in rows]


def maps(rows: list, parts: list, solid: list) -> dict:
    import colour
    import leather
    S = SIDE
    out = {"A": np.zeros((S, S, 3), np.uint8), "N": np.full((S, S, 3), (128, 128, 255), np.uint8), "R": np.full((S, S), 220, np.uint8), "O": np.full((S, S), 255, np.uint8)}
    out["A"][:] = (30, 22, 16)
    done_all = np.zeros((S, S), bool)
    for kind in dict.fromkeys(q.kind for q in rows):
        v, f, uv, val, k0 = [], [], [], [], 0
        for q, (m, weld, own) in zip(rows, parts):
            if q.kind != kind:
                continue
            n = m.normals(weld)
            ao = open_sky(m.v, n, solid, 0.035, 48)
            v.append(m.v)
            f.append(m.f + k0)
            uv.append(m.uv)
            val.append(np.concatenate([m.v, n, ao[:, None], sharpness(m, n)[:, None], own], 1))
            k0 += len(m.v)
        m = Mesh(np.concatenate(v), np.concatenate(f), np.concatenate(uv))
        pic, done = raster(m, np.concatenate(val), S)
        B = np.zeros((S, S, 3), np.float32)
        B[..., 2] = 1
        t = colour.Texels(done, pic[..., :3], pic[..., :3], pic[..., 3:6], pic[..., 6], B)
        t.edge, t.a, t.b = (pic[..., k][t.yy, t.xx] for k in (7, 8, 9))
        leather.PAINT[kind](t)
        y, x = t.yy, t.xx
        out["N"][y, x] = (t.shade() * 0.5 + 0.5) * 255 + 0.5
        out["A"][y, x] = t.col.clip(0, 1) * 255 + 0.5
        out["R"][y, x] = t.rough.clip(0, 1) * 255
        out["O"][y, x] = t.ao * 255
        done_all |= done
        print("painted", kind, t.n)
    to, fr = spread(done_all, 6)
    for a in out.values():
        a[to] = a[fr]
    return out


def skinned(q, bones: list) -> tuple:
    """(joints, weights) of the four strongest bones of every point."""
    w = np.stack([q.w[b].reshape(-1) if b in q.w else np.zeros(q.p.shape[0] * q.p.shape[1]) for b in bones], 1)
    j = np.argsort(-w, 1, kind="stable")[:, :4]
    v = np.take_along_axis(w, j, 1)
    v[v < 0.002] = 0
    j[v == 0] = 0
    return j, v / v.sum(1)[:, None]


def closed_turn(q) -> np.ndarray:
    """What the bones alone do to every point when the book shuts: (n, 2, 3) in the plane across the spine."""
    n = q.p.shape[0] * q.p.shape[1]
    out = np.zeros((n, 2, 3))
    a = book.SHUT - book.OPEN
    for b, w in q.w.items():
        s = {"board_l": -1, "board_r": 1}.get(b, 0)
        c, d = np.cos(a * s), np.sin(a * s)
        M = np.array([[c, -d, 0.0], [d, c, 0.0]])
        h = np.array([book.HX * s, 0.0])
        M[:, 2] = h - M[:, :2] @ h
        out += w.reshape(-1, 1, 1) * M
    return out


def morph(q, f: np.ndarray, weld: np.ndarray, n: np.ndarray) -> tuple:
    """The blend shape "shut": what has to be added before the bones move, so that they bring every point to its place in the closed book."""
    M = closed_turn(q)
    want = q.shut.reshape(-1, 3)
    at = np.linalg.solve(M[:, :, :2], (want[:, :2] - M[:, :, 2])[..., None])[..., 0]
    p = np.concatenate([at, want[:, 2:]], 1)
    N = Mesh(want, f, np.zeros((len(f), 4, 2))).normals(weld)
    back = np.concatenate([np.einsum("nji,nj->ni", M[:, :, :2], N[:, :2]) / np.linalg.det(M[:, :, :2])[:, None] ** 0.5, N[:, 2:]], 1)
    back /= np.linalg.norm(back, axis=1)[:, None]
    return p - q.p.reshape(-1, 3), back - n


def surface(q, m, weld, bones, material: str, colour=None, drawn_up: bool = False) -> dict:
    """`drawn_up`: the UVs run up the sheet, as the painters of tools/forge/arms draw; in the file v runs down."""
    n = m.normals(weld)
    t = m.tangents(n)
    j, w = skinned(q, bones)
    tri = m.f[:, [0, 1, 2, 0, 2, 3]].reshape(-1, 3)
    uv = m.by_vertex.copy()
    if drawn_up:
        uv[:, 1] = 1.0 - uv[:, 1]
    p = m.v[tri]
    # faces are counter-clockwise from outside
    if (np.cross(p[:, 1] - p[:, 0], p[:, 2] - p[:, 0]) * n[tri[:, 0]]).sum() < 0:
        tri = tri[:, ::-1]
    e, g = uv[tri[:, 1]] - uv[tri[:, 0]], uv[tri[:, 2]] - uv[tri[:, 0]]
    hand = -np.sign(np.median(e[:, 0] * g[:, 1] - e[:, 1] * g[:, 0]))                  # (v runs down in the file)
    out = {"v": m.v, "n": n, "t": np.concatenate([t, np.full((len(t), 1), hand)], 1), "uv": uv, "joints": j, "weights": w, "f": tri, "material": material}
    if colour is not None:
        out["colour"] = colour
    if q.shut is not None:
        out["shape"], out["shape_n"] = morph(q, m.f, weld, n)
    return out


def together(parts: list) -> dict:
    """Surfaces of one material as one; the ones without a blend shape get an empty one."""
    out, k = {}, 0
    shaped = any("shape" in p for p in parts)
    for p in parts:
        p = dict(p)
        p["f"] = p["f"] + k
        k += len(p["v"])
        if shaped and "shape" not in p:
            p["shape"], p["shape_n"] = np.zeros_like(p["v"]), np.zeros_like(p["n"])
        for a, v in p.items():
            out.setdefault(a, []).append(v)
    return {a: (v[0] if a == "material" else np.concatenate(v)) for a, v in out.items()}


def page_mesh(q, uv) -> tuple:
    L, n = q.p.shape[:2]
    ids = np.arange(L * n).reshape(L, n)
    f = np.stack([ids[:-1, :-1], ids[:-1, 1:], ids[1:, 1:], ids[1:, :-1]], -1).reshape(-1, 4)
    m = Mesh(q.p.reshape(-1, 3), f, uv.reshape(-1, 2)[f])
    m.by_vertex = uv.reshape(-1, 2)
    return m, ids.reshape(-1)


MATERIAL = {"tint": "Color(1.0, 0.93, 0.86, 1)", "saturation": 1.0, "metallic": 0.0, "specular": 0.26, "roughness": 1.0, "roughness_min": 0.46, "puddle_amount": 0.0, "macro_variation": 0.0,
            "normal_scale": 1.0, "grime_amount": 0.0, "rough_floor": 0.0}


def material() -> None:
    files = {"albedo": "albedo.webp", "roughness": "roughness.webp", "normal": "normal.webp", "ao": "ao.webp"}
    out = [f'[gd_resource type="ShaderMaterial" load_steps={len(files) + 3} format=3]', "", '[ext_resource type="Shader" path="res://shaders/master_world.gdshader" id="1"]',
           '[ext_resource type="Texture2D" path="res://assets/forged/textures/tex_hatch/hatch.webp" id="2"]']
    out += [f'[ext_resource type="Texture2D" path="res://assets/forged/textures/tex_held_journal/{f}" id="{i}"]' for i, f in enumerate(files.values(), 3)]
    out += ["", "[resource]", 'resource_name = "held_journal"', 'shader = ExtResource("1")', 'shader_parameter/tex_hatch = ExtResource("2")']
    out += [f'shader_parameter/{k}_tex = ExtResource("{i}")' for i, k in enumerate(files, 3)]
    out += [f"shader_parameter/{k} = {v}" for k, v in MATERIAL.items()]
    (MATERIALS / "mat_held_journal.tres").write_text("\n".join(out) + "\n", encoding="utf-8", newline="\n")


def build(paint: bool) -> None:
    rows = book.binding()
    parts = lay_out(rows)
    pages = {k: (q, *page_mesh(q, uv)) for k, (q, uv) in book.pages().items()}
    solid = around(parts) + [(pages[k][1].v, pages[k][1].f) for k in ("page_left", "page_right")]
    bones = book.BONES
    cover = together([surface(q, m, weld, bones, "held_journal", drawn_up=True) for q, (m, weld, _) in zip(rows, parts)])
    out = Writer("journal_book")
    out.skeleton(bones, book.parent, book.joints())
    out.mesh("Cover", [cover])
    faces = {}
    for k, (q, m, weld) in pages.items():
        n = m.normals(weld)
        sky = open_sky(m.v, n, solid, 0.05, 160) if k[:4] == "page" else np.ones(len(m.v))
        c = np.repeat(sky[:, None], 4, 1)
        c[:, 3] = 1
        faces[k] = surface(q, m, weld, bones, k, c)
    out.mesh("PageLeft", [faces["page_left"]])
    out.mesh("PageRight", [faces["page_right"]])
    out.mesh("Leaf", [faces["leaf_front"], faces["leaf_back"]])
    path = HELD / "journal_book.glb"
    size = out.save(path)
    all_ = [cover] + list(faces.values())
    tris = sum(len(s["f"]) for s in all_)
    v = np.concatenate([s["v"] for s in all_])
    rep = {"id": "journal_book", "kind": "forged", "builder": "tools/forge/journal/journal.py", "source": "made: tools/forge/journal (CC0, no third-party geometry)", "triangles": tris, "budget_triangles": BUDGET,
           "bytes": size, "bones": len(bones), "blend_shapes": ["shut"], "materials": ["held_journal", *faces], "page_m": [book.W, book.H], "page_aspect": round(book.W / book.H, 4),
           "closed_m": [round(book.BW + 0.004, 4), book.BH, round(2 * (book.HX + book.BT), 4)], "open_deg": round(float(np.degrees(book.OPEN)), 2), "shut_deg": 90.0,
           "leaf_at_m": book.LEAF_AT.tolist(), "leaf_slope_deg": [round(float(np.degrees(a)), 3) for a in leaf_slopes()],
           "bounds": {"min": v.min(0).round(4).tolist(), "max": v.max(0).round(4).tolist(), "size": np.ptp(v, 0).round(4).tolist()}}
    (HELD / "journal_book.json").write_text(json.dumps(rep, indent=2, sort_keys=True) + "\n", encoding="utf-8", newline="\n")
    print("journal_book", tris, "triangles", size, "bytes", rep["bounds"]["size"])
    if tris > BUDGET:
        raise SystemExit(f"{tris} triangles, more than {BUDGET}")
    WORK.mkdir(exist_ok=True)
    np.savez(WORK / "book.npz", **{f"{k}.{a}": x for k, s in (("cover", cover), *faces.items()) for a, x in s.items() if a != "material"})
    if paint:
        from PIL import Image
        m = maps(rows, parts, solid)
        folder = TEXTURES / "tex_held_journal"
        folder.mkdir(parents=True, exist_ok=True)
        for f, key in (("albedo", "A"), ("normal", "N"), ("roughness", "R"), ("ao", "O")):
            p = Image.fromarray(m[key][::-1])
            if key == "O":
                p = p.resize((SIDE // 2, SIDE // 2), Image.BOX)
            p.save(folder / f"{f}.webp", quality=95 if key in "AN" else 90, method=4)
        material()


def leaf_slopes() -> np.ndarray:
    """How steep each length of the loose leaf lies at rest."""
    p = np.concatenate([book.top(book.LEAF_AT), book.top(np.array([book.W]))])
    d = np.diff(p, axis=0)
    return np.arctan2(d[:, 1], d[:, 0])


if __name__ == "__main__":
    build("mesh" not in sys.argv[1:])
