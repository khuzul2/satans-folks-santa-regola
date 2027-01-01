#!/usr/bin/env python3
"""The woodcut drawings of the things one carries (art-direction.md 12): bone ink on nothing, carved. Deterministic (seeded per drawing).
Each thing is a few cut blocks, front ones over back ones with a carved gap between. A block is solid ink where the light falls (upper left);
towards its shadow side the knife takes out grooves that follow the form, wider the darker, down to thin lines of ink.
Usage: python3 tools/forge/ui/item_icons.py [--out assets/ui/icons] [--sheet PATH]   (needs numpy and Pillow)
"""
from __future__ import annotations

import argparse
import math
import zlib
from pathlib import Path

import numpy as np
from PIL import Image, ImageChops, ImageDraw, ImageFilter, ImageFont

REPO = Path(__file__).resolve().parents[3]
BONE = (237, 227, 199)                  # WoodcutDraw.BONE
WORK = 1024                             # drawn at this size, on a 1000 x 1000 board
SIZE = 256                              # saved at this size; shown at 64 and 128
PITCH = 46.0                            # board units from one groove to the next: still three lines a tone at 64 px
GAP = 17.0                              # the carved line round a block that lies over another


# --- shapes (board units) --------------------------------------------------------------------------------------------

def ellipse(cx, cy, rx, ry, turn=0.0, a0=0.0, a1=360.0, n=60):
    c, s = math.cos(math.radians(turn)), math.sin(math.radians(turn))
    out = []
    for i in range(n + 1):
        a = math.radians(a0 + (a1 - a0) * i / n)
        x, y = rx * math.cos(a), ry * math.sin(a)
        out.append((cx + x * c - y * s, cy + x * s + y * c))
    return out


def bez(*p, n=24):
    """A Bezier curve of any degree through control points."""
    out = []
    for i in range(n + 1):
        t = i / n
        q = list(p)
        while len(q) > 1:
            q = [((1 - t) * a[0] + t * b[0], (1 - t) * a[1] + t * b[1]) for a, b in zip(q, q[1:])]
        out.append(q[0])
    return out


def thick(path, w0, w1=None):
    """The outline of a stroke along `path`, `w0` wide at the start and `w1` at the end."""
    w1 = w0 if w1 is None else w1
    left, right = [], []
    for i, (x, y) in enumerate(path):
        ax, ay = path[max(i - 1, 0)]
        bx, by = path[min(i + 1, len(path) - 1)]
        dx, dy = bx - ax, by - ay
        n = math.hypot(dx, dy) or 1.0
        w = 0.5 * (w0 + (w1 - w0) * i / max(len(path) - 1, 1))
        left.append((x - dy / n * w, y + dx / n * w))
        right.append((x + dy / n * w, y - dx / n * w))
    return left + right[::-1]


def line(a, b, n=20):
    return [(a[0] + (b[0] - a[0]) * i / n, a[1] + (b[1] - a[1]) * i / n) for i in range(n + 1)]


# --- the block ---------------------------------------------------------------------------------------------------------

class Cut:
    def __init__(self, name: str):
        self.rng = np.random.RandomState(zlib.crc32(name.encode()) & 0x7FFFFFFF)
        self.ink = np.zeros((WORK, WORK), np.float32)
        k = WORK / 1000.0
        self.y, self.x = np.mgrid[0:WORK, 0:WORK].astype(np.float32) / k
        self.wx = self._noise(34) * 7.0 + self._noise(9) * 2.6          # the unsteady hand
        self.wy = self._noise(34) * 7.0 + self._noise(9) * 2.6

    def _noise(self, cell: int) -> np.ndarray:
        n = WORK // cell + 2
        small = self.rng.uniform(-1.0, 1.0, (n, n)).astype(np.float32)
        return np.asarray(Image.fromarray(small, mode="F").resize((WORK, WORK), Image.BICUBIC), np.float32)

    def _mask(self, polys, holes=()) -> np.ndarray:
        img = Image.new("L", (WORK, WORK), 0)
        d = ImageDraw.Draw(img)
        k = WORK / 1000.0
        for p in polys:
            d.polygon([(x * k, y * k) for x, y in p], fill=255)
        for p in holes:
            d.polygon([(x * k, y * k) for x, y in p], fill=0)
        m = np.asarray(img, np.float32) / 255.0
        # the edge wanders as a knife's does
        yy, xx = np.mgrid[0:WORK, 0:WORK]
        sx = np.clip(np.rint(xx + self.wx * k * 0.8), 0, WORK - 1).astype(np.int32)
        sy = np.clip(np.rint(yy + self.wy * k * 0.8), 0, WORK - 1).astype(np.int32)
        return m[sy, sx]

    @staticmethod
    def _grow(m: np.ndarray, units: float) -> np.ndarray:
        r = units * WORK / 1000.0
        soft = Image.fromarray((m * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(r * 0.6))
        return (np.asarray(soft, np.float32) > 12).astype(np.float32)

    def block(self, polys, holes=(), lie=45.0, round_at=None, depth=70.0, shade=1.0, pitch=PITCH, gap=GAP, base=0.0, edge=True):
        """One form. `lie`: the grooves' direction in degrees. `round_at` (x, y): grooves ring this point instead, following
        the form. `depth`: how far in from the shadow side the grooves reach. `base`: tone all over, for dark matter."""
        m = self._mask(polys, holes)
        if gap > 0:
            self.ink *= 1.0 - self._grow(m, gap)
        k = WORK / 1000.0
        soft = np.asarray(Image.fromarray((m * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(depth * k * 0.45)), np.float32) / 255.0
        off = int(depth * k * 0.6)
        lit = np.roll(np.roll(soft, -off, 0), -off, 1)              # what lies down-right of a point: empty at the shadow side
        dark = np.clip((0.92 - lit) * 1.35, 0.0, 1.0) * shade
        dark = np.clip(dark + base, 0.0, 0.93)
        px, py = self.x + self.wx * 0.55, self.y + self.wy * 0.55
        if round_at is None:
            a = math.radians(lie)
            u = -px * math.sin(a) + py * math.cos(a)
        else:
            u = np.hypot(px - round_at[0], py - round_at[1])
        f = np.abs((u / pitch) % 1.0 - 0.5) * 2.0                   # 0 in the middle of a ridge of ink, 1 in the groove
        width = np.where(dark > 0.07, np.clip(dark * 0.95 + 0.08, 0.0, 0.86), 0.0)
        groove = np.clip((f - (1.0 - width)) * pitch * k * 0.5 + 0.5, 0.0, 1.0)
        part = m * (1.0 - groove)
        if edge:                                                    # the contour stays inked
            inner = 1.0 - self._grow(1.0 - m, 9.0)
            part = np.maximum(part, m * (1.0 - inner))
        self.ink = self.ink * (1.0 - m) + part

    def slit(self, path, width, taper=True):
        """A cut taken out of the ink."""
        m = self._mask([thick(path, width, width * 0.25 if taper else width)])
        self.ink *= 1.0 - m

    def stroke(self, path, width, end=None, gap=GAP):
        """A line of ink of its own (string, thread, straw)."""
        m = self._mask([thick(path, width, end)])
        if gap > 0:
            self.ink *= 1.0 - self._grow(m, gap)
        self.ink = np.maximum(self.ink, m)

    def image(self) -> Image.Image:
        a = Image.fromarray((np.clip(self.ink, 0, 1) * 255).astype(np.uint8)).resize((SIZE, SIZE), Image.LANCZOS)
        out = Image.new("RGBA", (SIZE, SIZE), BONE + (0,))
        out.putalpha(a)
        return out


# --- the things ----------------------------------------------------------------------------------------------------------

def wine(c):
    # a turned cup of wood with a foot
    bowl = [(240, 250)] + bez((240, 250), (250, 620), (420, 660))[1:] + [(580, 660)] + bez((580, 660), (750, 620), (760, 250))[1:]
    c.block([thick(line((500, 640), (500, 790)), 110, 130)], lie=90, depth=60)
    c.block([ellipse(500, 835, 210, 72)], round_at=(500, 760), depth=60)
    c.block([bowl], round_at=(500, -60), depth=150)
    c.block([ellipse(500, 250, 262, 92)], shade=0.0, gap=10)
    c.block([ellipse(500, 256, 214, 62)], lie=0, base=0.72, gap=0, edge=False)     # the wine standing in it
    c.slit(bez((350, 270), (430, 305), (560, 300)), 18)
    c.slit(bez((268, 420), (500, 500), (735, 420)), 14, False)


def _shaft(c, a, b, w):
    c.block([thick(line(a, b), w)], lie=math.degrees(math.atan2(b[1] - a[1], b[0] - a[0])), depth=w * 0.55, pitch=30, gap=12)


def _flight(c, at, to, wide):
    """Goose feathers either side of the shaft."""
    dx, dy = to[0] - at[0], to[1] - at[1]
    n = math.hypot(dx, dy)
    ux, uy = dx / n, dy / n
    for side in (-1, 1):
        px, py = -uy * side, ux * side
        def p(along, out):
            return (at[0] + ux * n * along + px * out, at[1] + uy * n * along + py * out)
        outline = [p(0.0, 8), p(0.14, wide), p(0.78, wide * 0.92), p(1.0, 8)]
        c.block([outline], lie=math.degrees(math.atan2(uy, ux)) + side * 38, depth=wide, base=0.32 if side > 0 else 0.16, pitch=34, gap=8)


def _head(c, tip, back, w):
    dx, dy = back[0] - tip[0], back[1] - tip[1]
    n = math.hypot(dx, dy)
    px, py = -dy / n * w, dx / n * w
    mid = (tip[0] + dx * 0.62, tip[1] + dy * 0.62)
    c.block([[tip, (mid[0] + px, mid[1] + py), back, (mid[0] - px, mid[1] - py)]], lie=math.degrees(math.atan2(dy, dx)) + 90, depth=w, pitch=30)
    c.slit([tip, back], 12)


def arrow(c):
    for dx, dy in ((-100, -100), (100, 100)):
        _shaft(c, (240 + dx, 760 + dy), (760 + dx, 240 + dy), 42)
        _head(c, (865 + dx, 135 + dy), (710 + dx, 290 + dy), 62)
        _flight(c, (350 + dx, 650 + dy), (170 + dx, 830 + dy), 76)


def bolt(c):
    # short and thick, a square iron head and two leaves of wood for flights, tied in a bundle
    for i in (-1, 0, 1):
        x, y = 500 + i * 250, 500 + abs(i) * 36
        _shaft(c, (x, y + 250), (x, y - 160), 92)
        for side in (-1, 1):
            leaf = [(x + side * 30, y + 120), (x + side * 112, y + 250), (x + side * 104, y + 390), (x + side * 26, y + 330)]
            c.block([leaf], lie=90 + side * 30, depth=60, base=0.3 if side > 0 else 0.14, pitch=34, gap=8)
        head = [(x, y - 385), (x + 100, y - 220), (x + 52, y - 140), (x - 52, y - 140), (x - 100, y - 220)]
        c.block([head], lie=18, depth=80, pitch=36)
        c.slit(line((x, y - 360), (x, y - 160)), 16)
    c.block([thick(bez((160, 600), (500, 540), (840, 600)), 56)], lie=72, depth=24, pitch=34, gap=20)


def throwing_knife(c):
    for i, (dx, dy) in enumerate(((-150, -60), (170, 120))):
        blade = [(500 + dx, 90 + dy)] + bez((500 + dx, 90 + dy), (610 + dx, 260 + dy), (540 + dx, 530 + dy))[1:] + [(455 + dx, 530 + dy)] \
            + bez((455 + dx, 530 + dy), (400 + dx, 280 + dy), (500 + dx, 90 + dy))[1:]
        c.block([blade], lie=68, depth=80)
        c.slit(line((502 + dx, 150 + dy), (497 + dx, 520 + dy)), 16)
        c.block([thick(line((498 + dx, 545 + dy), (492 + dx, 800 + dy)), 76, 88)], lie=18, depth=30, base=0.3, pitch=40)
        c.block([ellipse(491 + dx, 838 + dy, 50, 50)], holes=[ellipse(491 + dx, 838 + dy, 18, 18)], round_at=(491 + dx, 838 + dy), depth=30, pitch=26, gap=10)


def one_throwing_knife(c):
    # one, point up and across, as the other weapons lie
    blade = [(880, 110)] + bez((880, 110), (850, 330), (590, 560))[1:] + [(440, 410)] + bez((440, 410), (650, 160), (880, 110))[1:]
    c.block([blade], lie=22, depth=110)
    c.slit(line((815, 180), (525, 478)), 18)
    c.block([thick(line((500, 505), (280, 725)), 96, 118)], lie=12, depth=45, base=0.3, pitch=42)
    c.block([ellipse(228, 778, 88, 88)], holes=[ellipse(228, 778, 32, 32)], round_at=(228, 778), depth=45, pitch=30, gap=12)


def baron_letter(c):
    sheet = [(120, 290), (560, 235), (880, 270), (895, 735), (540, 765), (135, 750)]
    c.block([sheet], lie=8, depth=120, shade=0.85)
    c.block([[(120, 290), (560, 235), (880, 270), (510, 545)]], lie=-28, depth=90, gap=12)
    c.slit(line((140, 738), (420, 505)), 14)
    c.slit(line((878, 722), (604, 500)), 14)
    wax = [(500 + (104 + 14 * math.sin(3 * a) + 7 * math.sin(7 * a)) * math.cos(a), 545 + (104 + 14 * math.sin(3 * a) + 7 * math.sin(7 * a)) * math.sin(a))
           for a in np.linspace(0, 2 * math.pi, 48)]
    c.block([wax], round_at=(500, 545), depth=60, pitch=40, gap=26, shade=0.6)
    for end in ((447, 590), (500, 612), (555, 590)):                 # the bird's foot pressed in it
        c.slit([(502, 535), end], 27)
    c.slit([(502, 540), (500, 468)], 27)


def cloth(c):
    top = [(175, 330), (660, 215), (880, 400), (385, 545)]
    front = [(175, 330), (385, 545), (390, 800), (170, 575)]
    side = [(385, 545), (880, 400), (862, 640), (390, 800)]
    c.block([front], lie=47, depth=80, base=0.34)
    c.block([side], lie=-16, depth=100, base=0.14)
    c.block([top], lie=-13, depth=140, shade=0.6)
    for k in (0.34, 0.67):                                            # folded in four: the layers show at the edges
        c.slit(line((390, 545 + 255 * k), (868, 400 + 245 * k)), 17, False)
        c.slit(line((175, 330 + 245 * k), (388, 545 + 255 * k)), 14, False)
    c.slit(bez((420, 280), (520, 370), (640, 478)), 14)
    for i in range(9):                                                # the hem's running stitch
        t = i / 9.0
        c.slit(line((235 + 450 * t, 345 - 108 * t), (262 + 450 * t, 339 - 108 * t)), 13, False)
    turned = [(880, 400)] + bez((880, 400), (760, 380), (640, 330))[1:] + bez((640, 330), (650, 440), (700, 485), (708, 458))[1:]
    c.block([turned], lie=58, depth=70, base=0.1, gap=22)


def filings(c):
    # a little bag of them, tipped open, with a scatter before it
    bag = bez((300, 300), (130, 520), (150, 700), (250, 800)) + bez((250, 800), (430, 870), (620, 800)) \
        + bez((620, 800), (700, 650), (610, 440), (505, 300))
    c.block([bag], round_at=(560, 250), depth=170)
    neck = [(290, 190), (370, 230), (420, 165), (465, 225), (545, 180), (500, 305), (310, 305)]
    c.block([neck], lie=80, depth=50)
    c.stroke(bez((285, 308), (400, 345), (515, 305)), 40)
    c.stroke(bez((480, 315), (600, 330), (610, 430)), 22, 12)
    r = np.random.RandomState(7)
    for x, y in ((700, 815), (760, 760), (830, 830), (735, 890), (640, 895), (875, 750), (815, 905), (690, 720), (905, 860), (790, 690)):
        a = r.uniform(0, math.pi)
        c.stroke([(x - 36 * math.cos(a), y - 36 * math.sin(a)), (x + 36 * math.cos(a), y + 36 * math.sin(a))], 30, 6, gap=6)


def garlic(c):
    c.stroke(bez((500, 60), (420, 250), (560, 420), (470, 640), (520, 780)), 62, 46)
    for i in range(8):
        t = 90 + i * 62
        c.slit([(440, t), (560, t + 46)], 13)
    for x, y, r, turn in ((335, 340, 135, -28), (665, 455, 135, 30), (330, 610, 140, -14), (640, 725, 150, 20), (420, 840, 120, -4)):
        a = math.radians(turn)
        def p(px, py):
            return (x + px * math.cos(a) - py * math.sin(a), y + px * math.sin(a) + py * math.cos(a))
        bulb = bez(p(0, -r * 1.12), p(r * 0.3, -r * 0.6), p(r * 1.3, -r * 0.4), p(r * 0.9, r * 0.75), p(0, r * 0.82)) \
            + bez(p(0, r * 0.82), p(-r * 0.9, r * 0.75), p(-r * 1.3, -r * 0.4), p(-r * 0.3, -r * 0.6), p(0, -r * 1.12))
        c.block([bulb], round_at=p(-r * 1.4, -r * 0.2), depth=r * 0.75, pitch=40)
        for side in (-0.42, 0.34):                                    # the cloves
            c.slit(bez(p(0, -r * 0.95), p(side * r * 1.7, -r * 0.2), p(side * r * 0.7, r * 0.72)), 15)
        c.stroke([p(-20, r * 0.82), p(-42, r * 1.02)], 12, 4, gap=0)
        c.stroke([p(14, r * 0.82), p(30, r * 1.04)], 12, 4, gap=0)


def gloves(c):
    for dx, dy, turn, back in ((150, -60, 15, True), (-110, 70, -13, False)):
        a = math.radians(turn)
        def p(x, y):
            x, y = x - 500, y - 520
            return (500 + dx + x * math.cos(a) - y * math.sin(a), 520 + dy + x * math.sin(a) + y * math.cos(a))
        fingers = []
        for fx, top, w in ((385, 235, 74), (462, 165, 76), (541, 180, 76), (616, 250, 70)):
            fingers.append(thick([p(fx + (fx - 500) * 0.12, top), p(fx, 530)], w, w + 8))
            fingers.append(ellipse(*p(fx + (fx - 500) * 0.12, top), w * 0.5, w * 0.5))
        palm = [p(345, 470), p(655, 470), p(640, 690), p(365, 690)]
        thumb = thick(bez(p(390, 660), p(280, 570), p(225, 400)), 118, 80)
        cuff = [p(352, 690), p(652, 690), p(702, 860), p(305, 860)]
        c.block([palm, thumb, ellipse(*p(226, 400), 40, 40)] + fingers, lie=75 + turn, depth=75, base=0.22 if back else 0.0)
        c.block([cuff], lie=-35 + turn, depth=90, base=0.3 if back else 0.12)
        c.slit([p(352, 708), p(652, 708)], 18, False)
        for fx in (424, 502, 579):
            c.slit([p(fx + (fx - 500) * 0.08, 290), p(fx, 520)], 15)
        for sx in (430, 500, 570):
            c.slit(bez(p(sx, 530), p(sx + 4, 600), p(500 + (sx - 500) * 0.5, 660)), 12)


def hood(c):
    out = bez((500, 80), (250, 110), (205, 360), (235, 570)) + bez((235, 570), (245, 690), (110, 800), (85, 880)) \
        + bez((85, 880), (300, 800), (380, 940), (500, 900)) + bez((500, 900), (640, 950), (720, 810), (915, 870)) \
        + bez((915, 870), (870, 760), (745, 690), (765, 560)) + bez((765, 560), (820, 330), (720, 110), (500, 80))
    mouth = bez((500, 230), (330, 250), (310, 470), (370, 610)) + bez((370, 610), (430, 700), (570, 700), (630, 610)) \
        + bez((630, 610), (700, 450), (660, 250), (500, 230))
    c.block([out], holes=[mouth], round_at=(500, 440), depth=180)          # the face's place stays black
    c.stroke(bez((370, 610), (430, 700), (570, 700), (630, 610)), 14, gap=12)
    c.stroke(bez((630, 610), (700, 450), (660, 250), (500, 230)), 14, gap=12)
    c.stroke(bez((500, 230), (330, 250), (310, 470), (370, 610), n=30), 26, gap=10)
    for path in (bez((330, 660), (320, 760), (240, 830)), bez((500, 720), (520, 800), (500, 860)), bez((660, 660), (690, 750), (780, 820))):
        c.slit(path, 22)


def pennies(c):
    for x, y, r, cross in ((360, 330, 190, True), (660, 450, 170, False), (420, 640, 215, True), (720, 750, 150, False)):
        c.block([ellipse(x, y + 34, r, r * 0.84)], lie=90, base=0.55, depth=30, pitch=30)
        c.block([ellipse(x, y, r, r * 0.84)], round_at=(x - r, y - r), depth=r * 0.55, shade=0.75, pitch=42, gap=4)
        c.slit(ellipse(x, y, r * 0.74, r * 0.62), 14, False)
        if cross:                                                     # the short cross of the bishop's mint, plain
            c.slit(line((x - r * 0.62, y), (x + r * 0.62, y)), 32, False)
            c.slit(line((x, y - r * 0.52), (x, y + r * 0.52)), 32, False)
            for sx, sy in ((-1, -1), (1, -1), (-1, 1), (1, 1)):
                c.slit(ellipse(x + sx * r * 0.3, y + sy * r * 0.25, 13, 13), 16, False)
        else:
            c.slit(ellipse(x, y, r * 0.3, r * 0.26), 30, False)


def knife(c):
    blade = [(850, 110)] + bez((850, 110), (800, 330), (520, 640))[1:] + [(420, 545)] + bez((420, 545), (640, 250), (850, 110))[1:]
    c.block([blade], lie=18, depth=110)
    c.slit(line((780, 205), (500, 555)), 17)
    c.block([thick(line((385, 505), (555, 680)), 62)], lie=45, depth=40)
    c.block([thick(line((450, 610), (230, 830)), 112, 122)], lie=20, depth=55, base=0.3)
    for k in (0.3, 0.62):
        c.slit(ellipse(450 - 220 * k, 610 + 220 * k, 12, 12), 18, False)
    c.block([ellipse(200, 860, 80, 80)], round_at=(200, 860), depth=50, pitch=32)


def pitchfork(c):
    c.block([thick(line((150, 880), (540, 450)), 88, 76)], lie=-48, depth=34, pitch=30)
    base = bez((410, 320), (500, 500), (690, 560))
    c.block([thick(base, 74)], lie=45, depth=40)
    for a, b, d in (((425, 345), (600, 100), (460, 210)), ((540, 470), (795, 160), (610, 330)), ((680, 550), (900, 340), (780, 540))):
        c.block([thick(bez(a, d, b), 72, 18)], lie=-50, depth=26, pitch=30, gap=10)


def club(c):
    body = [(170, 790)] + bez((170, 790), (320, 650), (450, 470), (520, 260))[1:] + bez((520, 260), (620, 90), (860, 100), (880, 260)) \
        + bez((880, 260), (920, 420), (720, 520), (600, 510)) + bez((600, 510), (470, 640), (360, 760), (245, 865))[1:] + [(170, 790)]
    c.block([body], lie=-45, depth=130)
    for x, y in ((640, 220), (770, 300), (610, 370)):
        c.slit(ellipse(x, y, 40, 30, -35), 15, False)
        c.slit(ellipse(x, y, 9, 7, -35), 14, False)
    for k in (0.0, 0.07, 0.14):
        c.slit([(215 + 600 * k, 755 - 600 * k), (290 + 600 * k, 830 - 600 * k)], 18, False)


def handaxe(c):
    c.block([thick(bez((230, 900), (420, 640), (640, 280)), 82, 70)], lie=-55, depth=42, base=0.12)
    head = [(520, 190), (700, 150)] + bez((700, 150), (740, 260), (860, 340), (930, 300))[1:] + bez((930, 300), (930, 520), (760, 640), (590, 620)) \
        + bez((590, 620), (660, 470), (600, 340), (500, 320))[1:]
    c.block([head], round_at=(520, 240), depth=130)
    c.slit(bez((890, 330), (870, 500), (650, 590)), 22)
    c.stroke(line((498, 196), (475, 318)), 36)
    for k in (0.0, 0.08):
        c.slit([(255 + 400 * k, 800 - 600 * k), (330 + 400 * k, 850 - 600 * k)], 18, False)


def sword(c):
    blade = [(890, 90), (850, 260), (420, 690), (330, 600), (730, 130)]
    c.block([blade], lie=-30, depth=80)
    c.slit(line((830, 150), (400, 615)), 20)
    c.block([thick(bez((240, 520), (380, 640), (500, 780)), 52)], lie=45, depth=30)
    c.block([thick(line((345, 675), (215, 805)), 74)], lie=45, depth=40, base=0.35, pitch=38)
    c.block([ellipse(180, 840, 78, 78)], round_at=(180, 840), depth=50, pitch=32)
    c.slit(ellipse(180, 840, 26, 26), 14, False)


def bow(c):
    limb = bez((270, 90), (420, 150), (690, 230), (640, 500)) + bez((640, 500), (690, 770), (420, 850), (270, 910))[1:]
    c.block([thick(limb[:len(limb) // 2 + 1], 56, 120)], lie=60, depth=55, pitch=34)
    c.block([thick(limb[len(limb) // 2:], 120, 56)], lie=-60, depth=55, pitch=34)
    c.block([thick(line((638, 420), (640, 580)), 146)], lie=10, depth=40, base=0.3, pitch=36)
    c.stroke(line((278, 98), (278, 902)), 24, gap=8)


def crossbow(c):
    stock = [(440, 190), (555, 190), (545, 600), (600, 700), (640, 905), (500, 925), (455, 700)]
    c.block([stock], lie=88, depth=60)
    bowl = bez((90, 470), (200, 230), (400, 205), (500, 215)) + bez((500, 215), (600, 205), (800, 230), (910, 470))[1:]
    c.block([thick(bowl, 62)], round_at=(500, 640), depth=40, pitch=34)
    c.stroke([(98, 462), (500, 530), (902, 462)], 17, gap=8)
    c.block([ellipse(498, 530, 40, 40)], round_at=(498, 530), depth=30, pitch=26)
    c.stroke(ellipse(500, 165, 62, 62), 30)
    c.block([thick(bez((455, 640), (360, 700), (420, 790)), 30)], lie=45, depth=20, gap=8)


def buckler(c):
    c.block([ellipse(500, 500, 400, 400)], round_at=(500, 500), depth=190)
    c.slit(ellipse(500, 500, 330, 330), 20, False)
    for i in range(12):
        a = math.tau * i / 12 + 0.13
        c.slit(ellipse(500 + 365 * math.cos(a), 500 + 365 * math.sin(a), 8, 8), 22, False)
    c.block([ellipse(500, 500, 150, 150)], round_at=(400, 400), depth=110, gap=30, pitch=38)
    c.slit(bez((425, 470), (440, 420), (500, 400)), 26)


# --- herbs, brews and what the rite wants (studio/craft/plan.md 4) ----------------------------------------------------------

def _leaf(c, foot, tip, wide, base=0.1, sag=0.0, pitch=34, gap=9, rib=13):
    """A plain leaf from its foot to its tip, its rib cut out; `sag` bows it."""
    dx, dy = tip[0] - foot[0], tip[1] - foot[1]
    n = math.hypot(dx, dy)
    px, py = -dy / n, dx / n
    bow = lambda t, w: (foot[0] + dx * t + px * (w + sag * math.sin(math.pi * t)), foot[1] + dy * t + py * (w + sag * math.sin(math.pi * t)))      # noqa: E731
    half = [math.sin(math.pi * min(t * 1.02, 1.0) ** 0.8) ** 0.8 * wide for t in np.linspace(0, 1, 18)]
    ts = np.linspace(0, 1, 18)
    c.block([[bow(t, w) for t, w in zip(ts, half)] + [bow(t, -w) for t, w in zip(ts, half)][::-1]], lie=math.degrees(math.atan2(dy, dx)) + 52, depth=wide * 1.3, base=base, pitch=pitch, gap=gap)
    if rib:
        c.slit([bow(t, 0) for t in np.linspace(0.04, 0.9, 12)], rib)


def _stem(c, path, w0, w1, gap=10):
    c.block([thick(path, w0, w1)], lie=80, depth=min(w0, w1) * 0.5 + 6, pitch=26, gap=gap)


def _umbel(c, at, turn, big, rays, dot, gap=9):
    """An umbrella of rays on `at`, its middle ray `turn` degrees from upright."""
    for i in range(rays):
        f = i / (rays - 1) - 0.5
        a = math.radians(turn + 128 * f)
        long = big * (1.0 - 0.22 * abs(f) * 2)
        end = (at[0] + long * math.sin(a), at[1] - long * math.cos(a))
        mid = (at[0] + long * 0.5 * math.sin(a * 0.72), at[1] - long * 0.5 * math.cos(a * 0.72))
        c.stroke(bez(at, mid, end), 13, 9, gap=4)
        for k in range(5):
            b = a + math.radians(-52 + 26 * k)
            q = (end[0] + dot * 2.1 * math.sin(b), end[1] - dot * 2.1 * math.cos(b))
            c.stroke([end, q], 8, 6, gap=0)
            c.block([ellipse(*q, dot, dot * 0.86)], shade=0.0, gap=5, edge=False)


def beeswax(c):
    # a slab broken out of the comb: the cells on its face, the wax thick at its broken side
    top = [(120, 430), (215, 300), (380, 245), (470, 270), (640, 170), (830, 250), (905, 400), (800, 520), (640, 560), (560, 640), (330, 640), (170, 560)]
    side = [(120, 430), (170, 560), (330, 640), (560, 640), (640, 560), (800, 520), (905, 400), (900, 590), (812, 716), (668, 742), (560, 838), (345, 842), (182, 742), (128, 600)]
    c.block([side], lie=84, depth=110, base=0.24)
    c.block([top], lie=-10, depth=110, shade=0.5, gap=13)
    r = 80.0
    for row in range(-3, 4):
        for col in range(-4, 5):
            x, y = 505 + (col + 0.5 * (row % 2)) * r * 1.72 + row * 14, 420 + row * r * 0.98
            if (x - 510) ** 2 / 335 ** 2 + (y - 412 + 0.10 * (x - 510)) ** 2 / 172 ** 2 > 1.0:
                continue
            cell = [(x + r * 0.80 * math.cos(math.radians(60 * k + 30)), y + r * 0.56 * math.sin(math.radians(60 * k + 30))) for k in range(7)]
            c.block([cell], shade=0.0, gap=0, edge=False)
            c.slit(cell, 14, False)
            c.block([[(q[0] * 0.60 + x * 0.40, q[1] * 0.60 + y * 0.40 + 6) for q in cell]], base=0.93, gap=0, edge=False)
    for path in (bez((240, 610), (250, 700), (236, 770)), bez((455, 650), (470, 740), (452, 820)), bez((735, 545), (745, 620), (730, 700))):
        c.slit(path, 20)


def honey(c):
    # a crock with a rag tied over it pushed back, honey running from the lip
    body = bez((300, 330), (170, 420), (160, 720), (300, 870)) + bez((300, 870), (500, 915), (700, 870)) + bez((700, 870), (840, 720), (830, 420), (700, 330))
    c.block([body], round_at=(500, -120), depth=170)
    c.block([[(268, 232), (732, 232), (742, 318), (715, 352), (285, 352), (258, 318)]], lie=0, depth=70, base=0.1)
    c.block([ellipse(500, 235, 236, 62)], shade=0.0, gap=9)
    c.block([ellipse(500, 238, 192, 42)], lie=0, base=0.74, gap=0, edge=False)
    run = bez((560, 262), (590, 330), (560, 420), (575, 560)) + ellipse(577, 590, 40, 46, 0, 180, 0)[1:] + bez((615, 575), (625, 430), (665, 340), (690, 268))
    c.block([run], lie=84, depth=36, pitch=34, gap=20, shade=0.7)
    c.block([thick(line((430, 262), (240, 60)), 40, 34)], lie=45, depth=22, pitch=28)            # the wooden spoon standing in it
    c.slit(bez((205, 520), (500, 590), (505, 588)), 13, False)
    c.slit(bez((655, 578), (740, 560), (800, 520)), 13, False)


def yarrow(c):
    _stem(c, bez((455, 950), (480, 700), (500, 480), (505, 330)), 40, 30)
    for y, side, long in ((800, -1, 230), (720, 1, 250), (610, -1, 210), (520, 1, 170)):              # leaves like feathers
        x = 505 - (950 - y) * 0.0 - (y - 330) * 0.08
        tip = (x + side * long, y - long * 0.62)
        c.stroke(bez((x, y), (x + side * long * 0.45, y - 20), tip), 17, 7, gap=8)
        for k in range(1, 9):
            t = k / 9.0
            bx, by = x + side * long * (0.9 * t * (1 - t) + t * t), y - 40 * t * (1 - t) - long * 0.62 * t * t
            size = 58 * math.sin(math.pi * (0.18 + 0.72 * t))
            for up in (-1, 1):
                c.stroke([(bx, by), (bx + side * size * 0.45, by + up * size)], 14, 5, gap=0)
    tops = [(505, 330, 0, 0)]
    for x, y in ((250, 250), (370, 205), (505, 185), (640, 205), (760, 255)):
        c.stroke(bez((503, 420), (503, 330), (x, y + 30)), 19, 14, gap=6)
    r = np.random.RandomState(3)
    for x, y, w in ((250, 235, 100), (760, 240, 100), (375, 190, 108), (637, 190, 108), (505, 165, 118)):
        c.block([ellipse(x, y + 12, w, w * 0.42)], lie=0, base=0.35, depth=34, gap=10)
        for k in range(8):
            c.block([ellipse(x + w * r.uniform(-0.82, 0.82), y + r.uniform(-24, 14), 25, 18)], shade=0.0, gap=7, edge=False)


def hemlock(c):
    path = bez((470, 960), (520, 720), (470, 520), (500, 330))
    _stem(c, bez((500, 640), (610, 540), (690, 520)), 30, 20)
    _stem(c, bez((492, 760), (380, 660), (300, 640)), 30, 20)
    _stem(c, path, 60, 34)
    r = np.random.RandomState(11)
    for i in range(13):                                             # the blotches on its stalk
        q = path[1 + i]
        c.slit([(q[0] + r.uniform(-18, 14), q[1] - 12), (q[0] + r.uniform(-14, 18), q[1] + r.uniform(10, 26))], r.uniform(16, 26))
    _umbel(c, (500, 330), 0, 225, 9, 19)
    _umbel(c, (690, 520), 38, 165, 7, 16)
    _umbel(c, (300, 640), -36, 160, 7, 16)


def _mantle(c, at, r, turn, base, lobes=9):
    """A round pleated leaf, its rim in lobes, open towards its stalk (`turn` degrees: where the stalk comes in, from below)."""
    rim = []
    for i in range(121):
        t = i / 120.0
        a = math.radians(turn + 90 + 22 + 316 * t)
        q = r * (0.90 + 0.12 * abs(math.sin(math.pi * lobes * t)) ** 0.7)
        rim.append((at[0] + q * math.cos(a), at[1] + q * 0.82 * math.sin(a)))
    c.block([[at] + rim], round_at=at, depth=r * 0.55, base=base, pitch=44, gap=16)
    for k in range(lobes):                                            # the pleats
        a = math.radians(turn + 90 + 22 + 316 * (k + 0.5) / lobes)
        c.slit([(at[0] + r * 0.10 * math.cos(a), at[1] + r * 0.08 * math.sin(a)), (at[0] + r * 0.88 * math.cos(a), at[1] + r * 0.72 * math.sin(a))], 17)


def dew_herb(c):
    # wet leaves of one stock, dew standing on them
    for path in (bez((520, 950), (420, 860), (250, 700)), bez((545, 950), (430, 700), (300, 260)), bez((560, 950), (640, 800), (640, 480)), bez((575, 950), (720, 900), (800, 810))):
        _stem(c, path, 32, 22)
    _mantle(c, (285, 235), 172, -24, 0.20)
    _mantle(c, (800, 800), 140, 62, 0.20, 7)
    _mantle(c, (215, 660), 178, -48, 0.10)
    _mantle(c, (630, 430), 318, 6, 0.0, 11)
    for x, y, q in ((632, 420, 50), (450, 330, 40), (790, 540, 40), (720, 262, 34), (520, 590, 28), (262, 205, 32), (180, 640, 34), (820, 790, 28)):
        c.block([ellipse(x, y, q, q)], shade=0.0, gap=22)
        c.slit(ellipse(x, y, q * 0.55, q * 0.55, 0, 10, 110), 14)


def mandrake(c):
    # the little crooked man: a root that forks into legs, his leaves for hair
    for a, long, sag in ((-96, 330, -50), (92, 340, 50), (-62, 350, -40), (58, 345, 42), (-30, 300, -20), (26, 305, 20), (0, 270, 8)):
        t = math.radians(a)
        _leaf(c, (508 + 30 * math.sin(t), 262), (508 + long * math.sin(t), 262 - long * 0.62 * math.cos(t) + 0.10 * abs(a)), 74, base=0.10 + 0.10 * (abs(a) > 60), sag=sag, pitch=36, gap=12)
    body = [thick(bez((455, 480), (330, 440), (240, 590), (300, 690)), 86, 26), thick(bez((570, 470), (730, 430), (790, 560), (720, 700)), 84, 24),
            thick(bez((470, 640), (400, 790), (470, 860), (330, 965)), 150, 22), thick(bez((560, 640), (640, 740), (560, 840), (668, 960)), 150, 20),
            bez((455, 400), (380, 470), (420, 580), (398, 690)) + bez((398, 690), (510, 740), (632, 680)) + bez((632, 680), (590, 580), (650, 470), (570, 400))]
    c.block(body, round_at=(470, -260), depth=105, pitch=40)
    head = bez((505, 240), (392, 235), (372, 380), (440, 430)) + bez((440, 430), (508, 470), (582, 428)) + bez((582, 428), (642, 370), (622, 235), (505, 240))
    c.block([head], lie=84, depth=58, pitch=30, shade=0.8, gap=14)
    c.block([ellipse(462, 338, 30, 23, 12)], base=0.93, gap=0, edge=False)
    c.block([ellipse(556, 334, 30, 23, -12)], base=0.93, gap=0, edge=False)
    c.slit(bez((452, 402), (510, 372), (566, 406)), 22, False)
    c.slit(line((509, 338), (504, 372)), 13)
    for y, w, d in ((520, 52, 12), (580, 60, -8), (640, 66, 14)):
        c.slit(bez((506 - w, y), (505, y + d), (508 + w, y - 6)), 15)
    c.slit(bez((512, 690), (520, 760), (512, 800)), 20)
    for x0, y0, x1, y1 in ((300, 690, 262, 760), (302, 690, 318, 770), (720, 700, 690, 772), (720, 700, 756, 768), (332, 962, 272, 975), (666, 958, 735, 962), (250, 560, 190, 548), (450, 860, 392, 872)):
        c.stroke([(x0, y0), (x1, y1)], 17, 4, gap=0)


def rite_candle(c):
    # tallow, crooked, run down one side; it burns small
    body = [(405, 390)] + bez((405, 390), (380, 560), (420, 700), (395, 880))[1:] + [(610, 880)] + bez((610, 880), (630, 700), (585, 560), (605, 380))[1:]
    c.block([ellipse(500, 895, 250, 58)], lie=0, depth=40, base=0.2)
    c.block([body], lie=86, depth=110)
    c.block([ellipse(505, 386, 101, 34)], shade=0.0, gap=9)
    for x, y0, y1, w in ((420, 400, 660, 58), (478, 410, 540, 44), (596, 400, 760, 62), (640, 610, 850, 40)):
        c.block([thick(line((x, y0), (x + 6, y1)), w * 0.8, w), ellipse(x + 6, y1, w * 0.52, w * 0.62)], lie=90, depth=24, pitch=28, gap=11)
    c.stroke(bez((505, 385), (498, 340), (520, 305)), 20, 14, gap=6)
    flame = bez((515, 60), (470, 170), (430, 225), (470, 300)) + bez((470, 300), (520, 340), (565, 295)) + bez((565, 295), (590, 210), (540, 165), (515, 60))
    c.block([flame], shade=0.0, gap=10)
    c.slit(bez((520, 190), (496, 240), (512, 290)), 26)


def _pot(c, y0, y1, half, lip):
    body = bez((500 - half * 0.86, y0), (500 - half * 1.25, (y0 + y1) * 0.5), (500 - half * 1.05, y1 - 50), (500 - half * 0.72, y1)) + bez((500 - half * 0.72, y1), (500, y1 + 36), (500 + half * 0.72, y1)) \
        + bez((500 + half * 0.72, y1), (500 + half * 1.05, y1 - 50), (500 + half * 1.25, (y0 + y1) * 0.5), (500 + half * 0.86, y0))
    c.block([body], round_at=(500, y0 - 420), depth=140)
    c.block([ellipse(500, y0, half * 1.02, lip)], shade=0.0, gap=11)


def silver_wax(c):
    _pot(c, 480, 850, 300, 92)
    c.block([ellipse(500, 486, 252, 62)], lie=0, base=0.70, gap=0, edge=False)
    c.block([thick(line((560, 470), (800, 95)), 46, 74), ellipse(800, 95, 40, 30, -58)], lie=-58, depth=34, pitch=30, base=0.1)      # the stick that stirred it
    heap = bez((300, 500), (360, 400), (430, 330), (520, 350)) + bez((520, 350), (610, 370), (660, 440), (705, 500)) + bez((705, 500), (500, 560), (300, 500))
    c.block([heap], round_at=(420, 260), depth=90, pitch=40, gap=12)
    for x, y, r in ((420, 440, 16), (520, 420, 20), (600, 470, 15), (480, 495, 14)):               # the filings shine in it
        c.slit(line((x - r * 1.6, y), (x + r * 1.6, y)), 12)
        c.slit(line((x, y - r * 1.6), (x, y + r * 1.6)), 12)
    c.slit(bez((235, 650), (500, 730), (765, 650)), 14, False)


def _bottle(c, body, neck, cork, level):
    c.block([body], round_at=(500, 40), depth=120, shade=0.9)
    c.block([neck], lie=86, depth=36)
    c.block([cork], lie=70, depth=36, base=0.25, pitch=32)
    c.slit(level, 15, False)


def hemlock_vial(c):
    body = bez((440, 380), (330, 440), (320, 520), (322, 820)) + bez((322, 820), (330, 890), (670, 890), (678, 820)) + bez((678, 820), (680, 520), (670, 440), (560, 380))
    c.block([body], lie=90, depth=90, shade=0.7)
    inside = [(362, 600), (638, 600), (640, 810)] + bez((640, 810), (620, 852), (380, 852), (360, 810))[1:]
    c.block([inside], lie=0, base=0.62, gap=10, edge=False)
    c.block([[(445, 235), (555, 235), (562, 385), (438, 385)]], lie=90, depth=30)
    c.block([ellipse(500, 236, 84, 26)], shade=0.0, gap=9)
    c.block([[(452, 110), (548, 104), (540, 232), (460, 232)]], lie=76, depth=36, base=0.28, pitch=32)
    c.stroke(bez((420, 330), (500, 362), (585, 326)), 24)
    c.stroke(bez((585, 326), (660, 350), (690, 420)), 13, 7, gap=8)
    _umbel(c, (772, 560), 24, 150, 7, 15)                             # what is in it, tied to the neck
    c.stroke(bez((585, 332), (690, 400), (772, 560)), 17, 12, gap=8)
    c.slit(line((372, 470), (372, 570)), 20)


def poultice(c):
    # herbs in a folded rag, bound crosswise
    for foot, tip, w in (((330, 420), (150, 170), 62), ((430, 380), (370, 90), 66), ((560, 380), (640, 110), 66), ((660, 430), (850, 210), 60)):
        _leaf(c, foot, tip, w, base=0.12, gap=12)
    pad = [(185, 440), (500, 365), (820, 430), (860, 760), (520, 860), (150, 770)]
    c.block([pad], lie=8, depth=150)
    c.slit(bez((205, 470), (400, 560), (520, 850)), 13)
    c.slit(bez((800, 460), (700, 600), (690, 800)), 13)
    c.block([thick(bez((165, 610), (500, 660), (850, 590)), 92)], lie=80, depth=34, pitch=34, gap=18, shade=0.8)
    c.block([thick(bez((470, 375), (520, 600), (500, 858)), 88)], lie=4, depth=34, pitch=34, gap=18, shade=0.8)
    c.block([ellipse(508, 632, 62, 52)], round_at=(480, 600), depth=34, pitch=26, gap=14)
    for end in ((640, 735), (425, 760)):
        c.block([thick(bez((508, 640), ((508 + end[0]) / 2 + 20, 680), end), 40, 54)], lie=40, depth=20, pitch=28, gap=10)


def tincture(c):
    # round, with a long neck; the light stands in it
    neck = [(446, 190), (554, 190), (552, 430), (448, 430)]
    c.block([ellipse(500, 640, 270, 255)], round_at=(330, 460), depth=150, shade=0.8)
    c.block([ellipse(500, 668, 214, 176, 0, 0, 180) + [(286, 668)]], lie=0, base=0.58, gap=8, edge=False)
    c.block([ellipse(500, 668, 214, 34)], shade=0.0, gap=5, edge=False)
    c.block([neck], lie=90, depth=36, gap=12)
    c.block([ellipse(500, 192, 82, 25)], shade=0.0, gap=9)
    c.block([[(456, 78), (546, 70), (538, 188), (462, 188)]], lie=74, depth=36, base=0.28, pitch=32)
    for y in (262, 292, 322):
        c.stroke(bez((430, y), (500, y + 22), (570, y)), 19, gap=6)
    c.stroke(bez((566, 292), (640, 320), (655, 400)), 13, 7, gap=8)
    c.slit(ellipse(500, 640, 205, 190, 0, 190, 245), 26)


THINGS = {
    "alc_wine": wine, "itm_arrow": arrow, "itm_baron_letter": baron_letter, "itm_bolt": bolt, "itm_cloth": cloth,
    "itm_filings": filings, "itm_garlic": garlic, "itm_gloves": gloves, "itm_hood": hood, "itm_throwing_knife": throwing_knife,
    "pennies": pennies, "wpn_knife": knife, "wpn_pitchfork": pitchfork, "wpn_club": club, "wpn_handaxe": handaxe,
    "wpn_sword": sword, "wpn_bow": bow, "wpn_crossbow": crossbow, "wpn_throwing_knife": one_throwing_knife, "shd_buckler": buckler,
    "ing_beeswax": beeswax, "ing_honey": honey, "ing_yarrow": yarrow, "ing_hemlock": hemlock, "ing_dew_herb": dew_herb,
    "ing_mandrake": mandrake, "ing_candle": rite_candle, "alc_silver_wax": silver_wax, "alc_hemlock": hemlock_vial,
    "alc_poultice": poultice, "alc_tincture": tincture,
}


def sheet(images: dict, path: Path) -> None:
    cols, cell, w, h = 5, 128, 230, 232
    rows = (len(images) + cols - 1) // cols
    out = Image.new("RGB", (cols * w, rows * h), (14, 13, 11))
    d = ImageDraw.Draw(out)
    font = ImageFont.load_default(15)
    for i, (name, im) in enumerate(images.items()):
        x, y = (i % cols) * w, (i // cols) * h
        for size, ox, oy in ((cell, 12, 12), (64, 150, 76)):
            small = im.resize((size, size), Image.LANCZOS)
            out.paste(small, (x + ox, y + oy), small)
        d.text((x + 12, y + 160), name, fill=(150, 140, 120), font=font)
    out.save(path)


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", default=str(REPO / "assets" / "ui" / "icons"))
    ap.add_argument("--sheet")
    args = ap.parse_args()
    out = Path(args.out)
    out.mkdir(parents=True, exist_ok=True)
    images = {}
    for name, draw in THINGS.items():
        c = Cut(name)
        draw(c)
        images[name] = c.image()
        images[name].save(out / (name + ".png"), optimize=True)
    if args.sheet:
        sheet(images, Path(args.sheet))
    print("[ICONS] done files=%d" % len(images))


if __name__ == "__main__":
    main()
