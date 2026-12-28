"""The nave of the village church: rubble walls with stone gables, buttresses, dressed arches round its windows, the great doors and a roof
of shingles. The kit keeps the rooms, the tracery and all collision; the bell tower is a model of its own (tools/forge/forge_bell_tower.py)."""
import numpy as np
from shapely.geometry import LineString, Polygon
from shapely.ops import unary_union

import layout
import masonry
import roof
from layout import AGE_PLAIN
from masonry import rect
from mesh import Frame, Surface, block, lining, panel, stone, torus

FRONT, BACK, HALF, EAVE = -1.0, -15.0, 4.0, 4.6
TOWER = (-8.0, -5.0)                      # its left side and its back; it stands against the nave's left wall
PAINTING = (0.0, 1.1, 9.8, 3.4)            # the Dance of Death on the right wall: u, v, u, v
DOOR_BACK = -0.255                       # the leaves' face, behind the splayed stone frame of the kit (VillageBuilder.ARCH_BACK)
DOOR_WIDE, DOOR_FOOT = 1.085, 0.145      # each leaf, and how high it hangs over the nave's floor (0.13), which the left one sweeps
UP = np.array([0.0, 1.0, 0.0])
OUT = np.array([0.0, 0.0, 1.0])
PLAIN = (AGE_PLAIN, 0.0)


def arch(half, spring, apex, steps=7):
    """The right half of a pointed arch as VillageBuilder.arch_profile draws it, from its spring to its apex."""
    rise = apex - spring
    centre = (rise * rise - half * half) / (2 * half)
    a = np.arctan2(rise, centre) * np.arange(steps) / steps
    return [(float((half + centre) * np.cos(x) - centre), float(spring + (half + centre) * np.sin(x))) for x in a] + [(0.0, apex)]


def splayed(half, sill, spring, apex, splay):
    """Its outer rim in the wall's face (VillageBuilder.arch_wall)."""
    inner = [(half, sill)] + arch(half, spring, apex)
    n = len(inner) - 1
    return [(x + (splay if i < n else 0), max(y + splay * (-0.8 if i == 0 else i / n), 0.0)) for i, (x, y) in enumerate(inner)]


WINDOW = splayed(1.15, 0.85, 2.0, 3.45, 0.12)
DOOR = splayed(1.04, 0.08, 1.9, 3.42, 0.14)
layout.OUTLINE["gothic-window"] = [(0, WINDOW[0][1])] + WINDOW
layout.OUTLINE["door-gothic"] = [(0, 0)] + [(DOOR[0][0], 0.0)] + DOOR[1:]


def house():
    x, z, no = np.array([1.0, 0, 0]), np.array([0, 0, 1.0]), np.zeros(3)
    window = lambda u: layout.Opening("gothic-window", u, 0)
    walls = [layout.Wall(np.array([-HALF, 0, FRONT]), x, z, 2 * HALF, [["stone"]], [layout.Opening("door-gothic", HALF, 0)]),
             layout.Wall(np.array([HALF, 0, FRONT]), -z, x, FRONT - BACK, [["stone"]], [window(12.0)]),
             layout.Wall(np.array([HALF, 0, BACK]), -x, -z, 2 * HALF, [["stone"]], [window(HALF)]),
             layout.Wall(np.array([-HALF, 0, BACK]), z, -x, TOWER[1] - BACK, [["stone"]], [window(2.0), window(6.0), window(10.0)])]
    return layout.House("poi_church", walls, 1, [], 0.0, (0.0, 0.5 * (FRONT + BACK), 8.6, 14.6, 0.1), 4177, layout.Roof(np.array([0, EAVE, 0.5 * (FRONT + BACK)]) + no, 8, FRONT - BACK))


def build(f):
    h = f.h
    f.inside = Surface("mat_church_stone")
    frames = [Frame(w.origin, w.along, w.out) for w in h.walls]
    foot(f)
    stones, taken = f.corners(h.walls, (0.04, EAVE - 0.05), low=0.24, high=0.42, long=(0.5, 0.8), short=(0.24, 0.36))
    for wall, frame, corner, hold in zip(h.walls, frames, stones, taken):
        gabled = abs(wall.out[2]) > 0.5
        region = rect(0, 0.04, wall.width, EAVE)
        round_ones = []
        if gabled:
            mid = 0.5 * wall.width
            u = np.linspace(wall.width, 0, 25)
            region = region.union(Polygon([(0, EAVE - 0.1), (wall.width, EAVE - 0.1), *[(x, float(roof.under(f, x - mid)) + 0.13) for x in u]]))
            round_ones = eye(f, wall, frame, mid)
        face(f, wall, frame, region, corner, hold, round_ones)
        if gabled:
            roof.purlins(f, wall, frame)
        else:
            f.timber(frame, (-0.03, EAVE - 0.09), (wall.width + 0.03, EAVE - 0.09), 0.26, 0.075, PLAIN, deep=0.24, rough=0.009, bow=0.014)
    for side, z in ((1, -11.0), (1, -15.0), (-1, -7.0), (-1, -11.0), (-1, -15.0)):
        buttress(f, side, z)
    doors(f, h.walls[0], frames[0])
    roof.cover(f)
    cross(f)
    return [f.rubble, f.stone, f.wood, f.iron, f.inside]


def face(f, wall, frame, region, corner, taken, round_ones):
    """One side of the nave: rubble, the arches' dressed stones, and a dark lining behind it all against rays through the kit's joints."""
    holes, dressed = [], []
    for o in wall.openings:
        ring = o.outline()
        holes.append(Polygon(ring))
        spring = np.sort(ring[ring[:, 0] == ring[:, 0].max()][:, 1])[-1]
        dressed += [p.intersection(region) for p in masonry.surround(ring, spring, f.rng, None if o.door else 0.17, arch=(0.3, 0.4), jamb=(0.26, 0.5))]
        path = ring[ring[:, 1] > 0.02] if o.door else np.vstack([ring, ring[:1]])
        lining(f.rubble, frame, path, -0.1, 0.0, PLAIN, 0.55, 3.0)
    for hole, around in round_ones:
        holes.append(hole)
        dressed += around
    hole = unary_union(holes)
    dressed = masonry.fit([p.difference(hole) for p in dressed if not p.is_empty], taken)
    f.lay(wall, frame, corner, tall=(0.02, 0.05), mark=lambda u, v: PLAIN)
    f.lay(wall, frame, [(p, -0.16) for p in dressed], tall=(0.02, 0.045), tone=(0.7, 1.02), mark=lambda u, v: PLAIN)
    free = region.difference(hole)
    painted = abs(wall.out[0] - 1) < 0.1

    def limits(u, v):
        """In front of the kit's stone round the openings, behind the painted plaster; elsewhere the joints are full of mortar."""
        near = np.zeros(np.shape(u), bool)
        for o in wall.openings:
            near |= (np.abs(u - o.u) < 1.62) & (v < 3.85)
        on = painted & (u > PAINTING[0]) & (u < PAINTING[2]) & (v > PAINTING[1]) & (v < PAINTING[3])
        course = (abs(wall.out[0]) > 0.5) & (v > EAVE - 0.7)      # the kit's last course shows inside, it lies right behind
        return np.where(near, -0.044, np.where(course, 0.0, -0.06)), np.where(on, 0.012, 0.1)
    f.skin(frame, free, corner + dressed, lambda mid: ([0] * len(mid), lambda key, p: PLAIN), limits, shade=0.72)
    for way, n in ((-1, -0.13), (1, -0.115)):
        panel(f.rubble, frame, free.buffer(-0.01), n, way, 0.3, PLAIN)
    if abs(wall.out[2]) > 0.5:                                         # the gable as one sees it from the nave
        panel(f.inside, frame, region.intersection(rect(0, EAVE - 0.6, wall.width, 20)), -0.24, -1, 1.0, PLAIN)


def eye(f, wall, frame, mid):
    """A small round window high in the gable: a ring of wedges, a stone cross in it, darkness behind."""
    at, r = np.array([mid, EAVE + 1.75]), 0.4
    turn = np.linspace(0, 2 * np.pi, 33)[:-1]
    circle = lambda q: at + q * np.stack([np.cos(turn), np.sin(turn)], 1)
    hole = Polygon(circle(r))
    around = []
    cuts = np.linspace(0, 2 * np.pi, 14) + f.rng.normal(0, 0.03, 14)
    cuts[-1] = cuts[0] + 2 * np.pi
    for a, b in zip(cuts[:-1], cuts[1:]):
        s = np.linspace(a, b, 4)
        ray = np.stack([np.cos(s), np.sin(s)], 1)
        around.append(Polygon(np.concatenate([at + r * ray, (at + (r + f.rng.uniform(0.2, 0.28)) * ray)[::-1]])).buffer(-0.006, join_style="mitre"))
    ring = circle(r + 0.01)
    lining(f.rubble, frame, np.vstack([ring, ring[:1]]), -0.2, 0.0, PLAIN, 0.5, 3.0)
    panel(f.wood, frame, hole.buffer(0.03), -0.17, 1, 0.05, PLAIN)
    for a, b in (((0, -r), (0, r)), ((-r, 0), (r, 0))):
        stone(f.stone, frame, LineString([at + a, at + b]).buffer(0.05, cap_style="flat"), -0.03, f.rng, PLAIN, base=-0.16, tone=0.8, edge=0.012, tilt=0.0, rough=0.004)
    return [(hole, around)]


def buttress(f, side, z):
    """Blocks one on the other, each as deep as the buttress, and a sloping stone on top."""
    out = np.array([side, 0, 0.0])
    along = np.cross(UP, out)
    deep = 0.47
    frame = Frame(np.array([side * (HALF + deep), 0, z]), along, out)
    at = masonry.corner_courses(0.02, 3.62, f.rng, 0.26, 0.46)
    for k, (a, b) in enumerate(zip(at[:-1], at[1:])):
        cuts = [-0.25, 0.25] if k % 3 else [-0.25, f.rng.uniform(-0.05, 0.05), 0.25]
        for c, d in zip(cuts[:-1], cuts[1:]):
            stone(f.stone, frame, rect(c + 0.004 + f.rng.uniform(-0.012, 0.004), a + 0.005, d - 0.004 + f.rng.uniform(-0.004, 0.012), b - 0.005), f.rng.uniform(-0.012, 0.014), f.rng, PLAIN,
                  base=-deep - 0.06, tone=float(np.exp(f.rng.uniform(-0.28, 0.16))), edge=0.02, tilt=0.03)
    lean = np.array([side * 0.8, 0.6, 0.0])
    slope = Frame(np.array([side * (HALF + deep + 0.05), 3.6, z]), along, lean, up=np.cross(lean, along))
    stone(f.stone, slope, rect(-0.29, -0.03, 0.29, 0.66), 0.06, f.rng, PLAIN, base=-0.14, tone=0.85, edge=0.03, tilt=0.01)


def half_door(f, frame, mid, way, face_at):
    """One leaf of the great doors under its half of the pointed arch: five boards on long iron straps, studded, ledges and a brace behind them. It reaches
    from `mid`, where the two meet, to the side `way`; `face_at`: its face, out of the wall."""
    rng = f.rng
    head = np.array(arch(1.09, 1.9, 3.5))[::-1]
    top = lambda x: float(np.interp(abs(x), head[:, 0], head[:, 1]))
    wide_at = lambda v: float(np.interp(v, head[::-1][:, 1], head[::-1][:, 0]))
    cuts = np.concatenate([[0], np.cumsum(rng.uniform(0.85, 1.2, 5))])
    cuts *= DOOR_WIDE / cuts[-1]
    for s0, s1 in zip(cuts[:-1], cuts[1:]):
        s0 = s0 + (0.004 if s0 == 0 else 0)
        m = 0.5 * (s0 + s1)
        low, high = DOOR_FOOT + rng.uniform(0, 0.012), max(0.5 * (top(s0) + top(s1)), top(m) - 0.01)      # the outermost is cut along a steep curve
        steep = (top(s1) - top(s0)) / (s1 - s0)
        f.board(frame, (mid + way * m, low, face_at - 0.025 + rng.normal(0, 0.002)), (mid + way * m, high, face_at - 0.025), s1 - s0 - rng.uniform(0.004, 0.01), 0.05, OUT, PLAIN,
                tone=float(rng.uniform(0.7, 1.05)), tip=-steep * way)
    straps = (0.55, 1.35, 2.15)
    for v in straps:
        reach = min(0.9, wide_at(v) - 0.12) if v > 1.9 else 0.9
        v += rng.normal(0, 0.01)
        f.strap(frame, (mid + way * 1.03, v, face_at + 0.005), (mid + way * (1.03 - reach), v + rng.normal(0, 0.012), face_at + 0.005), OUT, PLAIN, wide=0.065)
        for k in (-1, 1):                                     # its end splits in two
            f.strap(frame, (mid + way * (1.06 - reach), v, face_at + 0.004), (mid + way * (0.97 - reach), v + 0.085 * k, face_at + 0.004), OUT, PLAIN, wide=0.032)
    for v in np.arange(0.28, 3.1, 0.23):
        for s0, s1 in zip(cuts[:-1], cuts[1:]):
            x = 0.5 * (s0 + s1) + rng.normal(0, 0.008)
            if v < top(x) - 0.12 and min(abs(v - q) for q in straps) > 0.07:
                f.nail(frame, np.array([mid + way * x, v + rng.normal(0, 0.006), face_at + 0.004]))
    at = np.array([mid + way * 0.15, 1.12, face_at])
    f.strap(frame, at + (0, -0.12, 0.004), at + (0, 0.14, 0.004), OUT, PLAIN, wide=0.08)
    torus(f.iron, frame, at + (0, -0.05, 0.026), 0.085, 0.011, 0.16, PLAIN)
    ledges = (0.42, 1.28, 2.24)
    for v in ledges:
        f.board(frame, (mid + way * 0.05, v, face_at - 0.068), (mid + way * (min(wide_at(v + 0.09), DOOR_WIDE) - 0.06), v + rng.normal(0, 0.008), face_at - 0.068), 0.17, 0.036, OUT, PLAIN)
    for a, b in zip(ledges[:-1], ledges[1:]):                  # rising from the hinge
        f.board(frame, (mid + way * 0.93, a + 0.1, face_at - 0.066), (mid + way * 0.12, b - 0.1, face_at - 0.066), 0.13, 0.028, OUT, PLAIN)
    x = np.linspace(0.004, DOOR_WIDE - 0.01, 12)
    line = [(mid + way * s, top(s) - 0.012) for s in x]
    behind = Polygon([(mid + way * x[0], DOOR_FOOT + 0.02), *line, (mid + way * x[-1], DOOR_FOOT + 0.02)]).buffer(0)
    for side in (1, -1):                                          # darkness between the boards, seen from outside and from the nave
        panel(f.wood, frame, behind, face_at - 0.026 + 0.004 * side, side, 0.05, PLAIN)


def doors(f, wall, frame):
    """The great doors' right leaf, barred for good, with the board that covers the joint; the left one is a door of its own (moving_door). Both strike
    against a rebate of dressed stone behind the kit's splayed frame and a worn threshold, so no light gets round them."""
    mid = 0.5 * wall.width
    half_door(f, frame, mid, 1, DOOR_BACK)
    top = arch(1.09, 1.9, 3.5)[-1][1]
    f.board(frame, (mid, DOOR_FOOT + 0.02, DOOR_BACK + 0.012), (mid, top - 0.03, DOOR_BACK + 0.012), 0.075, 0.03, OUT, PLAIN, tone=0.75)
    for v in (0.86, 1.72):                                      # two bolts into the floor and the ledge
        f.strap(frame, (mid + 0.09, v - 0.24, DOOR_BACK - 0.09), (mid + 0.09, v + 0.24, DOOR_BACK - 0.09), -OUT, PLAIN, wide=0.03)
    back, front = DOOR_BACK + 0.004, DOOR_BACK + 0.085          # up to the frame's own back
    inner = [(1.045, DOOR_FOOT - 0.06)] + arch(1.045, 1.9, 3.43, 12)
    outer = [(1.42, DOOR_FOOT - 0.06)] + arch(1.42, 1.9, 3.85, 12)
    ring = lambda half: np.array([(mid + x, y) for x, y in half] + [(mid - x, y) for x, y in half[-2::-1]])
    lining(f.stone, frame, ring(inner), back, front, PLAIN, 0.6, 0.8)
    band = Polygon(np.vstack([ring(outer), ring(inner)[::-1]]))
    for at, way in ((back, -1), (front, 1)):
        panel(f.stone, frame, band, at, way, 0.55, PLAIN)
    f.board(frame, (mid - 1.06, DOOR_FOOT - 0.005, DOOR_BACK + 0.035), (mid + 1.06, DOOR_FOOT - 0.005, DOOR_BACK + 0.035), 0.05, 0.06, OUT, PLAIN, tone=0.6)


def moving_door(f):
    """The great doors' left leaf in the door scene's own frame: its hinge at x = 0, the outside at +z (tools/world/house_doors.gd)."""
    frame = Frame((0, 0, 0), (1, 0, 0), (0, 0, 1))
    half_door(f, frame, DOOR_WIDE, -1, 0.025)
    inside = Frame((0, 0, 0), (-1, 0, 0), (0, 0, -1))           # its ring on the nave's side
    at = np.array([-(DOOR_WIDE - 0.15), 1.12, 0.027])
    f.strap(inside, at + (0, -0.12, 0.004), at + (0, 0.14, 0.004), OUT, PLAIN, wide=0.08)
    torus(f.iron, inside, at + (0, -0.05, 0.026), 0.07, 0.01, 0.16, PLAIN)
    return [f.wood, f.iron]


def foot(f):
    """Stones along the foot of nave and tower and two worn steps before the great doors."""
    h = f.h
    walls = h.walls
    left = layout.Wall(walls[3].origin, walls[3].along, walls[3].out, FRONT - BACK)
    keep = (h.walls, h.plinth)
    h.walls = [layout.Wall(w.origin, w.along, w.out, w.width) for w in walls[:3]] + [left]
    f.footing([Frame(w.origin, w.along, w.out) for w in h.walls])
    x, z = np.array([1.0, 0, 0]), np.array([0, 0, 1.0])
    h.walls = [layout.Wall(np.array([TOWER[0], 0, FRONT]), x, z, 4.0), layout.Wall(np.array([TOWER[0], 0, TOWER[1]]), z, -x, 4.0), layout.Wall(np.array([-HALF, 0, TOWER[1]]), -x, -z, 4.0)]
    h.plinth = (TOWER[0] + 2.0, TOWER[1] + 2.0, 4.6, 4.6, 0.1)
    f.footing([Frame(w.origin, w.along, w.out) for w in h.walls])
    h.walls, h.plinth = keep
    flat = Frame(np.array([0, 0, FRONT]), x, UP, up=-z)
    for row, (near, far, high) in enumerate(((0.28, 0.86, 0.085), (0.86, 1.38, 0.03))):
        at = -2.2
        while at < 2.15:
            b = at + f.rng.uniform(0.55, 1.0)
            b = 2.2 if 2.2 - b < 0.35 else b
            stone(f.stone, flat, rect(at + 0.008, -far + f.rng.normal(0, 0.015), b - 0.008, -near - 0.01), high + f.rng.normal(0, 0.006), f.rng, PLAIN, base=-0.25, tone=float(f.rng.uniform(0.8, 1.1)),
                  edge=0.03, step=0.16, tilt=0.012, rough=0.008)
            at = b


def cross(f):
    """A small cross of stone on the front gable's top."""
    top = f.h.roof.at + np.array([0, 5.6 + 0.1, 0.5 * f.h.roof.length + 0.75])
    frame = Frame(top, (1, 0, 0), (0, 0, 1))
    block(f.stone, frame, rect(-0.16, -0.12, 0.16, 0.16), 0.13, f.rng, PLAIN, tone=0.85, edge=0.03)
    block(f.stone, frame, Polygon([(-0.055, 0.1), (0.055, 0.1), (0.05, 0.5), (0.24, 0.48), (0.24, 0.63), (0.05, 0.61), (0.06, 0.88), (-0.06, 0.88), (-0.05, 0.61), (-0.24, 0.63), (-0.24, 0.48), (-0.05, 0.5)]), 0.055, f.rng, PLAIN,
          tone=0.85, edge=0.014, hollow=True)
