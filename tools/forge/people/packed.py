"""Last step: the same glb in fewer bytes. The blend shapes (places and normals) and the skin's weights are 32-bit numbers in the file although
the engine keeps 16 bits of them at most, and it keeps 8 of the 16 bits of a vertex colour. `pack` stores them as whole numbers of that size:
a place of a shape lies at most 0.03 mm off, a normal turns by less than the engine's own rounding. Every tool of ours reads a file through `loose`,
which gives the bytes back as the exporter had them, so a packed body can go through any step again.
`python3 packed.py <id | file.glb> [...]`
"""
import json
import struct
import sys
from pathlib import Path

import numpy as np

QUANTIZED = "KHR_mesh_quantization"          # in extensionsUsed alone: Godot 4.7 reads such a file, but refuses one that requires it
KIND = {5120: "i1", 5121: "u1", 5122: "<i2", 5123: "<u2", 5125: "<u4", 5126: "<f4"}
MOST = {"i1": 127, "u1": 255, "<i2": 32767, "<u2": 65535}
SHORT = .01                                  # a normal shorter than that keeps no sure direction
WIDE = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}


class File:
    """A glb taken apart: `j` its header, `data` the bytes of each buffer view."""

    def __init__(self, raw: bytes) -> None:
        n = struct.unpack("<I", raw[12:16])[0]
        self.j, body = json.loads(raw[20:20 + n]), raw[28 + n:]
        self.views = self.j["bufferViews"]
        self.data = [bytes(body[v.get("byteOffset", 0):v.get("byteOffset", 0) + v["byteLength"]]) for v in self.views]

    def full(self, i: int) -> np.ndarray:
        """An accessor as it is stored, with what is sparse in its place."""
        a = self.j["accessors"][i]
        k, w = KIND[a["componentType"]], WIDE[a["type"]]
        out = np.zeros((a["count"], w), k)
        if "bufferView" in a:
            size, off, stride = out.itemsize * w, a.get("byteOffset", 0), self.views[a["bufferView"]].get("byteStride")
            b = np.frombuffer(self.data[a["bufferView"]], np.uint8)
            if stride and stride != size:
                out[:] = np.lib.stride_tricks.as_strided(b[off:], (a["count"], size), (stride, 1)).copy().view(k)
            else:
                out[:] = b[off:off + size * a["count"]].view(k).reshape(-1, w)
        if "sparse" in a:
            s = a["sparse"]
            at = np.frombuffer(self.data[s["indices"]["bufferView"]], KIND[s["indices"]["componentType"]], s["count"], s["indices"].get("byteOffset", 0))
            out[at] = np.frombuffer(self.data[s["values"]["bufferView"]], k, w * s["count"], s["values"].get("byteOffset", 0)).reshape(-1, w)
        return out

    def view(self, b: bytes) -> int:
        self.views.append({"buffer": 0})
        self.data.append(b)
        return len(self.data) - 1

    def store(self, i: int, x: np.ndarray, kind: int, sparse: bool) -> None:
        """Gives accessor `i` other numbers; the old bytes fall out in `raw` if nobody else has them."""
        a = self.j["accessors"][i]
        for k in ("bufferView", "byteOffset", "sparse", "normalized", "min", "max"):
            a.pop(k, None)
        x = x.astype(KIND[kind])
        a["componentType"] = kind
        if kind != 5126:
            a["normalized"] = True
        if sparse:
            on = np.flatnonzero((x != 0).any(1))
            on = on if len(on) else np.zeros(1, int)           # a sparse accessor can't be empty
            wide = len(x) > 65535
            a["sparse"] = {"count": len(on), "indices": {"bufferView": self.view(on.astype("<u4" if wide else "<u2").tobytes()), "componentType": 5125 if wide else 5123},
                           "values": {"bufferView": self.view(x[on].tobytes())}}
            a["min"], a["max"] = x.min(0).tolist(), x.max(0).tolist()
        else:
            a["bufferView"] = self.view(x.tobytes())

    def raw(self) -> bytes:
        j = self.j
        held = [h for a in j["accessors"] for h in (a, a.get("sparse", {}).get("indices", {}), a.get("sparse", {}).get("values", {})) if "bufferView" in h] \
            + [h for h in j.get("images", []) if "bufferView" in h]
        used = sorted({h["bufferView"] for h in held})
        to, out, views = {i: k for k, i in enumerate(used)}, bytearray(), []
        for i in used:
            out += b"\0" * (-len(out) % 4)
            views.append({**self.views[i], "byteOffset": len(out), "byteLength": len(self.data[i])})
            out += self.data[i]
        out += b"\0" * (-len(out) % 4)
        for h in held:
            h["bufferView"] = to[h["bufferView"]]
        j["bufferViews"], j["buffers"] = views, [{"byteLength": len(out)}]
        head = json.dumps(j, separators=(",", ":")).encode()
        head += b" " * (-len(head) % 4)
        return struct.pack("<4sII", b"glTF", 2, 28 + len(head) + len(out)) + struct.pack("<I4s", len(head), b"JSON") + head + struct.pack("<I4s", len(out), b"BIN\0") + bytes(out)


def nearer(n: np.ndarray, d: np.ndarray) -> np.ndarray:
    """A shape that turns a normal right round changes it by up to 2, and a whole number holds 1: such a change is cut to the same direction, or, where
    that would leave no length to tell a direction by, to the nearest one in reach."""
    d = d.astype(float).copy()
    for k in np.flatnonzero(np.abs(d).max(1) > 1):
        lo, hi, to = 0.0, 1.0, n[k] + d[k]
        for _ in range(20):
            mid = (lo + hi) / 2
            lo, hi = (mid, hi) if np.abs(mid * to - n[k]).max() <= 1 else (lo, mid)
        if lo * np.linalg.norm(to) > SHORT:
            d[k] = lo * to - n[k]
            continue
        side = np.cross(n[k], np.eye(3)[np.abs(n[k]).argmin()])
        tries = [np.clip(s * to + t * side - n[k], -1, 1) for t in (0, .1, -.1) for s in np.linspace(.1, 1, 19)]
        long = [(np.dot(n[k] + t, to) / np.linalg.norm(n[k] + t), i) for i, t in enumerate(tries) if np.linalg.norm(n[k] + t) > SHORT]
        d[k] = tries[max(long)[1]] if long else 0
    return d


def whole(x: np.ndarray, kind: int) -> np.ndarray:
    most = MOST[KIND[kind]]
    return np.clip(np.round(np.asarray(x, float) * most), -most if kind == 5122 else 0, most)


def pack(raw: bytes) -> bytes:
    """The small file; a file that is packed already comes back the same."""
    g = File(raw)
    acc, done = g.j["accessors"], set()
    for q in (q for m in g.j.get("meshes", []) for q in m["primitives"]):
        at = q["attributes"]
        for t in q.get("targets", []):
            for name in ("POSITION", "NORMAL"):
                i = t.get(name)
                if i is None or i in done or acc[i]["componentType"] != 5126:
                    continue
                done.add(i)
                x = g.full(i)
                if name == "NORMAL":
                    x = nearer(g.full(at["NORMAL"]), x)
                elif np.abs(x).max(initial=0) > 1:
                    continue                                   # a corner of a cloak that flies more than a metre: this shape stays as it is
                g.store(i, whole(x, 5122), 5122, True)
        i = at.get("WEIGHTS_0")
        if i is not None and acc[i]["componentType"] == 5126:
            w = g.full(i).astype(float)
            y = whole(w, 5123)
            y[np.arange(len(y)), w.argmax(1)] += 65535 - y.sum(1)      # they still add up to one
            g.store(i, y, 5123, False)
        i = at.get("COLOR_0")
        if i is not None and acc[i]["componentType"] == 5123 and acc[i]["type"] == "VEC4":
            g.store(i, whole(g.full(i) / 65535, 5121), 5121, False)
    if done and QUANTIZED not in g.j.get("extensionsUsed", []):
        g.j.setdefault("extensionsUsed", []).append(QUANTIZED)
    return g.raw()


def loose(raw: bytes) -> bytes:
    """The bytes as an exporter would have written them; those of a file that is not packed come back untouched."""
    n = struct.unpack("<I", raw[12:16])[0]
    if QUANTIZED.encode() not in raw[20:20 + n]:
        return raw
    g = File(raw)
    acc = g.j["accessors"]
    for q in (q for m in g.j.get("meshes", []) for q in m["primitives"]):
        for i in {i for t in q.get("targets", []) for i in t.values()}:
            if acc[i]["componentType"] == 5122:
                g.store(i, g.full(i) / np.float32(32767), 5126, True)
        i = q["attributes"].get("WEIGHTS_0")
        if i is not None and acc[i]["componentType"] == 5123:
            g.store(i, g.full(i) / np.float32(65535), 5126, False)
            acc[i].pop("normalized", None)
        i = q["attributes"].get("COLOR_0")
        if i is not None and acc[i]["componentType"] == 5121:
            g.store(i, g.full(i).astype(int) * 257, 5123, False)
    g.j["extensionsUsed"].remove(QUANTIZED)
    if not g.j["extensionsUsed"]:
        del g.j["extensionsUsed"]
    return g.raw()


def main(names: list) -> None:
    root = Path(__file__).resolve().parents[3] / "assets/forged/characters"
    for name in names:
        for path in ([Path(name)] if name.endswith(".glb") else [p for p in (root / name / f"{name}{e}.glb" for e in ("", "_light")) if p.exists()]):
            old = path.read_bytes()
            new = pack(old)
            if new != old:
                path.write_bytes(new)
            print(path.name, len(old), len(new))


if __name__ == "__main__":
    main(sys.argv[1:])
