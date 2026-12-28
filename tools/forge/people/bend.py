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
AT_ONCE, REST = 4, {"sit": 66, "kneel": 66, "half": 66, "stoop": 60, "guard": 60, "claw": 90, "rake": 90, "reap": 90, "rend": 90, "zeal": 90, "heave": 90, "scythe": 90, "swing": 90, "crouch": 90, "sidle": 90, "sidle_r": 90, "hew": 90, "jab": 90, "pick": 90, "well": 74}      # frames: until the cloth has come to rest
# The stone he sits on (frame, metres below its place). It comes from below and only once the legs are up, so the skirt lies between it and the
# thighs and falls before it, and what hangs from the shoulders falls behind it into the well.
GROUND_BY = 60
UNDER_SKIRT, UNDER_CLOAK = ((1, 0.60), (28, 0.60), (GROUND_BY, 0)), ((1, 0.60), (12, 0.60), (44, 0))
ONE = ("well",)                                            # the whole body's pose out of one clip: only for a recipe that names it in "sits"
SMALL = ("stand", "walk_l", "walk_r")                      # a tunic above the knee needs no shape for these
FIGHT = ("run_l", "run_r", "guard", "smash", "lunge", "brace", "slash")       # for a recipe that says "fights"; the last four only for these
OWN = ("claw", "rake", "reap", "rend", "zeal", "heave", "scythe", "swing", "crouch", "sidle", "sidle_r", "hew", "jab", "pick")         # only for a recipe that names them in "bends": strides so wide that quicker legs slip out of the hem
MOVE = {n: 60 if n in OWN else 24 for n in SHAPES}         # frames the legs take
COARSE = 0.42                                              # of the cloth's polygons: the light mesh it is read from is no finer


def pose(P, frame, turn, names) -> None:
    """The legs of a clip (or all it turns) against the hips, on this person's own bones; `names` from the hips outward."""
    arm = P.arm
    bpy.context.scene.frame_set(frame)
    for n in names:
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

    def __init__(self, C, g, low, share, P=None) -> None:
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
        if P:                                              # its upper edge goes with the trunk
            setco(o, self.rest)
            weights(o, P.names, nearest_weights(self.start, v, f, w))
            rig(o, P.arm)
        o.data.calc_loop_triangles()
        self.tris = np.array([list(t.vertices) for t in o.data.loop_triangles])

    def fall(self, held, frames, **k) -> None:
        pin = self.o.vertex_groups.new(name="pin")
        pin.add([int(i) for i in np.nonzero(held)[0]], 1.0, "REPLACE")
        clothe(self.o, frames, 0.0, pin="pin", **k)


def stone(P, S, name, way) -> "bpy.types.Object":
    """The ring he sits on, in the space of his hips. `way`: (frame, metres below its place)."""
    down, middle, (r0, r1) = Vector(S["down"]), Vector(S["rim"]["middle"]), S["rim"]["radii"]
    a = np.linspace(0, 2 * np.pi, 64, endpoint=False)
    v = np.concatenate([np.stack([r * np.sin(a), -r * np.cos(a), np.full(64, z)], 1) for r, z in ((r0, -0.4), (r0, 0), (r1, 0), (r1, -0.4))])
    f = [(k * 64 + i, k * 64 + (i + 1) % 64, (k + 1) % 4 * 64 + (i + 1) % 64, (k + 1) % 4 * 64 + i) for k in range(4) for i in range(64)]
    o = obj(name, v, f)
    o.rotation_euler = (-down).to_track_quat("Z", "Y").to_euler()
    collider(o, 0.006, 10)
    for fr, low in way:
        o.location = middle + down * low
        o.keyframe_insert("location", frame=fr)
    return o


def only(cloth, on) -> None:
    """The cloth touches these and nothing else."""
    c = bpy.data.collections.new(cloth.name + "_on")
    for o in on:
        c.objects.link(o)
    cloth.modifiers["cloth"].collision_settings.collection = c


def run(rec: dict, name: str) -> None:
    d, S = WORK / rec["id"], SHAPES[name]
    C = np.load(d / "cloth.npz")
    P = Person(rec)
    belt = float(C["belt"])
    dress = next(q for q in rec["garments"] if q["kind"] == "dress")
    init = C[dress["name"] + ".i"]
    whole = P if name in ONE else None
    skirt = Layer(C, dress, (init[:, 2] < belt + 0.03) & (abs(init[:, 0]) < 0.6), COARSE, whole)
    body = obj("body", P.v, P.f)
    weights(body, P.names, P.w)
    rig(body, P.arm)
    relax(P, 1)
    pose(P, 1, None, S["turn"])
    move = MOVE[name]
    pose(P, move, S["turn"], S["turn"])
    collider(body, 0.018 if rec.get("fights") else 0.008, 6)          # fighters are seen between these poses more than in them
    # the hips stay where they are: it is the plumb line that tips, and the ground comes up to the feet or knees
    down = np.array(S["down"])
    bpy.context.scene.gravity = tuple(down * 9.81)
    bpy.ops.mesh.primitive_plane_add(size=6)
    floor = bpy.context.object
    floor.rotation_euler = Vector(tuple(-down)).to_track_quat("Z", "Y").to_euler()
    late = 0.35 if "rim" in S else 0.0                        # sat down low, the hem would stand on the ground and hold the skirt back from the knees
    collider(floor, 0.004, 20 if not late else 5)
    used, hip = P.used, np.array(P.head["pelvis"])
    for fr in range(1, move + 1, 3):
        bpy.context.scene.frame_set(fr)
        floor.location = tuple(hip + down * (float(((baked(body)[used] - hip) @ down).max()) + 0.004 + late))
        floor.keyframe_insert("location", frame=fr)
    if late:
        floor.location = tuple(np.array(floor.location) - down * late)
        floor.keyframe_insert("location", frame=GROUND_BY)
    bpy.context.scene.frame_set(1)
    last = REST.get(name, 48)
    skirt.fall((skirt.start[:, 2] > belt - 0.012) | (skirt.sewn > belt - 0.012), max(70, last), bend=5, mass=0.35, quality=12 if name in OWN else 6,
               touch=5 if name in OWN else 2)
    layers = [skirt]
    for g in rec["garments"]:                              # what hangs over the skirt falls with it
        v = C[g["name"] + ".v"]
        if g["kind"] not in ("apron", "wrap") or v[:, 2].min() > P.z(0.80):
            continue
        collider(layers[-1].o, 0.004, 8)
        top = belt if g["kind"] == "apron" else P.z(1.25)
        if whole and g["kind"] == "wrap":                  # with the arms in their places it falls anew from the collar down
            top = P.z(1.46)
        q = Layer(C, g, v[:, 2] < top + (9 if whole else 0.03), min(1.0, (7000 if whole else 5000) / len(v)), whole)
        q.fall(q.start[:, 2] > top - 0.012, max(70, last), bend=6, mass=0.3, quality=6, air=4)
        layers.append(q)
    if "rim" in S:
        arm = P.w[:, [i for i, n in enumerate(P.names) if n.split("_")[0] in ("upperarm", "lowerarm", "hand") + FINGERS]].sum(1)
        trunk = obj("trunk", P.v, [q for q in P.f if all(arm[i] < 0.3 for i in q)])      # (the hand would drag the skirt along on its way to the lap)
        weights(trunk, P.names, P.w)
        rig(trunk, P.arm)
        collider(trunk, 0.008, 6)
        only(skirt.o, [trunk, floor, stone(P, S, "stone", UNDER_SKIRT)])
        for q in layers[1:]:
            only(q.o, [body, floor, skirt.o, stone(P, S, "stone_" + q.name, UNDER_CLOAK)])
    for fr in range(1, last + 1):
        bpy.context.scene.frame_set(fr)
    mats = np.array([np.array(P.arm.pose.bones[n].matrix @ P.arm.data.bones[n].matrix_local.inverted()) for n in P.names])
    pack = {f"{q.name}.{k}": x for q in layers for k, x in (("rest", q.rest), ("start", q.start), ("tris", q.tris), ("v", baked(q.o)))}
    np.savez(d / f"bend_{name}.npz", whole=name in ONE, mats=mats, body=baked(body), order=[q.name for q in layers], **pack)


if __name__ == "__main__":
    R = recipe(sys.argv[1])
    if "=" in sys.argv:
        run(R, sys.argv[-1])
    else:
        def one(n: str) -> int:
            with open(WORK / R["id"] / f"bend_{n}.log", "w") as log:
                return subprocess.call([sys.executable, __file__, R["id"], "=", n], stdout=log, stderr=log)
        short = next(g for g in R["garments"] if g["kind"] == "dress")["hem"] > 0.5 and all(g["kind"] != "wrap" or g["hem_back"] > 0.8 for g in R["garments"])
        names = sys.argv[2:] or R.get("bends") or (list(FIGHT) if R.get("fights") else [n for n in SHAPES if n not in FIGHT[3:] + OWN + ONE and not (short and n in SMALL)]) + R.get("sits", [])
        for old in (WORK / R["id"]).glob("bend_*.npz"):
            if old.stem[5:] not in (SHAPES if sys.argv[2:] else names):
                old.unlink()
        with ThreadPoolExecutor(AT_ONCE) as pool:
            bad = [n for n, r in zip(names, pool.map(one, names)) if r]
        if bad:
            raise SystemExit(f"these poses failed: {bad}")
