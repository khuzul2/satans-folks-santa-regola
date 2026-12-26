#!/usr/bin/env python3
"""Fighting stances: the loop a body stands in between its blows, from recorded boxers (CMU), with its own weapon in its hands.

  1. godot --headless --path . res://tools/import/blow_dump.tscn -- --out=<dump>
  2. python -I tools/forge/mocap/stance.py --cmu <CMU BVH data> --dump <dump> [set ...]
     writes assets/forged/characters/clips/<set>_stance.json (the form of <set>_recorded.json)
  3. godot --headless --path . res://tools/import/enemy_clip_libraries.tscn

From the recording come the feet, the hips, the back and the head: small steps, weight that goes from foot to foot, the head that stays on the
opponent. Where the hands are is set by the recipe, because a boxer's fists are no way to hold a pole or a club; round that place they make the
recorded hands' own small movements, seen from the chest, and the elbows with them. The recipes are in content_src/characters/mocap/stances.json:
  take, start, frames   the part of the recording (60 fps); its two ends are alike and the rest of the seam is spread over the loop
  gain                  how much of the recorded movement round its mean is kept (feet too, so a foot that stands still stays still)
  crouch, face          metres the hips go down; degrees the whole stance is turned (positive: to the body's left)
  upright               0..1 how far the mean of back and neck goes back toward the idle's
  rh, rd, re, lh, le    wrist, weapon direction and elbow as in enemy_blows.py, for a chest that stands over the feet
  lw, lg                the left hand on the shaft, as there
  free, held            how much of the recorded hand's movement round its mean the left and the weapon hand keep (FREE and HELD if left out)
  rate                  playback speed baked into the clip
"""
import argparse
import json
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
sys.path.insert(0, str(HERE.parent))

import numpy as np                                                       # noqa: E402

import quat                                                              # noqa: E402
from build import _leg_ik, turn_pelvis                                   # noqa: E402
from enemy_blows import Body, FIST_L, godot_euler, rot, unit             # noqa: E402
from sources import CMU_MAP, FPS, Libraries, retarget                    # noqa: E402

REPO = HERE.parents[2]
RECIPES = REPO / "content_src" / "characters" / "mocap" / "stances.json"
OUT = REPO / "assets" / "forged" / "characters" / "clips"
LAG = 3                       # frames the hands hang behind the chest
FREE, HELD = 0.55, 0.3         # shares of the recorded hands' own movement: the free one, the one with the weapon
TIP_LAG = 6                   # frames the weapon's tip hangs behind its hand...
TIP_DEG = 100.0               # ...and degrees it leans back for every metre that the hand is ahead of it
TORSO = ("pelvis", "spine_01", "spine_02", "spine_03", "neck_01", "Head")


class CmuOnly(Libraries):
    def __init__(self, cmu_dir: str):                                     # the parent also wants the 100STYLE table
        self.cmu = Path(cmu_dir)


def close_loop(x: np.ndarray) -> np.ndarray:
    """Spreads the difference between the two ends of a track of numbers over it."""
    u = np.linspace(0, 1, len(x)).reshape(-1, *([1] * (x.ndim - 1)))
    return x + (x[0] - x[-1]) * u


def shrink(track: np.ndarray, gain: float, toward: np.ndarray | None = None, by: float = 0.0) -> np.ndarray:
    """Rotations (frames, 3, 3), closed to a loop, their swing round the mean scaled by `gain`, the mean moved `by` of the way `toward`."""
    q = quat.continuous(quat.from_matrix(track))
    q = close_loop(q)
    q /= np.linalg.norm(q, axis=1, keepdims=True)
    mean = quat.mean_matrix(q)
    off = quat.from_matrix(mean.T @ quat.to_matrix(q))
    off *= np.where(off[:, :1] < 0, -1, 1)
    off = off * gain
    off[:, 0] += 1 - gain
    if toward is not None:
        a, b = quat.from_matrix(mean), quat.from_matrix(toward)
        b = b * (1 if a @ b >= 0 else -1)
        m = a * (1 - by) + b * by
        mean = quat.to_matrix(m / np.linalg.norm(m))
    return mean @ quat.to_matrix(off / np.linalg.norm(off, axis=1, keepdims=True))


def behind(x: np.ndarray, frames: int) -> np.ndarray:
    """A looping track (last = first), softened and late by `frames`."""
    loop = x[:-1]
    w = np.hanning(2 * frames + 3)[1:-1]
    w /= w.sum()
    out = sum(k * np.roll(loop, i, axis=0) for i, k in enumerate(w))
    return np.concatenate([out, out[:1]])


def make(body: Body, libs: Libraries, recipe: dict) -> dict:
    sk, ix = body.sk, body.sk.index
    local, pelvis = retarget(sk, libs, "cmu", recipe["take"])
    part = slice(recipe["start"], recipe["start"] + recipe["frames"] + 1)
    local, pelvis = local[part].copy(), pelvis[part].copy()
    R, _ = sk.fk(local, sk.to_root(pelvis))
    ahead = (R[:, ix["Head"]] @ sk.rest_rot[ix["Head"]].T @ np.array([0, 0, 1.0])).mean(0)
    face = -np.arctan2(ahead[0], ahead[2]) + np.radians(recipe.get("face", 0.0))
    local = turn_pelvis(sk, local, face)
    pelvis = (pelvis - pelvis.mean(0) * [1, 0, 1]) @ rot("Y", np.degrees(face)).T
    R, P = sk.fk(local, sk.to_root(pelvis))
    own = {s: _own_way(sk, R, P, s) for s in "lr"}
    gain, up = recipe["gain"], recipe.get("upright", 0.0)
    hybrid = np.tile(body.local, (len(local), 1, 1, 1))
    for bone in CMU_MAP:
        if bone.startswith(("clavicle", "upperarm", "lowerarm", "hand")):
            continue
        toward = body.local[ix[bone]] if bone in TORSO[1:] else None
        hybrid[:, ix[bone]] = shrink(local[:, ix[bone]], gain, toward, up)
    feet = {s: close_loop(P[:, ix["foot_" + s]]) for s in "lr"}
    hips = close_loop(pelvis)
    floor = min(np.percentile(P[:, ix["ball_" + s], 1], 10) for s in "lr") - sk.rest_pos[ix["ball_l"], 1]
    ground = {s: np.percentile(feet[s][:, 1], 10) for s in "lr"}
    middle = (feet["l"].mean(0) + feet["r"].mean(0)) / 2 * [1, 0, 1]
    ankles = {}
    for s in "lr":
        mean = feet[s].mean(0) * [1, 0, 1] + [0, ground[s], 0]
        ankles[s] = mean + (feet[s] - mean) * gain - middle - [0, floor, 0]
    mean = hips.mean(0)
    hips = mean + (hips - mean) * gain - middle - [0, floor + recipe.get("crouch", 0.0), 0]
    # the feet keep the way they point in the world while the hips above them move less
    foot = {s: shrink(R[:, ix["foot_" + s]], gain) for s in "lr"}
    solved = R.copy()
    for s in "lr":
        solved[:, ix["foot_" + s]] = foot[s]
    _leg_ik(sk, hybrid, hips, solved, P, ankles)
    R, P = sk.fk(hybrid, sk.to_root(hips))
    out = _arms(body, recipe, hybrid, R, P, own)
    out[-1], hips[-1] = out[0], hips[0]
    return _bake(sk, out, hips, recipe)


def _own_way(sk, R, P, side: str) -> tuple[np.ndarray, np.ndarray]:
    """The recorded hand and elbow round their mean places, seen from the chest and closed to a loop."""
    chest = sk.index["spine_03"]
    out = []
    for joint in ("hand", "lowerarm"):
        seen = np.einsum("tji,tj->ti", R[:, chest] @ sk.rest_rot[chest].T, P[:, sk.index[f"{joint}_{side}"]] - P[:, chest])
        out.append(close_loop(seen - seen.mean(0)))
    return out[0], out[1]


def _arms(body: Body, recipe: dict, local, R, P, own: dict) -> np.ndarray:
    sk, ix = body.sk, body.sk.index
    frames = len(R)
    chest = ix["spine_03"]
    turned = R[:, chest] @ np.swapaxes(R[:, chest], -1, -2).mean(0)               # the chest's swing round its mean, near enough
    turned = quat.to_matrix(quat.continuous(quat.from_matrix(turned)))
    turned = quat.to_matrix((lambda q: q / np.linalg.norm(q, axis=1, keepdims=True))(behind(quat.continuous(quat.from_matrix(turned)), LAG)))
    at = behind(P[:, chest], LAG)
    home = P[:, chest].mean(0)
    shift = home * [1, 0, 1]                                                      # the recipe is written for a chest over the root
    out = local.copy()
    on = float(recipe.get("lw", 0.0))
    face = R[:, chest] @ sk.rest_rot[chest].T
    keep = {"l": recipe.get("free", FREE) * (1 - on), "r": recipe.get("held", HELD)}
    sway = {s: np.einsum("tij,tj->ti", face, own[s][0]) * keep[s] for s in "lr"}
    bend = {s: np.einsum("tij,tj->ti", face, own[s][1]) * keep[s] / 0.25 for s in "lr"}          # a quarter of a metre from shoulder to elbow
    ahead = (sway["r"] - behind(sway["r"], TIP_LAG)) * np.radians(TIP_DEG)
    for f in range(frames):
        r, p = R[f].copy(), P[f].copy()
        done = np.zeros(len(sk.names), bool)
        carry = lambda v: at[f] + turned[f] @ (np.array(v, float) + shift - home)  # noqa: E731
        for side in "rl":
            clav = ix[f"clavicle_{side}"]
            r[clav] = r[chest] @ sk.rest_local[clav]
            p[clav] = p[chest] + r[chest] @ sk.rest_offset[clav]
        body._limb("r", carry(recipe["rh"]) + sway["r"][f], unit(turned[f] @ unit(np.array(recipe["re"], float)) + bend["r"][f]), r, p, done, {})
        body._hand_r(unit(turned[f] @ unit(np.array(recipe["rd"], float)) - ahead[f]), float(recipe.get("roll", 0.0)), r, p, {})
        lh, le = carry(recipe["lh"]) + sway["l"][f], unit(turned[f] @ unit(np.array(recipe["le"], float)) + bend["l"][f])
        body._limb("l", lh, le, r, p, done, {})
        if on > 0.0:
            hand = ix["hand_l"]
            shaft = r[ix["hand_r"]] @ body.shaft
            point = p[ix["hand_r"]] + r[ix["hand_r"]] @ body.grip + shaft * recipe["lg"]
            across, palm = body._palm_l()
            wrist = point
            for _ in range(6):
                body._limb("l", wrist, le, r, p, done, {})
                held = body._round(shaft, across, palm, unit(p[hand] - p[ix["lowerarm_l"]]))
                wrist = point - held @ palm
            body._limb("l", wrist, le, r, p, done, {})
            body._turn_hand("l", body._round(shaft, across, palm, unit(p[hand] - p[ix["lowerarm_l"]])) @ r[hand].T, r, p, {})
        for bone in ("clavicle", "upperarm", "lowerarm", "hand"):
            for side in "lr":
                i = ix[f"{bone}_{side}"]
                out[f, i] = r[sk.parents[i]].T @ r[i]
        if on > 0.0:
            for finger, deg in FIST_L.items():
                i = ix[finger + "_l"]
                out[f, i] = sk.rest_local[i] @ godot_euler(deg)
    return out


def _bake(sk, local, hips, recipe: dict) -> dict:
    rate = recipe.get("rate", 1.0)
    length = (len(hips) - 1) / FPS / rate
    keys = int(round(length * FPS))
    at = np.arange(keys + 1) * (len(hips) - 1) / keys
    i = np.minimum(at.astype(int), len(hips) - 2)
    u = at - i
    pelvis = sk.to_root(hips)
    clip = {"length": round(length, 6), "loop": True, "speed": 0.0, "take": f"cmu:{recipe['take']}", "steps": [],
            "pelvis": np.round(pelvis[i] * (1 - u)[:, None] + pelvis[i + 1] * u[:, None], 5).tolist(), "rot": {}}
    whole = quat.continuous(quat.from_matrix(local))
    for b, bone in enumerate(sk.names):
        if bone not in CMU_MAP and not (recipe.get("lw") and bone[:-2] in FIST_L and bone.endswith("_l")):
            continue
        q = whole[i, b] * (1 - u)[:, None] + whole[i + 1, b] * u[:, None]
        q = quat.continuous(q / np.linalg.norm(q, axis=1, keepdims=True))
        q[-1] = q[0] if q[0] @ q[-2] >= 0 else -q[0]
        clip["rot"][bone] = np.round(q, 5).tolist()
    return clip


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--cmu", required=True)
    ap.add_argument("--dump", required=True, help="output folder of tools/import/blow_dump.tscn")
    ap.add_argument("--out", default=str(OUT))
    ap.add_argument("sets", nargs="*")
    a = ap.parse_args()
    recipes = json.loads(RECIPES.read_text(encoding="utf-8"))["sets"]
    libs = CmuOnly(a.cmu)
    for name in a.sets or recipes:
        clips = {}
        for clip, recipe in recipes[name].items():
            clips[clip] = make(Body(Path(a.dump), recipe["archetype"], guard="idle"), libs, recipe)
            clips[clip]["hands"] = recipe["hands"]
            print(f"{name} {clip} {clips[clip]['length']:.2f} s from {clips[clip]['take']}")
        with open(Path(a.out) / f"{name}_stance.json", "w", encoding="utf-8", newline="\n") as f:
            json.dump({"made_by": "tools/forge/mocap/stance.py", "clips": clips}, f, separators=(",", ":"))
            f.write("\n")
    return 0


if __name__ == "__main__":
    sys.exit(main())
