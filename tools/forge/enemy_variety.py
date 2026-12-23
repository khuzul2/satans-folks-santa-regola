"""P3-M: distinct walks and attacks per enemy type (plain Python, imported by enemy_poses.py, which swaps these in over the P3-E clips).

The human: "the models and animations of the enemies are all very similar". The silhouette test at 20 m said struck, brigand, revived, penitent and thrall
read as one thin man. Every function here takes the P3-E clip list of its set (`base`) and replaces or adds clips by name; Hit and Death clips stay.
Same pose language as enemy_poses.py (degrees, character axes, arm(fwd, down, elbow), leg(fwd, knee), torso(pitch, lean, turn, head)).
Attack clips carry their own hit window; the archetype's attack def keeps its windup_s (the tell) and the clip plays at the speed that lands hit_start there.
"""
from __future__ import annotations

import math

from enemy_poses import ARM_OUT_SCALE, TAU, arm, cycle, gait, leg, merge, seq, torso


def pz(t: float, al: tuple = (0, 88, 10), ar: tuple = (0, 88, 10), pitch: float = 0.0, lean: float = 0.0, turn: float = 0.0, head: float = 0.0, hlean: float = 0.0,
       hturn: float = 0.0, pel: tuple = (0, 0, 0), lf: tuple = (0, 0), kn: tuple = (10, 10), out: float = 8.0, pturn: float = 0.0, extra: dict | None = None) -> dict:
    """One key: al / ar = (forward swing, down angle, elbow flex) of the left / right arm."""
    b: dict = {}
    b.update(arm("l", al[0], al[1], 0.0, al[2]))
    b.update(arm("r", ar[0], ar[1], 0.0, ar[2]))
    b.update(leg("l", lf[0], kn[0], out))
    b.update(leg("r", lf[1], kn[1], out))
    b = merge(b, torso(pitch, lean, turn, head, hlean, hturn, pelvis_turn=pturn))
    if extra:
        b = merge(b, extra)
    return {"t": t, "bones": b, "pelvis_offset": list(pel)}


def put(base: list, new: list) -> list:
    """base with every clip of `new` replacing the clip of the same name, or appended."""
    out = list(base)
    names = [c["clip"] for c in out]
    for c in new:
        if c["clip"] in names:
            out[names.index(c["clip"])] = c
        else:
            out.append(c)
    return out


def warp(ph: float, amount: float) -> float:
    """A lurching phase: fast, then slow, still closing the loop."""
    return ph + amount * math.sin(TAU * ph)


def crouch(l: float = 14.0, k: float = 22.0) -> dict:
    """Bent knees on top of a gait: thighs forward, calves back, feet level."""
    return {"thigh_l": [-l, 0, 0], "thigh_r": [-l, 0, 0], "calf_l": [k, 0, 0], "calf_r": [k, 0, 0], "foot_l": [l - k, 0, 0], "foot_r": [l - k, 0, 0]}


# P3-W: an enemy strikes from about a metre of the player's eyes (1.6 m up), and nothing of it may come within 0.41 m of them. So an arm that goes up
# or comes down passes WIDE (the `down` angle of `arm`: 45 degrees out to the side), a blow lands at the chest or the belly, and the body drops into
# it instead of travelling forward.
WIDE: float = -50.0


def side(deg: float) -> float:
    """The `down` angle of `arm` for an arm that really stands `deg` below the horizontal at the side (negative = above it), whatever ARM_OUT_SCALE does."""
    return 90.0 - (90.0 - deg) / ARM_OUT_SCALE


def forearm_r(up: float, across: float) -> dict:
    """Extra turn of the right forearm: raised in the plane of the shoulders, or swung in front of the body to the character's left."""
    return {"lowerarm_r": [0.0, up, across]}


# ------------------------------------------------------------------------------------------------ STRUCK
def struck(base: list) -> list:
    out = []
    hang = (8, 90, 10)

    def idle(ph: float) -> tuple:
        w = math.sin(TAU * ph)
        w2 = math.sin(TAU * 2 * ph + 1.0)
        k = pz(0, (6 + 5 * w2, 90, 8), (10 - 4 * w, 90, 10), 36 + 3 * w, 4 * w, 5 * w2, 16 + 6 * w2, 10 * math.sin(TAU * 3 * ph), -6 * w, (0.02 * w, 0, -0.12), (22, 14), (46, 40), 8)
        return k["bones"], k["pelvis_offset"]
    out.append(cycle("Struck_Idle", 3.6, 8, idle))

    def walk(ph: float) -> tuple:
        # a hunched lurch: knees always bent, arms dangling to the knees, shoulders heaving, the left leg dragging, 1.4x the old rate
        p = warp(ph, 0.10)
        sl = math.sin(TAU * p)
        b, pel = gait(p, stride=24, knee=44, arm_swing=0, bob=0.06, pitch=40, twist=12, sway=0.06, elbow=10, down=90, head=14, lean=7, left_scale=0.7, drag_l=6,
                      spread=8, arms_fixed=(arm("l", 14 - 12 * sl, 90, 0, 10), arm("r", 10 + 12 * sl, 90, 0, 12)), extra=merge(crouch(18, 30), {"Head": [0, 8 * sl, -6 * sl]}))
        return b, [pel[0], 0.0, pel[2] - 0.10]
    out.append(cycle("Struck_Walk", 1.07, 8, walk, steps=[0.08, 0.6]))

    def heavy(ph: float) -> tuple:
        sl = math.sin(TAU * ph)
        b, pel = gait(ph, stride=20, knee=30, arm_swing=0, bob=0.07, pitch=30, twist=8, sway=0.05, elbow=8, down=90, head=10, lean=4, spread=10,
                      arms_fixed=(arm("l", 8 + 6 * sl, 90, 0, 8), arm("r", 8 - 6 * sl, 90, 0, 8)), extra=merge(crouch(10, 16), {"Head": [0, 5 * sl, 0]}))
        return b, [pel[0], 0.0, pel[2] - 0.07]
    out.append(cycle("Struck_Heavy_Walk", 1.9, 8, heavy, steps=[0.12, 1.07]))

    # struck: still bent and dragging, one long arm goes up wide to head height with the face lifted, then rakes across the chest from its right to its left,
    # the forearm in front of the body; the other arm hangs all through. The game's hit window is 0.28 to 0.58 (arch_struck.tres).
    out.append(seq("Struck_Flail", [
        pz(0.0, hang, hang, 36, 0, 0, 16, pel=(0, 0, -0.12), lf=(22, 14), kn=(46, 40)),
        pz(0.10, (11, 87, 13), (31, side(43), 24), 30, -5, -10, -4, hturn=7, pel=(0, 0.03, -0.13), lf=(24, 11), kn=(50, 43), extra=forearm_r(28, 13)),      # an even raise, no snap
        pz(0.20, (14, 84, 16), (60, side(-16), 40), 25, -9, -20, -24, hturn=15, pel=(0, 0.06, -0.14), lf=(26, 8), kn=(54, 46), extra=forearm_r(60, 30)),    # the raised claw
        pz(0.30, (18, 84, 18), (58, side(-8), 34), 26, -7, -15, -25, hturn=11, pel=(0, 0.02, -0.17), lf=(28, 2), kn=(58, 46), extra=forearm_r(46, 30)),
        pz(0.40, (32, 84, 24), (50, side(52), 12), 30, 4, 12, -28, hturn=-8, pel=(0, -0.02, -0.22), lf=(34, -10), kn=(66, 44), extra=forearm_r(10, 56)),    # the rake
        pz(0.50, (38, 82, 24), (50, side(60), 24), 31, 8, 28, -28, hturn=-22, pel=(0, -0.04, -0.23), lf=(34, -10), kn=(66, 44), extra=forearm_r(-6, 98)),
        pz(0.85, (28, 84, 20), (32, side(78), 22), 33, 4, 22, -14, hturn=-16, pel=(0, -0.04, -0.20), lf=(32, -8), kn=(62, 44), extra=forearm_r(-4, 62)),
        pz(1.40, hang, hang, 36, 0, 0, 16, pel=(0, 0, -0.12), lf=(22, 14), kn=(46, 40))], hit=[0.4, 0.85]))

    # elite (the Bloom): a chain sweep, a two-handed slam, a head-first bite
    sw0 = pz(0.0, hang, hang, 30, 0, 0, 10, pel=(0, 0, -0.08), lf=(14, 8), kn=(30, 26))
    out.append(seq("Struck_Chain", [
        sw0,
        pz(0.25, (10, 74, 24), (62, 20, 36), 18, 0, -18, 6, pel=(0, 0.05, -0.07), lf=(15, 5), kn=(31, 26)),  # the sword goes up at the side
        pz(0.50, (14, 70, 30), (122, 10, 44), 8, 0, -34, 2, pel=(0, 0.10, -0.06), lf=(16, 2), kn=(32, 26)),  # hauled up over the right shoulder, the chain hanging
        pz(0.58, (14, 70, 30), (122, 4, 44), 10, 0, -32, 2, pel=(0, 0.09, -0.06), lf=(16, 2), kn=(32, 26)),
        pz(0.71, (6, 70, 26), (76, WIDE, 34), 18, 0, -4, 0, pel=(0, 0.03, -0.10), lf=(21, -3), kn=(36, 25)),  # it falls, round the outside of the shoulder
        pz(0.82, (0, 70, 24), (6, 56, 14), 28, 0, 26, -4, pel=(0, -0.05, -0.14), lf=(26, -8), kn=(40, 24)),  # low across the body to the left hip
        pz(1.00, (-6, 70, 24), (10, 58, 24), 30, 0, 30, -4, pel=(0, -0.05, -0.14), lf=(26, -8), kn=(40, 24)),
        pz(1.50, hang, hang, 30, 0, 0, 10, pel=(0, 0, -0.08), lf=(14, 8), kn=(30, 26))], hit=[0.8, 1.0]))
    out.append(seq("Struck_Slam", [
        sw0,
        pz(0.26, (84, WIDE, 20), (88, WIDE, 20), 10, 0, 0, 0, pel=(0, 0.06, -0.04), lf=(10, 5), kn=(20, 18)),               # the arms go up at the sides, not through the player's eyes
        pz(0.55, (165, 40, 10), (170, 40, 10), -8, 0, 0, -10, pel=(0, 0.10, 0.0), lf=(6, 2), kn=(10, 10)),                  # both fists up over the head, back arched
        pz(0.90, (165, 40, 10), (170, 40, 10), -12, 0, 0, -14, pel=(0, 0.12, 0.02), lf=(6, 2), kn=(10, 10)),
        pz(0.94, (132, 10, 20), (136, 10, 20), 10, 0, 0, -8, pel=(0, 0.04, -0.07), lf=(24, -1), kn=(37, 31)),              # the body starts down before the arms do
        pz(1.03, (36, 60, 20), (40, 60, 20), 50, 0, 0, 8, pel=(0, -0.12, -0.28), lf=(52, -6), kn=(84, 64)),                  # falls on it
        pz(1.25, (36, 60, 20), (40, 60, 20), 50, 0, 0, 8, pel=(0, -0.12, -0.28), lf=(52, -6), kn=(84, 64)),
        pz(1.90, hang, hang, 30, 0, 0, 10, pel=(0, 0, -0.08), lf=(14, 8), kn=(30, 26))], hit=[0.9, 1.12]))
    out.append(seq("Struck_Bite", [
        sw0,
        pz(0.16, (-10, 74, 20), (46, 10, 44), 16, 0, -8, 0, pel=(0, 0.07, -0.06), lf=(12, 6), kn=(27, 23)),  # the sword goes up at the side
        pz(0.32, (-20, 70, 20), (100, 10, 66), 4, 0, -14, -10, pel=(0, 0.12, -0.04), lf=(10, 4), kn=(24, 20)),  # rears back, head up, the weapon cocked high
        pz(0.50, (34, 40, 40), (20, 10, 30), 48, 0, 0, -42, pel=(0, -0.06, -0.32), lf=(56, -6), kn=(94, 70)),  # head and shoulders thrown at the throat, the arm hacks down
        pz(0.66, (34, 40, 40), (16, 20, 30), 50, 0, 0, -44, pel=(0, -0.07, -0.32), lf=(56, -6), kn=(94, 70)),
        pz(1.10, hang, hang, 30, 0, 0, 10, pel=(0, 0, -0.08), lf=(14, 8), kn=(30, 26))], hit=[0.5, 0.66]))
    return put(base, out)


# ------------------------------------------------------------------------------------------------ BRIGAND
def brigand(base: list) -> list:
    out = []
    g_l = arm("l", 46, 30, 0, 30)               # the torch / shield arm, forearm up
    g_r = arm("r", 26, 56, 0, 70)

    def k(t, al, ar, pitch, turn, pel, lf=(16, -16), kn=(20, 22), head=4, extra=None):
        b = {}
        b.update(arm("l", *al[:2], 0, al[2]))
        b.update(arm("r", *ar[:2], 0, ar[2]))
        b.update(leg("l", lf[0], kn[0], 14))
        b.update(leg("r", lf[1], kn[1], 14))
        b = merge(b, torso(pitch, 0, turn, head))
        if extra:
            b = merge(b, extra)
        return {"t": t, "bones": b, "pelvis_offset": pel}
    guard = k(0.0, (46, 30, 30), (26, 56, 70), 6, -18, [0, 0, -0.10])

    def walk(ph: float) -> tuple:
        # a swaggering, wide-legged tramp: shield arm up, the weapon arm swinging loose, shoulders rolling
        sl = math.sin(TAU * ph)
        b, pel = gait(ph, stride=24, knee=42, arm_swing=0, bob=0.05, pitch=8, twist=8, sway=0.04, elbow=0, down=60, head=0, spread=14,
                      arms_fixed=(arm("l", 46 + 6 * math.cos(TAU * 2 * ph), 30, 0, 30), arm("r", 22 + 26 * sl, 60, 0, 40 + 20 * max(0, -sl))))
        b = merge(b, {"spine_02": [0, 6 * sl, -14]})
        return b, [pel[0], 0.0, pel[2] - 0.10]
    out.append(cycle("Brigand_Walk", 1.1, 8, walk, steps=[0.1, 0.65]))

    out.append(seq("Brigand_Sweep", [
        guard,
        k(0.30, (-22, 50, 40), (128, 0, 60), 0, -40, [0, 0.08, -0.10], (8, -24), (34, 38), 4),  # the club goes up over the right shoulder, the torch hand hangs back low
        k(0.45, (0, 50, 45), (78, -10, 30), 10, 2, [0, -0.10, -0.13], (24, -22), (44, 30), 6),  # the sweep begins
        k(0.58, (20, 50, 50), (6, 58, 10), 12, 50, [0, -0.14, -0.14], (28, -22), (44, 30), 8),  # down across the front, the whole body behind it
        k(0.90, (36, 38, 40), (20, 60, 40), 6, 20, [0, -0.08, -0.10], (22, -18), (30, 26), 4),
        k(1.40, (46, 30, 30), (26, 56, 70), 6, -18, [0, 0, -0.10])], hit=[0.45, 0.62]))

    out.append(seq("Brigand_Bash", [
        guard,
        k(0.28, (-20, 52, 108), (40, 60, 60), 4, -34, [0, 0.12, -0.18], (8, -24), (40, 40), 0),              # crouches, shield drawn back behind the shoulder
        k(0.50, (92, 74, 70), (44, 60, 60), 22, 26, [0, -0.32, -0.14], (36, -22), (54, 26), 10),             # the shield and the whole shoulder drive in
        k(0.66, (96, 76, 66), (44, 60, 60), 24, 30, [0, -0.34, -0.14], (36, -22), (54, 26), 10),
        k(1.20, (46, 30, 30), (26, 56, 70), 6, -18, [0, 0, -0.10])], hit=[0.5, 0.64]))

    # the elite captain: an upright stride, a two-handed diagonal cleave, a two-handed hew from a high hold
    def stride(ph: float) -> tuple:
        sl = math.sin(TAU * ph)
        b, pel = gait(ph, stride=22, knee=28, arm_swing=0, bob=0.022, pitch=-2, twist=5, sway=0.02, elbow=0, down=60, head=-2, spread=7,
                      arms_fixed=(arm("l", 30 + 14 * sl, 70, 0, 24), arm("r", 40 - 14 * sl, 56, 0, 70)))
        return b, pel
    out.append(cycle("Brigand_Stride", 1.5, 8, stride, steps=[0.12, 0.87]))
    two = (150, 42, 30)
    out.append(seq("Brigand_Cleave", [
        guard,
        k(0.55, (146, 42, 40), (160, 40, 30), -6, -48, [0, 0.10, -0.08], (6, -22), (20, 34), -4),            # both hands high behind the right ear
        k(0.80, (146, 42, 40), (160, 40, 30), -8, -52, [0, 0.12, -0.06], (6, -22), (20, 34), -6),
        k(1.00, (54, 50, 40), (14, 48, 26), 34, 52, [0, -0.16, -0.22], (34, -20), (56, 30), 14),             # chops down across to the left hip
        k(1.14, (54, 50, 40), (12, 48, 26), 34, 54, [0, -0.16, -0.22], (34, -20), (56, 30), 14),
        k(1.70, (46, 30, 30), (26, 56, 70), 6, -18, [0, 0, -0.10])], hit=[0.8, 0.98]))
    out.append(seq("Brigand_Hew", [
        guard,
        k(0.60, (170, 40, 20), (174, 40, 20), -22, 0, [0, 0.14, 0.0], (4, 4), (10, 10), -14),                # up on the toes, the whole weapon straight up
        k(0.88, (170, 40, 20), (174, 40, 20), -24, 0, [0, 0.16, 0.02], (4, 4), (10, 10), -16),
        k(0.945, (100, WIDE, 16), (104, WIDE, 16), 12, 0, [0, -0.02, -0.12], (18, -5), (36, 20), 0),          # a wide arc, past the player's head on both sides
        k(1.00, (24, 56, 12), (30, 54, 12), 50, 0, [0, -0.24, -0.30], (36, -16), (66, 30), 18),
        k(1.30, (24, 56, 12), (30, 54, 12), 50, 0, [0, -0.24, -0.30], (36, -16), (66, 30), 18),
        k(1.90, (46, 30, 30), (26, 56, 70), 6, -18, [0, 0, -0.10])], hit=[0.9, 1.12]))
    return put(base, out)


# ------------------------------------------------------------------------------------------------ REVIVED
def revived(base: list) -> list:
    out = []
    reach = ((78, 52, 6), (70, 56, 4))

    def walk(ph: float) -> tuple:
        # the dead lean from the ankles and catch themselves: stiff knees, a rolling pelvis, the head lolling, the arms reaching
        sl = math.sin(TAU * ph)
        b, pel = gait(ph, stride=18, knee=8, arm_swing=0, bob=0.015, pitch=10, twist=4, elbow=0, down=50, head=14, spread=6, foot_flat=0.8,
                      arms_fixed=(arm("l", 84 + 8 * sl, 50, 0, 6), arm("r", 74 - 8 * sl, 54, 0, 4)))
        b = merge(b, {"pelvis": [0, 6 * sl, 0], "Head": [0, 16 * math.sin(TAU * ph + 0.8), 10 * sl]})
        return b, [pel[0] + 0.04 * sl, 0.0, pel[2]]
    out.append(cycle("Revived_Walk", 1.9, 8, walk, steps=[0.2, 1.15]))

    def k(t, al, ar, pitch, turn, pel, head=8, lf=(4, -3), kn=(4, 4), lean=0.0, extra=None):
        return pz(t, al, ar, pitch, lean, turn, head, 0, 0, pel, lf, kn, 6, 0, extra)
    r0 = k(0.0, reach[0], reach[1], 2, 0, [0, 0, 0])
    # the dead fall on you: gather back, then the whole stiff body tips forward from the ankles, hands clutching
    out.append(seq("Revived_Swipe", [
        r0,
        k(0.70, (110, 40, 4), (104, 40, 4), -14, 0, [0, 0.05, 0], -6),
        k(0.88, (96, 56, 6), (92, 56, 6), 14, 0, [0, -0.12, -0.04], 14),
        k(1.00, (104, 50, 8), (100, 50, 8), 46, 0, [0, -0.40, -0.12], 30, (10, -4), (6, 4)),
        k(1.14, (104, 50, 8), (100, 50, 8), 48, 0, [0, -0.42, -0.14], 32, (10, -4), (6, 4)),
        k(1.95, reach[0], reach[1], 2, 0, [0, 0, 0])], hit=[0.88, 1.10]))

    def glide(ph: float) -> tuple:
        sl = math.sin(TAU * ph)
        b, pel = gait(ph, stride=12, knee=6, arm_swing=0, bob=0.006, pitch=0, twist=2, elbow=0, down=60, head=-4, spread=3,
                      arms_fixed=(arm("l", 62, 56, 0, 50), arm("r", 6, 88, 0, 14)))
        return b, [0.0, 0.0, pel[2] * 0.4]
    out.append(cycle("Revived_Glide", 2.0, 8, glide, steps=[0.2, 1.2]))
    c0 = k(0.0, (62, 56, 50), (6, 88, 14), 0, 0, [0, 0, 0], -4)
    out.append(seq("Revived_Bless", [
        c0,
        k(0.55, (80, 40, 10), (80, 40, 10), -4, 46, [0, 0.04, 0], -6),
        k(0.80, (84, 40, 8), (84, 40, 8), 6, 20, [0, -0.08, -0.02], 0),
        k(0.98, (86, 40, 8), (86, 40, 8), 10, -52, [0, -0.14, -0.04], 6),                                  # both arms sweep wide across the front
        k(1.10, (86, 40, 8), (86, 40, 8), 10, -56, [0, -0.14, -0.04], 6),
        k(1.70, (62, 56, 50), (6, 88, 14), 0, 0, [0, 0, 0], -4)], hit=[0.8, 0.98]))
    out.append(seq("Revived_Smite", [
        c0,
        k(0.60, (50, 56, 30), (172, 40, 10), -14, 0, [0, 0.06, 0], -8),
        k(0.88, (50, 56, 30), (176, 40, 10), -18, 0, [0, 0.08, 0.02], -10),
        k(1.02, (60, 56, 30), (28, 56, 12), 34, 0, [0, -0.22, -0.10], 18, (14, -6)),                       # the arm comes down like a hammer
        k(1.30, (60, 56, 30), (28, 56, 12), 34, 0, [0, -0.22, -0.10], 18, (14, -6)),
        k(1.90, (62, 56, 50), (6, 88, 14), 0, 0, [0, 0, 0], -4)], hit=[0.9, 1.12]))
    out.append(seq("Revived_Shove", [
        c0,
        k(0.30, (40, 56, 110), (40, 56, 110), -8, 0, [0, 0.06, 0], -6),
        k(0.50, (92, 56, 6), (92, 56, 6), 14, 0, [0, -0.24, -0.04], 4),
        k(0.66, (96, 56, 4), (96, 56, 4), 16, 0, [0, -0.26, -0.04], 4),
        k(1.20, (62, 56, 50), (6, 88, 14), 0, 0, [0, 0, 0], -4)], hit=[0.5, 0.64]))
    return put(base, out)


# ------------------------------------------------------------------------------------------------ THRALL: wrists bound behind the back
BOUND_L = arm("l", -40, 100, 0, 8)
BOUND_R = arm("r", -40, 100, 0, 8)


def thrall(base: list) -> list:
    out = []

    def st(t, pitch=14, head=30, turn=0.0, pel=(0, 0, -0.03), lf=(2, -2), kn=(12, 14), roll=0.0, extra=None):
        b = {}
        b.update(BOUND_L)
        b.update(BOUND_R)
        b.update(leg("l", lf[0], kn[0], 5))
        b.update(leg("r", lf[1], kn[1], 5))
        b = merge(b, torso(pitch, roll, turn, head, roll * 1.5, 0))
        if extra:
            b = merge(b, extra)
        return {"t": t, "bones": b, "pelvis_offset": list(pel)}

    def idle(ph: float) -> tuple:
        w = math.sin(TAU * ph)
        k = st(0, 12 + 3 * w, 30 + 6 * w, 2 * w, (0.02 * w, 0, -0.03), roll=4 * w)
        return k["bones"], k["pelvis_offset"]
    out.append(cycle("Thrall_Idle", 3.4, 8, idle))

    def walk(ph: float) -> tuple:
        # a shuffle: short steps, feet barely lifted, the shoulders swaying, the head hanging, the arms held back by the cord
        sl = math.sin(TAU * ph)
        b, pel = gait(ph, stride=8, knee=10, arm_swing=0, bob=0.012, pitch=14, twist=3, sway=0.05, elbow=0, down=100, head=32, lean=7, spread=4, foot_flat=0.7,
                      arms_fixed=(BOUND_L, BOUND_R), extra={"Head": [0, 12 * sl, 6 * sl]})
        return b, pel
    out.append(cycle("Thrall_Walk", 2.0, 8, walk, steps=[0.12, 1.12]))

    # no hands to lift: the head and shoulders are thrown at the target
    out.append(seq("Thrall_Attack", [
        st(0.0),
        st(0.20, 4, 0, -10, (0, 0.06, -0.04), (-4, 6), (10, 14)),
        st(0.30, 54, 36, 14, (0, -0.36, -0.10), (22, -10), (30, 14)),
        st(0.46, 56, 38, 18, (0, -0.38, -0.10), (22, -10), (30, 14)),
        st(1.30)], hit=[0.3, 0.45]))
    return put(base, out)


# ------------------------------------------------------------------------------------------------ PENITENT and CROSS BEARER
def penitent(base: list, burden: bool = False) -> list:
    pre = "Cross" if burden else "Penitent"
    bow = 34 if burden else 24
    out = []

    def st(t, pitch=bow, head=14, turn=0.0, ar=(0, 88, 20), al=(0, 88, 20), pel=(0, 0, -0.04), lf=(4, -3), kn=(14, 16), lean=0.0, out_=8, extra=None):
        return pz(t, al, ar, pitch, lean, turn, head, 0, 0, pel, lf, kn, out_, 0, extra)

    def walk(ph: float) -> tuple:
        # the left foot drags: it swings short and slides, the right leg takes the weight with a heave of the hip
        sl = math.sin(TAU * ph)
        cl = math.cos(TAU * ph)
        b, pel = gait(ph, stride=(12 if burden else 20), knee=(20 if burden else 30), arm_swing=0, bob=0.045, pitch=bow, twist=6, sway=0.06, elbow=20, down=88, head=16, lean=6,
                      left_scale=0.45, drag_l=(10 if burden else 14), spread=8, arms_fixed=(arm("l", 6 + 8 * sl, 88, 0, 18), arm("r", 4 - 8 * sl, 88, 0, 24)),
                      extra=merge(crouch(8, 10), {"Head": [0, 6 * sl, 0]}))
        return b, [pel[0] + 0.02 * cl, 0.0, pel[2] - 0.06]
    out.append(cycle(f"{pre}_Walk", 2.2 if burden else 1.9, 8, walk, steps=[0.12, 1.07]))
    if burden:
        r0 = st(0.0)
        # the cross is a bat: wound back round the body, then the torso spins and it sweeps behind and over
        out.append(seq("Cross_Sweep", [
            r0,
            st(0.30, 18, 6, -52, (30, 60, 30), (30, 60, 30), (0, 0.06, -0.08), (6, -8), (24, 24)),
            st(0.40, 24, 10, 8, (70, 60, 20), (70, 60, 20), (0, -0.12, -0.10), (18, -8), (30, 24)),
            st(0.55, 28, 12, 62, (80, 50, 10), (80, 50, 10), (0, -0.18, -0.12), (22, -10), (34, 24)),
            st(0.80, 30, 14, 30, (40, 60, 20), (40, 60, 20), (0, -0.08, -0.08), (14, -6), (24, 20)),
            st(1.40)], hit=[0.4, 0.55]))
        out.append(seq("Cross_Topple", [
            r0,
            st(0.45, 8, -8, 0, (170, 40, 10), (170, 40, 10), (0, 0.10, 0.0), (4, 4), (10, 10)),            # hauls up, the cross rearing back behind
            st(0.62, 20, 4, 0, (110, 50, 10), (110, 50, 10), (0, -0.04, -0.08), (14, -4), (30, 24)),
            st(0.75, 62, 26, 0, (50, 70, 20), (50, 70, 20), (0, -0.40, -0.24), (36, -10), (70, 40)),      # the whole weight falls forward under it
            st(1.00, 62, 26, 0, (50, 70, 20), (50, 70, 20), (0, -0.40, -0.24), (36, -10), (70, 40)),
            st(1.80)], hit=[0.60, 0.75]))
    else:
        r0 = st(0.0)
        # the flail in the right hand: wound over the shoulder, then lashed round and down across the front
        out.append(seq("Penitent_Flail", [
            r0,
            st(0.08, 16, 4, -16, (52, 0, 45), (0, 88, 20), (0, 0.03, -0.05), (2, 3), (15, 14)),
            st(0.16, 10, -4, -34, (150, 40, 70), (0, 88, 20), (0, 0.06, -0.06), (0, 8), (16, 12)),
            st(0.27, 22, 4, 4, (96, WIDE, 40), (0, 88, 20), (0, -0.04, -0.09), (10, 0), (24, 16)),              # the lash goes round, outside the shoulder
            st(0.35, 34, 12, 34, (28, 62, 30), (0, 88, 20), (0, -0.10, -0.12), (18, -8), (30, 20)),
            st(0.50, 36, 14, 46, (-4, 78, 16), (0, 88, 20), (0, -0.10, -0.12), (18, -8), (30, 20)),
            st(0.62, 36, 14, 40, (-4, 78, 16), (0, 88, 20), (0, -0.10, -0.12), (18, -8), (30, 20)),
            st(1.20)], hit=[0.35, 0.50]))
        # the heavy one: both arms haul the flail up behind, then it comes down on the head with a drop of the whole body
        out.append(seq("Penitent_Slam", [
            r0,
            st(0.20, 14, 0, 0, (80, WIDE, 50), (84, WIDE, 20), (0, 0.04, -0.02), (5, 0), (13, 14)),            # both arms up at the sides
            st(0.40, 6, -8, 0, (150, 40, 50), (176, 40, 10), (0, 0.08, 0.0), (6, 4), (12, 12)),
            st(0.58, 12, -4, 0, (120, 46, 30), (176, 40, 10), (0, 0.04, -0.04), (10, 0), (20, 18)),
            st(0.61, 30, 8, 0, (92, 0, 30), (100, 0, 14), (0, -0.08, -0.14), (20, -4), (40, 26)),
            st(0.64, 56, 24, 0, (60, 66, 20), (36, 66, 14), (0, -0.20, -0.28), (40, -8), (78, 46)),
            st(0.80, 56, 24, 0, (60, 66, 20), (36, 66, 14), (0, -0.20, -0.28), (40, -8), (78, 46)),
            st(1.50)], hit=[0.6, 0.76]))
    return put(base, out)


# ------------------------------------------------------------------------------------------------ SISTER: a claw raked sideways, and an embrace that closes
def sister(base: list) -> list:
    cl = arm("l", 40, 58, 0, 100)
    cr = arm("r", 40, 58, 0, 100)

    def k(t, al, ar, pitch=-2, turn=0.0, head=0.0, pel=(0, 0, 0), lf=(2, -2), kn=(3, 3), roll=0.0):
        return pz(t, al, ar, pitch, roll, turn, head, 0, 0, pel, lf, kn, 3)
    c0 = {"t": 0.0, "bones": merge(cl, cr, leg("l", 2, 3, 3), leg("r", -2, 3, 3), torso(-2)), "pelvis_offset": [0, 0, 0]}
    out = [
        # one long arm rakes sideways across the front while she tilts her head and glides in
        seq("Sister_Claw", [
            c0,
            k(0.40, (40, 58, 100), (20, 30, 40), -6, -40, -16, (0, 0.04, 0), roll=-8),
            k(0.55, (40, 58, 100), (92, 66, 4), 8, 40, 10, (0, -0.16, -0.02), (12, -6), (10, 12), 8),
            k(0.75, (40, 58, 100), (92, 66, 4), 10, 52, 12, (0, -0.18, -0.02), (12, -6), (10, 12), 8),
            seq_end(1.0)], hit=[0.4, 0.55]),
        # both arms rise wide like a bird of prey, then fold shut round the target
        seq("Sister_Rend", [
            c0,
            k(0.55, (120, 30, 6), (120, 30, 6), -14, 0, -14, (0, 0.04, 0.02)),
            k(0.78, (120, 30, 6), (120, 30, 6), -16, 0, -16, (0, 0.05, 0.03)),
            k(0.90, (100, 80, 70), (100, 80, 70), 22, 0, 12, (0, -0.22, -0.06), (14, -6), (10, 12)),
            k(1.10, (100, 80, 70), (100, 80, 70), 22, 0, 12, (0, -0.22, -0.06), (14, -6), (10, 12)),
            seq_end(1.3)], hit=[0.6, 0.75]),
    ]
    return put(base, out)


def seq_end(t: float) -> dict:
    return {"t": t, "bones": merge(arm("l", 40, 58, 0, 100), arm("r", 40, 58, 0, 100), leg("l", 2, 3, 3), leg("r", -2, 3, 3), torso(-2)), "pelvis_offset": [0, 0, 0]}
