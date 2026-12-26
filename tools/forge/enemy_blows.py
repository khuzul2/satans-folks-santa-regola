"""Authored blows of the human enemies: villager, brigand (and the elite), zealot, watchman, penitent. Plain numpy, no Blender, deterministic.

Run: godot --headless --path . res://tools/import/blow_dump.tscn -- --out=<dump folder>       (skeletons, weapon mounts, guard poses)
     python3 tools/forge/enemy_blows.py <dump folder> <recordings folder> [set ...]              (writes <set>_blows.json beside the clip sets)
     godot --headless --path . res://tools/import/enemy_clip_libraries.tscn -- --blows          (adds only these clips to the present libraries)

A blow is a list of keys. Unlike the pose language of enemy_poses.py a key says where the hands, the weapon and the feet ARE, not how the joints
turn: the limbs follow by two-bone inverse kinematics in every frame, so a foot stays planted, a second hand stays on the shaft and the weapon's
tip runs the arc that was drawn. Space: the skeleton's, metres; x to the body's own left, y up, z forward. Channels of a key (what a key leaves
out keeps the value of the key before it; every one starts at the guard):
  rh  wrist of the weapon hand            rd  direction of the weapon, grip to tip       re  where the elbow points
  roll  degrees the weapon is turned about its own length: a blade meets with its edge, so a blow with a sword sets it (see edge_off_deg)
  lh  wrist of the other hand             le  its elbow                                   lw  0 free .. 1 on the shaft     lg  metres up the shaft
  chest, hips, head  [bend forward, lean left, turn left] in degrees on top of the guard's
  pel  the pelvis' offset from the guard  lf, rf  [x, y, z, turn left, heel up] of a foot, offsets from the guard (degrees for the last two)
Under the keys lies the body of a recorded fighter (class Under, tools/forge/mocap/takes.py): his hips, chest and head turn in the order a man's
do, and his free arm guards and swings for balance. hips, chest and head of the keys then come on top of his, so they only say how much further
the body winds up. Where no recording fits (being hit) the arms hang on the chest like weights on springs (class Loose).
The first and the last key of every blow are the guard itself (the first frame of the body's idle), so it starts and ends with no jump.
"""
from __future__ import annotations

import json
import sys
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent / "mocap"))
import quat  # noqa: E402
import settle  # noqa: E402
import takes  # noqa: E402
from skeleton import Skeleton  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "assets" / "forged" / "characters" / "clips"
STANCES = ROOT / "content_src" / "characters" / "mocap" / "stances.json"
HZ = 60
SOFT = 3                   # frames each way over which a track is softened: no limb starts or stops within one frame
HIT_BEFORE_S = 0.11        # the hit window: from this long before the tip's fastest moment...
HIT_AFTER_S = 0.07         # ...to this long after it
ELBOW_SOFT = 4             # the same for the turns of the arm's joints
STRIKES_UNDER_M = 1.7      # a blow can only land where the tip is lower than this
LONGEST = 0.9985           # a limb is never stretched past this share of its length
ARM_FREE = 0.86            # an arm follows its hand exactly up to this share of its length, and softly up to...
ARM_LONGEST = 0.975        # ...this one, however far off the key asks for the hand
ARM_FOLDS = 0.44           # a folded arm resists from this share of its length on...
ARM_FOLDS_BY = 0.10        # ...and gives this much more at most: flesh meets flesh at the elbow
FOREARM_TWIST = 0.5        # the share of a turn of the hand about the forearm that the forearm takes
CLAVICLE_RAISE = 24.0      # degrees the shoulder goes up with a hand held half a metre above it
CLAVICLE_FORWARD = 22.0    # ...and forward with a hand reaching half a metre further out before the chest than in guard
CREEP = 0.7                # how much of the last fifth of the way back is left for the hold
WRIST_EASY = 50.0          # degrees a wrist bends without the elbow giving way for it...
WRIST_MOST = 64.0          # ...and from here on the weapon gives way too, ...
WRIST_GIVE = 12.0          # ...so that the wrist never bends more than this beyond it
SWIVEL = np.arange(-105, 106, 15)    # degrees the elbow is tried to either side of where the keys want it
ELBOW_KEEPS_DEG = 90.0     # the further from there, the dearer: this far off costs as much as...
ELBOW_EASY_M = 0.05        # ...an elbow that moves this far in a thirtieth of a second
HIPS_LEAD_S = 0.05         # the hips turn this much before a blow's keys say, ...
CHEST_LEAD_S = 0.02        # ...the chest this much (measured: hips 65 to 95 ms before the fastest hand, chest 25 to 65)
SWING = {"l": (1.9, 0.5), "r": (1.6, 0.6), "rd": (1.7, 0.55)}      # an unsteered hand, the weapon hand, the weapon: swings per second, share of the loss that stops it dead
DRAG_S = 0.05              # the free hand hangs this far behind its forearm...
DRAG_DEG = 28.0            # ...and never bends more than this for it
TRUNK = ("pelvis", "spine_01", "spine_02", "spine_03", "neck_01", "Head")
FIST_L = {"index_01": (51.3, -20.1, -24.4), "index_02": (83, 0, 0), "index_03": (37, 0, 0), "middle_01": (74.7, -101.8, -100.8), "middle_02": (48, 0, 0),
          "middle_03": (62, 0, 0), "ring_01": (74.2, -109, -107.8), "ring_02": (57, 0, 0), "ring_03": (23, 0, 0), "pinky_01": (74.2, -109, -107.8),
          "pinky_02": (57, 0, 0), "pinky_03": (9, 0, 0), "thumb_01": (6.8, -0.2, -2.9), "thumb_02": (0.3, 0, 2.3), "thumb_03": (-1.3, 0.4, -34)}


def unit(v: np.ndarray) -> np.ndarray:
    return v / (np.linalg.norm(v) + 1e-12)


def rot(axis: str, deg: float) -> np.ndarray:
    return quat.axis_rotation(axis, np.array(np.radians(deg)))


def turn(e: np.ndarray) -> np.ndarray:
    """[bend forward, lean left, turn left] in degrees."""
    return rot("Y", e[2]) @ rot("Z", -e[1]) @ rot("X", e[0])


def godot_euler(deg: tuple) -> np.ndarray:
    return rot("Y", deg[1]) @ rot("X", deg[0]) @ rot("Z", deg[2])


def frame_of(along: np.ndarray, pole: np.ndarray) -> np.ndarray:
    """A frame whose first axis is `along` and whose second is the hinge of the joint that bends toward `pole`."""
    hinge = unit(np.cross(along, pole))
    return np.stack([along, hinge, np.cross(along, hinge)], 1)


def pchip(t: np.ndarray, y: np.ndarray, at: np.ndarray) -> np.ndarray:
    """Monotone cubic interpolation per column: no overshoot, speed zero where a channel turns round and at both ends."""
    h = np.diff(t)[:, None]
    d = np.diff(y, axis=0) / h
    m = np.zeros_like(y)
    if len(t) > 2:
        w1, w2 = 2 * h[1:] + h[:-1], h[1:] + 2 * h[:-1]
        same = d[:-1] * d[1:] > 0
        with np.errstate(divide="ignore", invalid="ignore"):
            m[1:-1] = np.where(same, (w1 + w2) / (w1 / d[:-1] + w2 / d[1:]), 0.0)
    i = np.clip(np.searchsorted(t, at, side="right") - 1, 0, len(t) - 2)
    hh = h[i]
    u = ((at - t[i])[:, None]) / hh
    return ((1 + 2 * u) * (1 - u) ** 2 * y[i] + u * (1 - u) ** 2 * hh * m[i] + u * u * (3 - 2 * u) * y[i + 1] + u * u * (u - 1) * hh * m[i + 1])


class Body:
    """One archetype: skeleton, weapon mount and guard, read from the dump."""

    def __init__(self, dump: Path, name: str, guard: str = "guard"):
        self.name = name
        self.sk = Skeleton(str(dump / f"{name}.json"))
        data = json.load(open(dump / f"{name}.json", encoding="utf-8"))
        self.shaft = unit(np.array(data["place"]["y"]))
        self.edge = unit(np.array(data["place"]["x"]))
        self.grip = np.array(data["place"]["at"])
        self.tip = np.array(data["tip"])
        self.clips = data["clips"]
        self.twist: dict = {}
        self.held = self._stance_grip(name) if guard == "guard" else (0.0, 0.35)
        local, pelvis = self.sk.pose_of(data["clips"][guard])
        self.local, self.pelvis = local[0], pelvis[0]
        r, p = self.sk.fk(local[:1], self.sk.to_root(pelvis[:1]))
        self.R, self.P = r[0], p[0]
        self.girdle = self._own_girdle()
        self.guard = self._guard()

    @staticmethod
    def _stance_grip(archetype: str) -> tuple[float, float]:
        """Whether the left hand holds the weapon too in the archetype's fighting stance (its first one), and where on the shaft."""
        for clips in json.loads(STANCES.read_text(encoding="utf-8"))["sets"].values():
            for recipe in clips.values():
                if recipe["archetype"] == archetype:
                    return float(recipe.get("lw", 0.0)), float(recipe.get("lg", 0.35))
        return 0.0, 0.35

    def at(self, bone: str) -> np.ndarray:
        return self.P[self.sk.index[bone]]

    def _pole(self, a: str, b: str, c: str) -> np.ndarray:
        """Where the middle joint points, seen from the line between the ends."""
        start, mid, end = self.at(a), self.at(b), self.at(c)
        along = unit(end - start)
        off = (mid - start) - along * ((mid - start) @ along)
        return unit(off)

    def _own_girdle(self) -> np.ndarray:
        at = {k: self.at(b)[None] for k, b in (("shoulder_l", "upperarm_l"), ("shoulder_r", "upperarm_r"), ("neck", "neck_01"), ("chest", "spine_03"))}
        return takes.girdle(at, 0)

    def _free_wrist(self, c: dict, R, P) -> np.ndarray:
        """The free hand of the recorded fighter, carried by this body's chest."""
        chest = self.sk.index["spine_03"]
        turned = R[chest] @ self.R[chest].T
        return P[chest] + turned @ (self.at("upperarm_l") - self.at("spine_03") + self.girdle @ c["fh"])

    def _guard(self) -> dict:
        z3, z5 = np.zeros(3), np.zeros(5)
        return {"rh": self.at("hand_r"), "roll": np.zeros(1), "rd": unit(self.R[self.sk.index["hand_r"]] @ self.shaft), "re": self._pole("upperarm_r", "lowerarm_r", "hand_r"),
                "lh": self.at("hand_l"), "le": self._pole("upperarm_l", "lowerarm_l", "hand_l"), "lw": np.array([self.held[0]]), "lg": np.array([self.held[1]]),
                "chest": z3, "hips": z3, "head": z3, "pel": z3, "lf": z5, "rf": z5,
                "fh": self.girdle.T @ (self.at("hand_l") - self.at("upperarm_l")), "fe": self.girdle.T @ self._pole("upperarm_l", "lowerarm_l", "hand_l"), "fw": np.zeros(1)}

    # ---- one frame
    def _trunk(self, c: dict) -> tuple[np.ndarray, np.ndarray, dict]:
        """Pelvis to head as the channels ask: (rotations and places of all bones, only these set; how far each is turned from the guard)."""
        sk, ix = self.sk, self.sk.index
        R, P = self.R.copy(), self.P.copy()
        hips, chest = c["hips"], c["chest"]
        turned = {"pelvis": turn(hips), "neck_01": turn(c["head"] * 0.5 + chest * 0.5), "Head": turn(c["head"])}
        for i, share in ((1, 1 / 3), (2, 2 / 3), (3, 1.0)):
            turned[f"spine_0{i}"] = turn(hips * (1 - share) + chest * share)
        P[ix["pelvis"]] = self.P[ix["pelvis"]] + c["pel"]
        for name in TRUNK:
            i = ix[name]
            R[i] = turned[name] @ self.R[i]
            if name != "pelvis":
                P[i] = P[sk.parents[i]] + R[sk.parents[i]] @ sk.rest_offset[i]
        return R, P, turned

    def pose(self, c: dict, worst: dict) -> tuple[np.ndarray, np.ndarray]:
        sk, ix = self.sk, self.sk.index
        R, P, turned = self._trunk(c)
        hips = turned["pelvis"]
        done = np.zeros(len(sk.names), bool)
        done[[ix[n] for n in ("root", *TRUNK)]] = True

        def place(name: str, rotation: np.ndarray) -> None:
            i, p = ix[name], sk.parents[ix[name]]
            R[i] = rotation
            P[i] = P[p] + R[p] @ sk.rest_offset[i]
            done[i] = True

        up = turned["spine_03"]
        for side, s in (("r", 1.0), ("l", -1.0)):
            clav = f"clavicle_{side}"
            joint = P[ix["spine_03"]] + R[ix["spine_03"]] @ sk.rest_offset[ix[clav]]
            wrist = c["rh"] if side == "r" else c["lh"]
            high = np.clip((wrist[1] - joint[1]) / 0.5, 0.0, 1.0)
            was = np.clip((self.at(f"hand_{side}")[1] - self.at(clav)[1]) / 0.5, 0.0, 1.0)
            if side == "l" and c["fw"][0] > 0.0:
                wrist = wrist + (self._free_wrist(c, R, P) - wrist) * c["fw"][0]
                c = {**c, "lh": wrist, "le": unit(c["le"] * (1 - c["fw"][0]) + R[ix["spine_03"]] @ self.R[ix["spine_03"]].T @ self.girdle @ c["fe"] * c["fw"][0])}
            out = (up.T @ (wrist - joint))[2] - (self.at(f"hand_{side}") - self.at(clav))[2]
            place(clav, up @ rot("Y", s * CLAVICLE_FORWARD * np.clip(out / 0.5, -0.6, 1.0)) @ rot("Z", -s * CLAVICLE_RAISE * (high - was)) @ self.R[ix[clav]])
        self._limb("r", c["rh"], c["re"], R, P, done, worst)
        self._hand_r(c["rd"], float(c["roll"][0]), R, P, worst)
        on = float(c["lw"][0])
        self._limb("l", c["lh"], c["le"], R, P, done, worst)
        hand = ix["hand_l"]
        if on > 0.0:
            shaft = R[ix["hand_r"]] @ self.shaft
            point = P[ix["hand_r"]] + R[ix["hand_r"]] @ self.grip + shaft * c["lg"][0]
            across, palm = self._palm_l()
            free_wrist = c["lh"]
            wrist = point
            for _ in range(6):                      # the hand turns with the arm that carries it: a few rounds settle both
                self._limb("l", wrist, c["le"], R, P, done, {})
                held = self._round(shaft, across, palm, unit(P[hand] - P[ix["lowerarm_l"]]))
                wrist = point - held @ palm
            wrist = free_wrist + (wrist - free_wrist) * on
            self._limb("l", wrist, c["le"], R, P, done, worst)
            way = quat.from_matrix(self._round(shaft, across, palm, unit(P[hand] - P[ix["lowerarm_l"]])) @ R[hand].T)
            was = self.twist.get("regrip", np.array([1.0, 0, 0, 0]))
            way = way * (1 if way @ was >= 0 else -1)
            self.twist["regrip"] = way
            half = np.arctan2(np.linalg.norm(way[1:]), way[0]) * on                    # the share `on` of the turn, about its own axis
            way = np.concatenate([[np.cos(half)], unit(way[1:]) * np.sin(half)])
            self._turn_hand("l", quat.to_matrix(way), R, P, worst)
        self.elbow = {side: up.T @ (P[ix[f"lowerarm_{side}"]] - P[ix[f"upperarm_{side}"]]) for side in "lr"}
        for side in ("l", "r"):
            f = c[f"{side}f"]
            foot, thigh, calf = ix[f"foot_{side}"], ix[f"thigh_{side}"], ix[f"calf_{side}"]
            place(f"thigh_{side}", hips @ self.R[thigh])
            aim = rot("Y", f[3]) @ rot("X", f[4])
            ball = sk.rest_offset[ix[f"ball_{side}"]]
            target = self.P[foot] + f[:3] + rot("Y", f[3]) @ (self.R[foot] @ ball) - aim @ (self.R[foot] @ ball)      # the heel lifts about the ball of the foot
            pole = rot("Y", f[3] * 0.6 + c["hips"][2] * 0.4) @ self._pole(f"thigh_{side}", f"calf_{side}", f"foot_{side}")
            self._bend(thigh, calf, foot, target, pole, R, P, worst, f"leg_{side}")
            R[foot] = aim @ self.R[foot]
            done[[thigh, calf, foot]] = True
            b = ix[f"ball_{side}"]
            R[b] = rot("Y", f[3]) @ self.R[b]
            done[b] = True
        out = np.zeros_like(R)
        for i, p in enumerate(sk.parents):
            if done[i] and p >= 0:
                out[i] = R[p].T @ R[i]
            else:
                out[i] = self.local[i]
        if on > 0.0:                                # the second hand closes round the shaft
            for finger, deg in FIST_L.items():
                i = ix[finger + "_l"]
                a, b = quat.from_matrix(self.local[i]), quat.from_matrix(sk.rest_local[i] @ godot_euler(deg))
                b = b * (1 if a @ b >= 0 else -1)
                out[i] = quat.to_matrix(a * (1 - on) + b * on)
        return out, P[ix["pelvis"]]

    @staticmethod
    def _round(shaft: np.ndarray, across: np.ndarray, palm: np.ndarray, fore: np.ndarray) -> np.ndarray:
        """The left hand closed round the shaft, thumb toward its tip, with the least bend of the wrist."""
        now = np.stack([shaft, unit(fore - shaft * (fore @ shaft))], 1)
        own = np.stack([across, unit(palm - across * (palm @ across))], 1)
        now = np.column_stack([now, np.cross(now[:, 0], now[:, 1])])
        own = np.column_stack([own, np.cross(own[:, 0], own[:, 1])])
        return now @ own.T

    def _palm_l(self) -> tuple[np.ndarray, np.ndarray]:
        """In the frame of the left hand: the line a held shaft lies along, and a point of it, a little under the knuckles."""
        o = {n: self.sk.rest_offset[self.sk.index[f"{n}_01_l"]] for n in ("index", "middle", "ring", "pinky", "thumb")}
        across = unit(o["index"] - o["pinky"])
        mid = (o["index"] + o["middle"] + o["ring"] + o["pinky"]) / 4
        thumb = o["thumb"] - mid * ((o["thumb"] @ mid) / (mid @ mid))
        under = unit(thumb - across * (thumb @ across))
        return across, mid * 0.85 + under * 0.03

    def _bend(self, a: int, b: int, c: int, target: np.ndarray, pole: np.ndarray, R, P, worst: dict, label: str) -> None:
        la, lb = np.linalg.norm(self.sk.rest_offset[b]), np.linalg.norm(self.sk.rest_offset[c])
        start = P[a]
        way = target - start
        far = np.linalg.norm(way)
        worst[label] = max(worst.get(label, 0.0), far / (la + lb))
        share = far / (la + lb)
        if label.startswith("arm"):                  # an arm nears its full length softly: the elbow never snaps straight
            free = max(ARM_FREE, np.linalg.norm(self.P[c] - self.P[a]) / (la + lb))
            soft = ARM_LONGEST - free
            if share > free and soft > 0.0:
                share = free + soft * (1.0 - np.exp(-(share - free) / soft))
            elif share < ARM_FOLDS:
                share = ARM_FOLDS - ARM_FOLDS_BY * np.tanh((ARM_FOLDS - share) / ARM_FOLDS_BY)
        d = np.clip(share * (la + lb), abs(la - lb) + 0.02, (la + lb) * LONGEST)
        along = unit(way)
        off = pole - along * (pole @ along)
        off = unit(off)
        x = (la * la - lb * lb + d * d) / (2 * d)
        y = np.sqrt(max(la * la - x * x, 0.0))
        mid = start + along * x + off * y
        end = start + along * d
        was_mid, was_end, was = self.P[b], self.P[c], self.P[a]
        was_pole = self._pole(self.sk.names[a], self.sk.names[b], self.sk.names[c])
        for bone, now, then in ((a, mid - start, was_mid - was), (b, end - mid, was_end - was_mid)):
            R[bone] = frame_of(unit(now), off) @ frame_of(unit(then), was_pole).T @ self.R[bone]
        P[b], P[c] = mid, end

    def _limb(self, side: str, wrist: np.ndarray, pole: np.ndarray, R, P, done, worst: dict) -> None:
        ix = self.sk.index
        clav, up, fore, hand = (ix[f"{n}_{side}"] for n in ("clavicle", "upperarm", "lowerarm", "hand"))
        P[up] = P[clav] + R[clav] @ self.sk.rest_offset[up]
        self._bend(up, fore, hand, wrist, pole, R, P, worst, f"arm_{side}")
        R[hand] = R[fore] @ self.R[fore].T @ self.R[hand]
        done[[up, fore, hand]] = True

    def _hand_r(self, way: np.ndarray, roll: float, R, P, worst: dict) -> None:
        hand = self.sk.index["hand_r"]
        aim = quat.between(R[hand] @ self.shaft, way)
        if roll != 0.0:
            aim = quat.angle_axis(way, np.array(np.radians(roll))) @ aim
        along = unit(P[hand] - P[self.sk.index["lowerarm_r"]])
        back = unit(aim @ R[hand] @ self.sk.rest_offset[self.sk.index["middle_01_r"]])
        bend = np.degrees(np.arccos(np.clip(back @ along, -1, 1)))
        worst["asked_r"] = max(worst.get("asked_r", 0.0), bend)
        if bend > WRIST_MOST:
            less = bend - WRIST_MOST - WRIST_GIVE * np.tanh((bend - WRIST_MOST) / WRIST_GIVE)
            aim = quat.angle_axis(unit(np.cross(back, along)), np.array(np.radians(less))) @ aim
        self._turn_hand("r", aim, R, P, worst)

    def _turn_hand(self, side: str, by: np.ndarray, R, P, worst: dict) -> None:
        """Turns the hand by `by`; the part of it that is a turn about the forearm is shared with the forearm."""
        ix = self.sk.index
        fore, hand = ix[f"lowerarm_{side}"], ix[f"hand_{side}"]
        along = unit(P[hand] - P[fore])
        q = quat.from_matrix(by)
        q = q if q[0] >= 0 else -q
        angle = 2 * np.arctan2(q[1:] @ along, q[0])
        was = self.twist.get(side, 0.0)              # the forearm keeps turning the way it went: no leap from half a turn one way to half a turn the other
        angle += 2 * np.pi * np.round((was - angle) / (2 * np.pi))
        self.twist[side] = angle
        R[hand] = by @ R[hand]
        R[fore] = quat.angle_axis(along, np.array(angle * FOREARM_TWIST)) @ R[fore]
        back = unit(R[hand] @ self.sk.rest_offset[ix[f"middle_01_{side}"]])
        bend = np.degrees(np.arccos(np.clip(back @ along, -1, 1)))
        worst[f"wrist_{side}"] = max(worst.get(f"wrist_{side}", 0.0), bend)
        worst[f"twist_{side}"] = max(worst.get(f"twist_{side}", 0.0), abs(np.degrees(angle)))

    # ---- a whole blow
    def bake(self, keys: list, under=None) -> tuple[dict, dict]:
        """The clip and what was measured on it. The hit window opens just before the weapon's tip is fastest and closes as the blow is spent."""
        full, now = [], {k: v.copy() for k, v in self.guard.items()}
        for t, change in keys:
            if change is None:
                now = {k: v.copy() for k, v in self.guard.items()}
            else:
                now = dict(now)
                for k, v in change.items():
                    now[k] = np.atleast_1d(np.array(v, float))
                    if k in ("rd", "re", "le"):
                        now[k] = unit(now[k])
            full.append((t, now))
        if isinstance(under, Under) and not under.args[4]:
            self._creep(full, under.args[1][1][0])
        t = np.array([f[0] for f in full])
        frames = int(round(t[-1] * HZ))
        at = np.arange(frames + 1) / HZ
        track = {k: pchip(t, np.stack([f[1][k] for f in full]), at) for k in self.guard}
        weights = np.hanning(2 * SOFT + 3)[1:-1]
        weights /= weights.sum()
        for k, v in track.items():
            wide = np.pad(v, ((SOFT, SOFT), (0, 0)), mode="edge")
            soft = np.stack([np.convolve(wide[:, i], weights, mode="valid") for i in range(v.shape[1])], 1)
            ends = np.clip(np.minimum(np.arange(len(v)), np.arange(len(v))[::-1]) / SOFT, 0, 1)[:, None]
            track[k] = v + (soft - v) * ends                     # the first and the last frame stay the guard
        for k in ("rd", "re", "le"):
            track[k] = track[k] / np.linalg.norm(track[k], axis=1, keepdims=True)
        if under is not None:
            under.lay(self, track, at)
        self._ease_elbow(track, "r")
        if track["lw"].max() > 0.0:
            self._ease_elbow(track, "l")
        worst: dict = {}
        self.twist = {}
        local, pelvis = [], []
        for i in range(frames + 1):
            a, b = self.pose({k: v[i] for k, v in track.items()}, worst)
            local.append(a)
            pelvis.append(b)
        local, pelvis = np.stack(local), np.stack(pelvis)
        self._soften(local)
        if track["lw"].max() <= 0.0:
            self._drag(local, pelvis)
        r, p = self.sk.fk(local, self.sk.to_root(pelvis))
        hand = self.sk.index["hand_r"]
        tip = p[:, hand] + r[:, hand] @ self.tip
        fast = np.linalg.norm(np.diff(tip, axis=0), axis=1) * (tip[1:, 1] < STRIKES_UNDER_M)       # over the head it only gathers speed
        peak = (int(fast.argmax()) + 0.5) / HZ
        hit = [round(peak - HIT_BEFORE_S, 2), round(peak + HIT_AFTER_S, 2)]
        clip = as_clip(self.sk, local, self.sk.to_root(pelvis), hit)
        return clip, self.report(local, pelvis, at, hit, worst)

    def _ease_elbow(self, track: dict, side: str) -> None:
        """Swings the elbow of an arm that is led by its hand round the line from shoulder to hand, away from where the keys want it, so that the wrist is
        not broken by the weapon's direction and the elbow does not leap where the hand passes close to the shoulder: of all ways through the blow the one
        with the least bend and the least hurry (shortest path over frames and tried places)."""
        frames = np.arange(0, len(track["rh"]), 2)
        pole, chest, shoulder = f"{side}e", self.sk.index["spine_03"], f"upperarm_{side}"
        cost = np.zeros((len(frames), len(SWIVEL)))
        places = np.zeros((len(frames), len(SWIVEL), 3))

        def swung(c: dict, deg: float) -> np.ndarray:
            _, P, turned = self._trunk(c)
            joint = P[chest] + turned["spine_03"] @ (self.at(shoulder) - self.at("spine_03"))
            return quat.angle_axis(unit(c["rh"] - joint), np.array(np.radians(deg))) @ c[pole]

        for n, i in enumerate(frames):
            c = {k: v[i] for k, v in track.items()}
            for k, deg in enumerate(SWIVEL):
                says: dict = {}
                self.twist = {}
                self.pose({**c, pole: swung(c, deg), "lw": c["lw"] if side == "l" else np.zeros(1)}, says)
                bend = says["asked_r"] if side == "r" else says.get("wrist_l", 0.0)
                cost[n, k] = max(0.0, bend - WRIST_EASY) ** 2 / 400 + (deg / ELBOW_KEEPS_DEG) ** 2
                places[n, k] = self.elbow[side]
        best, came = cost[0] + (SWIVEL / 5.0) ** 2, []                  # both ends are the guard, with its own elbow
        cost[-1] += (SWIVEL / 5.0) ** 2
        for n in range(1, len(frames)):
            hurry = np.sum((places[n - 1][:, None] - places[n][None]) ** 2, axis=2) / ELBOW_EASY_M ** 2
            way = best[:, None] + hurry
            came.append(way.argmin(0))
            best = way.min(0) + cost[n]
        k = int(best.argmin())
        path = [k]
        for row in came[::-1]:
            k = int(row[k])
            path.append(k)
        deg = np.interp(np.arange(len(track["rh"])), frames, SWIVEL[path[::-1]].astype(float))
        w = np.hanning(15)[1:-1]
        deg = np.convolve(np.pad(deg, 6), w / w.sum(), mode="valid")
        ends = np.clip(np.minimum(np.arange(len(deg)), np.arange(len(deg))[::-1]) / 8, 0, 1)
        deg = deg * ends * ends * (3 - 2 * ends)
        track[pole] = np.stack([swung({k: v[i] for k, v in track.items()}, deg[i]) for i in range(len(deg))])

    def _soften(self, local: np.ndarray) -> None:
        """Where the wrist passes close to the shoulder's line the elbow swings over within a frame or two; spread that over a few frames."""
        w = np.hanning(2 * ELBOW_SOFT + 3)[1:-1]
        w /= w.sum()
        for bone in ("upperarm", "lowerarm", "hand"):
            for side in "lr":
                i = self.sk.index[f"{bone}_{side}"]
                q = quat.continuous(quat.from_matrix(local[:, i]))
                wide = np.pad(q, ((ELBOW_SOFT, ELBOW_SOFT), (0, 0)), mode="edge")
                soft = np.stack([np.convolve(wide[:, k], w, mode="valid") for k in range(4)], 1)
                ends = np.clip(np.minimum(np.arange(len(q)), np.arange(len(q))[::-1]) / ELBOW_SOFT, 0, 1)[:, None]
                q = q + (soft - q) * ends
                local[:, i] = quat.to_matrix(q / np.linalg.norm(q, axis=1, keepdims=True))

    @staticmethod
    def _creep(full: list, hold: float) -> None:
        """The key before the one at `hold` is left short of it, so that a drawn-back arm and body never stand still: they keep winding up, only slowly."""
        h = min(range(len(full)), key=lambda i: abs(full[i][0] - hold))
        if h < 2:
            return
        before, short, last = full[h - 2][1], full[h - 1][1], full[h][1]
        for k in ("rh", "rd", "pel", "lf", "rf"):
            value = short[k] * (1 - CREEP) + (before[k] + (last[k] - before[k]) * 0.8) * CREEP
            short[k] = unit(value) if k == "rd" else value

    def _drag(self, local: np.ndarray, pelvis: np.ndarray) -> None:
        """The free hand is loose in its wrist: it follows the forearm a little late, and swings a little past it."""
        fore, hand = self.sk.index["lowerarm_l"], self.sk.index["hand_l"]
        r, _ = self.sk.fk(local, self.sk.to_root(pelvis))
        held = r[:, fore]
        late = held[0].copy()
        spin = np.zeros(3)
        w, dt = 2.0 / DRAG_S, 1.0 / HZ / 8
        for i in range(len(held)):
            for _ in range(8):
                gap = quat.from_matrix(held[i] @ late.T)
                gap = gap * (1 if gap[0] >= 0 else -1)
                angle = 2 * np.arctan2(np.linalg.norm(gap[1:]), gap[0])
                spin += (w * w * angle * unit(gap[1:]) - 1.3 * w * spin) * dt
                late = quat.angle_axis(unit(spin), np.array(np.linalg.norm(spin) * dt)) @ late
            off = quat.from_matrix(held[i].T @ late)
            off = off * (1 if off[0] >= 0 else -1)
            angle = np.degrees(2 * np.arctan2(np.linalg.norm(off[1:]), off[0]))
            soft = DRAG_DEG * np.tanh(angle / DRAG_DEG) * min(1.0, (len(held) - 1 - i) / 12)
            # only the bend of the wrist: the turn about the forearm belongs to the forearm
            axis = off[1:] - unit(self.sk.rest_offset[hand]) * (off[1:] @ unit(self.sk.rest_offset[hand]))
            local[i, hand] = quat.angle_axis(unit(axis), np.array(np.radians(soft) * np.linalg.norm(axis) / (np.linalg.norm(off[1:]) + 1e-9))) @ local[i, hand]

    def _edge(self, at: np.ndarray, r: np.ndarray, window: np.ndarray) -> tuple[float, float]:
        """How far the edge stands off the way the blade goes over the hit window (90 is the flat), and the roll that would set it right."""
        blade = at + r @ (self.grip + self.shaft * 0.6)
        off, total, lean = 0.0, 0.0, 0j
        for i in np.flatnonzero(window):
            way = blade[min(i + 1, len(blade) - 1)] - blade[i - 1]
            along, edge = r[i] @ self.shaft, r[i] @ self.edge
            way = way - along * (way @ along)
            size = float(np.linalg.norm(way))
            angle = np.arctan2(np.cross(edge, way) @ along, edge @ way)
            off += np.degrees(np.arccos(np.clip(abs(np.cos(angle)), 0, 1))) * size
            lean += size * np.exp(2j * angle)                # the blade has two edges: half a turn is no difference
            total += size
        return off / max(total, 1e-9), float(np.degrees(np.angle(lean)) / 2)

    def report(self, local, pelvis, at, hit, worst) -> dict:
        r, p = self.sk.fk(local, self.sk.to_root(pelvis))
        ix = self.sk.index
        hand, head = ix["hand_r"], p[:, ix["Head"]]
        tip = p[:, hand] + r[:, hand] @ self.tip
        speed = np.linalg.norm(np.diff(tip, axis=0), axis=1) * HZ
        window = (at >= hit[0]) & (at <= hit[1])
        off, fix = self._edge(p[:, hand], r[:, hand], window)
        # nearest the held weapon comes to the middle of its own head, and how much each foot slides while it should stand
        seg = np.linspace(0, 1, 12)[None, :, None]
        points = p[:, hand][:, None] * (1 - seg) + tip[:, None] * seg
        clear = np.linalg.norm(points - (head + np.array([0, 0.1, 0.03]))[:, None], axis=2).min()
        peak = int(speed.argmax())
        eyes = min(np.linalg.norm(p[:, ix[b]] - np.array([0, 1.6, 1.4]), axis=1).min() for b in ("hand_r", "hand_l", "lowerarm_r", "lowerarm_l", "Head", "middle_01_r"))
        return {"hit": hit, "edge_off_deg": round(off, 1), "edge_roll_to_add": round(fix, 1), "tip_peak_mps": round(float(speed.max()), 1), "tip_peak_s": round(float(at[peak + 1]), 3), "tip_forward_m": round(float(tip[window, 2].max()), 2),
                "tip_height_m": [round(float(tip[window, 1].min()), 2), round(float(tip[window, 1].max()), 2)],
                "tip_side_m": [round(float(tip[window, 0].min()), 2), round(float(tip[window, 0].max()), 2)], "own_head_clear_m": round(float(clear), 2),
                "joints_to_eye_at_1_4_m": round(float(eyes), 2), **{k: round(float(v), 2) for k, v in sorted(worst.items())}}


def eased(keys: list, at: np.ndarray, sooner: float) -> np.ndarray:
    """A track of keys [(second, values)], in its middle ahead of the clock by `sooner`; its two ends stay in place."""
    t = np.array([k[0] for k in keys], float)
    edge = np.clip(np.minimum(at - t[0], t[-1] - at) / 0.12, 0, 1)
    return pchip(t, np.array([k[1] for k in keys], float), np.clip(at + sooner * edge, t[0], t[-1]))


class Under:
    """The body of a recorded fighter under the keys of a blow, which then only move the weapon, the pelvis and the feet.

    `gain`: how much of his turning (hips, chest, head) is taken over. `more`: what comes on top of it, [(second, hips, chest, head)], because a game's
    blow has to be seen coming and a recorded one does not show; the hips run ahead of these times and the chest follows them, as his do.
    `arm`: 0..1 how far the free arm goes from this body's guard to where his is (its movement is his in full either way), None if both hands
    hold the weapon; `free` is a second take for that arm. `stays`: the clip ends in the pose, not in the guard."""

    def __init__(self, take: str, marks: list, line: float = 0.0, mirror: bool = False, gain: tuple = (1.0, 1.0, 1.0), more: list = (), arm: float | None = 0.5,
                 free: "Under | None" = None, stays: bool = False):
        self.args = (take, marks, line, mirror, stays)
        self.gain, self.more, self.arm, self.free = gain, more, arm, free

    def lay(self, body: Body, track: dict, at: np.ndarray) -> None:
        who = takes.Fighter(FOLDERS, *self.args)
        f = who.frames(at, pchip)
        for i, (channel, joint, sooner) in enumerate((("hips", "pelvis", HIPS_LEAD_S), ("chest", "chest", CHEST_LEAD_S), ("head", "head", 0.0))):
            track[channel] = who.turns(joint, f, self.gain[i])
            if self.more:
                track[channel] = track[channel] + eased([(k[0], k[1 + i]) for k in self.more], at, sooner)
        if self.free is not None:
            self.free._lay_arm(body, track, at)
        elif self.arm is not None:
            self._lay_arm(body, track, at)

    def _lay_arm(self, body: Body, track: dict, at: np.ndarray) -> None:
        who = takes.Fighter(FOLDERS, *self.args)
        f = who.frames(at, pchip)
        wrist, pole, length = who.free_arm(f)
        ix, rest = body.sk.index, body.sk.rest_offset
        size = (np.linalg.norm(rest[ix["lowerarm_l"]]) + np.linalg.norm(rest[ix["hand_l"]])) / length
        wrist, was = wrist * size, who.free_arm(who.guard())[0] * size
        since = at - who.marks[0][0]
        ends = np.clip((since if who.stays else np.minimum(since, at[-1] - at)) / 0.30, 0, 1)
        on = (ends * ends * (3 - 2 * ends))[:, None] * self.arm
        track["fh"] = (body.guard["fh"] + who.closed(wrist - was, f)) * (1 - on) + wrist * on
        way = body.guard["fe"] * (1 - on) + pole * on
        track["fe"] = way / np.linalg.norm(way, axis=1, keepdims=True)
        track["fw"] = np.ones_like(track["fw"])


class Loose:
    """Arms that nobody steers: each hand is a weight on a spring from where the chest would carry it in guard. A push that throws the chest back
    leaves the hands behind for a moment, then they swing after it and past it. `droop`: metres they sink meanwhile; `arms`: which."""

    def __init__(self, droop: float = 0.10, arms: str = "lr", settle: float = 0.35):
        self.droop, self.arms, self.settle = droop, arms, settle

    def lay(self, body: Body, track: dict, at: np.ndarray) -> None:
        chest = body.sk.index["spine_03"]
        carried = []
        for i in range(len(at)):
            R, P, _ = body._trunk({k: v[i] for k, v in track.items()})
            carried.append((R[chest] @ body.R[chest].T, P[chest]))
        home = np.clip((at - (at[-1] - self.settle)) / self.settle, 0, 1)
        home = home * home * (3 - 2 * home)                         # by then they are steered again
        sink = np.sin(np.pi * np.clip(at / (at[-1] - self.settle * 0.5), 0, 1)) ** 2 * self.droop
        for side in self.arms:
            for channel, start, hz, loss in ((f"{side}h", body.guard[f"{side}h"], *SWING[side]), *((("rd", None, *SWING["rd"]),) if side == "r" else ())):
                way = start is None
                goal = np.stack([m @ body.guard["rd"] if way else p + m @ (start - body.at("spine_03")) - [0, k, 0] for (m, p), k in zip(carried, sink)])
                track[channel] = self._swing(goal, hz, loss, home)
                if way:
                    track[channel] /= np.linalg.norm(track[channel], axis=1, keepdims=True)
            track[f"{side}e"] = np.stack([m @ body.guard[f"{side}e"] for m, _ in carried])

    @staticmethod
    def _swing(goal: np.ndarray, hz: float, loss: float, home: np.ndarray) -> np.ndarray:
        x, v, out, steps = goal[0].copy(), np.zeros(3), [goal[0]], 8
        w, dt = 2 * np.pi * hz, 1.0 / HZ / steps
        for i in range(1, len(goal)):
            for k in range(steps):
                to = goal[i - 1] + (goal[i] - goal[i - 1]) * (k + 1) / steps
                v += (w * w * (to - x) - 2 * loss * w * v) * dt
                x = x + v * dt
            out.append(x.copy())
        return np.stack(out) * (1 - home)[:, None] + goal * home[:, None]


FOLDERS: dict = {}             # library -> folder of its recordings


# ------------------------------------------------------------------------------------------------ the blows
def villager_sweep(b: Body) -> list:
    """The pole swung back to the right behind the turned shoulders, both hands on it, then flat round the front at chest height with a stamp."""
    return [
        (0.0, None),
        (0.22, dict(rh=[-0.36, 1.04, -0.06], rd=[-0.42, 0.10, 0.90], re=[-0.5, -0.5, -0.7], le=[0.6, -0.8, 0.1], lg=0.28,
                    pel=[-0.03, -0.03, -0.04], rf=[-0.03, 0, -0.04, -12, 0])),
        (0.46, dict(rh=[-0.36, 1.12, -0.14], rd=[-0.97, 0.10, -0.10], re=[-0.3, -0.4, -0.9], le=[0.3, -0.9, 0.4], lg=0.20, pel=[-0.08, -0.09, -0.09], rf=[-0.05, 0, -0.08, -22, 0], lf=[0.02, 0.06, 0.04, 0, 12])),
        (0.54, dict(rh=[-0.36, 1.12, -0.14], rd=[-0.98, 0.08, -0.14], lf=[0.02, 0.08, 0.08, 0, 6])),
        (0.64, dict(rh=[-0.32, 1.12, 0.18], rd=[-0.86, 0.02, 0.50], re=[-0.6, -0.5, -0.6], pel=[0.0, -0.10, 0.08], lf=[0.02, 0.0, 0.22, 0, 0])),
        (0.72, dict(rh=[-0.12, 1.10, 0.42], rd=[-0.10, 0.0, 0.99], re=[-0.8, -0.6, -0.1], le=[0.7, -0.7, 0.1], lg=0.24, pel=[0.05, -0.12, 0.16], rf=[-0.05, 0, -0.06, -10, 22])),
        (0.80, dict(rh=[0.10, 1.08, 0.44], rd=[0.70, 0.0, 0.71], re=[-0.8, -0.6, 0.3], lg=0.18, pel=[0.06, -0.12, 0.19])),
        (0.93, dict(rh=[0.18, 1.06, 0.36], rd=[0.90, -0.02, 0.42], pel=[0.07, -0.11, 0.19])),
        (1.12, dict(rh=[-0.08, 1.02, 0.24], rd=[0.52, 0.12, 0.84], re=[-0.7, -0.5, -0.3], lg=0.34, pel=[0.02, -0.05, 0.09], lf=[0.01, 0.04, 0.10, 0, 0],
                    rf=[-0.02, 0, -0.03, -4, 8])),
        (1.38, None)]


def villager_chop(b: Body) -> list:
    """Both hands swing the pole up until it stands over the head and leans back, then the whole body drops with it."""
    return [
        (0.0, None),
        (0.22, dict(rh=[-0.27, 1.16, 0.30], rd=[0.04, 0.55, 0.83], re=[-0.8, -0.5, -0.4], le=[0.92, -0.35, 0.05], lg=0.30, pel=[0, 0.0, -0.04])),
        (0.42, dict(rh=[-0.21, 1.50, 0.30], rd=[0.02, 0.98, 0.10], re=[-0.95, -0.2, 0.0], le=[0.95, -0.1, 0.1], lg=0.24, pel=[0, 0.01, -0.09])),
        (0.58, dict(rh=[-0.17, 1.66, 0.04], rd=[0.03, 0.93, -0.36], lg=0.20, pel=[0, 0.02, -0.13], lf=[0, 0.10, 0.0, 0, 14], rf=[0, 0, 0, 0, 10])),
        (0.68, dict(rh=[-0.17, 1.67, 0.03], rd=[0.03, 0.91, -0.40], lf=[0, 0.12, 0.04, 0, 10])),
        (0.77, dict(rh=[-0.17, 1.60, 0.34], rd=[0.02, 0.92, 0.38], re=[-0.8, -0.6, -0.1], le=[0.8, -0.6, -0.1], pel=[0, -0.07, 0.04], lf=[0.02, 0.06, 0.22, 0, 0], rf=[0, 0, 0, 0, 14])),
        (0.85, dict(rh=[-0.17, 1.22, 0.56], rd=[0.0, 0.16, 0.99], lg=0.24, pel=[0, -0.17, 0.16], lf=[0.02, 0, 0.34, 0, 0], rf=[0, 0, 0, 0, 28])),
        (0.93, dict(rh=[-0.15, 0.96, 0.54], rd=[0.0, -0.28, 0.96], pel=[0, -0.23, 0.19])),
        (1.04, dict(rh=[-0.15, 0.92, 0.52], rd=[0.0, -0.33, 0.94])),
        (1.28, dict(rh=[-0.24, 0.94, 0.22], rd=[0.10, 0.0, 0.99], re=[-0.7, -0.4, -0.6], lg=0.34, pel=[0, -0.08, 0.10], lf=[0.01, 0.03, 0.16, 0, 0], rf=[0, 0, 0, 0, 8])),
        (1.55, None)]


def brigand_backhand(b: Body) -> list:
    """The weapon sinks across the belly to the left hip, the shoulders wound after it, then rips up and out to the right."""
    return [
        (0.0, None),
        (0.24, dict(rh=[0.03, 0.96, 0.36], rd=[0.62, -0.10, 0.78], re=[-0.7, -0.6, 0.3], pel=[0.02, -0.05, 0.0])),
        (0.44, dict(rh=[0.24, 0.90, 0.32], rd=[0.86, -0.38, -0.34], re=[-0.5, -0.4, 0.7], pel=[0.05, -0.12, -0.02], rf=[0, 0, 0, 0, 14])),
        (0.52, dict(rh=[0.25, 0.90, 0.31], rd=[0.85, -0.38, -0.37])),
        (0.61, dict(rh=[0.13, 0.98, 0.47], rd=[0.94, -0.26, 0.22], re=[-0.8, -0.5, 0.3], pel=[0.01, -0.10, 0.06], rf=[-0.04, 0.03, 0.16, 0, 6])),
        (0.69, dict(rh=[-0.20, 1.14, 0.58], rd=[-0.10, 0.10, 0.99], re=[-0.8, -0.6, 0.0], pel=[-0.03, -0.10, 0.18], rf=[-0.06, 0, 0.24, 0, 14], lf=[0, 0, 0.26, 0, 0])),
        (0.77, dict(rh=[-0.52, 1.28, 0.38], rd=[-0.80, 0.26, 0.54], pel=[-0.05, -0.10, 0.22])),
        (0.90, dict(rh=[-0.62, 1.36, 0.14], rd=[-0.88, 0.46, -0.10], pel=[-0.06, -0.09, 0.22])),
        (1.06, dict(rh=[-0.45, 1.20, 0.18], rd=[-0.50, 0.45, 0.74], pel=[-0.01, -0.03, 0.04], rf=[-0.03, 0.02, 0.10, 0, 6])),
        (1.30, None)]


def brigand_lunge(b: Body) -> list:
    """He sinks on the back leg, the weapon drawn low behind the hip with its point at the player, then a long step carries it in."""
    return [
        (0.0, None),
        (0.24, dict(rh=[-0.38, 0.96, -0.04], rd=[-0.06, 0.06, 1.0], re=[-0.5, 0.1, -0.9], pel=[0, -0.10, -0.06])),
        (0.46, dict(rh=[-0.42, 0.90, -0.28], rd=[0.10, 0.10, 0.99], pel=[-0.02, -0.19, -0.13], lf=[0, 0, 0, 0, 16])),
        (0.55, dict(rh=[-0.42, 0.90, -0.30], rd=[0.10, 0.10, 0.99])),
        (0.65, dict(rh=[-0.30, 0.96, 0.10], rd=[0.08, 0.10, 0.99], re=[-0.6, -0.5, -0.6], pel=[0, -0.17, 0.12], lf=[0, 0.07, 0.24, 0, 0], rf=[0, 0, 0, 0, 14])),
        (0.74, dict(rh=[-0.10, 1.06, 0.86], rd=[0.04, 0.10, 0.99], pel=[0.02, -0.21, 0.32], lf=[0, 0, 0.44, 0, 0], rf=[0, 0, 0.02, 0, 34])),
        (0.82, dict(rh=[-0.08, 1.07, 0.93], pel=[0.02, -0.22, 0.35])),
        (0.94, dict(rh=[-0.12, 1.05, 0.76], pel=[0.02, -0.20, 0.32])),
        (1.18, dict(rh=[-0.28, 1.04, 0.28], rd=[-0.05, 0.30, 0.95], pel=[0, -0.08, 0.10], lf=[0, 0.05, 0.16, 0, 4], rf=[0, 0, 0, 0, 10])),
        (1.45, None)]


def brigand_slash(b: Body) -> list:
    """The club goes back over the right shoulder while he sits on the rear leg; then the rear foot passes the front one and the whole side comes round
    with it, down through the player from the upper right to the lower left. The weight runs past the blow before he gathers himself."""
    return [
        (0.0, None),
        (0.16, dict(rh=[-0.42, 1.30, 0.06], rd=[-0.18, 0.95, 0.10], re=[-0.8, -0.4, -0.5], pel=[-0.02, -0.03, -0.05])),
        (0.36, dict(rh=[-0.52, 1.50, -0.14], rd=[-0.42, 0.72, -0.55], re=[-0.8, -0.2, -0.6], pel=[-0.05, -0.08, -0.12], lf=[0, 0, 0, 0, 18])),
        (0.46, dict(rh=[-0.53, 1.52, -0.17], rd=[-0.42, 0.66, -0.62], pel=[-0.05, -0.09, -0.13])),
        (0.55, dict(rh=[-0.44, 1.44, 0.26], rd=[-0.62, 0.70, 0.35], re=[-0.8, -0.5, -0.1], pel=[0.0, -0.08, 0.06],
                    lf=[0, 0, 0, 0, 0], rf=[0.02, 0.09, 0.30, 10, 10])),
        (0.63, dict(rh=[-0.10, 1.18, 0.62], rd=[-0.02, 0.06, 1.0], pel=[0.04, -0.12, 0.22], rf=[0.02, 0.02, 0.56, 14, 0])),
        (0.71, dict(rh=[0.20, 0.92, 0.48], rd=[0.72, -0.42, 0.55], re=[-0.7, -0.6, 0.4], pel=[0.06, -0.15, 0.28], rf=[0.02, 0, 0.60, 14, 0],
                    lf=[0, 0, 0, 0, 22])),
        (0.84, dict(rh=[0.30, 0.82, 0.30], rd=[0.86, -0.46, -0.20], pel=[0.07, -0.16, 0.30])),
        (1.04, dict(rh=[0.14, 0.92, 0.36], rd=[0.62, 0.05, 0.78], re=[-0.8, -0.6, 0.1], pel=[0.04, -0.10, 0.20])),
        (1.24, dict(rh=[-0.20, 1.10, 0.28], rd=[0.10, 0.70, 0.70], pel=[0.01, -0.05, 0.08], rf=[0, 0.05, 0.26, 6, 8], lf=[0, 0, 0, 0, 4])),
        (1.45, None)]


def brigand_overhead(b: Body) -> list:
    """He rears up on the rear leg with the club behind his head, the torch arm flung wide, then falls into it with a stamp of the front foot."""
    return [
        (0.0, None),
        (0.20, dict(rh=[-0.38, 1.46, 0.08], rd=[-0.10, 0.98, -0.10], re=[-0.9, -0.2, -0.2], pel=[-0.01, 0.0, -0.08])),
        (0.44, dict(rh=[-0.28, 1.80, -0.10], rd=[-0.05, 0.42, -0.90], re=[-0.95, 0.1, 0.1], pel=[-0.03, 0.02, -0.16],
                    lf=[0, 0.0, 0.0, 0, 16])),
        (0.58, dict(rh=[-0.27, 1.84, -0.14], rd=[-0.04, 0.32, -0.95], pel=[-0.03, 0.03, -0.18], lf=[0, 0.0, 0.0, 0, 26])),
        (0.67, dict(rh=[-0.27, 1.74, 0.30], rd=[-0.05, 0.94, 0.30], re=[-0.8, -0.6, -0.1], pel=[0, -0.04, 0.05], lf=[0, 0.09, 0.20, 0, 0])),
        (0.75, dict(rh=[-0.20, 1.26, 0.92], rd=[0.0, 0.10, 0.99], re=[-0.8, -0.6, -0.1], pel=[0.02, -0.20, 0.24], lf=[0, 0, 0.36, 0, 0],
                    rf=[0, 0, 0.0, 0, 34])),
        (0.83, dict(rh=[-0.12, 0.84, 0.90], rd=[0.04, -0.46, 0.88], pel=[0.02, -0.27, 0.28])),
        (0.98, dict(rh=[-0.10, 0.78, 0.86], rd=[0.04, -0.52, 0.85], pel=[0.02, -0.28, 0.29])),
        (1.24, dict(rh=[-0.24, 0.96, 0.46], rd=[0.02, 0.20, 0.98], pel=[0, -0.13, 0.16], rf=[0, 0, 0, 0, 14])),
        (1.45, dict(rh=[-0.30, 1.16, 0.26], rd=[0.08, 0.72, 0.70], pel=[0, -0.03, 0.05], lf=[0, 0.05, 0.14, 0, 4], rf=[0, 0, 0, 0, 4])),
        (1.62, None)]


def reel(side: float, deep: float = 1.0):
    """Struck hard from the front, on the body's own left (`side` 1) or right (-1): the push throws head and shoulders back and round within a tenth of
    a second, long before he can answer it; then the rear foot catches him, the knees give, he folds a little over the blow and works himself back up.
    The arms are left to themselves (Loose). The times are those of recorded dodges: 0.1 s of push, furthest at 0.25 s, then the way back.
    No blow, so it has no hit window that counts."""
    def keys(b: Body) -> list:
        k, s = deep, side
        return [
            (0.0, None),
            (0.034, dict(chest=[-9 * k, 5 * s * k, 12 * s * k], head=[-5 * k, 3 * s * k, 7 * s * k], hips=[-1, 0, 2 * s], pel=[0, 0, -0.015 * k])),
            (0.10, dict(chest=[-19 * k, 12 * s * k, 29 * s * k], head=[-25 * k, 13 * s * k, 27 * s * k], hips=[-4, 3 * s, 10 * s], pel=[0.03 * s, -0.02, -0.09 * k], rf=[-0.01, 0.03, -0.06 * k, -3, 10])),
            (0.21, dict(chest=[-19 * k, 14 * s * k, 33 * s * k], head=[-13 * k, 12 * s * k, 31 * s * k], hips=[-6, 5 * s, 15 * s], pel=[0.05 * s, -0.07 * k, -0.21 * k], rf=[-0.03, 0.06, -0.26 * k, -8, 6])),
            (0.33, dict(chest=[-4 * k, 12 * s * k, 25 * s * k], head=[7, 5 * s, 15 * s], hips=[-2, 4 * s, 12 * s], pel=[0.06 * s, -0.14 * k, -0.27 * k], rf=[-0.04, 0, -0.34 * k, -10, 0], lf=[0, 0, 0, 0, 14])),
            (0.50, dict(chest=[13 * k, 7 * s, 12 * s], head=[10, 1 * s, 3 * s], hips=[4, 2 * s, 6 * s], pel=[0.03 * s, -0.15 * k, -0.23 * k], lf=[0, 0.04, -0.10, 0, 6])),
            (0.70, dict(chest=[9, 3 * s, 4 * s], head=[2, 0, 0], hips=[2, 0, 2 * s], pel=[0.01 * s, -0.08, -0.11], rf=[-0.01, 0.05, -0.12, -3, 4], lf=[0, 0, -0.06, 0, 0])),
            (0.90, None)]
    return keys


def jolt(side: float, deep: float = 1.0):
    """The same for a body with a bearing of its own (the monsters, the penitents): everything is measured from that bearing. It is slower to straighten
    up than a man."""
    def keys(b: Body) -> list:
        k, s = deep, side
        return [
            (0.0, None),
            (0.034, dict(chest=[-7 * k, 6 * s * k, 12 * s * k], head=[-5 * k, 4 * s * k, 7 * s * k], hips=[-1, 1 * s, 2 * s], pel=[0, 0, -0.015 * k])),
            (0.11, dict(chest=[-17 * k, 17 * s * k, 32 * s * k], head=[-26 * k, 20 * s * k, 27 * s * k], hips=[-3, 4 * s, 9 * s], pel=[0.03 * s, -0.02, -0.08 * k], rf=[-0.01, 0.03, -0.06 * k, -3, 8])),
            (0.23, dict(chest=[-20 * k, 21 * s * k, 40 * s * k], head=[-13 * k, 23 * s * k, 34 * s * k], hips=[-6, 7 * s, 15 * s], pel=[0.07 * s, -0.07 * k, -0.20 * k], rf=[-0.03, 0.06, -0.22 * k, -8, 6])),
            (0.37, dict(chest=[-5 * k, 17 * s * k, 28 * s * k], head=[10 * k, 12 * s, 14 * s], hips=[-2, 6 * s, 12 * s], pel=[0.07 * s, -0.13 * k, -0.28 * k], rf=[-0.04, 0, -0.32 * k, -10, 0], lf=[0, 0, 0, 0, 14])),
            (0.55, dict(chest=[14 * k, 10 * s, 12 * s], head=[14 * k, 4 * s, 2 * s], hips=[4, 3 * s, 5 * s], pel=[0.04 * s, -0.14 * k, -0.22 * k], lf=[0, 0.04, -0.10 * k, 0, 6])),
            (0.80, dict(chest=[7, 3 * s, 3 * s], head=[2, -3 * s, -3 * s], hips=[1, 0, 0], pel=[0, -0.06, -0.09 * k], rf=[-0.01, 0.05, -0.12 * k, -3, 4], lf=[0, 0, -0.05 * k, 0, 0])),
            (1.05, None)]
    return keys


def _covered(k: float, at: float) -> list:
    """A parry that is held, from second `at` on: he does not freeze behind the blade but sinks and rises on his knees, shifts from the rear leg to the
    front one and lets the point wander toward the player, ready to answer."""
    return [
        (at, dict(rh=[-0.24, 1.33, 0.43], rd=[0.66, 0.72, 0.21], pel=[0.01, -0.16 * k, -0.13 * k], lf=[0, 0, 0, 0, 8], rf=[0, 0, 0, 0, 0])),
        (at + 0.24, dict(rh=[-0.27, 1.29, 0.41], rd=[0.58, 0.77, 0.27], pel=[-0.015, -0.11 * k, -0.09 * k], lf=[0, 0, 0, 0, 3])),
        (at + 0.48, dict(rh=[-0.24, 1.27, 0.45], rd=[0.50, 0.78, 0.37], pel=[0.015, -0.14 * k, -0.04 * k], lf=[0, 0, 0, 0, 0], rf=[0, 0, 0, 0, 7])),
        (at + 0.75, dict(rh=[-0.27, 1.24, 0.42], rd=[0.42, 0.80, 0.42], pel=[0.0, -0.09 * k, -0.05 * k], rf=[0, 0, 0, 0, 4]))]


def parry(deep: float = 1.0, late: float = 0.0):
    """The weapon snaps up aslant before the face, the knees give and the weight goes to the rear leg; the pose is then held, on living legs.
    No blow, so it has no hit window that counts, and it ends in the held pose, not in the stance.
    `late`: seconds more for a weapon that has to come up from beside the knee."""
    def keys(b: Body) -> list:
        k = deep
        return [
            (0.0, None),
            (0.08 + late * 0.6, dict(rh=[-0.27, 1.25, 0.38], rd=[0.30, 0.86, 0.42], re=[-0.8, -0.6, 0.0], pel=[0, -0.06 * k, -0.05 * k])),
            (0.17 + late, dict(rh=[-0.22, 1.36, 0.47], rd=[0.68, 0.71, 0.18], pel=[0.01, -0.14 * k, -0.11 * k], lf=[0, 0, 0, 0, 8])),
            *_covered(k, 0.30 + late)]
    return keys


def jarred(deep: float = 1.0):
    """A blow lands on the raised weapon: it is knocked back at his face, he gives with the elbow and the knees, and shoves it out again.
    From the held parry (jolted() begins there too) back into it."""
    def keys(b: Body) -> list:
        k = deep
        return [
            (0.0, dict(rh=[-0.24, 1.32, 0.43], rd=[0.64, 0.73, 0.23], re=[-0.8, -0.6, 0.0], pel=[0.01, -0.14 * k, -0.11 * k], lf=[0, 0, 0, 0, 6])),
            (0.07, dict(rh=[-0.29, 1.27, 0.27], rd=[0.72, 0.68, -0.12], pel=[-0.01, -0.19 * k, -0.18 * k], lf=[0, 0, 0, 0, 14])),
            (0.15, dict(rh=[-0.30, 1.25, 0.26], rd=[0.73, 0.67, -0.12], pel=[-0.015, -0.20 * k, -0.19 * k])),
            (0.30, dict(rh=[-0.23, 1.32, 0.46], rd=[0.62, 0.74, 0.25], pel=[0.01, -0.15 * k, -0.09 * k], lf=[0, 0, 0, 0, 4])),
            *_covered(k, 0.44)]
    return keys


def with_edge(recipe, roll: float):
    """The same blow for a body with a sword: the blade is rolled while the hand goes back, so that it lands with the edge and not the flat."""
    def keys(b: Body) -> list:
        out = recipe(b)
        for i, share in ((1, 0.5), (2, 1.0), (len(out) - 2, 0.5)):
            out[i][1]["roll"] = roll * share
        return out
    return keys


def zealot_overhead(b: Body) -> list:
    """The club goes straight up at arm's length behind the head, the torch sinks aside; then it falls like a mallet."""
    return [
        (0.0, None),
        (0.24, dict(rh=[-0.42, 1.24, 0.10], rd=[-0.30, 0.50, 0.81], re=[-0.8, -0.5, -0.2], pel=[0, 0, -0.02])),
        (0.44, dict(rh=[-0.32, 1.66, 0.10], rd=[-0.16, 0.98, 0.0], re=[-0.95, 0.1, 0.2], pel=[-0.01, 0.0, -0.06])),
        (0.60, dict(rh=[-0.24, 1.88, -0.02], rd=[-0.06, 0.66, -0.75], pel=[-0.01, 0.01, -0.09], lf=[0, 0, 0, 0, 16])),
        (0.70, dict(rh=[-0.24, 1.88, -0.03], rd=[-0.06, 0.62, -0.78])),
        (0.79, dict(rh=[-0.26, 1.72, 0.30], rd=[-0.05, 0.92, 0.38], pel=[0, -0.08, 0.02], lf=[0, 0.05, 0.16, 0, 0])),
        (0.87, dict(rh=[-0.22, 1.24, 0.58], rd=[0.0, 0.18, 0.98], re=[-0.9, -0.4, -0.1], pel=[0, -0.17, 0.08], lf=[0, 0, 0.28, 0, 0], rf=[0, 0, 0, 0, 24])),
        (0.95, dict(rh=[-0.16, 0.92, 0.52], rd=[0.04, -0.34, 0.94], pel=[0, -0.21, 0.10])),
        (1.05, dict(rh=[-0.15, 0.89, 0.51], rd=[0.04, -0.38, 0.92])),
        (1.30, dict(rh=[-0.28, 0.92, 0.14], rd=[0.0, -0.14, 0.99], pel=[0, -0.07, 0.04], lf=[0, 0.02, 0.12, 0, 0], rf=[0, 0, 0, 0, 8])),
        (1.60, None)]


def zealot_backhand(b: Body) -> list:
    """The club is laid back over the LEFT shoulder, the elbow at the player, then cut flat across to the right at chest height."""
    return [
        (0.0, None),
        (0.22, dict(rh=[-0.12, 1.16, 0.30], rd=[0.20, 0.55, 0.81], re=[-0.8, -0.5, 0.2], pel=[0.01, -0.02, 0])),
        (0.42, dict(rh=[0.15, 1.40, 0.30], rd=[0.72, 0.50, -0.48], re=[-0.5, -0.2, 0.8], pel=[0.05, -0.06, -0.03], rf=[0, 0, 0, 0, 14])),
        (0.50, dict(rh=[0.16, 1.40, 0.29], rd=[0.72, 0.48, -0.51])),
        (0.59, dict(rh=[0.08, 1.33, 0.46], rd=[0.96, 0.22, 0.12], re=[-0.8, -0.3, 0.4], pel=[0.02, -0.07, 0.06], rf=[-0.03, 0.03, 0.20, 0, 4])),
        (0.67, dict(rh=[-0.22, 1.24, 0.56], rd=[-0.06, 0.0, 1.0], re=[-0.8, -0.6, 0.0], pel=[-0.02, -0.07, 0.10], rf=[-0.04, 0, 0.32, 0, 0])),
        (0.75, dict(rh=[-0.50, 1.18, 0.34], rd=[-0.84, -0.06, 0.54])),
        (0.86, dict(rh=[-0.58, 1.14, 0.14], rd=[-0.96, -0.10, 0.18])),
        (1.05, dict(rh=[-0.44, 1.02, 0.02], rd=[-0.45, -0.06, 0.89], pel=[-0.01, -0.03, 0.05], rf=[-0.02, 0.03, 0.14, 0, 6])),
        (1.35, None)]


def watchman_overhead(b: Body) -> list:
    """Both hands on the hilt, the sword raised high over the head with the point behind; the whole body steps into the cut."""
    return [
        (0.0, None),
        (0.24, dict(rh=[-0.20, 1.20, 0.46], rd=[-0.12, 0.62, 0.77], re=[-0.8, -0.5, 0.0], le=[0.8, -0.5, 0.1], pel=[0, 0, -0.02])),
        (0.44, dict(rh=[-0.13, 1.58, 0.44], rd=[-0.05, 0.99, 0.05], re=[-0.95, 0.0, 0.25], le=[0.95, 0.0, 0.25], pel=[0, 0.01, -0.05])),
        (0.60, dict(rh=[-0.08, 1.74, 0.08], rd=[0.0, 0.68, -0.73], pel=[0, 0.02, -0.08], lf=[0, 0, 0, 0, 18])),
        (0.70, dict(rh=[-0.08, 1.75, 0.07], rd=[0.0, 0.64, -0.77])),
        (0.79, dict(rh=[-0.11, 1.68, 0.32], rd=[0.0, 0.99, 0.10], re=[-0.8, -0.6, -0.1], le=[0.8, -0.6, -0.1], pel=[0, -0.07, 0.02], lf=[0, 0.05, 0.16, 0, 0])),
        (0.87, dict(rh=[-0.12, 1.28, 0.74], rd=[0.0, 0.16, 0.99], re=[-0.8, -0.6, 0.0], le=[0.8, -0.6, 0.0], pel=[0, -0.16, 0.09], lf=[0, 0, 0.32, 0, 0],
                    rf=[0, 0, 0, 0, 26])),
        (0.95, dict(rh=[-0.10, 0.96, 0.70], rd=[0.02, -0.38, 0.92], pel=[0, -0.20, 0.11])),
        (1.05, dict(rh=[-0.10, 0.92, 0.68], rd=[0.02, -0.43, 0.90])),
        (1.30, dict(rh=[-0.24, 0.93, 0.14], rd=[-0.05, -0.20, 0.98], pel=[0, -0.06, 0.05], lf=[0, 0.02, 0.14, 0, 0], rf=[0, 0, 0, 0, 8])),
        (1.60, None)]


def watchman_thrust(b: Body) -> list:
    """The sword drawn back level beside the right ear, its point at the player's face, the free hand held out before him; then one long thrust."""
    return [
        (0.0, None),
        (0.22, dict(rh=[-0.40, 1.20, 0.02], rd=[-0.05, 0.20, 0.98], re=[-0.8, -0.3, -0.5], lw=0.5, pel=[0, -0.03, -0.04])),
        (0.42, dict(rh=[-0.34, 1.50, -0.12], rd=[0.10, -0.06, 0.99], re=[-0.8, 0.2, -0.6], lw=0, pel=[-0.02, -0.08, -0.10],
                    lf=[0, 0, 0, 0, 16])),
        (0.51, dict(rh=[-0.34, 1.50, -0.14], rd=[0.10, -0.06, 0.99])),
        (0.60, dict(rh=[-0.28, 1.44, 0.26], rd=[0.09, -0.08, 0.99], re=[-0.8, -0.2, -0.3], pel=[0, -0.10, 0.08], lf=[0, 0.06, 0.24, 0, 0], rf=[0, 0, 0, 0, 12])),
        (0.69, dict(rh=[-0.08, 1.33, 0.78], rd=[0.05, -0.10, 0.99], pel=[0.01, -0.14, 0.24], lf=[0, 0, 0.42, 0, 0], rf=[0, 0, 0, 0, 30])),
        (0.77, dict(rh=[-0.06, 1.32, 0.85], pel=[0.01, -0.15, 0.27])),
        (0.88, dict(rh=[-0.10, 1.28, 0.74], pel=[0.01, -0.14, 0.24])),
        (1.12, dict(rh=[-0.30, 1.04, 0.16], rd=[-0.05, -0.02, 1.0], pel=[0, -0.05, 0.08], lf=[0, 0.04, 0.16, 0, 4], rf=[0, 0, 0, 0, 8])),
        (1.42, None)]


def villager_thrust(b: Body) -> list:
    """The pole drawn back past the hip in both hands while he sits on the rear leg, then driven out with a long step, the rear leg straight behind it."""
    return [
        (0.0, None),
        (0.24, dict(rh=[-0.34, 1.02, -0.18], rd=[0.20, 0.12, 0.97], re=[-0.5, 0.1, -0.9], pel=[0, -0.05, -0.08])),
        (0.46, dict(rh=[-0.38, 1.04, -0.34], rd=[0.20, 0.10, 0.97], pel=[-0.01, -0.12, -0.17], lf=[0, 0, 0, 0, 16])),
        (0.54, dict(rh=[-0.38, 1.04, -0.36], pel=[-0.01, -0.12, -0.18])),
        (0.64, dict(rh=[-0.28, 1.06, 0.04], rd=[0.14, 0.12, 0.98], re=[-0.7, -0.4, -0.6], pel=[0, -0.12, 0.08], lf=[0, 0.07, 0.24, 0, 0], rf=[0, 0, 0, 0, 14])),
        (0.73, dict(rh=[-0.12, 1.14, 0.58], rd=[0.07, 0.12, 0.99], lg=0.24, pel=[0.02, -0.16, 0.26], lf=[0, 0, 0.40, 0, 0], rf=[0, 0, 0.02, 0, 32])),
        (0.82, dict(rh=[-0.10, 1.15, 0.63], pel=[0.02, -0.17, 0.28])),
        (0.94, dict(rh=[-0.13, 1.12, 0.44], pel=[0.02, -0.15, 0.25])),
        (1.18, dict(rh=[-0.26, 1.02, 0.02], rd=[0.18, 0.18, 0.96], lg=0.36, pel=[0, -0.05, 0.08], lf=[0, 0.05, 0.16, 0, 4], rf=[0, 0, 0, 0, 8])),
        (1.45, None)]


def zealot_slash(b: Body) -> list:
    """From the shoulder the club drops back and low, then a stamp of the front foot flings it flat round at the ribs; the torch arm is thrown back for it."""
    return [
        (0.0, None),
        (0.20, dict(rh=[-0.50, 1.26, -0.10], rd=[-0.62, 0.42, -0.66], re=[-0.7, -0.3, -0.7], pel=[-0.03, -0.03, -0.07])),
        (0.42, dict(rh=[-0.56, 1.12, -0.26], rd=[-0.80, 0.04, -0.60], pel=[-0.06, -0.09, -0.12], lf=[0, 0.09, -0.02, 0, 10])),
        (0.50, dict(rh=[-0.57, 1.11, -0.28], rd=[-0.79, 0.02, -0.62], lf=[0, 0.12, 0.05, 0, 6])),
        (0.60, dict(rh=[-0.46, 1.12, 0.26], rd=[-0.90, 0.05, 0.43], re=[-0.7, -0.5, -0.5], pel=[0, -0.10, 0.06], lf=[0, 0.02, 0.26, 0, 0])),
        (0.68, dict(rh=[-0.12, 1.12, 0.60], rd=[-0.05, 0.05, 1.0], re=[-0.8, -0.6, 0.0], pel=[0.04, -0.14, 0.18], lf=[0, 0, 0.32, 0, 0], rf=[0, 0, 0, 0, 24])),
        (0.76, dict(rh=[0.20, 1.10, 0.46], rd=[0.82, 0.02, 0.57], re=[-0.7, -0.6, 0.4], pel=[0.06, -0.14, 0.22])),
        (0.90, dict(rh=[0.28, 1.12, 0.28], rd=[0.94, 0.12, -0.32], pel=[0.06, -0.13, 0.22])),
        (1.12, dict(rh=[0.02, 1.16, 0.36], rd=[0.40, 0.70, 0.59], re=[-0.8, -0.6, 0.0], pel=[0.03, -0.06, 0.10], lf=[0, 0.05, 0.14, 0, 4], rf=[0, 0, 0, 0, 8])),
        (1.42, None)]


def watchman_slash(b: Body) -> list:
    """Both hands on the hilt: the sword is gathered at the right shoulder, the rear foot passes, and the cut falls through to the left hip."""
    return [
        (0.0, None),
        (0.20, dict(rh=[-0.30, 1.24, 0.16], rd=[-0.10, 0.97, 0.10], re=[-0.8, -0.5, -0.3], le=[0.6, -0.8, 0.1], pel=[-0.02, -0.03, -0.05])),
        (0.38, dict(rh=[-0.36, 1.38, 0.02], rd=[-0.22, 0.82, -0.53], pel=[-0.04, -0.06, -0.10], lf=[0, 0, 0, 0, 16])),
        (0.46, dict(rh=[-0.36, 1.39, 0.01], rd=[-0.23, 0.79, -0.57])),
        (0.55, dict(rh=[-0.26, 1.36, 0.40], rd=[-0.40, 0.86, 0.32], pel=[0, -0.07, 0.06], lf=[0, 0, 0, 0, 0], rf=[0.02, 0.08, 0.28, 10, 8])),
        (0.63, dict(rh=[-0.06, 1.16, 0.66], rd=[-0.05, 0.08, 0.99], re=[-0.9, -0.4, 0.0], pel=[0.03, -0.11, 0.20], rf=[0.02, 0.01, 0.52, 14, 0])),
        (0.71, dict(rh=[0.12, 0.92, 0.58], rd=[0.60, -0.48, 0.64], re=[-0.8, -0.5, 0.3], pel=[0.05, -0.14, 0.25], rf=[0.02, 0, 0.56, 14, 0], lf=[0, 0, 0, 0, 20])),
        (0.82, dict(rh=[0.18, 0.84, 0.46], rd=[0.74, -0.62, 0.25], pel=[0.05, -0.15, 0.27])),
        (1.02, dict(rh=[0.08, 0.92, 0.44], rd=[0.42, 0.10, 0.90], pel=[0.03, -0.08, 0.18])),
        (1.22, dict(rh=[-0.04, 1.02, 0.34], rd=[0.12, 0.55, 0.83], pel=[0.01, -0.03, 0.08], rf=[0, 0.05, 0.24, 6, 8], lf=[0, 0, 0, 0, 4])),
        (1.42, None)]


# ------------------------------------------------------------------------------------------------ the recorded fighters under them
# (hips, chest, head) = [bend forward, lean left, turn left]; Z where the recording is enough. The marks pair the blow's guard, its hold, its fastest
# moment and the end of its follow-through with the frames of the take where the fighter is there.
Z = [0, 0, 0]


def hook(hold: float, hit: float, end: float, more: list, gain: tuple = (0.52, 0.60, 0.8), arm: float | None = 0.5) -> Under:
    """A swing from the right that the rear side carries: a hook of the rear hand, seen in the mirror."""
    return Under("accad:E5_HookLeft", [(0, 31), (hold, 45), (hit, 55), (hit + 0.25, 70), (end, 122)], line=50.0, mirror=True, gain=gain, more=more, arm=arm)


def cross(hold: float, hit: float, end: float, more: list, gain: tuple = (0.45, 0.52, 0.8), arm: float | None = 0.5) -> Under:
    """A thrust: a straight punch of the rear hand."""
    return Under("accad:E4_CrossRight", [(0, 20), (hold, 26), (hit, 38), (hit + 0.22, 51), (end, 95)], line=50.0, gain=gain, more=more, arm=arm)


def chop(hold: float, hit: float, end: float, more: list, gain: tuple = (1.0, 1.0, 0.5), free: Under | None = None) -> Under:
    """A blow from overhead: a man who splits wood. Both his hands are on the handle, so a free arm comes from another take."""
    return Under("cmu:79_01", [(0, 14), (hold - 0.12, 50), (hold, 53), (hit, 62), (hit + 0.10, 68), (hit + 0.24, 71), (end, 74)], gain=gain, more=more, arm=None, free=free)


def swing(hold: float, hit: float, end: float, more: list, gain: tuple = (0.38, 0.42, 0.4)) -> Under:
    """A flat swing of both hands: a baseball player, who turns twice as far as a man with a pole should."""
    return Under("cmu:124_07", [(0, 141), (hold, 153), (hit, 169), (hit + 0.16, 179), (end, 190)], line=80.0, gain=gain, more=more, arm=None)


def backfist(hold: float, hit: float, end: float, more: list, arm: float = 0.5) -> Under:
    """A blow from the left: the recorded one comes from the elbow alone, so the turn of the body is nearly all in `more`."""
    return Under("accad:E12_BackfistRight", [(0, 36), (hold, 46), (hit, 51), (hit + 0.22, 66), (end, 75)], line=-50.0, more=more, arm=arm)


def balance(hold: float, hit: float, end: float, arm: float = 0.5) -> Under:
    """The free arm alone, of a lead-hand hook: out and up while he coils, back in as the chest comes round."""
    return Under("accad:E6_HookRight", [(0, 26), (hold, 56), (hit, 64), (hit + 0.21, 76), (end, 121)], line=-50.0, arm=arm)


def guard_up(arm: float | None = 0.4, gain: tuple = (0.7, 0.7, 0.8)) -> Under:
    """The body behind a parry to the left, taken at three times the pace of the practice it was recorded in, and how it works on while it is held."""
    return Under("bath:04.0", [(0, 52), (0.17, 78), (1.05, 124)], line=26.0, gain=gain, more=[(0, Z, Z, Z), (0.16, Z, [2, 2, -6], Z), (1.05, Z, [2, 2, -4], Z)], arm=arm, stays=True)


def jolted(arm: float | None = 0.4, gain: tuple = (0.7, 0.7, 0.8)) -> Under:
    """The body behind that parry when the blow lands on it: chest and head are thrown back, then come forward again."""
    return Under("bath:04.0", [(-0.30, 52), (0.0, 82), (1.19, 124)], line=26.0, gain=gain, arm=arm, stays=True,
                 more=[(0, Z, [2, 2, -6], Z), (0.08, [-3, 0, -5], [-9, -3, -17], [-6, -3, -4]), (0.16, [-3, 0, -5], [-10, -3, -18], [1, -2, -3]), (0.32, [1, 0, 1], [5, 2, -2], Z), (0.60, Z, [2, 2, -5], Z), (1.19, Z, [2, 2, -4], Z)])


class Calmed:
    """A blow of the bought libraries (or of enemy_clips.py), kept as it is but for its leaps (mocap/settle.py). `hit`: its hit window. `slower`: a clip that
    rushes takes this much longer. `keys`: how many sixtieths of a second are looked at on either side."""

    def __init__(self, old: str, hit: tuple | None = None, slower: float = 1.0, keys: int = 4):
        self.old, self.hit, self.slower, self.keys = old, hit, slower, keys

    def bake(self, body: Body) -> tuple[dict, dict]:
        local, pelvis = body.sk.pose_of(body.clips[self.old])
        was = body.sk.to_root(pelvis)
        if self.slower != 1.0:
            frames = int(round((len(was) - 1) * self.slower))
            at = np.linspace(0, len(was) - 1, frames + 1)
            low = np.minimum(at.astype(int), len(was) - 2)
            part = (at - low)[:, None]
            was = was[low] * (1 - part) + was[low + 1] * part
            q = quat.continuous(quat.from_matrix(local))
            q = q[low] * (1 - part[:, None]) + q[low + 1] * part[:, None]
            local = quat.to_matrix(q / np.linalg.norm(q, axis=-1, keepdims=True))
        now = was.copy()
        whole = settle.settle(body.sk, local, now, blow=self.keys)
        clip = as_clip(body.sk, whole, now, self.hit)
        leaps = [np.degrees(np.linalg.norm(np.diff(turning(m), axis=0), axis=-1).max()) * HZ for m in (local, whole)]
        return clip, {"calmed": self.old, "leap_dps": [round(v) for v in leaps]}


def turning(m: np.ndarray) -> np.ndarray:
    """The turn from key to key (keys - 1, bones, 3), axis times angle."""
    d = m[1:] @ np.swapaxes(m[:-1], -1, -2)
    axis = np.stack([d[..., 2, 1] - d[..., 1, 2], d[..., 0, 2] - d[..., 2, 0], d[..., 1, 0] - d[..., 0, 1]], -1)
    sine = np.linalg.norm(axis, axis=-1, keepdims=True)
    return axis / np.maximum(sine, 1e-9) * np.arctan2(sine / 2, (np.trace(d, axis1=-2, axis2=-1)[..., None] - 1) / 2)


def as_clip(sk: Skeleton, local: np.ndarray, pelvis_in_root: np.ndarray, hit: tuple | list | None) -> dict:
    whole = quat.continuous(quat.from_matrix(local))
    clip = {"length": round((len(local) - 1) / HZ, 5), "pelvis": np.round(pelvis_in_root, 5).tolist(), "rot": {}}
    if hit is not None:
        clip["hit"] = list(hit)
    for i, bone in enumerate(sk.names):
        if bone == "root":
            continue
        q = np.round(whole[:, i], 5)
        clip["rot"][bone] = q[:1].tolist() if np.abs(q - q[0]).max() < 2e-5 else q.tolist()
    return clip


SLASH = hook(0.46, 0.63, 1.45, [(0, Z, Z, Z), (0.36, [0, 0, -17], [-7, -7, -36], [2, 3, 6]), (0.46, [0, 0, -19], [-9, -8, -41], [2, 3, 7]), (0.68, Z, Z, Z), (1.45, Z, Z, Z)])
SMASH = chop(0.58, 0.75, 1.62, [(0, Z, Z, Z), (0.44, [-5, 0, -8], [-14, -4, -12], [4, 0, 4]), (0.58, [-6, 0, -9], [-17, -4, -14], [5, 0, 5]), (0.80, [4, 0, 5], [4, 2, 12], [-6, 0, 0]),
                                (1.0, [4, 0, 5], [6, 2, 13], [-6, 0, 0]), (1.62, Z, Z, Z)], free=balance(0.58, 0.75, 1.62))
BACKHAND = backfist(0.52, 0.69, 1.30, [(0, Z, Z, Z), (0.44, [0, 0, 22], [13, 5, 62], [2, 0, 6]), (0.52, [0, 0, 24], [14, 5, 67], [2, 0, 7]), (0.92, [0, 0, -16], [-4, -7, -44], [0, 0, 5]), (1.30, Z, Z, Z)])
LUNGE = cross(0.55, 0.74, 1.45, [(0, Z, Z, Z), (0.46, [0, 0, -18], [12, -3, -34], [-4, 0, 5]), (0.55, [0, 0, -20], [13, -3, -38], [-4, 0, 6]), (0.78, Z, [2, 0, 0], [-4, 0, 0]), (1.45, Z, Z, Z)])

SETS: dict = {
    "villager": [
        ("Villager_Stab", "villager", villager_thrust, cross(0.54, 0.73, 1.45, [(0, Z, Z, Z), (0.46, [0, 0, -13], [6, -3, -24], [-2, 0, 5]), (0.54, [0, 0, -14], [7, -3, -27], [-2, 0, 5]), (0.78, Z, Z, [-4, 0, 0]), (1.45, Z, Z, Z)],
                                                              gain=(0.30, 0.34, 0.6), arm=None)),
        ("Villager_Sweep", "villager", villager_sweep, swing(0.54, 0.74, 1.38, [(0, Z, Z, Z), (0.46, [0, 0, -28], [0, -4, -56], [2, 0, 9]), (0.54, [0, 0, -31], [0, -4, -61], [2, 0, 10]), (0.80, Z, [8, 0, 0], Z), (0.95, Z, [9, 0, 0], Z), (1.38, Z, Z, Z)])),
        ("Villager_Chop", "villager", villager_chop, chop(0.68, 0.86, 1.55, [(0, Z, Z, Z), (0.58, [-3, 0, 0], [-12, 0, 0], [0, 0, 2]), (0.68, [-3, 0, 0], [-14, 0, 0], [0, 0, 2]), (0.90, [2, 0, 0], [0, 0, 0], [-5, 0, 0]), (1.55, Z, Z, Z)])),
        ("Villager_Reel_L", "villager", reel(1.0, 1.1), Loose(0.10, "r")), ("Villager_Reel_R", "villager", reel(-1.0, 1.1), Loose(0.10, "r")),
        ("Villager_Punch", "villager", Calmed("Zombie_Scratch", (0.50, 0.66), keys=11))],
    "brigand": [
        ("Brigand_Slash", "brigand", brigand_slash, SLASH), ("Brigand_Smash", "brigand", brigand_overhead, SMASH),
        ("Brigand_Reel_L", "brigand", reel(1.0), Loose()), ("Brigand_Reel_R", "brigand", reel(-1.0), Loose()), ("Brigand_Parry", "brigand", parry(), guard_up()), ("Brigand_Parry_Hit", "brigand", jarred(), jolted()),
        ("Brigand_Backhand", "brigand", brigand_backhand, BACKHAND), ("Brigand_Lunge", "brigand", brigand_lunge, LUNGE),
        ("Brigand_Elite_Slash", "elite_brigand", with_edge(brigand_slash, -14.0), SLASH), ("Brigand_Elite_Smash", "elite_brigand", with_edge(brigand_overhead, 23.0), SMASH),
        ("Brigand_Elite_Reel_L", "elite_brigand", reel(1.0, 0.75), Loose(0.07)), ("Brigand_Elite_Reel_R", "elite_brigand", reel(-1.0, 0.75), Loose(0.07)),
        ("Brigand_Elite_Parry", "elite_brigand", parry(0.85), guard_up()), ("Brigand_Elite_Parry_Hit", "elite_brigand", jarred(0.85), jolted()),
        ("Brigand_Elite_Backhand", "elite_brigand", with_edge(brigand_backhand, -111.0), BACKHAND), ("Brigand_Elite_Lunge", "elite_brigand", with_edge(brigand_lunge, 141.0), LUNGE),
        ("Brigand_Punch", "brigand", Calmed("Brigand_Thrust", (0.39, 0.56)))],
    "zealot": [
        ("Zealot_Slash", "zealot", zealot_slash, hook(0.50, 0.68, 1.42, [(0, Z, Z, Z), (0.42, [0, 0, -21], [2, -5, -42], [0, 0, 7]), (0.50, [0, 0, -23], [2, -5, -46], [0, 0, 7]), (0.74, Z, Z, Z), (1.42, Z, Z, Z)], arm=0.3)),
        ("Zealot_Overhead", "zealot", zealot_overhead, chop(0.70, 0.87, 1.60, [(0, Z, Z, Z), (0.60, [-3, 0, -5], [-10, 5, -14], [-2, 0, 5]), (0.70, [-3, 0, -6], [-12, 5, -16], [-2, 0, 6]), (0.92, Z, [0, 0, 8], [-5, 0, 0]), (1.60, Z, Z, Z)],
                                                             free=balance(0.70, 0.87, 1.60, 0.3))),
        ("Zealot_Backhand", "zealot", zealot_backhand, backfist(0.50, 0.67, 1.35, [(0, Z, Z, Z), (0.42, [0, 0, 18], [4, 4, 46], [2, 0, 4]), (0.50, [0, 0, 20], [4, 4, 51], [2, 0, 5]), (0.88, [0, 0, -13], [6, 0, -46], [0, 0, 0]), (1.35, Z, Z, Z)], arm=0.3)),
        ("Zealot_Reel_L", "zealot", reel(1.0), Loose()), ("Zealot_Reel_R", "zealot", reel(-1.0), Loose()), ("Zealot_Parry", "zealot", parry(), guard_up(0.3)),
        ("Zealot_Parry_Hit", "zealot", jarred(), jolted(0.3)),
        ("Zealot_Punch", "zealot", Calmed("Pole_Thrust", (0.33, 0.48)))],
    "watchman": [
        ("Watchman_Slash", "watchman", with_edge(watchman_slash, -95.0), hook(0.46, 0.63, 1.42, [(0, Z, Z, Z), (0.38, [0, 0, -16], [-6, -5, -32], [0, 0, 7]), (0.46, [0, 0, -18], [-7, -5, -36], [0, 0, 8]), (0.69, Z, Z, Z), (1.42, Z, Z, Z)],
                                                                               gain=(0.42, 0.44, 0.7), arm=None)),
        ("Watchman_Overhead", "watchman", with_edge(watchman_overhead, -104.0), chop(0.70, 0.87, 1.60, [(0, Z, Z, Z), (0.60, [-3, 0, 0], [-10, 0, 0], [-3, 0, 0]), (0.70, [-3, 0, 0], [-12, 0, 0], [-3, 0, 0]), (0.92, Z, Z, [-4, 0, 0]), (1.60, Z, Z, Z)])),
        ("Watchman_Thrust", "watchman", with_edge(watchman_thrust, 19.0), cross(0.51, 0.70, 1.42, [(0, Z, Z, Z), (0.42, [0, 0, -22], [2, -3, -41], [0, 0, 4]), (0.51, [0, 0, -24], [2, -3, -45], [0, 0, 5]), (0.74, Z, Z, [-3, 0, 0]), (1.42, Z, Z, Z)])),
        ("Watchman_Reel_L", "watchman", reel(1.0, 0.85), Loose(0.07, "r")), ("Watchman_Reel_R", "watchman", reel(-1.0, 0.85), Loose(0.07, "r")),
        ("Watchman_Parry", "watchman", parry(), guard_up(None)), ("Watchman_Parry_Hit", "watchman", jarred(), jolted(None)),
        ("Watchman_Punch", "watchman", Calmed("Pole_Thrust", (0.33, 0.48)))],
    "penitent": [("Penitent_Reel_L", "penitent", jolt(1.0, 1.0), Loose()), ("Penitent_Reel_R", "penitent", jolt(-1.0, 1.0), Loose()),
        ("Penitent_Lash", "penitent", Calmed("Penitent_Flail", (0.22, 0.37))), ("Penitent_Club", "penitent", Calmed("Penitent_Slam", (0.56, 0.71), keys=6))],
    "revived": [("Revived_Reel_L", "revived", jolt(1.0, 0.9), Loose()), ("Revived_Reel_R", "revived", jolt(-1.0, 0.9), Loose()),
                ("Revived_Elite_Parry", "elite_revived", parry(0.6), guard_up()), ("Revived_Elite_Parry_Hit", "elite_revived", jarred(0.6), jolted()),
        ("Revived_Rake", "revived", Calmed("Revived_Smite", (0.90, 1.12), keys=6)), ("Revived_Elite_Smite", "elite_revived", Calmed("Revived_Smite", (0.90, 1.12), keys=6)),
        ("Revived_Elite_Slash", "elite_revived", Calmed("Sword_Attack", (0.43, 0.62), slower=1.3, keys=9)), ("Revived_Elite_Punch", "elite_revived", Calmed("Pole_Thrust", (0.33, 0.48)))],
    "struck": [("Struck_Reel_L", "struck", jolt(1.0, 1.1), Loose()), ("Struck_Reel_R", "struck", jolt(-1.0, 1.1), Loose()),
               ("Struck_Elite_Parry", "elite_struck", parry(0.6, 0.08), guard_up()), ("Struck_Elite_Parry_Hit", "elite_struck", jarred(0.6), jolted()),
        ("Struck_Rake", "struck", Calmed("Struck_Flail", (0.28, 0.58))), ("Struck_Elite_Chain", "elite_struck", Calmed("Struck_Chain", (0.63, 0.83))),
        ("Struck_Elite_Slam", "elite_struck", Calmed("Struck_Slam", (0.86, 1.10), keys=8)), ("Struck_Elite_Bite", "elite_struck", Calmed("Struck_Bite", (0.39, 0.55)))],
    "thrall": [("Thrall_Reel_L", "thrall", jolt(1.0, 0.7), Loose()), ("Thrall_Reel_R", "thrall", jolt(-1.0, 0.7), Loose()),
        ("Thrall_Grasp", "thrall", Calmed("Zombie_Scratch", (0.52, 0.72), keys=9))],
    "sister": [("Sister_Reel_L", "sister", jolt(1.0, 0.8), Loose()), ("Sister_Reel_R", "sister", jolt(-1.0, 0.8), Loose()),
        ("Sister_Scratch", "sister", Calmed("Zombie_Scratch", (0.51, 0.66), keys=9)), ("Sister_Tear", "sister", Calmed("Melee_Hook", (0.50, 0.66), slower=2.6, keys=10))],
    "cross_bearer": [("Cross_Reel_L", "cross_bearer", jolt(1.0, 0.6)), ("Cross_Reel_R", "cross_bearer", jolt(-1.0, 0.6)),
        ("Cross_Swing", "cross_bearer", Calmed("Cross_Sweep", (0.33, 0.48))), ("Cross_Down", "cross_bearer", Calmed("Cross_Topple", (0.60, 0.75))),
        ("Cross_Thrust", "cross_bearer", Calmed("Cross_Attack", (0.64, 0.95)))],
    "demon": [("Demon_Reel_L", "demon", jolt(1.0, 0.4), Loose()), ("Demon_Reel_R", "demon", jolt(-1.0, 0.4), Loose()),
        ("Demon_Rake", "demon", Calmed("Demon_Smash", (0.72, 0.98)))],
    "shared": [("Knocked_Down", "villager", Calmed("Hit_Knockback", keys=9))],          # goes into the shared library: every body falls by it
}


def main() -> None:
    dump = Path(sys.argv[1])
    FOLDERS.update({name: Path(sys.argv[2]) / name for name in ("accad", "bath", "cmu")})
    for name in sys.argv[3:] or SETS:
        clips, bodies = {}, {}
        for clip, archetype, recipe, *under in SETS[name]:
            body = bodies.setdefault(archetype, Body(dump, archetype))
            clips[clip], says = recipe.bake(body) if isinstance(recipe, Calmed) else body.bake(recipe(body), under[0] if under else None)
            clips[clip]["report"] = says
            print(f"[BLOW] {clip} {says}")
        path = OUT / f"{name}_blows.json"
        path.write_text(json.dumps({"set": name, "hz": HZ, "clips": clips}, separators=(",", ":")) + "\n", encoding="utf-8", newline="\n")


if __name__ == "__main__":
    main()
