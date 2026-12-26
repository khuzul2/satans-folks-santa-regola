"""The three levels of detail of an animal as plain arrays: the hide (body, horns, eyes, lids) and the coat of locks."""
from __future__ import annotations

import bpy
import numpy as np
from scipy.spatial import cKDTree

import groom
import mesh
import paint
import view

BODY, HORN, EYE, LID = 0, 1, 2, 3


def density(A, P):
    """Where a coarser body keeps its triangles: eyes, lips and ears first, then the bare legs, least under the long hair."""
    q = np.stack((np.abs(P[:, 0]), P[:, 1], P[:, 2]), 1)
    H = A.H.inv(q)
    d = np.full(len(P), .22)
    d[(H[:, 0] > 0) & (H[:, 2] > -.1)] = .72
    d[P[:, 2] < A.J["elbow"][2] - .03] = .62
    d[P[:, 2] < A.J["pastern_f"][2]] = .40
    ear = np.array(A.ear_path)
    d[np.min(np.linalg.norm(q[:, None] - ear[None], axis=2), 1) < .03] = .75
    e = np.linalg.norm(q - A.eye_c, axis=1) / A.eye_r
    d[e < 1.6] = .97
    hs = A.hs
    d[(H[:, 0] > .15 * hs) & (H[:, 2] > -.1)] = .80
    return d


def body_uv(A, Q, T):
    lab = mesh.charts(A, Q, T)
    uv = mesh.unwrap(Q, T, lab, lambda k: 1.55 if k in (2, 3) else 1.2 if k in (4, 5, 6, 7) else 1.25 if k >= 8 else .92)
    s = paint.HIDE_SCALE
    return uv * s + np.array((0.0, 1 - s))


def tangents(Q, T, uv):
    ob = view.add_mesh("tan", Q, T)
    me = ob.data
    me.uv_layers.new(name="UVMap").data.foreach_set("uv", uv.astype(np.float32).ravel())
    me.calc_tangents()
    n = len(me.loops)
    t, s, nn = np.empty(n * 3, np.float32), np.empty(n, np.float32), np.empty(n * 3, np.float32)
    me.loops.foreach_get("tangent", t)
    me.loops.foreach_get("bitangent_sign", s)
    vn = np.empty(len(me.vertices) * 3, np.float32)
    me.vertices.foreach_get("normal", vn)
    bpy.data.objects.remove(ob)
    return t.reshape(-1, 3, 3).astype(float), s.reshape(-1, 3)[:, 0].astype(float), vn.reshape(-1, 3).astype(float)


def _place(uv, at):
    return np.array(at[:2]) + uv * np.array(at[2:])


def hide(A, Q, T, uv, spec: dict) -> dict:
    """Body with horns, eyes and lids of both sides: v, f, uv (per corner), part and side of every vertex."""
    V, F, U, part, side = [Q], [T], [uv], [np.zeros(len(Q), int)], [np.zeros(len(Q), int)]
    n = len(Q)

    def add(v, f, u, kind, s):
        nonlocal n
        v = v * (s, 1, 1)
        f = f if s > 0 else f[:, ::-1]
        V.append(v)
        F.append(f + n)
        U.append(u[f])
        part.append(np.full(len(v), kind))
        side.append(np.full(len(v), 1 if s > 0 else 2))
        n += len(v)

    for s in (1, -1):
        if "horn" in A.r and spec.get("horn"):
            v, f, u, _ = mesh.horn(A, *spec["horn"])
            u2 = u.copy()
            f2 = f
            # the last strip runs from the last column back to the first: give it corners of its own
            k = spec["horn"][0]
            extra = {}
            vv, uu = list(v), list(u2)
            ff = []
            for t in f2:
                t = list(t)
                if u2[t[0]][0] >= (k - 1) / k - 1e-9 or max(u2[i][0] for i in t[:2]) >= (k - 1) / k - 1e-9:
                    for j in range(3):
                        if u2[t[j]][0] < 1e-9 and any(u2[q][0] > .6 for q in t):
                            if t[j] not in extra:
                                extra[t[j]] = len(vv)
                                vv.append(v[t[j]])
                                uu.append((1.0, u2[t[j]][1]))
                            t[j] = extra[t[j]]
                ff.append(t)
            add(np.array(vv), np.array(ff), _place(np.array(uu) * (.94, .98) + (.03, .01), paint.HORN_AT), HORN, s)
        if spec.get("eye"):
            (v, f), u = mesh.ball(A, *spec["eye"])
            add(v, f, _place(u * .96 + .02, paint.EYE_AT), EYE, s)
        if spec.get("lid"):
            (v, f), u = mesh.lid(A, *spec["lid"])
            add(v, f, _place(u * .92 + .04, paint.LID_AT), LID, s)
    return {"v": np.concatenate(V), "f": np.concatenate(F), "uv": np.concatenate(U), "part": np.concatenate(part), "side": np.concatenate(side)}


def classes(A):
    """Which strand row a lock is cut from: 0 back, 1 flank, 2 pale, 3 beard and brow."""
    c = A.r["coat"]

    def of(R, p, rng):
        n = len(p)
        j = rng.normal(0, 1, n)
        out = np.ones(n, int)
        out = np.where((R.trunk > .5) & (R.h + j * .05 > c.get("back_from", .90)), 0, out)
        out = np.where((R.neck > .5) & (R.neck_v + j * .008 > .015), 0, out)
        out = np.where((R.trunk > .5) & (R.h + j * .10 < c.get("pale_to", .08)), 2, out)
        out = np.where((R.breech > .5) & (j > 1 - 2.2 * c.get("breech_pale", .4)), 2, out)
        out = np.where(R.tail > .5, 0, out)
        out = np.where(R.head > .5, np.where(R.H[:, 0] > .1, 3, c.get("poll_row", 0)), out)
        out = np.where(rng.random(n) < c.get("mix", .10), rng.integers(0, 3, n), out)
        return out

    return of


def build(A, log):
    """(levels, sheet input): levels[i] = {"hide": ..., "hair": ...}."""
    r = A.r
    P, F = mesh.fine(A, r.get("fine", .0016))
    log(f"{r['id']}: fine body {len(F)} triangles")
    if r.get("lumps"):                                                          # matted wool lies in uneven pads
        amp, freq = r["lumps"]
        L = groom._ss(.02, .06, groom.field(r["coat"], groom.Regions(A, P), "length"))
        P = P + mesh.normals(P, F) * ((paint.fbm(P * (1, 1, .7), freq, 77, 3) - .5) * 2.4 * amp * L)[:, None]
    specs = r["levels"]
    Q, T = mesh.decimate(P, F, specs[0]["body"], density(A, P))
    uv = body_uv(A, Q, T)
    out = []
    for i, s in enumerate(specs):
        if i == 0:
            q, t, u = Q, T, uv
        else:
            q, t, u = mesh.reduce_uv(Q, T, uv, s["body"], density(A, Q) * s.get("even", 1.0))
            deep = groom._ss(.03, .08, groom.field(r["coat"], groom.Regions(A, q), "length"))
            q = q - mesh.normals(q, t) * (deep * s.get("tuck", 0.0))[:, None]              # flat faces must not cut through the hair
        lv = {"hide": hide(A, q, t, u, s)}
        lv["hide"]["n_body"] = len(q)
        # locks are always planted on the finest body, so that they hang in the same places
        lv["hair"] = groom.grow(A, Q, T, mesh.normals(Q, T), s["locks"], s["segs"], s["wide"], r.get("seed", 5) + i, paint.tile, classes(A), s.get("off", 0.0))
        out.append(lv)
        log(f"{r['id']}: level {i}: hide {len(lv['hide']['f'])} hair {len(lv['hair']['f'])}")
    return out, (Q, T, uv)
