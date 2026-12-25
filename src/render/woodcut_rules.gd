class_name WoodcutRules
extends RefCounted
## The stroke size of the woodcut hatching (VIS-8) as shaders/inc/woodcut.gdshaderinc computes it, for tests and tools:
## the same formulas, the same constants. Change both together.

const REF_LINES: float = 900.0     # WOODCUT_REF_LINES
const BLEND_FROM: float = 0.6      # WOODCUT_BLEND_FROM


## woodcut_level(): how many times the hatch tile is doubled `dist` metres away (0 = the material's own size).
## proj_y: the camera's PROJECTION_MATRIX[1][1].
static func level(dist: float, proj_y: float, hatch_scale: float, min_px: float) -> float:
	var need: float = min_px * 2.0 * dist / (maxf(absf(proj_y), 0.0001) * REF_LINES * hatch_scale)
	return log(maxf(need, 1.0)) / log(2.0)


## The share of the next, twice as large tile in the blend at this level (the k of woodcut_sample()).
static func blend(at_level: float) -> float:
	return smoothstep(BLEND_FROM, 1.0, at_level - floorf(at_level))


## The size of one tile on screen, in pixels of a REF_LINES picture: the two sizes of the blend, weighted in octaves.
static func tile_px(dist: float, proj_y: float, hatch_scale: float, min_px: float) -> float:
	var at_level: float = level(dist, proj_y, hatch_scale, min_px)
	var metres: float = hatch_scale * pow(2.0, floorf(at_level) + blend(at_level))
	return metres * absf(proj_y) * REF_LINES / (2.0 * maxf(dist, 0.0001))
