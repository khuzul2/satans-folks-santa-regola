"""The dead of the Dance of Death (tools/forge/paint_dance.py): skeletons built bone by bone on a posed frame."""
import math

import numpy as np

from dance_brush import BONE, SOOT, curve, ellipse, frame, reach, tube, turned

BONES = BONE
DIM = 176          # the shaded side of a bone
PIT = 30           # what lies in the dark: eye sockets, the inside of the chest
BACK = 112         # bones seen through the chest

FEMUR, SHIN, HUMERUS, FOREARM = 24.5, 23.0, 16.5, 15.0


def skull(f, at, angle=0.0, size=16.0, kind="34", mirror=False, jaw=0.08, brow=0.0, teeth=True, line=0.95):
    """Death's head. `at` is the base under the skull; it looks to +x, or to -x when mirrored."""
    def T(p):
        return turned(p, at, angle, size, mirror)

    def J(p):
        # the lower jaw swings about its joint below the ear
        c = (-0.20, 0.40) if kind == "34" else (-0.03, 0.40)
        a = -jaw * 1.5
        ca, sa = math.cos(a), math.sin(a)
        return [(c[0] + ca * (x - c[0]) - sa * (y - c[1]), c[1] + sa * (x - c[0]) + ca * (y - c[1])) for x, y in p]

    if kind == "34":
        cran = [(-0.45, 0.62), (-0.43, 0.82), (-0.28, 0.98), (-0.02, 1.03), (0.22, 0.96), (0.36, 0.79), (0.38, 0.64), (0.345, 0.55), (0.40, 0.45),
                (0.365, 0.355), (0.285, 0.31), (0.262, 0.205), (0.14, 0.17), (0.04, 0.20), (-0.02, 0.30), (-0.15, 0.335), (-0.25, 0.34), (-0.37, 0.44)]
        jawp = [(-0.24, 0.42), (-0.13, 0.42), (-0.05, 0.22), (0.10, 0.135), (0.245, 0.15), (0.275, 0.09), (0.25, -0.03), (0.13, -0.075), (0.0, -0.035), (-0.14, 0.07), (-0.235, 0.20)]
        eyes = [[(-0.115, 0.55), (-0.03, 0.615), (0.08, 0.60), (0.125, 0.52), (0.085, 0.415), (-0.02, 0.385), (-0.11, 0.44)],
                [(0.225, 0.59), (0.31, 0.59), (0.335, 0.52), (0.31, 0.425), (0.24, 0.42), (0.205, 0.50)]]
        nose = [(0.18, 0.45), (0.225, 0.37), (0.235, 0.295), (0.192, 0.315), (0.150, 0.290), (0.145, 0.345)]
        up_teeth, low_teeth = ((0.03, 0.205), (0.15, 0.165), (0.262, 0.205)), ((-0.02, 0.185), (0.11, 0.125), (0.25, 0.145))
        mouth = [(-0.10, 0.32), (0.05, 0.22), (0.255, 0.22), (0.25, 0.10), (0.05, 0.08), (-0.10, 0.18)]
        cheek = [(-0.30, 0.40), (-0.16, 0.415), (-0.04, 0.36), (0.045, 0.30)]
    else:
        cran = [(-0.51, 0.62), (-0.48, 0.84), (-0.28, 1.0), (0.0, 1.03), (0.24, 0.95), (0.37, 0.78), (0.375, 0.65), (0.405, 0.60), (0.375, 0.54), (0.435, 0.44),
                (0.385, 0.40), (0.375, 0.335), (0.44, 0.31), (0.445, 0.20), (0.27, 0.175), (0.10, 0.20), (0.03, 0.30), (-0.14, 0.32), (-0.30, 0.34), (-0.43, 0.46)]
        jawp = [(-0.08, 0.41), (0.04, 0.41), (0.09, 0.23), (0.23, 0.14), (0.43, 0.155), (0.455, 0.09), (0.415, 0.03), (0.42, -0.05), (0.32, -0.09), (0.17, -0.05), (0.0, 0.04), (-0.07, 0.18)]
        eyes = [[(0.14, 0.575), (0.25, 0.615), (0.335, 0.56), (0.325, 0.44), (0.23, 0.395), (0.13, 0.46)]]
        nose = [(0.42, 0.435), (0.385, 0.40), (0.375, 0.335), (0.435, 0.315), (0.40, 0.37)]
        up_teeth, low_teeth = ((0.10, 0.20), (0.27, 0.172), (0.445, 0.20)), ((0.12, 0.185), (0.27, 0.135), (0.43, 0.150))
        mouth = [(0.02, 0.32), (0.15, 0.22), (0.44, 0.22), (0.42, 0.10), (0.15, 0.10), (0.03, 0.20)]
        cheek = [(-0.24, 0.42), (-0.08, 0.44), (0.06, 0.40), (0.16, 0.34)]
    f.shape(T(mouth), PIT, w=0)
    f.shape(T(J(jawp)), BONES, w=line, shade=DIM, shade_by=(0.7, 0.7))
    f.shape(T(cran), BONES, w=line * 1.1, shade=DIM, shade_by=(1.3, 0.5))
    for e in eyes:
        f.shape(T(e), PIT, w=line * 0.55)
    f.shape(T(nose), PIT, w=line * 0.4)
    # brows: heavy lines over the sockets, tilted for scorn or glee
    if kind == "34":
        f.stroke(T([(-0.15, 0.60 + brow), (-0.03, 0.66), (0.12, 0.60 - brow)]), line * 0.75)
        f.stroke(T([(0.21, 0.62 - brow), (0.34, 0.63 + brow)]), line * 0.6)
        f.stroke(T([(-0.33, 0.80), (-0.36, 0.66), (-0.30, 0.52)]), line * 0.45, color=120)
        f.stroke(T([(0.02, 1.0), (-0.03, 0.92), (0.02, 0.87), (-0.04, 0.80)]), line * 0.4, color=90)
    else:
        f.stroke(T([(0.10, 0.63 + brow), (0.24, 0.665), (0.38, 0.62 - brow)]), line * 0.75)
        f.stroke(T([(-0.10, 0.86), (-0.20, 0.70), (-0.14, 0.52)]), line * 0.45, color=120)
        f.stroke(T([(-0.20, 1.0), (-0.24, 0.92), (-0.19, 0.86), (-0.25, 0.80)]), line * 0.4, color=90)
        f.dot(*T([(-0.16, 0.36)])[0][:2], 0.45, PIT)
    f.stroke(T(cheek), line * 0.75)
    if teeth:
        for rows, low in ((up_teeth, False), (low_teeth, True)):
            pts = curve(J(rows) if low else rows, step=0.02)
            f.stroke(T([tuple(p) for p in pts[:: max(1, len(pts) // 4)]]), line * 0.45, taper=0.05)
            n = 7
            for i in range(1, n):
                p = pts[int(i / n * (len(pts) - 1))]
                h = 0.055 if not low else -0.055
                f.stroke(T([(p[0], p[1]), (p[0], p[1] + h)]), line * 0.42, taper=0)


def long_bone(f, a, b, w=3.0, line=0.85, fill=BONES):
    g = frame(a, b)
    r, h = w * 0.62, w * 0.34
    pts = [(-0.015, 0.0), (-0.005, r * 0.8), (0.055, r), (0.15, h * 1.15), (0.5, h * 0.85), (0.85, h * 1.2), (0.945, r * 1.05), (1.01, r * 0.75), (0.995, 0.0),
           (1.01, -r * 0.75), (0.945, -r * 1.05), (0.85, -h * 1.2), (0.5, -h * 1.05), (0.15, -h * 1.15), (0.055, -r), (-0.005, -r * 0.8)]
    f.shape([tuple(g(t, s)) for t, s in pts], fill, w=line, shade=DIM, shade_by=(0.55, 0.3))


def two_bones(f, a, b, w=2.6, side=1, line=0.75):
    g = frame(a, b)
    long_bone(f, g(0.05, side * w * 0.62), g(0.97, side * w * 0.60), w * 0.66, line)
    long_bone(f, g(0.0, -side * w * 0.22), g(1.0, -side * w * 0.12), w * 0.98, line)


def _finger(f, pts, w=1.0):
    f.stroke(pts, w + 1.05, SOOT, taper=0, smooth=False)


def hand(f, at, angle, kind="open", side=1, size=1.0):
    """Hand bones from the wrist `at`, pointing along `angle`; side +1 has the thumb on the left of that direction."""
    kinds = {  # per finger: the turn at the knuckle, then at the two joints
        "open": [(-20, 6, 6), (-7, 4, 4), (6, -4, -4), (19, -8, -8)],
        "splay": [(-32, 14, 16), (-11, 8, 10), (10, -2, -6), (31, -12, -14)],
        "grip": [(-10, -76, -95), (-3, -78, -95), (4, -80, -95), (11, -82, -95)],
        "point": [(-12, -80, -95), (-4, -82, -95), (3, -82, -95), (8, 0, -3)],
        "hold": [(-12, -38, -42), (-4, -42, -44), (4, -46, -46), (12, -48, -48)],
        "limp": [(-14, -22, -25), (-5, -22, -25), (4, -20, -25), (14, -18, -22)],
    }[kind]
    A = lambda q: np.array([math.cos(math.radians(q)), math.sin(math.radians(q))])
    across = A(angle + 90) * side
    curled = kind in ("grip", "point")
    f.shape([ellipse(at[0], at[1], 2.1 * size, 1.8 * size, angle)], BONES, w=0.7, smooth=False)

    def bones(pts):
        # every finger with its own dark edge, so that the hand never runs together into one pale spot
        f.stroke(pts, 1.75 * size, SOOT, taper=0, smooth=False)
        f.stroke(pts, 0.92 * size, BONES, taper=0, smooth=False)
        for p in pts[1:-1]:
            f.dot(p[0], p[1], 0.62 * size, BONES)

    def thumb():
        a = angle + side * (58 if kind in ("open", "splay") else 34)
        s = np.array(at) + size * 1.2 * across
        t1 = s + size * 2.7 * A(a)
        a -= side * (12 if not curled else 62)
        bones([s, t1, t1 + size * 2.4 * A(a)])
    if not curled:
        thumb()
    for i, (k, j1, j2) in enumerate(kinds):
        a = angle + side * k
        s = np.array(at) + size * (1.18 if curled else 1.0) * (i - 1.5) * across + size * 0.8 * A(angle)
        pts = [s]
        for length, turn in ((3.4, 0.0), (2.7, j1), (2.1, j2)):
            a += side * turn
            pts.append(pts[-1] + size * length * A(a))
        bones(pts)
    if curled:
        thumb()


def foot(f, at, way=1, angle=0.0, size=1.0):
    """A foot from the ankle, its toes to `way`; the angle lifts the heel (toes down) or the toes."""
    p = [(-3.9, -3.9), (-4.0, -1.4), (-1.6, 0.6), (1.8, 0.4), (4.4, -0.4), (7.6, -1.6), (10.8, -2.3), (11.4, -3.9), (7.0, -4.0), (3.8, -3.1), (1.0, -3.0), (-1.4, -4.2)]
    T = lambda q: turned([(x * way, y) for x, y in q], at, angle, size)
    f.shape(T(p), BONES, w=0.8, shade=DIM, shade_by=(0.2, 0.6))
    for l in ([(2.2, -0.9), (6.0, -2.2), (10.4, -3.0)], [(1.4, -1.9), (4.8, -2.8), (8.6, -3.5)]):
        f.stroke(T(l), 0.5)
    for x, y in ((7.2, -1.8), (9.2, -2.3)):
        f.stroke(T([(x, y), (x - 0.1, y - 1.7)]), 0.5, taper=0)


def vertebrae(f, line, w=3.4, count=5, fill=BONES, lw=0.7):
    p = curve(line, step=0.3)
    for i in range(count):
        a, b = p[int((i + 0.06) / count * (len(p) - 1))], p[int((i + 0.88) / count * (len(p) - 1))]
        g = frame(a, b)
        f.shape([tuple(g(t, s)) for t, s in ((0.0, w * 0.45), (0.5, w * 0.95), (1.0, w * 0.45), (1.0, -w * 0.45), (0.5, -w * 0.95), (0.0, -w * 0.45))], fill, w=lw)


def pelvis(f, at, angle=0.0, turn=0.0, size=1.0):
    half = [(0, 3.4), (2.2, 4.4), (5.4, 7.4), (8.6, 6.7), (9.1, 3.2), (7.4, 0.6), (7.9, -1.9), (6.0, -3.8), (4.6, -6.9), (2.8, -7.6), (1.7, -5.3), (0, -4.9)]
    T = lambda q: turned(q, at, angle, size)
    r, l = 1.0 - 0.28 * max(turn, 0), 1.0 + 0.28 * min(turn, 0)
    whole = [(x * r, y) for x, y in half] + [(-x * l, y) for x, y in half[-2:0:-1]]
    f.shape(T(whole), BONES, w=0.95, shade=DIM, shade_by=(0.9, 0.7))
    f.shape(T([(-3.4 * l, 0.9), (0, 1.8), (3.4 * r, 0.9), (2.6 * r, -2.4), (0, -3.6), (-2.6 * l, -2.4)]), PIT, w=0.5)
    f.shape(T([(-2.6, 4.2, 1), (2.6, 4.2, 1), (1.4, 0.4), (0, -1.8), (-1.4, 0.4)]), BONES, w=0.65)
    for y in (2.8, 1.4, 0.2):
        f.stroke(T([(-1.4 + (2.8 - y) * 0.25, y), (1.4 - (2.8 - y) * 0.25, y)]), 0.4)
    for s, k in ((1, r), (-1, l)):
        f.shape([ellipse(*T([(s * 3.9 * k, -4.4)])[0][:2], 1.35 * k, 1.75, angle + s * 20)], PIT, w=0.45, smooth=False)
        f.stroke(T([(s * 2.9 * k, 3.6), (s * 5.4 * k, 3.7), (s * 7.2 * k, 5.2)]), 0.55, color=95)


def chest(f, neck, waist, turn=0.0, width=10.6):
    """The rib cage hung on the line from the neck's foot to the waist. turn moves the breastbone to +x or -x."""
    n, wst = np.array(neck, float), np.array(waist, float)
    d = wst - n
    d = d / np.linalg.norm(d)
    e = np.array([-d[1], d[0]])      # +x side when the figure stands upright
    if e[0] < 0:
        e = -e
    P = lambda x, y: tuple(n + d * y * 0.86 + e * x)
    m = turn * 3.6
    wr, wl = width * (1 - 0.16 * max(turn, 0)), width * (1 + 0.16 * min(turn, 0))
    prof = [(0.0, 0.36), (2.5, 0.64), (6.5, 0.90), (12.0, 1.0), (17.5, 1.0), (22.0, 0.90), (25.0, 0.72)]
    out = [P(wr * k, y) for y, k in prof] + [P(m * 0.6 + 2.0, 21.0), P(m * 0.6, 18.8), P(m * 0.6 - 2.0, 21.0)] + [P(-wl * k, y) for y, k in reversed(prof)]
    f.shape(out, PIT, w=0.9)
    for i in range(7):       # the ribs of the back, seen through
        y = 4.0 + i * 2.9
        k = float(np.interp(y, [p[0] for p in prof], [p[1] for p in prof]))
        for s, w in ((1, wr), (-1, wl)):
            f.stroke([P(s * 1.2 - m * 0.3, y - 1.2), P(s * w * 0.55 * k, y - 0.6), P(s * w * 0.93 * k, y + 1.6)], 0.85, BACK, taper=0.1)
    vertebrae(f, [P(-m * 0.35, 2.0), P(-m * 0.35, 24.0)], 2.2, 7, BACK, 0.4)
    for i in range(8):       # the front ribs: down from the breastbone, then up to the side
        t = i / 7.0
        y = 3.2 + i * 2.75
        k = float(np.interp(y, [p[0] for p in prof], [p[1] for p in prof]))
        at = min(y - 0.6 + t * -1.4, 17.2)
        for s, w in ((1, wr), (-1, wl)):
            x0, x1 = m + s * 1.3, s * w * k * 1.0
            low = y + 1.7 + t * 1.5
            path = [P(x0, at), P(x0 + (x1 - x0) * (0.34 + 0.12 * t), low), P(x0 + (x1 - x0) * 0.74, low - 0.7), P(x1, y - 0.9 + t * 0.6)]
            f.stroke(path, 2.05, SOOT, taper=0.03)
            f.stroke(path, 1.28, BONES if s * 1 < 0 or t < 2 else DIM, taper=0.03)
    f.shape([P(m - 1.9, 1.0), P(m + 1.9, 1.0), P(m + 1.25, 4.4), P(m + 1.55, 13.8), P(m, 18.6), P(m - 1.55, 13.8), P(m - 1.25, 4.4)], BONES, w=0.75, shade=DIM, shade_by=(0.7, 0.2))
    return P


def shoulders(f, P, joints, turn=0.0):
    m = turn * 3.6
    for s, j in ((1, joints[0]), (-1, joints[1])):
        a = P(m + s * 1.6, 1.4)
        g = frame(a, j)
        f.shape([tuple(g(t, q)) for t, q in ((0.0, 1.0), (0.3, 1.5), (0.65, 0.4), (1.02, 1.2), (1.04, -0.8), (0.65, -1.2), (0.3, 0.1), (0.0, -0.9))], BONES, w=0.8)


def cloth_strip(f, points, widths, fill, folds=2, **kw):
    p = f.limb(points, widths, fill, **kw)
    mid = curve(points)
    for i in range(folds):
        off = (i + 1) / (folds + 1) - 0.5
        q = mid[int(len(mid) * 0.08):int(len(mid) * (0.7 + 0.2 * (i % 2)))]
        w = np.interp(np.linspace(0, 1, len(mid)), np.linspace(0, 1, len(widths)), widths)[int(len(mid) * 0.08):int(len(mid) * (0.7 + 0.2 * (i % 2)))]
        tan = np.gradient(q, axis=0)
        tan /= np.maximum(np.linalg.norm(tan, axis=1), 1e-6)[:, None]
        q = q + np.stack([-tan[:, 1], tan[:, 0]], 1) * (w * off)[:, None]
        f.stroke([tuple(v) for v in q[:: max(1, len(q) // 8)]], 0.6, taper=0.4)
    return p


def skeleton(f, pose, before_arms=None, last=None):
    """A whole skeleton. pose: P pelvis centre, N foot of the neck, turn, tilt (pelvis), head {at, angle, kind, mirror, jaw, brow},
    legs [(ankle, bend, foot way, foot angle)] for (+x hip, -x hip), arms [(hand, bend, kind, angle, thumb side)] for (+x, -x shoulder),
    back: names of limbs that go behind the body ('arm0', 'arm1', 'leg0', 'leg1')."""
    P, N = np.array(pose["P"], float), np.array(pose["N"], float)
    turn, tilt = pose.get("turn", 0.0), pose.get("tilt", 0.0)
    behind = pose.get("back", ())
    slope = pose.get("slope", 0.0)
    hips = [tuple(turned([(7.3, -1.2)], P, tilt)[0]), tuple(turned([(-7.3, -1.2)], P, tilt)[0])]
    down = (P - N) / np.linalg.norm(P - N)
    side = np.array([-down[1], down[0]])
    if side[0] < 0:
        side = -side
    bend = pose.get("curve", 0.0)
    waist = (N + P) * 0.5 + side * bend + down * 2.0
    chest_down = (waist - N) / np.linalg.norm(waist - N)
    cs = np.array([-chest_down[1], chest_down[0]])
    if cs[0] < 0:
        cs = -cs
    sh = [N + cs * 11.0 + chest_down * (2.0 - slope), N - cs * 11.0 + chest_down * (2.0 + slope)]
    rise = pose.get("rise", (0.0, 0.0))
    sh = [sh[0] - chest_down * rise[0], sh[1] - chest_down * rise[1]]

    def leg(i):
        ankle, b, way, ang = pose["legs"][i]
        knee, a = reach(hips[i], ankle, FEMUR, SHIN, b)
        two_bones(f, knee, a, 3.3, side=1 if i == 0 else -1)
        long_bone(f, hips[i], knee, 4.1)
        f.shape([ellipse(*knee, 1.7, 1.9)], BONES, w=0.75, smooth=False)
        foot(f, a, way, ang)

    def arm(i):
        target, b, kind, ang, thumb = pose["arms"][i][:5]
        elbow, h = reach(sh[i], target, HUMERUS, FOREARM, b)
        long_bone(f, sh[i], elbow, 3.4)
        two_bones(f, elbow, h, 2.8, side=thumb)
        hand(f, h, ang, kind, thumb, pose.get("hand_size", 1.05))
        return h

    for i in (0, 1):
        if "leg%d" % i in behind:
            leg(i)
    for i in (0, 1):
        if "arm%d" % i in behind:
            arm(i)
    vertebrae(f, [tuple(N + chest_down * 18.0), tuple(waist + (P - waist) * 0.45 + chest_down * 1.5), tuple(P + (N - P) / np.linalg.norm(N - P) * 3.0)], 3.0, 5)
    for i in (0, 1):
        if "leg%d" % i not in behind and pose.get("legs_under", True):
            leg(i)
    pelvis(f, tuple(P), tilt, turn)
    for i in (0, 1):
        if "leg%d" % i not in behind and not pose.get("legs_under", True):
            leg(i)
    h = pose["head"]
    vertebrae(f, [tuple(N + chest_down * 0.5), tuple((N + np.array(h["at"])) * 0.5), tuple(np.array(h["at"]) + (0, 3.0))], 2.4, 4)
    C = chest(f, tuple(N), tuple(N + chest_down * 25), turn)
    shoulders(f, C, sh, turn)
    if before_arms:
        before_arms(f)
    skull(f, h["at"], h.get("angle", 0.0), h.get("size", 16.0), h.get("kind", "34"), h.get("mirror", False), h.get("jaw", 0.08), h.get("brow", 0.0))
    for i in (0, 1):
        if "arm%d" % i not in behind:
            arm(i)
    if last:
        last(f)
    return {"shoulders": sh, "hips": hips}
