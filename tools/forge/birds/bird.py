"""Forges the village's birds from nothing but their recipes: no outside model, picture or clip.

    python3 tools/forge/birds/bird.py en_raven [en_hen]        needs bpy, numpy, scipy, numba, scikit-image, Pillow; about a minute each

A recipe (content_src/models/creatures/<id>.json, "kind": "bird") holds the body's sections, beak, legs, wings feather by feather, colours. Out come
  assets/forged/creatures/<id>/<id>.glb and .json     one skeleton with a bone for every flight feather, three levels of detail, all clips
  assets/forged/creatures/<id>/<id>_*.webp            one sheet: colour with the feathers' outlines, normals, roughness, hollows
  scenes/props/creatures/<id>.clips.json              length and loop flag of every clip
"""
from __future__ import annotations

import json
import sys
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parents[3]
sys.path[:0] = [str(ROOT / "tools" / "forge" / "birds"), str(ROOT / "tools" / "forge" / "hoofed")]

import numpy as np  # noqa: E402
from PIL import Image  # noqa: E402

import form as form_mod  # noqa: E402
import glb  # noqa: E402
import plumage  # noqa: E402
from form import Form  # noqa: E402

FPS = 30


def solid_uv(m: dict) -> np.ndarray:
    kind = {form_mod.BEAK: "beak_low" if m.get("low") else "beak", form_mod.MOUTH: "mouth", form_mod.EYE: "eye", form_mod.LEG: "leg", form_mod.CLAW: "claw", form_mod.ARM: "arm", form_mod.COMB: "comb"}[m["part"]]
    x, y, w, h = plumage.SOLID[kind]
    u = np.clip(m["uv"], .01, .99)
    return np.stack(((x + u[:, 0] * w) / 1024, 1 - (y + (1 - u[:, 1]) * h) / 1024), 1)


def smooth_normals(v, f):
    """Shared by corners at one place, so a seam in the map leaves none in the light."""
    n = np.cross(v[f[:, 1]] - v[f[:, 0]], v[f[:, 2]] - v[f[:, 0]])
    key = np.unique(np.round(v * 2e5).astype(np.int64), axis=0, return_inverse=True)[1].ravel()
    out = np.zeros((key.max() + 1, 3))
    for k in range(3):
        np.add.at(out, key[f[:, k]], n)
    out = out[key]
    return out / np.maximum(np.linalg.norm(out, axis=1, keepdims=True), 1e-12)


def join(parts: list[dict], names: list[str]) -> dict:
    at, off = {n: i for i, n in enumerate(names)}, 0
    out = {k: [] for k in ("v", "n", "uv", "col", "f", "w")}
    for p in parts:
        w = np.zeros((len(p["v"]), len(names)))
        if isinstance(p["w"], dict):
            for b, x in p["w"].items():
                w[:, at[b]] += x
        else:
            for i, d in enumerate(p["w"]):
                for b, x in d.items():
                    w[i, at[b]] += x
        for k in ("v", "n", "uv"):
            out[k].append(p[k])
        out["col"].append(p.get("col", np.ones((len(p["v"]), 3))))
        out["f"].append(p["f"] + off)
        out["w"].append(w / w.sum(1, keepdims=True))
        off += len(p["v"])
    return {k: np.concatenate(x) for k, x in out.items()}


class Bird:
    def __init__(self, r: dict) -> None:
        self.r = r
        self.F = Form(r)
        self.names = list(self.F.sk.parent)
        self.rng = np.random.default_rng(r["seed"])
        self.half = self.F.half(r.get("body_triangles", 1500))
        import paint
        self.sheet = paint.Sheet(self.F, *self.half, self.rng)

    def body(self, target=None) -> list[dict]:
        import mesh
        q, t, _ = self.half
        uv = self.sheet.body_uv
        if target:
            q, t, uv, *_ = mesh.reduce_uv(q, t, uv, target, np.zeros(len(q)))
            q = q.astype(float)
            q[(q[:, 0] < .0025) & Form._rim(q, t), 0] = 0
        key = np.concatenate((t.reshape(-1, 1), np.round(uv.reshape(-1, 2) * 65536).astype(np.int64)), 1)
        u, first, inv = np.unique(key, axis=0, return_index=True, return_inverse=True)
        v, f, uv = q[u[:, 0]], inv.reshape(-1, 3), uv.reshape(-1, 2)[first]
        n = self.F.normal(v)
        n[v[:, 0] < 1e-6, 0] = 0
        n /= np.linalg.norm(n, axis=1, keepdims=True)
        out = []
        for sg in (1, -1):
            P = v * (sg, 1, 1)
            out.append({"v": P, "n": n * (sg, 1, 1), "uv": uv, "f": f if sg == 1 else f[:, ::-1], "w": self.F.weights(P + (sg * 1e-7, 0, 0))})
        return out

    def level(self, lod: int) -> dict:
        F = self.F
        rng = np.random.default_rng(self.r["seed"] + 1)
        parts = self.body((None, 700, 190)[lod])
        solids = F.beak((11, 7, 4)[lod], (9, 5, 3)[lod])
        left = [] if lod == 2 else [F.eye((12, 7)[lod], (5, 3)[lod])] + F.arm((7, 5)[lod])
        left += F.comb((4, 2, 1)[lod], (7, 5, 3)[lod])
        left += F.feet((7, 5, 3)[lod], (5, 3, 2)[lod])
        for m in solids + left:
            m["uv"] = solid_uv(m)
            m["n"] = smooth_normals(m["v"], m["f"])
        parts += solids
        for m in left:
            parts.append(m)
            parts.append({**m, "v": m["v"] * (-1, 1, 1), "n": m["n"] * (-1, 1, 1), "f": m["f"][:, ::-1], "w": {(k[:-1] + "R" if k[-1] == "L" else k): x for k, x in m["w"].items()}})
        C = plumage.Cards()
        plumage.wings(F, C, lod, rng)
        plumage.edge(F, C, lod, rng)
        if lod < 2:
            plumage.shoulder(F, C, rng)
            plumage.loose(F, C, self.r["cards"]["count"] if lod == 0 else self.r["cards"]["count"] // 4, rng)
        if lod == 0:
            plumage.bristles(F, C, rng)
        a = C.arrays()
        parts += [a, plumage.mirrored(a)]
        C = plumage.Cards()
        plumage.tail(F, C, lod, rng)
        plumage.rump(F, C, lod, rng)
        parts.append(C.arrays())
        s = join(parts, self.names)
        y = np.clip(.05 + .5 * np.clip(1 - s["v"][:, 2] / (.35 * self.r["centre_z"] * 2), 0, 1) ** 2, 0, .9)
        s["uv2"] = np.stack((np.full(len(y), .5 / 16), y), 1)
        s["material"] = "mat_" + self.r["id"]
        s["col"] = np.clip(s["col"] * .8, 0, 1)                                    # 1 is brighter than painted: the material lifts it back
        return s


def forge(cid: str) -> None:
    t0 = time.time()
    r = json.loads((ROOT / "content_src" / "models" / "creatures" / f"{cid}.json").read_text(encoding="utf-8"))
    import clips
    b = Bird(r)
    print(f"[bird] {cid}: body and sheet ({time.time() - t0:.0f} s)", flush=True)
    lv = [b.level(i) for i in range(3)]
    sk = b.F.sk
    moves, info = {}, {}
    for name, (n, loop, fn) in sorted(clips.of(r, sk).items()):
        moves[name] = [sk.moved(fn(i / n if loop else i / (n - 1))) for i in range(n + (1 if loop else 0))]
        info[name] = {"frames": n, "length_s": round((n if loop else n - 1) / FPS, 4), "loop": loop}
    rest = {k: v[0] for k, v in sk.rest.items()}
    bones = {k: (sk.rest[k][1], None, p) for k, p in sk.parent.items()}
    folder = ROOT / "assets" / "forged" / "creatures" / cid
    folder.mkdir(parents=True, exist_ok=True)
    got = glb.write(folder / f"{cid}.glb", bones, rest, [{"name": f"{cid}_lod{i}", "surfaces": [s]} for i, s in enumerate(lv)], ["mat_" + cid], moves)
    for k, a in b.sheet.maps().items():
        Image.fromarray(a).save(folder / f"{cid}_{k}.webp", lossless=True, quality=100, method=6, exact=True)
    rep = {"id": cid, "kind": "bird", "file": f"assets/forged/creatures/{cid}/{cid}.glb", "bytes": got["bytes"], "fps": FPS, "bones": len(sk.parent),
           "levels": [{"triangles": len(s["f"]), "vertices": len(s["v"])} for s in lv], "clips": info, "sources": "none: made by this script (CC0)"}
    for p, d in ((folder / f"{cid}.json", rep), (ROOT / "scenes" / "props" / "creatures" / f"{cid}.clips.json", {"id": cid, "model": rep["file"], "fps": FPS, "clips": info})):
        p.write_text(json.dumps(d, indent=2, sort_keys=True) + "\n", encoding="utf-8", newline="\n")
    print(f"[bird] {cid}: {[len(s['f']) for s in lv]} triangles, {len(sk.parent)} bones, {len(moves)} clips, {got['bytes']} bytes ({time.time() - t0:.0f} s)", flush=True)


if __name__ == "__main__":
    for i in sys.argv[1:] or ["en_raven"]:
        forge(i)
