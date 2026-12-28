"""First-person arms from the artist's model (art-direction.md 5.5; P3-R).

Source: "First Person arms" by DJMaesen, CC BY 4.0 (https://sketchfab.com/3d-models/first-person-arms-e3c42c05b22944e5839deb8e003f0987),
in the private asset library as pack djmaesen-first-person-arms (original FBX in incoming/djmaesen_first_person_arms/ of the library clone,
default C:\\dev\\_assets_for_games or %ASSET_LIBRARY%). The FBX is never committed; the files written here are modified copies (CREDITS.md).

Run: python tools/gd.py forge tools/forge/forge_fp_arms_artist.py content_src/models/held/fp_arms.recipe.json
(the recipe argument is only used for the name; pass any existing json). Since the film arms (tools/forge/arms, 2026-12-28) the game no longer shows this
model: only its skeleton, its rest pose and the hand poses solved on it are used. Writes content_src/models/arms/: fp_arms_skeleton.glb, the graded maps
fp_skin_*.png (for the pose pictures only, not committed) and the report fp_arms_skeleton.json; and assets/forged/fp_arms/fp_arms_poses.json.

Method, in order:
 1. The FBX is imported (its armature object carries scale 0.01 and a 90 degree turn: both are applied, the result is in metres). The IK
    empties are dropped. The artist's pose (arms forward, palms down) is the rest pose: the evaluated, posed mesh and the posed bone
    heads are used.
 2. The model is scaled by HAND_K about each shoulder (a real adult hand, see below) and the upper arm and forearm are stretched along their
    own axes to the lengths the game's content was authored for (UPPER_LEN_M, LOWER_LEN_M, SHOULDER_X: CombatFeel.arms_scale 1.25 and
    BuildCombatContent.ARM_LENGTH_M). The mesh follows by linear blend skinning of the artist's own weights. The hand is never
    scaled separately from the wrist: CombatFeel.hand_scale is 1.0, nothing is pre-divided.
 3. A new skeleton is built with the names FpArms reads (upperarm_l/r, lowerarm_l/r, hand_l/r, index_/middle_/ring_/pinky_ 01..03, thumb_ 01..03,
    palm_l/r, clavicle_l/r, spine_03). The fourth finger bone is a tip with no weights: it becomes an unused leaf at the fingertip (index_04_leaf_l ...; the tip rides on joint 3). ring and
    pinky are parented to the hand, not to the palm bone, so that FpArms' chains (parent = hand) are exact.
 4. One mesh, one surface, UV "UVW" kept. The maps are graded to the art direction by fp_arms_grade.py.
 5. P3-U: the hand poses (fist round a 3 cm handle, pole grip, bow grip, string hook, lantern bail, relaxed) are solved by fp_arms_poses.py against test cylinders and written
    to fp_arms_poses.json with each pose's grip socket (the handle's frame). `python tools/gd.py forge tools/forge/fp_arms_pose_lab.py x -- ...` or Blender directly
    runs the pose lab, which renders the poses with their cylinders (see fp_arms_pose_lab.py).
"""
from __future__ import annotations

import json
import math
import os
import sys
from pathlib import Path

import bpy
import numpy as np
from mathutils import Vector

sys.path.insert(0, str(Path(__file__).resolve().parent))
import forge_common as fc  # noqa: E402
import fp_arms_grade as grade  # noqa: E402
import fp_arms_poses as poses  # noqa: E402

LIB = Path(os.environ.get("ASSET_LIBRARY", r"C:\dev\_assets_for_games"))
SRC = LIB / "incoming" / "djmaesen_first_person_arms"
FBX = SRC / "source" / "fpsarms.fbx"
TEX = SRC / "textures"
OUT = fc.ROOT / "content_src" / "models" / "arms"

HAND_K = 0.85                     # the artist's hand is 0.21 m from wrist to middle fingertip, 0.08 m across the palm: x1.25 (arms_scale) x0.85 = 0.22 / 0.085 m
UPPER_LEN_M = 0.2512              # model metres before arms_scale; with LOWER_LEN_M they sum to BuildCombatContent.ARM_LENGTH_M 0.4947
LOWER_LEN_M = 0.2435
SHOULDER_X = 0.212                # BuildCombatContent.SHOULDER_X 0.265 / arms_scale 1.25
TRI_BUDGET = 20000
UV2 = (0.5 / 16.0, 0.8)           # master_skin: segment 0, a little wear (the exporter writes 1 - v)
FLIP_NORMAL_Y = False
ALBEDO_SIZE = 2048
SMALL_SIZE = 1024
ALBEDO_MAPS = ("fp_skin_albedo.png", "fp_skin_albedo_dusk2.png", "fp_skin_albedo_dusk1.png", "fp_skin_albedo_day.png")     # night to day (FpArms.ALBEDO_MAPS)

FINGER_NAMES = {"point": "index", "middle": "middle", "ring": "ring", "pink": "pinky"}


def new_name(old: str) -> str | None:
    """L_arm -> upperarm_l ...; None for bones that do not exist in the game rig (the tips)."""
    side = "_" + old[0].lower()
    base = old[2:]
    fixed = {"arm": "upperarm", "elbow": "lowerarm", "wrist": "hand", "palm": "palm"}
    if base in fixed:
        return fixed[base] + side
    if base.startswith("thumb"):
        k = int(base[5:])
        return f"thumb_0{k}{side}" if k <= 3 else None
    for src, dst in FINGER_NAMES.items():
        if base.startswith(src):
            k = int(base[len(src):])
            return f"{dst}_0{k}{side}" if k <= 3 else None
    raise ValueError(old)


def bone_class(old: str) -> str:
    base = old[2:]
    return "up" if base == "arm" else "low" if base == "elbow" else "hand"


def load_png(path: Path) -> np.ndarray:
    img = bpy.data.images.load(str(path), check_existing=False)
    img.colorspace_settings.name = "Non-Color"
    w, h = img.size
    arr = np.empty(w * h * 4, dtype=np.float32)
    img.pixels.foreach_get(arr)
    bpy.data.images.remove(img)
    return arr.reshape(h, w, 4)[::-1]          # Blender rows run bottom to top: row 0 = top of the picture


def write_png(path: Path, arr: np.ndarray) -> None:
    a = np.clip(np.rint(arr * 255.0), 0, 255).astype(np.uint8)
    if a.ndim == 2:
        a = np.repeat(a[:, :, None], 3, axis=2)
    fc._write_png(path, np.ascontiguousarray(a[:, :, :3]))


def shrink(a: np.ndarray, size: int) -> np.ndarray:
    f = a.shape[0] // size
    if f <= 1:
        return a
    return a.reshape(size, f, size, f, *a.shape[2:]).mean(axis=(1, 3))


def read_source() -> dict:
    fc.reset_scene()
    bpy.ops.import_scene.fbx(filepath=str(FBX))
    arm = next(o for o in bpy.data.objects if o.type == "ARMATURE")
    mesh = next(o for o in bpy.data.objects if o.type == "MESH")
    mw = arm.matrix_world
    heads: dict[str, Vector] = {}
    tails: dict[str, Vector] = {}
    for pb in arm.pose.bones:
        heads[pb.name] = mw @ pb.head
        tails[pb.name] = mw @ pb.tail
    dg = bpy.context.evaluated_depsgraph_get()
    ev = mesh.evaluated_get(dg).to_mesh()
    co = np.array([tuple(mesh.matrix_world @ v.co) for v in ev.vertices], dtype=np.float64)
    names = [g.name for g in mesh.vertex_groups]
    wts: list[dict[str, float]] = []
    for v in mesh.data.vertices:
        wts.append({names[g.group]: g.weight for g in v.groups if g.weight > 1e-5})
    uv = mesh.data.uv_layers[0]
    faces = [tuple(mesh.data.loops[li].vertex_index for li in range(p.loop_start, p.loop_start + p.loop_total)) for p in mesh.data.polygons]
    loop_uv = [[tuple(uv.data[li].uv) for li in range(p.loop_start, p.loop_start + p.loop_total)] for p in mesh.data.polygons]
    fc.log(f"source: {len(co)} verts, {len(faces)} faces, {len(names)} groups, custom normals {mesh.data.has_custom_normals}")
    for o in list(bpy.data.objects):                       # the artist's armature, mesh and IK empties: only data is kept
        bpy.data.objects.remove(o)
    return {"co": co, "weights": wts, "faces": faces, "uv": loop_uv, "heads": heads, "tails": tails}


class Side:
    """The map that takes the artist's posed left or right arm to the game's proportions."""

    def __init__(self, src: dict, p: str):
        h = src["heads"]
        self.p = p
        self.S, self.E, self.W = (np.array(h[p + n]) for n in ("arm", "elbow", "wrist"))
        sgn = 1.0 if p == "L_" else -1.0
        self.sgn = sgn
        k = HAND_K
        self.a1 = (self.E - self.S) / np.linalg.norm(self.E - self.S)
        self.a2 = (self.W - self.E) / np.linalg.norm(self.W - self.E)
        self.s_up = UPPER_LEN_M / (np.linalg.norm(self.E - self.S) * k)
        self.s_low = LOWER_LEN_M / (np.linalg.norm(self.W - self.E) * k)
        self.S2 = np.array([sgn * SHOULDER_X, self.S[1] * k, self.S[2] * k])
        self.E2 = self.S2 + k * self.s_up * (self.E - self.S)
        self.W2 = self.E2 + k * self.s_low * (self.W - self.E)

    def up(self, v: np.ndarray) -> np.ndarray:
        d = v - self.S
        return self.S2 + HAND_K * (d + (self.s_up - 1.0) * (d @ self.a1)[..., None] * self.a1) if d.ndim > 1 else \
            self.S2 + HAND_K * (d + (self.s_up - 1.0) * float(d @ self.a1) * self.a1)

    def low(self, v: np.ndarray) -> np.ndarray:
        d = v - self.E
        return self.E2 + HAND_K * (d + (self.s_low - 1.0) * (d @ self.a2)[..., None] * self.a2) if d.ndim > 1 else \
            self.E2 + HAND_K * (d + (self.s_low - 1.0) * float(d @ self.a2) * self.a2)

    def hand(self, v: np.ndarray) -> np.ndarray:
        return self.W2 + HAND_K * (v - self.W)

    def by_class(self, cls: str, v: np.ndarray) -> np.ndarray:
        return {"up": self.up, "low": self.low, "hand": self.hand}[cls](v)


def deform(src: dict, sides: dict[str, Side]) -> np.ndarray:
    co = src["co"]
    out = np.zeros_like(co)
    unweighted = 0
    for i, w in enumerate(src["weights"]):
        p = "L_" if co[i, 0] > 0 else "R_"
        sd = sides[p]
        acc = {"up": 0.0, "low": 0.0, "hand": 0.0}
        for g, val in w.items():
            if g.startswith(p):
                acc[bone_class(g)] += val
        tot = sum(acc.values())
        if tot < 1e-6:
            unweighted += 1
            acc["up"], tot = 1.0, 1.0
        v = co[i]
        out[i] = sum((val / tot) * sd.by_class(c, v) for c, val in acc.items() if val > 0.0)
    if unweighted:
        fc.log(f"{unweighted} vertices without weights went with the upper arm")
    return out


def build_armature(src: dict, sides: dict[str, Side]) -> bpy.types.Object:
    data = bpy.data.armatures.new("Armature")
    arm = bpy.data.objects.new("Armature", data)
    bpy.context.scene.collection.objects.link(arm)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="EDIT")
    eb = data.edit_bones
    h = src["heads"]
    t = src["tails"]

    def add(name: str, head: np.ndarray, tail: np.ndarray, parent: str | None) -> None:
        b = eb.new(name)
        b.head = Vector(head)
        d = np.array(tail) - np.array(head)
        if np.linalg.norm(d) < 0.01:
            d = d / max(np.linalg.norm(d), 1e-9) * 0.01 if np.linalg.norm(d) > 1e-9 else np.array([0.0, -0.01, 0.0])
            tail = np.array(head) + d
        b.tail = Vector(tail)
        b.roll = 0.0
        if parent:
            b.parent = eb[parent]

    s_l, s_r = sides["L_"], sides["R_"]
    mid = (s_l.S2 + s_r.S2) * 0.5
    add("spine_03", mid - np.array([0.0, 0.0, 0.08]), mid, None)
    for p, sd in sides.items():
        sfx = "_" + p[0].lower()
        add("clavicle" + sfx, mid, sd.S2, "spine_03")
        add("upperarm" + sfx, sd.S2, sd.E2, "clavicle" + sfx)
        add("lowerarm" + sfx, sd.E2, sd.W2, "upperarm" + sfx)
        wrist_tail = sd.hand(np.array(t[p + "wrist"]))
        add("hand" + sfx, sd.W2, wrist_tail, "lowerarm" + sfx)
        add("palm" + sfx, sd.hand(np.array(h[p + "palm"])), sd.hand(np.array(t[p + "palm"])), "hand" + sfx)
        for src_name in ("thumb", "point", "middle", "ring", "pink"):
            for k in (1, 2, 3):
                old = f"{p}{src_name}{k}"
                nxt = f"{p}{src_name}{k + 1}"
                tail = np.array(h[nxt]) if k < 3 else np.array(t[nxt])
                add(new_name(old), sd.hand(np.array(h[old])), sd.hand(tail),
                    "hand" + sfx if k == 1 else new_name(f"{p}{src_name}{k - 1}"))
            # the tip: a leaf with no weights at the end of joint 3 (the tests and captures read the fingertip from it)
            leaf = new_name(f"{p}{src_name}1").replace("_01", "_04_leaf")
            tip = sd.hand(np.array(t[f"{p}{src_name}4"]))
            add(leaf, tip, tip + (tip - sd.hand(np.array(h[f"{p}{src_name}4"]))) * 0.3,
                new_name(f"{p}{src_name}3"))
    bpy.ops.object.mode_set(mode="OBJECT")
    return arm


SMOOTH_FACTOR = 0.6               # P3-S: the artist's finger joints are near-hard weights (one bone per segment): at a curl of several radians they fold like
SMOOTH_PASSES = 6                 # cracked plates. A light smoothing of the finger groups only (not the palm, wrist or forearm) rounds the knuckles.


def smooth_finger_weights(src: dict) -> list[dict[str, float]]:
    """Returns the source weights with the finger groups smoothed over the mesh edges (the palm, wrist and forearm groups are untouched)."""
    n = len(src["weights"])
    nb: list[set[int]] = [set() for _ in range(n)]
    for f in src["faces"]:
        for i in range(len(f)):
            nb[f[i]].add(f[(i + 1) % len(f)])
            nb[f[i]].add(f[i - 1])
    wts = [dict(w) for w in src["weights"]]
    fingers = sorted({g for w in wts for g in w if g[2:].startswith(("thumb", "point", "middle", "ring", "pink"))})
    for _ in range(SMOOTH_PASSES):
        cur = [dict(w) for w in wts]
        for v in range(n):
            if not nb[v]:
                continue
            for g in fingers:
                mean = sum(cur[u].get(g, 0.0) for u in nb[v]) / len(nb[v])
                val = cur[v].get(g, 0.0) * (1.0 - SMOOTH_FACTOR) + mean * SMOOTH_FACTOR
                if val > 1e-4:
                    wts[v][g] = val
                else:
                    wts[v].pop(g, None)
    fc.log(f"smoothed finger weights: {SMOOTH_FACTOR} x {SMOOTH_PASSES}")
    smooth_left_thenar(wts, nb)
    return wts


THENAR_PASSES = 8
THENAR_RINGS = 2


def smooth_left_thenar(wts: list[dict[str, float]], nb: list[set[int]]) -> None:
    """P3-V: at the root of the LEFT thumb the artist's skin jumps from thumb to forearm inside one 4 mm edge, which tore to 3.3 times its length when the wrist rolled.
    Every group is smoothed there (the skin that follows both bones, and two rings round it). The right hand has no such jump and is not touched."""
    core = {v for v, w in enumerate(wts) if w.get("L_elbow", 0.0) > 0.03 and w.get("L_thumb1", 0.0) > 0.03}
    region = set(core)
    for _ in range(THENAR_RINGS):
        region |= {u for v in region for u in nb[v]}
    order = sorted(region)
    for _ in range(THENAR_PASSES):
        cur = {v: dict(wts[v]) for v in region | {u for v in region for u in nb[v]}}
        for v in order:
            groups = sorted({g for u in (v, *nb[v]) for g in cur[u]})
            new = {g: 0.5 * cur[v].get(g, 0.0) + 0.5 * sum(cur[u].get(g, 0.0) for u in sorted(nb[v])) / len(nb[v]) for g in groups}
            wts[v] = {g: x for g, x in new.items() if x > 1e-4}
    fc.log(f"smoothed the left thenar: {len(core)} vertices and {THENAR_RINGS} rings ({len(region)}) x {THENAR_PASSES}")


ELBOW_STEEP = 28.0                # share of weight per metre of rest length (the glb's metres) above which an elbow edge is too steep
ELBOW_RINGS = 1
ELBOW_KEEP = 0.5


def smooth_steep_elbow(wts: list[dict[str, float]], faces: list, co: np.ndarray) -> None:
    """P3-X2: at the inside of each elbow two edges of 4 to 5 mm carry a jump of 0.15 from the upper arm to the forearm: a bent, rolled arm drew them to 3.5 times
    their length. Those vertices and one ring round them take half of their neighbours' weights, the near neighbours counting most (1 / distance squared)."""
    nb: list[set[int]] = [set() for _ in wts]
    for f in faces:                                                # with the diagonals of the triangles the game draws
        for j in range(1, len(f) - 1):
            for a, b in ((f[0], f[j]), (f[j], f[j + 1]), (f[j + 1], f[0])):
                nb[a].add(b)
                nb[b].add(a)
    for p in ("L_", "R_"):
        up, low = p + "arm", p + "elbow"
        both = [w.get(up, 0.0) > 0.03 and w.get(low, 0.0) > 0.03 for w in wts]
        region = {v for v in range(len(wts)) if both[v] for u in nb[v]
                  if both[u] and abs(wts[u].get(up, 0.0) - wts[v].get(up, 0.0)) > ELBOW_STEEP * float(np.linalg.norm(co[u] - co[v]))}
        core = len(region)
        for _ in range(ELBOW_RINGS):
            region |= {u for v in region for u in nb[v]}
        cur = [dict(w) for w in wts]
        for v in sorted(region):
            near = sorted(nb[v])
            pull = np.array([1.0 / max(float(np.linalg.norm(co[u] - co[v])), 1e-4) ** 2 for u in near])
            pull /= pull.sum()
            groups = sorted({g for u in (v, *near) for g in cur[u]})
            new = {g: ELBOW_KEEP * cur[v].get(g, 0.0) + (1.0 - ELBOW_KEEP) * sum(float(k) * cur[u].get(g, 0.0) for k, u in zip(pull, near)) for g in groups}
            wts[v] = {g: x for g, x in new.items() if x > 1e-4}
        fc.log(f"smoothed the {p[0]} elbow: {core} steep vertices, {len(region)} with their ring")


def make_mesh(src: dict, co: np.ndarray, arm: bpy.types.Object) -> bpy.types.Object:
    me = bpy.data.meshes.new("FPArms")
    me.from_pydata([tuple(c) for c in co], [], src["faces"])
    me.update()
    uv0 = me.uv_layers.new(name="UVW")
    uv2 = me.uv_layers.new(name="UV2")
    li = 0
    for p, uvs in zip(me.polygons, src["uv"]):
        for u in uvs:
            uv0.data[li].uv = u
            uv2.data[li].uv = UV2
            li += 1
        p.use_smooth = True
    obj = bpy.data.objects.new("FPArms", me)
    bpy.context.scene.collection.objects.link(obj)
    groups: dict[str, bpy.types.VertexGroup] = {}
    dropped = 0
    weights = smooth_finger_weights(src)
    smooth_steep_elbow(weights, src["faces"], co)
    for vi, w in enumerate(weights):
        for g, val in w.items():
            nn = new_name(g)
            if nn is None:                                  # the artist's tip joint (4) has no bone in the game: its weight rides on joint 3
                nn = new_name(g[:-1] + "3")
                dropped += 1
            if nn not in groups:
                groups[nn] = obj.vertex_groups.new(name=nn)
            groups[nn].add([vi], val, "ADD")
    mat = bpy.data.materials.new("arms")
    mat.use_nodes = True
    bsdf = next(n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    bsdf.inputs["Base Color"].default_value = (0.22, 0.17, 0.13, 1.0)
    bsdf.inputs["Roughness"].default_value = 1.0
    me.materials.append(mat)
    obj.parent = arm
    mod = obj.modifiers.new("Armature", "ARMATURE")
    mod.object = arm
    return obj


def measure(src: dict, co: np.ndarray, sides: dict[str, Side]) -> dict:
    sd = sides["L_"]
    hand_w = np.array([sum(v for g, v in w.items() if g.startswith("L_") and bone_class(g) == "hand") for w in src["weights"]])
    thumb_w = np.array([sum(v for g, v in w.items() if g.startswith("L_thumb")) for w in src["weights"]])
    left = (co[:, 0] > 0) & (hand_w > 0.5)
    pts = co[left]
    reach = np.linalg.norm(pts - sd.W2, axis=1)
    h = src["heads"]
    knuckle_row = np.array([sd.hand(np.array(h["L_" + n + "1"]))[1] for n in ("point", "pink")]).mean()
    band = left & (np.abs(co[:, 1] - knuckle_row) < 0.012) & (thumb_w < 0.3)
    width = float(np.ptp(co[band, 0])) if band.any() else 0.0
    return {"wrist_to_tip_model_m": round(float(reach.max()), 4), "palm_width_model_m": round(width, 4),
            "upper_len_m": round(float(np.linalg.norm(sd.E2 - sd.S2)), 4), "lower_len_m": round(float(np.linalg.norm(sd.W2 - sd.E2)), 4),
            "shoulder_x_m": round(float(sd.S2[0]), 4)}


def forge_textures(src: dict) -> dict:
    colour = load_png(TEX / "armColor.png")[:, :, :3]
    size = colour.shape[0]
    tris: list[list[tuple[float, float]]] = []
    labs: list[int] = []
    for f, uvs in zip(src["faces"], src["uv"]):
        ups = sum(sum(w.get(g, 0.0) for g in w if bone_class(g) != "hand") for w in (src["weights"][i] for i in f))
        lab = 1 if ups / len(f) > 0.5 else 2
        for j in range(1, len(f) - 1):
            tris.append([uvs[0], uvs[j], uvs[j + 1]])
            labs.append(lab)
    labels = grade.fill_gaps(grade.rasterise_labels(size, np.array(tris), np.array(labs)), 160)
    graded, stats = grade.grade_albedo(colour, labels)
    region = os.environ.get("FP_ARMS_LABELS_OUT")     # P3-45: glove blue, skin red, sleeve green, for tools/capture/fp_glove_capture.gd; never in the repository
    if region:
        write_png(Path(region), shrink(grade.region_map(colour, labels), SMALL_SIZE))
    OUT.mkdir(parents=True, exist_ok=True)
    for name in ("glove_mean_srgb", "skin_mean_srgb"):
        del stats[name]                                       # below, by the hour
    stats["hours"] = {}
    for step, name in enumerate(ALBEDO_MAPS):                 # P3-45: the sleeve is the same in all four
        painted, means = grade.paint_hour(graded, colour, labels, step)
        write_png(OUT / name, shrink(painted, ALBEDO_SIZE))
        stats["hours"][name] = means
    rough = load_png(TEX / "armRoughness.png")[:, :, 0]
    write_png(OUT / "fp_skin_roughness.png", shrink(grade.grade_roughness(rough, labels, colour), SMALL_SIZE))
    normal = load_png(TEX / "armnormal.png")[:, :, :3].copy()
    if FLIP_NORMAL_Y:
        normal[:, :, 1] = 1.0 - normal[:, :, 1]
    write_png(OUT / "fp_skin_normal.png", shrink(normal, ALBEDO_SIZE))
    ao = load_png(TEX / "armAO.png")[:, :, 0]
    write_png(OUT / "fp_skin_ao.png", shrink(ao, SMALL_SIZE))
    stats["size"] = ALBEDO_SIZE
    stats["labels_sleeve_share"] = round(float((labels == 1).sum() / max(1, (labels > 0).sum())), 3)
    return stats


def main() -> None:
    src = read_source()
    sides = {p: Side(src, p) for p in ("L_", "R_")}
    co = deform(src, sides)
    arm = build_armature(src, sides)
    obj = make_mesh(src, co, arm)
    bones = len(arm.data.bones)
    tris = sum(len(f) - 2 for f in src["faces"])
    assert tris <= TRI_BUDGET, f"{tris} triangles over the budget"
    meas = measure(src, co, sides)
    fc.log(f"measures: {meas}")
    tex = forge_textures(src)
    fc.log(f"textures: {tex}")
    lo, hi = fc.bounds(obj)
    glb = OUT / "fp_arms_skeleton.glb"
    fc.export_glb(glb)
    table = poses.write_all({side: poses.Hand(arm, obj, side) for side in ("r", "l")}, fc.ARMS_OUT / "fp_arms_poses.json", fc.log)       # P3-U: the authored grips (slow the first time: cached)
    fc.log(f"poses: {sorted(table['poses'])}")
    rep = {"id": "fp_arms", "kind": "artist_model_regraded", "bones": bones, "triangles": tris, "budget_triangles": TRI_BUDGET,
           "hand_scale_assumed": 1.0, "hand_k": HAND_K, "measures": meas, "textures": tex,
           "bounds": fc.bounds_godot(lo, hi), "materials": ["arms"], "file": glb.relative_to(fc.ROOT).as_posix(), "bytes": glb.stat().st_size,
           "source": "First Person arms by DJMaesen, CC BY 4.0, library pack djmaesen-first-person-arms",
           "units": "metres, Y up, model faces +Z (the game turns it half round); the artist's posed arms are the rest pose; "
                    "no hand pre-division (CombatFeel.hand_scale 1.0)"}
    fc.write_report(OUT / "fp_arms_skeleton.json", rep)
    fc.log(f"fp_arms: tris={tris} bones={bones} bytes={rep['bytes']}")


def textures_only() -> None:
    """P3-X: only the graded maps and their numbers in the report; the model and the poses stay byte for byte (run with FP_ARMS_TEXTURES_ONLY=1)."""
    tex = forge_textures(read_source())
    fc.log(f"textures: {tex}")
    path = OUT / "fp_arms_skeleton.json"
    rep = json.loads(path.read_text(encoding="utf-8"))
    rep["textures"] = tex
    fc.write_report(path, rep)


def model_only() -> None:
    """P3-X2: only fp_arms.glb and its size in the report (run with FP_ARMS_MODEL_ONLY=1): for a change of the arm's weights, which the solved hand poses do not depend on."""
    src = read_source()
    sides = {p: Side(src, p) for p in ("L_", "R_")}
    co = deform(src, sides)
    make_mesh(src, co, build_armature(src, sides))
    glb = OUT / "fp_arms_skeleton.glb"
    fc.export_glb(glb)
    path = OUT / "fp_arms_skeleton.json"
    rep = json.loads(path.read_text(encoding="utf-8"))
    rep["bytes"] = glb.stat().st_size
    fc.write_report(path, rep)


if os.environ.get("FP_ARMS_TEXTURES_ONLY") == "1":
    textures_only()
elif os.environ.get("FP_ARMS_MODEL_ONLY") == "1":
    model_only()
elif os.environ.get("FP_ARMS_NO_MAIN") != "1":
    main()
