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
var _target: float = 0.0                  # where strength is heading
var _rate_per_s: float = 0.0              # how fast (strength per second); 0 = it is set by the caller every frame
var _dying: bool = false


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
	set_strength(strength)


func _physics_process(delta: float) -> void:
	follow()
	if _volume != null:
		_volume.rotate_y(tuning.mist_swirl_rad_s * delta)
	if _rate_per_s != 0.0:
		strength = move_toward(strength, _target, _rate_per_s * delta)
		set_strength(strength)
		if _dying and strength <= 0.0:
			queue_free()


func _exit_tree() -> void:
	_shrink_light(0.0)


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
	if _volume != null:
		_volume.visible = strength > 0.001
	_shrink_light(strength)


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


## How far the player sees in it, in metres (a straight reading of the strength: 45 m clear down to `mist_visibility_m`).
func visibility_m() -> float:
	return lerpf(45.0, tuning.mist_visibility_m, strength)


func is_thick() -> bool:
	return strength >= 0.95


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
	if player.off_hand != null and player.off_hand.torch != null:
		player.off_hand.torch.range_scale = lerpf(1.0, tuning.mist_lantern_scale, s)
		if player.off_hand.torch.flame != null:
			player.off_hand.torch.flame.light_volumetric_fog_energy = fog_e
