class_name TalkFraming
extends Node
## A talk as a film shot (architecture.md 6.3): a slow push-in of the player's camera and a faint key light on the speaker's face
## in the dark. It follows the player's DIALOGUE state alone, so every way a talk ends lets go of both. It owns the base field of
## view (Player.base_fov); whoever scales it further (PlayerRanged, aiming) builds on that. The light is not in the lamp group:
## stealth, the shades' fear of lamps and the AI's sight do not know of it (as AmbushReveal's). Numbers: StagingTuning.

var player: Player
var tuning: StagingTuning = load(StagingTuning.PATH) as StagingTuning
var push: float = 0.0                       # 0 no talk .. 1 pushed in
var light: SpotLight3D = null

var _face: Vector3 = Vector3.INF
var _lamp: Light3D = null
var _lamp_at: Vector3 = Vector3.INF
var _lamp_color: Color
var _light_tuning: LightTuning = load(WorldEnvironmentController.TUNING_PATH) as LightTuning


func _init(p_player: Player) -> void:
	name = "TalkFraming"
	player = p_player


func fov_factor() -> float:
	return StagingRules.fov_factor(push, tuning)


## One physics frame, after the player's state.
func tick(delta: float) -> void:
	var service: TalkService = TalkService.current()
	# not in the confessional: who sits behind its lattice is not to be seen
	var talking: bool = player.state_id == PlayerFsm.Id.DIALOGUE and (service == null or not service.in_box())
	if not talking and push <= 0.0:
		return
	var face: Vector3 = service.speaker_face() if talking and service != null else Vector3.INF
	if face.is_finite():
		if not _face.is_finite():
			_take_lamp(face)
		_face = face
	push = StagingRules.step_push(push, talking, delta, tuning)
	if not player.ranged.holds_fov():
		player.camera.fov = player.base_fov()
	_light_up()
	if push <= 0.0:
		_let_go()


## The nearest lit lamp by the speaker, chosen once per talk; without one the moon.
func _take_lamp(face: Vector3) -> void:
	_lamp = null
	_lamp_at = Vector3.INF
	_lamp_color = tuning.key_moon_color
	var best: float = tuning.key_lamp_near_m
	for node: Node in player.get_tree().get_nodes_in_group(GroupNames.LAMP):
		var lamp: Light3D = node as Light3D
		if lamp == null or not lamp.is_visible_in_tree() or lamp.light_energy < tuning.key_lamp_min_energy:
			continue
		var away: float = lamp.global_position.distance_to(face)
		if away <= best:
			best = away
			_lamp = lamp
	if _lamp != null:
		_lamp_at = _lamp.global_position
		_lamp_color = _lamp.light_color


func _darkness() -> float:
	var night: float = WorldEnvironmentController.night_glow_weight(Clock.now_hours(), _light_tuning)
	return StagingRules.key_darkness(night, IndoorZone.player_is_indoors(), player.dreaming, tuning)


func _light_up() -> void:
	var energy: float = tuning.key_energy * StagingRules.ease_of(push) * _darkness() if _face.is_finite() else 0.0
	if energy <= 0.0:
		if light != null:
			light.visible = false
		return
	if light == null:
		light = SpotLight3D.new()
		light.name = "TalkKey"
		light.shadow_enabled = false
		light.light_specular = 0.0
		light.light_volumetric_fog_energy = 0.0
		light.spot_range = tuning.key_range_m
		light.spot_angle = tuning.key_cone_deg
		add_child(light)
	var dir: Vector3 = StagingRules.key_direction(_face, player.camera.global_position, _lamp_at, tuning)
	light.global_transform = Transform3D(Basis.looking_at(-dir, Vector3.UP), _face + dir * tuning.key_distance_m)
	light.light_color = _lamp_color
	light.light_energy = energy
	light.visible = true


func _let_go() -> void:
	_face = Vector3.INF
	_lamp = null
	if light != null:
		remove_child(light)
		light.queue_free()
		light = null
