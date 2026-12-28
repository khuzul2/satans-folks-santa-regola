"""Writes recipes/leg_poses.json: the poses of the game's clips that bend.py lets a long skirt fall over, one blend shape each:
eleven of village life, four of fighters, four of the sister, five of the zealot, two of steps to the side, two of a villager's blows, one of picking up, one seat on the rim of a well.

Per pose the seven leg angles (skirt_bend.gd's measure), the plumb line in pelvis space and the leg bones' turns, in Blender axes.
`python3 leg_poses.py [pose ...]` makes the poses that are missing and those named; needs <work>/poses.json (clip_poses.tscn). A pose keeps
its angles when its clip changes later: the shapes of the bodies already made belong to them.
"""
import json
import sys
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from seat_clips import RING_IN, RING_OUT, SEAT  # noqa: E402

from poses import LEG_POSES, angles7, clip_poses, fk, glb, glb_path, pose_at, rest_heads

BODY = "en_villager_film"
TO_BLENDER = np.array([[1, 0, 0], [0, 0, -1], [0, 1, 0]], float)
PICKS = {"stand": ("Idle", .3), "walk_l": ("Villager_Walk_Rec", .25), "walk_r": ("Villager_Walk_Rec", .75), "run_l": ("Villager_Run_Rec", .6),
         "run_r": ("Villager_Run_Rec", .12), "sit": ("Sitting_Idle", 0), "kneel": ("Kneel_Pray", 0), "half": ("Fixing_Kneeling", .12),
         "stoop": ("Farm_Harvest", .5), "guard": ("Villager_Chop", .62), "plant": ("Farm_PlantSeed", .3),
         "smash": ("Brigand_Smash", .55), "lunge": ("Brigand_Lunge", .65), "brace": ("Brigand_Parry", .25), "slash": ("Brigand_Slash", .45),
         "claw": ("Sister_Scratch", .5), "rake": ("Sister_Tear", .3), "reap": ("Sister_Tear", .5), "rend": ("Sister_Tear", .67),
         "zeal": ("Zealot_Overhead", .95), "heave": ("Zealot_Overhead", .35), "scythe": ("Zealot_Slash", .65), "swing": ("Zealot_Backhand", .65),
         "crouch": ("Zealot_Guard", .27), "sidle": ("Villager_StrafeL_Rec", .15), "sidle_r": ("Villager_StrafeR_Rec", .25),
         "hew": ("Villager_Chop", .65), "jab": ("Villager_Punch", .85), "pick": ("PickUp_Table", .3),
         "well": ("mestema_sit_idle", 0)}
BONES = ("thigh", "calf", "foot", "ball")
# a shape for one clip alone: the trunk and the arms take their places too, and the cloth lies on the stone
WHOLE = {"well": ("spine_01", "spine_02", "spine_03", "neck_01", "Head", *(f"{b}_{s}" for b in ("clavicle", "upperarm", "lowerarm", "hand") for s in "lr"))}


def main(again: list) -> None:
    G, poses = glb(glb_path(BODY)), clip_poses()
    head, C = rest_heads(G), TO_BLENDER
    table = json.loads(LEG_POSES.read_text(encoding="utf-8")) if LEG_POSES.exists() else {}
    for name, (clip, t) in PICKS.items():
        if name in table and name not in again:
            continue
        M = fk(G, pose_at(poses, clip, t)["m"])
        u, _, v = np.linalg.svd(M["pelvis"][:3, :3])
        inv = (u @ v).T
        turn = {b: np.round(C @ (inv @ M[b][:3, :3]) @ C.T, 5).tolist() for b in (*WHOLE.get(name, ()), *(f"{b}_{s}" for b in BONES for s in "lr")) if b in M}
        table[name] = {"clip": clip, "at": t, "angles": [round(float(x), 1) for x in angles7(M, head)],
                       "down": np.round(C @ (inv @ np.array([0, -1.0, 0])), 5).tolist(), "turn": turn}
        if name in WHOLE:
            p = M["pelvis"]
            middle = inv @ (np.array([0, SEAT, -(RING_IN + RING_OUT) / 2]) - p[:3, 3])
            table[name]["rim"] = {"middle": np.round(C @ middle, 5).tolist(), "radii": [RING_IN, RING_OUT]}
        print(name, table[name]["angles"], table[name]["down"], list(turn))
    with open(LEG_POSES, "w", encoding="utf-8", newline="\n") as f:
        json.dump(table, f, indent=1)


if __name__ == "__main__":
    main(sys.argv[1:])
