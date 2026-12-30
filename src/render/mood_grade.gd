class_name MoodGrade
extends RefCounted
## Black and white except blood and fire (MOOD-1). The whole grade is one 3D colour table for
## Environment.adjustment_color_correction, so it runs after the tonemap, costs one texture read and never touches the
## interface. The engine samples the table at the display (sRGB) colour itself, without a half-texel correction, so entry i
## holds the grade of (i + 0.5) / size (the end entries lean to 0 and 1: within 2 of 255 at both ends).
## Day and night differ (tint and grey gain): the two ends and the night_steps - 1 tables between them are baked
## (content/light/mood_tables.res), all textures are made at loading, and the controller swaps between them.
## Fully indoors the table is finer (InsideColourTuning.table_size, MOOD-18); the door's blends are not.
## A table knows only the colour: it cannot tell blood from red paint, or a flame from amber cloth.

static var _cache: Dictionary = {}       # tuning instance id -> {step: ImageTexture3D}
static var _tables: Dictionary = {}      # tuning instance id -> [PackedInt32Array day, PackedInt32Array night], RGBA8
static var _held: Array[MoodTuning] = []  # kept alive, so a tuning is built once however often its scene is reloaded
const INSIDE_STEPS: int = 8              # MOOD-16: blend steps from outside (0) to indoors
## Indoor blends are kept this many day-night steps either side of the hour's: one more than is readied, so that a clock
## going back and forth over a step's edge builds nothing again.
const INSIDE_KEEP: int = 2
static var _indoor: Dictionary = {}      # tuning instance id -> {step * 100 + blend: ImageTexture3D}
static var _jobs: Dictionary = {}        # tuning instance id -> {the same keys: [task id, result holder] of a blend under way}
static var _kept: Array[MoodTables] = []  # the baked set, held so that it is read and unpacked once
static var _fine: Dictionary = {}       # tuning instance id -> [day, night] of the fine indoor tables, only without a bake
static var _indoor_rules: InsideColourTuning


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


## The grade outdoors (MOOD-21), at grade()'s brightness: the films are not grey but nearly red-blind. Day: slate shadows,
## olive mid tones, a pale cream sky; night: indigo shadows and teal mist. Thatch, wood, stone and soil keep a touch of brown,
## leaves one of green. Blood and fire are as in grade(). Rooms are graded by grade_inside(), which builds on grade().
static func grade_outside(c: Color, night: float, t: MoodTuning) -> Color:
	var plain: Color = grade(c, night, t)
	var level: float = _lum(plain)
	var own: float = smoothstep(t.film_fade.x, t.film_fade.y, c.v)
	var hue: float = c.h * 360.0
	var tone: Color = _film_tone(level, night, t)
	var warm: float = lerpf(1.0, t.warm_pale.z, smoothstep(t.warm_pale.x, t.warm_pale.y, level)) * lerpf(1.0, t.night_hold.x, night)
	var is_warm: float = hue_mask(hue, 8.0, 68.0, 14.0) * own
	tone = tone.lerp(Color.WHITE, t.warm_untone * is_warm * smoothstep(0.10, 0.30, c.s) * (1.0 - night))
	tone *= _hue_kept(hue, t.warm_hold, is_warm * warm, c.s)
	tone *= _hue_kept(hue, t.green_hold, hue_mask(hue, 80.0, 165.0, 12.0) * own * lerpf(1.0, t.night_hold.y, night), c.s)
	tone *= _hue_kept(hue, t.blue_hold, hue_mask(hue, 190.0, 250.0, 20.0) * own, c.s)
	return plain.lerp(_at_level(tone, level), t.film_share * (1.0 - minf(keep_mask(c, t) * 2.0, 1.0)))      # half kept blood is all grade()'s


## The film tone of a grey of brightness `level`.
static func _film_tone(level: float, night: float, t: MoodTuning) -> Color:
	var at: Vector4 = t.film_day_levels
	var day: Color = t.film_mid.lerp(t.film_light, smoothstep(at.z, at.w, level))
	day = t.film_shadow.lerp(day, smoothstep(at.x, at.y, level))
	var by: Vector4 = t.film_night_levels
	var dark: Color = t.film_night_shadow.lerp(t.film_night_mist, smoothstep(by.x, by.y, level)).lerp(t.film_night_pale, smoothstep(by.z, by.w, level))
	return day.lerp(dark, night)


## The colour a held part of the picture is multiplied with: its hue inside the band, `amount` of its saturation.
static func _hue_kept(hue: float, hold: Vector4, amount: float, saturation: float) -> Color:
	return Color.from_hsv(clampf(hue, hold.x, hold.y) / 360.0, minf(saturation * hold.z, hold.w) * amount, 1.0)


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


## The day and the night table: RGBA8 texels, red along x, green along y, blue along z. Every texel is grade_outside() of its
## input, so what the tests ask of it is what reaches the screen. Far too slow for the game (seconds): the game reads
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
				day[at] = grade_outside(c, 0.0, t).to_abgr32()
				night[at] = grade_outside(c, 1.0, t).to_abgr32()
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
	return _texture_from_slices(_slices_of(table, size), size)


## The table's slices along blue, ready to upload. Touches nothing shared: warm() runs it on a worker.
static func _slices_of(table: PackedInt32Array, size: int) -> Array[Image]:
	var bytes: PackedByteArray = table.to_byte_array()
	var slices: Array[Image] = []
	var slice_bytes: int = size * size * 4
	for z: int in range(size):
		slices.append(Image.create_from_data(size, size, false, Image.FORMAT_RGBA8, bytes.slice(z * slice_bytes, (z + 1) * slice_bytes)))
	return slices


static func _texture_from_slices(slices: Array[Image], size: int) -> ImageTexture3D:
	var tex: ImageTexture3D = ImageTexture3D.new()
	tex.create(Image.FORMAT_RGBA8, size, size, size, false, slices)
	return tex


## The day and night tables of `t`: the ends of the baked set, or built here when the bake does not fit `t`.
static func day_night(t: MoodTuning) -> Array[PackedInt32Array]:
	var id: int = t.get_instance_id()
	if not _tables.has(id):
		var baked: MoodTables = _baked(t)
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
		var baked: MoodTables = _baked(t)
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


## The table for `hour`, `inside` 0 outside to 1 indoors. The step from the last blend to the full, finer table is larger
## than the other steps of the door. Over all colours (port of the rules, random samples) it moves a channel by up to about
## 39 of 255 by day and 27 at night, 99 % under 18 and 12 (the other steps: up to 25 and 13). In dim warm colours, where the
## 40 table was wrong, it moves up to about 20, the other steps under 4. Not judged in motion.
static func texture_for(hour: float, t: MoodTuning, inside: float = 0.0) -> ImageTexture3D:
	var k: int = step_of(hour, t)
	var j: int = roundi(clampf(inside, 0.0, 1.0) * float(INSIDE_STEPS))
	if j == 0:
		return texture_step(k, t)
	var made: Dictionary = _indoor.get_or_add(t.get_instance_id(), {})
	var key: int = k * 100 + j
	if not made.has(key) and j == INSIDE_STEPS:
		made[key] = _full_texture(k, t)
	if made.has(key):
		var ready_one: ImageTexture3D = made[key]
		return ready_one
	# not blended yet: the nearer end for now, never a stall
	return texture_for(hour, t, 1.0) if j * 2 >= INSIDE_STEPS else texture_step(k, t)


static func step_of(hour: float, t: MoodTuning) -> int:
	return roundi(night_weight(hour, t) * float(maxi(t.night_steps, 1)))


## The baked set that fits `t`, held from the first use on; null without one.
static func _baked(t: MoodTuning) -> MoodTables:
	# the file is held even when it does not fit `t`: a stale bake must not be read again at every call
	if _kept.is_empty() and ResourceLoader.exists(MoodTables.PATH):
		var file: MoodTables = load(MoodTables.PATH) as MoodTables
		if file == null:
			return null
		file.unpack_inside()      # at loading, when the environment first asks, not at a door
		_kept.append(file)
	return MoodTables.matching(t)


## Entries a side of the fully indoor tables.
static func indoor_size() -> int:
	if _indoor_rules == null:
		_indoor_rules = load(InsideColourTuning.PATH) as InsideColourTuning
	return _indoor_rules.table_size


## Step `k`'s fully indoor table, indoor_size() entries a side. Without a fitting bake the two ends are built here, once.
static func full_inside_table(k: int, t: MoodTuning) -> PackedInt32Array:
	var baked: MoodTables = _baked(t)
	if baked != null and baked.has_inside():
		return baked.fine_inside_table(k)
	var id: int = t.get_instance_id()
	if not _fine.has(id):
		push_warning("MoodGrade: no baked indoor tables fit, building them now (run bake_mood_tables)")
		var n: int = indoor_size()      # also loads the rules
		_fine[id] = build_inside_tables(t, _indoor_rules, n)
		_held.append(t)
	var ends: Array[PackedInt32Array] = _fine[id]
	return blend_table(ends[0], ends[1], k * 256 / maxi(t.night_steps, 1))


static func _full_texture(k: int, t: MoodTuning) -> ImageTexture3D:
	return texture_from_table(full_inside_table(k, t), indoor_size())


## Step `k`'s table of t.table_size, outside or indoors (indoors: what the door's blends are made of).
static func table_at(k: int, t: MoodTuning, inside: bool) -> PackedInt32Array:
	var baked: MoodTables = _baked(t)
	if baked != null and (not inside or baked.has_inside()):
		return baked.inside_table(k) if inside else baked.table(k)
	var ends: Array[PackedInt32Array] = inside_day_night(t) if inside else day_night(t)
	return blend_table(ends[0], ends[1], k * 256 / maxi(t.night_steps, 1))


## Readies, off the main thread, the indoor textures for the hour shown and its neighbours, so no door, dusk or dawn costs a
## frame: a worker makes the blend or unpacks the fine table into its slices, the main thread only uploads. One texture at
## most is made per call. Without a fitting bake the fine table is made here (texture_for's way).
static func warm(hour: float, t: MoodTuning) -> void:
	var made: Dictionary = _indoor.get_or_add(t.get_instance_id(), {})
	var jobs: Dictionary = _jobs.get_or_add(t.get_instance_id(), {})
	var now: int = step_of(hour, t)
	for key: int in made.keys():
		if absi(key / 100 - now) > INSIDE_KEEP:
			made.erase(key)      # the environment keeps the one it still shows
	for key: int in jobs.keys():
		var job: Array = jobs[key]
		var task: int = job[0]
		if WorkerThreadPool.is_task_completed(task):
			WorkerThreadPool.wait_for_task_completion(task)
			var holder: Array = job[1]
			jobs.erase(key)
			if made.has(key):
				return           # texture_for() could not wait and made it
			if key % 100 == INSIDE_STEPS:
				var slices: Array[Image] = holder[0]
				made[key] = _texture_from_slices(slices, slices.size())
			else:
				var blended: PackedInt32Array = holder[0]
				made[key] = texture_from_table(blended, t.table_size)
			return
	if not jobs.is_empty():
		return
	for k: int in [now, mini(now + 1, t.night_steps), maxi(now - 1, 0)]:
		if not made.has(k * 100 + INSIDE_STEPS):
			var baked: MoodTables = _baked(t)
			if baked == null or not baked.has_inside():
				made[k * 100 + INSIDE_STEPS] = _full_texture(k, t)
				return
			var holder: Array = [null]
			var task: int = WorkerThreadPool.add_task(func() -> void: holder[0] = _slices_of(baked.fine_inside_table(k), baked.fine_size))
			jobs[k * 100 + INSIDE_STEPS] = [task, holder]
			return
		for j: int in range(1, INSIDE_STEPS):
			var key: int = k * 100 + j
			if not made.has(key):
				var holder: Array = [PackedInt32Array()]
				var outside: PackedInt32Array = table_at(k, t, false)
				var indoors: PackedInt32Array = table_at(k, t, true)
				var w: int = j * 256 / INSIDE_STEPS
				var task: int = WorkerThreadPool.add_task(func() -> void: holder[0] = blend_table(outside, indoors, w))
				jobs[key] = [task, holder]
				return


## Waits for every blend under way: a task nobody claims is an error at quit.
static func finish_jobs() -> void:
	for id: int in _jobs:
		var jobs: Dictionary = _jobs[id]
		for key: int in jobs:
			var job: Array = jobs[key]
			var task: int = job[0]
			WorkerThreadPool.wait_for_task_completion(task)
	_jobs.clear()


static func jobs_under_way() -> int:
	var n: int = 0
	for id: int in _jobs:
		var jobs: Dictionary = _jobs[id]
		n += jobs.size()
	return n


## The two indoor end tables of t.table_size, day and night.
static func inside_day_night(t: MoodTuning) -> Array[PackedInt32Array]:
	var id: int = -t.get_instance_id()
	if not _tables.has(id):
		var baked: MoodTables = _baked(t)
		var ends: Array[PackedInt32Array] = []
		if baked != null and baked.has_inside():
			ends = [baked.inside_table(0), baked.inside_table(baked.count - 1)]
		else:
			ends = build_inside_tables(t, load(InsideColourTuning.PATH) as InsideColourTuning, t.table_size)
		_tables[id] = ends
	var found: Array[PackedInt32Array] = _tables[id]
	return found


static func build_inside_tables(t: MoodTuning, it: InsideColourTuning, n: int) -> Array[PackedInt32Array]:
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
				day[at] = grade_inside(c, 0.0, t, it).to_abgr32()
				night[at] = grade_inside(c, 1.0, t, it).to_abgr32()
				at += 1
	return [day, night]


## Piecewise linear over three points.
static func _over(v: float, at: Vector3, out: Vector3) -> float:
	if v <= at.y:
		return lerpf(out.x, out.y, clampf((v - at.x) / maxf(at.y - at.x, 0.001), 0.0, 1.0))
	return lerpf(out.y, out.z, clampf((v - at.y) / maxf(at.z - at.y, 0.001), 0.0, 1.0))


static func _lum(c: Color) -> float:
	return c.r * 0.2126 + c.g * 0.7152 + c.b * 0.0722


## `c` scaled to the brightness `level` (of the sRGB values), without leaving the range.
static func _at_level(c: Color, level: float) -> Color:
	var k: float = level / maxf(_lum(c), 0.0001)
	k = minf(k, 1.0 / maxf(maxf(c.r, maxf(c.g, c.b)), 0.0001))
	return Color(c.r * k, c.g * k, c.b * k)


## The indoor grade of one display colour; `night` 0 or 1 for the two end tables. Blood is graded as outside, and the
## brightness is the outside grade's: only the colour differs. By night the shadows tend toward a cool blue, and what the
## fire lights stays amber.
static func grade_inside(c: Color, night: float, t: MoodTuning, it: InsideColourTuning) -> Color:
	var outside: Color = grade(c, night, t)
	var day: Color = _inside_day(c, grade(c, 0.0, t), t, it)
	if night <= 0.0:
		return day
	var dark: Color = _inside_night(c, outside, t, it)
	return day.lerp(dark, night) if night < 1.0 else dark


static func _inside_day(c: Color, outside: Color, t: MoodTuning, it: InsideColourTuning) -> Color:
	var v: float = outside.v
	var sat: float = _over(v, it.day_values, it.day_saturations)
	# hues go the short way from point to point
	var hue: float = _over(v, it.day_values, it.day_hues)
	var tint: Color = Color.from_hsv(hue / 360.0, sat, 1.0)
	var level: float = _lum(outside)
	var toned: Color = _full_level(tint, level)
	var own: float = lerpf(it.day_own.x, it.day_own.y, smoothstep(it.day_values.x, it.day_values.y, v)) \
			* (1.0 - smoothstep(it.day_own_fade.x, it.day_own_fade.y, v))
	var src: Color = _warm_held(c, t, it)
	var mean: float = _lum(src)
	var kept: float = level / maxf(mean, 0.0001) * own
	toned = Color(clampf(toned.r + (src.r - mean) * kept, 0.0, 1.0), clampf(toned.g + (src.g - mean) * kept, 0.0, 1.0),
			clampf(toned.b + (src.b - mean) * kept, 0.0, 1.0))
	# told apart: blood by its hue (under the warm ramp), a flame by its brightness, hue and saturation together; every
	# other fire-coloured thing is a lit surface and is held like the rest
	var flame: float = hue_mask(c.h * 360.0, it.day_warm_in.y, it.flame_hue_to, 6.0) \
			* smoothstep(it.flame_saturation.x, it.flame_saturation.y, c.s) * smoothstep(it.day_flame_value.x, it.day_flame_value.y, c.v)
	var lit: Color = _full_level(toned, level).lerp(_warm_held(outside, t, it), fire_mask(c, t))
	# fire's own light (coals on a wall, a hearth and its flames) is a fire colour that is still strongly saturated after
	# the outside grade: it takes the outside colour over, at the same brightness. Sunlit straw, wood and skin are paler there
	var own_fire: float = fire_mask(c, t) * smoothstep(it.day_fire_saturation.x, it.day_fire_saturation.y, outside.s) \
			* smoothstep(it.day_fire_hue_in.x, it.day_fire_hue_in.y, c.h * 360.0) \
			* (1.0 - smoothstep(it.day_fire_hue_fade.x, it.day_fire_hue_fade.y, c.h * 360.0))
	return lit.lerp(outside, maxf(red_mask(c, t), maxf(flame, own_fire)))


## By day a warm colour's hue is held in the amber band and its saturation capped, at its own luminance. Blood's hues are
## under the ramp and are not touched.
static func _warm_held(c: Color, t: MoodTuning, it: InsideColourTuning) -> Color:
	var hue: float = c.h * 360.0
	if hue >= 180.0:
		return c
	var w: float = smoothstep(it.day_warm_in.x, it.day_warm_in.y, hue) \
			* (1.0 - smoothstep(it.day_warm_out.x, it.day_warm_out.y, hue)) * (1.0 - red_mask(c, t))
	if w <= 0.0:
		return c
	var warm: Color = Color.from_hsv(clampf(hue, it.day_warm_hold.x, it.day_warm_hold.y) / 360.0, minf(c.s, it.day_warm_sat_cap), 1.0)
	return c.lerp(_full_level(warm, _lum(c)), w)


## `c` at luminance `level`; where a channel clips first, the rest is made up toward white.
static func _full_level(c: Color, level: float) -> Color:
	var scaled: Color = _at_level(c, level)
	var have: float = _lum(scaled)
	if level - have <= 0.000001:
		return scaled
	return scaled.lerp(Color.WHITE, minf((level - have) / maxf(1.0 - have, 0.000001), 1.0))


static func _inside_night(c: Color, outside: Color, t: MoodTuning, it: InsideColourTuning) -> Color:
	var v: float = outside.v
	var hue: float = c.h * 360.0
	var middle: float = (it.night_hues.x + it.night_hues.y) * 0.5
	var warm: float = hue_mask(hue, it.warm_hues.x, it.warm_hues.y, 20.0) * smoothstep(it.warm_saturation.x, it.warm_saturation.y, c.s)
	var want: float = lerpf(middle, clampf(hue if hue < 180.0 else it.night_hues.x, it.night_hues.x, it.night_hues.y), warm)
	var amber: Color = _at_level(Color.from_hsv(want / 360.0, _over(v, it.night_values, it.night_saturations), 1.0),
			_lum(outside) * it.night_level)
	var moon: float = hue_mask(hue, it.moon_hues.x, it.moon_hues.y, 20.0) * smoothstep(it.moon_values.x, it.moon_values.y, c.v) \
			* smoothstep(0.04, 0.10, c.s)
	# what is bright keeps its own colour only if it is a flame or cold light: a bright warm wall turns amber like the rest
	var flame: float = hue_mask(hue, it.night_hues.x - 2.0, it.flame_hue_to, 6.0) * smoothstep(it.flame_saturation.x, it.flame_saturation.y, c.s)
	var cold: float = maxf(hue_mask(hue, it.moon_hues.x, it.moon_hues.y, 40.0), 1.0 - smoothstep(it.cold_saturation.x, it.cold_saturation.y, c.s))
	var bright: float = smoothstep(it.night_bright_keep.x, it.night_bright_keep.y, c.v) * maxf(flame, cold)
	# amber that is amber already (the taproom's lit wall, the lantern's pool) is left alone; a red hearth is not
	var right: float = fire_mask(c, t) * hue_mask(hue, it.night_hues.x - 2.0, it.night_hues.y + 1.0, 4.0) \
			* (1.0 - smoothstep(it.night_keep_saturation.x, it.night_keep_saturation.y, c.s))
	# fire's own light keeps at least the colour it has outdoors: from this much under the amber's saturation up to it,
	# the outdoor colour takes over (nothing paler than that is touched), never more than 2 % brighter than the amber
	var want_sat: float = _over(v, it.night_values, it.night_saturations)
	var fiery: Color = amber.lerp(outside, smoothstep(want_sat - it.night_fire_ramp, want_sat, outside.s))
	var most: float = _lum(amber) * 1.02
	if _lum(fiery) > most:
		fiery = _at_level(fiery, most)
	var lit: Color = fiery.lerp(outside, maxf(maxf(red_mask(c, t), right), maxf(moon, bright)))
	# what the flame hardly reaches turns cool at the same brightness; a plain mix, so the way from amber goes through grey.
	# Blood, cold light and the deep orange glow right beside coals and flames are left as they are
	var glow: float = hue_mask(hue, t.red_hue_from, t.fire_hue_to, t.hue_soft_deg) \
			* smoothstep(it.shadow_fire_saturation.x, it.shadow_fire_saturation.y, c.s)
	var shade: float = (1.0 - smoothstep(it.shadow_values.x, it.shadow_values.y, v)) \
			* (1.0 - red_mask(c, t)) * (1.0 - glow) * (1.0 - moon)
	var cool: Color = _at_level(Color.from_hsv(it.shadow_hue / 360.0, it.shadow_saturation, 1.0), _lum(lit))
	return lit.lerp(cool, shade)
