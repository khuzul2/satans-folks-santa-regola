"""Forges the outside of a village house: rubble walls bent after the relief of a photographed one, dressed stones at corners and openings, uneven plaster
between hewn beams, shutters of single boards; and the two door leaves.
    python3 tools/forge/houses/build.py poi_house_3 door_flat [...]   -> content_src/houses/<id>.shell
Then tools/world/bake_buildings.tscn -- --only=<id> puts the shell in the place of the kit's outer faces, house_doors.tscn the leaves (README.md)."""
import gzip
import json
import os
import sys

import numpy as np
import shapely
from shapely.geometry import LineString, Polygon
from shapely.ops import unary_union

import church
import churchyard
import flags
import layout
import market_cross
import masonry
import nave
import roof
from layout import AGE_CHIMNEY, AGE_DOOR, AGE_PLAIN, AGE_WINDOW, DOOR_HEAD, MODULE_M, STOREY_M, WINDOW_HEAD
import village_gate
from masonry import rect
from mesh import Frame, Relief, Surface, beam, bends, fbm, lining, noise, panel, sheet, stone, sweep, torus

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "../../.."))
LOD_EDGE_M = (0.010, 0.032)            # how far the second and the third level of detail stray from the first
UP = np.array([0.0, 1.0, 0.0])
OUT = np.array([0.0, 0.0, 1.0])
BASE_TOP = 0.66                          # the stone foot of a timbered house
PANE_IN = 0.09                           # the bake sets the panes this far back into the wall (HouseShell.PANE_IN_M)
PLAIN = (AGE_PLAIN, 0.0)
RUBBLE = Relief(os.path.join(ROOT, "content_src/houses/rubble_height.png"), 3.0, 0.24, 0.80)    # broken_wall is 3 m wide
STRAYS = (0.012, 0.028, 0.055)            # metres the rubble's three levels of detail may stray from the photograph's relief
BEHIND = -0.024                          # how deep the skin of rubble lies behind the dressed stones
LIMED = ("poi_rectory", "poi_priest_house")      # their walls are masonry under lime plaster where the kit's are plain
TIMBER_GABLE = ("poi_baker",)              # the others close theirs with boards


class Forge:
    def __init__(self, house):
        self.h = house
        self.rng = np.random.default_rng(house.seed)
        self.rubble = Surface("mat_house_rubble", grain=True)
        self.stone = Surface("mat_house_stone")
        self.plaster = Surface("mat_house_plaster")
        self.wood = Surface("mat_house_wood", grain=True)
        self.iron = Surface("mat_iron")

        self.bone = Surface("mat_house_bone")
    # -- marks -------------------------------------------------------------------------------------------------------------------
    def mark(self, wall, u, v):
        """The age mark of what stands at (u, v): soot over the opening of its module, damp at its foot."""
        storey = int(np.clip(v // STOREY_M, 0, self.h.storeys - 1))
        for o in wall.openings:
            if o.storey == storey and abs(u - o.u) <= 0.5 * MODULE_M:
                if o.door:
                    return (AGE_DOOR + float(np.clip(u - o.u, -1.9, 1.9)), v - storey * STOREY_M - DOOR_HEAD)
                return (AGE_WINDOW + float(np.clip(u - o.u, -1.9, 1.9)), v - storey * STOREY_M - WINDOW_HEAD)
        return PLAIN

    def sheet_marks(self, wall):
        def of(mid):
            keys = [(int(u // MODULE_M), int(v // STOREY_M)) for u, v in mid]

            def corner(key, at):
                m = self.mark(wall, (key[0] + 0.5) * MODULE_M, (key[1] + 0.5) * STOREY_M)
                if m[0] == AGE_PLAIN:
                    return m
                door = m[0] >= 0.5 * (AGE_WINDOW + AGE_DOOR)
                return ((AGE_DOOR if door else AGE_WINDOW) + float(np.clip(at[0] - (key[0] + 0.5) * MODULE_M, -1.9, 1.9)),
                        at[1] - key[1] * STOREY_M - (DOOR_HEAD if door else WINDOW_HEAD))
            return keys, corner
        return of

    # -- masonry -----------------------------------------------------------------------------------------------------------------
    @staticmethod
    def pier(wall, at_end, v0, v1):
        """How wide the wall is between its end and the first opening at that height."""
        room = wall.width
        for o in wall.openings:
            ring = o.outline()
            if ring[:, 1].min() < v1 and ring[:, 1].max() > v0:
                room = min(room, wall.width - ring[:, 0].max() if at_end else ring[:, 0].min())
        return room

    def corners(self, walls, zones, low=0.2, high=0.36, long=(0.42, 0.66), short=(0.2, 0.3), out=0.03):
        """Long and short stones in turn where each wall meets the next. `zones`: (v0, v1). Returns the stones and what they cover, per wall."""
        stones = [[] for _ in walls]
        taken = [[] for _ in walls]
        for i, wall in enumerate(walls):
            j = (i + 1) % len(walls)
            at = masonry.corner_courses(*zones, self.rng, low, high)
            turn = self.rng.random() < 0.5
            meet = np.linalg.norm(wall.origin + wall.along * wall.width - walls[j].origin) < 0.3
            for a, b in zip(at[:-1], at[1:]):
                l, s = self.rng.uniform(*long), self.rng.uniform(*short)
                a2, b2 = a + 0.006, b - 0.006
                w = wall.width
                if not meet:                                    # an open front: both walls end there
                    for k, x0, x1 in ((i, w - l, w), (j, 0, s + 0.16)):
                        stones[k].append((rect(x0, a2, x1, b2), -0.21))
                        taken[k].append(rect(x0, a, x1, b))
                    continue
                room = self.pier(wall, True, a, b) if turn else self.pier(walls[j], False, a, b)
                if room < l + 0.16:                             # a narrow pier: one stone from the corner to the opening
                    l = room
                if turn:
                    stones[i].append((rect(w - l, a2, w + out, b2), -s))
                else:
                    stones[j].append((rect(-out, a2, l, b2), -s))
                taken[i].append(rect(w - (l if turn else s), a, w, b))
                taken[j].append(rect(0, a, s if turn else l, b))
                turn = not turn
        return stones, taken

    def lay(self, wall, frame, polygons, base=-0.03, tall=(0.006, 0.03), tone=(0.72, 1.2), mark=None, tilt=0.035):
        for item in polygons:
            poly, depth = item if isinstance(item, tuple) else (item, base)
            c = poly.centroid
            stone(self.stone, frame, poly, float(self.rng.uniform(*tall)), self.rng, mark(c.x, c.y) if mark else self.mark(wall, c.x, c.y), base=depth,
                  tone=float(np.exp(self.rng.uniform(*np.log(tone)))), tilt=tilt, edge=0.013, rough=0.007)

    def skin(self, frame, region, dressed, marks, limits=None, shade=1.0):
        """The rubble of `region`, sunk behind the `dressed` stones that stand before it; `limits(u, v)`: how deep and how far out it may lie there."""
        rng = self.rng
        du, dv, seed = rng.uniform(0, RUBBLE.metres), rng.uniform(0, RUBBLE.metres), int(rng.integers(1 << 28))
        front = unary_union([p[0] if isinstance(p, tuple) else p for p in dressed]) if dressed else Polygon()
        shapely.prepare(front)

        def height(u, v):
            h = np.clip(RUBBLE.at(u + du, v + dv), -0.09, 0.055) + 0.012 * fbm(u * 0.6, v * 0.6, seed)
            h = h if limits is None else np.clip(h, *limits(u, v))
            if front.is_empty:
                return h
            return np.minimum(h, BEHIND + 2.2 * shapely.distance(front, shapely.points(u, v)))
        tone = lambda u, v: shade + 0.16 * fbm(u * 0.8, v * 0.8, seed + 21)
        sheet(self.rubble, frame, region, height, tone, marks, rng, points=bends(region, height, STRAYS),
              uv_of=lambda u, v: np.column_stack([(u + du) / RUBBLE.metres, -(v + dv) / RUBBLE.metres]))

    def stone_wall(self, wall, frame, v0, v1, corner, taken):
        """Rubble from v0 to v1 with its dressed openings."""
        holes, dressed = [], []
        for o in wall.openings:
            ring = o.outline()
            if ring[:, 1].min() >= v1 or ring[:, 1].max() <= v0:
                continue
            holes.append(Polygon(ring))
            if ring[:, 1].max() < v1:
                spring = ring[:, 1].max() if not o.round else np.sort(ring[ring[:, 0] == ring[:, 0].max()][:, 1])[-1]
                around = masonry.surround(ring, spring, self.rng, None if o.door else 0.12)
                dressed += [p.intersection(rect(0, v0, wall.width, v1)) for p in around]
        hole = unary_union(holes) if holes else Polygon()
        dressed = masonry.fit([p.difference(hole) for p in dressed], taken)
        self.lay(wall, frame, corner)
        self.lay(wall, frame, [(p, -0.21) for p in dressed], tone=(0.8, 1.2))
        self.skin(frame, rect(0, v0, wall.width, v1).difference(hole), corner + dressed, self.sheet_marks(wall))

    # -- timber ------------------------------------------------------------------------------------------------------------------
    def timber(self, frame, a, b, wide, front, mark, deep=0.14, **more):
        """A beam in the wall whose face stands `front` metres out of it."""
        a, b = (*a, front - 0.5 * deep), (*b, front - 0.5 * deep)
        beam(self.wood, frame, a, b, wide, deep, OUT, self.rng, mark, tone=float(self.rng.uniform(0.78, 1.12)), **more)

    def timber_beam(self, frame, a, b, wide, deep, out, mark, **more):
        """A beam that stands free, by its axis."""
        more = {"tone": float(self.rng.uniform(0.75, 1.1)), "chamfer": 0.013, "rough": 0.005} | more
        beam(self.wood, frame, a, b, wide, deep, out, self.rng, mark, whole=True, caps=True, **more)

    def timbered(self, wall, frame, storey):
        """Plaster between hewn posts, rails and braces."""
        rng, b = self.rng, storey * STOREY_M
        foot = BASE_TOP if storey == 0 else b + 0.12
        head = b + 2.88
        mine = [o for o in wall.openings if o.storey == storey]
        doors = [o for o in mine if o.door]
        # sill beam, broken by the doors
        at = 0.0
        if storey == 0:
            for o in sorted(doors, key=lambda o: o.u) + [None]:
                end = wall.width if o is None else o.u - 0.72
                if end - at > 0.1:
                    self.timber(frame, (at, foot + 0.1), (end, foot + 0.1), 0.2, 0.036, PLAIN, rough=0.006)
                at = wall.width if o is None else o.u + 0.72
        self.timber(frame, (-0.03, b + 3.0), (wall.width + 0.03, b + 3.0), 0.24, 0.042, PLAIN, rough=0.007, bow=0.012)
        low = foot + (0.2 if storey == 0 else 0.0)
        count = int(round(wall.width / MODULE_M))
        for i in range(1, count):
            u = i * MODULE_M + rng.normal(0, 0.02)
            self.timber(frame, (u, low), (u + rng.normal(0, 0.012), head), rng.uniform(0.15, 0.19), 0.033, PLAIN)
        for i in range(count):
            u0, u1 = i * MODULE_M + 0.08, (i + 1) * MODULE_M - 0.08
            mid = 0.5 * (u0 + u1)
            o = next((o for o in mine if abs(o.u - mid) < 0.5), None)
            mark = self.mark(wall, mid, b + 1.5)
            if o is not None and not o.door:
                ring = o.outline()
                sill, top = ring[:, 1].min(), ring[:, 1].max()
                self.timber(frame, (u0, sill - 0.07), (u1, sill - 0.07), 0.13, 0.05, mark)
                if not o.round:
                    self.timber(frame, (u0, top + 0.09), (u1, top + 0.09), 0.16, 0.028, mark)
                for way in (-1, 1):
                    x = o.u + way * (abs(ring[:, 0] - o.u).max() + 0.055)
                    self.timber(frame, (x, sill), (x, top if not o.round else ring[ring[:, 0] == ring[:, 0].max()][:, 1].max() + 0.05), 0.11, 0.026, mark)
                if sill - low > 0.5:                              # a short stud or a brace under the window
                    x = mid + rng.uniform(-0.25, 0.25)
                    self.timber(frame, (x, low), (x + rng.uniform(-0.3, 0.3), sill - 0.13), 0.12, 0.02, mark)
            elif o is not None:
                top = o.outline()[:, 1].max()
                self.timber(frame, (u0, top + 0.08), (u1, top + 0.08), 0.17, 0.05, mark)
            elif wall.styles[storey][i] == "grid":
                for k in (-0.33, 0.33):
                    self.timber(frame, (mid + k + rng.normal(0, 0.02), low), (mid + k + rng.normal(0, 0.03), head), rng.uniform(0.1, 0.13), 0.026, PLAIN)
                for v in (b + 1.05, b + 1.95):
                    self.timber(frame, (u0, v + rng.normal(0, 0.03)), (u1, v + rng.normal(0, 0.03)), rng.uniform(0.1, 0.13), 0.018, PLAIN)
            else:
                way = 1 if (i + storey) % 2 else -1
                self.timber(frame, (mid - way * 0.78, low), (mid + way * 0.62, head), 0.15, 0.024, PLAIN, bow=0.02)
                v = b + rng.uniform(1.45, 1.75)
                self.timber(frame, (u0, v), (u1, v + rng.normal(0, 0.02)), 0.13, 0.017, PLAIN)

    def corner_posts(self, frames, walls, v0, v1):
        for frame, wall in zip(frames, walls):
            beam(self.wood, frame, (wall.width - 0.085, v0, -0.085), (wall.width - 0.085, v1, -0.085), 0.25, 0.25, OUT, self.rng, PLAIN, chamfer=0.022,
                 rough=0.006, whole=True, tone=float(self.rng.uniform(0.8, 1.05)))

    def bare(self, region, wall, v0, v1, count, seed):
        """Where the plaster has fallen, and points along the edges of what is left."""
        broken = []
        for _ in range(count):
            c = np.array([self.rng.uniform(0.4, wall.width - 0.4), v0 + (v1 - v0) * self.rng.beta(1.1, 2.0)])
            r = self.rng.uniform(0.14, 0.4)
            t = np.linspace(0, 2 * np.pi, 40, endpoint=False)
            k = 1 + 0.42 * noise(np.cos(t) * 1.6 + c[0], np.sin(t) * 1.6 + c[1], seed) + 0.16 * noise(np.cos(t) * 5 + c[0], np.sin(t) * 5, seed + 2)
            broken.append(Polygon(np.stack([c[0] + r * 1.25 * k * np.cos(t), c[1] + r * k * np.sin(t)], 1)).buffer(0))
        gone = unary_union(broken).intersection(region) if broken else Polygon()
        rims = []
        for g in (gone.geoms if hasattr(gone, "geoms") else [gone]):
            if g.is_empty or g.geom_type != "Polygon":
                continue
            for off in (0.007, -0.007):
                line = g.buffer(off).boundary
                for l in (line.geoms if hasattr(line, "geoms") else [line]):
                    rims.append(np.array([l.interpolate(s).coords[0] for s in np.arange(0, l.length, 0.03)]))
        shapely.prepare(gone)
        return gone, np.concatenate(rims) if rims else None

    def limed(self, wall, frame, v0, v1, corner, taken):
        """A masonry wall under lime plaster: its dressed stones stand out of it, and where it has fallen the rubble shows."""
        rng = self.rng
        seed = int(rng.integers(1 << 28))
        holes, dressed = [], []
        for o in wall.openings:
            ring = o.outline()
            if ring[:, 1].min() >= v1 or ring[:, 1].max() <= v0:
                continue
            holes.append(Polygon(ring))
            spring = ring[:, 1].max() if not o.round else np.sort(ring[ring[:, 0] == ring[:, 0].max()][:, 1])[-1]
            dressed += [p.intersection(rect(0, v0, wall.width, v1)) for p in masonry.surround(ring, spring, rng, None if o.door else 0.12)]
        hole = unary_union(holes) if holes else Polygon()
        dressed = masonry.fit([p.difference(hole) for p in dressed], taken)
        self.lay(wall, frame, corner, tall=(0.022, 0.042))
        self.lay(wall, frame, [(p, -0.21) for p in dressed], tall=(0.022, 0.04), tone=(0.8, 1.2))
        region = rect(0, v0, wall.width, v1).difference(hole)
        gone, rims = self.bare(region, wall, v0, v1, int(rng.integers(2, 4)) + int(wall.width / 3), seed)
        front = unary_union([p[0] for p in corner] + dressed)
        shapely.prepare(front)

        def height(u, v):
            h = 0.013 + 0.012 * fbm(u * 0.9, v * 0.9, seed + 5) + 0.004 * noise(u * 6, v * 6, seed + 8)
            return np.where(shapely.contains_xy(gone, u, v), -0.13, h) if not gone.is_empty else h

        def tone(u, v):
            t = 0.88 + 0.15 * fbm(u * 0.9, v * 0.7, seed + 13)
            return np.where(shapely.contains_xy(gone, u, v), 0.5, t) if not gone.is_empty else t
        sheet(self.plaster, frame, region, height, tone, self.sheet_marks(wall), rng, step=0.15, extra=rims)
        for g in (gone.geoms if hasattr(gone, "geoms") else [gone]):
            if not g.is_empty and g.geom_type == "Polygon":
                self.skin(frame, g.buffer(0.03).intersection(region), corner + dressed, self.sheet_marks(wall))

    def infill(self, wall, frame, v0, v1, region=None, count=None, marks=None):
        """Old lime plaster on wattle; where it has fallen, the laths."""
        seed = int(self.rng.integers(1 << 28))
        region = rect(0, v0, wall.width, v1) if region is None else region
        holes = [Polygon(o.outline(0.02)) for o in wall.openings]
        region = region.difference(unary_union(holes)) if holes else region
        gone, extra = self.bare(region, wall, v0, v1, int(self.rng.integers(1, 3)) + int(wall.width / 4) if count is None else count, seed)

        def height(u, v):
            h = 0.006 + 0.011 * fbm(u * 1.3, v * 1.3, seed + 5) + 0.004 * noise(u * 7, v * 7, seed + 8)
            return np.where(shapely.contains_xy(gone, u, v), -0.042 + 0.006 * noise(u * 9, v * 9, seed), h) if not gone.is_empty else h

        def tone(u, v):
            t = 0.88 + 0.13 * fbm(u * 1.1, v * 0.8, seed + 13)
            return np.where(shapely.contains_xy(gone, u, v), 0.22, t) if not gone.is_empty else t

        sheet(self.plaster, frame, region, height, tone, marks or self.sheet_marks(wall), self.rng, step=0.15, extra=extra)
        if gone.is_empty:
            return
        gu0, gv0, gu1, gv1 = gone.bounds
        v = v0 + 0.03
        while v < gv1:
            line = LineString([(gu0 - 0.05, v), (gu1 + 0.05, v + self.rng.normal(0, 0.01))]).intersection(gone.buffer(0.03))
            for l in (line.geoms if hasattr(line, "geoms") else [line]):
                if l.geom_type == "LineString" and l.length > 0.08 and self.rng.random() > 0.1:
                    (a, b) = (l.coords[0], l.coords[-1])
                    beam(self.wood, frame, (*a, -0.026), (*b, -0.026), 0.03, 0.014, OUT, self.rng, self.mark(wall, a[0], a[1]), chamfer=0.003, rough=0.002, bow=0.008, tone=0.8)
            v += self.rng.uniform(0.045, 0.062)

    # -- openings ----------------------------------------------------------------------------------------------------------------
    def board(self, frame, a, b, wide, thick, out, mark, **more):
        more = {"tone": float(self.rng.uniform(0.72, 1.15)), "seg": 0.5} | more
        beam(self.wood, frame, a, b, wide, thick, out, self.rng, mark, chamfer=0.004, rough=0.0018, bow=0.004, caps=True, whole=True, **more)

    def strap(self, frame, a, b, out, mark, wide=0.042):
        beam(self.iron, frame, a, b, wide, 0.007, out, self.rng, mark, chamfer=0.002, seg=0.3, rough=0.0008, bow=0.002, caps=True)
        a, b = np.asarray(a, float), np.asarray(b, float)
        for s in (0.08, 0.36, 0.64, 0.92):
            self.nail(frame, a + (b - a) * s + np.asarray(out) * 0.003, out, mark)

    def nail(self, frame, at, out=OUT, mark=PLAIN):
        beam(self.iron, frame, at - UP * 0.009, at + UP * 0.009, 0.018, 0.012, out, self.rng, mark, chamfer=0.005, seg=1, rough=0, bow=0, caps=True, near=True)

    def leaf(self, frame, hinge, way, angle, width, sill, top, mark, inset=0.0, count=3, sag=0.0):
        """One shutter: boards on two ledges, hung at `hinge` (u, n); it reaches `width` to the side `way`, turned `angle` out of the wall.
        `top(s)`: how high it is s metres from the hinge."""
        rng = self.rng
        side = np.array([way * np.cos(angle), 0, np.sin(angle)])
        face = np.array([-way * np.sin(angle), 0, np.cos(angle)])
        up = UP + side * sag
        base = np.array([hinge[0], 0, hinge[1]])
        cuts = np.linspace(0, 1, count + 1)
        cuts[1:-1] += rng.normal(0, 0.03, count - 1)
        for i in range(count):
            s0, s1 = cuts[i] * width, cuts[i + 1] * width
            mid = 0.5 * (s0 + s1)
            lo = sill + rng.uniform(0.004, 0.022)
            hi = top(mid) - rng.uniform(0.006, 0.02)
            slope = (top(s1) - top(s0)) / (s1 - s0)
            shift = face * rng.normal(0, 0.0025)
            self.board(frame, base + side * mid + up * lo + shift, base + side * mid + up * hi + shift + side * rng.normal(0, 0.003), (s1 - s0) - rng.uniform(0.004, 0.009), 0.026, face, mark,
                       tip=slope * float(np.sign(np.cross(face, UP) @ side)))
        for v in (sill + 0.17, min(top(0.02), top(width - 0.02)) - 0.2):
            v += rng.normal(0, 0.012)
            back = -face * 0.026
            self.board(frame, base + side * 0.02 + up * v + back, base + side * (width - 0.03) + up * (v + rng.normal(0, 0.006)) + back, 0.1, 0.026, face, mark)
            front = face * 0.0165
            self.strap(frame, base - side * 0.02 + up * v + front, base + side * width * rng.uniform(0.72, 0.9) + up * v + front, face, mark)

    def window(self, wall, frame, o):
        rng = self.rng
        ring = o.outline()
        half = abs(ring[:, 0] - o.u).max()
        sill, top = ring[:, 1].min(), ring[:, 1].max()
        mark = self.mark(wall, o.u, sill + 0.7)
        head = ring[(ring[:, 0] >= o.u - 1e-6) & (ring[:, 1] > sill + 0.2)]
        head = head[np.argsort(head[:, 0])]
        above = lambda x: float(np.interp(abs(x), head[:, 0] - o.u, head[:, 1])) if o.round else top
        if o.shutters == "closed":
            gap = rng.uniform(0.004, 0.012)
            for way in (-1, 1):                                  # no light comes through between its boards
                panel(self.wood, frame, Polygon(ring).buffer(0.03), -0.062, way, 0.2, mark)
            for way in (-1, 1):
                width = half - gap
                self.leaf(frame, (o.u - way * (half - 0.004), -0.052 + rng.normal(0, 0.003)), way, rng.normal(0, 0.008), width, sill,
                          lambda s, w=width: above(half - s), mark, count=3 if half > 0.4 else 2)
            return
        # The frame, one post and the bars before the panes
        path = np.vstack([ring, ring[:1]])
        n = -PANE_IN
        sweep(self.wood, frame, path, 0.06, n - 0.05, n + 0.035, mark, rng, tone=0.8)
        self.board(frame, (o.u, sill + 0.04, n + 0.012), (o.u, top - 0.03, n + 0.012), 0.05, 0.05, OUT, mark)
        for v in np.linspace(sill, above(half), 4)[1:]:
            if v < top - 0.05:
                self.board(frame, (o.u - half + 0.03, v, n + 0.006), (o.u + half - 0.03, v, n + 0.006), 0.026, 0.03, OUT, mark)
        for x in (-0.5, 0.5):
            if half > 0.4:
                self.board(frame, (o.u + x * half, sill + 0.04, n + 0.004), (o.u + x * half, above(x * half) - 0.03, n + 0.004), 0.022, 0.024, OUT, mark)
        # a sill board, worn at its front
        self.board(frame, (o.u - half - 0.05, sill - 0.004, -0.02), (o.u + half + 0.05, sill - 0.004 + rng.normal(0, 0.004), -0.02), 0.035, 0.2, OUT, mark, tone=0.9)
        for way in (-1, 1):
            room = (wall.width - o.u if way > 0 else o.u) - half
            for other in wall.openings:
                if other.storey == o.storey and way * (other.u - o.u) > 0.1:
                    room = min(room, 0.5 * abs(other.u - o.u) - half)
            width = half - 0.02
            least = np.arccos(np.clip((room - 0.05) / width, 0, 0.985))
            angle = least + abs(rng.normal(0, 0.12)) + 0.06
            self.leaf(frame, (o.u + way * (half + 0.03), 0.07), way, angle, width, sill + 0.01, lambda s, w=width: above(half - s) if o.round else top, mark,
                      count=3 if half > 0.4 else 2, sag=rng.normal(0, 0.012))

    def reveal(self, wall, frame, o, of_stone):
        """Closes the wall's thickness round an opening, back to the room's plaster."""
        ring = o.outline(0.012)
        start = int(np.argmin(ring[:, 0] + ring[:, 1])) if not o.door else int(np.argmax(ring[:, 0] - ring[:, 1]))
        path = np.roll(ring, -start, 0)
        path = path[path[:, 1] > 0.02] if o.door else np.vstack([path, path[:1]])
        if o.door:
            path = np.vstack([[path[0][0], 0.0], path, [path[-1][0], 0.0]])
        lining(self.rubble if of_stone else self.plaster, frame, path, -0.206, 0.0, self.mark(wall, o.u, o.storey * STOREY_M + 1.2), 0.6, RUBBLE.metres)

    def door_frame(self, wall, frame, o):
        """Two hewn posts and a lintel, or the wooden arch of a round door."""
        mark = self.mark(wall, o.u, 1.0)
        v0 = 0.02
        if o.round:
            ring = o.outline()
            path = np.vstack([p for p in ring if p[1] > 0.01])
            path = path[np.argsort(np.arctan2(path[:, 1] - 1.2, path[:, 0] - o.u))]
            path = np.vstack([[path[0][0], v0], path, [path[-1][0], v0]])
            sweep(self.wood, frame, path, 0.15, -0.24, -0.02, mark, self.rng, tone=0.85)
        else:
            for way in (-1, 1):
                self.timber(frame, (o.u + way * 0.645, v0), (o.u + way * 0.645, 2.26), 0.165, 0.045, mark, deep=0.29, rough=0.005, whole=True)
            self.timber(frame, (o.u - 0.8, 2.235), (o.u + 0.8, 2.235), 0.2, 0.062, mark, deep=0.3, rough=0.006, whole=True)

    # -- the rest ----------------------------------------------------------------------------------------------------------------
    def footing(self, frames):
        """Rough stones along the foot of the walls and a worn slab before the door."""
        cx, cz, sx, sz, top = self.h.plinth
        for wall, frame in zip(self.h.walls, frames):
            centre = np.array([cx, 0, cz])
            half = 0.5 * (sx if abs(wall.out[0]) > 0.5 else sz)
            deep = float((centre + wall.out * half - frame.o) @ wall.out)
            ends = 0.5 * ((sx if abs(wall.along[0]) > 0.5 else sz) - wall.width)
            flat = Frame(frame.o, wall.along, UP, up=-wall.out)
            at = -ends
            doors = [o for o in wall.openings if o.door]
            while at < wall.width + ends - 0.05:
                long = self.rng.uniform(0.38, 0.8)
                door = next((o for o in doors if at < o.u + 0.7 and at + long > o.u - 0.75), None)
                reach = deep + self.rng.uniform(-0.05, 0.05)
                lift = top + self.rng.uniform(-0.045, 0.012)
                if door is not None:
                    long, reach, lift = max(door.u + 0.78 - at, 0.5), deep + 0.07, top + 0.012
                end = min(at + long, wall.width + ends)
                poly = Polygon([(at + 0.008, -reach), (end - 0.008, -reach + self.rng.normal(0, 0.02)), (end - 0.008, 0.02), (at + 0.008, 0.02)])
                stone(self.stone, flat, poly, lift, self.rng, PLAIN, base=-0.35, tone=float(self.rng.uniform(0.7, 1.05)), edge=0.035, step=0.16, tilt=0.012, rough=0.007)
                at = end

    def chimney(self, at, wide, deep, high, on_ground):
        """`on_ground`: it leans on the house from its foot; one that goes on above the walls stands free there."""
        x, y, z = at
        c = lambda dx, dz: np.array([x + dx * wide * 0.5, y, z + dz * deep * 0.5])
        walls = [layout.Wall(c(-1, 1), np.array([1.0, 0, 0]), np.array([0, 0, 1.0]), wide), layout.Wall(c(1, 1), np.array([0, 0, -1.0]), np.array([1.0, 0, 0]), deep),
                 layout.Wall(c(1, -1), np.array([-1.0, 0, 0]), np.array([0, 0, -1.0]), wide), layout.Wall(c(-1, -1), np.array([0, 0, 1.0]), np.array([-1.0, 0, 0]), deep)]
        frames = [Frame(w.origin, w.along, w.out) for w in walls]
        smoke = lambda u, v: (AGE_CHIMNEY, self.h.chimney_top - (y + v))
        stones, _ = self.corners(walls, (0.0, high), long=(0.3, 0.42), short=(0.17, 0.24))
        for w, f, corner in zip(walls, frames, stones):
            low = 0.0
            if on_ground and w.out[2] > 0.5:
                low = self.h.storeys * STOREY_M
                if high < low + 1:
                    continue
                corner = [c for c in corner if c[0].centroid.y > low]
            self.lay(w, f, corner, mark=smoke, tilt=0.02)
            self.skin(f, rect(0, low, w.width, high), corner, lambda mid: ([0] * len(mid), lambda key, p: smoke(p[0], p[1])))
        if on_ground and high < self.h.storeys * STOREY_M + 1:
            return
        flat = Frame(np.array([x, y + high, z]), (1, 0, 0), UP, up=(0, 0, -1))
        w, d, r = 0.5 * wide + 0.07, 0.5 * deep + 0.07, 0.24
        for poly in (rect(-w, -d, w * 0.1, -d + r), rect(w * 0.1, -d, w, -d + r), rect(-w, d - r, -w * 0.2, d), rect(-w * 0.2, d - r, w, d), rect(-w, -d + r, -w + r, d - r),
                     rect(w - r, -d + r, w, d - r)):
            stone(self.stone, flat, poly.buffer(-0.005), 0.07 + self.rng.uniform(-0.012, 0.015), self.rng, smoke(0, high), base=-0.16, tone=0.8, tilt=0.03)
        flue = rect(-w + r - 0.02, -d + r - 0.02, w - r + 0.02, d - r + 0.02)
        sheet(self.stone, flat, flue, lambda u, v: 0 * u - 0.12, lambda u, v: 0 * u + 0.02, lambda mid: ([0] * len(mid), lambda key, p: smoke(0, high)), self.rng, step=0.4)

    def ends(self):
        """The two sides the roof's gables stand on, front and back, and their frames; an open front has no wall in the plan."""
        out = []
        for way in (1.0, -1.0):
            wall = next((w for w in self.h.walls if w.out[2] * way > 0.5), None)
            if wall is None:
                left = next(w for w in self.h.walls if w.out[0] * way < -0.5)
                wall = layout.Wall(left.origin + left.along * left.width, np.array([way, 0, 0]), np.array([0, 0, way]), float(self.h.roof.span), [["open"]] * self.h.storeys)
            out.append((wall, Frame(wall.origin, wall.along, wall.out)))
        return out

    def open_front(self, wall, frame):
        """Two hewn posts on their stones, the lintel and its braces."""
        top = STOREY_M * self.h.storeys
        for u, way in ((0.0, 1), (wall.width, -1)):
            stone(self.stone, Frame(frame.point((u, 0.0, 0.1)), wall.along, UP, up=-wall.out), rect(-0.27, -0.27, 0.27, 0.27), 0.24, self.rng, PLAIN, base=-0.3, tone=0.85, edge=0.03)
            self.timber_beam(frame, (u, 0.2, 0.1), (u, top - 0.1, 0.1), 0.33, 0.33, OUT, PLAIN, chamfer=0.03, rough=0.008, bow=0.012)
            self.timber_beam(frame, (u + way * 0.08, top - 1.05, 0.1), (u + way * 0.92, top - 0.12, 0.1), 0.15, 0.17, OUT, PLAIN, bow=0.02)
        self.timber_beam(frame, (-0.32, top + 0.02, 0.1), (wall.width + 0.32, top + 0.02, 0.1), 0.32, 0.33, OUT, PLAIN, chamfer=0.028, rough=0.009, bow=0.025)

    def tiled(self):
        """All that thatch hides on the other houses: shingles, gables and the beams under the eaves."""
        h = self.h
        base = STOREY_M * h.storeys
        roof.cover(self)
        for wall, frame in self.ends():
            open_front = wall.styles[0] == ["open"]
            if open_front:
                self.open_front(wall, frame)
            roof.gable(self, wall, frame, base, "timber" if h.id in TIMBER_GABLE else "boards")
            if wall.out[2] > 0.5:
                for x in h.pents:
                    roof.pent(self, wall, frame, float((x - wall.origin[0]) * wall.along[0]))
        for wall in h.walls:
            if abs(wall.out[0]) > 0.5:
                frame = Frame(wall.origin, wall.along, wall.out)
                for v, front in ((base + 0.12, 0.05), (base + 0.37, 0.075)):
                    self.timber(frame, (-0.03, v), (wall.width + 0.03, v), 0.265, front, PLAIN, deep=0.24, rough=0.008, bow=0.014)

    def run(self):
        h = self.h
        frames = [Frame(w.origin, w.along, w.out) for w in h.walls]
        self.footing(frames)
        solid = [all(k == "stone" for w in h.walls for k in w.styles[s]) for s in range(h.storeys)]
        top = 0.0
        for s in range(h.storeys):
            if solid[s]:
                top = (s + 1) * STOREY_M
            else:
                top = max(top, BASE_TOP if s == 0 else 0.0)
                break
        if h.id in LIMED:
            return self.masoned(frames, top if solid[0] else 0.0)
        stones, taken = self.corners(h.walls, (0.04, top))
        for wall, frame, corner, hold in zip(h.walls, frames, stones, taken):
            self.stone_wall(wall, frame, 0.04, top, corner, hold)
        for s in range(h.storeys):
            if solid[s]:
                continue
            self.corner_posts(frames, h.walls, top if s == 0 else s * STOREY_M, (s + 1) * STOREY_M)
        for wall, frame in zip(h.walls, frames):
            for s in range(h.storeys):
                if not solid[s]:
                    self.timbered(wall, frame, s)
            if top < h.storeys * STOREY_M:
                self.infill(wall, frame, top - 0.01, h.storeys * STOREY_M)
            else:
                self.timber(frame, (-0.04, top - 0.02), (wall.width + 0.04, top - 0.02), 0.2, 0.05, PLAIN, bow=0.012)
            for o in wall.openings:
                (self.door_frame if o.door else self.window)(wall, frame, o)
                self.reveal(wall, frame, o, solid[o.storey])
        return self.closed()

    def masoned(self, frames, bare):
        """The walls of a house of masonry: rubble up to `bare`, lime plaster above."""
        h = self.h
        high = h.storeys * STOREY_M
        stones, taken = self.corners(h.walls, (0.04, high))
        for wall, frame, corner, hold in zip(h.walls, frames, stones, taken):
            low = [c for c in corner if c[0].centroid.y < bare]
            if bare:
                self.stone_wall(wall, frame, 0.04, bare, low, hold)
                self.timber(frame, (-0.04, bare), (wall.width + 0.04, bare), 0.2, 0.05, PLAIN, bow=0.012)
            self.limed(wall, frame, max(bare, 0.04), high, [c for c in corner if c[0].centroid.y >= bare], hold)
            for o in wall.openings:
                (self.door_frame if o.door else self.window)(wall, frame, o)
                self.reveal(wall, frame, o, True)
        return self.closed()

    def closed(self):
        for at, wide, deep, high in self.h.chimneys:
            self.chimney(at, wide, deep, high, at[1] < 0.5)
        if self.h.roof is not None:
            self.tiled()
        return [self.rubble, self.stone, self.plaster, self.wood, self.iron]
        if self.h.id == "poi_smith":
            flags.smithy(self)


def door_leaf(round_top):
    """A door of five boards on three ledges, in the door scene's own frame: its hinge at x = 0, the outside at +z."""
    f = Forge(layout.House("door", [], 1, [], 0.0, (), 77 if round_top else 41))
    rng, frame = f.rng, Frame((0, 0, 0), (1, 0, 0), (0, 0, 1))
    wide, foot = 1.122, 0.012
    top = (lambda x: 2.146 + 0.23 * np.sqrt(max(0.0, 1 - ((x - 0.5 * wide) / (0.5 * wide)) ** 2))) if round_top else (lambda x: 2.142)
    cuts = np.concatenate([[0], np.cumsum(rng.uniform(0.8, 1.25, 5))])
    cuts *= wide / cuts[-1]
    face = 0.022
    for s0, s1 in zip(cuts[:-1], cuts[1:]):
        mid = 0.5 * (s0 + s1)
        thick = 0.04 + rng.uniform(-0.003, 0.003)
        head = min(top(s0 + 0.004), top(s1 - 0.004), top(mid)) if not round_top else top(mid)
        slope = (top(s1 - 0.004) - top(s0 + 0.004)) / (s1 - s0 - 0.008)
        f.board(frame, (mid, foot + rng.uniform(0, 0.012), 0.0), (mid + rng.normal(0, 0.002), head - rng.uniform(0.002, 0.008), 0.0), s1 - s0 - rng.uniform(0.004, 0.009), thick, OUT, PLAIN,
                tone=float(rng.uniform(0.7, 1.05)), tip=-slope)
    line = [(x, top(x) - 0.012) for x in np.linspace(0.01, wide - 0.01, 9 if round_top else 2)]
    for way in (-1, 1):                                          # no light comes through between its boards
        panel(f.wood, frame, Polygon([(0.01, foot + 0.02), *line, (wide - 0.01, foot + 0.02)]), 0.004 * way, way, 0.2, PLAIN)
    ledges = (0.27, 1.12, 1.88)
    for v in ledges:
        f.board(frame, (0.05, v, -0.036), (wide - 0.05, v + rng.normal(0, 0.008), -0.036), 0.15, 0.034, OUT, PLAIN)
        for s0, s1 in zip(cuts[:-1], cuts[1:]):
            for k in (0.28, 0.72):
                f.nail(frame, np.array([s0 + (s1 - s0) * k + rng.normal(0, 0.008), v + rng.normal(0, 0.02), face]))
    for a, b in zip(ledges[:-1], ledges[1:]):                      # braces, rising from the hinge
        f.board(frame, (0.14, a + 0.09, -0.034), (wide - 0.14, b - 0.09, -0.034), 0.12, 0.026, OUT, PLAIN)
    for v in (0.42, 1.74):
        f.strap(frame, (-0.004, v, face + 0.004), (0.86 + rng.uniform(-0.04, 0.04), v + rng.normal(0, 0.006), face + 0.004), OUT, PLAIN, wide=0.055)
    at = np.array([wide - 0.16, 1.03, face])
    beam(f.iron, frame, at + (0, -0.09, 0.003), at + (0, 0.10, 0.003), 0.07, 0.008, OUT, rng, PLAIN, chamfer=0.003, seg=1, rough=0.001, bow=0, caps=True)
    torus(f.iron, frame, at + (0, -0.02, 0.018), 0.062, 0.0075, 0.16, PLAIN)
    beam(f.iron, frame, at + (0, 0.05, 0.012), at + (0, 0.026, 0.012), 0.026, 0.026, OUT, rng, PLAIN, chamfer=0.006, seg=1, rough=0, bow=0, caps=True)
    beam(f.iron, frame, (wide - 0.31, 1.02, -0.026), (wide - 0.01, 1.02, -0.026), 0.045, 0.014, OUT, rng, PLAIN, chamfer=0.003, seg=1, rough=0.001, bow=0, caps=True, whole=True)   # the bar inside
    return [f.wood, f.iron]


def write(path, surfaces):
    """The file the bake reads: gzip of the header's length, the header (JSON) and the arrays one after another."""
    head, blob = [], b""
    for s in surfaces:
        if not s.count:
            continue
        p, n, tone, mark, uv, t, idx = s.arrays()
        entry = {"material": s.material, "count": len(p), "grain": s.grain, "lod_edge": list(LOD_EDGE_M), "at": {}, "tris": [len(i) for i in idx]}

        def put(name, a, kind):
            nonlocal blob
            raw = np.ascontiguousarray(a, kind).tobytes()
            entry["at"][name] = [len(blob), len(raw)]
            blob += raw
        put("p", p, "<f4")
        put("n", n, "<f4")
        put("tone", np.clip(tone * 127.5, 0, 255).round(), "u1")
        put("mark", mark, "<f4")
        if s.grain:
            put("uv", uv, "<f4")
            put("t", np.column_stack([t, np.ones(len(t))]), "<f4")
        for k, tri in enumerate(idx):
            put("i%d" % k, tri[:, ::-1], "<i4")                      # Godot's front faces turn clockwise
        head.append(entry)
    text = json.dumps(head, separators=(",", ":")).encode()
    text += b" " * (-len(text) % 4)
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "wb") as f:
        f.write(gzip.compress(len(text).to_bytes(4, "little") + text + blob, 9, mtime=0))
    return head


def inn_chimney(f):
    """The inn is still built of the kit (tools/world/build_inn.gd), which gave its great hearth no way out: a stack over the hearth, from the loft through
    the tiles to a metre above the ridge."""
    f.chimney((3.22, 9.6, -3.0), 0.96, 1.25, 3.15, False)
    return [f.rubble, f.stone]


# What has no plan of a house: its own module builds it.
OWN = {"poi_church": lambda: church.build(Forge(church.house())), "poi_church_nave": lambda: nave.build(Forge(layout.House("nave", [], 1, [], 0.0, (), 2210))), "door_church": lambda: church.moving_door(Forge(layout.House("door", [], 1, [], 0.0, (), 118))),
       "poi_inn_chimney": lambda: inn_chimney(Forge(layout.House("poi_inn_chimney", [], 0, [], 12.75, None, 477))),
       "poi_gate": lambda: village_gate.build(Forge(layout.House("poi_gate", [], 0, [], 0.0, None, 1180))),
       "poi_square": lambda: market_cross.build(Forge(layout.House("poi_square", [], 0, [], 0.0, None, 902))),
       "poi_church__yard": lambda: churchyard.build(Forge(layout.House("yard", [], 0, [], 0.0, None, 3311)), os.environ.get("YARD_FENCE", "wood"))}


def main(ids):
    for i in ids:
        path = os.path.join(ROOT, "content_src/houses", i + ".shell")
        if i in OWN:
            head = write(path, OWN[i]())
        else:
            head = write(path, door_leaf(i == "door_round") if i.startswith("door_") else Forge(layout.read(os.path.join(ROOT, "content_src/buildings", i + ".tscn"), i)).run())
        print(i, " ".join("%s %s" % (e["material"], "/".join(map(str, e["tris"]))) for e in head), "%.2f MB" % (os.path.getsize(path) / 1e6))


if __name__ == "__main__":
    main(sys.argv[1:])
