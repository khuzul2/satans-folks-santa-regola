class_name AmbushMist
extends Node3D
## The thick local mist of a night ambush (game-design.md 8.8, art-direction.md 5): a soft-edged ellipsoid of volumetric fog that
## follows the player, thickening over the last `mist_in_s` of the tell until the player sees a few metres, so that the wave comes
## out of it instead of appearing. The held light shrinks with it (PlayerLantern.range_scale). After the wave it thins over
## `mist_out_s` and frees itself. The world's own fog (the weather) is untouched: this is a FogVolume, with no hard edge (edge_fade).

const GROUP: StringName = &"ambush_mist"

var tuning: AmbushTuning
var player: Player
var strength: float = 0.0                 # 0 clear .. 1 thick
var color: Color = Color(0.62, 0.66, 0.72, 1.0)
var density_scale: float = 1.0
var emission_scale: float = 1.0

var _volume: FogVolume
var _material: FogMaterial
var _ground: FogVolume                    # P3-L: a shallow layer at the feet, twice the density: the mist pools on the ground
var _ground_material: FogMaterial
var _target: float = 0.0                  # where strength is heading
var _rate_per_s: float = 0.0              # how fast (strength per second); 0 = it is set by the caller every frame
var _dying: bool = false
var _lights: Array[Light3D] = []          # P3-L: every other light near the mist scatters in it less (a torch must not turn the mist orange)
var _light_e0: Array[float] = []
var _rescan_s: float = 0.0
var _clearings: Array[Dictionary] = []    # P3-P: a rising grave thins the mist round it and glows: {volume, light, age, hold, base_density, base_energy}

const CLEARING_FADE_S: float = 0.8
const CLEARINGS_MAX: int = 2


## A mist under `parent` that follows `p_player`.
static func make(parent: Node3D, p_player: Player, p_tuning: AmbushTuning) -> AmbushMist:
	for old: Node in parent.get_tree().get_nodes_in_group(GROUP):
		old.free()
	var m: AmbushMist = AmbushMist.new()
	m.name = "AmbushMist"
	m.tuning = p_tuning
	m.player = p_player
	parent.add_child(m)
	m.follow()
	return m


func _enter_tree() -> void:
	add_to_group(GROUP)


func _ready() -> void:
	_material = FogMaterial.new()
	_material.albedo = _albedo()
	_material.density_texture = _noise_texture()
	_material.density = 0.0
	_material.emission = _albedo() * tuning.mist_emission
	_material.edge_fade = tuning.mist_edge_fade
	_material.height_falloff = 0.0
	_volume = FogVolume.new()
	_volume.name = "Fog"
	_volume.shape = RenderingServer.FOG_VOLUME_SHAPE_ELLIPSOID
	_volume.size = Vector3(tuning.mist_radius_m * 2.0, tuning.mist_height_m * 2.0, tuning.mist_radius_m * 2.0)
	_volume.material = _material
	add_child(_volume)
	_ground_material = FogMaterial.new()
	_ground_material.albedo = _albedo()
	_ground_material.density_texture = _material.density_texture
	_ground_material.density = 0.0
	_ground_material.emission = Color(0.0, 0.0, 0.0, 1.0)
	_ground_material.edge_fade = tuning.mist_edge_fade
	_ground_material.height_falloff = 0.0
	_ground = FogVolume.new()
	_ground.name = "GroundFog"
	_ground.shape = RenderingServer.FOG_VOLUME_SHAPE_ELLIPSOID
	_ground.size = Vector3(tuning.mist_radius_m * 2.0, tuning.mist_ground_height_m * 2.0, tuning.mist_radius_m * 2.0)
	_ground.material = _ground_material
	add_child(_ground)
	set_strength(strength)


func _physics_process(delta: float) -> void:
	follow()
	_rescan_s -= delta
	if _rescan_s <= 0.0:
		_rescan_s = 0.4
		_collect_lights()
		_scatter_lights(strength)
	if _volume != null:
		_volume.rotate_y(tuning.mist_swirl_rad_s * delta)
	if _ground != null:
		_ground.rotate_y(-tuning.mist_swirl_rad_s * 0.7 * delta)
	_tick_clearings(delta)
	if _rate_per_s != 0.0:
		strength = move_toward(strength, _target, _rate_per_s * delta)
		set_strength(strength)
		if _dying and strength <= 0.0:
			queue_free()


func _exit_tree() -> void:
	for c: Dictionary in _clearings:
		_free_clearing(c)
	_clearings.clear()
	_shrink_light(0.0)
	_scatter_lights(0.0)


## The mist sits on the player, its middle at chest height.
func follow() -> void:
	if player != null and is_instance_valid(player) and player.is_inside_tree():
		global_position = player.global_position + Vector3.UP * tuning.mist_height_m * 0.4


## Sets the thickness now (0..1): the fog density, the self-light, the held light's reach.
func set_strength(s: float) -> void:
	strength = clampf(s, 0.0, 1.0)
	if _material != null:
		_material.albedo = _albedo()
		_material.density = tuning.mist_density * density_scale * strength
		_material.emission = _albedo() * (tuning.mist_emission * emission_scale * strength)
	if _ground_material != null:
		_ground_material.albedo = _albedo()
		_ground_material.density = tuning.mist_density * density_scale * tuning.mist_ground_density_x * strength
		_ground_material.emission = _albedo() * (tuning.mist_emission * emission_scale * strength / maxf(tuning.mist_ground_density_x, 1.0))   # the layer shuts the view, it does not glow twice
	if _volume != null:
		_volume.visible = strength > 0.001
	if _ground != null:
		_ground.visible = strength > 0.001
		_ground.position = Vector3.DOWN * (tuning.mist_height_m * 0.4 - tuning.mist_ground_height_m * 0.5)
	_shrink_light(strength)
	_scatter_lights(strength)


## P3-P: the mist thins in a sphere round `at` (a grave about to open) for `hold_s`, and a faint cold light of the disturbed earth shows
## what rises in it. The sphere is a FogVolume of negative density (it takes density off the mist and the ground layer; the fog cannot go
## below nothing), the light does not scatter in the fog (volumetric energy 0): it lights the body, not the air.
func add_clearing(at: Vector3, radius_m: float, hold_s: float) -> void:
	if _clearings.size() >= CLEARINGS_MAX:
		var old: Dictionary = _clearings.pop_front()
		_free_clearing(old)
	var mat: FogMaterial = FogMaterial.new()
	mat.density = 0.0
	mat.albedo = Color.BLACK
	mat.emission = Color.BLACK
	mat.edge_fade = 0.6
	mat.height_falloff = 0.0
	var vol: FogVolume = FogVolume.new()
	vol.name = "Clearing"
	vol.shape = RenderingServer.FOG_VOLUME_SHAPE_ELLIPSOID
	vol.size = Vector3(radius_m * 2.0, radius_m * 1.6, radius_m * 2.0)
	vol.material = mat
	get_parent().add_child(vol)
	vol.global_position = at + Vector3.UP * (radius_m * 0.8 - 0.4)
	var lamp: OmniLight3D = OmniLight3D.new()
	lamp.name = "GraveGlow"
	lamp.light_color = tuning.rise_glow_color
	lamp.light_energy = 0.0
	lamp.omni_range = tuning.rise_glow_range_m
	lamp.light_volumetric_fog_energy = 0.0
	lamp.shadow_enabled = false
	get_parent().add_child(lamp)
	lamp.global_position = at + Vector3.UP * 0.6
	_clearings.append({"volume": vol, "light": lamp, "age": 0.0, "hold": hold_s})


func _tick_clearings(delta: float) -> void:
	for i: int in range(_clearings.size() - 1, -1, -1):
		var c: Dictionary = _clearings[i]
		var age: float = c["age"]
		age += delta
		c["age"] = age
		var hold: float = c["hold"]
		var fade: float = minf(age / CLEARING_FADE_S, 1.0) * clampf((hold + CLEARING_FADE_S - age) / CLEARING_FADE_S, 0.0, 1.0)
		var vol: FogVolume = c["volume"]
		var lamp: OmniLight3D = c["light"]
		if not is_instance_valid(vol) or not is_instance_valid(lamp) or age >= hold + CLEARING_FADE_S:
			_free_clearing(c)
			_clearings.remove_at(i)
			continue
		var mat: FogMaterial = vol.material as FogMaterial
		mat.density = -tuning.mist_density * density_scale * tuning.rise_clear_k * strength * fade
		lamp.light_energy = tuning.rise_glow_energy * fade


func _free_clearing(c: Dictionary) -> void:
	var vol: FogVolume = c["volume"]
	var lamp: OmniLight3D = c["light"]
	if is_instance_valid(vol):
		vol.queue_free()
	if is_instance_valid(lamp):
		lamp.queue_free()


## The thickness follows `s` over `seconds` (the director calls this once at the start of the mist phase).
func thicken_to(s: float, seconds: float) -> void:
	_target = clampf(s, 0.0, 1.0)
	_rate_per_s = absf(_target - strength) / maxf(seconds, 0.01)
	_dying = false


## The wave is over: thin out over `seconds`, then free.
func thin_out(seconds: float) -> void:
	_target = 0.0
	_rate_per_s = maxf(strength, 0.01) / maxf(seconds, 0.01)
	_dying = true


## How far the player sees in it, in metres: 45 m clear; in the mist the distance where a man-shape has lost three quarters of its contrast,
## ln(4) over the extinction (density x strength x `mist_extinction_k`). P3-P: checked against the image, not the formula alone: tools/capture/mist_posts.
func visibility_m() -> float:
	var sigma: float = tuning.mist_extinction_k * tuning.mist_density * density_scale * strength
	if sigma <= 0.0001:
		return 45.0
	return minf(45.0, log(4.0) / sigma)


## Thick = it closes the view to the 6 to 8 m of the tuning (and has come all the way in).
func is_thick() -> bool:
	var v: float = visibility_m()
	return strength >= 0.95 and v <= tuning.mist_thick_max_m and v >= tuning.mist_thick_min_m


func _albedo() -> Color:
	return Color(color.r, color.g, color.b) * tuning.mist_albedo_scale


## Cloud noise for the density: rolling, never empty (a floor), seamless.
func _noise_texture() -> NoiseTexture3D:
	var n: FastNoiseLite = FastNoiseLite.new()
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.frequency = tuning.mist_noise_frequency
	n.fractal_octaves = 3
	n.seed = 7
	var g: Gradient = Gradient.new()
	g.set_color(0, Color(tuning.mist_noise_floor, tuning.mist_noise_floor, tuning.mist_noise_floor, 1.0))
	g.set_color(1, Color.WHITE)
	var t: NoiseTexture3D = NoiseTexture3D.new()
	t.width = 48
	t.height = 24
	t.depth = 48
	t.seamless = true
	t.noise = n
	t.color_ramp = g
	return t


func _shrink_light(s: float) -> void:
	if player == null or not is_instance_valid(player) or player.lantern == null:
		return
	var fog_e: float = lerpf(1.0, tuning.mist_flame_fog_energy, clampf(s * 4.0, 0.0, 1.0))
	player.lantern.range_scale = lerpf(1.0, tuning.mist_lantern_scale, s)
	if player.lantern.flame != null:
		player.lantern.flame.light_volumetric_fog_energy = fog_e
	if player.lantern.fill != null:
		player.lantern.fill.light_volumetric_fog_energy = fog_e    # the arm fill is a light too: left at 1 it fills the mist with amber
	if player.off_hand != null and player.off_hand.torch != null:
		player.off_hand.torch.range_scale = lerpf(1.0, tuning.mist_lantern_scale, s)
		if player.off_hand.torch.flame != null:
			player.off_hand.torch.flame.light_volumetric_fog_energy = fog_e


## The omni and spot lights within reach of the mist (the player's own are set by _shrink_light).
func _collect_lights() -> void:
	if not is_inside_tree():
		return
	var reach: float = tuning.mist_radius_m * 1.5
	for node: Node in get_tree().get_nodes_in_group(&"lamp"):
		var l: Light3D = node as Light3D
		if l == null or l is DirectionalLight3D or _lights.has(l):
			continue
		if l.global_position.distance_to(global_position) <= reach:
			_lights.append(l)
			_light_e0.append(l.light_volumetric_fog_energy)
	for node: Node in get_parent().find_children("*", "Light3D", true, false):
		var l: Light3D = node as Light3D
		if l == null or l is DirectionalLight3D or _lights.has(l) or l.global_position.distance_to(global_position) > reach:
			continue
		if player != null and is_instance_valid(player) and player.is_ancestor_of(l):
			continue
		_lights.append(l)
		_light_e0.append(l.light_volumetric_fog_energy)


func _scatter_lights(s: float) -> void:
	var k: float = lerpf(1.0, tuning.mist_flame_fog_energy, clampf(s * 4.0, 0.0, 1.0))
	for i: int in range(_lights.size() - 1, -1, -1):
		if not is_instance_valid(_lights[i]):
			_lights.remove_at(i)
			_light_e0.remove_at(i)
			continue
		_lights[i].light_volumetric_fog_energy = _light_e0[i] * k
