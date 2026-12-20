"""Writes content/actors/clips/rise_from_grave.json: the pose clip of a Revived clawing its way out of the earth (P3-B).
Same format as content_src/characters/poses/*.json (tools/forge/pose_clips.py); the game builds the Animation at load time
(src/ai/rise_clip.gd), so no binary asset changes. Run: python tools/forge/make_rise_clip.py
Phases: 0-0.15 one hand then the other claws up out of the dirt; 0.15-0.4 the hands find the ground and push; 0.4-0.7 head and
shoulders heave out, hunched; 0.7-1 the trunk straightens and it stands in the zombie stoop."""
import json
from pathlib import Path

LENGTH = 3.2
FINGERS = ["index", "middle", "pinky", "ring"]


def claw(side: str, curl: float) -> dict:
    out = {}
    for f in FINGERS:
        for j in ("01", "02", "03"):
            out[f"{f}_{j}_{side}"] = [curl, 0, 0]
    out[f"thumb_01_{side}"] = [curl * 0.5, 0, 0]
    return out


def left_up(up, fwd):   # degrees raised, degrees forward, for the left arm
    return [0, -up, -fwd]


def right_up(up, fwd):
    return [0, up, fwd]


def key(t, spine=(0, 0, 0), neck=0.0, head=0.0, la=None, ra=None, ll=(0, 0, 0), rl=(0, 0, 0), curl_l=35.0, curl_r=35.0, off=(0, 0, 0)):
    b = {"spine_01": [spine[0], 0, 0], "spine_02": [spine[1], 0, 0], "spine_03": [spine[2], 0, 0], "neck_01": [neck, 0, 0], "Head": [head, 0, 0]}
    b["upperarm_l"] = left_up(*la)
    b["upperarm_r"] = right_up(*ra)
    b["lowerarm_l"] = list(ll)
    b["lowerarm_r"] = list(rl)
    b.update(claw("l", curl_l))
    b.update(claw("r", curl_r))
    return {"t": t, "bones": b, "pelvis_offset": list(off)}


keys = [
    # hands first: both arms straight up, fingers clawed, the left a little ahead of the right
    key(0.0, spine=(-6, -4, -4), neck=-22, la=(86, 8), ra=(78, 8), curl_l=40, curl_r=25),
    key(0.45, spine=(-8, -4, -4), neck=-25, la=(92, 22), ra=(84, 6), ll=(-14, 0, 0), rl=(0, 0, 0), curl_l=55, curl_r=45),
    key(0.9, spine=(-4, -2, -2), neck=-18, la=(70, 30), ra=(88, 22), ll=(-30, 0, 0), rl=(-18, 0, 0), curl_l=55, curl_r=55),
    # the hands bite the ground either side and push: elbows out, the head comes up between them
    key(1.4, spine=(10, 8, 6), neck=6, la=(20, 38), ra=(20, 38), ll=(0, 0, -62), rl=(0, 0, 62), curl_l=30, curl_r=30),
    key(1.9, spine=(28, 22, 14), neck=18, head=6, la=(-18, 45), ra=(-18, 45), ll=(0, 0, -42), rl=(0, 0, 42), curl_l=25, curl_r=25),
    # shoulders and trunk heave out, then it straightens and stands in the stoop
    key(2.5, spine=(22, 16, 10), neck=16, head=8, la=(-40, 38), ra=(-40, 38), ll=(0, 0, -34), rl=(0, 0, 34), curl_l=20, curl_r=20),
    key(3.2, spine=(10, 8, 6), neck=14, head=6, la=(-52, 32), ra=(-52, 32), ll=(0, 0, -30), rl=(0, 0, 30), curl_l=18, curl_r=18),
]
spec = {"clip": "Rise_From_Grave", "length": LENGTH, "loop": False, "sym": False, "keys": keys}
out = Path(__file__).resolve().parents[2] / "content" / "actors" / "clips" / "rise_from_grave.json"
out.write_text(json.dumps(spec, indent=1) + "\n")
print("wrote", out)
