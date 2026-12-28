"""Makes the blend shapes of a finished glb small: Blender writes the normals of a shape for nearly every vertex, although a skirt shape
turns only the skirt's. Normals that turn less than TURN are dropped and the rest is stored sparse, as the exporter does for the places.
`python3 slim.py <file.glb> [...]`; export.py calls it on its own files."""
import json
import struct
import sys
from pathlib import Path

import numpy as np

from packed import loose

INDEX = {5121: "u1", 5123: "<u2", 5125: "<u4"}
TURN = 0.02                               # length of a normal's change that nobody sees (1.1 degrees)


def slim(path: Path, normals: dict | None = None, still=None) -> tuple[int, int]:
    """`normals`: for each blend shape the change of the normals to store instead of what the file has. `still`: per vertex, true where
    no shape turns the normal."""
    raw = loose(path.read_bytes())
    n = struct.unpack("<I", raw[12:16])[0]
    j, body = json.loads(raw[20:20 + n]), raw[28 + n:]
    views, new = j["bufferViews"], []
    data = [body[v.get("byteOffset", 0):v.get("byteOffset", 0) + v["byteLength"]] for v in views]
    gone = set()
    for m, q in ((m, q) for m in j["meshes"] for q in m["primitives"]):
        for name, t in zip(m.get("extras", {}).get("targetNames", []), q.get("targets", [])):
            a = j["accessors"][t["NORMAL"]] if "NORMAL" in t else None
            if a is None:
                continue
            N, old = np.zeros((a["count"], 3), "<f4"), a.get("sparse")
            if "bufferView" in a:
                N[:] = np.frombuffer(data[a["bufferView"]], "<f4", 3 * a["count"], a.get("byteOffset", 0)).reshape(-1, 3)
            if old:
                i, v = old["indices"], old["values"]
                at = np.frombuffer(data[i["bufferView"]], INDEX[i["componentType"]], old["count"], i.get("byteOffset", 0))
                N[at] = np.frombuffer(data[v["bufferView"]], "<f4", 3 * old["count"], v.get("byteOffset", 0)).reshape(-1, 3)
            if normals:
                N[:] = normals[name]
            if still is not None:
                N[still] = 0
            on = np.flatnonzero(np.linalg.norm(N, axis=1) > TURN)
            if normals and not len(on):
                on = np.zeros(1, int)                              # a sparse accessor can't be empty
            if not normals and (not len(on) or len(on) * 16 >= len(N) * 12):
                continue
            wide = a["count"] > 65535
            gone |= {h["bufferView"] for h in ((a, old["indices"], old["values"]) if old else (a,)) if "bufferView" in h}
            for k in ("bufferView", "byteOffset"):
                a.pop(k, None)
            base = len(data)
            data += [on.astype("<u4" if wide else "<u2").tobytes(), N[on].astype("<f4").tobytes()]
            views += [{"buffer": 0}, {"buffer": 0}]
            a["sparse"] = {"count": len(on), "indices": {"bufferView": base, "componentType": 5125 if wide else 5123}, "values": {"bufferView": base + 1}}
            a["min"], a["max"] = np.minimum(N[on].min(0), 0).tolist(), np.maximum(N[on].max(0), 0).tolist()
    used = [i for i in range(len(views)) if i not in gone]
    to = {i: k for k, i in enumerate(used)}
    out = bytearray()
    for i in used:
        out += b"\0" * (-len(out) % 4)
        views[i]["byteOffset"], views[i]["byteLength"] = len(out), len(data[i])
        out += data[i]
        new.append(views[i])
    out += b"\0" * (-len(out) % 4)
    for a in j["accessors"]:
        for holder in (a, a.get("sparse", {}).get("indices", {}), a.get("sparse", {}).get("values", {})):
            if "bufferView" in holder:
                holder["bufferView"] = to[holder["bufferView"]]
    for i in j.get("images", []):
        if "bufferView" in i:
            i["bufferView"] = to[i["bufferView"]]
    j["bufferViews"], j["buffers"] = new, [{"byteLength": len(out)}]
    head = json.dumps(j, separators=(",", ":")).encode()
    head += b" " * (-len(head) % 4)
    path.write_bytes(struct.pack("<4sII", b"glTF", 2, 28 + len(head) + len(out)) + struct.pack("<I4s", len(head), b"JSON") + head
                     + struct.pack("<I4s", len(out), b"BIN\0") + bytes(out))
    return len(raw), path.stat().st_size


if __name__ == "__main__":
    for f in sys.argv[1:]:
        print(Path(f).name, *slim(Path(f)))
