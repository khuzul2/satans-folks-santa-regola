class_name WoodcutRules
extends RefCounted
## The woodcut's strokes in shade (VIS-8) as shaders/inc/woodcut_shade.gdshaderinc computes them, for tests and tools:
## the same formulas, the same constants. Change both together.

const REF_LINES: float = 1080.0    # SHADE_REF_LINES
const BASE_M: float = 0.012        # SHADE_BASE_M
const GAP_PX: float = 12.0         # SHADE_GAP_PX
const WIDTH_PX: float = 3.0        # SHADE_WIDTH_PX
const DASH: float = 14.0           # SHADE_DASH
const DUTY: float = 0.7            # SHADE_DUTY
const MAX_RANK: int = 8            # SHADE_MAX_RANK


## Metres of surface one pixel of a REF_LINES picture spans `dist` metres away. proj_y: PROJECTION_MATRIX[1][1].
static func pixel_m(dist: float, proj_y: float) -> float:
	return 2.0 * dist / (maxf(absf(proj_y), 0.0001) * REF_LINES)


## woodcut_shade_strokes(): how much of the pixel at q (metres on its plane) a stroke covers.
static func strokes(q: Vector2, aa: float, px: float) -> float:
	var u: float = q.dot(Vector2(0.5, 0.866))
	var v: float = q.dot(Vector2(0.866, -0.5))
	var level: float = log(maxf(GAP_PX * px / BASE_M, 1.0)) / log(2.0)
	var whole: int = mini(floori(level), MAX_RANK)
	var gap: float = BASE_M * pow(2.0, float(whole))
	var index: float = floorf(u / gap + 0.5)
	var line: int = int(index) * (1 << whole)
	var rank: int = MAX_RANK
	if line != 0:
		rank = 0
		while rank < MAX_RANK and (line & (1 << rank)) == 0:
			rank += 1
	var weight: float = 1.0 if rank > whole else 1.0 - smoothstep(0.3, 1.0, level - float(whole))
	var cover: float = clampf((0.5 * WIDTH_PX * px - absf(u - index * gap)) / maxf(aa, 0.000001) + 0.5, 0.0, 1.0)
	var t: float = fposmod(v / (DASH * BASE_M * pow(2.0, float(rank))) + fposmod(float(line) * 0.6180339887, 1.0), 1.0)
	var dash: float = smoothstep(0.0, 0.08, t) * (1.0 - smoothstep(DUTY - 0.08, DUTY, t))
	return cover * dash * weight * (1.0 - smoothstep(0.25, 0.5, aa / gap))
