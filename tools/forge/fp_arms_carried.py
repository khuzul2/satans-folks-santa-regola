"""P3-V: the CARRIED pose of the first-person arm, authored per weapon in front of the game's own camera. Blender 5.3 only.

Before this the game started from the weapon's carried pose and hung the hand on it, so whatever angle was left landed in the wrist (haft 24 degrees off the forearm,
hand 80 degrees off it). Here the order is the other way round: the forearm comes up out of the bottom corner of the picture, the hand carries straight on from it, the
haft crosses the palm, and the weapon goes where that hand holds it.

Run (repeatable, fixed seeds; the sampled distance to the weapon is cached in %TEMP%/sfsr_pose_cache):
  blender --background --factory-startup --python tools/forge/fp_arms_carried.py -- [--weapon wpn_sword,wpn_bow:drawn] [--render DIR] [--write]
--render writes the game-camera picture and the check views; --write puts the solved weapons into assets/forged/fp_arms/fp_arms_carried.json (the others in it stay
as they are), and only when every check passes, and never when an APPROVED weapon would come out different
(wrist limits, no skin vertex inside any part of the weapon, no edge of 4 mm or more stretched past 3.0, the arm reaches).

Method:
 1. The camera: the viewmodel shader is a pinhole camera again, `equivalent_back_m` behind the eye with a vertical field of view of `equivalent_fov_deg` (16:9).
 2. The grip: the real weapon mesh is laid in the open palm, its haft skewed `alpha` degrees from the knuckle line, and lifted until no palm skin is inside it. Each finger
    then closes on the mesh (signed distance to all its parts together, not a test cylinder); the thumb closes last, bent over its three joints about its own hinge.
 3. The arm: the hand is turned by the haft's direction and the palm's, the fist is put at `screen` and depth `z`, the elbow goes where the forearm points as wanted.
    A two-handed weapon goes the other way: `pose` puts the weapon in front of the camera and both hands are brought to it, inside the same wrist limits.
    The shoulder stays where the game has it (CombatFeel.shoulder_mid). The elbow and forearm frames are those of TwoBoneIk and FpArms.aim_frame.

The bow drawn (STATES, bow_state): the bow stands where PlayerRanged raises it, brought towards the left shoulder until the left wrist is within reach (the wrist rule of
FpRig.fit_grip, NOT its second rule that also keeps the grip itself inside that radius: it would fold the bow arm). Arrow and bent string are solid here, as the game draws them.

Between the states: the bow and the left arm stand still, only the string hand moves. Lerp `nock` and slerp the string hand's `socket` basis between two neighbouring states,
put the hand where that nock lands on the string, lerp `shoulder_offset` and `pole_camera`, and solve the two-bone IK. Lerping the hand itself (arm.hand_r) instead keeps the
pinch within 1 mm of the string over the whole draw, within 0.6 mm by way of half_drawn. The string hand's fingers are the same
in all three states. half_drawn is there for the elbow, which rises on a curve. The left hand holds the bow 4.2 cm lower than when the bow is carried, so that the arrow
passes over its first knuckle: blend its socket from the carried one while the bow is raised.

How a spec in CARRIED is written: `model` (a forged mesh, or two in one frame joined by "+"), `mount` (what FpRig.equip or the off-hand code does to the mesh: yaw and scale
about the grip marker or `grip_at`, then `slide` along Y), `rods` (closed rods added to the mesh: the bow's string), `axis` (the handle's direction towards the thumb when it is
not the weapon's Y), `second` (the other hand; `free` = it holds nothing). A LEFT hand is solved as a right hand in a mirror, so its spec is written in the mirror (x negated).

fp_arms_carried.json (metres, degrees; quaternions x, y, z, w; Godot axes):
  camera, arms_scale, shoulder_mid   the game values the poses were made with: when one of them changes in the game, change it here and run again
  weapons.<weapon id>:
    idle_pose       [x, y, z, pitch, yaw, roll] of the weapon's grip frame in camera space: the layout of WeaponDef.idle_pose, to be used as it is
    weapon_camera   the same transform as an origin and the three basis columns (= hand x socket)
    socket          the weapon's own frame (origin at its grip marker, Y along the haft) in the rest frame of the skeleton: same layout and meaning as `socket` in
                    fp_arms_poses.json. hand bone = weapon frame x (rest_hand^-1 x socket)^-1, with NO slide, shift, roll or automatic overhand roll on top
    bones, pads     the 15 finger joints, exactly as in fp_arms_poses.json (cumulative rotation of the joint relative to the hand; bone basis = rotation x rest basis)
    arm             upperarm_r, lowerarm_r, hand_r in skeleton space: global basis = Basis(rotation) x the bone's global rest basis, global origin = origin
                    (skeleton metres, before arms_scale). Finger bones follow the hand as in FpArms._pose_fingers
    pole_camera     where the elbow points (camera space, in place of CombatFeel.pole_right): two-bone IK with it and the hand above gives `arm` again
    screen          where each joint must appear in the picture, 0..1 of the width and height from the top left (for an automatic check against a game capture)
    hand            "r" or "l": which hand the entry's own fields are for (absent = "r"). A left hand's bones, pads and arm carry the _l bone names; nothing in the file is
                    mirrored: every number is in the real frame, as for the right hand
    second          a two-handed weapon's other hand: hand, socket, bones, pads, arm, pole_camera, shoulder_mid, screen, measures, all as above. Its `socket` is the SAME
                    weapon frame as weapon_camera seen from that hand, so both hands follow the weapon: hand bone = weapon frame x (rest_hand^-1 x socket)^-1.
                    The bow's second hand is free (it holds nothing): use its `arm` as it is
    shoulder_offset only where the shoulder itself is moved (camera space; the bow's string arm): it is already in arm.upperarm_r.origin, which is the root of the two-bone IK
                    there, in place of the rest origin of the bone
    states          wpn_bow only: nocked, half_drawn and drawn, the bow raised to RangedTuning.bow_aim with PlayerRanged.draw at 0, 0.5 and 1 (`draw`). Each has the layout of a
                    weapon (hand "l" on the bow, second "r" on the string) and `nock`, the point of the string between the first two fingers in the bow's frame, which is where
                    PlayerRanged puts it (it is read from ranged.tres and ranged_tuning.gd here: run again when they change). Between the states see "The bow drawn" below
    ids             off_lantern = hand_lantern.glb + lantern_bail.glb at scale 0.72, frame = the lantern's own origin; shd_buckler = buckler.glb at 0.66, frame = its centre bar
    measures        wrist angles, penetration, stretch; replay_error_mm = this file read back on fp_arms.glb against the solved skin
"""
from __future__ import annotations

import hashlib
import json
import math
import os
import re
import struct
import sys
import tempfile
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
os.environ["FP_ARMS_NO_MAIN"] = "1"
os.environ["P3U_LAB_RUN"] = "0"
import bpy  # noqa: E402
import numpy as np  # noqa: E402

import fp_arms_pose_lab as lab  # noqa: E402
import fp_arms_poses as P  # noqa: E402
from fp_arms_poses import rot, unit  # noqa: E402

ROOT = HERE.parents[1]
OUT_JSON = ROOT / "assets/forged/fp_arms/fp_arms_carried.json"

# ---- the game's numbers (src/combat/combat_feel.gd, src/autoload/settings.gd, shaders/inc/viewmodel.gdshaderinc) --------------------------------

WORLD_FOV_DEG = 75.0               # Settings.fov (vertical: Camera3D keeps the height)
VM_FOV_DEG = 58.0                  # CombatFeel.vm_fov_deg
VM_REF_DEPTH_M = 0.7               # CombatFeel.vm_ref_depth_m
VM_SCALE = 0.9                     # CombatFeel.vm_scale
ASPECT = 16.0 / 9.0
SCALE = 1.25                       # CombatFeel.arms_scale
SHOULDER_MID = np.array([0.0, -0.20, 0.03])      # CombatFeel.shoulder_mid (camera space)
FOREARM_ROLL_SHARE = 0.6           # FpArms.FOREARM_ROLL_SHARE
REACH_MARGIN = 0.985               # CombatFeel.reach_margin
ARROW_REST = (0.0, 0.025, 0.0)     # PlayerRanged._update_visuals: rest_point

# The viewmodel shader is a pinhole again: v.z is pushed back by ref * (f - 1) and xy scaled by f * VM_SCALE, f = tan(world/2) / tan(vm/2).
_TW, _TV = math.tan(math.radians(WORLD_FOV_DEG / 2)), math.tan(math.radians(VM_FOV_DEG / 2))
VM_F = _TW / _TV
CAM_BACK_M = VM_REF_DEPTH_M * (VM_F - 1.0)
CAM_TAN = _TW / (VM_F * VM_SCALE)      # half height at depth 1 of the equivalent camera

SKEL_TO_CAM = np.array([[-1.0, 0.0, 0.0], [0.0, 0.0, 1.0], [0.0, 1.0, 0.0]])      # Blender skeleton axes -> game camera axes (x right, y up, -z ahead)
CAM_TO_BL = np.array([[1.0, 0.0, 0.0], [0.0, 0.0, -1.0], [0.0, 1.0, 0.0]])         # game camera axes -> Blender world axes for the renders
MIRROR = np.array([-1.0, 1.0, 1.0])
STRING_R = 0.0025                  # the string is a box of 3.5 mm (its corners lie 2.5 mm out)
LIMITS = {"flexion": 50.0, "extension": 45.0, "radial": 15.0, "ulnar": 30.0, "twist": 85.0}
MAX_STRETCH = 3.0
STRETCH_MIN_EDGE = 0.004           # as tests/integration/combat/test_fp_mesh_sane.gd


def project(p: np.ndarray) -> np.ndarray:
    """Camera-space points -> normalised screen position (0..1, y down) of the viewmodel projection."""
    p = np.atleast_2d(p)
    d = CAM_BACK_M - p[:, 2]
    return np.stack([0.5 + 0.5 * p[:, 0] / (d * CAM_TAN * ASPECT), 0.5 - 0.5 * p[:, 1] / (d * CAM_TAN)], axis=1)


def unproject(sx: float, sy: float, z: float) -> np.ndarray:
    d = CAM_BACK_M - z
    return np.array([(sx - 0.5) * 2.0 * d * CAM_TAN * ASPECT, (0.5 - sy) * 2.0 * d * CAM_TAN, z])


# ---- the weapon -----------------------------------------------------------------------------------------------------------------------------------

class Weapon:
    """The held mesh in its own frame (Godot axes, metres) with an exact inside test and a sampled signed distance round the handle."""

    def __init__(self, name: str, lo: tuple, hi: tuple, step: float = 0.002, mount: dict | None = None, rods: tuple = (), place: dict | None = None):
        from mathutils.bvhtree import BVHTree
        self.objs, Vs, Ts, n0 = [], [], [], 0
        for part in name.split("+"):                                     # "hand_lantern+lantern_bail": two forged meshes in one frame
            before = set(bpy.data.objects)
            bpy.ops.import_scene.gltf(filepath=str(ROOT / "assets/forged/held" / f"{part}.glb"))
            new = [o for o in bpy.data.objects if o not in before]
            for o in new:
                if o.type != "MESH":
                    continue
                mw = np.array(o.matrix_world)
                Vs.append((np.array([tuple(v.co) for v in o.data.vertices]) @ mw[:3, :3].T + mw[:3, 3]) @ P.BLENDER_TO_GODOT.T)
                if place and part in place:                                        # a part that is not in the weapon's own frame (the arrow on the bow)
                    Vs[-1] = Vs[-1] @ np.array(place[part][0]).T + np.array(place[part][1])
                o.data.calc_loop_triangles()
                Ts.append(np.array([tuple(t.vertices) for t in o.data.loop_triangles]) + n0)
                o.parent = None
                self.objs.append((o, n0, len(Vs[-1])))
                n0 += len(Vs[-1])
            for o in new:
                if o.type != "MESH":
                    bpy.data.objects.remove(o)
        self.V, self.T = np.concatenate(Vs), np.concatenate(Ts)
        if mount:                                                       # FpRig.equip: yaw x scale about the grip marker (or held_grip_at), then the slide along Y
            c, sn, k = math.cos(math.radians(mount.get("yaw", 0.0))), math.sin(math.radians(mount.get("yaw", 0.0))), mount.get("scale", 1.0)
            self.V = (self.V - np.array(mount.get("grip_at", (0.0, 0.0, 0.0)))) @ (k * np.array([[c, 0.0, sn], [0.0, 1.0, 0.0], [-sn, 0.0, c]])).T + [0.0, mount.get("slide", 0.0), 0.0]
        for a, b, r in rods:                                             # what the game adds to the mesh (a bow's string): closed rods of six sides
            a, b = np.array(a), np.array(b)
            z = unit(b - a)
            x = unit(np.cross(z, [0.3, 0.5, 0.8]))
            ring = np.array([r * (math.cos(t) * x + math.sin(t) * np.cross(z, x)) for t in np.arange(6) * math.pi / 3])
            n0 = len(self.V)
            self.V = np.concatenate([self.V, a + ring, b + ring])
            side = [t for k in range(6) for t in ((k, (k + 1) % 6, k + 6), ((k + 1) % 6, (k + 1) % 6 + 6, k + 6))]
            caps = [t for k in range(1, 5) for t in ((0, k + 1, k), (6, 6 + k, 7 + k))]
            self.T = np.concatenate([self.T, np.array(side + caps) + n0])
        self.rods = len(rods)
        self.bvh = BVHTree.FromPolygons(self.V.tolist(), self.T.tolist())
        self.lo, self.step = np.array(lo), step
        n = np.ceil((np.array(hi) - self.lo) / step).astype(int) + 1
        g = np.stack(np.meshgrid(*[self.lo[k] + step * np.arange(n[k]) for k in range(3)], indexing="ij"), axis=-1)
        key = hashlib.sha1(self.V.tobytes() + repr((lo, hi, step, 2)).encode()).hexdigest()[:12]
        cache = Path(os.environ.get("FP_ARMS_POSE_CACHE", Path(tempfile.gettempdir()) / "sfsr_pose_cache")) / f"sdf_{name}_{key}.npy"
        if cache.exists():
            self.grid = np.load(cache)
        else:
            self.grid = self._sample(g, n)
            cache.parent.mkdir(parents=True, exist_ok=True)
            np.save(cache, self.grid)

    def mirrored(self) -> "Weapon":
        """The same weapon seen in a mirror (x turned round): what a left hand holds, seen as a right hand (see mirror_hand)."""
        from mathutils.bvhtree import BVHTree
        w = Weapon.__new__(Weapon)
        w.objs, w.V, w.T, w.step = self.objs, self.V * MIRROR, self.T[:, ::-1], self.step
        w.bvh = BVHTree.FromPolygons(w.V.tolist(), w.T.tolist())
        w.grid = self.grid[::-1]
        w.lo = np.array([-(self.lo[0] + self.step * (self.grid.shape[0] - 1)), self.lo[1], self.lo[2]])
        return w

    def _sample(self, g: np.ndarray, n: np.ndarray) -> np.ndarray:
        """The exact distance on the grid. The inside test is run on every fourth node and holds for the nodes nearer to it than its surface; the rest are tested one by one."""
        d = np.array([self.bvh.find_nearest(q)[3] for q in g.reshape(-1, 3).tolist()]).reshape(n)
        sign = np.zeros(n)
        cs = [np.arange(0, n[k], 4) for k in range(3)]
        cw = np.where(self.winding(g[np.ix_(*cs)].reshape(-1, 3)) > 0.5, -1.0, 1.0).reshape([len(c) for c in cs])
        cd = d[np.ix_(*cs)]
        for a in range(-2, 3):
            for b in range(-2, 3):
                for c in range(-2, 3):
                    ii = np.stack(np.meshgrid(cs[0] + a, cs[1] + b, cs[2] + c, indexing="ij"), axis=-1)
                    ok = np.all((ii >= 0) & (ii < n), axis=-1) & (cd > self.step * math.sqrt(a * a + b * b + c * c))
                    q = ii[ok]
                    sign[q[:, 0], q[:, 1], q[:, 2]] = cw[ok]
        left = sign == 0
        sign[left] = np.where(self.winding(g[left]) > 0.5, -1.0, 1.0)
        return d * sign

    def winding(self, p: np.ndarray) -> np.ndarray:
        """Generalised winding number: every part of the forged weapons is a closed shell, so > 0.5 means inside at least one of them."""
        A, B, C = (self.V[self.T[:, k]] for k in range(3))
        def part(i: int) -> np.ndarray:
            q = p[i:i + 2000, None, :]
            a, b, c = A - q, B - q, C - q
            la, lb, lc = (np.linalg.norm(x, axis=2) for x in (a, b, c))
            num = np.einsum("ijk,ijk->ij", a, np.cross(b, c))
            den = la * lb * lc + np.einsum("ijk,ijk->ij", a, b) * lc + np.einsum("ijk,ijk->ij", b, c) * la + np.einsum("ijk,ijk->ij", c, a) * lb
            return np.arctan2(num, den).sum(axis=1) / (2.0 * math.pi)

        with ThreadPoolExecutor(8) as pool:
            return np.concatenate([np.zeros(0), *pool.map(part, range(0, len(p), 2000))])

    def exact(self, p: np.ndarray) -> np.ndarray:
        """Signed distance (metres, negative inside any part) of points in the weapon's frame."""
        d = np.array([self.bvh.find_nearest(q)[3] for q in p.tolist()])
        near = d < 0.06
        w = np.zeros(len(p))
        w[near] = self.winding(p[near])
        return np.where(w > 0.5, -d, d)

    def sdf(self, p: np.ndarray) -> np.ndarray:
        """Sampled signed distance (trilinear); 0.03 outside the sampled box."""
        s = p.shape[:-1]
        q = (p.reshape(-1, 3) - self.lo) / self.step
        n = np.array(self.grid.shape)
        ok = np.all((q >= 0) & (q < n - 1.001), axis=1)
        q = np.where(ok[:, None], q, 0.0)
        i = q.astype(int)
        f = q - i
        r = np.zeros(len(q))
        for dx in (0, 1):
            for dy in (0, 1):
                for dz in (0, 1):
                    w = np.abs(1 - dx - f[:, 0]) * np.abs(1 - dy - f[:, 1]) * np.abs(1 - dz - f[:, 2])
                    r += w * self.grid[i[:, 0] + dx, i[:, 1] + dy, i[:, 2] + dz]
        return np.where(ok, r, 0.03).reshape(s)


# ---- the grip: the weapon in the hand at rest (model metres, Blender skeleton axes) -----------------------------------------------------------------

def handle_axes(d) -> np.ndarray:
    """The handle's own axes (x, y along it towards the thumb, z) in the weapon's frame, for a handle that runs along `d` instead of the weapon's Y."""
    y = unit(np.array(d, float))
    x = np.array([1.0, 0.0, 0.0]) if abs(y[0]) < 0.9 else np.array([0.0, 0.0, 1.0])
    x = unit(x - y * (x @ y))
    return np.stack([x, y, np.cross(x, y)], axis=1)


class Grip:
    """Where the weapon sits in the open hand: point = org + B @ weapon_point / SCALE. d: the handle's direction."""

    def __init__(self, org: np.ndarray, B: np.ndarray, d: np.ndarray | None = None):
        self.org, self.B = org, B
        self.d = B[:, 1] if d is None else d

    def to_weapon(self, p: np.ndarray) -> np.ndarray:
        return ((p - self.org) @ self.B) * SCALE


def place(hand: P.Hand, w: Weapon, spec: dict) -> Grip:
    al = math.radians(spec["alpha"])
    d = math.cos(al) * hand.g + math.sin(al) * hand.f
    z0 = unit(-hand.n - d * (-hand.n @ d))
    B0 = np.stack([np.cross(d, z0), d, z0], axis=1)
    B = rot(d, math.radians(spec["roll"])) @ B0
    if "axis" in spec:
        B = B @ handle_axes(spec["axis"]).T
    Q = hand.rest["middle_01" + hand.sfx][1] - hand.f * spec["q"] - hand.g * spec["g"]
    a = np.array(spec["at"]) / SCALE
    palm = np.concatenate([hand.V0[hand.palm_v], hand.V0[hand.tris[np.isin(hand.tris, hand.palm_v).all(axis=1)]].mean(axis=1)])
    lo, hi = -0.02, 0.08
    for _ in range(30):
        m = 0.5 * (lo + hi)
        gr = Grip(Q + hand.n * m - B @ a, B)
        if w.sdf(gr.to_weapon(palm)).min() / SCALE > spec.get("palm_gap", 0.0003):
            hi = m
        else:
            lo = m
    return Grip(Q + hand.n * hi - B @ a, B, d)


# ---- fingers and thumb against the real mesh ---------------------------------------------------------------------------------------------------------

MARGIN = 0.0004                     # the fit keeps the skin this far outside the sampled surface (model metres); the exact test comes after


def rots(axis: np.ndarray, ang: np.ndarray) -> np.ndarray:
    """rot() for many angles: (K,3,3)."""
    a = unit(axis)
    k = np.array([[0.0, -a[2], a[1]], [a[2], 0.0, -a[0]], [-a[1], a[0], 0.0]])
    s, c = np.sin(ang)[:, None, None], np.cos(ang)[:, None, None]
    return np.eye(3)[None] + s * k[None] + (1.0 - c) * (k @ k)[None]


def batch_deltas(hand: P.Hand, c: str, x: np.ndarray) -> np.ndarray:
    """x (K,4): abduction and the three flexions, radians -> cumulative rotations (K,3,3,3)."""
    n = hand.chain_bones[c]
    sgn = 1.0 if (rot(hand.g, 0.1) @ unit(hand.rest[n[1]][1] - hand.rest[n[0]][1])) @ hand.n > unit(hand.rest[n[1]][1] - hand.rest[n[0]][1]) @ hand.n else -1.0
    A = rots(hand.n, x[:, 0] * hand.abd_sign)
    cum = np.cumsum(x[:, 1:4], axis=1) * sgn
    return np.stack([A @ rots(hand.g, cum[:, k]) for k in range(3)], axis=1)          # turned about the abducted hinge: A R(g) = R(A g) A


def seg_radius(hand: P.Hand, c: str, k: int) -> float:
    n = hand.chain_bones[c]
    a = hand.rest[n[k]][1]
    b = hand.rest[n[k + 1] if k < 2 else hand.leaf[c]][1]
    ax = unit(b - a)
    rel = hand.V0[hand.seg[n[k]]] - a
    return float(np.median(np.linalg.norm(rel - (rel @ ax)[:, None] * ax, axis=1)))


class ChainSkin:
    """The skin moved by one chain, with the bends the other chains already have: vertices first, then the middles of its triangles."""

    def __init__(self, hand: P.Hand, c: str, others: dict):
        self.hand, self.c = hand, c
        self.idx = hand.chain_v[c]
        self.off = (hand.skin(others) - hand.V0)[self.idx] if others else np.zeros((len(self.idx), 3))
        at = np.full(len(hand.V0), -1)
        at[self.idx] = np.arange(len(self.idx))
        t = at[hand.tris]
        self.t = t[(t >= 0).all(axis=1)]

    def __call__(self, D: np.ndarray) -> tuple[np.ndarray, np.ndarray]:
        pts, _i, _o = self.hand.chain_batch(self.c, D)
        pts = pts + self.off[None]
        return pts, np.concatenate([pts, (pts[:, self.t[:, 0]] + pts[:, self.t[:, 1]] + pts[:, self.t[:, 2]]) / 3.0], axis=1)


def fit_finger(hand: P.Hand, w: Weapon, gr: Grip, c: str, spec: dict, rng: np.random.Generator, others: dict) -> tuple[list[np.ndarray], dict]:
    skin = ChainSkin(hand, c, others)
    want = np.radians(spec["want"][c])
    lo = np.radians([want[0] * 0 + spec["abd"][c] - 4, *spec.get("flattest", (5, 20, 5))])
    hi = np.radians([spec["abd"][c] + 4, *spec.get("most_bent", (95, 112, 75))])
    segs = [np.isin(hand.chain_v[c], hand.seg[b]) for b in hand.chain_bones[c]]
    full = np.concatenate([[math.radians(spec["abd"][c])], want])

    def cost(x: np.ndarray) -> tuple[np.ndarray, np.ndarray]:
        s = w.sdf(gr.to_weapon(skin(batch_deltas(hand, c, x))[1])) / SCALE
        pen = np.maximum(spec.get("clear", MARGIN) - s, 0.0)
        r = (pen.max(axis=1) * 1000.0) ** 2 * 40.0 + pen.sum(axis=1) * 1000.0 * 2.0
        for j, wt in enumerate((0.25, 1.0, 1.0)):
            r += wt * (np.maximum(s[:, :len(skin.idx)][:, segs[j]].min(axis=1) - MARGIN, 0.0) * 1000.0) ** 2
        r += spec.get("want_w", 60.0) * ((x - full) ** 2 * np.array([2.0, 0.5, 0.5, 1.0])).sum(axis=1)
        return r, s

    best_x, best = full.copy(), 1e18
    x = lo + (hi - lo) * rng.random((1500, 4))
    sig = 0.25
    for _ in range(9):
        r, _s = cost(x)
        i = int(np.argmin(r))
        if r[i] < best:
            best, best_x = float(r[i]), x[i].copy()
        x = np.clip(best_x + rng.normal(0.0, sig, (400, 4)), lo, hi)
        sig *= 0.55
    _r, s = cost(best_x[None])
    rep = {"abd_flex_deg": [round(math.degrees(v), 1) for v in best_x], "gap_mm": [round(float(s[0, :len(skin.idx)][m].min()) * 1000 * SCALE, 2) for m in segs], "cost": round(best, 2)}
    return list(batch_deltas(hand, c, best_x[None])[0]), rep


class ThumbAxes:
    """The thumb's own axes at rest: t along each bone, h its hinge (a positive turn closes the thumb: the pad side leads). The artist's rest thumb is bent back a little at
    the tip, about its own hinge and with the nail outside the bend turned round: the hinge is that bend's axis, reversed (checked in renders against the nail)."""

    def __init__(self, hand: P.Hand):
        n = hand.chain_bones["thumb"]
        o = [hand.rest[b][1] for b in n] + [hand.rest[hand.leaf["thumb"]][1]]
        self.o = o
        self.t = [unit(o[k + 1] - o[k]) for k in range(3)]
        h = -unit(np.cross(self.t[1], self.t[2]))
        self.h = [unit(h - t * (h @ t)) for t in self.t]


def fit_thumb(hand: P.Hand, w: Weapon, gr: Grip, fingers: dict, spec: dict, rng: np.random.Generator) -> tuple[list[np.ndarray], dict]:
    """x: base flexion, base abduction, base pronation, middle joint, tip joint (radians)."""
    ax = ThumbAxes(hand)
    skin = ChainSkin(hand, "thumb", fingers)
    n = hand.chain_bones["thumb"]
    side = np.cross(ax.h[0], ax.t[0])
    lo, hi, want = (np.radians(spec["thumb"][k]) for k in ("lo", "hi", "want"))
    caps = []
    for fn in P.FINGERS:
        pts = [o for (_d, o) in hand.chain_world(fn, fingers[fn])] + [hand.tip(fn, fingers[fn], 0.85)]
        for j in range(3):
            caps.append((fn, j, pts[j], pts[j + 1], seg_radius(hand, fn, j) * 0.96))
    chain = hand.chain_v["thumb"]
    own = np.isin(chain, np.concatenate([hand.seg[b] for b in n[1:]]))
    pad_dir = np.cross(ax.h[2], ax.t[2])
    s3 = np.isin(chain, hand.seg[n[2]])
    rel = hand.V0[chain] - ax.o[2]
    pad = s3 & ((rel @ pad_dir) > 0.3 * (rel[s3] @ pad_dir).max())
    targets = spec["thumb"]["on"]
    aim = unit(np.array(spec["thumb"]["points"]) @ np.stack([hand.f, hand.g, hand.n]))          # the last joint lies across the handle, along the fingers' knuckle row, as a closed fist's does

    def deltas(x: np.ndarray) -> np.ndarray:
        D0 = rots(ax.h[0], x[:, 0]) @ rots(side, x[:, 1]) @ rots(ax.t[0], x[:, 2])
        D1 = D0 @ rots(ax.h[1], x[:, 3])
        return np.stack([D0, D1, D1 @ rots(ax.h[2], x[:, 4])], axis=1)

    def cost(x: np.ndarray):
        D = deltas(x)
        pts, pts_all = skin(D)
        s = w.sdf(gr.to_weapon(pts_all)) / SCALE
        pen = np.maximum(spec.get("clear", MARGIN) - s, 0.0)
        r = (pen.max(axis=1) * 1000.0) ** 2 * 40.0 + pen.sum(axis=1) * 1000.0
        dist = np.full(pts.shape[:2], 1.0)
        tgt = np.abs(s[:, :len(chain)][:, pad]).min(axis=1) if ["weapon", 0] in targets else np.full(len(x), 1.0)
        for fn, j, a, b, rad in caps:
            ab = b - a
            t = np.clip(((pts - a) @ ab) / (ab @ ab), 0.0, 1.0)
            g = np.linalg.norm(pts - (a + t[..., None] * ab), axis=2) - rad
            dist = np.minimum(dist, g)
            if [fn, j] in targets:
                tgt = np.minimum(tgt, np.abs(g[:, pad]).min(axis=1) + np.maximum(g[:, pad].mean(axis=1) - 0.004, 0.0))
        fp = np.maximum(-dist[:, own], 0.0)
        r += (fp.max(axis=1) * 1000.0) ** 2 * 8.0 + fp.sum(axis=1) * 300.0
        r += (tgt * 1000.0) ** 2 * 1.5
        r += spec["thumb"].get("point_w", 25.0) * (1.0 - np.einsum("kij,j->ki", D[:, 2], ax.t[2]) @ aim)
        r += 12.0 * ((x - want) ** 2 * np.array([1.0, 1.0, 1.5, 1.0, 1.0])).sum(axis=1)
        return r, s, dist, tgt

    best_x, best = want, 1e18
    for _start in range(3):                                       # the fingers are a wall the search cannot cross: several starts
        cur_x, cur, x, sig = want, 1e18, lo + (hi - lo) * rng.random((2500, 5)), 0.3
        for _ in range(9):
            r, *_x = cost(x)
            i = int(np.argmin(r))
            if r[i] < cur:
                cur, cur_x = float(r[i]), x[i].copy()
            x = np.clip(cur_x + rng.normal(0.0, sig, (450, 5)), lo, hi)
            sig *= 0.6
        if cur < best:
            best, best_x = cur, cur_x
    _r, s, dist, tgt = cost(best_x[None])
    rep = {"base_flex_abd_pron_mid_tip_deg": [round(math.degrees(v), 1) for v in best_x], "weapon_gap_mm": round(float(s.min()) * 1000 * SCALE, 2),
           "finger_overlap_mm": round(float(max(-dist[0, own].min(), 0.0)) * 1000 * SCALE, 2), "pad_to_finger_mm": round(float(tgt[0]) * 1000 * SCALE, 2), "cost": round(best, 2)}
    D = deltas(best_x[None])[0]
    return [D[k] for k in range(3)], rep


# ---- the arm ---------------------------------------------------------------------------------------------------------------------------------------

class Arm:
    """The whole arm in game camera space. Rotations are deltas from the rest pose in Blender skeleton axes; origins are model metres."""

    def __init__(self, hand: P.Hand):
        self.hand = hand
        s = hand.sfx
        self.o = {b: hand.rest[b + s][1] for b in ("upperarm", "lowerarm", "hand")}
        self.mid = 0.5 * (hand.rest["upperarm_r"][1] + hand.rest["upperarm_l"][1])
        self.lu = float(np.linalg.norm(self.o["lowerarm"] - self.o["upperarm"]))
        self.ll = float(np.linalg.norm(self.o["hand"] - self.o["lowerarm"]))

    def to_cam(self, p: np.ndarray, shoulder_mid: np.ndarray) -> np.ndarray:
        return (p - self.mid) @ SKEL_TO_CAM.T * SCALE + shoulder_mid

    def to_skel(self, p: np.ndarray, shoulder_mid: np.ndarray) -> np.ndarray:
        return (p - shoulder_mid) @ SKEL_TO_CAM / SCALE + self.mid


def frame_of(axis: np.ndarray, hint: np.ndarray) -> np.ndarray:
    a = unit(axis)
    b = unit(hint - a * (hint @ a))
    return np.stack([a, b, np.cross(a, b)], axis=1)


def signed_angle(a: np.ndarray, b: np.ndarray, about: np.ndarray) -> float:
    return math.atan2(np.cross(a, b) @ about, a @ b)


def solve_arm(arm: Arm, gr: Grip, spec: dict, held: tuple[np.ndarray, np.ndarray] | None = None) -> dict:
    """The hand from the haft's direction and the palm's turn about it, the fist from its place on the screen, the elbow from the wanted forearm direction.
    With `held` (origin and basis of the weapon in camera space, set by the other hand) the hand goes where the weapon is."""
    h = arm.hand
    C = SKEL_TO_CAM
    mid = np.array(spec.get("shoulder_mid", SHOULDER_MID), float)
    haft = unit(np.array(spec["haft"], float)) if held is None else held[1] @ gr.B.T @ gr.d                                      # camera space, towards the tip of the weapon
    f0, n0 = h.f, h.n
    d0 = gr.d
    # the hand's turn R (skeleton space) takes the handle's direction to the haft and the open hand's finger direction as near as it can to `fingers`
    want_f = unit(np.array(spec.get("fingers", (0.0, 0.0, -1.0)), float)) @ C                              # camera -> skeleton (C is orthogonal: v @ C = C^T v)
    H = haft @ C
    R = frame_of(H, want_f) @ frame_of(d0, f0).T
    fist_rest = h.rest["middle_01_r"][1] * 0.5 + h.rest["hand_r"][1] * 0.5 + h.n * 0.02 / SCALE
    if held is None:
        fist = arm.to_skel(unproject(*spec["screen"], spec["z"]), mid)
        W = fist - R @ (fist_rest - arm.o["hand"])
    else:
        R = C.T @ held[1] @ gr.B.T
        W = arm.to_skel(held[0], mid) - R @ (gr.org - arm.o["hand"])
    S = arm.o["upperarm"] + np.array(spec.get("shoulder", (0.0, 0.0, 0.0))) @ C / SCALE            # `shoulder`: this arm's shoulder moved (camera space)
    v = W - S
    dist = float(np.linalg.norm(v))
    use = min(dist, (arm.lu + arm.ll) * 0.985)
    u = v / dist
    W = S + u * use
    along = (arm.lu ** 2 - arm.ll ** 2 + use ** 2) / (2 * use)
    rad = math.sqrt(max(arm.lu ** 2 - along ** 2, 0.0))
    # the elbow swings on a circle round the line shoulder to wrist: the point where the forearm is nearest to the wanted direction
    e1 = unit(np.cross(u, [0.0, 0.0, 1.0]))
    e2 = np.cross(u, e1)
    hk = R @ h.f
    wantF = unit(np.array(spec["forearm"], float)) @ C if "forearm" in spec else hk
    ang = np.linspace(0, 2 * math.pi, 1441)
    E = S + u * along + rad * (np.cos(ang)[:, None] * e1 + np.sin(ang)[:, None] * e2)
    F = (W - E) / arm.ll
    E = E[int(np.argmax(F @ wantF))]
    F = unit(W - E)
    U = unit(E - S)
    # bones: the upper arm and forearm keep their hinge in the plane of the arm (FpArms.aim_frame), the forearm takes a share of the hand's roll
    hinge = unit(np.cross(F, U))                                                      # TwoBoneIk.plane_normal: (shoulder to wrist) x (towards the elbow)
    ru, rl = unit(arm.o["lowerarm"] - arm.o["upperarm"]), unit(arm.o["hand"] - arm.o["lowerarm"])
    down = np.array([0.0, 0.0, -1.0])
    Du = np.stack([U, np.cross(hinge, U), hinge], axis=1) @ frame_of(ru, down).T
    Dl = np.stack([F, np.cross(hinge, F), hinge], axis=1) @ frame_of(rl, down).T
    from mathutils import Matrix
    q = Matrix((R @ Dl.T).tolist()).to_quaternion()
    tw = 2.0 * math.atan2(np.array([q.x, q.y, q.z]) @ F, q.w)
    tw = (tw + math.pi) % (2 * math.pi) - math.pi
    Dl = rot(F, tw * spec.get("roll_share", FOREARM_ROLL_SHARE)) @ Dl
    res = {"D": {"upperarm": Du, "lowerarm": Dl, "hand": R}, "o": {"upperarm": S, "lowerarm": E, "hand": W}, "mid": mid, "clamped": dist > use + 1e-6,
           "pole_cam": C @ unit((E - S) - u * ((E - S) @ u))}
    # anatomy: the hand's axis against the forearm in the forearm's own frame (the thumb side and the palm of the un-swung hand)
    hx = unit(np.mean([h.rest[f"{x}_01_r"][1] for x in P.FINGERS], axis=0) - arm.o["hand"])
    g0 = unit(h.g - hx * (h.g @ hx))
    p0 = np.cross(hx, g0)
    p0 = p0 if p0 @ n0 > 0 else -p0
    a, r, p = R @ hx, R @ g0, R @ p0
    c = np.cross(a, F)
    un = rot(c, math.atan2(np.linalg.norm(c), a @ F)) if np.linalg.norm(c) > 1e-7 else np.eye(3)
    r1, p1 = un @ r, un @ p
    up = np.array([0.0, 0.0, 1.0])
    upf = unit(up - F * (up @ F))
    res["wrist"] = {"flexion": math.degrees(math.atan2(a @ p1, a @ F)), "deviation": math.degrees(math.atan2(a @ r1, a @ F)),
                    "twist": math.degrees(signed_angle(upf, r1, F)), "bend": math.degrees(math.acos(min(1.0, a @ F))),
                    "skin_twist_at_wrist": math.degrees(tw * (1 - spec.get("roll_share", FOREARM_ROLL_SHARE))),
                    "elbow_bend": math.degrees(math.acos(max(-1, min(1, U @ F)))), "haft_to_forearm": math.degrees(math.acos(H @ F))}
    res["dirs_cam"] = {"forearm": C @ F, "hand": C @ a, "haft": haft}
    return res


def skin_all(hand: P.Hand, sol: dict, fingers: dict) -> np.ndarray:
    """Linear blend skinning of the whole mesh (four strongest weights, as the engine) in skeleton space, Blender axes; the other arm stays at rest."""
    V = hand.V0
    R, Wn, Wr = sol["D"]["hand"], sol["o"]["hand"], hand.rest["hand_r"][1]
    tf = {"upperarm_r": (sol["D"]["upperarm"], hand.rest["upperarm_r"][1], sol["o"]["upperarm"]),
          "lowerarm_r": (sol["D"]["lowerarm"], hand.rest["lowerarm_r"][1], sol["o"]["lowerarm"]),
          "hand_r": (R, Wr, Wn), "palm_r": (R, Wr, Wn)}
    for c, ds in fingers.items():
        for k, (D, o) in enumerate(hand.chain_world(c, ds)):
            tf[hand.chain_bones[c][k]] = (R @ D, hand.rest[hand.chain_bones[c][k]][1], Wn + R @ (o - Wr))
    names = list(hand.W)
    W = np.array([hand.W[b] for b in names])
    cut = np.sort(W, axis=0)[-4]
    W = np.where(W >= np.maximum(cut, 1e-9), W, 0.0)
    W = W / W.sum(axis=0)
    out = np.zeros_like(V)
    for i, b in enumerate(names):
        D, r, o = tf.get(b, (np.eye(3), np.zeros(3), np.zeros(3)))
        out += W[i][:, None] * ((V - r) @ D.T + o)
    return out


def right_mask(hand: P.Hand) -> np.ndarray:
    return sum(w for b, w in hand.W.items() if b.endswith("_r")) > 0.5


def stretch(hand: P.Hand, faces: np.ndarray, posed: np.ndarray, mask: np.ndarray) -> dict:
    e = np.concatenate([faces[:, [0, 1]], faces[:, [1, 2]], faces[:, [2, 0]]])
    e = np.unique(np.sort(e, axis=1), axis=0)
    e = e[mask[e].all(axis=1)]
    rest = np.linalg.norm(hand.V0[e[:, 0]] - hand.V0[e[:, 1]], axis=1)
    new = np.linalg.norm(posed[e[:, 0]] - posed[e[:, 1]], axis=1)
    big = rest >= STRETCH_MIN_EDGE
    r = new / np.maximum(rest, 1e-6)
    names = list(hand.W)
    W = np.array([hand.W[b] for b in names])
    i = np.where(big)[0][np.argsort(-r[big])[:6]]
    return {"max": round(float(r[big].max()), 3), "p99": round(float(np.percentile(r[big], 99)), 3), "max_all_edges_over_1mm": round(float(r[rest > 0.001].max()), 3),
            "worst": [[names[int(np.argmax(W[:, e[k, 0]]))], names[int(np.argmax(W[:, e[k, 1]]))], round(float(r[k]), 2), round(float(rest[k]) * 1000, 1)] for k in i]}


# ---- what is posed --------------------------------------------------------------------------------------------------------------------------------

# alpha: the handle's skew in the palm (0 = along the knuckle line); q / g: from the middle knuckle back towards the wrist / towards the little finger (model metres);
# at: the point of the handle's axis that lies there (weapon frame, metres); roll: the weapon turned about its haft in the fist (0: its +Z out of the back of the hand);
# screen, z: where the middle of the fist is (share of the picture, y down; camera z); haft, fingers, forearm: directions in camera space (x right, y up, -z ahead).
THUMB = {"lo": (-10, -80, -60, 5, 5), "hi": (60, 20, 60, 50, 50), "want": (25, -25, 0, 24, 28), "points": (0.9, -0.35, -0.15), "on": [["weapon", 0], ["index", 2]]}
THUMB_ALONG = {"lo": (-25, -50, -60, 0, 0), "hi": (50, 40, 60, 40, 40), "want": (5, 0, 0, 12, 14), "points": (0.35, 0.9, 0.1), "on": [["weapon", 0]]}      # laid along a stock
APPROVED = ("wpn_sword",)              # the human's yes: a run whose numbers differ from the committed file fails
CARRIED = {
    "wpn_sword": {"model": "arming_sword", "box": ((-0.07, -0.16, -0.07), (0.07, 0.15, 0.07)), "alpha": 27, "q": 0.010, "g": 0.006, "at": (0.0, 0.030, 0.0), "roll": 240,
                  "abd": {"index": 14, "middle": 16, "ring": 18, "pinky": 20}, "want": {"index": (20, 42, 38), "middle": (30, 42, 45), "ring": (34, 40, 30), "pinky": (48, 75, 30)},
                  "thumb": THUMB, "screen": (0.925, 0.975), "z": -0.17, "haft": (0.06, 0.93, -0.36), "fingers": (-0.33, 0.16, -0.93), "forearm": (-0.32, 0.27, -0.90)},
    "wpn_club": {"model": "club", "box": ((-0.09, -0.23, -0.09), (0.09, 0.16, 0.09)), "alpha": 27, "q": 0.010, "g": 0.006, "at": (-0.002, -0.075, 0.005), "roll": -110,
                 "abd": {"index": 14, "middle": 16, "ring": 18, "pinky": 20}, "want": {"index": (20, 42, 38), "middle": (30, 42, 45), "ring": (34, 44, 32), "pinky": (46, 78, 30)},
                 "thumb": THUMB, "screen": (0.925, 0.975), "z": -0.17, "haft": (0.06, 0.93, -0.36), "fingers": (-0.33, 0.16, -0.93), "forearm": (-0.32, 0.27, -0.90)},
    "wpn_handaxe": {"model": "handaxe", "mount": {"yaw": 90.0, "slide": 0.17}, "box": ((-0.05, -0.02, -0.05), (0.05, 0.20, 0.05)), "alpha": 27, "q": 0.010, "g": 0.006, "at": (0.0, 0.080, 0.004), "roll": -65,
                    "abd": {"index": 14, "middle": 16, "ring": 18, "pinky": 20}, "want": {"index": (20, 45, 40), "middle": (30, 45, 45), "ring": (36, 48, 35), "pinky": (48, 75, 30)},
                    "thumb": THUMB, "screen": (0.925, 0.975), "z": -0.17, "haft": (0.06, 0.93, -0.36), "fingers": (-0.33, 0.16, -0.93), "forearm": (-0.32, 0.27, -0.90)},
    "wpn_knife": {"model": "knife", "mount": {"slide": 0.05}, "box": ((-0.05, -0.06, -0.05), (0.05, 0.13, 0.05)), "alpha": 27, "q": 0.010, "g": 0.006, "at": (0.0, 0.028, 0.0), "roll": 230,
                  "abd": {"index": 14, "middle": 16, "ring": 18, "pinky": 20}, "want": {"index": (20, 45, 42), "middle": (30, 48, 45), "ring": (36, 50, 38), "pinky": (48, 75, 30)},
                  "thumb": THUMB, "screen": (0.925, 0.975), "z": -0.17, "haft": (0.06, 0.93, -0.36), "fingers": (-0.33, 0.16, -0.93), "forearm": (-0.32, 0.27, -0.90)},
    "wpn_throwing_knife": {"model": "throwing_knife", "box": ((-0.05, -0.09, -0.05), (0.05, 0.11, 0.05)), "alpha": 27, "q": 0.010, "g": 0.006, "at": (0.0, 0.002, 0.0), "roll": 240,
                           "abd": {"index": 14, "middle": 16, "ring": 18, "pinky": 20}, "want": {"index": (24, 55, 45), "middle": (34, 58, 45), "ring": (42, 60, 40), "pinky": (50, 78, 35)},
                           "thumb": THUMB, "screen": (0.925, 0.975), "z": -0.17, "haft": (0.06, 0.93, -0.36), "fingers": (-0.33, 0.16, -0.93), "forearm": (-0.32, 0.27, -0.90)},
    "wpn_pitchfork": {"model": "pitchfork", "mount": {"scale": 1.25, "slide": 0.56}, "box": ((-0.05, -0.05, -0.05), (0.05, 0.58, 0.05)), "pose": (0.276, -0.342, -0.110, -52.0, 14.0, 22.3),
                      "alpha": 38, "q": 0.010, "g": 0.006, "at": (0.0, 0.080, 0.0), "roll": -20, "forearm": (0.0, 0.0, -1.0),
                      "abd": {"index": 14, "middle": 16, "ring": 18, "pinky": 20}, "want": {"index": (20, 42, 38), "middle": (30, 42, 45), "ring": (34, 44, 32), "pinky": (46, 78, 30)}, "thumb": THUMB,
                      "second": {"hand": "l", "alpha": 38, "q": 0.010, "g": 0.006, "at": (0.0, 0.360, 0.0), "roll": 200, "forearm": (-0.3, 0.8, -0.5),
                                 "abd": {"index": 14, "middle": 16, "ring": 18, "pinky": 20}, "want": {"index": (20, 42, 38), "middle": (30, 42, 45), "ring": (34, 44, 32), "pinky": (46, 78, 30)}, "thumb": THUMB}},
    "wpn_crossbow": {"model": "crossbow", "mount": {"grip_at": (0.01, -0.125, -0.30)}, "box": ((-0.055, -0.06, -0.33), (0.045, 0.17, 0.10)), "step": 0.0025, "pose": (0.294, -0.366, -0.260, 16.4, 31.0, 2.0),
                     "axis": (0.0, 0.922, -0.387), "alpha": 27, "q": 0.010, "g": 0.006, "at": (-0.01, 0.010, -0.0163), "roll": -70, "forearm": (-0.3, 0.6, -0.7),
                     "abd": {"index": 14, "middle": 16, "ring": 18, "pinky": 20}, "want": {"index": (20, 42, 38), "middle": (30, 42, 45), "ring": (34, 44, 32), "pinky": (46, 78, 30)}, "thumb": THUMB,
                     "second": {"hand": "l", "axis": (0.0, 0.0, -1.0), "alpha": 35, "q": 0.010, "g": 0.006, "at": (0.01, 0.107, -0.18), "roll": -150, "forearm": (0.3, 0.5, -0.8),
                                "abd": {"index": 6, "middle": 10, "ring": 14, "pinky": 18}, "want": {"index": (30, 45, 30), "middle": (35, 45, 30), "ring": (38, 45, 30), "pinky": (45, 50, 30)}, "thumb": THUMB_ALONG}},
    "wpn_bow": {"model": "bow", "hand": "l", "rods": (((0.0, 0.487, 0.1), (0.0, -0.487, 0.1), 0.002),), "box": ((-0.05, -0.12, -0.05), (0.05, 0.12, 0.13)), "alpha": 27, "q": 0.010, "g": 0.006, "at": (0.0, 0.0, 0.0),
                "roll": -125, "abd": {"index": 14, "middle": 16, "ring": 18, "pinky": 20}, "want": {"index": (20, 42, 38), "middle": (30, 42, 45), "ring": (34, 44, 32), "pinky": (46, 78, 30)},
                "thumb": THUMB, "screen": (0.90, 0.93), "z": -0.20, "haft": (-0.10, 0.93, -0.36), "fingers": (-0.33, 0.16, -0.93), "forearm": (-0.32, 0.27, -0.90),
                "second": {"hand": "r", "free": True, "alpha": 20, "abd": {"index": 0, "middle": 2, "ring": 4, "pinky": 6}, "want": {"index": (18, 28, 15), "middle": (26, 34, 20), "ring": (32, 38, 22), "pinky": (38, 40, 24)},
                           "thumb": (8, -4, 0, 12, 14), "screen": (0.62, 0.98), "z": -0.26, "haft": (-0.30, 0.85, 0.40), "fingers": (-0.50, 0.36, -0.79), "forearm": (-0.42, 0.45, -0.78)}},
    "off_lantern": {"model": "hand_lantern+lantern_bail", "hand": "l", "mount": {"scale": 0.72}, "box": ((-0.10, 0.05, -0.06), (0.10, 0.20, 0.06)), "pose": (-0.350, -0.222, -0.315, 0.0, -28.0, 0.0),
                    "axis": (-1.0, 0.0, 0.0), "alpha": 4, "q": 0.010, "g": 0.006, "at": (0.0, 0.1339, 0.0), "roll": 235, "forearm": (0.3, 0.7, -0.6),
                    "abd": {"index": 14, "middle": 16, "ring": 18, "pinky": 20}, "want": {"index": (20, 45, 42), "middle": (30, 48, 45), "ring": (36, 50, 38), "pinky": (48, 75, 30)}, "thumb": THUMB},
    "shd_buckler": {"model": "buckler", "hand": "l", "mount": {"scale": 0.66}, "box": ((-0.05, -0.08, -0.06), (0.05, 0.08, 0.05)), "alpha": 20, "q": 0.010, "g": 0.006, "at": (0.0, 0.0, 0.0), "roll": -90,
                    "abd": {"index": 10, "middle": 12, "ring": 14, "pinky": 16}, "want": {"index": (20, 45, 42), "middle": (30, 48, 45), "ring": (36, 50, 38), "pinky": (48, 75, 30)}, "thumb": THUMB,
                    "screen": (0.88, 0.90), "z": -0.20, "haft": (-0.05, 0.95, -0.30), "fingers": (-0.33, 0.16, -0.93), "forearm": (-0.32, 0.27, -0.90)},
}

FIST = {"abd": {"index": 14, "middle": 16, "ring": 18, "pinky": 20}, "want": {"index": (20, 42, 38), "middle": (30, 42, 45), "ring": (34, 44, 32), "pinky": (46, 78, 30)}, "thumb": THUMB}
BOW_HAND = {"alpha": 10, "q": 0.010, "g": 0.006, "at": (0.0, -0.042, 0.0), "roll": -97, "forearm": (0.45, 0.25, -0.85), **FIST}
# the string_pinch hook, found by a joint search of place and bends (one finger after the other jams the first two against the arrow): the string lies INSIDE the hook of the
# three fingers, clear of the skin as it is bent in every state; up, out, deep: the nock in the hand (metres), yaw: the hand's turn from the arrow about the string
STRING_HAND = {"up": 0.00805, "out": -0.01563, "deep": 0.00374, "yaw": 40.7,
               "finger_deg": {"index": (9.1, 5.8, 78.4, 21.3), "middle": (-6.3, 16.3, 58.4, 18.7), "ring": (-4.7, 11.1, 61.0, 8.7), "pinky": (-10.4, 59.0, 95.1, 49.7)}}
# the string arm at the first touch of the string and at the full draw: the elbow comes up and back, and so does the shoulder (an archer turns his chest; it is never in the picture)
STRING_ARM = {"forearm": ((-0.62, 0.26, -0.74), (-0.62, 0.0, -0.78)), "shoulder": ((-0.045, 0.0, 0.08), (-0.045, 0.02, 0.115))}
STATES = {"wpn_bow": {"nocked": 0.0, "half_drawn": 0.5, "drawn": 1.0}}           # the share of the draw (PlayerRanged.draw)


# ---- the bow drawn: the game moves the string, the hands follow -------------------------------------------------------------------------------------

def game_number(name: str) -> list[float]:
    """An exported value of RangedTuning: content/rules/ranged.tres when it sets it, else the script's default."""
    num = r"-?\d+(?:\.\d+)?"
    for path, pat in (("content/rules/ranged.tres", rf"^{name} = (.*)$"), ("src/combat/ranged/ranged_tuning.gd", rf"^@export var {name}: \w+ = ([^#\n]*)")):
        m = re.search(pat, (ROOT / path).read_text(encoding="utf8"), re.M)
        if m:
            return [float(x) for x in re.findall(num, re.sub(r"Packed\w+Array|Vector3", "", m.group(1)))]
    raise KeyError(name)


def bow_state(draw: float) -> dict:
    """The bow at `draw` (0..1) as PlayerRanged shows it: bow_aim, the string bent to the nock, the arrow from the nock over the rest. The left hand holds one grip for all of
    them (lower than the carried one: the arrow passes over the first knuckle), the right hand hooks the string round the nock."""
    mk = json.loads((ROOT / "assets/forged/held/bow.json").read_text(encoding="utf8"))["markers"]
    nock = np.array(mk["grip_off"]) + [0.0, 0.03, 0.0] + draw * np.array([game_number("bow_draw_side_m")[0], 0.0, game_number("bow_draw_len_m")[0]])      # PlayerRanged._update_visuals
    along = unit(np.array(ARROW_REST) - nock)
    n = tuple(float(x) for x in nock)
    z = -along                                                          # the arrow (ProjectileModel: tip at the origin, shaft towards +Z, centred on its axis) in Basis.looking_at(along)
    x = unit(np.cross([0.0, 1.0, 0.0], z))
    R = np.stack([x, np.cross(z, x), z], axis=1)
    box = json.loads((ROOT / "assets/forged/held/arrow.json").read_text(encoding="utf8"))["bounds"]
    lo_a, hi_a = np.array(box["min"]), np.array(box["max"])
    origin = nock + along * (hi_a[2] - lo_a[2]) - R @ np.array([0.5 * (lo_a[0] + hi_a[0]), 0.5 * (lo_a[1] + hi_a[1]), lo_a[2]])
    return {"model": "bow+arrow", "place": {"arrow": (R.tolist(), origin.tolist())}, "hand": "l", "draw": draw, "nock": n, "pose": tuple(game_number("bow_aim")), "reach": True,
            "rods": ((tuple(mk["string_top"]), n, STRING_R), (n, tuple(mk["string_bottom"]), STRING_R)),
            "box": ((-0.05, -0.14, -0.05), (0.05, 0.06, 0.06)), **BOW_HAND,
            "second": {"hand": "r", "string": {"nock": n, "along": tuple(float(x) for x in along)}, **STRING_HAND,
                       **{k: (tuple((1.0 - draw) * np.array(a) + draw * np.array(b)) if isinstance(a, tuple) else (1.0 - draw) * a + draw * b) for k, (a, b) in STRING_ARM.items()}}}


def reach_pose(arm: "Arm", gr: Grip, side: str, held: tuple) -> tuple:
    """FpRig.fit_grip: the weapon is drawn towards the shoulder until the wrist of the hand that carries it is within reach."""
    o, B = held
    S = arm.to_cam(arm.o["upperarm"], SHOULDER_MID)
    wrist = gr.B.T @ (arm.o["hand"] - gr.org) * SCALE
    limit = (arm.lu + arm.ll) * SCALE * REACH_MARGIN * 0.985
    d = o + B @ wrist - S
    if np.linalg.norm(d) > limit:
        o = S + unit(d) * limit - B @ wrist
    return o, B


def place_string(hand: P.Hand, spec: dict) -> Grip:
    """The string (and the nock on it) where the string_pinch pose has it. The fingers point along the arrow, turned by `yaw` about the string; the nock lies `up` metres from the middle finger towards the first."""
    sk = json.loads((ROOT / "assets/forged/fp_arms/fp_arms_poses.json").read_text(encoding="utf8"))["poses"]["string_pinch"]["r"]["socket"]
    F = P.BLENDER_TO_GODOT.T @ np.array(sk["basis"]).T                                  # x along the fingers, y along the string towards the thumb, z out of the back of the hand
    st = spec["string"]
    y = np.array([0.0, 1.0, 0.0])
    x = unit(np.array(st["along"]) * [1.0, 0.0, 1.0])
    x = rot(y, math.radians(spec.get("yaw", 0.0))) @ x
    B = F @ rot(np.array([0.0, 0.0, 1.0]), math.radians(spec.get("tilt", 0.0))) @ np.stack([x, y, np.cross(x, y)], axis=1).T
    org = P.BLENDER_TO_GODOT.T @ np.array(sk["origin"]) + F @ np.array([spec.get("deep", 0.0), spec.get("up", 0.0), spec.get("out", 0.0)]) / SCALE
    return Grip(org - B @ np.array(st["nock"]) / SCALE, B)


def string_fingers(hand: P.Hand) -> tuple[dict, dict]:
    """The fingers on the string, one shape for the whole draw (STRING_HAND: abduction and three bends each, degrees)."""
    reps = {c: {"abd_flex_deg": STRING_HAND["finger_deg"][c]} for c in P.FINGERS}
    fingers = {c: list(batch_deltas(hand, c, np.radians([STRING_HAND["finger_deg"][c]]))[0]) for c in P.FINGERS}
    return fingers | {"thumb": P.bend_thumb(hand, P.STRING_THUMB)}, reps | {"thumb": {"bend_deg": P.STRING_THUMB}}


def solve(hands: dict[str, P.Hand], key: str, spec: dict, log=print) -> dict:
    """The weapon in its first hand (which carries it), then the second hand on the weapon where the first one holds it."""
    w = Weapon(spec["model"], *spec["box"], step=spec.get("step", 0.002), mount=spec.get("mount"), rods=spec.get("rods", ()), place=spec.get("place"))
    held = None
    if "pose" in spec:                                                 # the weapon's place is given: every hand goes to it
        x, y, z, pitch, yaw, roll = spec["pose"]
        a, b, c = (math.radians(v) for v in (pitch, yaw, roll))
        held = (np.array([x, y, z]), rot(np.array([0.0, 1.0, 0.0]), b) @ rot(np.array([1.0, 0.0, 0.0]), a) @ rot(np.array([0.0, 0.0, 1.0]), c))
    first = solve_hand(hands[spec.get("hand", "r")], w, spec, held, log)
    res = {"key": key, "spec": spec, "weapon": w, "weapon_cam": first["weapon_cam"], "hands": [first]}
    if "second" in spec:
        log(f"  -- the other hand ({spec['second']['hand']})")
        res["hands"].append(solve_hand(hands[spec["second"]["hand"]], w, spec["second"], first["weapon_cam"], log))
    return res


def solve_hand(hand: P.Hand, w: Weapon, spec: dict, held: tuple | None, log=print) -> dict:
    if hand.side == "l":                                               # a left hand is solved as a right hand in a mirror; its numbers are turned back below
        w = w.mirrored()
        held = None if held is None else (held[0] * MIRROR, held[1] * MIRROR[:, None] * MIRROR)
    if spec.get("free"):
        return solve_free(hand, w, spec, held, log)
    gr = place_string(hand, spec) if "string" in spec else place(hand, w, spec)
    arm = Arm(hand)
    if spec.get("reach"):
        held = reach_pose(arm, gr, hand.side, held)
    if "string" in spec:
        fingers, reps = string_fingers(hand)
        return measure(hand, w, gr, spec, arm, solve_arm(arm, gr, spec, held), fingers, reps, log)
    rng = np.random.default_rng(11)
    fingers, reps = {}, {}
    for c in P.FINGERS:
        fingers[c], reps[c] = fit_finger(hand, w, gr, c, spec, rng, dict(fingers))
        log(f"  {c}: {reps[c]}")
    fingers["thumb"], reps["thumb"] = fit_thumb(hand, w, gr, fingers, spec, rng)
    log(f"  thumb: {reps['thumb']}")
    return measure(hand, w, gr, spec, arm, solve_arm(arm, gr, spec, held), fingers, reps, log)


def solve_free(hand: P.Hand, w: Weapon, spec: dict, held: tuple, log=print) -> dict:
    """A hand that holds nothing: open or half closed as `want` says, put on the screen like a first hand; its socket only tells where the weapon is from it."""
    fingers = {c: list(batch_deltas(hand, c, np.radians([[spec["abd"][c], *spec["want"][c]]]))[0]) for c in P.FINGERS}
    ax = ThumbAxes(hand)
    a = np.radians(spec["thumb"])
    D0 = rot(ax.h[0], a[0]) @ rot(np.cross(ax.h[0], ax.t[0]), a[1]) @ rot(ax.t[0], a[2])
    D1 = D0 @ rot(ax.h[1], a[3])
    fingers["thumb"] = [D0, D1, D1 @ rot(ax.h[2], a[4])]
    arm = Arm(hand)
    al = math.radians(spec["alpha"])
    d = math.cos(al) * hand.g + math.sin(al) * hand.f
    sol = solve_arm(arm, Grip(np.zeros(3), np.eye(3), d), spec)
    R = sol["D"]["hand"]
    gr = Grip(R.T @ (arm.to_skel(held[0], sol["mid"]) - sol["o"]["hand"]) + arm.o["hand"], R.T @ SKEL_TO_CAM.T @ held[1])
    return measure(hand, w, gr, spec, arm, sol, fingers, {}, log)


def measure(hand: P.Hand, w: Weapon, gr: Grip, spec: dict, arm: Arm, sol: dict, fingers: dict, reps: dict, log=print) -> dict:
    left, faces = hand.side == "l", hand.tris
    log(f"  wrist: { {k: round(v, 1) for k, v in sol['wrist'].items()} } clamped {sol['clamped']}")
    log(f"  dirs: { {k: np.round(v, 2).tolist() for k, v in sol['dirs_cam'].items()} }")
    posed = skin_all(hand, sol, fingers)
    mask = right_mask(hand)
    # the skin against every part of the weapon, exactly: vertices, edge middles and face middles
    R, Wn, Wr = sol["D"]["hand"], sol["o"]["hand"], hand.rest["hand_r"][1]
    back = (posed - Wn) @ R + Wr                                   # posed skin in the space of the open hand, where the weapon is placed
    rf = faces[mask[faces].all(axis=1)]
    dv = w.exact(gr.to_weapon(back[mask]))
    dc = w.exact(gr.to_weapon(back[rf].mean(axis=1)))
    pen = {"vertices_inside": int((dv < 0).sum()), "deepest_vertex_mm": round(float(max(-dv.min(), 0)) * 1000, 3), "nearest_vertex_mm": round(float(dv.min()) * 1000, 3),
           "face_centres_inside": int((dc < 0).sum()), "deepest_face_centre_mm": round(float(max(-dc.min(), 0)) * 1000, 3), "vertices_tested": int(mask.sum())}
    st = stretch(hand, faces, posed, mask)
    hit = np.where(mask)[0][dv < 0.0003]
    names = list(hand.W)
    if len(hit):
        from collections import Counter
        log(f"  within 0.3 mm or inside: {Counter(names[int(np.argmax([hand.W[b][i] for b in names]))] for i in hit)}")
    if (dc < 0).any():
        log(f"  faces inside: {[(names[int(np.argmax([hand.W[b][f].sum() for b in names]))], [round(float(x), 4) for x in q]) for f, q in zip(rf[dc < 0], gr.to_weapon(back[rf[dc < 0]].mean(axis=1)))]}")
    log(f"  penetration: {pen}")
    log(f"  stretch: {st}")
    # the weapon in camera space: hand x socket
    o_cam = arm.to_cam(Wn + R @ (gr.org - Wr), sol["mid"])
    B_cam = SKEL_TO_CAM @ R @ gr.B
    cam_v = arm.to_cam(posed, sol["mid"])
    if left:
        o_cam, B_cam, cam_v = o_cam * MIRROR, B_cam * MIRROR[:, None] * MIRROR, cam_v * MIRROR
    return {"side": hand.side, "hand": hand, "spec": spec, "grip": gr, "fingers": fingers, "reports": reps, "sol": sol, "posed": posed, "cam": cam_v, "mask": mask, "pen": pen,
            "stretch": st, "weapon_cam": (o_cam, B_cam), "arm": arm}


# ---- renders --------------------------------------------------------------------------------------------------------------------------------------

def material(name: str, maps: Path | None, colour=(0.3, 0.3, 0.3), metal=0.0, rough=0.6) -> bpy.types.Material:
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    bs = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
    bs.inputs["Base Color"].default_value = (*colour, 1.0)
    bs.inputs["Metallic"].default_value = metal
    bs.inputs["Roughness"].default_value = rough
    if maps is not None:
        def tex(f: str, data: bool):
            t = nt.nodes.new("ShaderNodeTexImage")
            t.image = bpy.data.images.load(str(maps / f), check_existing=True)
            if data:
                t.image.colorspace_settings.name = "Non-Color"
            return t
        nt.links.new(tex("fp_skin_albedo.png", False).outputs["Color"], bs.inputs["Base Color"])
        nt.links.new(tex("fp_skin_roughness.png", True).outputs["Color"], bs.inputs["Roughness"])
        nm = nt.nodes.new("ShaderNodeNormalMap")
        nm.inputs["Strength"].default_value = 0.8
        nt.links.new(tex("fp_skin_normal.png", True).outputs["Color"], nm.inputs["Color"])
        nt.links.new(nm.outputs["Normal"], bs.inputs["Normal"])
    return m


def put_scene(res: dict, obj) -> None:
    """The posed arm and the weapon as plain meshes in the camera's space (Blender world = CAM_TO_BL x camera space)."""
    for o in [o for o in bpy.data.objects if o.name.startswith("carried_")]:
        bpy.data.objects.remove(o)
    a = obj.copy()
    a.data = obj.data.copy()
    a.name, a.hide_render = "carried_arm", False
    a.modifiers.clear()
    a.parent = None
    bpy.context.scene.collection.objects.link(a)
    cam_v, keep = res["hands"][0]["cam"].copy(), np.zeros(len(obj.data.vertices), bool)
    for h in res["hands"]:
        cam_v[h["mask"]] = h["cam"][h["mask"]]
        keep |= h["mask"]
    a.data.vertices.foreach_set("co", (cam_v @ CAM_TO_BL.T).astype(np.float32).ravel())
    a.data.update()
    import bmesh
    bm = bmesh.new()
    bm.from_mesh(a.data)
    bm.verts.ensure_lookup_table()
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not keep[v.index]], context="VERTS")
    bm.to_mesh(a.data)
    bm.free()
    a.data.materials.clear()
    a.data.materials.append(material("carried_skin", ROOT / "assets/forged/fp_arms"))
    from mathutils import Matrix
    looks = {"held_blade": ((0.42, 0.44, 0.46), 0.8, 0.38), "held_forged": ((0.12, 0.12, 0.125), 0.7, 0.5), "held_leather": ((0.10, 0.045, 0.02), 0.0, 0.75),
             "held_rust": ((0.20, 0.09, 0.04), 0.3, 0.8), "held_timber": ((0.20, 0.12, 0.065), 0.0, 0.8), "held_ash": ((0.30, 0.20, 0.115), 0.0, 0.7), "held_horn": ((0.30, 0.22, 0.13), 0.0, 0.5),
             "held_iron": ((0.12, 0.12, 0.125), 0.7, 0.5), "held_pewter": ((0.35, 0.24, 0.10), 0.7, 0.5), "held_pane": ((0.55, 0.30, 0.08), 0.0, 0.5)}
    o, B = res["weapon_cam"]
    co = (res["weapon"].V @ B.T + o) @ CAM_TO_BL.T
    end = 0
    for src, n0, n in res["weapon"].objs:
        w = src.copy()
        w.data = src.data.copy()
        w.name, w.hide_render, end = "carried_weapon", False, n0 + n
        bpy.context.scene.collection.objects.link(w)
        w.matrix_world = Matrix.Identity(4)
        w.data.vertices.foreach_set("co", co[n0:n0 + n].astype(np.float32).ravel())
        w.data.update()
        for k, m in enumerate(list(w.data.materials)):
            c, me, ro = looks.get(m.name.split(".")[0], ((0.3, 0.3, 0.3), 0.0, 0.6))
            w.data.materials[k] = material("carried_" + m.name, None, c, me, ro)
    if res["weapon"].rods:
        me, T = bpy.data.meshes.new("carried_rods"), res["weapon"].T
        me.from_pydata(co[end:].tolist(), [], (T[(T >= end).all(axis=1)] - end).tolist())
        me.materials.append(material("carried_string", None, (0.45, 0.40, 0.30), 0.0, 0.9))
        bpy.context.scene.collection.objects.link(bpy.data.objects.new("carried_rods", me))


def render_setup() -> None:
    sc = bpy.context.scene
    for e in ("BLENDER_EEVEE", "BLENDER_EEVEE_NEXT"):
        try:
            sc.render.engine = e
            break
        except TypeError:
            continue
    sc.world = bpy.data.worlds.new("w")
    sc.world.use_nodes = True
    bg = next(n for n in sc.world.node_tree.nodes if n.type == "BACKGROUND")
    bg.inputs["Color"].default_value = (0.42, 0.45, 0.50, 1.0)
    bg.inputs["Strength"].default_value = 0.8
    sc.view_settings.view_transform = "Standard"
    for nm, d, en, col in (("key", (0.6, 1.0, 0.5), 3.2, (1.0, 0.94, 0.85)), ("rim", (-0.8, 0.5, -0.6), 1.6, (0.8, 0.9, 1.0))):
        l = bpy.data.objects.new("light_" + nm, bpy.data.lights.new(nm, "SUN"))
        l.data.energy, l.data.color, l.data.angle = en, col, 0.2
        from mathutils import Vector
        l.rotation_euler = Vector(CAM_TO_BL @ np.array(d)).to_track_quat("Z", "Y").to_euler()
        sc.collection.objects.link(l)
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    cam.data.clip_start = 0.005
    sc.collection.objects.link(cam)
    sc.camera = cam


def render(path: Path, eye=None, at=None, up=(0.0, 1.0, 0.0), tan_half: float = CAM_TAN, size=(1920, 1080), border=None) -> None:
    """eye None: the game's first-person viewmodel camera; else a camera at `eye` looking at `at` (camera space). border: (x0, y0, x1, y1) share of the picture, y down."""
    from mathutils import Matrix
    sc = bpy.context.scene
    cam = sc.camera
    if eye is None:
        eye, B = np.array([0.0, 0.0, CAM_BACK_M]), np.eye(3)
    else:
        z = unit(np.asarray(eye, float) - np.asarray(at, float))
        x = unit(np.cross(up, z))
        B = np.stack([x, np.cross(z, x), z], axis=1)
    M = np.eye(4)
    M[:3, :3], M[:3, 3] = CAM_TO_BL @ B, CAM_TO_BL @ np.asarray(eye, float)
    cam.matrix_world = Matrix(M.tolist())
    cam.data.sensor_fit = "VERTICAL"
    cam.data.angle_y = 2.0 * math.atan(tan_half)
    sc.render.resolution_x, sc.render.resolution_y = size
    sc.render.resolution_percentage = 100
    sc.render.use_border = sc.render.use_crop_to_border = border is not None
    if border is not None:
        x0, y0, x1, y1 = border
        sc.render.border_min_x, sc.render.border_max_x, sc.render.border_min_y, sc.render.border_max_y = x0, x1, 1 - y1, 1 - y0
    sc.render.filepath = str(path)
    bpy.ops.render.render(write_still=True)


def render_all(res: dict, obj, out: Path) -> None:
    k = res["key"].replace(":", "_").replace("wpn_", "").replace("shd_", "").replace("off_", "")
    put_scene(res, obj)
    render(out / f"{k}_game.png")
    for n, h in enumerate(res["hands"]):
        m = MIRROR if h["side"] == "l" else 1.0                                   # the check views of a left hand are the right hand's, in the mirror
        name = k if n == 0 else f"{k}_{h['side']}"
        o, R = h["sol"]["o"], h["sol"]["D"]["hand"]
        wr = h["arm"].to_cam(o["hand"], h["sol"]["mid"])
        kn = h["arm"].to_cam(o["hand"] + R @ (h["hand"].rest["middle_01_r"][1] - h["hand"].rest["hand_r"][1]), h["sol"]["mid"])
        fist = 0.4 * wr + 0.6 * kn
        dirs = h["sol"]["dirs_cam"]
        c = 0.5 * (wr + h["arm"].to_cam(o["lowerarm"], h["sol"]["mid"]))
        view = lambda f, eye, at, **kw: render(out / f"{name}_{f}.png", eye=eye * m, at=at * m, **kw)
        view("fist", np.array([0.0, 0.0, CAM_BACK_M]), fist, tan_half=0.22, size=(1200, 1000))
        view("thumb", fist + 0.45 * unit(dirs["haft"] + np.array([-0.9, 0.0, 0.5])), fist, tan_half=0.2, size=(1200, 1000))
        view("palm_side", fist + np.array([-0.45, 0.02, 0.0]), fist, tan_half=0.24, size=(1200, 1000))
        view("knuckles", fist + np.array([0.12, 0.10, -0.45]), fist, tan_half=0.24, size=(1200, 1000))
        view("side", c + np.array([1.3, 0.15, 0.0]), c + np.array([0, 0.1, 0]), tan_half=0.38, size=(1400, 1000))
        view("side_in", c + np.array([-1.3, 0.15, 0.0]), c + np.array([0, 0.1, 0]), tan_half=0.38, size=(1400, 1000))
        view("top", c + np.array([0.0, 1.3, 0.01]), c, up=(0, 0, -1), tan_half=0.35, size=(1400, 1000))


def gd(v: np.ndarray) -> list[float]:
    return [round(float(x), 6) for x in P.BLENDER_TO_GODOT @ v]


def f6(v) -> list[float]:
    return [round(float(x), 6) for x in v]


def euler_yxz_deg(B: np.ndarray) -> list[float]:
    """(pitch, yaw, roll) of Quaternion.from_euler / Basis.from_euler: B = Ry Rx Rz."""
    return [math.degrees(math.asin(max(-1.0, min(1.0, -B[1, 2])))), math.degrees(math.atan2(B[0, 2], B[2, 2])), math.degrees(math.atan2(B[1, 0], B[1, 1]))]


def to_json(res: dict) -> dict:
    o_cam, B_cam = res["weapon_cam"]
    first = hand_json(res["hands"][0], o_cam)
    out = {"hand": first.pop("hand"), "model": res["spec"]["model"],
           "idle_pose": [round(float(x), 5) for x in list(o_cam) + euler_yxz_deg(B_cam)],
           "weapon_camera": {"origin": f6(o_cam), "basis": [f6(B_cam[:, j]) for j in range(3)]}}
    if "draw" in res["spec"]:
        out = {"draw": res["spec"]["draw"], "nock": f6(res["spec"]["nock"])} | out
    out.update(first)
    if len(res["hands"]) > 1:
        out["second"] = hand_json(res["hands"][1], o_cam)
        out["second"]["screen"].pop("weapon")
    return out


def hand_json(res: dict, o_cam: np.ndarray) -> dict:
    sol, gr, arm, hand = res["sol"], res["grip"], res["arm"], res["hand"]
    left = res["side"] == "l"
    s = hand.sfx
    v3 = (lambda v: np.asarray(v) * MIRROR) if left else (lambda v: v)              # out of the mirror: points, and turns
    m3 = (lambda M: M * MIRROR[:, None] * MIRROR) if left else (lambda M: M)
    real = lambda b: b[:-len(s)] + "_" + res["side"]
    cam = lambda p: v3(arm.to_cam(p, sol["mid"]))
    Rh, Wn, Wr = sol["D"]["hand"], sol["o"]["hand"], hand.rest["hand" + s][1]
    joints = {"elbow": cam(sol["o"]["lowerarm"]), "hand": cam(Wn), "weapon": o_cam}
    bones = {}
    for c, ds in res["fingers"].items():
        for k, b in enumerate(hand.chain_bones[c]):
            bones[real(b)] = P.to_godot_quat(m3(ds[k]))
            joints[b[:-len(s)]] = cam(Wn + Rh @ (hand.chain_world(c, ds)[k][1] - Wr))
    Bg = P.BLENDER_TO_GODOT @ m3(gr.B)
    return {
        "hand": res["side"],
        "socket": {"origin": gd(v3(gr.org)), "basis": [f6(Bg[:, j]) for j in range(3)]},
        "bones": bones,
        "pads": {c: [round(x, 5) for x in gd(v3(hand.tip(c, res["fingers"][c], 0.69)))] for c in P.CHAIN},
        "arm": {real(b + s): {"rotation": P.to_godot_quat(m3(sol["D"][b])), "origin": gd(v3(sol["o"][b]))} for b in ("upperarm", "lowerarm", "hand")},
        "pole_camera": f6(v3(sol["pole_cam"])), "shoulder_mid": f6(sol["mid"]),
        **({"shoulder_offset": f6(res["spec"]["shoulder"])} if "shoulder" in res["spec"] else {}),
        "screen": {k: [round(float(x), 4) for x in project(v)[0]] for k, v in joints.items()},
        "measures": {"wrist_deg": {k: round(v, 1) for k, v in sol["wrist"].items()}, "penetration": res["pen"], "stretch": {k: v for k, v in res["stretch"].items() if k != "worst"}},
    }


def check(res: dict) -> list[str]:
    w, out = res["sol"]["wrist"], []
    for name, val in (("flexion", w["flexion"]), ("extension", -w["flexion"]), ("radial", w["deviation"]), ("ulnar", -w["deviation"]), ("twist", abs(w["twist"]))):
        if val > LIMITS[name]:
            out.append(f"{name} {val:.1f} > {LIMITS[name]}")
    if res["stretch"]["max"] > MAX_STRETCH:
        out.append(f"stretch {res['stretch']['max']} > {MAX_STRETCH}")
    if res["pen"]["vertices_inside"]:
        out.append(f"{res['pen']['vertices_inside']} vertices inside the weapon")
    if res["sol"]["clamped"]:
        out.append("the arm does not reach")
    return out


def replay(entry: dict, side: str, posed_godot: np.ndarray, rest_godot: np.ndarray) -> float:
    """Reads the exported numbers back the way the game does (bone global = Basis(rotation) x rest basis at the origin), on the shipped fp_arms.glb with its own rest and
    skin; returns the largest distance (metres, model) between that skin and the one that was solved."""
    raw = (ROOT / "assets/forged/fp_arms/fp_arms.glb").read_bytes()
    n = struct.unpack("<I", raw[12:16])[0]
    g, binr = json.loads(raw[20:20 + n]), raw[20 + n + 8:]

    def acc(i: int) -> np.ndarray:
        a = g["accessors"][i]
        v = g["bufferViews"][a["bufferView"]]
        k = {"SCALAR": 1, "VEC3": 3, "VEC4": 4, "MAT4": 16}[a["type"]]
        t = np.dtype({5126: "<f4", 5123: "<u2", 5125: "<u4", 5121: "u1"}[a["componentType"]])
        off = v.get("byteOffset", 0) + a.get("byteOffset", 0)
        stride = v.get("byteStride", t.itemsize * k)
        return np.stack([np.frombuffer(binr, t, k, off + stride * j) for j in range(a["count"])]).astype(np.float64)

    def quat(q) -> np.ndarray:
        x, y, z, w = np.asarray(q, float) / np.linalg.norm(q)
        return np.array([[1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)], [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)],
                         [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)]])

    nodes = g["nodes"]
    par = {c: i for i, nd in enumerate(nodes) for c in nd.get("children", [])}

    def world(i: int) -> np.ndarray:
        nd = nodes[i]
        M = np.eye(4)
        M[:3, :3] = quat(nd.get("rotation", [0, 0, 0, 1])) * np.array(nd.get("scale", [1, 1, 1]))
        M[:3, 3] = nd.get("translation", [0, 0, 0])
        return world(par[i]) @ M if i in par else M

    rest = {nd["name"]: world(i) for i, nd in enumerate(nodes) if "name" in nd}
    new = {k: v.copy() for k, v in rest.items()}
    for b, d in entry["arm"].items():
        new[b][:3, :3], new[b][:3, 3] = quat(d["rotation"]) @ rest[b][:3, :3], d["origin"]
    move = new[f"hand_{side}"] @ np.linalg.inv(rest[f"hand_{side}"])
    new[f"palm_{side}"] = move @ rest[f"palm_{side}"]
    for c in P.CHAIN:
        o = None
        for k in (1, 2, 3):
            b = f"{c}_0{k}_{side}"
            D = move[:3, :3] @ quat(entry["bones"][b])
            o = move[:3, :3] @ rest[b][:3, 3] + move[:3, 3] if o is None else o + prev @ (rest[b][:3, 3] - rest[f"{c}_0{k - 1}_{side}"][:3, 3])
            new[b][:3, :3], new[b][:3, 3], prev = D @ rest[b][:3, :3], o, D
    prim = g["meshes"][0]["primitives"][0]["attributes"]
    sk = g["skins"][0]
    ibm = acc(sk["inverseBindMatrices"]).reshape(-1, 4, 4).transpose(0, 2, 1)
    M = np.stack([new[nodes[j]["name"]] @ ibm[i] for i, j in enumerate(sk["joints"])])
    V, J, Wt = acc(prim["POSITION"]), acc(prim["JOINTS_0"]).astype(int), acc(prim["WEIGHTS_0"])
    Wt = Wt / Wt.sum(axis=1, keepdims=True)
    got = np.einsum("nk,nkij,nj->ni", Wt, M[J], np.concatenate([V, np.ones((len(V), 1))], axis=1))[:, :3]
    worst = 0.0
    for i in range(0, len(V), 500):
        d = np.linalg.norm(V[i:i + 500, None] - rest_godot[None], axis=2)
        near = d.argmin(axis=1)
        ok = d.min(axis=1) < 1e-4
        worst = max(worst, float(np.linalg.norm(got[i:i + 500] - posed_godot[near], axis=1)[ok].max(initial=0.0)))
    return worst


def make_hands(arm_o, obj) -> dict[str, P.Hand]:
    """The right hand as it is, and the left one seen in a mirror: a right hand by name and by shape (its own skin, weights and bones), so that one solver does both."""
    from types import SimpleNamespace as NS
    obj.data.calc_loop_triangles()
    tris = np.array([tuple(t.vertices) for t in obj.data.loop_triangles])
    right = P.Hand(arm_o, obj, "r")
    right.tris = tris
    swap = lambda n: None if n is None else (n[:-2] + ("_l" if n.endswith("_r") else "_r") if n[-2:] in ("_l", "_r") else n)
    S = np.diag([*MIRROR, 1.0])
    bones = {b.name: NS(name=swap(b.name), matrix_local=S @ np.array(b.matrix_local) @ S, parent=None) for b in arm_o.data.bones}
    for b in arm_o.data.bones:
        bones[b.name].parent = bones[b.parent.name] if b.parent else None
    verts = [NS(index=v.index, co=np.array(v.co) * MIRROR, groups=v.groups) for v in obj.data.vertices]
    left = P.Hand(NS(data=NS(bones=list(bones.values()))), NS(data=NS(vertices=verts), vertex_groups=[NS(name=swap(g.name)) for g in obj.vertex_groups]), "r")
    left.side = "l"
    left.tris = tris[:, ::-1]
    return {"r": right, "l": left}


def main() -> None:
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    keys = argv[argv.index("--weapon") + 1].split(",") if "--weapon" in argv else [*CARRIED, *(f"{k}:{s}" for k, d in STATES.items() for s in d)]
    fa = lab.load_forge()
    arm_o, obj = lab.build_rig(fa)
    hands = make_hands(arm_o, obj)
    out = Path(argv[argv.index("--render") + 1]) if "--render" in argv else None
    obj.hide_render = True
    if out is not None:
        out.mkdir(parents=True, exist_ok=True)
        render_setup()
    failed: list[str] = []
    old = json.loads(OUT_JSON.read_text(encoding="utf8"))["weapons"] if OUT_JSON.exists() else {}
    done: dict[str, dict] = {}
    for key in keys:
        base, _, state = key.partition(":")
        spec = bow_state(STATES[base][state]) if state else CARRIED[key]
        print("CARRIED", key)
        res = solve(hands, key, spec)
        for o, *_n in res["weapon"].objs:
            o.hide_render = True
        bad = [f"{h['side']}: {b}" for h in res["hands"] for b in check(h)]
        entry = to_json(res)
        for h, e in zip(res["hands"], (entry, entry.get("second"))):
            m, u = h["mask"], MIRROR if h["side"] == "l" else 1.0
            e["measures"]["replay_error_mm"] = round(replay(e, h["side"], (h["posed"] * u @ P.BLENDER_TO_GODOT.T)[m], (h["hand"].V0 * u @ P.BLENDER_TO_GODOT.T)[m]) * 1000.0 * SCALE, 3)
            print("  replay on fp_arms.glb: largest error", e["measures"]["replay_error_mm"], "mm")
            print("  screen:", e["screen"])
        print("  idle_pose", entry["idle_pose"])
        if key in APPROVED and entry != old.get(key):
            bad.append("this pose is approved: its numbers must not change")
        print("CHECK", key, "PASS" if not bad else "FAIL " + "; ".join(bad))
        done[key] = entry
        failed += bad
        if out is not None:
            render_all(res, obj, out)
    if "--write" in argv:
        assert not failed, failed
        for k, e in done.items():                                       # a state goes into its weapon's entry; a weapon solved again keeps its states
            if ":" in k:
                continue
            old[k] = e | ({"states": old[k]["states"]} if "states" in old.get(k, {}) else {})
        for k, e in done.items():
            base, _, state = k.partition(":")
            if state:
                st = {**old[base].get("states", {}), state: e}
                old[base]["states"] = {s: st[s] for s in STATES[base] if s in st}
        table = {"version": 2, "arms_scale": SCALE, "shoulder_mid": f6(SHOULDER_MID), "camera": {"world_fov_deg": WORLD_FOV_DEG, "vm_fov_deg": VM_FOV_DEG,
                 "vm_ref_depth_m": VM_REF_DEPTH_M, "vm_scale": VM_SCALE, "equivalent_fov_deg": round(math.degrees(2 * math.atan(CAM_TAN)), 4), "equivalent_back_m": round(CAM_BACK_M, 5)},
                 "weapons": {k: old[k] for k in CARRIED if k in old}}
        OUT_JSON.write_text(json.dumps(table, indent=1) + "\n", encoding="utf8", newline="\n")
        print("written", OUT_JSON.relative_to(ROOT).as_posix(), "with", ", ".join(done))


if __name__ == "__main__":
    main()
