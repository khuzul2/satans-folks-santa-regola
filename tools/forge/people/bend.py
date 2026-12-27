"""Step 1b: how a long skirt falls when its wearer sits, kneels, walks or bends down. Writes <work>/bend_<shape>.npz.

Weighted to the bones alone a skirt either lets the legs through or turns into trousers. So the cloth of step 1 falls once more over the legs of
poses out of the game's own clips (recipes/leg_poses.json, made by leg_poses.py), and export.py stores what the bones get wrong there as
blend shapes; src/ai/skirt_bend.gd turns them on with the legs.
`python3 bend.py <id> [shape ...]` runs the poses side by side, `python3 bend.py <id> = <shape>` one of them here.
"""
import subprocess
import sys
from concurrent.futures import ThreadPoolExecutor

from base import *

from scipy.spatial import cKDTree

from cloth import clothe, collider, relax

SHAPES = json.loads((HERE / "recipes/leg_poses.json").read_text(encoding="utf-8"))
AT_ONCE, REST = 4, {"sit": 66, "kneel": 66, "half": 66, "stoop": 60, "guard": 60, "claw": 90, "rake": 90, "reap": 90, "rend": 90}      # frames until the cloth has come to rest
SMALL = ("stand", "walk_l", "walk_r")                      # a tunic above the knee needs no shape for these
FIGHT = ("run_l", "run_r", "guard", "smash", "lunge", "brace", "slash")       # for a recipe that says "fights"; the last four only for these
OWN = ("claw", "rake", "reap", "rend")                             # only for a recipe that names them in "bends": strides so wide that quicker legs slip out of the hem
MOVE = {n: 60 if n in OWN else 24 for n in SHAPES}         # frames the legs take
COARSE = 0.42                                              # of the cloth's polygons: the light mesh it is read from is no finer


def pose(P, frame, turn) -> None:
    """The legs of a clip against the hips, on this person's own bones."""
    arm = P.arm
    bpy.context.scene.frame_set(frame)
    for n in (f"{b}_{s}" for b in ("thigh", "calf", "foot", "ball") for s in "lr"):
        pb = arm.pose.bones[n]
        pb.rotation_mode = "QUATERNION"
        bpy.context.view_layer.update()
        if turn:
            m = Matrix(turn[n]) @ pb.bone.matrix_local.to_3x3()
            pb.matrix = Matrix.Translation(pb.matrix.to_translation()) @ m.to_4x4()
            pb.location = (0, 0, 0)
        pb.keyframe_insert("rotation_quaternion", frame=frame)
    bpy.context.view_layer.update()


class Layer:
    """The hanging part of a garment, coarser, as it lay at the end of step 1."""

    def __init__(self, C, g, low, share) -> None:
        n = self.name = g["name"]
        v, f, w = C[n + ".v"], faces(C[n + ".f"]), C[n + ".w"]
        keep = [q for q in f if all(low[i] for i in q)]
        k = sorted({i for q in keep for i in q})
        back = {a: b for b, a in enumerate(k)}
        o = self.o = obj(n, v[k], [[back[i] for i in q] for q in keep])
        if share < 1:
            m = o.modifiers.new("d", "DECIMATE")
            m.ratio = share
            bpy.context.view_layer.objects.active = o
            bpy.ops.object.modifier_apply(modifier="d")
        self.start = co(o)
        self.sewn = C[n + ".i"][cKDTree(v).query(self.start)[1], 2]              # how high it was before it sagged: a smock without a belt hangs lower
        T = np.einsum("vb,bij->vij", nearest_weights(self.start, v, f, w), C["mats"])
        self.rest = np.einsum("vij,vj->vi", np.linalg.inv(T), np.c_[self.start, np.ones(len(T))])[:, :3]      # the same cloth in the T-pose
        o.data.calc_loop_triangles()
        self.tris = np.array([list(t.vertices) for t in o.data.loop_triangles])

    def fall(self, held, **k) -> None:
        pin = self.o.vertex_groups.new(name="pin")
        pin.add([int(i) for i in np.nonzero(held)[0]], 1.0, "REPLACE")
        clothe(self.o, 100, 0.0, pin="pin", **k)


def run(rec: dict, name: str) -> None:
    d, S = WORK / rec["id"], SHAPES[name]
    C = np.load(d / "cloth.npz")
    P = Person(rec)
    belt = float(C["belt"])
    dress = next(q for q in rec["garments"] if q["kind"] == "dress")
    init = C[dress["name"] + ".i"]
    skirt = Layer(C, dress, (init[:, 2] < belt + 0.03) & (abs(init[:, 0]) < 0.6), COARSE)
    body = obj("body", P.v, P.f)
    weights(body, P.names, P.w)
    rig(body, P.arm)
    relax(P, 1)
    pose(P, 1, None)
    move = MOVE[name]
    pose(P, move, S["turn"])
    collider(body, 0.018 if rec.get("fights") else 0.008, 6)          # fighters are seen between these poses more than in them
    # the hips stay where they are: it is the plumb line that tips, and the ground comes up to the feet or knees
    down = np.array(S["down"])
    bpy.context.scene.gravity = tuple(down * 9.81)
    bpy.ops.mesh.primitive_plane_add(size=6)
    floor = bpy.context.object
    floor.rotation_euler = Vector(tuple(-down)).to_track_quat("Z", "Y").to_euler()
    collider(floor, 0.004, 20)
    used, hip = P.used, np.array(P.head["pelvis"])
    for fr in range(1, move + 1, 3):
        bpy.context.scene.frame_set(fr)
        floor.location = tuple(hip + down * (float(((baked(body)[used] - hip) @ down).max()) + 0.004))
        floor.keyframe_insert("location", frame=fr)
    bpy.context.scene.frame_set(1)
    skirt.fall((skirt.start[:, 2] > belt - 0.012) | (skirt.sewn > belt - 0.012), bend=5, mass=0.35, quality=12 if name in OWN else 6, touch=5 if name in OWN else 2)
    layers = [skirt]
    for g in rec["garments"]:                              # what hangs over the skirt falls with it
        v = C[g["name"] + ".v"]
        if g["kind"] not in ("apron", "wrap") or v[:, 2].min() > P.z(0.80):
            continue
        collider(layers[-1].o, 0.004, 8)
        top = belt if g["kind"] == "apron" else P.z(1.25)
        q = Layer(C, g, v[:, 2] < top + 0.03, min(1.0, 5000 / len(v)))
        q.fall(q.start[:, 2] > top - 0.012, bend=6, mass=0.3, quality=6, air=4)
        layers.append(q)
    for fr in range(1, REST.get(name, 48) + 1):
        bpy.context.scene.frame_set(fr)
    mats = np.array([np.array(P.arm.pose.bones[n].matrix @ P.arm.data.bones[n].matrix_local.inverted()) for n in P.names])
    pack = {f"{q.name}.{k}": x for q in layers for k, x in (("rest", q.rest), ("tris", q.tris), ("v", baked(q.o)))}
    np.savez(d / f"bend_{name}.npz", mats=mats, body=baked(body), order=[q.name for q in layers], **pack)


if __name__ == "__main__":
    R = recipe(sys.argv[1])
    if "=" in sys.argv:
        run(R, sys.argv[-1])
    else:
        def one(n: str) -> int:
            with open(WORK / R["id"] / f"bend_{n}.log", "w") as log:
                return subprocess.call([sys.executable, __file__, R["id"], "=", n], stdout=log, stderr=log)
        short = next(g for g in R["garments"] if g["kind"] == "dress")["hem"] > 0.5 and all(g["kind"] != "wrap" or g["hem_back"] > 0.8 for g in R["garments"])
        names = sys.argv[2:] or R.get("bends") or (list(FIGHT) if R.get("fights") else [n for n in SHAPES if n not in FIGHT[3:] + OWN and not (short and n in SMALL)])
        for old in (WORK / R["id"]).glob("bend_*.npz"):
            if old.stem[5:] not in (SHAPES if sys.argv[2:] else names):
                old.unlink()
        with ThreadPoolExecutor(AT_ONCE) as pool:
            bad = [n for n, r in zip(names, pool.map(one, names)) if r]
        if bad:
            raise SystemExit(f"these poses failed: {bad}")
