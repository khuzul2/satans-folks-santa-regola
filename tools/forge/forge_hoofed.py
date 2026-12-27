"""Forges the hoofed animals of the village herd (goat and sheep) from nothing but their recipes: no outside model, picture or clip.

    pip install bpy==5.3.1 numpy scipy numba scikit-image pillow          (Python 3.13; Blender as a module, no window)
    python tools/forge/forge_hoofed.py [--draft] [en_goat en_sheep]       (3 to 5 minutes each; --draft: small textures, 2 minutes)

A recipe (content_src/models/creatures/<id>.json, "kind": "hoofed") holds joints, sections, coat, colours and gaits. From it come
  assets/forged/creatures/<id>.glb and .json             one skeleton, three levels of detail (<id>_lod0..2: hide and coat), all clips at 30 fps
  assets/forged/creatures/<id>/*.png                      hide and hair sheets, one albedo for every coat
  scenes/props/creatures/<id>.clips.json                  length, loop flag and speed over the ground of every clip
Everything is seeded: the same recipe gives the same files on the same machine. The parts are in tools/forge/hoofed.
"""
from __future__ import annotations

import argparse
import json
import sys
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools" / "forge" / "hoofed"))

import numpy as np  # noqa: E402
from PIL import Image  # noqa: E402

import anatomy  # noqa: E402
import clips as clips_mod  # noqa: E402
import glb  # noqa: E402
import levels  # noqa: E402
import mesh  # noqa: E402
import motion  # noqa: E402
import paint  # noqa: E402
import rig  # noqa: E402
import skin  # noqa: E402
import view  # noqa: E402

OUT = ROOT / "assets" / "forged" / "creatures"
SCENES = ROOT / "scenes" / "props" / "creatures"
HORN_SEGMENT = 13                                                                  # severed_mask 1 << 13 takes the horns off


def write_json(path: Path, data: dict) -> None:
    with open(path, "w", encoding="utf-8", newline="\n") as f:
        json.dump(data, f, indent=2, sort_keys=True)
        f.write("\n")


def wear(P: np.ndarray, height: float) -> np.ndarray:
    """UV2.y as creature_common.prepare_for_skin has it: dirt and blood gather low."""
    h = np.clip(P[:, 2] / height, 0, 1)
    wob = .5 + .5 * np.sin(P[:, 0] * 61 + P[:, 1] * 47 + P[:, 2] * 83)
    return np.clip(.10 + .62 * (1 - h) ** 1.4 + .14 * wob, 0, .9)


def split_corners(v, f, uv):
    """One vertex for every pair of vertex and uv: (index into v, faces, uv of each)."""
    key = np.concatenate((f.reshape(-1, 1), np.round(uv.reshape(-1, 2) * 65536).astype(np.int64)), 1)
    u, first, inv = np.unique(key, axis=0, return_index=True, return_inverse=True)
    return u[:, 0], inv.reshape(-1, 3), uv.reshape(-1, 2)[first]


def surfaces(A, lv: dict, Wh, Wa, height: float) -> list[dict]:
    h, a = lv["hide"], lv["hair"]
    k, f, uv = split_corners(h["v"], h["f"], h["uv"])
    n = np.zeros_like(h["v"])
    for part in range(4):                                                          # horn, eye and lid keep their own roundness
        m = h["part"][h["f"][:, 0]] == part
        if m.any():
            q = mesh.normals(h["v"], h["f"][m])
            on = h["part"] == part
            n[on] = q[on]
    seg = np.where(h["part"][k] == levels.HORN, HORN_SEGMENT, 0)
    y = wear(h["v"][k], height) * np.where(h["part"][k] == levels.EYE, 0, 1)
    hide = {"v": h["v"][k], "n": n[k], "uv": uv, "uv2": np.stack(((seg + .5) / 16, y), 1), "col": None, "w": Wh[k], "f": f, "material": f"cr_{A.r['species']}_hide"}
    ya = wear(a["v"], height) * (.4 + .6 * a["t"])
    coat = {"v": a["v"], "n": a["n"], "uv": a["uv"], "uv2": np.stack((np.full(len(ya), .5 / 16), ya), 1), "col": a["col"], "w": Wa, "f": a["f"],
            "material": f"cr_{A.r['species']}_coat"}
    return [hide, coat]


def forge(cid: str, draft: bool) -> None:
    t0 = time.time()

    def log(msg: str) -> None:
        print(f"[forge] {msg} ({time.time() - t0:.0f} s)", flush=True)

    r = json.loads((ROOT / "content_src" / "models" / "creatures" / f"{cid}.json").read_text(encoding="utf-8"))
    A = anatomy.Animal(r)
    A.build()
    view.reset()
    lv, (Q, T, uv) = levels.build(A, log)
    W, names = skin.body(A, Q, T, log)
    height = float(lv[0]["hide"]["v"][lv[0]["hide"]["part"] == levels.BODY][:, 2].max())
    meshes, tris = [], []
    for i, L in enumerate(lv):
        s = surfaces(A, L, skin.hide(A, W, Q, names, L["hide"]), skin.hair(A, W, T, names, L["hair"]), height)
        meshes.append({"name": f"{cid}_lod{i}", "surfaces": s})
        tris.append({"hide": len(s[0]["f"]), "coat": len(s[1]["f"]), "total": len(s[0]["f"]) + len(s[1]["f"]), "vertices": len(s[0]["v"]) + len(s[1]["v"])})
    S = motion.Solver(A)
    K = clips_mod.Clips(A, S)
    moves, info = {}, {}
    for name, (n, loop, speed, _) in sorted(K.list.items()):
        moves[name], strain = K.sample(name)
        info[name] = {"frames": n, "length_s": round(n / 30, 4), "loop": loop}
        if speed:
            info[name]["speed_mps"] = speed
        if strain > .02:
            log(f"{name}: a leg is {strain * 1000:.0f} mm too short")
    log(f"{len(moves)} clips, the mouth misses the ground by {K.miss * 1000:.2f} mm")
    arm = skin.armature(A, "rest")
    rest = {b.name: np.array(b.matrix_local.to_3x3()) for b in arm.data.bones}
    mats = [f"cr_{r['species']}_hide", f"cr_{r['species']}_coat"]
    got = glb.write(OUT / f"{cid}.glb", rig.bones(A), rest, meshes, mats, moves)
    log(f"glb {got['bytes']} bytes")
    # pictures
    size, hs = (1024, 1024) if draft else (r.get("hide_size", 2048), r.get("hair_size", 1024))
    folder = OUT / cid
    folder.mkdir(exist_ok=True)
    pics = []

    def save(name: str, a: np.ndarray, scale: int = 1) -> None:
        im = Image.fromarray(a)
        if scale > 1:
            im = im.resize((im.width // scale, im.height // scale), Image.BOX)
        im.save(folder / name, optimize=True)
        pics.append(f"assets/forged/creatures/{cid}/{name}")

    view.reset()
    tan, sg, nn = levels.tangents(Q, T, uv)
    sheet = paint.Sheet(A, Q, T, uv, nn, tan, sg, size)
    common = None
    for i, (coat, c) in enumerate(r["coats"].items()):
        im, common = paint.compose(A, sheet, c, common)
        save(f"{cid}_hide_{coat}.png", im["albedo"])
        if i == 0:
            save(f"{cid}_hide_normal.png", im["normal"])
            save(f"{cid}_hide_rough.png", im["rough"], 2)
            save(f"{cid}_hide_ao.png", im["ao"], 2)
        log(f"hide {coat}")
    hair = paint.hair_sheets(A, hs, r["coats"])
    for k, a in hair.items():
        save(f"{cid}_coat_{k.replace('albedo_', '')}.png", a, 1 if k != "ao" else 2)
    lo, hi = lv[0]["hide"]["v"].min(0), lv[0]["hide"]["v"].max(0)
    alo, ahi = np.minimum(lo, lv[0]["hair"]["v"].min(0)), np.maximum(hi, lv[0]["hair"]["v"].max(0))
    rep = {
        "id": cid, "kind": "hoofed", "file": f"assets/forged/creatures/{cid}.glb", "bytes": got["bytes"], "fps": 30, "bones": got["bones"],
        "triangles": tris[0]["total"], "budget_triangles": r["budget_triangles"][0], "levels": [{**t, "budget": b} for t, b in zip(tris, r["budget_triangles"])],
        "bounds": {"size": [round(float(ahi[0] - alo[0]), 4), round(float(ahi[2] - alo[2]), 4), round(float(ahi[1] - alo[1]), 4)]},
        "withers_m": round(float(np.interp(A.J["scapula"][1], [q[0] for q in r["trunk"]], [q[1] for q in r["trunk"]])), 3),
        "materials": mats, "coats": list(r["coats"]), "textures": sorted(pics), "clips": info, "graze_miss_mm": round(K.miss * 1000, 3),
        "horn_segment": HORN_SEGMENT, "sources": "none: made by this script (CC0)",
    }
    write_json(OUT / f"{cid}.json", rep)
    write_json(SCENES / f"{cid}.clips.json", {"id": cid, "model": f"assets/forged/creatures/{cid}.glb", "fps": 30, "clips": info,
                                              "note": "speed_mps: the ground speed at which no foot slides at playback speed 1; play the clip at (wanted speed / speed_mps)"})
    log("done")


def main() -> int:
    p = argparse.ArgumentParser()
    p.add_argument("ids", nargs="*", default=["en_goat", "en_sheep"])
    p.add_argument("--draft", action="store_true")
    a = p.parse_args()
    for cid in a.ids or ["en_goat", "en_sheep"]:
        forge(cid, a.draft)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
