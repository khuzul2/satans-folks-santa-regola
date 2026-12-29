"""Bones of the hoofed animals. Names follow quaternius-animated-animals (Body, Back, Torso..3, Neck1..3, Head, Ear1/2, FrontShoulder,
FrontUpperLeg, FrontLowerLeg, FF, BackShoulder, BackLeg, BackUpperLeg, BackLowerLeg, FFB, Tail1..), so what looks for a head or a foot finds
it. A real hoofed leg has more joints than that pack: FrontArm (upper arm) and the two hoof bones are ours, as are Jaw, Beard, Lid, Eye (the
pupil of a grazing goat stays level), Belly and Skirt (the long hair of the flanks).
"""
from __future__ import annotations

import numpy as np

from anatomy import Animal, V, lerp


def bones(A: Animal) -> dict:
    """name -> (head, tail, parent), parents first."""
    if hasattr(A, "own"):                                                          # an animal that brings its whole skeleton (tools/forge/dogs)
        return A.own()
    J, r = A.J, A.r
    tr = np.array(r["trunk"], float)

    def spine(y, up=0.80):
        top, bot = np.interp(y, tr[:, 0], tr[:, 1]), np.interp(y, tr[:, 0], tr[:, 2])
        return V(0, y, bot + (top - bot) * up)

    n = np.array(r["neck"], float)
    hip, sh = J["hip"][1], J["shoulder"][1]
    y0, y1 = hip + .03, J["scapula"][1] + .02
    b = {
        "Body": (spine(hip - .05), spine(y0 + .05), None),
        "Back": (spine(y0 + .05), spine(lerp(y0, y1, .42)), "Body"),
        "Torso": (spine(lerp(y0, y1, .42)), spine(lerp(y0, y1, .72), .78), "Back"),
        "Torso2": (spine(lerp(y0, y1, .72), .78), spine(y1, .72), "Torso"),
        "Torso3": (spine(y1 - .03, .74), V(0, *r["neck_root"]), "Torso2"),       # the neck turns deep between the shoulder blades
    }
    k = [V(0, a[0], a[1]) for a in n]
    b["Neck1"] = (b["Torso3"][1], lerp(k[1], k[2], .55), "Torso3")
    b["Neck2"] = (b["Neck1"][1], lerp(k[2], k[3], .75), "Neck1")
    H = A.H
    joint = H(0.012 * A.hs, 0, 0.0)
    b["Neck3"] = (b["Neck2"][1], joint, "Neck2")
    end = r["head"]["sections"][-1][0] * A.hs
    b["Head"] = (joint, H(end, 0, -.012 * A.hs), "Neck3")
    j = r["head"].get("jaw_at", [0.040, 0.0, -0.024])
    b["Jaw"] = (H(*[q * A.hs for q in j]), H(end * .93, 0, -.040 * A.hs), "Head")
    b["Beard"] = (H(end * .86, 0, -.046 * A.hs), H(end * .86, 0, -.046 * A.hs) + V(0, 0, -.11), "Jaw")
    tl = [V(0, a[0], a[1]) for a in r["tail_body"]]
    b["Tail1"] = (tl[0], tl[1], "Body")
    b["Tail2"] = (tl[1], lerp(tl[1], tl[-1], .5), "Tail1")
    b["Tail3"] = (lerp(tl[1], tl[-1], .5), tl[-1], "Tail2")
    mid = lerp(y0, y1, .45)
    low = np.interp(mid, tr[:, 0], tr[:, 2])
    b["Belly"] = (V(0, mid + .06, low + .09), V(0, mid - .08, low + .07), "Torso")
    for s, sg in (("L", 1.0), ("R", -1.0)):
        m = V(sg, 1, 1)
        hw = float(np.interp(mid, tr[:, 0], tr[:, 3]))
        b["Skirt." + s] = (V(hw * .98, mid, low + .13) * m, V(hw * 1.02, mid, low - .03) * m, "Torso")
        e = [np.asarray(p) for p in A.ear_path]
        b["Ear1." + s] = (e[0] * m, e[5] * m, "Head")
        b["Ear2." + s] = (e[5] * m, e[-1] * m, "Ear1." + s)
        b["Lid." + s] = (A.eye_c * m, (A.eye_c + A.eye_out * A.eye_r * 1.5) * m, "Head")
        b["Eye." + s] = (A.eye_c * m, (A.eye_c + A.eye_out * A.eye_r) * m, "Head")
        b["FrontShoulder." + s] = (J["scapula"] * m, J["shoulder"] * m, "Torso2")
        b["FrontArm." + s] = (J["shoulder"] * m, J["elbow"] * m, "FrontShoulder." + s)
        b["FrontUpperLeg." + s] = (J["elbow"] * m, J["carpus"] * m, "FrontArm." + s)
        b["FrontLowerLeg." + s] = (J["carpus"] * m, J["fetlock_f"] * m, "FrontUpperLeg." + s)
        b["FF." + s] = (J["fetlock_f"] * m, J["pastern_f"] * m, "FrontLowerLeg." + s)
        toe = V(J["pastern_f"][0], J["hoof_f"][1] + .03, .004)
        b["FrontHoof." + s] = (J["pastern_f"] * m, toe * m, "FF." + s)
        b["BackShoulder." + s] = (J["hook"] * m, J["hip"] * m, "Body")
        b["BackLeg." + s] = (J["hip"] * m, J["stifle"] * m, "BackShoulder." + s)
        b["BackUpperLeg." + s] = (J["stifle"] * m, J["hock"] * m, "BackLeg." + s)
        b["BackLowerLeg." + s] = (J["hock"] * m, J["fetlock_h"] * m, "BackUpperLeg." + s)
        b["FFB." + s] = (J["fetlock_h"] * m, J["pastern_h"] * m, "BackLowerLeg." + s)
        toe = V(J["pastern_h"][0], J["hoof_h"][1] + .03, .004)
        b["BackHoof." + s] = (J["pastern_h"] * m, toe * m, "FFB." + s)
    if hasattr(A, "own_bones"):                                                  # what only this animal has: a mane, a halter
        b.update(A.own_bones(b))
    return b


HAIR_ONLY = ("Belly", "Skirt.L", "Skirt.R", "Beard", "Lid.L", "Lid.R", "Eye.L", "Eye.R")
