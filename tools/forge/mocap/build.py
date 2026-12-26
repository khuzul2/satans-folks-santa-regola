"""One recorded move for one body: loop, blend with the body's keyframed pose, plant the feet, bake the speed.

Recipe fields (all lengths and speeds in the skeleton's own units unless said otherwise):
  library, take   the recording (sources.py)
  speed           world m/s the finished clip walks or runs at when played at rate 1
  pose            today's keyframed clip of this body whose posture is blended in (null: none)
  mix             how far the upper body's average posture moves to the pose (0..1); arms: the same for the arms
  drop            metres the hips are lowered
  stride          factor on the recorded stride
  gain, again     how much of the recorded movement round that posture is kept: body, arms
  vmin, tmin, tmax  loop search: slowest allowed speed, shortest and longest loop in seconds
  stance          optional: true where `pose` is a fighting stance: the chest stays side on as in it, not square to the front
  smooth          optional: keys each way over which the upper body is averaged (a glitch in the recording)
  smooth_toes     optional: the same for the toes (a toe that flicks faster than a crossfade can carry)

Moves: `walk`, `run`, `advance` (a walk in the fighting stance) and, where a body has them, `strafe_l`, `strafe_r` (to its own left, +X, and right, -X) and `walk_back`.
The last three face +Z like the others and travel sideways or backwards; their `speed` is the clip's own, not an archetype's.
They are made like a walk, with the travel along +Z (the body turned away from it), and bake() turns them at the end.
"""
import numpy as np

import quat
from loops import cut_loop
from sources import FPS, CMU_MAP, retarget

DRIVEN = frozenset(CMU_MAP)                       # the bones a recording drives (the same set for both libraries)
LEG = ("thigh", "calf", "foot", "ball")
ARM = ("clavicle", "upperarm", "lowerarm", "hand")
SWING = 0.195                      # most a pelvis may run ahead of or behind the travel speed, as a share of it
# Way each move travels, as atan2(x, z) from the facing, in degrees; walk and run (not listed) travel straight ahead.
TRAVEL = {"strafe_l": 90.0, "strafe_r": -90.0, "walk_back": 180.0}
MOST_YAW = np.radians(30)          # most the pelvis is turned to square the chest to the facing


def turn_pelvis(sk, local: np.ndarray, angle: float) -> np.ndarray:
    """A copy of `local` with the pelvis, and all it carries, turned by `angle` (radians) round the world's up axis."""
    root = sk.rest_local[0]
    out = local.copy()
    out[:, 1] = root.T @ quat.axis_rotation("Y", np.array(angle)) @ root @ local[:, 1]
    return out


def _chest_heading(sk, local: np.ndarray, pelvis: np.ndarray) -> float:
    chest = sk.index["spine_03"]
    rot, _ = sk.fk(local, sk.to_root(pelvis))
    ahead = (rot[:, chest] @ sk.rest_rot[chest].T @ np.array([0, 0, 1.0])).mean(0)
    return float(np.arctan2(ahead[0], ahead[2]))


def _square_chest(sk, local: np.ndarray, pelvis: np.ndarray, facing: float) -> float:
    """The turn (radians, capped) that brings the chest's mean heading over the loop onto `facing`."""
    chest = sk.index["spine_03"]
    rot, _ = sk.fk(local, sk.to_root(pelvis))
    ahead = (rot[:-1, chest] @ sk.rest_rot[chest].T @ np.array([0, 0, 1.0])).mean(0)
    off = facing - np.arctan2(ahead[0], ahead[2])
    return float(np.clip(np.arctan2(np.sin(off), np.cos(off)), -MOST_YAW, MOST_YAW))


def _runs(mask: np.ndarray) -> list[tuple[int, int]]:
    d = np.flatnonzero(np.diff(np.concatenate([[0], mask.astype(int), [0]])))
    return list(zip(d[::2], d[1::2]))


def _smoothstep(u: np.ndarray) -> np.ndarray:
    return u * u * (3 - 2 * u)


def _blend_posture(sk, local, pose_local, mix, arms, gain, again):
    out = local.copy()
    for i, bone in enumerate(sk.names):
        if bone not in DRIVEN or bone.startswith(LEG):
            continue
        weight = arms if arms is not None and bone.startswith(ARM) else mix
        recorded = quat.mean_matrix(quat.from_matrix(local[:, i]))
        posed = quat.mean_matrix(quat.from_matrix(pose_local[:, i]))
        q0, q1 = quat.from_matrix(recorded), quat.from_matrix(posed)
        q1 = q1 * (1 if q0 @ q1 >= 0 else -1)
        target = quat.to_matrix(q0 * (1 - weight) + q1 * weight)
        g = again if bone.startswith(ARM) else gain
        delta = recorded.T @ local[:, i]
        if g != 1:
            dq = quat.from_matrix(delta)
            dq *= np.where(dq[:, :1] < 0, -1, 1)
            dq = dq * g
            dq[:, 0] += 1 - g
            delta = quat.to_matrix(dq / np.linalg.norm(dq, axis=1)[:, None])
        out[:, i] = target @ delta
    return out


def _strides(sk, pos) -> int:
    """Strides in the loop: the strongest harmonic of the gap between the feet, fore and aft."""
    gap = pos[:-1, sk.index["foot_l"], 2] - pos[:-1, sk.index["foot_r"], 2]
    return 1 + int(np.abs(np.fft.rfft(gap))[1:].argmax())


def _keep(x: np.ndarray, low: int, high: int) -> np.ndarray:
    """A looping track (the last key equals the first) with only its mean and the harmonics `low`..`high` of the loop."""
    spectrum = np.fft.rfft(x[:-1])
    spectrum[1:low] = 0
    spectrum[high + 1:] = 0
    out = np.fft.irfft(spectrum, len(x) - 1)
    return np.append(out, out[0])


def _steady(hips: np.ndarray, strides: int, speed: float, walk: bool) -> np.ndarray:
    """The pelvis without what a take, its stitching and its retiming add to the travel. Fore and aft a walk keeps the
    rise and fall of speed of each step (2 to 4 per stride), a run all but the surge once a loop, and neither runs more
    than SWING off `speed`. Sideways only the ripple goes: a limp's sway stays."""
    out = hips.copy()
    top = 4 * strides
    out[:, 0] = _keep(hips[:, 0], 1, top)
    z = _keep(hips[:, 2], 2 * strides if walk else max(strides, 2), top)
    worst = np.abs(np.diff(z)).max() * FPS / speed
    if worst > SWING:
        mean = z[:-1].mean()
        z = mean + (z - mean) * (SWING / worst)
    out[:, 2] = z
    return out


def _plant(sk, pos, stride: float, speed: float):
    """Where each ankle goes: the recorded path (stride scaled), held still on the ground while the ball of the foot
    is down. Returns ({side: (period + 1, 3)}, {side: contact mask of one period})."""
    period = len(pos) - 1
    ankles: dict[str, np.ndarray] = {}
    contacts: dict[str, np.ndarray] = {}
    for side in "lr":
        ankle = pos[:, sk.index["foot_" + side]].copy()
        ball = pos[:, sk.index["ball_" + side]].copy()
        dz = (stride - 1) * ankle[:, 2]
        ankle[:, 2] += dz
        ball[:, 2] += dz
        ankle3 = np.concatenate([ankle[:-1]] * 3)                          # three periods: the middle one has no ends
        ball3 = np.concatenate([ball[:-1]] * 3)
        n = len(ankle3)
        travelled = ball3 + np.outer(np.arange(n) / FPS * speed, [0, 0, 1])
        world_speed = np.linalg.norm(np.gradient(travelled, axis=0)[:, [0, 2]], axis=1) * FPS
        floor = np.percentile(ball[:, 1], 8)
        contact = (world_speed < max(0.45 * speed, 0.25)) & (ball3[:, 1] < floor + 0.05)
        for a, b in _runs(~contact):                                       # close tiny gaps
            if b - a < 4:
                contact[a:b] = True
        fix = np.full((n, 3), np.nan)
        for a, b in _runs(contact):
            if b - a < 5:                                                  # drop tiny contacts
                continue
            spot = travelled[a:b].mean(0)
            spot[1] = sk.rest_pos[sk.index["ball_" + side], 1]
            fix[a:b] = spot - travelled[a:b]
        planted = ~np.isnan(fix[:, 0])
        if planted.any():
            for a, b in _runs(~planted):
                if a == 0:
                    fix[a:b] = fix[b]
                elif b == n:
                    fix[a:b] = fix[a - 1]
                else:
                    u = _smoothstep(np.arange(1, b - a + 1) / (b - a + 1))[:, None]
                    fix[a:b] = fix[a - 1] * (1 - u) + fix[b] * u
            ankle3 = ankle3 + fix
        ankles[side] = np.concatenate([ankle3[period:2 * period], ankle3[period:period + 1]])
        contacts[side] = planted[period:2 * period]
    return ankles, contacts


def _reach(sk, hybrid, hips, ankles):
    """How far the pelvis has to come down, smoothly over the loop, so that no leg is over-stretched."""
    period = len(hips) - 1
    _, pos2 = sk.fk(hybrid, sk.to_root(hips))
    need = np.zeros(period + 1)
    for side in "lr":
        hip = pos2[:, sk.index["thigh_" + side]]
        a = ankles[side]
        length = (np.linalg.norm(sk.rest_offset[sk.index["calf_" + side]]) + np.linalg.norm(sk.rest_offset[sk.index["foot_" + side]])) * 0.992
        hz = np.hypot(hip[:, 0] - a[:, 0], hip[:, 2] - a[:, 2])
        need = np.maximum(need, (hip[:, 1] - a[:, 1]) - np.sqrt(np.maximum(length * length - hz * hz, 0.01)))
    if need.max() <= 0:
        return np.zeros(period + 1)
    k = 9
    need3 = np.concatenate([need[:-1]] * 3)
    widest = np.array([need3[max(0, i - k):i + k + 1].max() for i in range(len(need3))])
    window = np.hanning(2 * k + 3)[1:-1]
    return np.convolve(widest, window / np.hanning(2 * k + 3).sum(), "same")[period:2 * period + 1]


def _leg_ik(sk, hybrid, hips_y, rot, pos, ankles):
    """Two-bone IK: the thighs and calves reach the planted ankles; the foot keeps the recorded orientation."""
    rot2, pos2 = sk.fk(hybrid, sk.to_root(hips_y))
    for side in "lr":
        h, k, f = [sk.index[p + side] for p in ("thigh_", "calf_", "foot_")]
        target = ankles[side]
        hip = pos2[:, h]
        upper, lower = np.linalg.norm(sk.rest_offset[k]), np.linalg.norm(sk.rest_offset[f])
        d = target - hip
        dist = np.linalg.norm(d, axis=1)
        c = np.clip(dist, 0.2, (upper + lower) * 0.998)
        u = d / dist[:, None]
        pole = pos[:, k] - (pos[:, h] + pos[:, f]) / 2
        pole = pole / (np.linalg.norm(pole, axis=1)[:, None] + 0.02) * 0.1 + np.einsum("tij,j->ti", rot[:, 1] @ sk.rest_rot[1].T, np.array([0, 0, 1.0])) * 0.06
        pole -= (pole * u).sum(1)[:, None] * u
        pole /= np.linalg.norm(pole, axis=1)[:, None]
        along = (upper * upper - lower * lower + c * c) / (2 * c)
        knee = hip + u * along[:, None] + pole * np.sqrt(np.maximum(upper * upper - along * along, 0))[:, None]
        end = hip + u * c[:, None]
        gh = quat.between(pos[:, k] - pos[:, h], knee - hip) @ rot[:, h]
        gk = quat.between(pos[:, f] - pos[:, k], end - knee) @ rot[:, k]
        hybrid[:, h] = np.swapaxes(rot2[:, 1], -1, -2) @ gh
        hybrid[:, k] = np.swapaxes(gh, -1, -2) @ gk
        hybrid[:, f] = np.swapaxes(gk, -1, -2) @ rot[:, f]


def make_move(sk, libs, today: dict, recipe: dict, kind: str) -> dict:
    """The loop at 60 fps as recorded (local, pelvis), plus `rate`: the playback rate that gives `speed` in the world,
    and each foot's contact mask. A move of TRAVEL still travels +Z here; `turn` is what bake() has to turn it by."""
    angle = None if kind not in TRAVEL else float(np.radians(TRAVEL[kind]))
    local, pelvis = retarget(sk, libs, recipe["library"], recipe["take"])
    local, p, natural, best = cut_loop(sk, local, pelvis, recipe["tmin"], recipe["tmax"], recipe["vmin"], angle)
    period = len(local) - 1
    stride = recipe["stride"]
    speed = natural * stride                                    # skeleton units per second at rate 1 of the 60 fps loop
    rate = recipe["speed"] / (speed * sk.scale)                 # a scaled body covers more ground with the same loop
    rot, pos = sk.fk(local, sk.to_root(p))
    hybrid = local.copy()
    if recipe["pose"]:
        pose_local, _ = sk.pose_of(today[recipe["pose"]])
        if angle is not None:          # the pose faces +Z; the body here faces away from the travel, or the blend would turn it into it
            pose_local = turn_pelvis(sk, pose_local, -angle)
        hybrid = _blend_posture(sk, local, pose_local, recipe["mix"], recipe["arms"], recipe["gain"], recipe["again"])
    yaw = 0.0
    if angle is not None:              # before the legs are solved: the feet keep their recorded places
        side_on = 0.0
        if recipe.get("stance"):       # a fighter stands side on: as far as his stance does
            side_on = _chest_heading(sk, *sk.pose_of(today[recipe["pose"]]))
        yaw = _square_chest(sk, hybrid, p, side_on - angle)
        hybrid = turn_pelvis(sk, hybrid, yaw)
    ankles, contacts = _plant(sk, pos, stride, speed)
    lowest = min(pos[:, sk.index["ball_" + x], 1].min() for x in "lr")
    drop = recipe["drop"] + lowest - sk.rest_pos[sk.index["ball_l"], 1]

    def stand(hips):                       # hips onto the planted feet: (local, pelvis)
        local_, hips = hybrid.copy(), hips.copy()
        hips[:, 1] -= drop
        hips[:, 1] -= _reach(sk, local_, hips, ankles)
        _leg_ik(sk, local_, hips, rot, pos, ankles)
        local_[-1] = local_[0]
        hips[-1] = hips[0]
        return local_, hips

    # before the legs are solved, so that the planted feet keep their places
    steadied_local, steadied = stand(_steady(p, _strides(sk, pos), speed, kind in ("walk", "advance")))
    as_taken_local, as_taken = stand(p)    # only for where the loop starts: the take's own timing of the steps
    return {"local": steadied_local, "pelvis": steadied, "as_taken": (as_taken_local, as_taken), "rate": rate, "contacts": contacts,
            "natural": natural * sk.scale, "start": int(best[1]), "error": float(best[0]), "turn": angle, "yaw": float(np.degrees(yaw))}
