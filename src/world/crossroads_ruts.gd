class_name CrossroadsRuts
extends Node3D
## Wheel ruts of poi_crossroads (art-direction.md 7: two ruts crossing): a pair of parallel wheel tracks along every
## road that meets at the crossing (gauge 1.5 m, soft-edged grooves, a grassy crown between), laid on the terrain. Built at load from roads.json and the height field.

const ROADS_PATH: String = "res://content_src/world/roads.json"
const ROAD_IDS: Array[String] = ["south_road", "track_se", "track_west"]
const MUD_PATH: String = "res://assets/forged/materials/mat_ground_mud.tres"
const REACH: float = 15.0
const GAUGE_HALF: float = 0.75       # half the track gauge (m): the two grooves sit this far either side of the cart line
const HALF_SPAN: float = 1.6         # the ribbon covers the grooves and the crown with soft margins
const COLUMNS: int = 13              # vertices across the ribbon (about 0.27 m apart)
const LIFT: float = 0.065            # above the terrain: must exceed SINK so a full groove still clears it
const SINK: float = 0.045            # depth of a groove below the ribbon plane
const CROWN: float = 0.02            # the crown between the tracks stands this far proud
const STEP: float = 1.0
const SWING: float = 1.6             # slow sideways swing of the cart line (m), only low frequencies: no kinks
const SMOOTH_SPAN: int = 3           # points either side used for the heading (smooth curvature)
const TAPER_FROM: float = 8.0        # tracks thin out between here and REACH (m from the crossing)
const WIDEN_R: float = 3.0           # the road widens round the crossing: the tracks pale inside this radius

const SHADER_CODE: String = """
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, specular_schlick_ggx;
uniform sampler2D albedo_tex : source_color, repeat_enable, filter_linear_mipmap;
uniform vec3 mud_col : source_color = vec3(0.30, 0.25, 0.20);
uniform vec3 groove_col : source_color = vec3(0.12, 0.09, 0.07);
uniform vec3 crown_col : source_color = vec3(0.26, 0.27, 0.15);
uniform float gauge_half = 0.75;
// by night (P3-96) the tracks break off, and mud creeps over the strip between them
uniform float night_break : hint_range(0.0, 1.0) = 0.6;    // share of a track that is gone where it breaks off
uniform float night_break_freq = 0.7;                      // breaks per metre
uniform float night_bank_inset = 0.3;                      // the mud's edge lies about this far inside a track (m)
uniform vec2 night_bank_wander = vec2(0.45, 0.14);         // ... wandering slowly and raggedly by this (m)
uniform vec2 night_bank_freq = vec2(1.1, 4.7);             // ... per metre run
uniform float night_patch = 0.7;                           // faded patches on the strip, as a share of the mud at its edges
uniform float night_worn : hint_range(0.0, 1.0) = 0.4;     // how much of the groove's mud lies on the strip
global uniform float g_wetness;
global uniform float g_time_of_day;
global uniform float g_sky_water;
#include "res://shaders/inc/noise.gdshaderinc"
void fragment() {
	// two clean lines read as ruled (P3-84, P3-96): each track wanders, swells and thins and is trodden away in places
	float day_k = smoothstep(5.2, 7.5, g_time_of_day) * (1.0 - smoothstep(18.0, 20.0, g_time_of_day));
	// metres run (each ribbon starts elsewhere in the noise, by COLOR.r), and each side on its own. None of it reaches the
	// middle, where the two sides' noise would meet in a jump
	vec2 along = vec2(UV.y + COLOR.r * 97.0, step(0.0, UV.x) * 31.7);
	float side_k = smoothstep(0.0, 0.3, abs(UV.x));
	float x = UV.x + ((nz_value(along * 0.55 + 53.0) - 0.5) * 0.34 + (nz_value(along * 2.3 + 7.0) - 0.5) * 0.1) * side_k;
	float d = abs(abs(x) - gauge_half) / mix(1.0, 0.55 + 1.2 * nz_value(along * 0.8 + 29.0), side_k);
	float kept = mix(1.0, smoothstep(0.3, 0.68, nz_fbm2(along * 0.45 + 11.0)) * (0.5 + 0.8 * nz_value(along * 2.0 + 3.0)), side_k);
	float night = 1.0 - day_k;
	kept *= 1.0 - night_break * night * side_k * smoothstep(0.5, 0.72, nz_value(along * night_break_freq + 37.0));
	vec3 tex = texture(albedo_tex, vec2(x, UV.y) * 0.45).rgb;
	float rag = texture(albedo_tex, vec2(x, UV.y) * 0.9 + vec2(0.37, 0.11)).g;
	float groove = 1.0 - smoothstep(0.05, 0.27, d + (rag - 0.5) * 0.08);
	float lip = smoothstep(0.12, 0.3, d) * (1.0 - smoothstep(0.3, 0.55, d));
	float crown = 1.0 - smoothstep(gauge_half - 0.4, gauge_half - 0.12, abs(x));
	float edge = 1.0 - smoothstep(1.15, 1.6, abs(x));
	vec3 col = mud_col * (0.7 + 0.6 * tex);
	col = mix(col, crown_col * (0.75 + 0.5 * rag), crown * 0.8);
	float wet = clamp(g_wetness, 0.0, 1.0);
	float damp = wet * day_k;    // a wet day: the groove is wet mud like that beside it, not a black band
	col = mix(col, mix(groove_col, mud_col, damp) * (0.8 + 0.4 * tex), groove);
	float a = (groove * 0.92 * kept * mix(1.0, 0.4, damp) + crown * 0.5 * mix(1.0, 0.5, day_k) + lip * 0.3 * kept * mix(1.0, 0.5, day_k)) * edge * COLOR.a;
	col *= 1.0 - wet * (0.35 + 0.2 * groove * (1.0 - day_k));   // wet mud darkens, standing water in the grooves most
	// water stands in the grooves in places, only where the track is there, and shows the day's sky, dimming with it
	float shore = nz_value(along * 0.6 + 91.0) + (nz_value(vec2(x, UV.y) * 7.0) - 0.5) * 0.22;    // ragged, as the ground's pools
	float water = smoothstep(0.45, 0.6, groove) * smoothstep(0.6, 0.63, shore) * smoothstep(0.2, 0.6, kept) * damp * edge * COLOR.a;
	// by night the strip between the tracks was one ruled bar: mud creeps into it from both sides to a wandering line
	// and lies on it in faded patches. It only ever darkens the road.
	float bank = gauge_half - night_bank_inset + (nz_value(along * night_bank_freq.x + 61.0) - 0.5) * night_bank_wander.x
			+ (nz_value(along * night_bank_freq.y + 17.0) - 0.5) * night_bank_wander.y;
	float creep = smoothstep(bank - 0.14, bank + 0.1, abs(UV.x)) * (1.0 - smoothstep(gauge_half, gauge_half + 0.15, abs(UV.x)));
	float patchy = smoothstep(0.48, 0.72, nz_fbm2(vec2(UV.x * 2.6, (UV.y + COLOR.r * 97.0) * 0.9) + 23.0)) * (1.0 - smoothstep(gauge_half - 0.2, gauge_half, abs(UV.x)));
	float worn = max(creep, patchy * night_patch) * night_worn * night * edge * COLOR.a * (1.0 - groove * kept);
	col = mix(col, groove_col * (0.9 + 0.3 * tex), worn / max(a + worn, 0.001));
	a = a + worn * (1.0 - a);
	// by night neutral earth: the brown read as dark red, and only blood reads red
	col = mix(col, vec3(dot(col, vec3(0.2126, 0.7152, 0.0722))), night);
	ALBEDO = mix(col, vec3(0.02), water);
	EMISSION = vec3(0.016, 0.018, 0.02) * g_sky_water * water;
	a = max(a, water * 0.9);
	ROUGHNESS = mix(mix(0.92, 0.5, groove), mix(0.6, mix(0.15, 0.6, day_k), groove), wet);
	// by day wet ruts mirrored the pale sky as two chalk lines (MOOD-5); at night they keep their glint
	SPECULAR = mix(0.3, 0.4, groove) * (1.0 - 0.95 * wet * day_k);
	ALPHA = clamp(a, 0.0, 1.0);
}
"""

var ribbon_count: int = 0


func _ready() -> void:
	build()


func build() -> void:
	if ribbon_count > 0:
		return
	var field: HeightField = HeightField.shared()
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(ROADS_PATH))
	if field == null or not parsed is Dictionary:
		return
	var root: Dictionary = parsed
	var origin: Vector3 = global_position if is_inside_tree() else position
	var centre: Vector2 = Vector2(origin.x, origin.z)
	var material: ShaderMaterial = _make_material()
	for entry: Variant in JsonUtil.get_array(root, "roads"):
		var road: Dictionary = entry
		if not ROAD_IDS.has(JsonUtil.get_string(road, "id")):
			continue
		var pts: PackedVector2Array = PackedVector2Array()
		for p: Variant in JsonUtil.get_array(road, "points"):
			var pa: Array = p
			pts.append(Vector2(JsonUtil.to_float(pa[0]), JsonUtil.to_float(pa[1])))
		var curve: PackedVector2Array = VegetationScatter.catmull(pts, STEP)
		var near: PackedVector2Array = PackedVector2Array()
		for q: Vector2 in curve:
			if q.distance_to(centre) <= REACH:
				near.append(q)
		if near.size() < 2 * SMOOTH_SPAN + 2:
			continue
		var road_index: int = ROAD_IDS.find(JsonUtil.get_string(road, "id"))
		_lay_track(near, road_index, false, centre, field, origin, material)
		_lay_track(near, road_index, true, centre, field, origin, material)     # where a cart swerved: a fainter second pair


func _make_material() -> ShaderMaterial:
	var shader: Shader = Shader.new()
	shader.code = SHADER_CODE
	var mat: ShaderMaterial = ShaderMaterial.new()
	mat.shader = shader
	mat.render_priority = 1
	var base: ShaderMaterial = load(MUD_PATH) as ShaderMaterial
	if base != null:
		mat.set_shader_parameter(&"albedo_tex", base.get_shader_parameter(&"albedo_tex"))
	mat.set_shader_parameter(&"gauge_half", GAUGE_HALF)
	return mat


func _noise(seed_v: int, freq: float) -> FastNoiseLite:
	var n: FastNoiseLite = FastNoiseLite.new()
	n.seed = seed_v
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.frequency = freq
	return n


## One pair of wheel tracks along a road as a single ribbon. The cart line swings gently off the road line (low
## frequency only), the heading is taken over a span of points so the curvature is smooth. `doubled` makes the
## swerve pass: shifted sideways, fainter, present only where the noise says a cart wandered.
func _lay_track(line: PackedVector2Array, road_index: int, doubled: bool, centre: Vector2, field: HeightField, origin: Vector3, material: Material) -> void:
	var key: int = road_index * 2 + (1 if doubled else 0)
	var n_swing: FastNoiseLite = _noise(101 + road_index * 17, 0.045)
	var n_swerve: FastNoiseLite = _noise(211 + road_index * 17, 0.05)
	var n_pres: FastNoiseLite = _noise(307 + key * 13, 0.08)
	var n_wear: FastNoiseLite = _noise(401 + key * 13, 0.2)
	# the line sampled with its running distance, then the heading from a span either side
	var base_pts: PackedVector2Array = PackedVector2Array()
	for i: int in range(line.size()):
		var a: Vector2 = line[maxi(i - SMOOTH_SPAN, 0)]
		var b: Vector2 = line[mini(i + SMOOTH_SPAN, line.size() - 1)]
		var dir: Vector2 = (b - a).normalized()
		var perp: Vector2 = Vector2(-dir.y, dir.x)
		var s: float = float(i) * STEP
		var off: float = SWING * n_swing.get_noise_1d(s)
		if doubled:
			off += 0.55 * signf(n_swerve.get_noise_1d(s + 40.0) + 0.001) + 0.5 * n_swerve.get_noise_1d(s)
		base_pts.append(line[i] + perp * off)
	# smooth the offset line once more so a sampled kink cannot survive
	var pts: PackedVector2Array = base_pts.duplicate()
	for pass_i: int in range(2):
		var next_pts: PackedVector2Array = pts.duplicate()
		for i: int in range(1, pts.size() - 1):
			next_pts[i] = pts[i - 1] * 0.25 + pts[i] * 0.5 + pts[i + 1] * 0.25
		pts = next_pts
	var verts: PackedVector3Array = PackedVector3Array()
	var normals: PackedVector3Array = PackedVector3Array()
	var uvs: PackedVector2Array = PackedVector2Array()
	var colors: PackedColorArray = PackedColorArray()
	var indices: PackedInt32Array = PackedInt32Array()
	var run: float = 0.0
	for i: int in range(pts.size()):
		var a: Vector2 = pts[maxi(i - 1, 0)]
		var b: Vector2 = pts[mini(i + 1, pts.size() - 1)]
		var dir: Vector2 = (b - a).normalized()
		var side: Vector2 = Vector2(-dir.y, dir.x)
		if i > 0:
			run += pts[i].distance_to(pts[i - 1])
		var own: float = fposmod(float(ribbon_count) * 0.381966, 1.0)      # no two ribbons wear alike
		var s: float = float(i) * STEP
		var dist: float = pts[i].distance_to(centre)
		var far: float = 1.0 - smoothstep(TAPER_FROM, REACH, dist)
		var widen: float = 0.45 + 0.55 * smoothstep(0.0, WIDEN_R, dist)       # pale where the road widens at the crossing
		var strength: float = far * widen
		if doubled:
			strength *= smoothstep(0.05, 0.4, n_pres.get_noise_1d(s)) * 0.55
		else:
			strength *= 0.78 + 0.22 * smoothstep(-0.3, 0.3, n_wear.get_noise_1d(s))     # worn a little, never broken
		for k: int in range(COLUMNS):
			var x: float = (float(k) / float(COLUMNS - 1) * 2.0 - 1.0) * HALF_SPAN
			var w: Vector2 = pts[i] + side * x
			var dd: float = absf(absf(x) - GAUGE_HALF)
			var groove: float = 1.0 - smoothstep(0.05, 0.27, dd)
			var crown: float = 1.0 - smoothstep(GAUGE_HALF - 0.4, GAUGE_HALF - 0.12, absf(x))
			var dy: float = LIFT - SINK * groove * strength + CROWN * crown * strength
			verts.append(Vector3(w.x - origin.x, field.height_at(w.x, w.y) + dy - origin.y, w.y - origin.z))
			normals.append(Vector3.UP)
			uvs.append(Vector2(x, run))
			colors.append(Color(own, 1.0, 1.0, strength))
	for i: int in range(pts.size() - 1):
		var a0: int = i * COLUMNS
		for k: int in range(COLUMNS - 1):
			var b0: int = a0 + k
			indices.append_array([b0, b0 + COLUMNS, b0 + 1, b0 + 1, b0 + COLUMNS, b0 + COLUMNS + 1])
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh: ArrayMesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.name = "Rut%d" % ribbon_count
	mi.mesh = mesh
	mi.material_override = material
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	ribbon_count += 1
