class_name AllSoulsCandles
extends Node3D
## LORE-5 (game-design.md 2): from 31 October to 2 November small wax candles burn on graves of the churchyard from dusk to
## dawn (content_src/world/graves.json). Glow only: no light node, nothing in the `lamp` group, so stealth, waves and shades
## know nothing of them. Rain and storm put them out. LORE-6 sets the window candles of houses with a bed for the dead with
## window_candle(); they burn and die with these.

const GROUP: StringName = &"all_souls_candles"
const CANDLE_GROUP: StringName = &"all_souls_candle"
const GRAVES_PATH: String = "res://content_src/world/graves.json"
const POIS_PATH: String = "res://content_src/world/pois.json"
const CHURCH: String = "poi_church"
const FLAME_SHADER: String = "res://shaders/candle_flame.gdshader"
const HALO_SHADER: String = "res://shaders/grave_glow.gdshader"
## Graves whose cross brings no mound of its own get one laid, except every fifth (tools/world/author_village.gd).
const OWN_MOUND: PackedStringArray = ["grave_cross_a", "grave_cross_b", "grave_cross_e"]
const MOUND_TOP_M: float = 0.09         # the mound's height a hand from the cross
const LIVE_M: float = 30.0              # nearer than this the flames move

class Flame:
	var card: MeshInstance3D
	var seed_value: float = 0.0
	var sample: FlameMotion.Sample = FlameMotion.Sample.new()

var burning: bool = false
var candle_count: int = 0

var _flames: Array[Flame] = []
var _shown: int = -1                    # members of CANDLE_GROUP the last state was written to
var _time_s: float = 0.0


## The graves' candles under `parent` (the world), at the church of content_src/world/pois.json.
static func make(parent: Node) -> AllSoulsCandles:
	var node: AllSoulsCandles = AllSoulsCandles.new()
	node.name = "AllSoulsCandles"
	parent.add_child(node)
	return node


func _ready() -> void:
	add_to_group(GROUP)
	_stand_on_graves()
	refresh()


func _process(delta: float) -> void:
	refresh()
	if burning and not FlameMotion.frozen():
		_time_s += delta
		_flicker()


## Lights or puts out every candle by the date, the hour and the weather.
func refresh() -> void:
	var want: bool = should_burn()
	var members: Array[Node] = get_tree().get_nodes_in_group(CANDLE_GROUP)
	if want == burning and members.size() == _shown:
		return
	burning = want
	_shown = members.size()
	for node: Node in members:
		(node as Node3D).visible = want


static func should_burn() -> bool:
	var state: GameState = Game.state
	if state.run.flags.has(NextRun.RUN_OVER):
		return false
	var controller: WorldEnvironmentController = WorldEnvironmentController.current()
	if controller != null and controller.override_depth() > 0:       # the Dream
		return false
	if state.time.weather == Enums.Weather.RAIN or state.time.weather == Enums.Weather.STORM:
		return false
	return ValleyCalendar.is_candle_time(ValleyCalendar.run_day_of(state), Clock.now_hours(),
			Clock.tuning.dusk_start_hour, Clock.tuning.dawn_start_hour)


## A candle in a window (LORE-6): wax, flame and halo at `at` in `parent`'s frame. It shows only while the candles burn.
static func window_candle(parent: Node3D, at: Vector3, seed_value: float = 0.0) -> Node3D:
	var t: AutumnTuning = load(AutumnTuning.PATH) as AutumnTuning
	var candle: Node3D = _candle(t, lerpf(t.candle_height_m.x, t.candle_height_m.y, 0.7), seed_value)
	candle.position = at
	candle.visible = should_burn()
	parent.add_child(candle)
	return candle


## The places of the graves' candles (world), chosen by the valley's seed. Each: x, y = the ground there, z, w = height.
static func places(world_seed: int, t: AutumnTuning, field: HeightField) -> Array[Vector4]:
	var yard: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(GRAVES_PATH))
	var church: Transform3D = _church_frame(field)
	var out: Array[Vector4] = []
	var graves: Array = JsonUtil.get_array(yard, "graves")
	for i: int in range(graves.size()):
		var grave: Dictionary = graves[i]
		if _roll(world_seed, i, 0) >= t.candle_grave_share:
			continue
		var piece: String = JsonUtil.get_string(grave, "piece")
		var turn: Basis = Basis(Vector3.UP, deg_to_rad(JsonUtil.get_float(grave, "yaw")))
		var foot: Vector3 = Vector3(JsonUtil.get_float(grave, "x"), 0.0, JsonUtil.get_float(grave, "z"))
		var mound: float = MOUND_TOP_M if OWN_MOUND.has(piece) or i % 5 != 3 else 0.0
		var side: float = -1.0 if _roll(world_seed, i, 1) < 0.5 else 1.0
		var count: int = 2 if _roll(world_seed, i, 2) < t.candle_second_share else 1
		for k: int in range(count):
			var local: Vector3 = foot + turn * Vector3(side * (0.17 + 0.1 * float(k) + 0.07 * _roll(world_seed, i, 3 + k)), 0.0,
					0.27 + 0.16 * _roll(world_seed, i, 5 + k) - 0.07 * float(k))
			var at: Vector3 = church * local
			var tall: float = lerpf(t.candle_height_m.x, t.candle_height_m.y, _roll(world_seed, i, 7 + k))
			out.append(Vector4(at.x, at.y + mound, at.z, tall))
	return out


static func _church_frame(field: HeightField) -> Transform3D:
	var root: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(POIS_PATH))
	for entry: Variant in JsonUtil.get_array(root, "pois"):
		var poi: Dictionary = entry
		if JsonUtil.get_string(poi, "id") == CHURCH:
			var x: float = JsonUtil.get_float(poi, "x")
			var z: float = JsonUtil.get_float(poi, "z")
			return Transform3D(Basis(Vector3.UP, deg_to_rad(JsonUtil.get_float(poi, "yaw"))),
					Vector3(x, field.height_at(x, z) if field != null else 0.0, z))
	return Transform3D.IDENTITY


## 0 to 1, fixed for the valley: no Rng stream is drawn from.
static func _roll(world_seed: int, grave: int, what: int) -> float:
	return float(posmod(hash([world_seed, "all_souls", grave, what]), 10000)) / 10000.0


func _stand_on_graves() -> void:
	var t: AutumnTuning = load(AutumnTuning.PATH) as AutumnTuning
	var glow: Texture2D = _pool_texture()
	var at: Array[Vector4] = places(Game.state.valley.world_seed, t, HeightField.shared())
	for i: int in range(at.size()):
		var seed_value: float = FlameMotion.seed_of("all_souls_%d" % i)
		var candle: Node3D = _candle(t, at[i].w, seed_value)
		candle.position = Vector3(at[i].x, at[i].y, at[i].z)
		candle.visible = false
		add_child(candle)
		# the faint pool on the earth, the grass and the foot of the cross: a decal that only glows
		var pool: Decal = Decal.new()
		pool.name = "Pool"
		pool.size = Vector3(t.candle_pool_radius_m * 2.0, 0.7, t.candle_pool_radius_m * 2.0)
		pool.texture_albedo = glow
		pool.texture_emission = glow
		pool.albedo_mix = 0.0
		pool.modulate = t.candle_color
		pool.emission_energy = t.candle_pool_strength
		pool.upper_fade = 1.5
		pool.lower_fade = 1.5
		pool.normal_fade = 0.2
		pool.distance_fade_enabled = true
		pool.distance_fade_begin = t.candle_far_m * 0.6
		pool.distance_fade_length = t.candle_far_m * 0.4
		candle.add_child(pool)
		var flame: Flame = Flame.new()
		flame.card = candle.get_node("Flame") as MeshInstance3D
		flame.seed_value = seed_value
		_flames.append(flame)
	candle_count = at.size()


static func _candle(t: AutumnTuning, height: float, seed_value: float) -> Node3D:
	var root: Node3D = Node3D.new()
	root.add_to_group(CANDLE_GROUP)
	var wax: MeshInstance3D = MeshInstance3D.new()
	wax.name = "Wax"
	var stick: CylinderMesh = CylinderMesh.new()
	stick.top_radius = t.candle_radius_m * 0.9
	stick.bottom_radius = t.candle_radius_m * 1.3
	stick.height = height
	stick.radial_segments = 8
	stick.rings = 1
	var tallow: StandardMaterial3D = StandardMaterial3D.new()
	tallow.albedo_color = t.candle_wax_color
	tallow.roughness = 0.6
	tallow.emission_enabled = true                  # the flame's light through the wax
	tallow.emission = t.candle_color * t.candle_wax_color
	tallow.emission_energy_multiplier = 0.12
	stick.material = tallow
	wax.mesh = stick
	wax.position.y = height * 0.5
	wax.visibility_range_end = t.candle_far_m * 0.5
	root.add_child(wax)
	var card: MeshInstance3D = MeshInstance3D.new()
	card.name = "Flame"
	var quad: QuadMesh = QuadMesh.new()
	quad.size = t.candle_flame_size_m
	quad.center_offset = Vector3(0.0, t.candle_flame_size_m.y * 0.5, 0.0)
	var fire: ShaderMaterial = ShaderMaterial.new()
	fire.shader = load(FLAME_SHADER) as Shader
	fire.set_shader_parameter(&"card_height", t.candle_flame_size_m.y)
	fire.set_shader_parameter(&"intensity", 1.6)
	quad.material = fire
	card.mesh = quad
	card.position.y = height - 0.008
	card.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	card.visibility_range_end = t.candle_far_m
	card.set_instance_shader_parameter(&"flame_phase", fposmod(seed_value, 1.0))
	root.add_child(card)
	var halo: MeshInstance3D = MeshInstance3D.new()
	halo.name = "Halo"
	var disc: QuadMesh = QuadMesh.new()
	disc.size = Vector2.ONE * t.candle_halo_size_m
	var shine: ShaderMaterial = ShaderMaterial.new()
	shine.shader = load(HALO_SHADER) as Shader
	shine.set_shader_parameter(&"glow_color", t.candle_color)
	shine.set_shader_parameter(&"strength", t.candle_halo_strength)
	shine.set_shader_parameter(&"far_m", t.candle_far_m)
	disc.material = shine
	halo.mesh = disc
	halo.position.y = height + t.candle_flame_size_m.y * 0.35
	halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(halo)
	return root


static func _pool_texture() -> Texture2D:
	var fade: Gradient = Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.25, 0.6, 1.0])
	# a decal's glow reads the colour, not the alpha: both fall away, or its square box shows
	fade.colors = PackedColorArray([Color(1, 1, 1, 1), Color(0.45, 0.45, 0.45, 0.45), Color(0.08, 0.08, 0.08, 0.08), Color(0, 0, 0, 0)])
	var tex: GradientTexture2D = GradientTexture2D.new()
	tex.gradient = fade
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	tex.width = 64
	tex.height = 64
	return tex


func _flicker() -> void:
	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera == null:
		return
	var here: Vector3 = camera.global_position
	for f: Flame in _flames:
		if f.card.global_position.distance_squared_to(here) > LIVE_M * LIVE_M:
			continue
		var s: FlameMotion.Sample = FlameMotion.sample(_time_s, f.seed_value, FlameMotion.Kind.CANDLE, f.sample)
		f.card.set_instance_shader_parameter(&"flame_lean", FlameMotion.pulled_lean(f.card.global_position, s.lean))
		f.card.set_instance_shader_parameter(&"flame_stretch", s.height)
