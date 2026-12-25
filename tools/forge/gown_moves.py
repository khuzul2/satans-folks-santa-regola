"""How a skirt and the clothes lying on it follow the legs (VIS-35, P3-71): the bone weights of the gown and the drawn-in thighs under it.

Plain Python, used by forge_segment_body.py when a body is forged and by reweight_gown.py on a finished one. Blender axes (Z up, the body
faces -Y, left is +X), metres.
Recipe block "tunic":
  stride_pull       how fast the cloth goes over from the hips to the legs on the way down (0.8)
  stride_width_m    width of the middle part that follows both legs (0.10)
  stride_cap        largest share of the legs (0.95): the rest stays with the hips and holds the two halves together
  stride_start_m    the cloth starts to follow this far under the belt (0)
  stride_front      the front follows this much more than the back (0): a lifted thigh pushes the front, never the back
  stride_heel_m     length over which the cloth goes over from the thigh to the shin; without it the cloth below the knee takes 0.45 of the shin
  stride_shin_front share of that at the front, 1 at the back (0.4): a runner's heel lifts the back of a gown, the front hangs from the knee
  thigh_in          share by which thighs and shins well above the hem are drawn in towards their own middle (0): nobody sees them
"""
from __future__ import annotations

import math

BELOW_HEM_M = 0.10      # the legs keep their shape up to this far above the hem...
BLEND_M = 0.10          # ...and are fully drawn in this much higher
HIP_M = 0.10            # nothing changes from this far above the crotch
SLICE_M = 0.04          # the middle of a leg is measured in slices of this height
SLICE_HALF_M = 0.05
LEG_X_M = 0.35          # hands hang further out


def clamp01(x: float) -> float:
    return 0.0 if x < 0.0 else 1.0 if x > 1.0 else x


def smooth(a: float, b: float, x: float) -> float:
    t = clamp01((x - a) / (b - a))
    return t * t * (3.0 - 2.0 * t)


def weights(p: tuple, middle_y: float, z_top: float, z_hem: float, z_knee: float, tn: dict) -> dict[str, float]:
    """Bone weights of the gown at the point `p`; `middle_y` is the middle of the body at that height."""
    x, y, z = p
    back = 0.5 + 0.5 * (y - middle_y) / max(1e-6, math.hypot(x, y - middle_y))
    t = clamp01((z_top - float(tn.get("stride_start_m", 0.0)) - z) / max(0.05, (z_top - min(z_hem, 0.55))))
    t *= 1.0 + float(tn.get("stride_front", 0.0)) * (1.0 - back)
    pull = min(float(tn.get("stride_cap", 0.95)), t * float(tn.get("stride_pull", 0.80)))
    side = clamp01(0.5 + x / float(tn.get("stride_width_m", 0.10)))
    if "stride_heel_m" in tn:
        front = float(tn.get("stride_shin_front", 0.4))
        calf = clamp01((z_knee + 0.15 - z) / float(tn["stride_heel_m"])) * (front + (1.0 - front) * back)
    else:
        calf = 0.45 if z < z_knee else 0.0
    wl = pull * side
    wr = pull * (1.0 - side)
    return {"pelvis": 1.0 - wl - wr, "thigh_l": wl * (1.0 - calf), "calf_l": wl * calf, "thigh_r": wr * (1.0 - calf), "calf_r": wr * calf}


def drawn_in(points: list[tuple], crotch: float, z_hem: float, share: float) -> list[tuple]:
    """The points of the body (not of its clothes) with the hidden part of both legs drawn in. Equal points stay equal: the caps of a cut close."""
    out = list(points)
    low = z_hem + BELOW_HEM_M
    top = crotch + HIP_M
    if share <= 0.0 or low + BLEND_M >= top:
        return out
    for left in (True, False):
        leg = [i for i, (x, _y, z) in enumerate(points) if abs(x) < LEG_X_M and z < top and (x > 0.0) == left]
        middles = []
        for k in range(int((top + SLICE_M - max(low - 0.1, 0.0)) / SLICE_M) + 1):
            z = max(low - 0.1, 0.0) + k * SLICE_M
            near = [points[i] for i in leg if abs(points[i][2] - z) < SLICE_HALF_M]
            if near:
                middles.append((z, sum(q[0] for q in near) / len(near), sum(q[1] for q in near) / len(near)))
        if not middles:
            continue
        for i in leg:
            x, y, z = points[i]
            f = share * smooth(low - 0.5 * BLEND_M, low + BLEND_M, z) * (1.0 - smooth(crotch - 0.05, top, z))
            if f <= 0.0:
                continue
            k = max(0, min(len(middles) - 2, sum(1 for m in middles if m[0] <= z) - 1))
            a = middles[k]
            b = middles[min(k + 1, len(middles) - 1)]
            s = clamp01((z - a[0]) / (b[0] - a[0])) if b[0] > a[0] else 0.0
            mx = a[1] + (b[1] - a[1]) * s
            my = a[2] + (b[2] - a[2]) * s
            out[i] = (x + (mx - x) * f, y + (my - y) * f, z)
    return out
