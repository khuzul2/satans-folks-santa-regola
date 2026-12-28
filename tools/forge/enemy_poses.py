"""Keyframed pose clips of the night-ambush enemies (task P3-E): one clip set per creature, authored as formulas and key lists.

Plain Python, imported by enemy_clips.py (Blender) which writes assets/forged/characters/clips/<set>_clips.glb. Same pose language as
tools/forge/pose_clips.py: degrees, Euler in CHARACTER axes (X to the character's left, Y backwards, Z up), applied at the joint on top of the parent.
Upper arms use Euler order ZYX so that an arm is "hung, then swung": [rx = -forward_deg, ry = +-down_deg (90 = straight down), rz = 0].
Legs: thigh rx = -forward_deg, calf rx = +knee_flex_deg. Spine/neck/head: rx = bend forward, ry = lean to the left, rz = turn to the left.
Elbow: lowerarm rx = -flex_deg (forward/up).

A clip: {"clip", "length", "loop", "sym", "keys": [{"t", "bones": {..}, "pelvis_offset": [x, y, z]}], "hit": [start_s, end_s], "steps": [t, ..]}.
"""
from __future__ import annotations

import math

TAU = 2.0 * math.pi
ORDERS = {"upperarm_l": "ZYX", "upperarm_r": "ZYX"}


# ------------------------------------------------------------------------------------------------ helpers
ARM_OUT_SCALE: float = 0.3


def arm(side: str, fwd: float = 0.0, down: float = 78.0, twist: float = 0.0, elbow: float = 10.0, wrist: float = 0.0) -> dict:
    """side 'l' or 'r'; fwd in degrees of forward swing (negative = back), down 90 = straight down (smaller = held out), elbow flex."""
    s = 1.0 if side == "l" else -1.0
    down = 90.0 - (90.0 - down) * ARM_OUT_SCALE      # a forward reach keeps the arm near the body line; only a small part of "held out" opens the shoulder
    return {f"upperarm_{side}": [-fwd, s * down, twist * s], f"lowerarm_{side}": [-elbow, 0.0, 0.0], f"hand_{side}": [0.0, 0.0, wrist * s]}


def leg(side: str, fwd: float = 0.0, knee: float = 4.0, out: float = 0.0, flat: float = 1.0, toe: float = 0.0) -> dict:
    s = 1.0 if side == "l" else -1.0
    return {f"thigh_{side}": [-fwd, s * out, 0.0], f"calf_{side}": [knee, 0.0, 0.0], f"foot_{side}": [-(-fwd + knee) * flat + toe, 0.0, 0.0]}


def key(t: float, pelvis: list | None = None, **groups: dict) -> dict:
    bones: dict = {}
    for g in groups.values():
        bones.update(g)
    k: dict = {"t": round(t, 4), "bones": bones}
    if pelvis:
        k["pelvis_offset"] = pelvis
    return k


def merge(*ds: dict) -> dict:
    out: dict = {}
    for d in ds:
        for k, v in d.items():
            if k in out and isinstance(v, list):
                out[k] = [a + b for a, b in zip(out[k], v)]
            else:
                out[k] = list(v) if isinstance(v, list) else v
    return out


def torso(pitch: float = 0.0, lean: float = 0.0, turn: float = 0.0, head: float = 0.0, head_lean: float = 0.0, head_turn: float = 0.0, pelvis_turn: float = 0.0,
          pelvis_lean: float = 0.0, split: tuple = (0.35, 0.35, 0.3), neck: float = 0.5) -> dict:
    """Spreads a trunk bend over the three spine bones; head is extra pitch on neck and head."""
    a, b, c = split
    d = {"spine_01": [pitch * a, lean * a, turn * a], "spine_02": [pitch * b, lean * b, turn * b], "spine_03": [pitch * c, lean * c, turn * c],
         "neck_01": [head * neck, head_lean * neck, head_turn * neck], "Head": [head * (1 - neck), head_lean * (1 - neck), head_turn * (1 - neck)]}
    if pelvis_turn or pelvis_lean:
        d["pelvis"] = [0.0, pelvis_lean, pelvis_turn]
    return d


def cycle(name: str, length: float, n: int, fn, loop: bool = True, steps: list | None = None, extra: dict | None = None) -> dict:
    keys = []
    for i in range(n):
        ph = i / n
        bones, pel = fn(ph)
        keys.append({"t": round(ph * length, 4), "bones": bones, "pelvis_offset": pel})
    if loop:
        k0 = keys[0]
        keys.append({"t": length, "bones": k0["bones"], "pelvis_offset": k0["pelvis_offset"]})
    c = {"clip": name, "length": length, "loop": loop, "sym": False, "keys": keys, "steps": steps or [0.0, length / 2]}
    if extra:
        c.update(extra)
    return c


def seq(name: str, keys: list, loop: bool = False, hit: list | None = None, extra: dict | None = None) -> dict:
    c = {"clip": name, "length": keys[-1]["t"], "loop": loop, "sym": False, "keys": keys}
    if hit:
        c["hit"] = hit
    if extra:
        c.update(extra)
    return c


def gait(ph: float, stride: float = 26.0, knee: float = 40.0, arm_swing: float = 18.0, bob: float = 0.03, pitch: float = 4.0, twist: float = 6.0, sway: float = 0.0,
         elbow: float = 14.0, down: float = 80.0, head: float = 0.0, lean: float = 0.0, left_scale: float = 1.0, right_scale: float = 1.0, arm_l: float = 1.0,
         arm_r: float = 1.0, spread: float = 4.0, foot_flat: float = 1.0, drag_l: float = 0.0, head_bob: float = 3.0, extra: dict | None = None,
         arms_fixed: tuple | None = None, land: float = 1.2) -> tuple:
    """One frame of a walk cycle. Returns (bones, pelvis_offset). `land`: how softly the knee comes to rest (2 and more: no snap in a fast run)."""
    sl = math.sin(TAU * ph)
    sr = -sl
    cl = math.cos(TAU * ph)
    cr = -cl
    kl = knee * max(0.0, cl) ** land + 6.0
    kr = knee * max(0.0, cr) ** land + 6.0
    thl = stride * sl * left_scale - drag_l
    thr = stride * sr * right_scale
    bones: dict = {}
    bones.update(leg("l", thl, kl - drag_l * 0.3, spread, foot_flat))
    bones.update(leg("r", thr, kr, spread, foot_flat))
    if arms_fixed is None:
        bones.update(arm("l", -arm_swing * sl * arm_l, down, 0.0, elbow + 6 * max(0, -sl)))
        bones.update(arm("r", -arm_swing * sr * arm_r, down, 0.0, elbow + 6 * max(0, -sr)))
    else:
        bones.update(arms_fixed[0])
        bones.update(arms_fixed[1])
    bones = merge(bones, torso(pitch, lean, -twist * sl * 1.4, head + head_bob * math.cos(TAU * 2 * ph) * 0.3, 0.0, 0.0, pelvis_turn=twist * sl, pelvis_lean=lean * 0.2))
    if extra:
        bones = merge(bones, extra)
    pel = [sway * sl, 0.0, -bob * (0.5 + 0.5 * math.cos(TAU * 2 * ph))]
    return bones, pel


# ------------------------------------------------------------------------------------------------ STRUCK: shamble, grab, flail
def struck() -> list:
    out = []

    def idle(ph: float) -> tuple:
        w = math.sin(TAU * ph)
        w2 = math.sin(TAU * 2 * ph + 1.0)
        b = {}
        b.update(leg("l", 4 + 2 * w, 12, 8))
        b.update(leg("r", -3 - 2 * w, 22, 8))
        b.update(arm("l", 8 + 6 * w2, 72, 0, 26 + 8 * w))
        b.update(arm("r", -4 + 5 * w, 84, 0, 12))
        b = merge(b, torso(24 + 3 * w, 4 * w, 6 * w2, 14 + 6 * w2, 10 * math.sin(TAU * 3 * ph), -6 * w, pelvis_lean=3 * w), {"upperarm_l": [0, 0, 0]})
        return b, [0.015 * w, 0.0, -0.05 + 0.01 * w2]
    out.append(cycle("Struck_Idle", 3.6, 8, idle))

    def walk(ph: float) -> tuple:
        # a shamble: the left leg drags, the shoulders heave, the head lolls
        b, pel = gait(ph, stride=20, knee=34, arm_swing=14, bob=0.035, pitch=22, twist=9, sway=0.03, elbow=26, down=76, head=14, lean=3,
                      left_scale=0.65, drag_l=8, arm_l=1.6, arm_r=0.5, spread=6, extra={"Head": [0, 7 * math.sin(TAU * ph), -5 * math.sin(TAU * ph)]})
        return b, [pel[0], 0.0, pel[2] - 0.04]
    out.append(cycle("Struck_Walk", 1.5, 8, walk, steps=[0.1, 0.85]))

    def run(ph: float) -> tuple:
        sl = math.sin(TAU * ph)
        b, pel = gait(ph, stride=34, knee=62, arm_swing=0, bob=0.07, pitch=36, twist=12, sway=0.04, elbow=40, down=70, head=-6, lean=4, left_scale=0.9, spread=6,
                      arms_fixed=(arm("l", 60 + 30 * sl, 48, 0, 30), arm("r", 40 - 30 * sl, 52, 0, 34)), extra={"Head": [-6, 8 * sl, 0]})
        return b, [pel[0], 0.0, pel[2] - 0.08]
    out.append(cycle("Struck_Run", 0.7, 8, run, steps=[0.05, 0.4]))

    def k(t, grab, spread_, pel=(0, 0, -0.08), pitch=26, turn=0.0, head=12, step=0.0):
        b = {}
        b.update(arm("l", grab[0], 70 - spread_, 0, grab[1]))
        b.update(arm("r", grab[2], 70 - spread_, 0, grab[3]))
        b.update(leg("l", 10 + step, 24, 8))
        b.update(leg("r", -8 - step, 30, 8))
        b = merge(b, torso(pitch, 0, turn, head))
        return {"t": t, "bones": b, "pelvis_offset": list(pel)}
    out.append(seq("Struck_Grab", [
        k(0.0, (20, 40, 10, 30), 0), k(0.35, (-10, 60, -20, 60), 10, (0, 0.02, -0.12), 14, 8, 5, -6),      # draws back, bunching
        k(0.62, (95, 6, 95, 6), -10, (0, -0.10, -0.06), 40, -4, 4, 10),                                      # lunges, both hands out wide to seize
        k(0.85, (88, 20, 88, 20), -10, (0, -0.12, -0.08), 44, 0, 4, 12),                                     # holds on
        k(1.30, (40, 35, 40, 35), 0, (0, -0.02, -0.06), 28, 0, 8, 6)], hit=[0.55, 0.9]))
    out.append(seq("Struck_Flail", [
        k(0.0, (30, 40, 10, 30), 0), k(0.25, (-30, 80, 70, 50), 0, (0, 0.02, -0.10), 20, 22, 8),
        k(0.45, (115, 10, 30, 60), -10, (0, -0.07, -0.08), 38, -26, 4), k(0.62, (30, 70, 115, 8), -10, (0, -0.07, -0.08), 38, 26, 4),
        k(0.82, (110, 12, 40, 50), -10, (0, -0.07, -0.08), 38, -22, 4), k(1.2, (30, 40, 10, 30), 0, (0, 0, -0.05), 24, 0, 8)], hit=[0.4, 0.85]))
    out.append(seq("Struck_Hit", [k(0.0, (20, 40, 10, 30), 0), k(0.10, (-20, 40, -10, 40), 0, (0, 0.05, -0.04), 8, 10, 16, 20), k(0.55, (20, 40, 10, 30), 0, (0, 0, -0.04), 24, 0, 10, 12)]))
    out.append(seq("Struck_Death", [
        k(0.0, (20, 40, 10, 30), 0), k(0.30, (40, 30, 40, 30), 0, (0, -0.10, -0.30), 40, 0, 4, 20),
        k(0.70, (60, 10, 60, 10), 0, (0, -0.30, -0.75), 70, 4, 2, 30), k(1.2, (80, 8, 80, 8), 0, (0, -0.55, -0.85), 82, 0, 0, 20)]))
    for c in out:
        c["clip"] = c["clip"]
    return out


# ------------------------------------------------------------------------------------------------ SHADE: low skitter, lunge from the dark, retreat
def shade() -> list:
    """It stoops and holds its head up: the glowing eyes look at you from under the brow, not at the ground."""
    out = []
    crouch = {"spine": 36}

    def idle(ph: float) -> tuple:
        w = math.sin(TAU * ph)
        flick = math.sin(TAU * 3 * ph) * 0.5
        b = {}
        b.update(leg("l", 22, 62, 14))
        b.update(leg("r", -10, 58, 14))
        b.update(arm("l", 12 + 5 * w, 62, 0, 30))
        b.update(arm("r", 8 - 5 * w, 62, 0, 36))
        b = merge(b, torso(32 + 3 * w, 3 * w, 4 * flick, -14 + 6 * flick, 8 * flick, 10 * flick, pelvis_turn=3 * w))
        return b, [0.0, 0.0, -0.20 + 0.01 * w]
    out.append(cycle("Shade_Idle", 2.6, 8, idle))

    def creep(ph: float) -> tuple:
        b, pel = gait(ph, stride=20, knee=66, arm_swing=26, bob=0.025, pitch=34, twist=7, elbow=22, down=60, head=-14, spread=10,
                      extra={"Head": [0, 0, 6 * math.sin(TAU * 2 * ph)]})
        return b, [pel[0], 0.0, pel[2] - 0.22]
    out.append(cycle("Shade_Walk", 1.1, 8, creep, steps=[0.05, 0.6]))

    def skitter(ph: float) -> tuple:
        sl = math.sin(TAU * ph)
        b, pel = gait(ph, stride=48, knee=82, arm_swing=0, bob=0.04, pitch=52, twist=5, elbow=24, down=50, head=-28, spread=14,
                      arms_fixed=(arm("l", 55 + 36 * sl, 50, 0, 18), arm("r", 55 - 36 * sl, 50, 0, 18)), land=2.2)
        return b, [pel[0], 0.0, pel[2] - 0.38]
    out.append(cycle("Shade_Skitter", 0.46, 14, skitter, steps=[0.03, 0.26]))

    def k(t, fwd, pel, pitch, arms=(70, 70), spread_=40, legf=(26, -14), kn=(70, 60), head=0, turn=0):
        b = {}
        b.update(arm("l", arms[0], spread_, 0, 14))
        b.update(arm("r", arms[1], spread_, 0, 14))
        b.update(leg("l", legf[0], kn[0], 16))
        b.update(leg("r", legf[1], kn[1], 16))
        b = merge(b, torso(pitch, 0, turn, head))
        return {"t": t, "bones": b, "pelvis_offset": pel}
    out.append(seq("Shade_Lunge", [
        k(0.0, 0, [0, 0, -0.30], 40, (20, 20), 60), k(0.12, 0, [0, 0.16, -0.40], 44, (-4, -4), 64, (38, 8), (85, 82), -14), k(0.28, 0, [0, 0.20, -0.50], 56, (-26, -26), 66, (50, 30), (100, 95), -44),              # coils, the eyes on the player
        k(0.46, 0, [0, 0.05, -0.46], 48, (81, 81), -46, (-42, 78), (32, 112), -44),                                                          # springs, arms thrown forward
        k(0.62, 0, [0, 0.01, -0.46], 48, (64, 60), 40, (-40, 76), (44, 110), -46),
        k(0.95, 0, [0, 0.04, -0.32], 40, (32, 32), 50, (26, -14), (70, 60), -10)], hit=[0.42, 0.66]))

    def retreat(ph: float) -> tuple:
        sl = math.sin(TAU * ph)
        b, pel = gait(ph, stride=-38, knee=74, arm_swing=0, bob=0.05, pitch=40, twist=4, elbow=22, down=70, head=-12, spread=12,
                      arms_fixed=(arm("l", 40 + 20 * sl, 62, 0, 40), arm("r", 40 - 20 * sl, 62, 0, 40)))
        return b, [pel[0], 0.0, pel[2] - 0.3]
    out.append(cycle("Shade_Retreat", 0.5, 8, retreat, steps=[0.03, 0.28]))
    out.append(seq("Shade_Hit", [k(0.0, 0, [0, 0, -0.3], 36, (20, 20), 60), k(0.13, 0, [0, 0.12, -0.2], 12, (-28, -28), 44, (10, -4), (30, 30), 30, 14),
                                 k(0.45, 0, [0, 0, -0.3], 36, (20, 20), 60)]))
    out.append(seq("Shade_Death", [
        k(0.0, 0, [0, 0, -0.3], 36, (20, 20), 60), k(0.25, 0, [0, 0.1, -0.35], 20, (-40, -40), 40, (30, 20), (80, 80), 30),
        k(0.8, 0, [0, 0.0, -0.72], 50, (30, 30), 60, (60, 60), (130, 130), 40), k(1.4, 0, [0, -0.1, -0.88], 70, (60, 60), 80, (80, 80), (140, 140), 50)]))
    return out


# ------------------------------------------------------------------------------------------------ DEMON: heavy stomp, overhead smash
def demon() -> list:
    out = []

    def idle(ph: float) -> tuple:
        br = math.sin(TAU * ph)
        b = {}
        b.update(leg("l", 6, 16, 14))
        b.update(leg("r", -2, 18, 14))
        b.update(arm("l", 8 + 3 * br, 62, 0, 26))
        b.update(arm("r", 6 - 3 * br, 62, 0, 30))
        b = merge(b, torso(10 + 3 * br, 0, 6 * math.sin(TAU * ph * 0.5), -6 + 2 * br, 0, 10 * math.sin(TAU * ph * 0.5)), {"clavicle_l": [0, 0, 4 * br], "clavicle_r": [0, 0, -4 * br]})
        return b, [0.0, 0.0, -0.05 - 0.012 * br]
    out.append(cycle("Demon_Idle", 3.2, 8, idle))

    def walk(ph: float) -> tuple:
        b, pel = gait(ph, stride=24, knee=44, arm_swing=14, bob=0.07, pitch=10, twist=10, sway=0.06, elbow=26, down=64, head=-4, spread=14, left_scale=1.0)
        # the planted foot is slammed: the pelvis drops on each step
        return b, [pel[0] * 1.2, 0.0, pel[2] - 0.05]
    out.append(cycle("Demon_Walk", 1.7, 8, walk, steps=[0.18, 1.03]))

    def run(ph: float) -> tuple:
        b, pel = gait(ph, stride=34, knee=70, arm_swing=34, bob=0.10, pitch=26, twist=12, sway=0.05, elbow=60, down=70, head=-12, spread=12)
        return b, [pel[0], 0.0, pel[2] - 0.08]
    out.append(cycle("Demon_Run", 0.86, 8, run, steps=[0.08, 0.5]))

    def k(t, a_l, a_r, pitch, pel, legf=(14, -8), kn=(26, 20), head=0, turn=0, down=(60, 60), elbow=(30, 30)):
        b = {}
        b.update(arm("l", a_l, down[0], 0, elbow[0]))
        b.update(arm("r", a_r, down[1], 0, elbow[1]))
        b.update(leg("l", legf[0], kn[0], 14))
        b.update(leg("r", legf[1], kn[1], 14))
        b = merge(b, torso(pitch, 0, turn, head))
        return {"t": t, "bones": b, "pelvis_offset": pel}
    out.append(seq("Demon_Smash", [
        k(0.0, 12, 10, 8, [0, 0, -0.06]),
        k(0.24, 80, 84, -4, [0, 0.05, -0.03], (9, 0), (18, 14), -4, 0, (-50, -50), (24, 24)),            # the arms rise at the sides
        k(0.55, 170, 175, -22, [0, 0.10, 0.02], (4, 8), (8, 8), -10, 0, (40, 40), (10, 10)),          # both fists far overhead, chest thrown back
        k(0.70, 175, 178, -26, [0, 0.12, 0.04], (4, 8), (6, 8), -12, 0, (40, 40), (10, 10)),
        k(0.78, 104, 108, 2, [0, 0.02, -0.14], (34, 4), (56, 46), -4, 0, (-50, -50), (24, 24)),          # round the head in a wide arc
        k(0.86, 40, 44, 18, [0, 0.05, -0.44], (70, -6), (110, 68), 0, 0, (58, 58), (14, 14)),          # slams down, whole weight on the front leg
        k(1.15, 40, 44, 18, [0, 0.05, -0.44], (70, -6), (110, 68), 0, 0, (58, 58), (14, 14)),
        k(1.70, 12, 10, 8, [0, 0, -0.06])], hit=[0.80, 1.05]))
    out.append(seq("Demon_Swipe", [
        k(0.0, 12, 10, 8, [0, 0, -0.06]),
        k(0.40, 20, 78, 6, [0, 0.04, -0.10], (8, 8), (30, 30), 0, -50, (62, 24), (30, 90)),            # winds the right arm out and back, chest turned
        k(0.58, 20, 78, 10, [0, -0.08, -0.12], (22, -2), (40, 20), 0, 55, (62, 32), (30, 40)),         # backhand sweep across
        k(0.80, 12, 40, 10, [0, -0.06, -0.12], (22, -2), (40, 20), 0, 40, (62, 40), (30, 40)),
        k(1.40, 12, 10, 8, [0, 0, -0.06])], hit=[0.48, 0.72]))
    out.append(seq("Demon_Hit", [k(0.0, 12, 10, 8, [0, 0, -0.06]), k(0.12, 4, 4, -6, [0, 0.04, -0.04], (8, 8), (24, 24), -10), k(0.60, 12, 10, 8, [0, 0, -0.06])]))
    def fallen(t: float, pel: list, pelvis: float, pitch: float, head: float, a_l: tuple, a_r: tuple, l_l: tuple, l_r: tuple, turn: float = 0.0) -> dict:
        """A key of the fall: arms (fwd, down, elbow) and legs (fwd, knee, out, toe) as angles in the room, the pelvis pitched forward."""
        b = merge(arm("l", a_l[0], a_l[1], 0, a_l[2]), arm("r", a_r[0], a_r[1], 0, a_r[2]), leg("l", *l_l[:3], 0, l_l[3]), leg("r", *l_r[:3], 0, l_r[3]),
                  torso(pitch, 0, turn, head, 0, turn * 2), {"pelvis": [pelvis, 0, 0]})
        return {"t": t, "bones": b, "pelvis_offset": pel}
    # to its knees, over them, flat on its chest: the pelvis heights hold the lowest skin of both demons on the floor (VIS-18)
    out.append(seq("Demon_Death", [
        k(0.0, 12, 10, 8, [0, 0, -0.06]), k(0.45, 40, 30, -14, [0, 0.14, -0.14], (-4, 10), (36, 40), -14),
        fallen(0.95, [0, 0.0, -0.50], 6, 14, 26, (14, 70, 22), (6, 70, 26), (2, 84, 10, 48), (-4, 88, 10, 48)),
        fallen(1.35, [0, -0.26, -0.55], 42, 24, 6, (62, 60, 14), (-24, 60, 14), (16, 68, 10, 50), (8, 64, 10, 50)),
        fallen(1.70, [0, -0.44, -0.74], 84, 2, -4, (94, 20, -4), (-78, 40, -6), (6, -4, 10, 66), (16, 10, 18, 60), 16),
        fallen(2.0, [0, -0.44, -0.75], 84, 2, 0, (92, 20, -4), (-80, 40, -6), (6, -4, 10, 66), (16, 10, 18, 60), 18)]))
    return out


# ------------------------------------------------------------------------------------------------ BRIGAND: human combat
def brigand() -> list:
    out = []
    guard_l = arm("l", 46, 30, 0, 30)           # left hand forward and out to the side (P3-M: the torch must not pass through the head)
    guard_r = arm("r", 26, 56, 0, 70)

    def idle(ph: float) -> tuple:
        w = math.sin(TAU * ph)
        b = {}
        b.update(leg("l", 16, 20, 14))                 # a wide, sideways fighting stance: right foot back
        b.update(leg("r", -16, 22, 14))
        b.update(guard_l)
        b.update(guard_r)
        b = merge(b, torso(6 + 1.5 * w, 0, -18, 4, 0, 12), {"spine_01": [0, 0, 0]})
        return b, [0.0, 0.0, -0.10 + 0.008 * w]
    out.append(cycle("Brigand_Idle", 2.4, 8, idle))

    def walk(ph: float) -> tuple:
        b, pel = gait(ph, stride=22, knee=34, arm_swing=0, bob=0.03, pitch=7, twist=4, elbow=0, down=60, head=0, spread=10,
                      arms_fixed=(guard_l, guard_r))
        b = merge(b, {"spine_02": [0, 0, -14]})
        return b, [pel[0], 0.0, pel[2] - 0.08]
    out.append(cycle("Brigand_Walk", 1.1, 8, walk, steps=[0.1, 0.65]))

    def run(ph: float) -> tuple:
        sl = math.sin(TAU * ph)
        b, pel = gait(ph, stride=44, knee=84, arm_swing=0, bob=0.06, pitch=16, twist=14, elbow=0, down=70, head=-6, spread=6,
                      arms_fixed=(arm("l", -45 * sl, 76, 0, 78), arm("r", 40 * sl + 10, 70, 0, 72)))
        return b, pel
    out.append(cycle("Brigand_Run", 0.62, 8, run, steps=[0.04, 0.35]))

    def side(ph: float) -> tuple:
        # a circling sidestep to the left: legs cross and open
        sl = math.sin(TAU * ph)
        b = {}
        b.update(leg("l", 6 + 4 * sl, 28 + 12 * max(0, sl), 22 - 22 * max(0, -sl)))
        b.update(leg("r", -6 - 4 * sl, 28 + 12 * max(0, -sl), 22 - 22 * max(0, sl)))
        b.update(guard_l)
        b.update(guard_r)
        b = merge(b, torso(6, 3 * sl, -18, 4, 0, 12))
        return b, [0.05 * sl, 0.0, -0.10 - 0.02 * abs(sl)]
    out.append(cycle("Brigand_Sidestep", 0.9, 8, side, steps=[0.1, 0.5]))

    def k(t, ar, al, pitch, turn, pel, legf=(16, -16), kn=(20, 22), head=4, hhead=0):
        b = {}
        b.update(al)
        b.update(ar)
        b.update(leg("l", legf[0], kn[0], 14))
        b.update(leg("r", legf[1], kn[1], 14))
        b = merge(b, torso(pitch, 0, turn, head, 0, hhead))
        return {"t": t, "bones": b, "pelvis_offset": pel}
    out.append(seq("Brigand_Overhead", [
        k(0.0, guard_r, guard_l, 6, -18, [0, 0, -0.10]),
        k(0.42, arm("r", 168, 40, 0, 40), arm("l", -12, 56, 0, 40), -10, -30, [0, 0.08, -0.06], (6, -26), (14, 40)),     # club up behind the head
        k(0.58, arm("r", 58, 46, 0, 12), arm("l", 30, 56, 0, 60), 14, 12, [0, -0.12, -0.27], (44, -20), (76, 48), -29, -8),   # chops down from the knees, the face up under the brim
        k(0.80, arm("r", 48, 48, 0, 14), arm("l", 30, 56, 0, 60), 13, 8, [0, -0.11, -0.27], (44, -20), (76, 48), -27, -6),
        k(1.30, guard_r, guard_l, 6, -18, [0, 0, -0.10])], hit=[0.52, 0.72]))
    out.append(seq("Brigand_Thrust", [
        k(0.0, guard_r, guard_l, 6, -18, [0, 0, -0.10]),
        k(0.35, arm("r", 104, 0, 0, 96), arm("l", -12, 56, 0, 40), 2, -34, [0, 0.10, -0.14], (8, -26), (40, 36)),         # the weapon cocked high beside the head, the off hand low
        k(0.50, arm("r", 66, 14, 0, 6), arm("l", 20, 70, 0, 50), 14, 18, [0, -0.20, -0.12], (32, -22), (40, 20), 8),       # one long straight stab
        k(0.72, arm("r", 64, 16, 0, 8), arm("l", 20, 70, 0, 50), 14, 16, [0, -0.18, -0.12], (32, -22), (40, 20), 8),
        k(1.10, guard_r, guard_l, 6, -18, [0, 0, -0.10])], hit=[0.45, 0.62]))
    out.append(seq("Brigand_Block", [
        k(0.0, guard_r, guard_l, 6, -18, [0, 0, -0.10]),
        k(0.12, arm("r", 105, 40, 0, 120), arm("l", 100, 40, 0, 110), 14, -12, [0, 0.02, -0.16], (16, -14), (40, 36), 8),
        k(0.60, arm("r", 105, 40, 0, 120), arm("l", 100, 40, 0, 110), 14, -12, [0, 0.02, -0.16], (16, -14), (40, 36), 8)], loop=False))
    out.append(seq("Brigand_Hit", [k(0.0, guard_r, guard_l, 6, -18, [0, 0, -0.10]), k(0.10, arm("r", 0, 70, 0, 30), arm("l", 10, 70, 0, 30), -6, 12, [0, 0.06, -0.06], (6, -4), (20, 22), 16, 8),
                                   k(0.50, guard_r, guard_l, 6, -18, [0, 0, -0.10])]))
    out.append(seq("Brigand_Death", [
        k(0.0, guard_r, guard_l, 6, -18, [0, 0, -0.10]), k(0.25, arm("r", 0, 40, 0, 20), arm("l", 10, 40, 0, 20), -12, 10, [0, 0.12, -0.18], (0, -20), (46, 50), 18),
        k(0.70, arm("r", -10, 40, 0, 10), arm("l", -20, 40, 0, 10), -20, 0, [0, 0.45, -0.70], (-40, -60), (120, 130), 20), k(1.1, arm("r", -30, 30, 0, 6), arm("l", -30, 30, 0, 6), -30, 0, [0, 0.8, -0.86], (-80, -80), (80, 100), 10)]))
    return out


# ------------------------------------------------------------------------------------------------ REVIVED: stiff, arms forward, clumsy swipe
def revived() -> list:
    out = []
    reach_l = arm("l", 78, 50, 0, 6)
    reach_r = arm("r", 70, 54, 0, 4)

    def idle(ph: float) -> tuple:
        w = math.sin(TAU * ph)
        b = {}
        b.update(leg("l", 2, 3, 6))
        b.update(leg("r", -1, 3, 6))
        b.update(arm("l", 78 + 3 * w, 52, 0, 8))
        b.update(arm("r", 70 - 3 * w, 56, 0, 6))
        b = merge(b, torso(-3, 0, 2 * w, 10, 0, 3 * w))
        return b, [0.0, 0.0, 0.0]
    out.append(cycle("Revived_Idle", 4.0, 8, idle))

    def walk(ph: float) -> tuple:
        b, pel = gait(ph, stride=17, knee=8, arm_swing=0, bob=0.012, pitch=-4, twist=3, elbow=0, down=50, head=8, spread=5, foot_flat=0.8,
                      arms_fixed=(merge(reach_l, {"upperarm_l": [0, 0, 0]}), reach_r), left_scale=1.0)
        # stiff legs: no knee bend to speak of, the whole body rocks from hip to hip
        b = merge(b, {"pelvis": [0, 4 * math.sin(TAU * ph), 0]})
        return b, [pel[0] + 0.03 * math.sin(TAU * ph), 0.0, pel[2]]
    out.append(cycle("Revived_Walk", 1.9, 8, walk, steps=[0.2, 1.15]))

    def k(t, a_l, a_r, pitch, turn, pel, head=8, down=(50, 54), elbow=(6, 4)):
        b = {}
        b.update(arm("l", a_l, down[0], 0, elbow[0]))
        b.update(arm("r", a_r, down[1], 0, elbow[1]))
        b.update(leg("l", 4, 4, 6))
        b.update(leg("r", -3, 4, 6))
        b = merge(b, torso(pitch, 0, turn, head))
        return {"t": t, "bones": b, "pelvis_offset": pel}
    out.append(seq("Revived_Swipe", [
        k(0.0, 78, 70, -3, 0, [0, 0, 0]),
        k(0.70, 110, 100, -14, 8, [0, 0.03, 0], 0, (36, 40), (4, 4)),                                       # a slow, stiff raise of both arms, head back
        k(0.95, 30, 28, 14, -14, [0, -0.10, -0.03], 10, (90, 40), (10, 6)),                                # a clumsy chop down and across
        k(1.15, 30, 28, 14, -14, [0, -0.10, -0.03], 10, (90, 40), (10, 6)),
        k(1.90, 78, 70, -3, 0, [0, 0, 0])], hit=[0.88, 1.10]))
    out.append(seq("Revived_Hit", [k(0.0, 78, 70, -3, 0, [0, 0, 0]), k(0.15, 40, 30, -10, 12, [0, 0.05, 0], 14), k(0.9, 78, 70, -3, 0, [0, 0, 0])]))
    out.append(seq("Revived_Death", [
        k(0.0, 78, 70, -3, 0, [0, 0, 0]), k(0.45, 100, 100, -14, 0, [0, 0.22, -0.18], -4, (50, 50)), k(0.9, 130, 130, -26, 0, [0, 0.65, -0.60], -10, (40, 40)),
        k(1.5, 170, 170, -30, 0, [0, 1.0, -0.88], -12, (30, 30))]))
    return out


# ------------------------------------------------------------------------------------------------ the new enemies (P3-F wires them into the waves)
def straw_man() -> list:
    out = []
    t_l = arm("l", 0, 8, 0, 0)
    t_r = arm("r", 0, 8, 0, 0)               # arms out on the crossbar

    def pose(t, pitch=0.0, turn=0.0, head=0.0, hl=0.0, lf=(0, 0), kn=(4, 4), pel=(0, 0, 0), arms=0.0):
        b = {}
        b.update(arm("l", arms, 8, 0, 0))
        b.update(arm("r", arms, 8, 0, 0))
        b.update(leg("l", lf[0], kn[0], 4))
        b.update(leg("r", lf[1], kn[1], 4))
        b = merge(b, torso(pitch, 0, turn, head, hl, 0))
        return {"t": t, "bones": b, "pelvis_offset": list(pel)}
    # idle: frozen, then a snap and a tilt of the head: stepped-feeling poses with quick changes
    out.append(seq("Straw_Idle", [pose(0.0), pose(1.2), pose(1.25, 0, 0, 6, 14), pose(1.6, 0, 0, 6, 14), pose(1.64, 0, 8, 0, 0), pose(2.5, 0, 8, 0, 0),
                                  pose(2.54, 0, -6, 12, -10), pose(3.2, 0, -6, 12, -10), pose(3.26, 0, 0, 0, 0)], loop=True))
    out.append(seq("Straw_Walk", [pose(0.0, 4, 0, 0, 0, (14, -14), (12, 4)), pose(0.30, 4, 0, 0, 0, (14, -14), (12, 4)), pose(0.34, 4, 6, 8, 6, (-14, 14), (4, 12), (0, 0, -0.03)),
                                  pose(0.64, 4, 6, 8, 6, (-14, 14), (4, 12), (0, 0, -0.03)), pose(0.68, 4, 0, 0, 0, (14, -14), (12, 4))], loop=True, extra={"steps": [0.0, 0.34]}))
    out.append(seq("Straw_Attack", [pose(0.0), pose(0.30, -8, -20, 0, 0, (0, 0), (4, 4), (0, 0.04, 0), 10), pose(0.34, 20, 30, 10, 0, (14, -8), (14, 4), (0, -0.14, -0.04), -18),
                                    pose(0.62, 20, 30, 10, 0, (14, -8), (14, 4), (0, -0.14, -0.04), -18), pose(1.1, 0)], hit=[0.34, 0.6]))
    out.append(seq("Straw_Hit", [pose(0.0), pose(0.06, -10, 12, 16, 12), pose(0.30, -10, 12, 16, 12), pose(0.34, 0)]))
    out.append(seq("Straw_Death", [pose(0.0), pose(0.4, 6, 0, 10, 0, (0, 0), (30, 30), (0, 0, -0.2), 14), pose(0.9, 30, 0, 20, 0, (-20, -20), (110, 110), (0, -0.2, -0.78), 40),
                                   pose(1.4, 60, 0, 20, 0, (-70, -70), (130, 130), (0, -0.4, -0.95), 60)]))
    return out


def penitent(burden: bool = False, name: str = "Penitent") -> list:
    out = []
    pre = "Cross" if burden else "Penitent"
    bow = 18 if not burden else 30

    def stance(t, pitch=bow, head=14, turn=0.0, ar=(0, 0), pel=(0, 0, -0.03), lf=(4, -3), kn=(10, 14), elbow=(20, 20), down=(80, 80)):
        b = {}
        b.update(arm("l", ar[0], down[0], 0, elbow[0]))
        b.update(arm("r", ar[1], down[1], 0, elbow[1]))
        b.update(leg("l", lf[0], kn[0], 8))
        b.update(leg("r", lf[1], kn[1], 8))
        b = merge(b, torso(pitch, 0, turn, head))
        return {"t": t, "bones": b, "pelvis_offset": list(pel)}

    def idle(ph: float) -> tuple:
        w = math.sin(TAU * ph)
        k = stance(0, bow + 3 * w, 16 + 4 * w, 3 * w, (6 * w, -6 * w))
        return k["bones"], k["pelvis_offset"]
    out.append(cycle(f"{pre}_Idle", 3.0, 8, idle))

    def walk(ph: float) -> tuple:
        b, pel = gait(ph, stride=(14 if burden else 18), knee=(26 if burden else 30), arm_swing=(6 if burden else 12), bob=0.03, pitch=bow, twist=5, sway=0.03, elbow=22, down=80,
                      head=14, spread=8)
        return b, [pel[0], 0.0, pel[2] - 0.04]
    out.append(cycle(f"{pre}_Walk", 1.9 if burden else 1.6, 8, walk, steps=[0.1, 0.95]))
    if burden:
        out.append(seq("Cross_Attack", [
            stance(0.0), stance(0.55, 14, 0, -10, (-20, -20), (0, 0.05, -0.12), (-4, 6), (50, 30)),
            stance(0.80, 48, 20, 8, (70, 70), (0, -0.30, -0.20), (30, -8), (50, 26), (30, 30), (50, 50)),                # throws the cross's weight forward: a shoulder-barge
            stance(1.0, 48, 20, 8, (70, 70), (0, -0.30, -0.20), (30, -8), (50, 26), (30, 30), (50, 50)), stance(1.7)], hit=[0.72, 1.0]))
    else:
        out.append(seq("Penitent_Attack", [
            stance(0.0), stance(0.40, 8, -4, -26, (10, 150), (0, 0.04, -0.06), (0, 8), (16, 12), (20, 20), (80, 30)),                 # lash arm over the shoulder
            stance(0.56, 36, 10, 20, (30, 60), (0, -0.12, -0.12), (16, -8), (30, 20), (20, 20), (80, 60)), stance(0.90, 36, 10, 20, (30, 60), (0, -0.12, -0.12), (16, -8), (30, 20)),
            stance(1.5)], hit=[0.50, 0.75]))
    out.append(seq(f"{pre}_Hit", [stance(0.0), stance(0.10, 4, 4, 8, (-10, -10), (0, 0.04, -0.05)), stance(0.6)]))
    out.append(seq(f"{pre}_Death", [stance(0.0), stance(0.5, 30, 20, 0, (20, 20), (0, -0.1, -0.35), (-60, -20), (100, 120)),
                                    stance(1.1, 54, 30, 0, (50, 50), (0, -0.3, -0.78), (-80, -70), (130, 130)), stance(1.7, 60, 30, 0, (70, 70), (0, -0.4, -0.88), (-80, -80), (130, 130))]))
    return out


def sister() -> list:
    out = []
    clasp_l = arm("l", 40, 58, 0, 100)
    clasp_r = arm("r", 40, 58, 0, 100)

    def stance(t, pitch=-2, head=0, turn=0.0, al=None, ar=None, pel=(0, 0, 0), lf=(2, -2), kn=(3, 3)):
        b = {}
        b.update(al or clasp_l)
        b.update(ar or clasp_r)
        b.update(leg("l", lf[0], kn[0], 3))
        b.update(leg("r", lf[1], kn[1], 3))
        b = merge(b, torso(pitch, 0, turn, head))
        return {"t": t, "bones": b, "pelvis_offset": list(pel)}

    def idle(ph: float) -> tuple:
        w = math.sin(TAU * ph)
        k = stance(0, -2, 8 * w, 3 * w, None, None, (0.0, 0.0, 0.004 * w))
        return k["bones"], k["pelvis_offset"]
    out.append(cycle("Sister_Idle", 6.0, 8, idle))

    def glide(ph: float) -> tuple:
        b, pel = gait(ph, stride=11, knee=14, arm_swing=0, bob=0.004, pitch=-2, twist=2, elbow=0, down=60, head=2, spread=2, foot_flat=1.0, arms_fixed=(clasp_l, clasp_r))
        return b, [0.0, 0.0, pel[2] * 0.3]
    out.append(cycle("Sister_Walk", 1.8, 8, glide, steps=[0.2, 1.1]))
    out.append(seq("Sister_Attack", [
        stance(0.0), stance(0.50, -8, -10, 0, arm("l", 70, 20, 0, 20), arm("r", 70, 20, 0, 20), (0, 0.02, 0.01)),               # arms spread wide, fingers open
        stance(0.70, 14, 8, 0, arm("l", 110, 40, 0, 10), arm("r", 110, 40, 0, 10), (0, -0.16, -0.04), (14, -6), (10, 14)),      # a long reach and rake
        stance(0.95, 14, 8, 0, arm("l", 70, 60, 0, 40), arm("r", 70, 60, 0, 40), (0, -0.12, -0.04), (14, -6), (10, 14)), stance(1.6)], hit=[0.64, 0.9]))
    out.append(seq("Sister_Hit", [stance(0.0), stance(0.12, -8, -12, 6, None, None, (0, 0.03, 0)), stance(0.9)]))
    out.append(seq("Sister_Death", [stance(0.0), stance(0.7, 4, 14, 0, arm("l", 20, 60, 0, 60), arm("r", 20, 60, 0, 60), (0, 0, -0.35), (-60, -60), (110, 110)),
                                    stance(1.6, 24, 30, 0, arm("l", 30, 60, 0, 50), arm("r", 30, 60, 0, 50), (0, -0.1, -0.78), (-80, -80), (130, 130))]))
    return out


def thrall() -> list:
    out = []

    def stance(t, pitch=18, head=24, turn=0.0, ar=(0, 0), pel=(0, 0, -0.02), lf=(3, -3), kn=(8, 10), roll=0.0):
        b = {}
        b.update(arm("l", ar[0], 84, 0, 8))
        b.update(arm("r", ar[1], 84, 0, 8))
        b.update(leg("l", lf[0], kn[0], 5))
        b.update(leg("r", lf[1], kn[1], 5))
        b = merge(b, torso(pitch, roll, turn, head, roll * 1.5, 0))
        return {"t": t, "bones": b, "pelvis_offset": list(pel)}

    def idle(ph: float) -> tuple:
        w = math.sin(TAU * ph)
        k = stance(0, 14 + 3 * w, 24 + 6 * w, 2 * w, (4 * w, -4 * w), (0.02 * w, 0, -0.02), roll=4 * w)
        return k["bones"], k["pelvis_offset"]
    out.append(cycle("Thrall_Idle", 3.4, 8, idle))

    def walk(ph: float) -> tuple:
        sl = math.sin(TAU * ph)
        b, pel = gait(ph, stride=13, knee=22, arm_swing=14, bob=0.02, pitch=14, twist=4, sway=0.04, elbow=10, down=84, head=22, lean=5, spread=6,
                      extra={"Head": [0, 14 * sl, 6 * sl]})
        return b, pel
    out.append(cycle("Thrall_Walk", 1.8, 8, walk, steps=[0.1, 1.0]))
    out.append(seq("Thrall_Attack", [stance(0.0), stance(0.45, 8, 10, -16, (-10, 70), (0, 0.04, -0.04)), stance(0.70, 26, 12, 20, (80, -10), (0, -0.12, -0.06), (12, -4)),
                                     stance(0.95, 26, 12, 20, (60, 0), (0, -0.1, -0.06), (12, -4)), stance(1.6)], hit=[0.62, 0.9]))
    out.append(seq("Thrall_Hit", [stance(0.0), stance(0.14, 6, 40, 10, (-10, -6), (0, 0.03, -0.04)), stance(0.8)]))
    out.append(seq("Thrall_Death", [stance(0.0), stance(0.5, 22, 30, 0, (10, 10), (0, -0.05, -0.32), (-50, -50), (100, 110)),
                                    stance(1.2, 50, 40, 0, (30, 30), (0, -0.2, -0.82), (-80, -80), (130, 130)), stance(1.8, 60, 40, 0, (40, 40), (0, -0.3, -0.9), (-80, -80), (130, 130))]))
    return out


SETS = {"struck": struck, "shade": shade, "demon": demon, "brigand": brigand, "revived": revived, "straw_man": straw_man, "penitent": lambda: penitent(False),
        "cross_bearer": lambda: penitent(True), "sister": sister, "thrall": thrall}
