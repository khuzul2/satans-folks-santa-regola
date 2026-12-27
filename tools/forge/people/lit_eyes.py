"""After export, for recipes with "eyes": {"lit": true}: gives both glbs a second surface, mat_<id>_eyes, over the front of the eyeballs.

CombatActor puts content/actors/eye_glow.gdshader on that surface: it shines in the archetype's `eye_glow`, blinks, and goes out when the body
dies or loses its head. The vertex colour is its brightness: a ring where the iris is, a dark pupil, the white of the eye dim.
`python3 lit_eyes.py <id>` works on the files as export.py leaves them and refuses ones that have the surface already.
"""
import json
import struct
import sys
from pathlib import Path

from base import *

RINGS = ((0, .0), (7, .0), (10, .8), (17, 1.0), (24, .7), (29, .12), (62, .05))   # degrees from the line of sight, brightness
AROUND = 20
OUT = 1.012                                  # times the eyeball's radius: over the painted eye, under the lids
RED = (1.0, .07, .03)                        # only where no archetype colours it (contact sheets)


def eyeballs(P: Person) -> list:
    groups = json.load(open(MH / "mesh_metadata/basemesh_vertex_groups.json", encoding="utf-8"))
    out = []
    for side in "lr":
        v = P.v[np.concatenate([np.arange(a, b + 1) for a, b in groups[f"helper-{side}-eye"]])]
        out.append(((v.min(0) + v.max(0)) / 2, float(np.ptp(v[:, 0]) / 2)))
    return out


def caps(P: Person) -> tuple:
    """Places, normals, brightness and triangles of both caps, in the glb's axes and size. They look straight ahead (-Y here, +Z there)."""
    v, n, c, f = [], [], [], []
    turn = np.arange(AROUND) / AROUND * 2 * np.pi
    for at, r in eyeballs(P):
        start = len(v)
        for deg, bright in RINGS:
            a = np.radians(deg)
            for t in turn:
                d = np.array([np.sin(a) * np.cos(t), -np.cos(a), np.sin(a) * np.sin(t)])
                v.append(at + d * r * OUT)
                n.append(d)
                c.append((bright,) * 3)
        for k in range(len(RINGS) - 1):
            for i in range(AROUND):
                a, b = start + k * AROUND + i, start + k * AROUND + (i + 1) % AROUND
                f += [(a, b, b + AROUND), (a, b + AROUND, a + AROUND)] if k else [(a, b + AROUND, a + AROUND)]
    v, n = np.array(v) * P.stature, np.array(n)
    back = lambda x: np.c_[x[:, 0], x[:, 2], -x[:, 1]].astype("<f4")
    return back(v), back(n), np.array(c, "<f4"), np.array(f, "<u2")


def light(pid: str, path: Path, mesh: tuple) -> None:
    raw = path.read_bytes()
    size = struct.unpack("<I", raw[12:16])[0]
    j, body = json.loads(raw[20:20 + size]), bytearray(raw[28 + size:])
    m = j["meshes"][0]
    if len(m["primitives"]) != 1:
        raise SystemExit(f"{path.name} has a second surface already: run export.py first")
    v, n, c, f = mesh
    head = [j["nodes"][k]["name"] for k in j["skins"][0]["joints"]].index("Head")
    joints, weights = np.zeros((len(v), 4), np.uint8), np.zeros((len(v), 4), "<f4")
    joints[:, 0], weights[:, 0] = head, 1.0

    def acc(x: np.ndarray, kind: int, shape: str, box: bool = False) -> int:
        body.extend(b"\0" * (-len(body) % 4))
        j["bufferViews"].append({"buffer": 0, "byteOffset": len(body), "byteLength": x.nbytes})
        body.extend(x.tobytes())
        j["accessors"].append({"bufferView": len(j["bufferViews"]) - 1, "componentType": kind, "count": len(x), "type": shape,
                               **({"min": x.min(0).tolist(), "max": x.max(0).tolist()} if box else {})})
        return len(j["accessors"]) - 1

    j["materials"].append({"name": f"mat_{pid}_eyes", "emissiveFactor": RED, "pbrMetallicRoughness": {"baseColorFactor": [*RED, 1.0], "metallicFactor": 0.0}})
    q = {"attributes": {"POSITION": acc(v, 5126, "VEC3", True), "NORMAL": acc(n, 5126, "VEC3"), "COLOR_0": acc(c, 5126, "VEC3"),
                        "TEXCOORD_0": acc(np.zeros((len(v), 2), "<f4"), 5126, "VEC2"),
                        "JOINTS_0": acc(joints, 5121, "VEC4"), "WEIGHTS_0": acc(weights, 5126, "VEC4")},
         "indices": acc(f.reshape(-1, 1), 5123, "SCALAR"), "material": len(j["materials"]) - 1}
    moves = len(m["primitives"][0].get("targets", []))         # every surface of a mesh has the same blend shapes: here they move nothing
    if moves:
        still = acc(np.zeros_like(v), 5126, "VEC3", True)
        q["targets"] = [{"POSITION": still, "NORMAL": still} for _ in range(moves)]
    m["primitives"].append(q)
    body.extend(b"\0" * (-len(body) % 4))
    j["buffers"] = [{"byteLength": len(body)}]
    text = json.dumps(j, separators=(",", ":")).encode()
    text += b" " * (-len(text) % 4)
    path.write_bytes(struct.pack("<4sII", b"glTF", 2, 28 + len(text) + len(body)) + struct.pack("<I4s", len(text), b"JSON") + text
                     + struct.pack("<I4s", len(body), b"BIN\0") + bytes(body))
    print(path.name, "eyes", len(f), "triangles")


if __name__ == "__main__":
    rec = recipe(sys.argv[1])
    mesh = caps(Person(recipe(wearer(rec))))
    stem = str(ROOT / "assets/forged/characters/{0}/{0}".format(rec["id"]))
    light(rec["id"], Path(stem + ".glb"), mesh)
    light(rec["id"], Path(stem + "_light.glb"), mesh)
