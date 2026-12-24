extends TestCase
## MOOD-6: the square and its lanes are mud. Paving shows round the well and the cross; elsewhere only a single stone
## presses through. The ground's own rule (mud_plaza in the include, said again here) on the real splat map, a point a
## square metre, ring by ring from the well.

const INCLUDE: String = "res://shaders/inc/puddle.gdshaderinc"

var _lattice: Image


func test_the_stones_show_round_the_well_and_hardly_elsewhere() -> void:
	var splat: Image = (load(GrassField.SPLAT_PATH) as Texture2D).get_image()
	if splat.is_compressed():
		splat.decompress()
	_lattice = (load("res://shaders/inc/noise_lattice.png") as Texture2D).get_image()
	if _lattice.is_compressed():
		_lattice.decompress()
	var warp: float = _number("splat_warp")
	var cover: float = _number("mud_cover")
	var patch: float = _number("cobble_patch")
	var patch_scale: float = _number("cobble_patch_scale")
	var single: float = _number("cobble_single")
	var single_show: float = _number("cobble_single_show")
	var rx: RegEx = RegEx.create_from_string("uniform vec2 cobble_cross = vec2\\(([^,]+),([^)]+)\\)")
	var found: RegExMatch = rx.search(FileAccess.get_file_as_string(INCLUDE))
	var cross: Vector2 = Vector2(found.get_string(1).to_float(), found.get_string(2).to_float())
	var ends: PackedFloat64Array = PackedFloat64Array([4.5, 10.5, 13.0, 20.0, 80.0])
	var paving: PackedFloat64Array = PackedFloat64Array([0.0, 0.0, 0.0, 0.0, 0.0])
	var stones: PackedFloat64Array = PackedFloat64Array([0.0, 0.0, 0.0, 0.0, 0.0])
	for z: int in range(-80, 80):
		for x: int in range(-80, 80):
			var xz: Vector2 = Vector2(float(x) + 0.5, float(z) + 0.5)
			var away: float = xz.length()
			if away >= 80.0:
				continue
			var bent: Vector2 = Vector2(_fbm(xz * 0.15), _fbm(xz * 0.15 + Vector2.ONE * 31.0)) - Vector2.ONE * 0.5
			var texel: Vector2 = xz + bent * 2.0 * warp + Vector2.ONE * TerrainConsts.WORLD_HALF - Vector2.ONE * 0.5
			var cobble: float = _cobble(splat, texel)
			if cobble <= 0.0:
				continue
			var near: float = maxf(1.0 - smoothstep(3.0, 4.5, away), 1.0 - smoothstep(1.8, 3.0, xz.distance_to(cross)))
			var shows: float = single_show * smoothstep(single - 0.03, single + 0.03, _noise(xz * 3.7 + Vector2.ONE * 29.0))
			if near > 0.0:
				shows = maxf(shows, smoothstep(patch - 0.17, patch - 0.01, near * (0.45 + 0.7 * _fbm(xz * patch_scale + Vector2.ONE * 13.0))))
			var ring: int = 0
			while away >= ends[ring]:
				ring += 1
			paving[ring] += cobble
			stones[ring] += cobble * (1.0 - cover * (1.0 - shows))
	var all_paving: float = 0.0
	var all_stones: float = 0.0
	var table: String = ""
	for ring: int in ends.size():
		assert_true(paving[ring] > 20.0, "paving lies within %.1f m" % ends[ring])
		all_paving += paving[ring]
		all_stones += stones[ring]
		table += "  to %.1f m: %.0f %% of %.0f m2" % [ends[ring], 100.0 * stones[ring] / paving[ring], paving[ring]]
	print("stone share%s  all: %.0f %%" % [table, 100.0 * all_stones / all_paving])
	assert_true(stones[0] / paving[0] > 0.7, "the well stands on stones")
	for ring: int in range(2, ends.size()):
		var share: float = stones[ring] / paving[ring]
		assert_true(share > 0.02 and share < 0.18, "single stones only within %.1f m: %.2f" % [ends[ring], share])
	var share_all: float = all_stones / all_paving
	assert_true(share_all > 0.12 and share_all < 0.27, "about a fifth of the paving shows: %.2f" % share_all)


func _cobble(splat: Image, at: Vector2) -> float:
	var i: Vector2 = at.floor()
	var f: Vector2 = at - i
	var x: int = int(i.x)
	var y: int = int(i.y)
	var w: Color = splat.get_pixel(x, y).lerp(splat.get_pixel(x + 1, y), f.x).lerp(splat.get_pixel(x, y + 1).lerp(splat.get_pixel(x + 1, y + 1), f.x), f.y)
	return w.a / maxf(w.r + w.g + w.b + w.a, 0.0001)


func _noise(p: Vector2) -> float:
	var i: Vector2 = p.floor()
	var f: Vector2 = p - i
	f = f * f * (Vector2.ONE * 3.0 - 2.0 * f)
	var x0: int = posmod(int(i.x), 256)
	var x1: int = posmod(int(i.x) + 1, 256)
	var y0: int = posmod(int(i.y), 256)
	var y1: int = posmod(int(i.y) + 1, 256)
	return lerpf(lerpf(_lattice.get_pixel(x0, y0).r, _lattice.get_pixel(x1, y0).r, f.x),
			lerpf(_lattice.get_pixel(x0, y1).r, _lattice.get_pixel(x1, y1).r, f.x), f.y)


func _fbm(p: Vector2) -> float:
	return _noise(p) * 0.62 + _noise(p * 2.13 + Vector2(7.7, 3.1)) * 0.38


## A float uniform's default, from the include or the ground shader.
func _number(named: String) -> float:
	var rx: RegEx = RegEx.create_from_string("uniform float %s\\b[^=;]*= *(-?[0-9.]+)" % named)
	var found: RegExMatch = rx.search(FileAccess.get_file_as_string(INCLUDE))
	if found == null:
		found = rx.search(FileAccess.get_file_as_string("res://shaders/master_world.gdshader"))
	assert_true(found != null, named)
	return found.get_string(1).to_float() if found != null else 0.0
