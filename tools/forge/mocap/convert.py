#!/usr/bin/env python3
"""Recorded walks, runs, sidesteps and backward walks for the human-shaped bodies (architecture.md 6.5). Needs numpy.

  1. godot --headless --path . res://tools/import/mocap_dump.tscn -- --out=<dump>
  2. python -I tools/forge/mocap/convert.py --cmu <CMU BVH data> --style100 <100STYLE> --dump <dump>
  3. godot --headless --path . res://tools/import/enemy_clip_libraries.tscn      (tools/gd.py tool ... on Windows)

Step 2 reads content_src/characters/mocap/recorded_moves.json and writes
assets/forged/characters/clips/<set>_recorded.json, which step 3 merges into <set>_clips.res. The recordings are
not part of the repository (sources and licences: CREDITS.md).

Every clip is retimed so that at playback rate 1 the planted foot passes under the body at the recipe's `speed`
(for walk and run the archetype's walk_speed or run_speed): keys lie on an even grid close to 60 Hz and the last key
equals the first. A body without a move in its recipe gets no clip of it.

With --settle and --dump alone the clips that are already in the repository get the last touch of settle.py, if they were made before it was; the
recordings are not needed for that.

For a quick trial, --bodies and --moves (comma-separated) convert only those, into an --out that is not the repository's.
"""
import argparse
import json
import sys
from multiprocessing import Pool
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))      # also under `python -I`

import numpy as np                                             # noqa: E402

import quat                                                    # noqa: E402
from build import DRIVEN, TRAVEL, make_move, turn_pelvis        # noqa: E402
from settle import settle_clip                                 # noqa: E402
from skeleton import Skeleton                                  # noqa: E402
from sources import FPS, Libraries                             # noqa: E402

REPO = Path(__file__).resolve().parents[3]
RECIPES = REPO / "content_src" / "characters" / "mocap" / "recorded_moves.json"
OUT = REPO / "assets" / "forged" / "characters" / "clips"
MOVES = ("walk", "run", "advance", *TRAVEL)


def resample(q: np.ndarray, at: np.ndarray) -> np.ndarray:
    """Spherical interpolation of a quaternion track (frames, 4) at fractional frame numbers."""
    i = np.minimum(at.astype(int), len(q) - 2)
    f = (at - i)[:, None]
    a, b = q[i], q[i + 1]
    dot = (a * b).sum(-1, keepdims=True)
    b = np.where(dot < 0, -b, b)
    angle = np.arccos(np.clip(np.abs(dot), -1, 1))
    sin = np.sin(angle)
    near = sin < 1e-6
    safe = np.where(near, 1.0, sin)
    out = np.where(near, a + (b - a) * f, (np.sin((1 - f) * angle) * a + np.sin(f * angle) * b) / safe)
    return out / np.linalg.norm(out, axis=-1, keepdims=True)


UPPER = ("spine", "neck", "Head", "clavicle", "upperarm", "lowerarm", "hand")
TOES = ("ball",)


def soften(q: np.ndarray, half: int) -> np.ndarray:
    """A looping quaternion track (the last key equals the first) averaged over `half` keys each way (Hann weights)."""
    loop = q[:-1]
    weights = np.hanning(2 * half + 3)[1:-1]
    weights /= weights.sum()
    out = np.zeros_like(loop)
    for k, w in zip(range(-half, half + 1), weights):
        other = np.roll(loop, k, axis=0)
        out += w * np.where((other * loop).sum(-1, keepdims=True) < 0, -other, other)
    out /= np.linalg.norm(out, axis=-1, keepdims=True)
    return np.concatenate([out, out[:1]])


def passing_frame(sk: Skeleton, move: dict) -> int:
    """Where the loop should start, so that a crossfade from standing carries the body neither ahead nor back: a frame
    at which one foot passes the other and, of those, the one whose first sixth of a second moves the body's joints
    least forward or back as a whole."""
    local, pelvis = move["as_taken"]
    _, pos = sk.fk(local, sk.to_root(pelvis))
    pos = pos[:-1]
    gap = np.abs(pos[:, sk.index["foot_l"], 2] - pos[:, sk.index["foot_r"], 2])
    passing = np.flatnonzero((gap <= np.roll(gap, 1)) & (gap < np.roll(gap, -1)) & (gap < gap.min() + 0.1))
    if len(passing) == 0:
        return int(gap.argmin())
    body = pos[:, [sk.index[b] for b in DRIVEN if b in sk.index], 2].mean(1)
    lead = FPS // 6
    return int(min(passing, key=lambda k: abs(body[(k + lead) % len(body)] - body[k])))


def from_frame(x: np.ndarray, first: int) -> np.ndarray:
    """A looping track (the last key equals the first) that begins at key `first`."""
    loop = np.roll(x[:-1], -first, axis=0)
    return np.concatenate([loop, loop[:1]])


def bake(sk: Skeleton, move: dict, recipe: dict, hands: str) -> dict:
    """The clip as it goes into the file: resampled by the playback rate, one full loop."""
    first = passing_frame(sk, move)
    move = {**move, "local": from_frame(move["local"], first), "pelvis": from_frame(move["pelvis"], first),
            "contacts": {side: np.roll(c, -first) for side, c in move["contacts"].items()}}
    if move["turn"] is not None:       # sidestep or backward walk: from "travels +Z" to "faces +Z", in skeleton space
        move["local"] = turn_pelvis(sk, move["local"], move["turn"])
        move["pelvis"] = move["pelvis"] @ quat.axis_rotation("Y", np.array(move["turn"])).T
    period = len(move["pelvis"]) - 1
    length = period / FPS / move["rate"]
    keys = max(int(round(length * FPS)), 2)
    at = np.arange(keys + 1) * period / keys
    pelvis = sk.to_root(move["pelvis"])
    pelvis = np.stack([np.interp(at, np.arange(period + 1), pelvis[:, c]) for c in range(3)], 1)
    # The loop is centred on the root; the body's rest and keyframed clips stand with the pelvis a little behind it. Stand there too, or
    # every crossfade from or into another clip slides the body.
    pelvis[:, 1] += sk.rest_offset[1][1]
    pelvis[-1] = pelvis[0]
    rot = {}
    whole = quat.continuous(quat.from_matrix(move["local"]))
    for i, bone in enumerate(sk.names):
        if bone not in DRIVEN:
            continue
        q = resample(whole[:, i], at)
        q = quat.continuous(q)
        for field, parts in (("smooth", UPPER), ("smooth_toes", TOES)):
            if recipe.get(field) and bone.startswith(parts):
                q = quat.continuous(soften(q, recipe[field]))
        q[-1] = q[0] if q[0] @ q[-2] >= 0 else -q[0]
        rot[bone] = np.round(q, 5).tolist()
    steps = []
    for side, contact in move["contacts"].items():
        for frame in np.flatnonzero(contact & ~np.roll(contact, 1)):          # the foot lands
            steps.append([side, round(float(frame / period * length), 4)])
    steps.sort(key=lambda s: s[1])
    return settle_clip(sk, {"length": round(length, 6), "loop": True, "speed": recipe["speed"], "take": f"{recipe['library']}:{recipe['take']}",
            "hands": hands, "steps": steps, "pelvis": np.round(pelvis, 5).tolist(), "rot": rot})


def one(job: tuple) -> tuple:
    body, kind, spec, args = job
    sk = Skeleton(str(Path(args["dump"]) / f"skel_{spec['body']}.json"))
    with open(Path(args["dump"]) / "pose_clips.json", encoding="utf-8") as f:
        today = json.load(f)
    recipe = spec[kind]
    move = make_move(sk, Libraries(args["cmu"], args["style100"]), today, recipe, kind)
    clip = bake(sk, move, recipe, spec["hands"])
    note = "%-14s %-9s %-28s natural %.2f m/s rate %.2f length %.3f s loop error %.3f" % (
        body, kind, clip["take"], move["natural"], move["rate"], clip["length"], move["error"])
    if move["turn"] is not None:
        note += " yaw %+.1f deg" % move["yaw"]
    return body, kind, spec["set"], recipe["clip"], clip, note


def write(out: Path, set_name: str, clips: dict) -> None:
    with open(out / f"{set_name}_recorded.json", "w", encoding="utf-8", newline="\n") as f:
        json.dump({"made_by": "tools/forge/mocap/convert.py", "clips": clips}, f, separators=(",", ":"))
        f.write("\n")


def settle_all(bodies: dict, dump: Path, out: Path) -> int:
    done = 0
    for set_name in sorted({spec["set"] for spec in bodies.values()}):
        with open(out / f"{set_name}_recorded.json", encoding="utf-8") as f:
            clips = json.load(f)["clips"]
        for spec in (s for s in bodies.values() if s["set"] == set_name):
            sk = Skeleton(str(dump / f"skel_{spec['body']}.json"))
            for clip in (spec[kind]["clip"] for kind in MOVES if kind in spec):
                if clip in clips and not clips[clip].get("settled"):
                    clips[clip] = settle_clip(sk, clips[clip])
                    done += 1
        write(out, set_name, clips)
    print(f"[MOCAP] settled clips={done}")
    return 0


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--settle", action="store_true", help="only settle the clips that are there")
    ap.add_argument("--cmu", help="CMU BVH data folder (001/01_01.bvh ...)")
    ap.add_argument("--style100", help="100STYLE folder (Frame_Cuts.csv and one folder per style)")
    ap.add_argument("--dump", required=True, help="output folder of tools/import/mocap_dump.tscn")
    ap.add_argument("--recipes", default=str(RECIPES))
    ap.add_argument("--out", help=f"default: {OUT.relative_to(REPO)}")
    ap.add_argument("--bodies", help="only these bodies (comma-separated); needs --out")
    ap.add_argument("--moves", help="only these moves (comma-separated); needs --out")
    ap.add_argument("--jobs", type=int, default=4)
    a = ap.parse_args()
    out = Path(a.out) if a.out else OUT
    if (a.bodies or a.moves) and out.resolve() == OUT.resolve():
        ap.error("--bodies / --moves make partial sets: give an --out that is not the repository's clip folder")
    with open(a.recipes, encoding="utf-8") as f:
        bodies = json.load(f)["bodies"]
    if a.settle:
        return settle_all(bodies, Path(a.dump), out)
    if not a.cmu or not a.style100:
        ap.error("--cmu and --style100 are needed to make clips")
    args = {"cmu": a.cmu, "style100": a.style100, "dump": a.dump}
    wanted_bodies = a.bodies.split(",") if a.bodies else list(bodies)
    wanted_moves = a.moves.split(",") if a.moves else list(MOVES)
    unknown = [n for n in wanted_bodies if n not in bodies] + [n for n in wanted_moves if n not in MOVES]
    if unknown:
        ap.error("unknown body or move: " + ", ".join(unknown))
    jobs = [(body, kind, spec, args) for body, spec in bodies.items() if body in wanted_bodies
            for kind in MOVES if kind in wanted_moves and kind in spec]
    if not jobs:
        ap.error("no recipe for these bodies and moves")
    sets: dict[str, dict] = {}
    with Pool(a.jobs) as pool:
        for _body, _kind, set_name, clip_name, clip, note in pool.imap(one, jobs):
            print(note)
            sets.setdefault(set_name, {})[clip_name] = clip
    out.mkdir(parents=True, exist_ok=True)
    for set_name, clips in sorted(sets.items()):
        write(out, set_name, clips)
    print(f"[MOCAP] done sets={len(sets)} clips={len(jobs)}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
