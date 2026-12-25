"""Authored blows of the human enemies: villager, brigand (and the elite), zealot, watchman, penitent. Plain numpy, no Blender, deterministic.

Run: godot --headless --path . res://tools/import/blow_dump.tscn -- --out=<dump folder>       (skeletons, weapon mounts, guard poses)
     python3 tools/forge/enemy_blows.py <dump folder> [set ...]                                  (writes <set>_blows.json beside the clip sets)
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
The first and the last key of every blow are the guard itself (the first frame of the body's idle), so it starts and ends with no jump.
"""
from __future__ import annotations

import json
import sys
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent / "mocap"))
import quat  # noqa: E402
from skeleton import Skeleton  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "assets" / "forged" / "characters" / "clips"
HZ = 60
HIT_BEFORE_S = 0.07        # the hit window: from this long before the tip's fastest moment...
HIT_AFTER_S = 0.09         # ...to this long after it
LONGEST = 0.9985           # a limb is never stretched past this share of its length
ARM_FREE = 0.86            # an arm follows its hand exactly up to this share of its length, and softly up to...
ARM_LONGEST = 0.975        # ...this one, however far off the key asks for the hand
FOREARM_TWIST = 0.5        # the share of a turn of the hand about the forearm that the forearm takes
CLAVICLE_RAISE = 24.0      # degrees the shoulder goes up with a hand held half a metre above it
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
        local, pelvis = self.sk.pose_of(data["clips"][guard])
        self.local, self.pelvis = local[0], pelvis[0]
        r, p = self.sk.fk(local[:1], self.sk.to_root(pelvis[:1]))
        self.R, self.P = r[0], p[0]
        self.guard = self._guard()

    def at(self, bone: str) -> np.ndarray:
        return self.P[self.sk.index[bone]]

    def _pole(self, a: str, b: str, c: str) -> np.ndarray:
        """Where the middle joint points, seen from the line between the ends."""
        start, mid, end = self.at(a), self.at(b), self.at(c)
        along = unit(end - start)
        off = (mid - start) - along * ((mid - start) @ along)
        return unit(off)

    def _guard(self) -> dict:
        z3, z5 = np.zeros(3), np.zeros(5)
        return {"rh": self.at("hand_r"), "roll": np.zeros(1), "rd": unit(self.R[self.sk.index["hand_r"]] @ self.shaft), "re": self._pole("upperarm_r", "lowerarm_r", "hand_r"),
                "lh": self.at("hand_l"), "le": self._pole("upperarm_l", "lowerarm_l", "hand_l"), "lw": np.zeros(1), "lg": np.array([0.35]),
                "chest": z3, "hips": z3, "head": z3, "pel": z3, "lf": z5, "rf": z5}

    # ---- one frame
    def pose(self, c: dict, worst: dict) -> tuple[np.ndarray, np.ndarray]:
        sk, ix = self.sk, self.sk.index
        R = self.R.copy()
        P = self.P.copy()
        done = np.zeros(len(sk.names), bool)
        turned = {"root": np.eye(3)}
        hips, chest, head = turn(c["hips"]), c["chest"], turn(c["head"])
        turned["pelvis"] = hips
        for i, share in ((1, 1 / 3), (2, 2 / 3), (3, 1.0)):
            turned[f"spine_0{i}"] = turn(c["hips"] * (1 - share) + chest * share)
        turned["neck_01"] = turn(c["head"] * 0.5 + chest * 0.5)
        turned["Head"] = head

        def place(name: str, rotation: np.ndarray) -> None:
            i, p = ix[name], sk.parents[ix[name]]
            R[i] = rotation
            if name != "pelvis" and p >= 0:
                P[i] = P[p] + R[p] @ sk.rest_offset[i]
            done[i] = True

        P[ix["pelvis"]] = self.P[ix["pelvis"]] + c["pel"]
        done[ix["root"]] = True
        for name in ("pelvis", "spine_01", "spine_02", "spine_03", "neck_01", "Head"):
            place(name, turned[name] @ self.R[ix[name]])
        up = turned["spine_03"]
        for side, s in (("r", 1.0), ("l", -1.0)):
            clav = f"clavicle_{side}"
            joint = P[ix["spine_03"]] + R[ix["spine_03"]] @ sk.rest_offset[ix[clav]]
            wrist = c["rh"] if side == "r" else c["lh"]
            high = np.clip((wrist[1] - joint[1]) / 0.5, 0.0, 1.0)
            was = np.clip((self.at(f"hand_{side}")[1] - self.at(clav)[1]) / 0.5, 0.0, 1.0)
            place(clav, up @ rot("Z", -s * CLAVICLE_RAISE * (high - was)) @ self.R[ix[clav]])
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
            way = way * (1 if way[0] >= 0 else -1) * on + np.array([1.0, 0, 0, 0]) * (1 - on)
            self._turn_hand("l", quat.to_matrix(way), R, P, worst)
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
        """The left hand closed round the shaft, thumb toward its butt, with the least bend of the wrist."""
        now = np.stack([-shaft, unit(fore - shaft * (fore @ shaft))], 1)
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
        self._turn_hand("r", aim, R, P, worst)

    def _turn_hand(self, side: str, by: np.ndarray, R, P, worst: dict) -> None:
        """Turns the hand by `by`; the part of it that is a turn about the forearm is shared with the forearm."""
        ix = self.sk.index
        fore, hand = ix[f"lowerarm_{side}"], ix[f"hand_{side}"]
        along = unit(P[hand] - P[fore])
        q = quat.from_matrix(by)
        q = q if q[0] >= 0 else -q
        angle = 2 * np.arctan2(q[1:] @ along, q[0])
        R[hand] = by @ R[hand]
        R[fore] = quat.angle_axis(along, np.array(angle * FOREARM_TWIST)) @ R[fore]
        back = unit(R[hand] @ self.sk.rest_offset[ix[f"middle_01_{side}"]])
        bend = np.degrees(np.arccos(np.clip(back @ along, -1, 1)))
        worst[f"wrist_{side}"] = max(worst.get(f"wrist_{side}", 0.0), bend)
        worst[f"twist_{side}"] = max(worst.get(f"twist_{side}", 0.0), abs(np.degrees(angle)))

    # ---- a whole blow
    def bake(self, keys: list) -> tuple[dict, dict]:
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
        t = np.array([f[0] for f in full])
        frames = int(round(t[-1] * HZ))
        at = np.arange(frames + 1) / HZ
        track = {k: pchip(t, np.stack([f[1][k] for f in full]), at) for k in self.guard}
        for k in ("rd", "re", "le"):
            track[k] = track[k] / np.linalg.norm(track[k], axis=1, keepdims=True)
        worst: dict = {}
        local, pelvis = [], []
        for i in range(frames + 1):
            a, b = self.pose({k: v[i] for k, v in track.items()}, worst)
            local.append(a)
            pelvis.append(b)
        local, pelvis = np.stack(local), np.stack(pelvis)
        r, p = self.sk.fk(local, self.sk.to_root(pelvis))
        hand = self.sk.index["hand_r"]
        tip = p[:, hand] + r[:, hand] @ self.tip
        peak = (int(np.linalg.norm(np.diff(tip, axis=0), axis=1).argmax()) + 0.5) / HZ
        hit = [round(peak - HIT_BEFORE_S, 2), round(peak + HIT_AFTER_S, 2)]
        whole = quat.continuous(quat.from_matrix(local))
        clip = {"length": round(float(at[-1]), 5), "hit": hit, "pelvis": np.round(self.sk.to_root(pelvis), 5).tolist(), "rot": {}}
        for i, bone in enumerate(self.sk.names):
            if bone == "root":
                continue
            q = np.round(whole[:, i], 5)
            clip["rot"][bone] = q[:1].tolist() if np.abs(q - q[0]).max() < 2e-5 else q.tolist()
        return clip, self.report(local, pelvis, at, hit, worst)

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


# ------------------------------------------------------------------------------------------------ the blows
def villager_sweep(b: Body) -> list:
    """The pole levelled out to the right behind the turned shoulders, both hands on it, then swung flat round the front at chest height."""
    return [
        (0.0, None),
        (0.22, dict(rh=[-0.40, 1.00, -0.05], rd=[-0.72, -0.30, 0.55], re=[-0.5, -0.5, -0.7], lh=[0.10, 1.05, 0.28], le=[0.7, -0.5, 0.2], lw=0.45, lg=-0.28,
                    chest=[4, 0, -26], hips=[0, 0, -12], pel=[-0.03, -0.03, -0.02], rf=[-0.03, 0, -0.04, -12, 0])),
        (0.46, dict(rh=[-0.52, 1.16, -0.20], rd=[-0.90, 0.10, -0.42], re=[-0.5, -0.4, -0.8], le=[0.5, 0.5, 0.7], lw=1, chest=[6, -4, -58], hips=[0, 0, -28], head=[2, 0, 6],
                    pel=[-0.07, -0.07, -0.05], rf=[-0.05, 0, -0.08, -22, 0], lf=[0.02, 0, 0.04, 0, 12])),
        (0.54, dict(rh=[-0.53, 1.16, -0.18], rd=[-0.92, 0.08, -0.38], chest=[6, -4, -58])),
        (0.63, dict(rh=[-0.46, 1.13, 0.22], rd=[-0.93, -0.02, 0.36], chest=[8, 0, -18], hips=[0, 0, 0], pel=[0.0, -0.08, 0.05], lf=[0.02, 0, 0.12, 0, 0])),
        (0.71, dict(rh=[-0.20, 1.10, 0.44], rd=[-0.22, -0.02, 0.97], re=[-0.8, -0.5, -0.2], chest=[10, 2, 18], hips=[0, 0, 14], pel=[0.05, -0.09, 0.10], rf=[-0.05, 0, -0.08, -10, 18])),
        (0.80, dict(rh=[0.10, 1.10, 0.42], rd=[0.72, -0.02, 0.69], lw=0.9, chest=[10, 4, 44], hips=[0, 0, 24], head=[2, 0, -4])),
        (0.92, dict(rh=[0.18, 1.08, 0.36], rd=[0.90, -0.06, 0.42], lw=0.6, chest=[10, 4, 52], pel=[0.06, -0.08, 0.10])),
        (1.08, dict(rh=[-0.12, 1.00, 0.24], rd=[0.10, -0.50, 0.86], lw=0, chest=[5, 1, 18], hips=[0, 0, 8], head=[0, 0, 0], pel=[0.02, -0.03, 0.04], lf=[0.01, 0, 0.05, 0, 0],
                    rf=[-0.02, 0, -0.03, -4, 6])),
        (1.28, None)]


def villager_chop(b: Body) -> list:
    """Both hands swing the pole up until it stands over the head and leans back, then the whole body drops with it."""
    return [
        (0.0, None),
        (0.22, dict(rh=[-0.34, 1.20, 0.22], rd=[-0.18, 0.35, 0.92], re=[-0.8, -0.5, -0.2], lh=[0.16, 1.15, 0.34], le=[0.8, -0.5, 0.0], lw=0.7, lg=-0.28,
                    chest=[-2, 0, -8], pel=[0, 0.0, -0.02])),
        (0.40, dict(rh=[-0.24, 1.62, 0.16], rd=[-0.10, 0.92, 0.38], re=[-0.95, 0.0, 0.2], lw=1, lg=-0.26, le=[0.95, 0.0, 0.2], chest=[-9, 0, -8], head=[-4, 0, 2], pel=[0, 0.01, -0.05])),
        (0.58, dict(lg=-0.18, rh=[-0.13, 1.76, 0.05], rd=[0.0, 0.97, -0.24], chest=[-15, 0, -6], head=[-6, 0, 2], pel=[0, 0.02, -0.08], lf=[0, 0, 0.0, 0, 14], rf=[0, 0, 0, 0, 10])),
        (0.68, dict(rh=[-0.13, 1.77, 0.04], rd=[0.0, 0.96, -0.28], chest=[-16, 0, -6])),
        (0.77, dict(rh=[-0.15, 1.70, 0.28], rd=[0.0, 0.92, 0.38], chest=[4, 0, -2], head=[-4, 0, 0], pel=[0, -0.07, 0.0], lf=[0.02, 0.05, 0.14, 0, 0], rf=[0, 0, 0, 0, 14])),
        (0.85, dict(lg=-0.26, rh=[-0.17, 1.26, 0.48], rd=[0.0, 0.16, 0.99], re=[-0.9, -0.3, -0.2], le=[0.95, -0.1, 0.1], chest=[24, 0, 2], head=[-2, 0, 0], pel=[0, -0.17, 0.06], lf=[0.02, 0, 0.26, 0, 0],
                    rf=[0, 0, 0, 0, 26])),
        (0.93, dict(rh=[-0.16, 0.97, 0.46], rd=[0.0, -0.36, 0.93], chest=[33, 0, 4], head=[-4, 0, 0], pel=[0, -0.22, 0.08])),
        (1.02, dict(rh=[-0.16, 0.94, 0.45], rd=[0.0, -0.42, 0.91], chest=[33, 0, 4])),
        (1.24, dict(rh=[-0.28, 0.96, 0.14], rd=[-0.06, -0.72, 0.68], lw=0, chest=[12, 0, 2], head=[0, 0, 0], pel=[0, -0.07, 0.04], lf=[0.01, 0, 0.12, 0, 0], rf=[0, 0, 0, 0, 8])),
        (1.55, None)]


def brigand_backhand(b: Body) -> list:
    """The weapon sinks across the belly to the left hip, the shoulders wound after it, then rips up and out to the right."""
    return [
        (0.0, None),
        (0.24, dict(rh=[0.03, 0.96, 0.36], rd=[0.62, -0.10, 0.78], re=[-0.7, -0.6, 0.3], lh=[0.45, 1.30, 0.38], chest=[7, 0, 34], hips=[0, 0, 10], pel=[0.02, -0.05, 0.0])),
        (0.44, dict(rh=[0.24, 0.90, 0.32], rd=[0.86, -0.38, -0.34], re=[-0.5, -0.4, 0.7], lh=[0.52, 1.34, 0.22], chest=[14, 5, 66], hips=[0, 0, 24], head=[2, 0, 4],
                    pel=[0.05, -0.12, -0.02], rf=[0, 0, 0, 0, 14])),
        (0.52, dict(rh=[0.25, 0.90, 0.31], rd=[0.85, -0.38, -0.37], chest=[14, 5, 68])),
        (0.61, dict(rh=[0.13, 0.98, 0.47], rd=[0.94, -0.26, 0.22], re=[-0.8, -0.5, 0.3], chest=[11, 2, 40], hips=[0, 0, 10], pel=[0.01, -0.10, 0.06], rf=[-0.04, 0.03, 0.16, 0, 6])),
        (0.69, dict(rh=[-0.20, 1.14, 0.58], rd=[-0.10, 0.10, 0.99], re=[-0.8, -0.6, 0.0], chest=[7, 0, 4], hips=[0, 0, 0], pel=[-0.03, -0.10, 0.18], rf=[-0.06, 0, 0.24, 0, 14], lf=[0, 0, 0.26, 0, 0])),
        (0.77, dict(rh=[-0.52, 1.28, 0.38], rd=[-0.80, 0.26, 0.54], chest=[1, -4, -30], hips=[0, 0, -12], pel=[-0.05, -0.10, 0.22])),
        (0.90, dict(rh=[-0.62, 1.36, 0.14], rd=[-0.88, 0.46, -0.10], chest=[-4, -7, -46], hips=[0, 0, -18], head=[0, 0, 6], pel=[-0.06, -0.09, 0.22], lh=[0.44, 1.20, 0.42])),
        (1.06, dict(rh=[-0.45, 1.20, 0.18], rd=[-0.50, 0.45, 0.74], chest=[1, 0, -14], hips=[0, 0, -3], pel=[-0.01, -0.03, 0.04], rf=[-0.03, 0.02, 0.10, 0, 6])),
        (1.30, None)]


def brigand_lunge(b: Body) -> list:
    """He sinks on the back leg, the weapon drawn low behind the hip with its point at the player, then a long step carries it in."""
    return [
        (0.0, None),
        (0.24, dict(rh=[-0.38, 0.96, -0.04], rd=[-0.06, 0.06, 1.0], re=[-0.5, 0.1, -0.9], lh=[0.38, 1.22, 0.46], chest=[8, 0, -18], hips=[0, 0, -8], pel=[0, -0.10, -0.06])),
        (0.46, dict(rh=[-0.42, 0.90, -0.28], rd=[0.10, 0.10, 0.99], chest=[14, -3, -40], hips=[0, 0, -20], head=[-4, 0, 6], pel=[-0.02, -0.19, -0.13], lh=[0.32, 1.20, 0.46],
                    lf=[0, 0, 0, 0, 16])),
        (0.55, dict(rh=[-0.42, 0.90, -0.30], rd=[0.10, 0.10, 0.99], chest=[14, -3, -42])),
        (0.65, dict(rh=[-0.30, 0.96, 0.16], rd=[0.08, 0.10, 0.99], re=[-0.6, -0.5, -0.6], chest=[14, 0, -6], hips=[0, 0, 0], pel=[0, -0.17, 0.12], lf=[0, 0.07, 0.24, 0, 0], rf=[0, 0, 0, 0, 14])),
        (0.74, dict(rh=[-0.10, 1.06, 0.80], rd=[0.04, 0.10, 0.99], chest=[18, 2, 36], hips=[0, 0, 14], head=[-6, 0, 0], pel=[0.02, -0.21, 0.32], lf=[0, 0, 0.44, 0, 0], rf=[0, 0, 0.02, 0, 34],
                    lh=[0.44, 1.18, 0.32])),
        (0.82, dict(rh=[-0.08, 1.07, 0.87], chest=[19, 2, 42], pel=[0.02, -0.22, 0.35])),
        (0.94, dict(rh=[-0.12, 1.05, 0.76], chest=[18, 2, 34], pel=[0.02, -0.20, 0.32])),
        (1.18, dict(rh=[-0.28, 1.04, 0.28], rd=[-0.05, 0.30, 0.95], chest=[7, 0, 6], hips=[0, 0, 3], head=[0, 0, 0], pel=[0, -0.08, 0.10], lf=[0, 0.05, 0.16, 0, 4], rf=[0, 0, 0, 0, 10],
                    lh=[0.42, 1.24, 0.40])),
        (1.45, None)]


def brigand_slash(b: Body) -> list:
    """The club goes back over the right shoulder while he sits on the rear leg; then the rear foot passes the front one and the whole side comes round
    with it, down through the player from the upper right to the lower left. The weight runs past the blow before he gathers himself."""
    return [
        (0.0, None),
        (0.16, dict(rh=[-0.42, 1.30, 0.06], rd=[-0.18, 0.95, 0.10], re=[-0.8, -0.4, -0.5], lh=[0.30, 1.20, 0.46], chest=[-2, -2, -14], hips=[0, 0, -8], pel=[-0.02, -0.03, -0.05])),
        (0.36, dict(rh=[-0.52, 1.50, -0.14], rd=[-0.42, 0.72, -0.55], re=[-0.8, -0.2, -0.6], lh=[0.24, 1.28, 0.50], chest=[-6, -7, -38], hips=[0, 0, -20], head=[2, 3, 8],
                    pel=[-0.05, -0.08, -0.12], lf=[0, 0, 0, 0, 18])),
        (0.46, dict(rh=[-0.53, 1.52, -0.17], rd=[-0.42, 0.66, -0.62], chest=[-7, -8, -42], pel=[-0.05, -0.09, -0.13])),
        (0.55, dict(rh=[-0.44, 1.44, 0.26], rd=[-0.62, 0.70, 0.35], re=[-0.8, -0.5, -0.1], chest=[4, 0, -4], hips=[0, 0, 4], head=[0, 0, 2], pel=[0.0, -0.08, 0.06],
                    lf=[0, 0, 0, 0, 0], rf=[0.02, 0.09, 0.30, 10, 10], lh=[0.42, 1.06, 0.30])),
        (0.63, dict(rh=[-0.10, 1.18, 0.62], rd=[-0.02, 0.06, 1.0], chest=[14, 4, 32], hips=[4, 0, 26], pel=[0.04, -0.12, 0.22], rf=[0.02, 0.02, 0.56, 14, 0], lh=[0.50, 0.96, 0.08])),
        (0.71, dict(rh=[0.20, 0.92, 0.48], rd=[0.72, -0.42, 0.55], re=[-0.7, -0.6, 0.4], chest=[20, 6, 58], hips=[6, 0, 38], head=[-2, 0, -8], pel=[0.06, -0.15, 0.28], rf=[0.02, 0, 0.60, 14, 0],
                    lf=[0, 0, 0, 0, 22])),
        (0.84, dict(rh=[0.30, 0.82, 0.30], rd=[0.86, -0.46, -0.20], chest=[23, 7, 68], hips=[6, 0, 42], pel=[0.07, -0.16, 0.30])),
        (1.04, dict(rh=[0.14, 0.92, 0.36], rd=[0.62, 0.05, 0.78], re=[-0.8, -0.6, 0.1], chest=[13, 3, 40], hips=[3, 0, 26], head=[0, 0, -3], pel=[0.04, -0.10, 0.20], lh=[0.42, 1.04, 0.24])),
        (1.24, dict(rh=[-0.20, 1.10, 0.28], rd=[0.10, 0.70, 0.70], chest=[4, 0, 12], hips=[0, 0, 8], pel=[0.01, -0.05, 0.08], rf=[0, 0.05, 0.26, 6, 8], lf=[0, 0, 0, 0, 4], lh=[0.30, 1.12, 0.40])),
        (1.45, None)]


def brigand_overhead(b: Body) -> list:
    """He rears up on the rear leg with the club behind his head, the torch arm flung wide, then falls into it with a stamp of the front foot."""
    return [
        (0.0, None),
        (0.20, dict(rh=[-0.38, 1.46, 0.08], rd=[-0.10, 0.98, -0.10], re=[-0.9, -0.2, -0.2], lh=[0.42, 1.10, 0.34], chest=[-6, -2, -10], pel=[-0.01, 0.0, -0.08])),
        (0.44, dict(rh=[-0.28, 1.80, -0.10], rd=[-0.05, 0.42, -0.90], re=[-0.95, 0.1, 0.1], chest=[-18, -5, -24], hips=[-5, 0, -12], head=[2, 0, 6], pel=[-0.03, 0.02, -0.16],
                    lh=[0.56, 1.16, 0.12], lf=[0, 0.10, -0.06, 0, 12])),
        (0.58, dict(rh=[-0.27, 1.84, -0.14], rd=[-0.04, 0.32, -0.95], chest=[-21, -5, -26], pel=[-0.03, 0.03, -0.18], lf=[0, 0.16, 0.0, 0, 8])),
        (0.67, dict(rh=[-0.27, 1.74, 0.24], rd=[-0.05, 0.94, 0.30], chest=[2, 0, -8], hips=[2, 0, -4], head=[-4, 0, 2], pel=[0, -0.04, 0.05], lf=[0, 0.10, 0.22, 0, 0])),
        (0.75, dict(rh=[-0.20, 1.22, 0.64], rd=[0.0, 0.10, 0.99], re=[-0.9, -0.4, -0.1], chest=[26, 2, 16], hips=[8, 0, 8], head=[-10, 0, -2], pel=[0.02, -0.20, 0.24], lf=[0, 0, 0.36, 0, 0],
                    rf=[0, 0, 0.0, 0, 34], lh=[0.52, 0.94, -0.06])),
        (0.83, dict(rh=[-0.12, 0.82, 0.58], rd=[0.04, -0.46, 0.88], chest=[40, 3, 24], hips=[12, 0, 10], head=[-16, 0, -2], pel=[0.02, -0.27, 0.28])),
        (0.98, dict(rh=[-0.10, 0.76, 0.55], rd=[0.04, -0.52, 0.85], chest=[43, 3, 25], pel=[0.02, -0.28, 0.29])),
        (1.24, dict(rh=[-0.24, 0.96, 0.34], rd=[0.02, 0.20, 0.98], chest=[18, 0, 8], hips=[4, 0, 4], head=[-4, 0, 0], pel=[0, -0.13, 0.16], lh=[0.38, 1.04, 0.28], rf=[0, 0, 0, 0, 14])),
        (1.45, dict(rh=[-0.30, 1.16, 0.26], rd=[0.08, 0.72, 0.70], chest=[4, 0, 1], hips=[0, 0, 0], head=[0, 0, 0], pel=[0, -0.03, 0.05], lf=[0, 0.05, 0.14, 0, 4], rf=[0, 0, 0, 0, 4])),
        (1.62, None)]


def reel(side: float, deep: float = 1.0):
    """Struck: the head and the chest are thrown back and to `side` (+1 his left), the arms fly after them, he catches himself with a step of the rear
    foot, hangs there bent over the hurt, and comes back into the stance. No blow, so it has no hit window that counts."""
    def keys(b: Body) -> list:
        k, s = deep, side
        return [
            (0.0, None),
            (0.07, dict(chest=[-20 * k, 14 * s * k, 26 * s * k], head=[-24 * k, 16 * s * k, 30 * s * k], hips=[-4, 3 * s, 8 * s], pel=[0.03 * s, -0.02, -0.08 * k],
                        rh=[-0.48, 1.18, 0.14], rd=[-0.35, 0.75, 0.55], lh=[0.42, 1.24, 0.30])),
            (0.18, dict(chest=[-27 * k, 18 * s * k, 38 * s * k], head=[-18 * k, 12 * s * k, 34 * s * k], hips=[-7, 5 * s, 14 * s], pel=[0.06 * s, -0.07 * k, -0.22 * k],
                        rh=[-0.64, 1.12, -0.06], rd=[-0.70, 0.55, 0.45], re=[-0.6, -0.4, -0.7], lh=[0.58, 1.20, 0.10], rf=[-0.03, 0.07, -0.22 * k, -8, 8])),
            (0.30, dict(chest=[-10 * k, 14 * s * k, 28 * s * k], head=[6, 6 * s, 16 * s], pel=[0.06 * s, -0.15 * k, -0.30 * k], rh=[-0.56, 0.96, 0.02], rd=[-0.55, 0.20, 0.81],
                        lh=[0.50, 1.02, 0.18], rf=[-0.04, 0, -0.34 * k, -10, 0], lf=[0, 0, 0, 0, 14])),
            (0.46, dict(chest=[17 * k, 8 * s, 12 * s], head=[12, 2 * s, 4 * s], hips=[5, 2 * s, 5 * s], pel=[0.03 * s, -0.17 * k, -0.24 * k], rh=[-0.36, 0.90, 0.20], rd=[-0.15, 0.25, 0.95],
                        lh=[0.34, 1.00, 0.34], lf=[0, 0.04, -0.10, 0, 6])),
            (0.68, dict(chest=[12, 3 * s, 4 * s], head=[2, 0, 0], hips=[2, 0, 0], pel=[0, -0.09, -0.10], rh=[-0.32, 1.04, 0.24], rd=[0.0, 0.60, 0.80], lh=[0.28, 1.08, 0.42],
                        rf=[-0.01, 0.05, -0.12, -3, 4], lf=[0, 0, -0.06, 0, 0])),
            (0.90, None)]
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
        (0.24, dict(rh=[-0.42, 1.24, 0.10], rd=[-0.30, 0.50, 0.81], re=[-0.8, -0.5, -0.2], lh=[0.42, 1.00, 0.18], chest=[-2, 0, -12], pel=[0, 0, -0.02])),
        (0.44, dict(rh=[-0.32, 1.66, 0.10], rd=[-0.16, 0.98, 0.0], re=[-0.95, 0.1, 0.2], chest=[-8, 3, -20], head=[-4, 0, 6], pel=[-0.01, 0.0, -0.06], lh=[0.50, 1.00, 0.20])),
        (0.60, dict(rh=[-0.24, 1.88, -0.02], rd=[-0.06, 0.66, -0.75], chest=[-14, 5, -26], head=[-6, 0, 8], pel=[-0.01, 0.01, -0.09], lf=[0, 0, 0, 0, 16])),
        (0.70, dict(rh=[-0.24, 1.88, -0.03], rd=[-0.06, 0.62, -0.78], chest=[-15, 5, -27])),
        (0.79, dict(rh=[-0.26, 1.72, 0.30], rd=[-0.05, 0.92, 0.38], chest=[4, 2, -6], head=[-4, 0, 2], pel=[0, -0.08, 0.02], lf=[0, 0.05, 0.16, 0, 0])),
        (0.87, dict(rh=[-0.22, 1.24, 0.58], rd=[0.0, 0.18, 0.98], re=[-0.9, -0.4, -0.1], chest=[22, 0, 14], head=[-6, 0, 0], pel=[0, -0.17, 0.08], lf=[0, 0, 0.28, 0, 0], rf=[0, 0, 0, 0, 24])),
        (0.95, dict(rh=[-0.16, 0.92, 0.52], rd=[0.04, -0.34, 0.94], chest=[31, 0, 20], pel=[0, -0.21, 0.10])),
        (1.05, dict(rh=[-0.15, 0.89, 0.51], rd=[0.04, -0.38, 0.92])),
        (1.30, dict(rh=[-0.28, 0.92, 0.14], rd=[0.0, -0.14, 0.99], chest=[11, 0, 6], head=[0, 0, 0], pel=[0, -0.07, 0.04], lf=[0, 0.02, 0.12, 0, 0], rf=[0, 0, 0, 0, 8], lh=[0.42, 0.96, 0.12])),
        (1.60, None)]


def zealot_backhand(b: Body) -> list:
    """The club is laid back over the LEFT shoulder, the elbow at the player, then cut flat across to the right at chest height."""
    return [
        (0.0, None),
        (0.22, dict(rh=[-0.12, 1.16, 0.30], rd=[0.20, 0.55, 0.81], re=[-0.8, -0.5, 0.2], lh=[0.44, 0.88, -0.10], chest=[2, 0, 24], hips=[0, 0, 8], pel=[0.01, -0.02, 0])),
        (0.42, dict(rh=[0.15, 1.40, 0.30], rd=[0.72, 0.50, -0.48], re=[-0.5, -0.2, 0.8], chest=[4, 4, 50], hips=[0, 0, 20], head=[2, 0, 4], pel=[0.05, -0.06, -0.03], lh=[0.46, 0.84, -0.24],
                    rf=[0, 0, 0, 0, 14])),
        (0.50, dict(rh=[0.16, 1.40, 0.29], rd=[0.72, 0.48, -0.51], chest=[4, 4, 52])),
        (0.59, dict(rh=[0.08, 1.33, 0.46], rd=[0.96, 0.22, 0.12], re=[-0.8, -0.3, 0.4], chest=[6, 2, 28], hips=[0, 0, 8], pel=[0.02, -0.07, 0.06], rf=[-0.03, 0.03, 0.20, 0, 4])),
        (0.67, dict(rh=[-0.22, 1.24, 0.56], rd=[-0.06, 0.0, 1.0], re=[-0.8, -0.6, 0.0], chest=[8, 0, -8], hips=[0, 0, -2], pel=[-0.02, -0.07, 0.10], rf=[-0.04, 0, 0.32, 0, 0])),
        (0.75, dict(rh=[-0.50, 1.18, 0.34], rd=[-0.84, -0.06, 0.54], chest=[7, 0, -38], hips=[0, 0, -12])),
        (0.86, dict(rh=[-0.58, 1.14, 0.14], rd=[-0.96, -0.10, 0.18], chest=[6, 0, -48], head=[0, 0, -2])),
        (1.05, dict(rh=[-0.44, 1.02, 0.02], rd=[-0.45, -0.06, 0.89], chest=[3, 0, -20], hips=[0, 0, -5], head=[0, 0, 0], pel=[-0.01, -0.03, 0.05], rf=[-0.02, 0.03, 0.14, 0, 6])),
        (1.35, None)]


def watchman_overhead(b: Body) -> list:
    """Both hands on the hilt, the sword raised high over the head with the point behind; the whole body steps into the cut."""
    return [
        (0.0, None),
        (0.24, dict(rh=[-0.24, 1.20, 0.26], rd=[-0.12, 0.62, 0.77], re=[-0.8, -0.5, 0.0], lh=[0.06, 1.12, 0.30], le=[0.8, -0.5, 0.1], lw=0.5, lg=-0.09, chest=[-1, 0, -6], pel=[0, 0, -0.02])),
        (0.44, dict(rh=[-0.13, 1.62, 0.22], rd=[-0.05, 0.99, 0.05], re=[-0.95, 0.0, 0.25], le=[0.95, 0.0, 0.25], lw=1, chest=[-8, 0, -6], head=[-4, 0, 1], pel=[0, 0.01, -0.05])),
        (0.60, dict(rh=[-0.08, 1.74, 0.08], rd=[0.0, 0.68, -0.73], chest=[-14, 0, -4], head=[-6, 0, 1], pel=[0, 0.02, -0.08], lf=[0, 0, 0, 0, 18])),
        (0.70, dict(rh=[-0.08, 1.75, 0.07], rd=[0.0, 0.64, -0.77], chest=[-15, 0, -4])),
        (0.79, dict(rh=[-0.11, 1.68, 0.26], rd=[0.0, 0.99, 0.10], chest=[4, 0, -2], head=[-4, 0, 0], pel=[0, -0.07, 0.02], lf=[0, 0.05, 0.16, 0, 0])),
        (0.87, dict(rh=[-0.12, 1.26, 0.56], rd=[0.0, 0.16, 0.99], re=[-0.95, -0.2, 0.1], le=[0.95, -0.2, 0.1], chest=[22, 0, 2], head=[-6, 0, 0], pel=[0, -0.16, 0.09], lf=[0, 0, 0.32, 0, 0],
                    rf=[0, 0, 0, 0, 26])),
        (0.95, dict(rh=[-0.10, 0.94, 0.50], rd=[0.02, -0.38, 0.92], chest=[31, 0, 4], pel=[0, -0.20, 0.11])),
        (1.05, dict(rh=[-0.10, 0.91, 0.49], rd=[0.02, -0.43, 0.90])),
        (1.30, dict(rh=[-0.24, 0.93, 0.14], rd=[-0.05, -0.20, 0.98], lw=0, chest=[11, 0, 2], head=[0, 0, 0], pel=[0, -0.06, 0.05], lf=[0, 0.02, 0.14, 0, 0], rf=[0, 0, 0, 0, 8])),
        (1.60, None)]


def watchman_thrust(b: Body) -> list:
    """The sword drawn back level beside the right ear, its point at the player's face, the free hand held out before him; then one long thrust."""
    return [
        (0.0, None),
        (0.22, dict(rh=[-0.40, 1.20, 0.02], rd=[-0.05, 0.20, 0.98], re=[-0.8, -0.3, -0.5], lh=[0.26, 1.16, 0.34], le=[0.7, -0.7, 0.0], chest=[2, 0, -20], hips=[0, 0, -10], pel=[0, -0.03, -0.04])),
        (0.42, dict(rh=[-0.34, 1.50, -0.12], rd=[0.10, -0.06, 0.99], re=[-0.8, 0.2, -0.6], lh=[0.16, 1.26, 0.48], le=[0.6, -0.8, 0.1], chest=[3, -3, -46], hips=[0, 0, -24], head=[0, 0, 4], pel=[-0.02, -0.08, -0.10],
                    lf=[0, 0, 0, 0, 16])),
        (0.51, dict(rh=[-0.34, 1.50, -0.14], rd=[0.10, -0.06, 0.99], chest=[3, -3, -48])),
        (0.60, dict(lh=[0.24, 1.20, 0.40], rh=[-0.28, 1.44, 0.26], rd=[0.09, -0.08, 0.99], re=[-0.8, -0.2, -0.3], chest=[7, 0, -10], hips=[0, 0, -4], pel=[0, -0.10, 0.08], lf=[0, 0.06, 0.24, 0, 0], rf=[0, 0, 0, 0, 12])),
        (0.69, dict(rh=[-0.08, 1.33, 0.78], rd=[0.05, -0.10, 0.99], chest=[12, 2, 34], hips=[0, 0, 12], head=[-4, 0, 0], pel=[0.01, -0.14, 0.24], lf=[0, 0, 0.42, 0, 0], rf=[0, 0, 0, 0, 30],
                    lh=[0.36, 1.08, 0.26], le=[0.7, -0.7, -0.2])),
        (0.77, dict(rh=[-0.06, 1.32, 0.85], chest=[13, 2, 40], pel=[0.01, -0.15, 0.27])),
        (0.88, dict(rh=[-0.10, 1.28, 0.74], chest=[12, 2, 32], pel=[0.01, -0.14, 0.24])),
        (1.12, dict(rh=[-0.30, 1.04, 0.16], rd=[-0.05, -0.02, 1.0], chest=[5, 0, 6], hips=[0, 0, 2], head=[0, 0, 0], pel=[0, -0.05, 0.08], lf=[0, 0.04, 0.16, 0, 4], rf=[0, 0, 0, 0, 8],
                    lh=[0.36, 0.95, 0.02])),
        (1.42, None)]


SETS: dict = {
    "villager": [("Villager_Sweep", "villager", villager_sweep), ("Villager_Chop", "villager", villager_chop)],
    "brigand": [("Brigand_Slash", "brigand", brigand_slash), ("Brigand_Smash", "brigand", brigand_overhead),
                ("Brigand_Reel_L", "brigand", reel(1.0)), ("Brigand_Reel_R", "brigand", reel(-1.0)),
                ("Brigand_Backhand", "brigand", brigand_backhand), ("Brigand_Lunge", "brigand", brigand_lunge),
                ("Brigand_Elite_Backhand", "elite_brigand", with_edge(brigand_backhand, -65.0)), ("Brigand_Elite_Lunge", "elite_brigand", with_edge(brigand_lunge, -50.0))],
    "zealot": [("Zealot_Overhead", "zealot", zealot_overhead), ("Zealot_Backhand", "zealot", zealot_backhand)],
    "watchman": [("Watchman_Overhead", "watchman", watchman_overhead), ("Watchman_Thrust", "watchman", with_edge(watchman_thrust, -48.0))],
}


def main() -> None:
    dump = Path(sys.argv[1])
    for name in sys.argv[2:] or SETS:
        clips, bodies = {}, {}
        for clip, archetype, recipe in SETS[name]:
            body = bodies.setdefault(archetype, Body(dump, archetype))
            clips[clip], says = body.bake(recipe(body))
            clips[clip]["report"] = says
            print(f"[BLOW] {clip} {says}")
        path = OUT / f"{name}_blows.json"
        path.write_text(json.dumps({"set": name, "hz": HZ, "clips": clips}, separators=(",", ":")) + "\n", encoding="utf-8", newline="\n")


if __name__ == "__main__":
    main()
