"""Weights: how the hide follows the bones. Heat from the bones (Blender's own solver) on the finest body, then what heat cannot know:
the lips part along the mouth, hooves are stiff, ears and tail keep to themselves. At most four bones a vertex."""
from __future__ import annotations

import math

import bpy
import numpy as np
from mathutils import Vector
from scipy.spatial import cKDTree

import levels
import mesh
import rig
import view
from groom import BEARD, SKIRT, Regions, _ss


def armature(A, name="Armature"):
    b = rig.bones(A)
    data = bpy.data.armatures.new(name)
    arm = bpy.data.objects.new(name, data)
    bpy.context.collection.objects.link(arm)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="EDIT")
    made = {}
    for n, (h, t, p) in b.items():
        e = data.edit_bones.new(n)
        e.head, e.tail, e.roll = Vector(h), Vector(t), 0.0
        if p:
            e.parent = made[p]
        made[n] = e
    bpy.ops.object.mode_set(mode="OBJECT")
    return arm


def heat(A, Q, T):
    """(weights [n, bones], names) for the bare body."""
    arm = armature(A, "heat")
    for b in arm.data.bones:
        b.use_deform = b.name not in rig.HAIR_ONLY + tuple(getattr(A, "hair_bones", ()))
    ob = view.add_mesh("skin", Q, T)
    bpy.ops.object.select_all(action="DESELECT")
    ob.select_set(True)
    arm.select_set(True)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.parent_set(type="ARMATURE_AUTO")
    names = list(rig.bones(A))
    W = np.zeros((len(Q), len(names)))
    gi = {g.index: names.index(g.name) for g in ob.vertex_groups}
    for v in ob.data.vertices:
        for g in v.groups:
            W[v.index, gi[g.group]] = g.weight
    bpy.data.objects.remove(ob)
    bpy.data.objects.remove(arm)
    lost = int((W.sum(1) < 1e-4).sum())
    return W, names, lost


def body(A, Q, T, log):
    W, names, lost = heat(A, Q, T)
    log(f"heat: {lost} of {len(Q)} vertices without weight")
    ix = {n: i for i, n in enumerate(names)}
    b = rig.bones(A)
    if lost:                                                                   # from their nearest neighbour that has some
        ok = W.sum(1) > 1e-4
        W[~ok] = W[ok][cKDTree(Q[ok]).query(Q[~ok])[1]]
    W /= W.sum(1, keepdims=True)
    R = Regions(A, Q)
    H, hs = R.H, A.hs
    sg = np.where(Q[:, 0] >= 0, "L", "R")
    left = Q[:, 0] >= 0
    # nothing of one side pulls the other
    for n in names:
        if n.endswith((".L", ".R")) and not n.startswith(("BackShoulder", "FrontShoulder")):
            far = _ss(-.012, .012, Q[:, 0] if n.endswith(".L") else -Q[:, 0])
            W[:, ix[n]] *= far
    # legs hold no trunk bones low down, the trunk takes little from a leg above its joint
    low_f = _ss(A.J["elbow"][2] + .01, A.J["elbow"][2] - .05, Q[:, 2]) * (R.q[:, 0] > .03) * (Q[:, 1] > 0)
    low_h = _ss(A.J["stifle"][2] - .02, A.J["stifle"][2] - .09, Q[:, 2]) * (R.q[:, 0] > .03) * (Q[:, 1] < -.08)
    trunk = [ix[n] for n in ("Body", "Back", "Torso", "Torso2", "Torso3", "Neck1", "Tail1", "Tail2", "Tail3")]
    W[:, trunk] *= (1 - np.maximum(low_f, low_h))[:, None]
    # the head is one bone but for jaw and ears
    skull = _ss(.0, .035, H[:, 0] - .35 * np.maximum(0, -(H[:, 2] + .035))) * (H[:, 2] > -.12) * (Q[:, 2] > A.J["shoulder"][2] + .05)
    if hasattr(A, "throat"):                                                     # a long neck: the head ends on the line from the poll to the crook behind the jaw,
        poll, crook = b["Head"][0], np.asarray(A.throat[0], float)                  # or a piece of the throat swings out with the jaw when the head goes down
        way = np.array((0, poll[2] - crook[2], crook[1] - poll[1]))
        fore = _ss(-A.throat[1], A.throat[1], (Q - poll) @ (way / np.linalg.norm(way)))
        skull = skull * fore
        W[:, ix["Head"]] *= fore
        W[:, ix["Jaw"]] *= fore
        W[:, ix["Neck3"]] += (W.sum(1) < 1e-3) * 1e-3
    keep = W[:, ix["Head"]] * 0
    for n in ("Neck3", "Neck2", "Neck1"):
        W[:, ix[n]] *= 1 - skull
    ear = np.array(A.ear_path)
    d = np.min(np.linalg.norm(R.q[:, None] - ear[None], axis=2), 1)
    ea = (ear[-1] - ear[0]) / np.linalg.norm(ear[-1] - ear[0])
    al = ((R.q - ear[0]) @ ea) / np.linalg.norm(ear[-1] - ear[0])
    on = _ss(.040, .028, d) * _ss(.02, .16, al)
    e2 = _ss(.38, .62, al)
    lip = np.interp(H[:, 0], *A.r["head"].get("lip_line", ([.10, .150, .172, .192, .207, .219], [-.020, -.0270, -.0302, -.0325, -.0325, -.0312])))
    jaw = _ss(.0012, -.0012, H[:, 2] - lip) * _ss(.140, .156, H[:, 0])            # below the cut of the mouth: all jaw
    back = _ss(.055, .150, H[:, 0]) * _ss(-.024, -.046, H[:, 2])                   # behind the corner it fades into the cheek
    jaw = np.where(H[:, 0] > .150, jaw, np.maximum(jaw, back * .92))
    face = skull * (1 - on)
    new = np.zeros_like(W)
    new[:, ix["Head"]] = 1 - jaw
    new[:, ix["Jaw"]] = jaw
    W = W * (1 - face[:, None]) + new * face[:, None]
    for s in "LR":
        m = on * (sg == s)
        new = np.zeros_like(W)
        new[:, ix["Ear1." + s]], new[:, ix["Ear2." + s]] = 1 - e2, e2
        W = W * (1 - m[:, None]) + new * m[:, None]
        for p, h, j in (("FF.", "FrontHoof.", "pastern_f"), ("FFB.", "BackHoof.", "pastern_h")):
            z = A.J[j][2]
            near = (np.abs(Q[:, 1] - A.J[j][1]) < .09) & (sg == s)
            m = _ss(z * 1.02, z * .80, Q[:, 2]) * near
            new = np.zeros_like(W)
            new[:, ix[h + s]] = 1
            W = W * (1 - m[:, None]) + new * m[:, None]
    del keep, left
    W /= np.maximum(W.sum(1, keepdims=True), 1e-9)
    # soften where legs, neck and trunk meet
    S = mesh.adjacency(T, len(Q))
    soft = np.clip(1 - skull - np.maximum(low_f, low_h) * .8, 0, 1)[:, None]
    for _ in range(6):
        W = W * (1 - soft * .5) + (S @ W) * soft * .5
    return _four(W), names


def _four(W):
    k = np.argsort(W, 1)[:, :-4]
    W = W.copy()
    np.put_along_axis(W, k, 0, 1)
    W[W < .004] = 0
    return W / W.sum(1, keepdims=True)


def hide(A, Wb, Qb, names, hd):
    """Weights of a hide level (body, horns, eyes, lids) from those of the finest body."""
    ix = {n: i for i, n in enumerate(names)}
    v, part, side = hd["v"], hd["part"], hd["side"]
    W = np.zeros((len(v), len(names)))
    b = part == levels.BODY
    d, i = cKDTree(Qb).query(v[b], k=3)
    w = 1 / np.maximum(d, 1e-6)
    w /= w.sum(1, keepdims=True)
    W[b] = (Wb[i] * w[:, :, None]).sum(1)
    W[part == levels.HORN, ix["Head"]] = 1
    for s, n in ((1, "L"), (2, "R")):
        W[(part == levels.EYE) & (side == s), ix["Eye." + n]] = 1
        W[(part == levels.LID) & (side == s), ix["Lid." + n]] = 1
    return _four(W)


def hair(A, Wb, Tb, names, hr):
    """A lock hangs on the hide it grows from; its free end swings with Skirt, Belly or Beard."""
    ix = {n: i for i, n in enumerate(names)}
    root = (Wb[Tb[hr["pf"]]] * hr["pb"][:, :, None]).sum(1)
    W = root[hr["root"]].copy()
    t, kind = hr["t"], hr["kind"]
    p = hr["p"][hr["root"]]
    m = (kind == BEARD)
    W[m] = 0
    W[m, ix["Jaw"]] = 1 - t[m] * .9
    W[m, ix["Beard"]] = t[m] * .9
    R = Regions(A, p)
    y = p[:, 1]
    reach = _ss(-.20, -.12, y) * _ss(.17, .09, y)
    for s, sg in (("L", 1), ("R", -1)):
        m = (R.trunk > .5) & (np.sign(p[:, 0]) == sg)
        a = m * reach * _ss(.62, .20, R.h) * (.25 + .75 * t) * .75
        W *= (1 - a)[:, None]
        W[:, ix["Skirt." + s]] += a
    return _four(W)


def deform(solver, names, V0, W, R, X):
    """Linear blending, as the engine does it."""
    out = np.zeros_like(V0)
    for i, n in enumerate(names):
        w = W[:, i]
        m = w > 0
        if m.any():
            out[m] += w[m, None] * (X[n] + (V0[m] - solver.h[n]) @ R[n].T)
    return out
