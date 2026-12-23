"""P3-V: the melee swings of the first-person arms, authored as whole arms in front of the game's own camera. Blender 5.3 only.

The game's written paths (content/moves) stay what they are: the invisible HIT path, which decides who is struck and when. What is authored here is the DRAWN path: a swing a
right arm can really make, that passes over the same place on the screen at the same moment.

Run (repeatable, no random numbers):
  blender --background --factory-startup --python tools/forge/fp_arms_swings.py -- [--weapon wpn_sword,wpn_club] [--move sword_heavy] [--dir forward,right] [--strips DIR] [--parts DIR]
  blender --background --factory-startup --python tools/forge/fp_arms_swings.py -- --merge DIR
  blender --background --factory-startup --python tools/forge/fp_arms_swings.py -- --recheck [--write]
  blender --background --factory-startup --python tools/forge/fp_arms_swings.py -- --revise [--weapon ...] [--move ...] [--dir ...] --parts DIR
--recheck solves nothing: it plays every stored track again on the skin as the forge makes it now, with the exact tests, and says what changed (--write puts the new skin measures into
the file; the motion stays). For a change of the arm's weights or of the checks. --revise solves stored moves
again from their own keys, for new rules without losing the look (the tip fastest inside the hit window, cuts that bow); the file holds moves of both kinds. --strips writes pictures per move (8 moments through the game camera, the same 8 from the right side); --parts writes one file per move and direction, so several processes can share the
work; --merge puts the parts into assets/forged/fp_arms/fp_arms_swings.json (the others in it stay), and only when every one passes every check.

Method: seven keys per move (KEYS). A key is the weapon's grip frame, the direction of the elbow and an offset of the shoulder. MOVES says where the fist is and where the blade
points at each key; the turn of the hand about the haft and the elbow are then chosen together over the whole move, and all keys are settled by least squares against: the wrist
limits, the arm's reach, the skin's roll at the elbow, the place and direction of the blade on the screen at contact, the edge leading the cut, no elbow, upper arm or sleeve end in
the middle of the picture, no jump between two frames. The hand never moves on the handle: hand and socket are those of the carried pose (fp_arms_carried.json).

fp_arms_swings.json (metres, degrees, quaternions x, y, z, w; camera space as Godot has it: x right, y up, -z ahead):
  moves.<move id>.forward / right / left / back   one entry per direction of the attack (PlayerCombat.Dir). An entry is used as it is: do NOT turn it by dir_roll_*_deg; the hit path is
                                                  still turned
    windup_s, active_s, recover_s   as in content/moves, unchanged; u = time / (windup + active + recover)
    keys      carried, windup, start, contact, end, follow, carried: `u`, `grip` [x, y, z, pitch, yaw, roll] (the layout of a waypoint in build_combat_content.gd: weapon grip frame,
              Euler order YXZ), `pole_camera` (where the elbow points), `shoulder_offset` (added to the shoulder, the root of the two-bone IK, camera space)
    track     the same motion baked: `u`, `origin`, `rotation`, `pole_camera`, `shoulder_offset`, one row per 1/120 s from the first frame to the last. Between rows lerp / slerp.
              This is the motion to play: the keys alone do not say how it speeds up and slows down (clamped cubic spline over the keys, quaternion components normalised)
    pole_camera_off    pitchfork only, in every key and as a track column: where the elbow of the second (left) hand points. That hand is on the shaft by its carried socket, its shoulder
              gets no offset
    measures  worst values over the track: wrist, reach, skin stretch, skin inside the weapon, distance on the screen to the hit path at contact; `played`: the wrist of the baked track
              every 1/240 s as FpWrist.measure (src/player/fp_wrist.gd) has it; tip_fastest_*, arc_bow: the motion rules of tools/validate/motion_lint.gd on the drawn tip;
              `off_body_when_struck`: picture heights between the striking part and the man's trunk on the frame that strikes him (STRUCK_S; the hit-stop holds that frame) and the two
              after it; `off_body_other_distances`: the worst of the
              frames in STRUCK_MORE; `jump_any_phase`: change of speed from one 60 Hz frame to the next; `free_arm_gap_mm`: weapon to the idle left arm (capsules, skin not measured)
A few drawn cuts cross the screen against the hit path (SIDE, `against`); both are at the same place at contact.
"""
from __future__ import annotations

import json
import math
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import fp_arms_carried as C  # noqa: E402  (first: it switches the other scripts' own runs off)
import bpy  # noqa: E402,F401
import numpy as np  # noqa: E402

import fp_arms_poses as P  # noqa: E402
from fp_arms_poses import rot, unit  # noqa: E402

OUT_JSON = C.ROOT / "assets/forged/fp_arms/fp_arms_swings.json"
KEYS = ("carried", "windup", "start", "contact", "end", "follow", "carried")
DIRS = {"forward": 0.0, "right": 150.0, "left": -38.0, "back": 80.0}              # CombatFeel.dir_roll_*_deg as PlayerCombat._directed uses them
PIVOT = {"sword": (-0.24, -0.30, -0.42), "club": (-0.24, -0.28, -0.40), "handaxe": (-0.24, -0.28, -0.40), "knife": (-0.23, -0.30, -0.40), "pitchfork": (-0.12, -0.38, -0.36)}    # MoveDef.direction_pivot
TIP = {"sword": 0.831, "club": 0.598, "handaxe": 0.510, "knife": 0.335, "pitchfork": 2.108}             # grip origin to tip along the weapon's Y
EDGE = {"sword": True, "club": False, "handaxe": True, "knife": True, "pitchfork": False}               # a blade must lead with its edge
FAR = {"sword": 1.45, "club": 1.2, "handaxe": 1.1, "knife": 1.05, "pitchfork": 2.0}                  # how far ahead the tip should be at contact, if the arm allows
SHOULDER_MAX = 0.12
PEAK_SLACK_S, ARC_BOW_MIN = 1.0 / 60.0, 0.15                                              # content/moves/motion_rules.tres (sample_hz, arc_bow_min), as tools/validate/motion_lint.gd uses them
PLAY_ROOM_DEG = 0.5                                                                       # the game's sway and breath move the arm a little more than the track says
JUMP_HAND_MPS, JUMP_TIP_MPS, JUMP_TURN_DPS = 4.7, 11.0, 1500.0                             # motion_rules.tres pop_hand_mps, pop_tip_mps, pop_hand_dps: change from one 60 Hz frame to the next
# The free left arm of a one-handed weapon as the game holds it (camera space): shoulder, elbow, wrist, first, second and last joint of the middle finger, tip of the thumb; at rest, and
# where it has dropped to FREE_DROP_S after a blow begins. FREE_BONES: from, to, radius.
FREE_REST = ((-0.265, -0.200, 0.030), (-0.364, -0.430, -0.159), (-0.396, -0.135, -0.227), (-0.360, -0.047, -0.278), (-0.348, -0.052, -0.323), (-0.342, -0.087, -0.340), (-0.337, -0.118, -0.315))
FREE_DOWN = ((-0.265, -0.200, 0.030), (-0.388, -0.448, -0.119), (-0.446, -0.155, -0.177), (-0.410, -0.067, -0.228), (-0.398, -0.072, -0.273), (-0.392, -0.107, -0.290), (-0.387, -0.138, -0.265))
FREE_DROP_S = 0.2
FREE_BONES = ((0, 1, 0.065), (1, 2, 0.050), (2, 3, 0.045), (3, 4, 0.030), (4, 5, 0.025), (2, 6, 0.030))
STRAIGHT = ("sword_light_3", "sword_heavy", "knife_light_1", "knife_heavy", "pitchfork_light_1", "pitchfork_light_2", "pitchfork_light_3", "pitchfork_heavy")     # moves with the tag `thrust`
STEP_S = 1.0 / 120.0

# The hit path (content/moves): seconds of windup, active, recover, and the tip at seven even moments of the hit window, camera space.
HIT = {
    "sword_light_1": {"time": (0.10, 0.12, 0.18), "tip": ((-1.030, 0.411, -0.254), (-0.785, 0.539, -0.572), (-0.485, 0.529, -0.906), (-0.170, 0.376, -1.203), (0.151, 0.218, -1.297), (0.455, 0.013, -1.274), (0.715, -0.219, -1.163))},
    "sword_light_2": {"time": (0.08, 0.12, 0.16), "tip": ((0.853, -0.161, -1.215), (0.626, 0.079, -1.605), (0.295, 0.289, -1.912), (-0.095, 0.455, -2.113), (-0.463, 0.535, -2.064), (-0.795, 0.527, -1.890), (-1.063, 0.443, -1.681))},
    "sword_light_3": {"time": (0.09, 0.11, 0.20), "tip": ((-0.364, 0.377, -0.669), (-0.311, 0.261, -0.876), (-0.261, 0.118, -1.058), (-0.213, -0.044, -1.205), (-0.173, -0.095, -1.276), (-0.136, -0.144, -1.343), (-0.101, -0.192, -1.404))},
    "sword_heavy": {"time": (0.22, 0.14, 0.34), "tip": ((-0.459, 0.462, -0.348), (-0.379, 0.330, -0.629), (-0.298, 0.154, -0.881), (-0.213, -0.042, -1.080), (-0.106, -0.096, -1.172), (0.005, -0.134, -1.241), (0.113, -0.170, -1.295))},
    "club_light_1": {"time": (0.16, 0.16, 0.44), "tip": ((0.887, 0.013, -0.592), (0.644, 0.092, -0.948), (0.312, 0.094, -1.246), (-0.057, 0.024, -1.459), (-0.372, 0.027, -1.452), (-0.664, 0.008, -1.340), (-0.912, -0.032, -1.177))},
    "club_light_2": {"time": (0.16, 0.16, 0.44), "tip": ((-0.905, 0.075, -0.469), (-0.668, 0.124, -0.720), (-0.378, 0.105, -0.929), (-0.061, 0.024, -1.063), (0.239, 0.015, -1.039), (0.519, -0.015, -0.939), (0.760, -0.065, -0.795))},
    "club_light_3": {"time": (0.15, 0.15, 0.50), "tip": ((-0.343, 0.479, 0.237), (-0.276, 0.608, -0.135), (-0.206, 0.588, -0.583), (-0.141, 0.398, -1.028), (-0.118, 0.168, -1.260), (-0.098, -0.130, -1.396), (-0.081, -0.450, -1.444))},
    "club_heavy": {"time": (0.30, 0.20, 0.85), "tip": ((-0.263, 0.468, 0.317), (-0.221, 0.632, -0.065), (-0.180, 0.637, -0.551), (-0.141, 0.447, -1.040), (-0.121, 0.187, -1.294), (-0.100, -0.150, -1.433), (-0.081, -0.508, -1.475))},
    "knife_light_1": {"time": (0.04, 0.06, 0.1), "tip": ((-0.352, 0.012, -0.833), (-0.318, -0.004, -1.199), (-0.278, -0.054, -1.543), (-0.236, -0.129, -1.843), (-0.218, -0.141, -1.896), (-0.197, -0.154, -1.943), (-0.160, -0.177, -1.977))},
    "knife_light_2": {"time": (0.04, 0.06, 0.1), "tip": ((0.430, -0.248, -0.877), (0.348, -0.175, -1.259), (0.158, -0.117, -1.594), (-0.099, -0.085, -1.844), (-0.312, -0.050, -1.821), (-0.487, -0.051, -1.669), (-0.604, -0.082, -1.484))},
    "knife_light_3": {"time": (0.04, 0.06, 0.12), "tip": ((0.304, -0.224, -1.000), (0.158, -0.142, -1.312), (-0.028, -0.071, -1.592), (-0.223, -0.015, -1.832), (-0.330, 0.001, -1.867), (-0.424, 0.017, -1.814), (-0.500, 0.020, -1.728))},
    "knife_heavy": {"time": (0.2, 0.1, 0.3), "tip": ((-0.300, -0.032, -0.777), (-0.277, -0.063, -1.170), (-0.252, -0.122, -1.550), (-0.224, -0.201, -1.890), (-0.211, -0.213, -1.960), (-0.193, -0.221, -2.024), (-0.160, -0.220, -2.078))},
    "pitchfork_light_1": {"time": (0.11, 0.09, 0.31), "tip": ((-0.140, 0.995, -1.606), (-0.137, 0.739, -1.773), (-0.130, 0.462, -1.903), (-0.120, 0.168, -2.009), (-0.112, 0.082, -2.075), (-0.106, -0.008, -2.139), (-0.100, -0.099, -2.198))},
    "pitchfork_light_2": {"time": (0.11, 0.09, 0.31), "tip": ((-0.420, 0.708, -1.818), (-0.390, 0.517, -1.903), (-0.359, 0.318, -1.968), (-0.330, 0.116, -2.025), (-0.302, 0.030, -2.082), (-0.271, -0.061, -2.137), (-0.240, -0.153, -2.187))},
    "pitchfork_light_3": {"time": (0.13, 0.1, 0.34), "tip": ((-0.307, 1.303, -1.075), (-0.245, 1.036, -1.416), (-0.180, 0.702, -1.708), (-0.120, 0.310, -1.923), (-0.111, 0.184, -2.025), (-0.105, 0.047, -2.119), (-0.100, -0.089, -2.198))},
    "pitchfork_heavy": {"time": (0.3, 0.14, 0.52), "tip": ((-0.380, 1.415, -0.846), (-0.291, 1.120, -1.286), (-0.202, 0.718, -1.651), (-0.120, 0.238, -1.902), (-0.111, 0.091, -2.013), (-0.105, -0.067, -2.113), (-0.100, -0.222, -2.198))},
    "handaxe_light_1": {"time": (0.12, 0.09, 0.4), "tip": ((-0.340, 0.508, -0.042), (-0.278, 0.524, -0.314), (-0.218, 0.453, -0.596), (-0.156, 0.302, -0.856), (-0.078, 0.111, -1.026), (0.005, -0.125, -1.124), (0.080, -0.372, -1.158))},
    "handaxe_light_2": {"time": (0.12, 0.09, 0.4), "tip": ((0.140, 0.517, -0.250), (0.074, 0.534, -0.584), (-0.013, 0.461, -0.925), (-0.101, 0.304, -1.241), (-0.182, 0.120, -1.420), (-0.263, -0.112, -1.512), (-0.338, -0.355, -1.538))},
    "handaxe_light_3": {"time": (0.13, 0.09, 0.44), "tip": ((-0.099, 0.533, -0.015), (-0.099, 0.552, -0.352), (-0.109, 0.462, -0.708), (-0.118, 0.268, -1.029), (-0.112, 0.070, -1.181), (-0.106, -0.157, -1.241), (-0.100, -0.389, -1.241))},
    "handaxe_heavy": {"time": (0.3, 0.12, 0.6), "tip": ((0.646, 0.292, -0.456), (0.428, 0.392, -0.787), (0.125, 0.387, -1.150), (-0.183, 0.266, -1.495), (-0.335, 0.132, -1.644), (-0.478, -0.045, -1.698), (-0.600, -0.239, -1.664))},
}

# When the hit path strikes a man who stands dead ahead (tools/validate/contact_check.gd), seconds into the move; the ways that miss him there are left out. The hit path decides it, so it
# stands as long as content/moves does. The hit-stop holds the weapon on that very frame, so that is where the drawn weapon must be over his body: BODY, the trunk as the player sees it (picture shares x, y from the
# left top), and STRIKES, the part of the weapon that counts, from .. to as shares of its length.
STRUCK_S = {
    "sword_light_1": {"forward": 0.1000, "right": 0.1000, "left": 0.1000, "back": 0.1000},
    "sword_light_2": {"forward": 0.0800, "right": 0.0800, "left": 0.0800, "back": 0.0800},
    "sword_light_3": {"forward": 0.0900, "right": 0.0900, "left": 0.0900, "back": 0.0900},
    "sword_heavy": {"forward": 0.2200, "right": 0.2200, "left": 0.2200, "back": 0.2200},
    "club_light_1": {"forward": 0.2267, "left": 0.2600, "back": 0.1767},
    "club_light_2": {"forward": 0.2267, "left": 0.2100, "back": 0.2767},
    "club_light_3": {"forward": 0.2167, "left": 0.2500, "back": 0.2833},
    "club_heavy": {"forward": 0.3667, "right": 0.4667, "left": 0.4167, "back": 0.4500},
    "handaxe_light_1": {"forward": 0.1533, "left": 0.1200, "back": 0.2033},
    "handaxe_light_2": {"forward": 0.1200, "back": 0.1200},
    "handaxe_light_3": {"forward": 0.1467, "right": 0.2133},
    "handaxe_heavy": {"forward": 0.3500, "left": 0.3833, "back": 0.3000},
    "knife_light_1": {"right": 0.0733},
    "knife_light_2": {"right": 0.0400, "back": 0.0400},
    "knife_light_3": {"back": 0.0400},
    "knife_heavy": {"forward": 0.2167, "right": 0.2667, "left": 0.2333, "back": 0.2333},
    "pitchfork_light_1": {"forward": 0.1100, "right": 0.1100, "left": 0.1100, "back": 0.1100},
    "pitchfork_light_2": {"forward": 0.1100, "right": 0.1100, "left": 0.1100, "back": 0.1100},
    "pitchfork_light_3": {"forward": 0.1300, "right": 0.1300, "left": 0.1300, "back": 0.1300},
    "pitchfork_heavy": {"forward": 0.3000, "right": 0.3000, "left": 0.3000, "back": 0.3000},
}
# The struck frames after the first on which a man at another distance is hit: the weapon is over him on those too (0.62, 0.75 and 0.88 m; tests/integration/combat/test_knife_reach.gd).
STRUCK_MORE = {("knife_light_1", "right"): 1, ("knife_light_2", "right"): 2}
BODY = ((0.45, 0.06), (0.55, 0.54))
STRIKES = {"sword": (0.35, 1.0), "club": (0.55, 1.0), "handaxe": (0.75, 1.0), "knife": (0.45, 1.0), "pitchfork": (0.93, 1.0)}

# What is posed, per key: the fist (camera space, metres) and the direction of the blade, hilt to tip. `lean`: the shoulder's offset; `dir`: how the blade crosses the screen at contact
# (x right, y up) where it is not the hit path's own direction; `thrust`: the point leads.
MOVES = {
    # a backhand cut: the fist goes low across to the left, the forearm stays under the middle; high left to low right
    "sword_light_1": {"windup": ((-0.02, -0.27, -0.36), (-0.45, 0.85, 0.05)), "start": ((-0.08, -0.26, -0.40), (-0.72, 0.68, -0.15)), "contact": ((0.05, -0.24, -0.50), (-0.20, 0.62, -0.76)),
                      "end": ((0.32, -0.33, -0.43), (0.45, 0.30, -0.84)), "follow": ((0.38, -0.33, -0.34), (0.45, 0.55, -0.70))},
    # the rising forehand back from there: low right to high left
    "sword_light_2": {"windup": ((0.44, -0.34, -0.22), (0.80, 0.10, -0.58)), "start": ((0.40, -0.35, -0.30), (0.72, -0.02, -0.69)), "contact": ((0.16, -0.26, -0.48), (-0.10, 0.45, -0.88)),
                      "end": ((0.03, -0.22, -0.46), (-0.72, 0.42, -0.55)), "follow": ((0.04, -0.24, -0.40), (-0.80, 0.52, -0.30))},
    # the thrust: from the hip, the point on the line all the way
    "sword_light_3": {"thrust": True, "windup": ((0.34, -0.27, -0.03), (-0.28, 0.20, -0.94)), "start": ((0.32, -0.27, -0.10), (-0.28, 0.20, -0.94)), "contact": ((0.12, -0.22, -0.50), (-0.26, 0.17, -0.95)),
                      "end": ((0.06, -0.21, -0.56), (-0.20, 0.10, -0.97)), "follow": ((0.10, -0.22, -0.52), (-0.18, 0.12, -0.97)), "lean": (-0.04, -0.03, -0.09)},
    # the great cut: from above the right shoulder down to the left
    "sword_heavy": {"dir": (-0.62, -0.78), "windup": ((0.40, 0.12, -0.06), (0.30, 0.50, 0.81)), "start": ((0.38, 0.13, -0.14), (0.32, 0.82, 0.47)), "contact": ((0.13, -0.10, -0.50), (-0.28, 0.20, -0.94)),
                    "end": ((-0.02, -0.33, -0.44), (-0.62, -0.40, -0.67)), "follow": ((0.00, -0.34, -0.42), (-0.55, 0.12, -0.82)), "lean": (-0.05, -0.02, -0.08)},
    # the club: a wide flat sweep from the right, the body behind it
    "club_light_1": {"windup": ((0.46, -0.16, -0.08), (0.80, 0.45, 0.40)), "start": ((0.45, -0.17, -0.16), (0.90, 0.35, 0.05)), "contact": ((0.13, -0.17, -0.50), (-0.20, 0.25, -0.94)),
                     "end": ((-0.06, -0.20, -0.44), (-0.92, 0.15, -0.35)), "follow": ((-0.08, -0.24, -0.38), (-0.98, 0.10, 0.10)), "lean": (-0.03, -0.02, -0.05)},
    # the sweep back, a backhand, low
    "club_light_2": {"windup": ((-0.08, -0.25, -0.38), (-0.90, 0.40, 0.10)), "start": ((-0.08, -0.25, -0.42), (-0.93, 0.32, -0.15)), "contact": ((0.13, -0.20, -0.50), (-0.22, 0.28, -0.92)),
                     "end": ((0.38, -0.29, -0.40), (0.62, 0.18, -0.76)), "follow": ((0.42, -0.27, -0.32), (0.50, 0.55, -0.67))},
    # the slam from the shoulder
    "club_light_3": {"windup": ((0.32, 0.14, -0.10), (0.18, 0.80, 0.57)), "start": ((0.30, 0.15, -0.18), (0.12, 0.93, 0.33)), "contact": ((0.14, 0.02, -0.48), (-0.25, 0.60, -0.76)),
                     "end": ((0.08, -0.32, -0.46), (-0.20, -0.45, -0.87)), "follow": ((0.12, -0.34, -0.42), (-0.16, 0.10, -0.98))},
    # the great overhead: the club goes right back over the shoulder, then the whole body comes down with it
    "club_heavy": {"windup": ((0.30, 0.24, 0.05), (0.10, 0.10, 0.99)), "start": ((0.28, 0.27, -0.04), (0.06, 0.55, 0.83)), "contact": ((0.12, 0.05, -0.50), (-0.24, 0.60, -0.76)),
                   "end": ((0.05, -0.38, -0.46), (-0.15, -0.62, -0.77)), "follow": ((0.10, -0.36, -0.42), (-0.16, 0.10, -0.98)), "lean": (-0.04, 0.02, -0.08)},
    # the hand axe: chops from the shoulder, the head thrown ahead of the hand. First from over the left shoulder ...
    "handaxe_light_1": {"windup": ((0.08, -0.02, -0.34), (-0.40, 0.86, 0.32)), "start": ((0.05, -0.01, -0.40), (-0.48, 0.87, 0.10)), "contact": ((0.13, -0.05, -0.50), (-0.25, 0.60, -0.76)),
                        "end": ((0.24, -0.29, -0.46), (0.05, -0.20, -0.98)), "follow": ((0.28, -0.32, -0.40), (0.00, 0.18, -0.98))},
    # ... then from over the right one
    "handaxe_light_2": {"windup": ((0.37, 0.12, -0.08), (0.36, 0.78, 0.51)), "start": ((0.35, 0.13, -0.16), (0.32, 0.93, 0.18)), "contact": ((0.16, -0.02, -0.50), (-0.25, 0.60, -0.76)),
                        "end": ((0.04, -0.28, -0.46), (-0.38, -0.22, -0.90)), "follow": ((0.08, -0.32, -0.42), (-0.36, 0.15, -0.92))},
    # the third straight down
    "handaxe_light_3": {"windup": ((0.27, 0.16, -0.08), (0.06, 0.76, 0.65)), "start": ((0.25, 0.18, -0.16), (0.02, 0.94, 0.34)), "contact": ((0.12, 0.00, -0.49), (-0.24, 0.60, -0.76)),
                        "end": ((0.10, -0.30, -0.46), (-0.18, -0.30, -0.94)), "follow": ((0.13, -0.33, -0.42), (-0.16, 0.14, -0.98)), "lean": (-0.02, -0.01, -0.04)},
    # the felling cut: wide from the right, the whole back in it
    "handaxe_heavy": {"windup": ((0.43, 0.15, 0.02), (0.55, 0.55, 0.63)), "start": ((0.43, 0.13, -0.06), (0.72, 0.68, 0.14)), "contact": ((0.15, -0.05, -0.50), (-0.30, 0.45, -0.84)),
                      "end": ((-0.02, -0.25, -0.46), (-0.72, -0.12, -0.68)), "follow": ((0.02, -0.31, -0.42), (-0.58, 0.14, -0.80)), "lean": (-0.02, -0.05, -0.05)},
    # the knife: no wind-up to speak of. A stab, a slash across, the slash back
    "knife_light_1": {"thrust": True, "windup": ((0.33, -0.24, -0.20), (-0.20, 0.34, -0.92)), "start": ((0.30, -0.24, -0.27), (-0.26, 0.22, -0.94)), "contact": ((0.13, -0.20, -0.50), (-0.26, 0.16, -0.95)),
                      "end": ((0.08, -0.19, -0.57), (-0.20, 0.10, -0.97)), "follow": ((0.13, -0.21, -0.49), (-0.20, 0.16, -0.97)), "lean": (-0.04, -0.03, -0.08)},
    "knife_light_2": {"windup": ((0.38, -0.23, -0.26), (0.45, 0.45, -0.77)), "start": ((0.37, -0.23, -0.31), (0.50, 0.30, -0.81)), "contact": ((0.16, -0.20, -0.50), (-0.20, 0.20, -0.96)),
                      "end": ((0.02, -0.20, -0.47), (-0.70, 0.25, -0.67)), "follow": ((0.05, -0.22, -0.43), (-0.70, 0.38, -0.61))},
    "knife_light_3": {"against": True, "windup": ((0.28, -0.25, -0.32), (-0.50, 0.50, -0.71)), "start": ((0.22, -0.26, -0.38), (-0.70, 0.30, -0.65)), "contact": ((0.20, -0.25, -0.50), (-0.20, 0.20, -0.96)),
                      "end": ((0.33, -0.25, -0.44), (0.50, 0.12, -0.86)), "follow": ((0.36, -0.26, -0.37), (0.42, 0.40, -0.81))},
    # the knife's heavy: drawn back beside the ribs, then the full arm and the shoulder behind the point
    "knife_heavy": {"thrust": True, "windup": ((0.37, -0.22, -0.10), (-0.24, 0.30, -0.92)), "start": ((0.35, -0.21, -0.16), (-0.28, 0.20, -0.94)), "contact": ((0.14, -0.19, -0.52), (-0.26, 0.14, -0.95)),
                    "end": ((0.07, -0.18, -0.62), (-0.20, 0.08, -0.97)), "follow": ((0.11, -0.20, -0.54), (-0.20, 0.14, -0.97)), "lean": (-0.05, -0.03, -0.10)},
    # the fork, both hands on the shaft: drives from the hip along its own line; the second a little from the side, the third dips and comes up, the heavy from far back
    "pitchfork_light_1": {"thrust": True, "windup": (0.02, (-0.10, 0.12)), "start": (0.05, (-0.10, 0.10)), "contact": (-0.12, (-0.09, 0.08)), "end": (-0.19, (-0.09, 0.07)), "follow": (-0.10, (-0.09, 0.10))},
    "pitchfork_light_2": {"thrust": True, "windup": (0.02, (-0.24, 0.10)), "start": (0.05, (-0.24, 0.08)), "contact": (-0.12, (-0.17, 0.06)), "end": (-0.19, (-0.15, 0.05)), "follow": (-0.10, (-0.16, 0.09))},
    "pitchfork_light_3": {"thrust": True, "windup": (0.03, (-0.08, -0.04)), "start": (0.06, (-0.08, -0.03)), "contact": (-0.12, (-0.08, 0.10)), "end": (-0.19, (-0.08, 0.13)), "follow": (-0.10, (-0.08, 0.14))},
    "pitchfork_heavy": {"thrust": True, "windup": (0.22, (-0.10, 0.14)), "start": (0.14, (-0.10, 0.13)), "contact": (-0.06, (-0.09, 0.07)), "end": (-0.22, (-0.09, 0.04)), "follow": (-0.24, (-0.09, 0.07)), "lean": (-0.02, -0.03, -0.10),
                        "drive": (0.14, -0.12, -0.27)},                                   # camera z of the hand: behind the first in the wind-up, past the second at contact, past the third when the window closes
}


ARM_SHARE_MAX = 0.16                                                                      # share of the picture the whole arm may ever cover
LOWEST_CONTACT = 0.74                                                                     # share of the picture's height from the top: the drawn head at contact is no lower
WATCHED = (("sword_light_1", "right"), ("sword_light_1", "left"))                          # sword lights held to the same rules for the picture as all the other blows
ELBOW_DOWN = (("knife_light_1", "right"), ("knife_light_2", "right"), ("knife_light_3", "right"))                       # low cuts where the elbow would come up and lay the arm flat across the corner: elbow under the hand, fist in the picture
TIP_UP_TO = {("knife_light_1", "right"): 0.46, ("knife_light_2", "right"): 0.49}      # the point is at least this high on the picture (share from the top) from the strike to one frame after: a near body ends higher than BODY
SLAMS = ("sword_heavy", "club_light_3", "club_heavy", "handaxe_light_3", "handaxe_heavy")                                    # blows that should come down whatever way the move is turned


# Directed cuts whose way across the screen is fixed, so that two lights in a row come from different sides where an arm can do it (not club lights 2 and 3 turned back): against the hit path or with it, the one family to use (None: any), and the
# degrees the cut is turned off the hit path's line.
SIDE = {("sword_light_1", "right"): (True, None, 0), ("sword_light_1", "left"): (False, None, 0), ("sword_heavy", "left"): (False, None, 0), ("handaxe_light_1", "right"): (True, None, 0), ("handaxe_light_2", "back"): (True, None, 0),
        ("knife_light_3", "left"): (True, None, 0), ("knife_light_3", "back"): (True, None, 0), ("club_light_1", "right"): (False, None, 0),
        ("club_light_1", "left"): (False, None, 0), ("club_light_2", "right"): (True, 1, 0), ("club_light_3", "back"): (False, None, 0), ("club_heavy", "back"): (True, None, 0),
        # turned to the right the hit path of a slam rises: the drawn one comes down all the same
        ("sword_heavy", "right"): (True, None, 0), ("club_light_3", "right"): (True, None, 0), ("club_heavy", "right"): (True, None, 0), ("handaxe_light_3", "right"): (True, None, 0)}


# ---- small maths over whole tracks (arrays of any leading shape) ---------------------------------------------------------------------------------------

def nrm(v: np.ndarray) -> np.ndarray:
    return np.linalg.norm(v, axis=-1)


def uv(v: np.ndarray) -> np.ndarray:
    return v / np.maximum(nrm(v), 1e-9)[..., None]


def dot(a: np.ndarray, b: np.ndarray) -> np.ndarray:
    return (a * b).sum(axis=-1)


def turn_to(a: np.ndarray, b: np.ndarray) -> np.ndarray:
    """The smallest turn that takes the direction a onto b."""
    v, c = np.cross(a, b), float(a @ b)
    K = np.array([[0, -v[2], v[1]], [v[2], 0, -v[0]], [-v[1], v[0], 0]])
    return np.eye(3) + K + K @ K / (1.0 + c)


def quat_mat(q: np.ndarray) -> np.ndarray:
    x, y, z, w = np.moveaxis(uv(q), -1, 0)
    return np.stack([np.stack([1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)], -1), np.stack([2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)], -1),
                     np.stack([2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)], -1)], -2)


def mat_quat(M: np.ndarray) -> np.ndarray:
    from mathutils import Matrix
    q = Matrix(M.tolist()).to_quaternion()
    return np.array([q.x, q.y, q.z, q.w])


def spline(tk: np.ndarray, t: np.ndarray) -> np.ndarray:
    """The clamped cubic spline (still at both ends) as a matrix: values at `t` = matrix x values at `tk`."""
    n = len(tk)
    h = np.diff(tk)
    A, B = np.eye(n), np.zeros((n, n))                                    # slopes m: A m = B y
    for i in range(1, n - 1):
        A[i, i - 1:i + 2] = (1 / h[i - 1], 2 / h[i - 1] + 2 / h[i], 1 / h[i])
        B[i, i - 1] += -3 / h[i - 1] ** 2
        B[i, i] += 3 / h[i - 1] ** 2 - 3 / h[i] ** 2
        B[i, i + 1] += 3 / h[i] ** 2
    m = np.linalg.solve(A, B)
    k = np.clip(np.searchsorted(tk, t, side="right") - 1, 0, n - 2)
    s = (t - tk[k]) / h[k]
    eye = np.eye(n)
    return ((2 * s ** 3 - 3 * s ** 2 + 1)[:, None] * eye[k] + ((s ** 3 - 2 * s ** 2 + s) * h[k])[:, None] * m[k] + (-2 * s ** 3 + 3 * s ** 2)[:, None] * eye[k + 1]
            + ((s ** 3 - s ** 2) * h[k])[:, None] * m[k + 1])


def screen(p: np.ndarray, back: float = C.CAM_BACK_M, tan: float = C.CAM_TAN) -> np.ndarray:
    d = np.maximum(back - p[..., 2], 0.02)
    return np.stack([0.5 + 0.5 * p[..., 0] / (d * tan * C.ASPECT), 0.5 - 0.5 * p[..., 1] / (d * tan)], -1)


def world_screen(p: np.ndarray) -> np.ndarray:
    """Where the hit path is seen: the world camera at the eye."""
    return screen(p, 0.0, math.tan(math.radians(C.WORLD_FOV_DEG / 2)))


# ---- the arm that holds the weapon -----------------------------------------------------------------------------------------------------------------------

class Rig:
    """The right arm and the carried grip, reduced to what a track needs; everything in camera space, metres."""

    def __init__(self, hand: P.Hand, grip: C.Grip, tip: float):
        a = C.Arm(hand)
        self.hand, self.grip, self.arm, self.tip = hand, grip, a, tip
        self.along, self.girth = np.linspace(-0.05, 1.0, 12) * tip, np.zeros(12)          # points along the weapon and how thick it is there (thick() fills it)
        self.bit, self.two = None, None                                                  # the side of the axe's edge; the other arm of a two-handed weapon (seen in a mirror)
        self.S0 = a.to_cam(a.o["upperarm"], C.SHOULDER_MID)
        self.lu, self.ll = a.lu * C.SCALE, a.ll * C.SCALE
        self.wrist = grip.B.T @ (a.o["hand"] - grip.org) * C.SCALE                       # the wrist in the weapon's frame
        hx = unit(np.mean([hand.rest[f"{x}_01_r"][1] for x in P.FINGERS], axis=0) - a.o["hand"])
        g0 = unit(hand.g - hx * (hand.g @ hx))
        p0 = np.cross(hx, g0)
        p0 = p0 if p0 @ hand.n > 0 else -p0
        self.hx, self.hg, self.hp = (grip.B.T @ v for v in (hx, g0, p0))                  # finger axis, thumb side, palm in the weapon's frame
        self.fist = self.wrist + 0.09 * C.SCALE * self.hx
        down = np.array([0.0, 0.0, -1.0])
        self.fu = C.frame_of(unit(a.o["lowerarm"] - a.o["upperarm"]), down)
        self.fl = C.frame_of(unit(a.o["hand"] - a.o["lowerarm"]), down)
        # the cut-off end of the sleeve: the skin of the upper arm nearest the shoulder
        v = hand.V0[(hand.W["upperarm_r"] > 0.5) & C.right_mask(hand)]
        t = (v - a.o["upperarm"]) @ unit(a.o["lowerarm"] - a.o["upperarm"])
        ring = v[t < t.min() + 0.035]
        self.ring = (ring[:: max(len(ring) // 24, 1)] - a.o["upperarm"]) @ self.fu * C.SCALE
        print("sleeve end", len(ring), "vertices, from", round(float(t.min()) * C.SCALE, 3), "m past the shoulder joint, radius", round(float(np.linalg.norm(self.ring[:, 1:], axis=1).max()), 3))

    def thick(self, V: np.ndarray) -> None:
        self.girth = np.array([np.hypot(*V[np.abs(V[:, 1] - y) < 0.55 * (self.along[1] - self.along[0])][:, [0, 2]].T).max(initial=0.0) for y in self.along])

    def fist_of(self, o: np.ndarray, B: np.ndarray) -> np.ndarray:
        return o + B @ self.fist

    def solve(self, o: np.ndarray, B: np.ndarray, pole: np.ndarray, sh: np.ndarray) -> dict:
        """Two-bone IK as the game's (TwoBoneIk, FpArms.aim_frame) and the anatomy of the wrist, for whole tracks."""
        def at(v):
            return B @ v

        S = self.S0 + sh
        W = o + at(self.wrist)
        v = W - S
        dist = nrm(v)
        use = np.minimum(dist, (self.lu + self.ll) * C.REACH_MARGIN)
        u = uv(v)
        W = S + u * use[..., None]
        along = (self.lu ** 2 - self.ll ** 2 + use ** 2) / (2 * np.maximum(use, 1e-6))
        rad = np.sqrt(np.maximum(self.lu ** 2 - along ** 2, 1e-10))
        side = uv(pole - u * dot(pole, u)[..., None])
        E = S + u * along[..., None] + side * rad[..., None]
        U, F = uv(E - S), uv(W - E)
        hinge = uv(np.cross(F, U))
        a, r, p = at(self.hx), at(self.hg), at(self.hp)
        c = np.cross(a, F)                                                               # the smallest turn that takes the hand onto the forearm
        ca = dot(a, F)
        k = 1.0 / np.maximum(1.0 + ca, 1e-3)

        def un(x):
            return x * ca[..., None] + np.cross(c, x) + c * (dot(c, x) * k)[..., None]

        r1, p1 = un(r), un(p)
        upf = np.array([0.0, 1.0, 0.0]) - F * F[..., 1:2]
        res = {"S": S, "E": E, "W": W, "U": U, "F": F, "hinge": hinge, "dist": dist, "lift": nrm(upf)}
        res["flex"] = np.degrees(np.arctan2(dot(a, p1), ca))
        res["dev"] = np.degrees(np.arctan2(dot(a, r1), ca))
        res["twist"] = np.degrees(np.arctan2(dot(np.cross(upf, r1), F), dot(upf, r1)))
        # the roll of the hand against the forearm's hinge: the skin takes it between elbow and wrist
        Dl = np.stack([F, np.cross(hinge, F), hinge], -1) @ self.fl.T
        M = (B @ self.grip.B.T) @ np.swapaxes(Dl, -1, -2)
        anti = np.stack([M[..., 2, 1] - M[..., 1, 2], M[..., 0, 2] - M[..., 2, 0], M[..., 1, 0] - M[..., 0, 1]], -1)
        roll = np.degrees(2 * np.arctan2(dot(anti, F), 1 + np.trace(M, axis1=-2, axis2=-1)))
        res["roll"] = (roll + 180.0) % 360.0 - 180.0
        Fu = np.stack([U, np.cross(hinge, U), hinge], -1)
        res["upper"] = Fu
        res["ring"] = S[..., None, :] + np.einsum("...ij,nj->...ni", Fu, self.ring)
        res["tip"] = o + B[..., 1] * self.tip
        return res

    def bones(self, o: np.ndarray, B: np.ndarray, pole: np.ndarray, sh: np.ndarray) -> dict:
        """One frame as fp_arms_carried has it (rotation deltas in skeleton axes, model metres), to skin and draw it."""
        r = self.solve(o, B, pole, sh)
        K, a = C.SKEL_TO_CAM, self.arm
        U, F, h = (K.T @ r[k] for k in ("U", "F", "hinge"))
        Du = np.stack([U, np.cross(h, U), h], 1) @ self.fu.T
        Dl = np.stack([F, np.cross(h, F), h], 1) @ self.fl.T
        Dl = rot(F, math.radians(float(r["roll"])) * C.FOREARM_ROLL_SHARE) @ Dl
        return {"D": {"upperarm": Du, "lowerarm": Dl, "hand": K.T @ B @ self.grip.B.T}, "o": {b: a.to_skel(r[k], C.SHOULDER_MID) for b, k in (("upperarm", "S"), ("lowerarm", "E"), ("hand", "W"))},
                "mid": C.SHOULDER_MID, "track": r}


def free_gap(p: np.ndarray, rad: np.ndarray, t: np.ndarray) -> np.ndarray:
    """Metres between points p (..., t, n, 3) with radius rad (n) and the free left arm at the moments t: (..., t, n), the nearest bone."""
    k = np.clip(t / FREE_DROP_S, 0.0, 1.0)[:, None, None]
    J, best = (1.0 - k) * np.array(FREE_REST) + k * np.array(FREE_DOWN), None
    for a, b, r in FREE_BONES:
        A, d = J[:, a, None], (J[:, b] - J[:, a])[:, None]
        s = np.clip(((p - A) * d).sum(-1) / (d * d).sum(-1), 0.0, 1.0)
        gap = np.sqrt(((p - A - s[..., None] * d) ** 2).sum(-1) + 1e-12) - r - rad
        best = gap if best is None else np.minimum(best, gap)
    return best


def off_body(tip: np.ndarray, o: np.ndarray, weapon: str, inside: float = 0.0) -> np.ndarray:
    """How far the striking part of the weapon (grip frame origin o, tip) is from the trunk on the screen, in picture heights; 0: over it, by the
    share `inside` of the picture."""
    lo, hi = np.array(BODY[0]) + inside, np.array(BODY[1]) - inside
    a, b = STRIKES[weapon]
    s = screen(o[..., None, :] + (tip - o)[..., None, :] * np.linspace(a, b, 9)[:, None])
    d = np.maximum(np.maximum(lo - s, s - hi), 0.0) * [C.ASPECT, 1.0]
    return np.sqrt((d ** 2).sum(-1) + 1e-12).min(-1)


def game_clock(w: float, a: float, total: float) -> np.ndarray:
    """The moments the game draws a move at (PlayerCombat): 60 a second, but it stops at the end of the wind-up and of the window. The sums are the game's own: where they fall a
    hair short of an end, that pose is drawn twice."""
    clock = [0.0, 0.0]
    for end in (w, w + a, total):
        while clock[-1] < end:
            clock.append(min(clock[-1] + 1.0 / 60.0, end))
    return np.array([*clock, total])


# ---- one move ----------------------------------------------------------------------------------------------------------------------------------------------

class Move:
    def __init__(self, name: str, direction: str, spec: dict, carried: dict, rig: Rig, flat: np.ndarray, against: bool = False, stored: dict | None = None, at: tuple | None = None):
        self.name, self.direction, self.spec, self.rig, self.flat, self.against = name, direction, spec, rig, flat, against
        self.weapon, self.strict = name.split("_")[0], False
        self.firm = 0.3                                                                   # weight of the wrist limits
        w, a, r = HIT[name]["time"]
        self.total = w + a + r
        self.window = (w, w + a)
        self.tk = np.array([0.0, 0.62 * w, w, w + 0.5 * a, w + a, w + a + (0.28 if r < 0.3 else 0.2) * r, self.total])
        self.struck, self.more = STRUCK_S.get(name, {}).get(direction), STRUCK_MORE.get((name, direction), 0)
        if at is not None:                                                                # other moments for the wind-up (share of the wind-up), the follow-through (share of the recovery) and the contact (share of the window)
            self.tk[1], self.tk[5] = at[0] * w, w + a + at[1] * r
            self.tk[3] = w + (at[2] if len(at) > 2 else 0.5) * a
        if self.struck is not None:
            self.Mb = spline(self.tk, self.struck + np.array([-0.3, 0.0, 1.0] if self.more < 2 else [0.0, 1.0, 2.0]) / 60.0)
        self.t = np.linspace(0.0, self.total, int(round(self.total / STEP_S)) + 1)
        self.M = spline(self.tk, self.t)
        self.M60 = spline(self.tk, np.arange(0.0, self.total + 1e-9, 1.0 / 60.0))
        fine = np.linspace(0.0, self.total, max(int(math.ceil(self.total * 240.0)), 32) + 1)
        self.Mf, self.dt_f = spline(self.tk, fine), fine[1]
        mid = 0.5 * (fine[1:] + fine[:-1])
        self.blow = (mid >= w - 0.5 * PEAK_SLACK_S) & (mid <= w + a + 0.5 * PEAK_SLACK_S)
        self.i_win = (int(round(w / fine[1])), int(round((w + a) / fine[1])))
        half = np.arange(-1.5, self.total * 60.0 + 2.0) / 60.0
        self.Mj = [spline(self.tk, np.clip(x, 0.0, self.total)) for x in (game_clock(w, a, self.total), half, half + 0.25 / 60.0, half + 0.5 / 60.0)]
        self.in_window = (self.t >= w - 1e-6) & (self.t <= w + a + 1e-6)
        # the solver looks at every step of the window, and in a long move at every third one of the rest
        n = np.arange(len(self.t))
        near = np.convolve(self.in_window, np.ones(5), "same") > 0
        self.ts = self.t[near | (n % (3 if len(n) > 90 else 1) == 0)]
        self.Ms, self.win_s = spline(self.tk, self.ts), (self.ts >= w - 1e-6) & (self.ts <= w + a + 1e-6)
        self.Mc = spline(self.tk, np.array([self.tk[3] - 0.002, self.tk[3], self.tk[3] + 0.002]))
        turn, piv = rot(np.array([0.0, 0.0, 1.0]), math.radians(DIRS[direction])), np.array(PIVOT[self.weapon])
        self.hit_tip = (np.array(HIT[name]["tip"]) - piv) @ turn.T + piv
        s = world_screen(self.hit_tip)
        self.mark = s[3]                                                                  # where the hit path is on the screen at contact ...
        self.shown = not name.startswith("sword_light") or (name, direction) in WATCHED   # (the sword's lights pass quickly; the rest is watched)
        self.target = np.array([s[3][0], min(s[3][1], LOWEST_CONTACT)]) if self.shown else s[3]     # ... and where the drawn one passes: never under the picture's edge
        if self.struck is not None and (spec.get("thrust") or abs(self.tk[3] - w - 0.5 * a) > 1e-6):      # struck at another moment than the middle of the window, or where he is not: over him then
            self.target = np.clip(self.target, np.array(BODY[0]) + [0.01, 0.06], np.array(BODY[1]) - [0.01, 0.02])
            self.target[1] = min(self.target[1], TIP_UP_TO.get((name, direction), 1.0))
        self.hit_dir = self.screen_dir(s[4] - s[2])
        self.dir = uv(np.array(spec["dir"], float)) if "dir" in spec else self.hit_dir * (-1.0 if against else 1.0)
        # how fast it crosses the screen there (heights per second): as the hit path does, as far as an arm can
        self.speed = float(min(np.hypot((s[4, 0] - s[2, 0]) * C.ASPECT, s[4, 1] - s[2, 1]) / (a / 3.0), 7.5 if a < 0.15 else 5.5))
        self.carried = carried
        cw = carried["weapon_camera"]
        self.far = float(np.linalg.norm(np.array(cw["origin"]) + np.array(cw["basis"])[1] * rig.tip - [0.0, 0.0, C.CAM_BACK_M]))        # the carried tip from the camera
        if stored is None:
            self.hints()
        else:
            self.start_from(stored)

    def start_from(self, e: dict) -> None:
        """The keys of a stored entry as the first guess, and as what the new ones stay near to."""
        rows, two = [], self.rig.two is not None
        for k in e["keys"]:
            g = k["grip"]
            B = rot(np.array([0.0, 1.0, 0.0]), math.radians(g[4])) @ rot(np.array([1.0, 0.0, 0.0]), math.radians(g[3])) @ rot(np.array([0.0, 0.0, 1.0]), math.radians(g[5]))
            q = mat_quat(B)
            rows.append([*g[:3], *(q if not rows or q @ np.array(rows[-1][3:7]) >= 0 else -q), *k["pole_camera"], *k["shoulder_offset"], *(k["pole_camera_off"] if two else ())])
        self.x0 = np.array(rows)
        B = quat_mat(self.x0[:, 3:7])
        self.fists, self.blades, self.lean = list(self.x0[:, :3] + B @ self.rig.fist), list(B[..., 1]), list(self.x0[:, 10:13])

    @staticmethod
    def screen_dir(d: np.ndarray) -> np.ndarray:
        """A step on the screen (shares of width and height, y down) as a direction with x right, y up in equal units."""
        return uv(np.array([d[0] * C.ASPECT, -d[1]]))

    def hints(self) -> None:
        cp, cB = np.array(self.carried["weapon_camera"]["origin"]), np.array(self.carried["weapon_camera"]["basis"]).T
        if self.rig.two is not None:                                                      # the fork's keys: how far back, and the line of the shaft past the mark
            d = 2.1 * C.CAM_TAN
            self.aim = np.array([(self.target[0] - 0.44) * 2 * d * C.ASPECT, (0.55 - self.target[1]) * 2 * d]) / 2.1 * 0.8
            self.fists, self.blades = [None] * 7, [None] * 7
            lean = np.array(self.spec.get("lean", (0.0, 0.0, 0.0)))
            self.lean = [0 * lean, -0.5 * lean * [1, 0, 1], 0 * lean, lean, lean, 0.6 * lean, 0 * lean]
            return self.hints_two(cp, cB)
        self.fists = [None, *(np.array(self.spec[k][0]) for k in KEYS[1:6]), None]
        self.blades = [cB[:, 1], *(unit(np.array(self.spec[k][1], float)) for k in KEYS[1:6]), cB[:, 1]]
        z = {"sword": -1.15, "club": -0.95, "handaxe": -0.88, "knife": -0.80, "pitchfork": -1.85}[self.weapon]                                    # at contact the blade points at the place on the screen
        d = C.CAM_BACK_M - z
        self.blades[3] = unit(np.array([(self.target[0] - 0.5) * 2 * d * C.CAM_TAN * C.ASPECT, (0.5 - self.target[1]) * 2 * d * C.CAM_TAN, z]) - self.fists[3])
        lean = np.array(self.spec.get("lean", (0.0, 0.0, 0.0)))
        self.lean = [0 * lean, -0.5 * lean * [1, 0, 1], 0 * lean, lean, lean, 0.6 * lean, 0 * lean]
        # the hand's turn about the haft and the elbow, chosen over the whole move at once
        turns, poles = np.radians(np.arange(0, 360, 12)), np.radians(np.arange(0, 360, 15))
        cand = []
        for k in range(7):
            if k in (0, 6):
                cand.append((np.zeros(1), cB[None], np.array(self.carried["pole_camera"])[None], cp[None]))
                continue
            y = self.blades[k]
            x = unit(np.cross(y, [0.31, 0.2, 0.93]))
            B0 = np.stack([x, y, np.cross(x, y)], 1)
            Bs = np.stack([rot(y, t) @ B0 for t in turns])
            o = self.fists[k] - Bs @ self.rig.fist
            u = uv(o + Bs @ self.rig.wrist - self.rig.S0 - self.lean[k])
            e1 = uv(np.cross(u, [0.0, 1.0, 0.0]))
            e2 = np.cross(u, e1)
            pl = np.cos(poles)[:, None, None] * e1 + np.sin(poles)[:, None, None] * e2                 # (pole, turn, 3)
            BB, oo = np.broadcast_to(Bs, (len(poles), *Bs.shape)), np.broadcast_to(o, (len(poles), *o.shape))
            r = self.rig.solve(oo, BB, pl, self.lean[k])
            c = (self.wrist_over(r, 12.0) ** 2).sum(-1) / 60.0 + (self.view_over(r) ** 2).sum(-1) * 200.0 + (self.elbow_over(r) ** 2).sum(-1) * 150.0
            c = c + 0.35 * (r["roll"] / 90.0) ** 2 + 0.2 * (nrm(np.stack([r["flex"], r["dev"]], -1)) / 25.0) ** 2 + 0.5 * np.maximum(pl[..., 1], 0)
            if EDGE[self.weapon] and not self.spec.get("thrust") and k in (2, 3, 4):
                step = unit(self.blades[min(k + 1, 4)] - self.blades[max(k - 1, 2)])
                c = c + 3.0 * dot(BB @ self.flat, np.broadcast_to(step, pl.shape)) ** 2
                if self.rig.bit is not None:
                    c = c + 4.0 * np.maximum(0.3 - dot(BB @ self.rig.bit, np.broadcast_to(step, pl.shape)), 0)
            i = np.argsort(c.ravel(), kind="stable")[:220]
            cand.append((c.ravel()[i], BB.reshape(-1, 3, 3)[i], pl.reshape(-1, 3)[i], oo.reshape(-1, 3)[i]))
        best, back = cand[0][0], []
        for k in range(1, 7):
            ca, cb = cand[k - 1], cand[k]
            ang = np.degrees(np.arccos(np.clip((np.einsum("aij,bij->ab", ca[1], cb[1]) - 1) / 2, -1, 1)))
            pa = np.degrees(np.arccos(np.clip(ca[2] @ cb[2].T, -1, 1)))
            tot = best[:, None] + (ang / 75.0) ** 2 + 0.5 * (pa / 60.0) ** 2 + cb[0][None]
            back.append(tot.argmin(0))
            best = tot.min(0)
        i, pick = 0, [0]
        for b in back[::-1]:
            i = int(b[i])
            pick.append(i)
        pick = pick[::-1]
        q = [mat_quat(cand[k][1][pick[k]]) for k in range(7)]
        for k in range(1, 7):
            q[k] = q[k] if q[k] @ q[k - 1] >= 0 else -q[k]
        self.x0 = np.array([[*cand[k][3][pick[k]], *q[k], *cand[k][2][pick[k]], *self.lean[k]] for k in range(7)])

    def hints_two(self, cp: np.ndarray, cB: np.ndarray) -> None:
        """With both hands on the shaft the weapon does not turn about it: the shaft swings from its carried line to each key's, and slides along itself."""
        z, q0, rows = -1.85, mat_quat(cB), []
        for k in range(7):
            o, B = cp, cB
            if k not in (0, 6):
                back, (yaw, up) = self.spec[KEYS[k]]
                y = unit(np.array([yaw + self.aim[0], up + self.aim[1], -1.0]))
                B = turn_to(cB[:, 1], y) @ cB
                o = np.array([0.24, -0.29, -0.10 + back])
            self.fists[k], self.blades[k] = o + B @ self.rig.fist, B[:, 1]
            q = mat_quat(B)
            rows.append([*o, *(q if q @ q0 >= 0 else -q), *self.carried["pole_camera"], *self.lean[k], *self.rig.two.pole])
        self.x0 = np.array(rows)

    # ---- what is asked of it

    @staticmethod
    def wrist_over(r: dict, margin: float) -> np.ndarray:
        """Degrees over the limits less `margin`."""
        L = C.LIMITS

        def h(v):
            return np.maximum(v, 0.0)

        return np.stack([h(r["flex"] - L["flexion"] + margin), h(-r["flex"] - L["extension"] + margin), h(r["dev"] - L["radial"] + 0.4 * margin), h(-r["dev"] - L["ulnar"] + 0.7 * margin),
                         h(np.abs(r["twist"]) - L["twist"] + margin) * np.clip(r["lift"] * 2.5, 0, 1), h(np.abs(r["roll"]) - 118.0)], -1)

    @staticmethod
    def view_over(r: dict) -> np.ndarray:
        """How far (share of the picture) the sleeve's open end is in view at all, and the elbow or the arm is in the middle of it."""
        s = screen(r["ring"])
        d = np.minimum(np.minimum(s[..., 0], 1 - s[..., 0]), np.minimum(s[..., 1], 1 - s[..., 1]))
        out = [np.where(C.CAM_BACK_M - r["ring"][..., 2] > 0.02, np.maximum(d + 0.02, 0.0), 0.0).max(-1)]
        S, E, W = r["S"], r["E"], r["W"]
        for p, k, x, y in ((0.5 * (S + E), 1.0, 0.94, 0.94), (E, 1.0, 0.86, 0.92), (0.6 * E + 0.4 * W, 0.8, 0.78, 0.74), (0.25 * E + 0.75 * W, 0.5, 0.72, 0.62)):
            s = screen(p + np.array([-0.02, 0.05, 0.0]))                                   # the sleeve's upper edge
            ok = C.CAM_BACK_M - p[..., 2] > 0.03
            out.append(np.where(ok, k * np.minimum(np.maximum(x - s[..., 0], 0), np.maximum(y - s[..., 1], 0)), 0.0))
        return np.stack(out, -1)

    @staticmethod
    def sleeve_alone(r: dict, fist: np.ndarray) -> np.ndarray:
        """How far the arm's upper edge is over the lower edge of the picture while the hand is under it."""
        up = np.array([0.0, 0.075, 0.0])
        gone = np.clip((screen(fist + 0.6 * up)[..., 1] - 0.93) / 0.05, 0.0, 1.0)
        S, E, W = r["S"], r["E"], r["W"]
        out = []
        for p in (0.5 * (S + E), 0.25 * S + 0.75 * E, E, 0.7 * E + 0.3 * W, 0.35 * E + 0.65 * W):
            s = screen(p + up)
            out.append(np.where((C.CAM_BACK_M - p[..., 2] > 0.03) & (s[..., 0] < 1.02), gone * np.minimum(np.maximum(1.01 - s[..., 1], 0), 0.5), 0.0))
        return np.stack(out, -1)

    @staticmethod
    def elbow_over(r: dict) -> np.ndarray:
        """Metres the elbow is lifted over the line shoulder to wrist (a raised elbow in front of the eyes), and metres it has crossed the body."""
        S, E, W = r["S"], r["E"], r["W"]
        return np.stack([np.maximum(E[..., 1] - 0.5 * (S[..., 1] + W[..., 1]) - 0.02, 0.0), np.maximum(0.14 - E[..., 0], 0.0)], -1)

    @staticmethod
    def bow(p: np.ndarray) -> np.ndarray:
        """How far a path bows off its chord, as a share of the chord."""
        d = p[..., -1:, :] - p[..., :1, :]
        n = np.maximum(nrm(d), 1e-6)
        off = p - p[..., :1, :]
        return nrm(off - (dot(off, np.broadcast_to(d, off.shape)) / n ** 2)[..., None] * d).max(-1) / np.maximum(n[..., 0], 0.01)

    @staticmethod
    def unpack(X: np.ndarray, M: np.ndarray) -> tuple:
        v = np.einsum("tk,...kc->...tc", M, X)
        return v[..., :3], quat_mat(v[..., 3:7]), uv(v[..., 7:10]), v[..., 10:13]

    def residuals(self, x: np.ndarray) -> np.ndarray:
        X = np.broadcast_to(self.x0, self.x0.shape if x.ndim == 1 else (*x.shape[:-1], *self.x0.shape)).copy()
        X[..., 1:6, :] = x.reshape(*x.shape[:-1], 5, X.shape[-1])
        rig = self.rig

        def flat(a):
            return a.reshape(*x.shape[:-1], -1)

        o, B, pole, sh = self.unpack(X, self.Ms)
        r = rig.solve(o, B, pole, sh)
        two = []
        if rig.two is not None:
            r2 = self.other(X, self.Ms)
            two = [flat(self.wrist_over(r2, 5.0)) * 0.3, flat(self.view_over(r2)) * 14.0, flat(self.elbow_over(r2)) * 9.0, flat(self.sleeve_alone(r2, r2["fist"])) * 12.0,
                   flat(np.maximum(r2["dist"] - 0.965 * (rig.lu + rig.ll), 0)) * 120.0, flat(np.maximum(0.20 - r2["dist"], 0)) * 20.0, flat(np.diff(X[..., 13:16], axis=-2)) * 0.25,
                   flat(nrm(X[..., 13:16]) - 1.0) * 3.0, flat(np.stack([r2["flex"], r2["dev"], r2["roll"] * 0.4], -1)) * 0.006]
            if self.strict:                                                               # the long drive opens the left arm: once the motion stands, its sleeve end is held under the edge
                two += [flat(self.view_over(r2)) * 30.0, flat(self.elbow_over(r2)) * 15.0]
            two.append(flat(B[..., 1, 0]) * 1.2)                                          # the tines side by side, not one over the other
            for k, lim, wt in (("W", 3.4, 0.9), ("E", 3.6, 0.7)):
                a = np.diff(self.other(X, self.M60)[k], 2, axis=-2) * 60.0
                two += [flat(np.maximum(nrm(a) - lim, 0)) * wt, flat(a) * wt * 0.05]
        res = two + [flat(self.wrist_over(r, 5.0)) * self.firm, flat(self.view_over(r)) * 14.0, flat(self.elbow_over(r)) * 9.0]
        L = rig.lu + rig.ll
        res += [flat(np.maximum(r["dist"] - 0.965 * L, 0)) * 120.0, flat(np.maximum(0.20 - r["dist"], 0)) * 20.0, flat(np.maximum(nrm(sh) - SHOULDER_MAX + 0.004, 0)) * 150.0]
        for f in (0.15, 0.4, 0.7, 1.0):                                                   # the weapon keeps clear of the eyes
            p = o + B[..., 1] * rig.tip * f
            q = p.copy()
            q[..., 2] = p[..., 2] - np.clip(p[..., 2], 0.0, C.CAM_BACK_M)
            res.append(flat(np.maximum(0.17 - nrm(q), 0)) * 25.0)
        # contact
        co, cB, _cp, _cs = self.unpack(X, self.Mc)
        tip = co + cB[..., 1] * rig.tip
        s = screen(tip)
        res.append(flat((s[..., 1, :] - self.target) * [C.ASPECT, 1.0]) * 60.0)
        res.append(flat(np.maximum(tip[..., 1, 2:3] + FAR[self.weapon], 0)) * 2.5)
        if self.struck is not None:                                                       # over the man when he is struck
            bo, bB, _bp, _bs = self.unpack(X, self.Mb)
            res.append(flat(off_body(bo + bB[..., 1] * rig.tip, bo, self.weapon, 0.01)) * ([25.0, 60.0, 25.0] if not self.more else [60.0, 60.0, 60.0]))
            if (self.name, self.direction) in TIP_UP_TO:
                res.append(flat(np.maximum(screen(bo + bB[..., 1] * rig.tip)[..., 1] - TIP_UP_TO[self.name, self.direction], 0)) * 40.0)
                res.append(flat(np.maximum(1.05 - screen(r["E"][..., self.win_s, :])[..., 1], 0)) * 12.0)      # and the elbow stays under the picture
        if not self.spec.get("thrust"):
            res.append(flat((s[..., 2, :] - s[..., 0, :]) * [C.ASPECT, -1.0] / 0.004 / self.speed - self.dir) * 3.0)
            # and it goes on through: over the whole window the tip keeps to that line, before and after
            q = (screen(r["tip"][..., self.win_s, :]) - self.target) * [C.ASPECT, -1.0]
            on, off = q @ self.dir, q @ np.array([-self.dir[1], self.dir[0]])
            after = (self.ts[self.win_s] - self.tk[3]) / (self.tk[4] - self.tk[3])                # -1 .. 1 over the window
            res.append(flat(np.maximum(np.abs(off) - 0.4 * np.abs(on) - 0.03, 0)) * 5.0)
            res.append(flat(np.maximum(np.where(after > 0, 0.30 * after - on, on - 0.25 * after), 0)) * 5.0)
        else:                                                                              # a thrust: straight in, deepest at the end of the window
            tz = r["tip"][..., 2]
            i3, i4 = (int(np.argmin(np.abs(self.ts - self.tk[k]))) for k in (3, 4))
            res.append(flat(np.maximum(tz[..., i4:i4 + 1] - tz[..., i3:i3 + 1] + 0.05, 0)) * 25.0)
            res.append(flat((screen(r["tip"][..., self.win_s, :]) - self.target) * [C.ASPECT, 1.0]) * 1.2)
            res.append(flat(np.maximum(0.93 * L - r["dist"][..., i4:i4 + 1], 0)) * 15.0)
            if "drive" in self.spec:
                back, hit, deep = self.spec["drive"]
                res += [flat(np.maximum(back - X[..., 1:2, 2], 0)) * 25.0, flat(np.maximum(X[..., 3:4, 2] - hit, 0)) * 25.0, flat(np.maximum(X[..., 4:5, 2] - deep, 0)) * 25.0]
                res.append(flat((screen(r["tip"][..., self.win_s, :]) - self.target) * [C.ASPECT, 1.0]) * 2.5)
            if self.weapon == "knife":                                                     # short as it is, a stab only reads with the blade level and ahead
                res.append(flat(np.maximum(B[..., self.win_s, 2, 1] + 0.80, 0)) * 3.0)
        # no sleeve without its hand: when the hand has left the picture over the lower edge, elbow and arm are under it too
        if self.shown:
            res.append(flat(self.sleeve_alone(r, rig.fist_of(o, B))) * 12.0)
            if self.weapon != "club" or self.name not in SLAMS:                           # (the great overhead of the club takes the hand out of the picture, arm and all)
                q = screen(rig.fist_of(o, B))                                                 # a raised hand stays under the upper edge, or it leaves the arm alone in the picture
                res.append(flat(np.maximum(0.06 - q[..., 1], 0) * np.clip((1.02 - q[..., 0]) / 0.05, 0, 1)) * 10.0)
            if self.target[1] < self.mark[1] - 0.1:                                       # drawn higher than it hits: it need not dive under the edge and leave the sleeve behind
                res.append(flat(np.maximum(screen(r["tip"][..., self.ts > self.tk[3], :])[..., 1] - 0.95, 0)) * 8.0)
            half = co[..., 1, :] + cB[..., 1, :, 1] * rig.tip * 0.5
            res.append(np.maximum(screen(half)[..., 1:2] - 0.95, 0) * 40.0)               # its upper half is in the picture at contact
            late = self.ts >= self.tk[5]
            q = screen(r["tip"][..., late, :])                                            # and it does not stay away after the blow
            res.append(flat(np.maximum(q[..., 1] - 0.86, 0)) * 6.0)
            res.append(flat(np.maximum(0.06 - q[..., 0], 0) + np.maximum(q[..., 0] - 0.94, 0)) * 6.0)
            q = r["tip"][..., self.ts >= self.tk[4], :] - np.array([0.0, 0.0, C.CAM_BACK_M])
            res.append(flat(np.maximum(0.9 * self.far - nrm(q), 0)) * 10.0)               # nor come back into the eye
        if EDGE[self.weapon] and not self.spec.get("thrust"):                              # the edge leads
            v = np.gradient(r["tip"], axis=-2)[..., self.win_s, :]
            res.append(flat(dot(uv(v), (B @ self.flat)[..., self.win_s, :])) * 0.7)
            if rig.bit is not None:                                                       # and an axe has it on one side only
                res.append(flat(np.maximum(0.7 - dot(uv(v), (B @ rig.bit)[..., self.win_s, :]), 0)) * 0.7)
        # the blow is the fastest part of the move, and a cut is an arc
        cf, qf = np.einsum("tk,...kc->...tc", self.Mf, X)[..., :3], quat_mat(np.einsum("tk,...kc->...tc", self.Mf, X)[..., 3:7])
        tf = cf + qf[..., 1] * rig.tip
        v = nrm(np.diff(tf, axis=-2)) / self.dt_f
        res.append(flat(np.maximum(v[..., ~self.blow] - 0.93 * v[..., self.blow].max(-1)[..., None], 0)) * 0.45)
        if self.name not in STRAIGHT:
            res.append(flat(np.maximum(ARC_BOW_MIN + 0.03 - self.bow(tf[..., self.i_win[0]:self.i_win[1] + 1, :]), 0)[..., None]) * 40.0)
        # no jump from one frame to the next (content/moves/motion_rules.tres: hands 4.7 m/s, tip 11 m/s)
        r6 = rig.solve(*self.unpack(X, self.M60))
        for k, lim, wt in (("tip", 8.0, 0.5), ("W", 3.4, 0.9), ("E", 3.6, 0.7)):
            a = np.diff(r6[k], 2, axis=-2) * 60.0
            res.append(flat(np.maximum(nrm(a) - lim, 0)) * wt)
            res.append(flat(a) * wt * 0.05)
        res.append(flat(np.diff(X[..., 7:10], axis=-2)) * 0.25)
        # nor at any other phase of the frames, nor where the game's clock stops; and the hand does not whirl
        for M in self.Mj:
            oj, Bj, pj, sj = self.unpack(X, M)
            rj = rig.solve(oj, Bj, pj, sj)
            for k, lim, wt in (("tip", 9.5, 0.4), ("W", 4.0, 1.6), ("E", 4.0, 1.6)):
                res.append(flat(np.maximum(nrm(np.diff(rj[k], 2, axis=-2)) * 60.0 - lim, 0)) * wt)
            for D in (Bj, rj["upper"]):
                turn = np.sqrt((np.diff(D, 2, axis=-3) ** 2).sum((-1, -2)) / 2.0 + 1e-12) * 60.0
                res.append(flat(np.maximum(turn - 0.8 * math.radians(JUMP_TURN_DPS), 0)) * 0.2)
        if (self.name, self.direction) in ELBOW_DOWN:
            res.append(flat(np.maximum(r["E"][..., 1] - r["W"][..., 1] + 0.06, 0)) * 20.0)
            res.append(flat(np.maximum(screen(rig.fist_of(o, B))[..., self.win_s, 1] - 0.90, 0)) * 25.0)
        if rig.two is None:                                                               # and the weapon keeps off the free left arm
            p = o[..., None, :] + B[..., None, :, 1] * rig.along[:, None]
            res.append(flat(np.maximum(0.015 - free_gap(p, rig.girth, self.ts), 0)) * 60.0)
        # near what was asked for
        kB = quat_mat(X[..., 1:6, 3:7])
        wt = np.array([0.8, 1.0, 0.6, 0.7, 0.5])[:, None]
        res.append(flat((X[..., 1:6, :3] + kB @ rig.fist - np.array(self.fists[1:6])) * wt) * 5.0)
        res.append(flat((kB[..., 1] - np.array(self.blades[1:6])) * wt * [[1.0], [1.0], [0.3], [2.0], [2.0]]) * 1.3)
        res.append(flat(X[..., 1:6, 10:13] - np.array(self.lean[1:6])) * 6.0)
        res.append(flat(nrm(X[..., 3:7]) - 1.0) * 5.0)
        res.append(flat(nrm(X[..., 7:10]) - 1.0) * 3.0)
        res.append(flat(np.stack([r["flex"], r["dev"], r["roll"] * 0.4], -1)) * 0.006)
        return np.concatenate(res, -1)

    def settle(self, rounds: int = 120, more: bool = False) -> float:
        x = (self.X if more else self.x0)[1:6].ravel().copy()
        mu, f = 1e-2, self.residuals(x)
        cost = f @ f
        for _ in range(rounds):
            h = 1e-5
            J = (self.residuals(x[None] + h * np.eye(len(x))) - f).T / h
            A, g = J.T @ J, J.T @ f
            for _try in range(8):
                step = np.linalg.solve(A + mu * (np.diag(np.diag(A)) + 1e-6 * np.eye(len(x))), -g)
                f2 = self.residuals(x + step)
                if f2 @ f2 < cost:
                    break
                mu *= 4.0
            else:
                break
            gain, x, f, cost, mu = cost - f2 @ f2, x + step, f2, f2 @ f2, mu * 0.35
            if gain < (3e-5 if self.shown else 1e-5) * cost:
                break
        self.X = self.x0.copy()
        self.X[1:6] = x.reshape(5, -1)
        self.cost = float(cost)
        self.o, self.B, self.pole, self.sh = self.unpack(self.X, self.M)
        self.r = self.rig.solve(self.o, self.B, self.pole, self.sh)
        return self.cost

    # ---- what came out

    def other(self, X: np.ndarray, M: np.ndarray) -> dict:
        """The other arm on the same weapon, in the mirror (its numbers read like a right arm's)."""
        o, B, _p, _s = self.unpack(X, M)
        m = C.MIRROR
        o, B, pole = o * m, B * m[:, None] * m, uv(np.einsum("tk,...kc->...tc", M, X[..., 13:16])) * m
        r = self.rig.two.solve(o, B, pole, np.zeros(3))
        r["fist"] = self.rig.two.fist_of(o, B)
        return r

    def seen(self) -> np.ndarray:
        """Per step: some of the weapon's outer two thirds is in the picture."""
        s = np.stack([screen(self.o + self.B[..., 1] * self.rig.tip * f) for f in (0.35, 0.5, 0.65, 0.8, 0.95)], 1)
        return ((s > 0.015) & (s < 0.985)).all(-1).any(-1)

    def measure(self) -> dict:
        r, L = self.r, self.rig.lu + self.rig.ll
        co, cB, _p, _s = self.unpack(self.X, self.Mc)
        tip = co + cB[..., 1] * self.rig.tip
        s = screen(tip)
        v = self.screen_dir(s[2] - s[0])
        r6 = self.rig.solve(*self.unpack(self.X, self.M60))
        view = self.view_over(r)
        tw = np.abs(r["twist"]) * (r["lift"] > 0.25)
        rnd = lambda x, n=1: round(float(x), n)  # noqa: E731
        more = {}
        if self.rig.two is not None:
            q, v2 = self.other(self.X, self.M), self.view_over(self.other(self.X, self.M))
            q6 = self.other(self.X, self.M60)
            more["other_hand"] = {"flexion": [rnd(q["flex"].min()), rnd(q["flex"].max())], "deviation": [rnd(q["dev"].min()), rnd(q["dev"].max())], "twist": rnd((np.abs(q["twist"]) * (q["lift"] > 0.25)).max()),
                                  "skin_roll": rnd(np.abs(q["roll"]).max()), "reach_share": rnd(q["dist"].max() / L, 3), "sleeve_end_in_view": rnd(max(v2[:, 0].max() - 0.02, 0), 3),
                                  "arm_in_the_middle": rnd(v2[:, 1:].max(), 3), "jump_mps": rnd(nrm(np.diff(q6["W"], 2, axis=0)).max() * 60.0)}
        return {"flexion": [rnd(r["flex"].min()), rnd(r["flex"].max())], "deviation": [rnd(r["dev"].min()), rnd(r["dev"].max())], "twist": rnd(tw.max()), "skin_roll": rnd(np.abs(r["roll"]).max()),
                "reach_share": rnd(r["dist"].max() / L, 3), "shoulder_m": rnd(nrm(self.sh).max(), 3),
                "contact_off_height_share": rnd(np.hypot((s[1, 0] - self.mark[0]) * C.ASPECT, s[1, 1] - self.mark[1]), 3), "shown": self.shown, "slam": self.name in SLAMS or self.name.endswith("heavy"), "contact_moved": rnd(np.hypot(*((self.mark - self.target) * [C.ASPECT, 1.0])), 3),
                "contact_half_y": rnd(screen(co[1] + cB[1, :, 1] * self.rig.tip * 0.5)[1], 3), "hidden_share_of_recovery": rnd(1 - self.seen()[self.t >= self.tk[4]].mean(), 3),
                "nearest_tip_after": rnd(nrm(r["tip"][self.t >= self.tk[4]] - [0.0, 0.0, C.CAM_BACK_M]).min() / self.far, 2), "contact_tip_z": rnd(tip[1, 2], 3),
                "contact_dir_off_deg": rnd(math.degrees(math.acos(max(-1, min(1, v @ self.hit_dir * (-1 if self.against else 1)))))),
                "contact_speed_share": rnd(np.hypot((s[2, 0] - s[0, 0]) * C.ASPECT, s[2, 1] - s[0, 1]) / 0.004 / self.speed, 2), "elbow_lifted_m": rnd(self.elbow_over(r)[:, 0].max() + 0.02, 3),
                "sleeve_end_in_view": rnd(max(view[:, 0].max() - 0.02, 0), 3), "arm_in_the_middle": rnd(view[:, 1:].max(), 3),
                "jump_mps": {n: rnd(nrm(np.diff(r6[k], 2, axis=0)).max() * 60.0) for n, k in (("tip", "tip"), ("hand", "W"), ("elbow", "E"))}, **more}


def turned_spec(name: str, direction: str, dir_: np.ndarray, target: np.ndarray) -> dict:
    """The keys of a directed variant: the same blow for the place and the direction the turned hit path has. A cut starts 75 degrees before its contact and ends 55 after it; the
    fist goes with it as far as the shoulder lets it."""
    base = MOVES[name]
    if base.get("thrust"):
        return dict(base)
    off = np.array([(target[0] - 0.5) * 2 * C.ASPECT, (0.5 - target[1]) * 2, 0.0])                      # where the contact is, in half heights from the middle
    d3 = np.array([dir_[0], dir_[1], 0.0])
    fist = np.array([0.15 + 0.10 * off[0], -0.20 + 0.16 * off[1], -0.49])
    ahead = unit(np.array([0.62 * off[0], 0.62 * off[1], -1.0]) * 1.2 - fist)
    d3 = unit(d3 - ahead * (d3 @ ahead))
    heavy = name.endswith("heavy")

    def at(deg: float, go: float, back: float) -> tuple:
        f = fist + np.array([dir_[0], dir_[1], 0.0]) * go + np.array([0.3 * back, 0.0, back])
        f = np.clip(f, (-0.06, -0.38, -0.52), (0.44, 0.24, 0.02))
        b = ahead * math.cos(math.radians(deg)) + d3 * math.sin(math.radians(deg))
        return tuple(f), tuple(b)

    k = 1.15 if heavy else 1.0
    spec = {"windup": at(-95 * k, -0.27 * k, 0.24 * k), "start": at(-78 * k, -0.24 * k, 0.17 * k), "contact": at(0, 0, 0), "end": at(52, 0.17, 0.07), "follow": at(66, 0.20, 0.13), "dir": tuple(dir_)}
    if name in SLAMS and dir_[1] < -0.3:                                                                # a slam comes to rest low, but in the picture
        spec["follow"] = ((0.10, -0.34, -0.42), tuple(unit(np.array([-0.30, 0.10, -0.95]))))
    return spec | ({"lean": base["lean"]} if "lean" in base else {})


def families(name: str, spec: dict) -> list[dict]:
    """A directed cut starts as the forward blow of its kind does: over the shoulder when it goes down, across the body when it goes right, from the right side when it goes left. Tried: the
    plain keys, the plain keys with that wind-up, and that blow's keys with only the contact moved."""
    weapon, heavy = name.split("_")[0], name.endswith("heavy")
    dx, dy = spec["dir"]
    # the forward blows that come down (heavy, light), go right, go left
    like = {"sword": ("heavy", "heavy", "light_1", "light_2"), "club": ("heavy", "light_3", "light_2", "light_1"), "handaxe": ("heavy", "light_3", "light_1", "light_2"),
            "knife": ("light_2", "light_2", "light_3", "light_2")}[weapon]
    like = weapon + "_" + like[(0 if heavy else 1) if dy < -0.5 else 2 if dx > 0 else 3]
    b = MOVES[like]
    return [spec, {**spec, "windup": b["windup"], "start": b["start"]}, {**spec, "windup": b["windup"], "start": b["start"], "end": b["end"], "follow": b["follow"]}]


def author(name: str, direction: str, carried: dict, rig: Rig, flat: np.ndarray, w: C.Weapon, fingers: dict) -> tuple[Move, dict]:
    """The move solved and tested. A directed cut goes with the hit path unless SIDE says otherwise, and is tried from every family. Only if nothing
    passes may the cut cross the screen up to 35 degrees off the hit path's line."""
    rounds: list[list] = [[]]
    if direction == "forward" or MOVES[name].get("thrust"):
        rounds[0].append((MOVES[name], MOVES[name].get("against", False), 0.0))
    else:
        piv = np.array(PIVOT[name.split("_")[0]])
        s = world_screen((np.array(HIT[name]["tip"]) - piv) @ rot(np.array([0.0, 0.0, 1.0]), math.radians(DIRS[direction])).T + piv)
        d = Move.screen_dir(s[4] - s[2])
        rounds.append([])
        for off in (0, -35, 35):
            c, n = math.cos(math.radians(off)), math.sin(math.radians(off))
            for sgn in (1.0, -1.0):
                e = sgn * np.array([c * d[0] - n * d[1], n * d[0] + c * d[1]])
                extra = 4.0 * (sgn < 0) + 0.3 * abs(off) + (15.0 if e[1] > 0.3 and name in SLAMS else 0.0)
                side, only, turn = SIDE.get((name, direction), (False, None, 0))
                if side == (sgn < 0) and (not turn or off == turn):
                    rounds[off != turn] += [(f, sgn < 0, extra) for i, f in enumerate(families(name, turned_spec(name, direction, e, s[3]))) if only in (None, i)]
    done: list[tuple] = []
    for tries in rounds:
        for spec, rev, extra in tries:
            mv = Move(name, direction, spec, carried, rig, flat, rev)
            mv.settle(35 if mv.shown else 120)                                                                 # enough to rank them; only what is looked at is finished
            done.append((mv.cost + extra + 40.0 * len(problems(mv.measure())), len(done), mv))
        done.sort(key=lambda c: c[:2])
        for _c, n, mv in done:
            if _c > done[0][0] + 80.0:
                break
            if mv.shown:
                mv.settle(more=True)
                if "drive" in spec:
                    mv.strict = True
                    mv.settle(more=True)
            m = mv.measure()
            m |= replay(name, direction, to_json(mv, m), rig)
            if not problems(m):
                m |= skin_check(mv, w, fingers)
                if not problems(m):
                    print("   chosen", name, direction, "try", n, "of", len(done), "score", round(_c, 1))
                    return mv, m
    mv = done[0][2]
    return mv, mv.measure() | replay(name, direction, to_json(mv, {}), rig) | skin_check(mv, w, fingers)


def revise(name: str, direction: str, e: dict, carried: dict, rig: Rig, flat: np.ndarray, w: C.Weapon, fingers: dict) -> tuple[Move, dict]:
    """A stored move solved again from its own keys under today's rules, for a few moments of the wind-up and the follow-through; of those that pass, the one nearest to the old keys."""
    base, done = MOVES[name], []
    probe = Move(name, direction, base, carried, rig, flat, stored=e)
    rev, way = against(e, probe.hit_dir, rig.tip)
    spec = {k: v for k, v in base.items() if k in ("thrust", "drive")} | {"dir": tuple(way)}
    w0, a0, r = HIT[name]["time"]
    ats = [(0.62, None, 0.5), (0.5, None, 0.5), (0.75, None, 0.5), (0.4, None, 0.5), (0.62, 0.4, 0.5)]
    if probe.struck is not None:                                                          # the contact key on the frame that strikes the man
        c = float(np.clip((probe.struck - w0) / a0, 0.2, 0.8))
        ats += [(0.62, None, c), (0.5, None, c), (0.75, None, c), (0.4, None, c), (0.62, 0.4, c)] if abs(c - 0.5) > 0.08 else []
    for at in ats:
        mv = Move(name, direction, spec, carried, rig, flat, rev, stored=e, at=(at[0], at[1] or (0.28 if r < 0.3 else 0.2), at[2]))
        mv.settle(60)
        if "drive" in spec:
            mv.strict = True
            mv.settle(more=True)
        m = mv.measure()
        m |= replay(name, direction, to_json(mv, m), rig)
        if any(p.startswith("wrist") for p in problems(m)):                               # the wrist comes before everything else
            mv.firm = 1.5
            mv.settle(60, more=True)
            m = mv.measure()
            m |= replay(name, direction, to_json(mv, m), rig)
        done.append((mv.cost + 40.0 * len(problems(m)), len(done), at, mv, m))
        print("   try", name, direction, at, "cost", round(mv.cost, 1), problems(m), flush=True)
    done.sort(key=lambda c: c[:2])
    for _c, _n, at, mv, m in done:
        if not problems(m):
            m |= skin_check(mv, w, fingers)
            if not problems(m):
                print("   chosen", name, direction, at)
                return mv, m
    mv, m = done[0][3:]
    return mv, m | skin_check(mv, w, fingers)


BARY = np.array([(i, j, 7 - i - j) for i in range(8) for j in range(8 - i)]) / 7.0


def picture_cells(cam: np.ndarray, tris: np.ndarray) -> np.ndarray:
    """The cells of the picture (36 x 64) these triangles touch, from 36 points on each."""
    tris = tris[(C.CAM_BACK_M - cam[tris][..., 2]).min(axis=1) > 0.03]
    q = np.floor(np.einsum("pk,tkc->tpc", BARY, screen(cam)[tris]).reshape(-1, 2) * [64, 36]).astype(int)
    q = q[((q >= 0) & (q < [64, 36])).all(axis=1)]
    grid = np.zeros((36, 64), bool)
    grid[q[:, 1], q[:, 0]] = True
    return grid


def skin_check(mv: Move, w: C.Weapon, fingers: dict) -> dict:
    """The exact tests on the posed skin every 1/30 s and at every key."""
    worst = {"skin_vertices_inside": 0, "deepest_vertex_mm": 0.0, "face_centres_inside": 0, "deepest_face_centre_mm": 0.0, "stretch": 0.0, "arm_share_of_picture": 0.0, "sleeve_alone": 0.0}
    hand = mv.rig.hand
    is_hand = sum(v for b, v in hand.W.items() if b.endswith("_r") and not b.startswith(("upperarm", "lowerarm"))) > 0.5
    for t in sorted({*np.round(np.arange(0.0, mv.total, 1 / 30), 5), *np.round(mv.tk, 5)}):
        f = frame(mv, w, fingers, float(min(t, mv.total)), whole=t == 0.0)
        a = f["inside"]
        g = other_frame(mv, float(min(t, mv.total)), whole=t == 0.0) if mv.rig.two is not None else None
        if g is not None:
            b = g["inside"]
            a, f["stretch"] = (a[0] + b[0], max(a[1], b[1]), a[2] + b[2], max(a[3], b[3])), max(f["stretch"], g["stretch"])
        tris = hand.tris[f["mask"][hand.tris].all(axis=1)]
        palm = picture_cells(f["cam"], tris[is_hand[tris].all(axis=1)])
        both = palm | picture_cells(f["cam"], tris)
        alone = 0.0 if palm.sum() > 4 else float(both.mean())
        if g is not None:
            tris = mv.rig.two.hand.tris[g["mask"][mv.rig.two.hand.tris].all(axis=1)]
            all_ = picture_cells(g["cam"], tris)
            is2 = sum(v for b, v in mv.rig.two.hand.W.items() if b.endswith("_r") and not b.startswith(("upperarm", "lowerarm"))) > 0.5
            alone = max(alone, 0.0 if picture_cells(g["cam"], tris[is2[tris].all(axis=1)]).sum() > 4 else float(all_.mean()))
            both = both | all_
        for k, v in zip(worst, (*a, f["stretch"], float(both.mean()), alone)):
            worst[k] = round(max(worst[k], v), 3)
    return worst


class Stored:
    """An entry of fp_arms_swings.json in the place of a solved Move, for skin_check and strip."""

    def __init__(self, name: str, direction: str, e: dict, rig: Rig) -> None:
        self.name, self.direction, self.rig, self.track = name, direction, rig, {k: np.array(v) for k, v in e["track"].items()}
        self.total = e["windup_s"] + e["active_s"] + e["recover_s"]
        self.tk = np.array([k["u"] for k in e["keys"]]) * self.total

    def at(self, t: float) -> dict:
        u = self.track["u"]
        x = min(max(t / self.total, 0.0), 1.0)
        k = int(np.clip(np.searchsorted(u, x, side="right") - 1, 0, len(u) - 2))
        s = float(np.clip((x - u[k]) / (u[k + 1] - u[k]), 0.0, 1.0))
        out = {}
        for n, v in self.track.items():
            if n != "u":
                b = v[k + 1] * (-1.0 if n == "rotation" and v[k] @ v[k + 1] < 0.0 else 1.0)
                out[n] = (1.0 - s) * v[k] + s * b
        return out


def spin(B: np.ndarray) -> np.ndarray:
    """The turning of a frame between its rows, degrees a second at 60 a second (axis times rate)."""
    D = B[1:] @ np.swapaxes(B[:-1], -1, -2)
    v = np.stack([D[:, 2, 1] - D[:, 1, 2], D[:, 0, 2] - D[:, 2, 0], D[:, 1, 0] - D[:, 0, 1]], 1)
    s = np.maximum(np.linalg.norm(v, axis=1), 1e-9)[:, None]
    return v / s * np.degrees(np.arctan2(s, np.trace(D, axis1=1, axis2=2)[:, None] - 1.0)) * 60.0


def jumps(mv: Stored, e: dict) -> dict:
    """The largest change of speed of hand, tip and elbow, and of the turning of hand and upper arm, between two 60 Hz frames wherever the frames fall (`_mps`, `_dps`); and the same on
    the game's own clock (`_clock_`)."""
    out: dict = {}
    even = [np.clip(np.arange(-3, int(mv.total * 60) + 4) / 60.0 + ph, 0.0, mv.total) for ph in np.arange(8) / 480.0]
    for n, ts in enumerate([*even, game_clock(e["windup_s"], e["active_s"], mv.total)]):
        rows = [mv.at(float(x)) for x in ts]
        o, q, pole, sh = (np.array([x[k] for x in rows]) for k in ("origin", "rotation", "pole_camera", "shoulder_offset"))
        B = quat_mat(q)
        r, c = mv.rig.solve(o, B, uv(pole), sh), "_clock" if n == len(even) else ""
        for k, x in (("hand", r["W"]), ("tip", r["tip"]), ("elbow", r["E"])):
            out[k + c + "_mps"] = max(out.get(k + c + "_mps", 0.0), round(float(np.linalg.norm(np.diff(x, 2, axis=0), axis=1).max() * 60.0), 2))
        for k, x in (("turn", B), ("upper", r["upper"])):
            out[k + c + "_dps"] = max(out.get(k + c + "_dps", 0.0), round(float(np.linalg.norm(np.diff(spin(x), axis=0), axis=1).max()), 0))
    return out


def struck(mv: Stored) -> dict:
    """How far from the man's trunk the striking part is on the screen when the hit path strikes him, and one and two frames later."""
    t = STRUCK_S.get(mv.name, {}).get(mv.direction)
    if t is None:
        return {}
    out = []
    for k in range(3):
        q = mv.at(t + k / 60.0)
        B = quat_mat(q["rotation"] / np.linalg.norm(q["rotation"]))
        out.append(round(float(off_body(q["origin"] + B[:, 1] * mv.rig.tip, q["origin"], mv.name.split("_")[0])), 3))
    n = STRUCK_MORE.get((mv.name, mv.direction), 0)
    return {"off_body_when_struck": out, **({"off_body_other_distances": max(out[:n + 1])} if n else {})}


def replay(name: str, direction: str, e: dict, rig: Rig) -> dict:
    """The baked track as the game plays it, every 1/240 s: the wrist as FpWrist.measure has it (hand axis against forearm axis from the bind pose, twist from thumb-up, no moment left out),
    and the motion rules of tools/validate/motion_lint.gd for the drawn tip."""
    mv = Stored(name, direction, e, rig)
    n = max(int(math.ceil(mv.total * 240.0)), 32)
    dt, rows = mv.total / n, [mv.at(mv.total * i / n) for i in range(n + 1)]
    o, q, pole, sh = (np.array([x[k] for x in rows]) for k in ("origin", "rotation", "pole_camera", "shoulder_offset"))
    B = quat_mat(q)
    arms = {"wrist": rig.solve(o, B, uv(pole), sh)}
    if rig.two is not None:
        m = C.MIRROR
        arms["wrist_other"] = rig.two.solve(o * m, B * m[:, None] * m, uv(np.array([x["pole_camera_off"] for x in rows])) * m, np.zeros(3))
    out = {k: {"flexion": round(float(r["flex"].max()), 1), "extension": round(float(-r["flex"].min()), 1), "radial": round(float(r["dev"].max()), 1), "ulnar": round(float(-r["dev"].min()), 1),
               "twist": round(float(np.abs(r["twist"]).max()), 1)} for k, r in arms.items()}
    tip = arms["wrist"]["tip"]
    v, (w, a) = nrm(np.diff(tip, axis=0)) / dt, (e["windup_s"], e["active_s"])
    at = (np.arange(n) + 0.5) * dt
    k = int(v.argmax())
    return {"played": out, "tip_fastest_s": round(float(at[k]), 4), "tip_fastest_mps": round(float(v[k]), 1),
            "tip_fastest_late_s": round(float(max(w - PEAK_SLACK_S - at[k], at[k] - w - a - PEAK_SLACK_S, 0.0)), 4), "arc_bow": round(float(Move.bow(tip[int(round(w / dt)):int(round((w + a) / dt)) + 1])), 3),
            "straight": name in STRAIGHT, **struck(mv), "jump_any_phase": jumps(mv, e), **({"free_arm_gap_mm": round(1000.0 * float(free_gap(o[:, None] + B[:, None, :, 1] * rig.along[:, None], rig.girth, np.linspace(0, mv.total, n + 1)).min()), 1)}
                                                                           if rig.two is None else {})}


def against(e: dict, hit_dir: np.ndarray, tip: float) -> tuple[bool, np.ndarray]:
    """The way a stored blade crosses the screen at contact, and whether that is against the hit path."""
    mv = Stored("", "", e, None)
    s = [screen(q["origin"] + quat_mat(q["rotation"] / np.linalg.norm(q["rotation"]))[:, 1] * tip) for q in (mv.at(mv.tk[3] + d) for d in (-0.004, 0.004))]
    d = Move.screen_dir(s[1] - s[0])
    return bool(d @ hit_dir < 0), d


def to_json(mv: Move, m: dict) -> dict:
    def row(v, n=5):
        return [round(float(x), n) for x in v]

    o, B, pole, sh = mv.unpack(mv.X, spline(mv.tk, mv.tk))
    w, a, r = HIT[mv.name]["time"]
    two = mv.rig.two is not None

    def off(t):
        return uv(spline(mv.tk, t) @ mv.X[:, 13:16])

    q = np.einsum("tk,kc->tc", mv.M, mv.X)[:, 3:7]
    q = q / nrm(q)[:, None]
    return {"windup_s": w, "active_s": a, "recover_s": r, 
            "keys": [{"key": KEYS[k], "u": round(float(mv.tk[k] / mv.total), 5), "grip": row([*o[k], *C.euler_yxz_deg(B[k])]), "pole_camera": row(pole[k]), "shoulder_offset": row(sh[k]), **({"pole_camera_off": row(off(mv.tk)[k])} if two else {})} for k in range(7)],
            "track": {"u": row(mv.t / mv.total), "origin": [row(v) for v in mv.o], "rotation": [row(v, 6) for v in q], "pole_camera": [row(v, 4) for v in mv.pole], "shoulder_offset": [row(v, 4) for v in mv.sh], **({"pole_camera_off": [row(v, 4) for v in off(mv.t)]} if two else {})},
            "measures": m}


def problems(m: dict) -> list[str]:
    L, out = C.LIMITS, []
    for hand, w in m.get("played", {}).items():
        out += [f"{hand} {k} {v}" for k, v in w.items() if v > L[k] - PLAY_ROOM_DEG]
    if m.get("tip_fastest_late_s", 0.0) > 0.0:
        out.append("tip fastest outside the window")
    j = m.get("jump_any_phase", {})
    out += [f"{k} {v}" for k, v in j.items() if v > (JUMP_TURN_DPS if k.endswith("dps") else JUMP_TIP_MPS if k.startswith("tip") else JUMP_HAND_MPS)]
    if m.get("off_body_when_struck", [0.0])[0] > 0.004:
        out.append("not over the body when it strikes")
    if m.get("off_body_other_distances", 0.0) > 0.004:
        out.append("not over the body when it strikes a man at another distance")
    if m.get("free_arm_gap_mm", 1.0) <= 0.0:
        out.append("weapon in the free arm")
    if not m.get("straight", True) and m["arc_bow"] < ARC_BOW_MIN:
        out.append("flat arc")
    for bad, text in ((m["flexion"][1] > L["flexion"], "flexion"), (-m["flexion"][0] > L["extension"], "extension"), (m["deviation"][1] > L["radial"], "radial"), (-m["deviation"][0] > L["ulnar"], "ulnar"),
                      (m["twist"] > L["twist"], "twist"), (m["reach_share"] > C.REACH_MARGIN, "reach"), (m["shoulder_m"] > SHOULDER_MAX + 0.003, "shoulder"),
                      (m["contact_off_height_share"] > m.get("contact_moved", m.get("contact_raised", 0.0)) + 0.05, "contact place"), (m["contact_half_y"] > 1.0 and m["shown"], "contact under the picture"),
                      (m["hidden_share_of_recovery"] > 0.25 and m["slam"], "weapon gone after the blow"), (m["nearest_tip_after"] < 0.75 and m["shown"], "weapon in the eye"),
                      (m.get("sleeve_alone", 0.0) > 0.004 and m["shown"], "sleeve without a hand"), (m["sleeve_end_in_view"] > 0.0, "sleeve end in view"), (m["arm_in_the_middle"] > 0.05, "arm in the middle"),
                      (m["jump_mps"]["tip"] > 11.0, "tip jump"), (m["jump_mps"]["hand"] > 4.7, "hand jump"), (m.get("skin_vertices_inside", 0) > 0, "skin inside the weapon"),
                      (m.get("stretch", 0.0) > C.MAX_STRETCH, "stretch"), (m.get("arm_share_of_picture", 0.0) > ARM_SHARE_MAX, "arm fills the picture")):
        if bad:
            out.append(text)
    return out + other_problems(m)


def other_problems(m: dict) -> list[str]:
    q, L = m.get("other_hand"), C.LIMITS
    if q is None:
        return []
    return ["other hand " + n for bad, n in ((q["flexion"][1] > L["flexion"], "flexion"), (-q["flexion"][0] > L["extension"], "extension"), (q["deviation"][1] > L["radial"], "radial"),
                                             (-q["deviation"][0] > L["ulnar"], "ulnar"), (q["twist"] > L["twist"], "twist"), (q["reach_share"] > C.REACH_MARGIN, "reach"),
                                             (q["sleeve_end_in_view"] > 0, "sleeve end"), (q["arm_in_the_middle"] > 0.05, "arm in the middle"), (q["jump_mps"] > 4.7, "jump")) if bad]


# ---- the skin, the pictures, the file ----------------------------------------------------------------------------------------------------------------------

def carried_grip(entry: dict) -> tuple[C.Grip, dict]:
    """The socket and the fingers of the carried pose, read back into the solver's own axes."""
    G, side = P.BLENDER_TO_GODOT, entry.get("hand", "r")
    m = C.MIRROR if side == "l" else np.ones(3)                                           # a left hand is worked on as a right one in a mirror
    gr = C.Grip(G.T @ np.array(entry["socket"]["origin"]) * m, (G.T @ np.array(entry["socket"]["basis"]).T) * m[:, None] * m)
    fingers = {c: [(G.T @ quat_mat(np.array(entry["bones"][f"{c}_0{k}_{side}"])) @ G) * m[:, None] * m for k in (1, 2, 3)] for c in P.CHAIN}
    return gr, fingers


def other_frame(mv: Move, t: float, exact: bool = True, whole: bool = True) -> dict:
    """The other arm of a two-handed weapon, as frame() gives the first: worked out in the mirror, `cam` given back out of it."""
    rig, m = mv.rig.two, C.MIRROR
    if isinstance(mv, Stored):
        q = mv.at(t)
        return posed_arm(rig, q["origin"] * m, quat_mat(q["rotation"]) * m[:, None] * m, uv(q["pole_camera_off"]) * m, np.zeros(3), rig.weapon, rig.fingers, exact, whole, m)
    M = spline(mv.tk, np.array([t]))
    o, B, _p, _s = (v[0] for v in mv.unpack(mv.X, M))
    return posed_arm(rig, o * m, B * m[:, None] * m, uv(M[0] @ mv.X[:, 13:16]) * m, np.zeros(3), rig.weapon, rig.fingers, exact, whole, m)


def frame(mv: Move, w: C.Weapon, fingers: dict, t: float, exact: bool = True, whole: bool = True) -> dict:
    """The moment t of the move as a posed skin (the layout fp_arms_carried.put_scene draws) with the exact tests. Skin that hangs on the hand alone never moves against the weapon: it
    is tested only with `whole`."""
    if isinstance(mv, Stored):
        q = mv.at(t)
        return posed_arm(mv.rig, q["origin"], quat_mat(q["rotation"]), uv(q["pole_camera"]), q["shoulder_offset"], w, fingers, exact, whole, np.ones(3))
    return posed_arm(mv.rig, *(v[0] for v in mv.unpack(mv.X, spline(mv.tk, np.array([t])))), w, fingers, exact, whole, np.ones(3))


def posed_arm(rig: Rig, o: np.ndarray, B: np.ndarray, pole: np.ndarray, sh: np.ndarray, w: C.Weapon, fingers: dict, exact: bool, whole: bool, m: np.ndarray) -> dict:
    hand = rig.hand
    sol = rig.bones(o, B, pole, sh)
    posed, mask = C.skin_all(hand, sol, fingers), C.right_mask(hand)
    out = {"side": hand.side, "cam": rig.arm.to_cam(posed, sol["mid"]), "mask": mask, "sol": sol, "weapon_cam": (o, B)}
    if exact:
        rf = hand.tris[mask[hand.tris].all(axis=1)]
        p = (out["cam"] - o) @ B
        lo, hi = w.V.min(axis=0) - 0.002, w.V.max(axis=0) + 0.002                          # what is outside the weapon's box is not in the weapon
        res = []
        moves = mask if whole else mask & (sum(v for b, v in hand.W.items() if b.startswith(("upperarm", "lowerarm"))) > 1e-4)
        for q in (p[moves], p[rf[moves[rf].any(axis=1)]].mean(axis=1)):
            q = q[((q > lo) & (q < hi)).all(axis=1)]
            d = w.exact(q) if len(q) else np.ones(1)
            res += [int((d < 0).sum()), float(max(-d.min(), 0)) * 1000]
        out["inside"] = tuple(res)
        out["stretch"] = C.stretch(hand, hand.tris, posed, mask)["max"]
    out["cam"] = out["cam"] * m
    return out


def strip(mv: Move, w: C.Weapon, fingers: dict, obj, out: Path) -> None:
    a, b = mv.window
    at = [0.0, mv.tk[1], a, a + 0.25 * (b - a), a + 0.5 * (b - a), b, mv.tk[5], 0.5 * (mv.tk[5] + mv.total)]
    out.mkdir(parents=True, exist_ok=True)
    for n, t in enumerate(at):
        f = frame(mv, w, fingers, float(t), False)
        hands = [f] + ([other_frame(mv, float(t), False)] if mv.rig.two is not None else [])
        C.put_scene({"hands": hands, "weapon": w, "weapon_cam": f["weapon_cam"]}, obj)
        k = f"{mv.name}_{mv.direction}_{n}"
        C.render(out / f"{k}_game.png", size=(960, 540))
        C.render(out / f"{k}_side.png", eye=np.array([2.6, 0.25, -0.15]), at=np.array([0.0, -0.05, -0.35]), tan_half=0.42, size=(960, 540))
    (out / f"{mv.name}_{mv.direction}.json").write_text(json.dumps({"times": [float(x) for x in at], "target": mv.target.tolist(), "window": mv.window, "path": screen(mv.r["tip"]).tolist(), "t": mv.t.tolist(),
                                                                    "hit": world_screen(mv.hit_tip).tolist(), "labels": ["carried", "wind-up", "window opens", "in the window", "CONTACT", "window closes", "follow", "return"]}))


def main() -> None:
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []

    def opt(k, d=None):
        return argv[argv.index(k) + 1] if k in argv else d

    if "--merge" in argv:
        return merge(Path(opt("--merge")))
    again = json.loads(OUT_JSON.read_text(encoding="utf8")) if "--recheck" in argv or "--revise" in argv else None
    weapons = opt("--weapon", "wpn_sword,wpn_club" if again is None else "wpn_sword,wpn_club,wpn_handaxe,wpn_knife,wpn_pitchfork").split(",")
    only = opt("--move")
    dirs = opt("--dir", ",".join(DIRS)).split(",")
    table = json.loads(C.OUT_JSON.read_text(encoding="utf8"))["weapons"]
    arm_o, obj = C.lab.build_rig(C.lab.load_forge())
    hands = C.make_hands(arm_o, obj)
    hand = hands["r"]
    obj.hide_render = True
    out = Path(opt("--strips")) if "--strips" in argv else None
    parts = Path(opt("--parts")) if "--parts" in argv else None
    if out is not None:
        C.render_setup()
    failed: list[str] = []
    for wid in weapons:
        key = wid.replace("wpn_", "")
        gr, fingers = carried_grip(table[wid])
        spec = C.CARRIED[wid]
        w = C.Weapon(spec["model"], (-0.01,) * 3, (0.01,) * 3, step=0.01, mount=spec.get("mount"))
        for o, *_n in w.objs:
            o.hide_render = True
        ext = np.ptp(w.V[w.V[:, 1] > min(0.35, 0.5 * TIP[key])], axis=0)
        flat = np.array([0.0, 0.0, 1.0]) if ext[0] > ext[2] else np.array([1.0, 0.0, 0.0])
        rig = Rig(hand, gr, TIP[key])
        v = w.V[w.V[:, 1] > min(0.35, 0.5 * TIP[key])] @ np.cross([0.0, 1.0, 0.0], flat)
        if key == "handaxe":
            rig.bit = np.cross([0.0, 1.0, 0.0], flat) * (1.0 if v.max() > -v.min() else -1.0)
        rig.thick(w.V)
        if "second" in table[wid]:
            gr2, fingers2 = carried_grip(table[wid]["second"])
            rig.two = Rig(hands["l"], gr2, TIP[key])
            rig.two.fingers, rig.two.weapon, rig.two.pole = fingers2, w.mirrored(), np.array(table[wid]["second"]["pole_camera"])
        print("RIG", wid, "arm", round(rig.lu, 4), round(rig.ll, 4), "shoulder", np.round(rig.S0, 3), "sleeve ring", len(rig.ring), "fingers in the weapon frame", np.round(rig.hx, 2), "blade top", round(float(w.V[:, 1].max()), 3), "flat", flat)
        for name in [n for n in MOVES if n.startswith(key + "_") and (only is None or n in only.split(","))]:
            for d in dirs:
                if "--revise" in argv:
                    mv, m = revise(name, d, again["moves"]["mv_" + name][d], table[wid], rig, flat, w, fingers)
                elif again is not None:
                    e = again["moves"]["mv_" + name][d]
                    was, mv = e["measures"], Stored(name, d, e, rig)
                    e["measures"] = m = was | replay(name, d, e, rig) | skin_check(mv, w, fingers)
                    e.pop("reverse_hit_path", None)
                    bad = problems(m)
                    print("AGAIN", name, d, "PASS" if not bad else "FAIL " + ", ".join(bad), {k: (was.get(k), m[k]) for k in m if m[k] != was.get(k)}, flush=True)
                    failed += [f"{name} {d}: {b}" for b in bad]
                    continue
                else:
                    mv, m = author(name, d, table[wid], rig, flat, w, fingers)
                bad = problems(m)
                print("MOVE", name, d, "against" if mv.against else "along", "cost", round(mv.cost, 2), json.dumps(m).replace('"', ""))
                print("CHECK", name, d, "PASS" if not bad else "FAIL " + ", ".join(bad), flush=True)
                failed += [f"{name} {d}: {b}" for b in bad]
                if parts is not None:
                    parts.mkdir(parents=True, exist_ok=True)
                    head = {"version": 1, "step_s": round(STEP_S, 6), "keys": list(KEYS), "arm_length_m": round(rig.lu + rig.ll, 4), "shoulder": C.f6(rig.S0)}
                    (parts / f"mv_{name}.{d}.json").write_text(json.dumps({"head": head, "move": "mv_" + name, "direction": d, "entry": to_json(mv, m)}), encoding="utf8")
                if out is not None:
                    strip(mv, w, fingers, obj, out)
    if failed:
        print("FAILED", failed)
    elif again is not None and "--write" in argv:
        save(again.pop("moves"), again)


def merge(parts: Path) -> None:
    """The part files of one or more runs into fp_arms_swings.json; entries it already has and no part names stay. A part that fails a check stops it."""
    old = json.loads(OUT_JSON.read_text(encoding="utf8")) if OUT_JSON.exists() else {"moves": {}}
    moves, head = old["moves"], {}
    for f in sorted(parts.glob("mv_*.json")):
        j = json.loads(f.read_text(encoding="utf8"))
        assert not problems(j["entry"]["measures"]), (f.name, problems(j["entry"]["measures"]))
        head = j["head"]
        moves.setdefault(j["move"], {})[j["direction"]] = j["entry"]
    save(moves, head)


def save(moves: dict, head: dict) -> None:
    names = [k for k in ("mv_" + n for n in MOVES) if k in moves]
    body = ",\n".join(f' "{k}": {{\n' + ",\n".join(f'  "{d}": ' + json.dumps(moves[k][d], separators=(",", ":")) for d in DIRS if d in moves[k]) + "\n }" for k in names)
    OUT_JSON.write_text(json.dumps(head)[:-1] + ',\n"moves": {\n' + body + "\n}}\n", encoding="utf8", newline="\n")
    print("written", OUT_JSON.relative_to(C.ROOT).as_posix(), "with", ", ".join(names))


if __name__ == "__main__":
    main()
