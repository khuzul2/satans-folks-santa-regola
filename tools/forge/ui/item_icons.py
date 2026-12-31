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


THINGS = {
    "alc_wine": wine, "itm_arrow": arrow, "itm_baron_letter": baron_letter, "itm_bolt": bolt, "itm_cloth": cloth,
    "itm_filings": filings, "itm_garlic": garlic, "itm_gloves": gloves, "itm_hood": hood, "itm_throwing_knife": throwing_knife,
    "pennies": pennies, "wpn_knife": knife, "wpn_pitchfork": pitchfork, "wpn_club": club, "wpn_handaxe": handaxe,
    "wpn_sword": sword, "wpn_bow": bow, "wpn_crossbow": crossbow, "wpn_throwing_knife": one_throwing_knife, "shd_buckler": buckler,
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
