extends TestCase
## VIS-26: blood on held steel must read red through the black-and-white grade, never grey, black, copper or bright paint.
## Capture-free: the shader's held colours, lit by the light measured on a held blade, then graded.

const INC: String = "res://shaders/inc/blood.gdshaderinc"
## Light on a held blade, linear, per condition: the colour of the light times the exposure measured on the axe head
## (screen red over the stain's own red, captures of 2026-12-23).
const LIGHTS: Dictionary = {
	"overcast day": Color(0.28, 0.30, 0.30), "night": Color(0.16, 0.17, 0.19),
	"lantern": Color(2.8, 1.75, 0.9), "inn hearth": Color(0.14, 0.12, 0.10),
}
const NIGHT: Array[String] = ["night", "lantern", "inn hearth"]
const GLOSS: float = 0.04      # the share of the light that a dielectric of specular 0.5 sends straight back to the eye


func test_fresh_blood_on_held_steel_is_dark_red_in_every_light() -> void:
	var code: String = FileAccess.get_file_as_string(INC)
	var spec: float = _float(code, "blood_held_specular")
	for key: String in ["blood_held_color", "blood_held_deep_color"]:
		var albedo: Color = _colour(code, key)
		for light: String in LIGHTS:
			var out: Color = _on_screen(albedo, spec, light)
			var hue: float = out.h * 360.0
			assert_true(hue <= 12.0 or hue >= 348.0, "%s, %s: red, hue %.0f (%s)" % [key, light, hue, out.to_html(false)])
			assert_true(out.s >= 0.7, "%s, %s: not grey, saturation %.2f" % [key, light, out.s])
			assert_true(out.v >= 0.06, "%s, %s: not a black hole, value %.2f" % [key, light, out.v])
			assert_true(out.v <= (0.62 if light == "lantern" else 0.3), "%s, %s: not bright paint, value %.2f" % [key, light, out.v])


func test_dried_blood_on_held_steel_is_darker_and_still_not_dirt() -> void:
	var code: String = FileAccess.get_file_as_string(INC)
	var spec: float = _float(code, "blood_held_specular_dry")
	for pair: Array in [["blood_held_dry_color", "blood_held_color"], ["blood_held_dry_deep_color", "blood_held_deep_color"]]:
		var dry_key: String = pair[0]
		var wet_key: String = pair[1]
		var dry: Color = _colour(code, dry_key)
		var wet: Color = _colour(code, wet_key)
		for light: String in LIGHTS:
			var out: Color = _on_screen(dry, spec, light)
			assert_true(out.v < _on_screen(wet, _float(code, "blood_held_specular"), light).v, "%s, %s: darker than fresh" % [dry_key, light])
			if out.v < 0.05:
				continue          # brown-black in the dark: no hue left to judge
			var hue: float = out.h * 360.0
			assert_true(hue <= 16.0 or hue >= 340.0, "%s, %s: maroon, hue %.0f (%s)" % [dry_key, light, hue, out.to_html(false)])
			assert_true(out.s >= 0.4, "%s, %s: told from dirt, saturation %.2f" % [dry_key, light, out.s])


## The held branch puts the colour in place of the steel: what stays of the steel under a stain is what turned it grey.
func test_the_stain_replaces_the_steel_under_it() -> void:
	var code: String = FileAccess.get_file_as_string(INC)
	assert_true(code.contains("mix(blood_held_dry_color, blood_held_dry_deep_color, deep), dd), held_cov);"), "full cover")


## The world shader's light() takes the engine's specular and part of a lamp away from held blood (the first showed as copper).
func test_the_world_shader_dulls_lamps_on_held_blood() -> void:
	var code: String = FileAccess.get_file_as_string("res://shaders/inc/master_world.gdshaderinc")
	assert_true(code.contains("v_held_blood = blood_cov * step(0.0001, blood_zone.y);"), "held pieces only")
	assert_true(code.contains("LIGHT_COLOR * mix(1.0, blood_held_lamp, v_held_blood)"), "a lamp is dulled")
	assert_true(code.contains("SPECULAR_AMOUNT * (1.0 - v_held_blood)"), "no engine sheen")

## The share of the bloodied steel under a stain, the shader's own formula over points of the two weapons' meshes. One hit
## gives at most 0.45, so a stain must already show there; 0.15 only marks, 1.0 still leaves steel.
func test_the_stain_grows_with_the_blood_on_both_weapons() -> void:
	var code: String = FileAccess.get_file_as_string(INC)
	assert_true(code.contains("if (held > 0.5) {") and code.contains("return held_cov;"), "the held branch runs")
	assert_true(code.contains("float cover = blood_held_reach * max(min(0.8 * (amount - 0.075), 0.42 + 0.45 * (amount - 0.6)), 0.0);"), "curve")
	assert_true(code.contains("float thr = 1.0 - cover + ragged * 0.35;"), "threshold")
	var world: String = FileAccess.get_file_as_string("res://shaders/inc/master_world.gdshaderinc")
	assert_true(world.contains("blood_zk * blood_metal, step(0.0001, blood_zone.y)"), "weapons take the held branch")
	for weapon: Array in [["handaxe", ["held_handaxe_metal"], true], ["arming_sword", ["held_arming_sword_metal"], false]]:
		var label: String = weapon[0]
		var metal: Array = weapon[1]
		var head: bool = weapon[2]
		var steel: Array = _steel(label, metal, head)
		var points: PackedVector3Array = steel[0]
		var top: float = steel[1]
		var length: float = steel[2]
		assert_true(points.size() > 500, label + ": steel points")
		var own: Variant = (load("res://assets/forged/materials/held/mat_%s.tres" % str(metal[0])) as ShaderMaterial).get_shader_parameter(&"blood_held_reach")
		var reach: float = _float(code, "blood_held_reach") if own == null else JsonUtil.to_float(own)
		var one_mark: float = _covered(code, points, top, length, head, 0.15, reach)
		var one_hit: float = _covered(code, points, top, length, head, 0.45, reach)
		var full: float = _covered(code, points, top, length, head, 1.0, reach)
		assert_true(one_mark > 0.01 and one_mark < 0.14, "%s, 0.15: a mark, %.2f" % [label, one_mark])
		assert_true(one_hit > 0.2 and one_hit < 0.45, "%s, one hit: shows, %.2f" % [label, one_hit])
		assert_true(full > 0.48 and full < 0.72, "%s, full: steel stays, %.2f" % [label, full])


## [points spread over the metal of the head or of the blade, the model's top y, its height].
func _steel(model: String, metal: Array, head: bool) -> Array:
	var scene: Node = (load("res://assets/forged/held/%s.glb" % model) as PackedScene).instantiate()
	var out: PackedVector3Array = PackedVector3Array()
	var box: AABB = AABB()
	for node: Node in scene.find_children("*", "MeshInstance3D", true, false):
		var mesh: Mesh = (node as MeshInstance3D).mesh
		box = mesh.get_aabb()
		for s: int in range(mesh.get_surface_count()):
			if not metal.has((mesh as ArrayMesh).surface_get_name(s)):
				continue
			var arrays: Array = mesh.surface_get_arrays(s)
			var v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
			for i: int in range(0, idx.size(), 3):
				var a: Vector3 = v[idx[i]]
				var ab: Vector3 = v[idx[i + 1]] - a
				var ac: Vector3 = v[idx[i + 2]] - a
				var n: int = int(ab.cross(ac).length() * 0.5 * 60000.0) + 1       # about evenly by area
				for k: int in range(n):
					var r1: float = sqrt(fposmod((k + 0.5) * 0.618034, 1.0))
					var r2: float = fposmod((k + 0.5) * 0.754878, 1.0)
					var p: Vector3 = a + ab * (r1 * (1.0 - r2)) + ac * (r1 * r2)
					if _is_head(p) == head:
						out.append(p)
	scene.free()
	return [out, box.end.y, box.size.y]


func _is_head(p: Vector3) -> bool:
	return absf(p.x) > 0.035 or absf(p.z) > 0.007


## Coverage inside the zone the blood has reached from the tip (the held branch of blood_apply and blood_zone_k).
func _covered(code: String, points: PackedVector3Array, top: float, length: float, head: bool, amount: float, share: float) -> float:
	var cover: float = share * maxf(minf(0.8 * (amount - 0.075), 0.42 + 0.45 * (amount - 0.6)), 0.0)
	var span: Vector2 = _pair(code, "blood_held_field_head" if head else "blood_held_field_blade")
	var edge_x: Vector2 = _pair(code, "blood_held_edge_x")
	var reach: float = lerpf(0.3, 0.5, clampf(amount / 0.6, 0.0, 1.0))
	var zoned: int = 0
	var stained: int = 0
	for p: Vector3 in points:
		var t: float = (top - p.y) / length
		var zone: float = 1.0 - smoothstep(reach - 0.12, reach, t + (_value(Vector2(p.x, p.z) * 70.0 + Vector2.ONE * p.y * 23.0) - 0.5) * 0.12)
		if zone <= 0.5:
			continue
		zoned += 1
		var patches: float = _fbm(Vector2(p.x, p.z) * 8.0 + Vector2(p.y * 5.0, 1.7))
		var runs: Vector2 = Vector2(p.y * 34.0 + patches * 7.0, (p.x + p.z) * 11.0) if head \
				else Vector2((p.x + p.z) * 70.0 + patches * 4.0, p.y * 13.0)
		var speck: float = _value(Vector2(p.x * 95.0 + p.z * 75.0, p.y * 95.0))
		var field: float = lerpf(patches, _fbm(runs + Vector2.ONE * 5.9), 0.55) \
				+ smoothstep(edge_x.x, edge_x.y, p.x) * _float(code, "blood_held_edge_bias") \
				- (1.0 - smoothstep(0.035, 0.06, p.x)) * smoothstep(0.007, 0.014, absf(p.z)) * _float(code, "blood_held_poll_bias")
		var u: float = smoothstep(span.x, span.y, field)
		var ragged: float = clampf(1.0 - zone + (speck - 0.5) * 0.9 * (1.0 if zone <= 0.99 else 0.0), 0.0, 1.0)
		var thr: float = 1.0 - cover + ragged * 0.35
		var body: float = smoothstep(thr - 0.025, thr + 0.025, u)
		if cover > 0.001 and (body > 0.4 or (speck >= 0.77 and u >= thr - minf(cover, 0.14))):
			stained += 1
	return float(stained) / float(maxi(zoned, 1))


func _value(p: Vector2) -> float:
	var i: Vector2 = p.floor()
	var f: Vector2 = p - i
	f = f * f * (Vector2.ONE * 3.0 - f * 2.0)
	return lerpf(lerpf(_hash(i), _hash(i + Vector2(1.0, 0.0)), f.x), lerpf(_hash(i + Vector2(0.0, 1.0)), _hash(i + Vector2.ONE), f.x), f.y)


func _fbm(p: Vector2) -> float:
	return _value(p) * 0.62 + _value(p * 2.13 + Vector2(7.7, 3.1)) * 0.38


func _hash(p: Vector2) -> float:
	var x: float = fposmod(p.x * 0.1031, 1.0)
	var y: float = fposmod(p.y * 0.1031, 1.0)
	var d: float = x * (y + 33.33) + y * (x + 33.33) + x * (x + 33.33)
	return fposmod((x + d + y + d) * (x + d), 1.0)


func _pair(code: String, key: String) -> Vector2:
	var m: RegExMatch = RegEx.create_from_string("uniform vec2 " + key + "\\b[^=;]*=\\s*vec2\\(([^)]*)\\)").search(code)
	assert_not_null(m, key + " in the shader")
	if m == null:
		return Vector2.ZERO
	var n: PackedStringArray = m.get_string(1).split(",")
	return Vector2(n[0].to_float(), n[1].to_float())


func _on_screen(albedo: Color, spec: float, light: String) -> Color:
	var lamp: Color = LIGHTS[light]
	var a: Color = albedo.srgb_to_linear()
	var gloss: float = GLOSS * spec * 2.0
	if light == "lantern":
		lamp *= _float(FileAccess.get_file_as_string(INC), "blood_held_lamp")
	var lin: Color = Color(minf((a.r + gloss) * lamp.r, 1.0), minf((a.g + gloss) * lamp.g, 1.0), minf((a.b + gloss) * lamp.b, 1.0))
	var t: MoodTuning = load(MoodTuning.PATH) as MoodTuning
	return MoodGrade.grade_outside(lin.linear_to_srgb(), 1.0 if NIGHT.has(light) else 0.0, t)


func _colour(code: String, key: String) -> Color:
	var m: RegExMatch = RegEx.create_from_string("uniform vec3 " + key + "\\b[^=;]*=\\s*vec3\\(([^)]*)\\)").search(code)
	assert_not_null(m, key + " in the shader")
	if m == null:
		return Color.BLACK
	var n: PackedStringArray = m.get_string(1).split(",")
	return Color(n[0].to_float(), n[1].to_float(), n[2].to_float())


func _float(code: String, key: String) -> float:
	var m: RegExMatch = RegEx.create_from_string("uniform float " + key + "\\b[^=;]*=\\s*([0-9.]+)").search(code)
	assert_not_null(m, key + " in the shader")
	return 1.0 if m == null else m.get_string(1).to_float()
