class_name MoodGrade
extends RefCounted
## Black and white except blood and fire (MOOD-1). The whole grade is one 3D colour table for
## Environment.adjustment_color_correction, so it runs after the tonemap, costs one texture read and never touches the
## interface. The engine samples the table at the display (sRGB) colour itself, without a half-texel correction, so entry i
## holds the grade of (i + 0.5) / size (the end entries lean to 0 and 1: within 2 of 255 at both ends).
## Day and night differ (tint and grey gain): the two ends and the night_steps - 1 tables between them are baked
## (content/light/mood_tables.res), all textures are made at loading, and the controller swaps between them.
## A table knows only the colour: it cannot tell blood from red paint, or a flame from amber cloth.

static var _cache: Dictionary = {}       # tuning instance id -> {step: ImageTexture3D}
static var _tables: Dictionary = {}      # tuning instance id -> [PackedInt32Array day, PackedInt32Array night], RGBA8
static var _held: Array[MoodTuning] = []  # kept alive, so a tuning is built once however often its scene is reloaded


## 0 by day, 1 in the night, smooth over dusk and dawn.
static func night_weight(hour: float, t: MoodTuning) -> float:
	var h: float = fposmod(hour, 24.0)
	var dusk: float = smoothstep(t.night_in_hour, t.night_full_hour, h)
	var dawn: float = 1.0 - smoothstep(t.day_in_hour, t.day_full_hour, h)
	return maxf(dusk, dawn)


## 1 inside the hue band (degrees, may wrap through 0), fading out over `soft` degrees outside it.
static func hue_mask(hue_deg: float, from: float, to: float, soft: float) -> float:
	var width: float = fposmod(to - from, 360.0)
	var past: float = fposmod(hue_deg - from, 360.0)
	if past <= width:
		return 1.0
	var outside: float = minf(past - width, 360.0 - past)
	return clampf(1.0 - outside / maxf(soft, 0.001), 0.0, 1.0)


## 0-1: blood red.
static func red_mask(c: Color, t: MoodTuning) -> float:
	return hue_mask(c.h * 360.0, t.red_hue_from, t.red_hue_to, t.hue_soft_deg) \
			* smoothstep(t.red_saturation.x, t.red_saturation.y, c.s) * smoothstep(t.red_value.x, t.red_value.y, c.v)


## 0-1: fire amber.
static func fire_mask(c: Color, t: MoodTuning) -> float:
	var lit: float = smoothstep(t.fire_saturation.x, t.fire_saturation.y, c.s) * smoothstep(t.fire_value.x, t.fire_value.y, c.v)
	# a flame-lit window is brighter and paler than a flame: brightness lowers the saturation it needs
	var glow: float = smoothstep(t.fire_bright_saturation.x, t.fire_bright_saturation.y, c.s) * smoothstep(t.fire_bright_value.x, t.fire_bright_value.y, c.v)
	return hue_mask(c.h * 360.0, t.fire_hue_from, t.fire_hue_to, t.hue_soft_deg) * maxf(lit, glow)


## 0-1: how much of its own colour a display colour keeps.
static func keep_mask(c: Color, t: MoodTuning) -> float:
	return maxf(red_mask(c, t), fire_mask(c, t))


## The colour that the mask keeps: blood red made richer (the brightest channel stays, the others fall away from it).
static func _rich(c: Color, red: float, t: MoodTuning) -> Color:
	var top: float = maxf(c.r, maxf(c.g, c.b))
	var k: float = 1.0 + (t.red_deepen - 1.0) * red
	return Color(clampf(top - (top - c.r) * k, 0.0, 1.0), clampf(top - (top - c.g) * k, 0.0, 1.0), clampf(top - (top - c.b) * k, 0.0, 1.0))


## The grade of one display (sRGB) colour; `night` 0-1 between the day and the night tint.
static func grade(c: Color, night: float, t: MoodTuning) -> Color:
	var red: float = red_mask(c, t)
	# dim warm colours lose all of theirs: a fifth of a saturated beam or brick still read as a red tint; the greens and
	# blues of the night keep their share
	var dim: float = hue_mask(c.h * 360.0, 340.0, 50.0, 20.0) * (1.0 - smoothstep(t.dark_value.x, t.dark_value.y, c.v))
	var full: float = lerpf(t.strength, 1.0, dim)
	return _toned(_rich(c, red, t), _grey(c, t), full * (1.0 - maxf(red, fire_mask(c, t))), night, t)


## The grey of a colour, back in display terms.
static func _grey(c: Color, t: MoodTuning) -> float:
	var lin: Color = c.srgb_to_linear()
	var y: float = clampf(lin.r * t.grey_weights.x + lin.g * t.grey_weights.y + lin.b * t.grey_weights.z, 0.0, 1.0)
	return Color(y, y, y).linear_to_srgb().r


static func _toned(c: Color, grey: float, amount: float, night: float, t: MoodTuning) -> Color:
	# pale things (a linen coif, the white of an eye) must not light up in the blue night
	var pale: float = smoothstep(t.night_pale.x, t.night_pale.y, grey) * night
	var g: float = grey * lerpf(lerpf(t.grey_gain_day, t.grey_gain_night, night), t.night_pale_gain, pale)
	var tint: Color = t.tint_day.lerp(t.tint_night, night).lerp(t.tint_day, pale * t.night_pale_untint)
	return c.lerp(Color(minf(g * tint.r, 1.0), minf(g * tint.g, 1.0), minf(g * tint.b, 1.0)), amount)


## The input value texel `i` of a `size` table stands for.
static func texel_input(i: int, size: int) -> float:
	var at: float = float(i) + 0.5
	if i <= 0:
		at = 0.25
	elif i >= size - 1:
		at = float(size) - 0.25
	return at / float(size)


## The day and the night table: RGBA8 texels, red along x, green along y, blue along z. Every texel is grade() of its
## input, so what the tests ask of grade() is what reaches the screen. Far too slow for the game (seconds): the game reads
## the baked tables (MoodTables, tools/capture/bake_mood_tables.tscn).
static func build_tables(t: MoodTuning) -> Array[PackedInt32Array]:
	var n: int = t.table_size
	var day: PackedInt32Array = PackedInt32Array()
	var night: PackedInt32Array = PackedInt32Array()
	day.resize(n * n * n)
	night.resize(n * n * n)
	var at: int = 0
	for b: int in range(n):
		var vb: float = texel_input(b, n)
		for g: int in range(n):
			var vg: float = texel_input(g, n)
			for r: int in range(n):
				var c: Color = Color(texel_input(r, n), vg, vb)
				day[at] = grade(c, 0.0, t).to_abgr32()
				night[at] = grade(c, 1.0, t).to_abgr32()
				at += 1
	return [day, night]


## `w` of 256 from a to b, channel by channel.
static func blend_table(a: PackedInt32Array, b: PackedInt32Array, w: int) -> PackedInt32Array:
	var out: PackedInt32Array = a.duplicate()
	var keep: int = 256 - w
	for i: int in range(out.size()):
		var x: int = a[i]
		var y: int = b[i]
		var rb: int = (((x & 0x00FF00FF) * keep + (y & 0x00FF00FF) * w) >> 8) & 0x00FF00FF
		var g: int = (((x & 0x0000FF00) * keep + (y & 0x0000FF00) * w) >> 8) & 0x0000FF00
		out[i] = rb | g | -16777216
	return out


## Trilinear read of a table as the GPU does it (for tests and tools).
static func sample(table: PackedInt32Array, size: int, c: Color) -> Color:
	var p: Vector3 = Vector3(c.r, c.g, c.b) * float(size) - Vector3(0.5, 0.5, 0.5)
	p = p.clamp(Vector3.ZERO, Vector3.ONE * float(size - 1))
	var lo: Vector3i = Vector3i(floori(p.x), floori(p.y), floori(p.z))
	var hi: Vector3i = Vector3i(mini(lo.x + 1, size - 1), mini(lo.y + 1, size - 1), mini(lo.z + 1, size - 1))
	var f: Vector3 = p - Vector3(lo)
	var sum: Vector3 = Vector3.ZERO
	for corner: int in range(8):
		var x: int = hi.x if corner & 1 else lo.x
		var y: int = hi.y if corner & 2 else lo.y
		var z: int = hi.z if corner & 4 else lo.z
		var w: float = (f.x if corner & 1 else 1.0 - f.x) * (f.y if corner & 2 else 1.0 - f.y) * (f.z if corner & 4 else 1.0 - f.z)
		var v: int = table[(z * size + y) * size + x]
		sum += Vector3(v & 255, (v >> 8) & 255, (v >> 16) & 255) * w
	return Color(sum.x / 255.0, sum.y / 255.0, sum.z / 255.0)


static func texture_from_table(table: PackedInt32Array, size: int) -> ImageTexture3D:
	var bytes: PackedByteArray = table.to_byte_array()
	var slices: Array[Image] = []
	var slice_bytes: int = size * size * 4
	for z: int in range(size):
		slices.append(Image.create_from_data(size, size, false, Image.FORMAT_RGBA8, bytes.slice(z * slice_bytes, (z + 1) * slice_bytes)))
	var tex: ImageTexture3D = ImageTexture3D.new()
	tex.create(Image.FORMAT_RGBA8, size, size, size, false, slices)
	return tex


## The day and night tables of `t`: the ends of the baked set, or built here when the bake does not fit `t`.
static func day_night(t: MoodTuning) -> Array[PackedInt32Array]:
	var id: int = t.get_instance_id()
	if not _tables.has(id):
		var baked: MoodTables = MoodTables.matching(t)
		var ends: Array[PackedInt32Array] = []
		if baked != null:
			ends = [baked.table(0), baked.table(baked.count - 1)]
		else:
			push_warning("MoodGrade: %s does not fit the tuning, building the tables now (run bake_mood_tables)" % MoodTables.PATH)
			ends = build_tables(t)
		_tables[id] = ends
		_held.append(t)
	var found: Array[PackedInt32Array] = _tables[id]
	return found


## Every step's texture, made in one go (at loading, when the environment first asks): switching in play costs nothing,
## also when the clock jumps.
static func _textures(t: MoodTuning) -> Dictionary:
	var id: int = t.get_instance_id()
	var made: Dictionary = _cache.get_or_add(id, {})
	if made.is_empty():
		var steps: int = maxi(t.night_steps, 1)
		var baked: MoodTables = MoodTables.matching(t)
		var ends: Array[PackedInt32Array] = day_night(t)
		for k: int in range(steps + 1):
			var table: PackedInt32Array
			if baked != null:
				table = baked.table(k)
			else:
				table = blend_table(ends[0], ends[1], k * 256 / steps)
			made[k] = texture_from_table(table, t.table_size)
	return made


## The textures made for `t` so far, by step (tests).
static func made_textures(t: MoodTuning) -> Dictionary:
	return _cache.get(t.get_instance_id(), {})


## The table of step `k`, from day (0) to night (night_steps).
static func texture_step(k: int, t: MoodTuning) -> ImageTexture3D:
	var tex: ImageTexture3D = _textures(t)[clampi(k, 0, maxi(t.night_steps, 1))]
	return tex


## The table for `hour`.
static func texture_for(hour: float, t: MoodTuning) -> ImageTexture3D:
	return texture_step(roundi(night_weight(hour, t) * float(maxi(t.night_steps, 1))), t)
