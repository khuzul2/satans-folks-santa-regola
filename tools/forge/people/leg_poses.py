"""Writes recipes/leg_poses.json: the poses of the game's clips that bend.py lets a long skirt fall over, one blend shape each:
eleven of village life, four of fighters, four of the sister.

Per pose the seven leg angles (skirt_bend.gd's measure), the plumb line in pelvis space and the leg bones' turns, in Blender axes.
`python3 leg_poses.py [pose ...]` makes the poses that are missing and those named; needs <work>/poses.json (clip_poses.tscn). A pose keeps
its angles when its clip changes later: the shapes of the bodies already made belong to them.
"""
import json
import sys

import numpy as np

from poses import LEG_POSES, angles7, clip_poses, fk, glb, glb_path, pose_at, rest_heads

BODY = "en_villager_film"
TO_BLENDER = np.array([[1, 0, 0], [0, 0, -1], [0, 1, 0]], float)
PICKS = {"stand": ("Idle", .3), "walk_l": ("Villager_Walk_Rec", .25), "walk_r": ("Villager_Walk_Rec", .75), "run_l": ("Villager_Run_Rec", .6),
         "run_r": ("Villager_Run_Rec", .12), "sit": ("Sitting_Idle", 0), "kneel": ("Kneel_Pray", 0), "half": ("Fixing_Kneeling", .12),
         "stoop": ("Farm_Harvest", .5), "guard": ("Villager_Chop", .62), "plant": ("Farm_PlantSeed", .3),
         "smash": ("Brigand_Smash", .55), "lunge": ("Brigand_Lunge", .65), "brace": ("Brigand_Parry", .25), "slash": ("Brigand_Slash", .45),
         "claw": ("Sister_Scratch", .5), "rake": ("Sister_Tear", .3), "reap": ("Sister_Tear", .5), "rend": ("Sister_Tear", .67)}
BONES = ("thigh", "calf", "foot", "ball")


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
        turn = {f"{b}_{s}": np.round(C @ (inv @ M[f"{b}_{s}"][:3, :3]) @ C.T, 5).tolist() for b in BONES for s in "lr" if f"{b}_{s}" in M}
        table[name] = {"clip": clip, "at": t, "angles": [round(float(x), 1) for x in angles7(M, head)],
                       "down": np.round(C @ (inv @ np.array([0, -1.0, 0])), 5).tolist(), "turn": turn}
        print(name, table[name]["angles"], table[name]["down"], list(turn))
    with open(LEG_POSES, "w", encoding="utf-8", newline="\n") as f:
        json.dump(table, f, indent=1)


if __name__ == "__main__":
    main(sys.argv[1:])
