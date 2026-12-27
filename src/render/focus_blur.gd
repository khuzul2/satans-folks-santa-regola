class_name FocusBlur
extends Node
## A film camera's focus in quiet close moments: what lies behind softens, on the player's camera, far blur only
## (FocusRules, content/light/focus_blur.tres). Never near blur or auto exposure. Off on Graphics Low, at once while the
## tree is paused. The WorldEnvironmentController adds it in the running game.

const GROUP: StringName = &"focus_blur"
const ACTORS: StringName = &"combat_actor"

var controller: WorldEnvironmentController
var tuning: FocusBlurTuning
var attributes: CameraAttributesPractical = CameraAttributesPractical.new()
var amount: float = 0.0
var distance_m: float = 0.0

var _player: Player = null
var _world: MusicWorld = null
var _state: int = PlayerFsm.Id.FREE
var _state_s: float = 0.0
var _person: CombatActor = null
var _person_s: float = 0.0
var _person_m: float = FocusRules.NO_PERSON
var _danger: bool = false
var _away: bool = false
var _danger_left_s: float = 0.0
var _person_left_s: float = 0.0


func _init() -> void:
	name = "FocusBlur"
	process_mode = Node.PROCESS_MODE_ALWAYS        # to let go the moment the pause menu comes
	add_to_group(GROUP)


func _ready() -> void:
	if tuning == null:
		tuning = load(FocusBlurTuning.PATH) as FocusBlurTuning
	_world = MusicWorld.new(get_tree())


func _exit_tree() -> void:
	_reset()


func _process(delta: float) -> void:
	advance(delta)


func advance(delta: float) -> void:
	var player: Player = _world.player()
	if player != _player:
		_reset()
		_player = player
	var allowed: bool = GraphicsQuality.tuning().focus_blur[Settings.graphics_level]
	if _player == null or _player.camera == null or get_tree().paused or not allowed:
		_reset()
		return
	if _player.state_id != _state:
		_state = _player.state_id
		_state_s = 0.0
	_state_s += delta
	_scan(delta)
	var facts: FocusRules.Facts = FocusRules.Facts.new()
	facts.state = _state
	facts.state_s = _state_s
	facts.danger = _danger or _world.in_combat()
	facts.away = _away
	facts.person_m = _person_m
	facts.person_s = _person_s
	var focus: FocusRules.Focus = FocusRules.decide(facts, tuning)
	if focus.on:
		# away from the eye at once (nobody goes soft), nearer by degrees
		distance_m = focus.distance_m if amount <= 0.0 or focus.distance_m >= distance_m \
				else move_toward(distance_m, focus.distance_m, tuning.pull_in_mps * delta)
	amount = FocusRules.step_amount(amount, focus, delta, tuning)
	_apply()


func _reset() -> void:
	amount = 0.0
	_state_s = 0.0
	_person = null
	_person_s = 0.0
	_person_m = FocusRules.NO_PERSON
	_danger_left_s = 0.0
	_person_left_s = 0.0
	_apply()


## With nothing to blur the camera has no attributes at all, so exposure and cost are as before.
func _apply() -> void:
	var on: bool = amount > 0.0
	attributes.dof_blur_far_enabled = on
	if on:
		attributes.dof_blur_far_distance = distance_m
		attributes.dof_blur_far_transition = tuning.transition_m
		attributes.dof_blur_amount = amount
	if _player == null or not is_instance_valid(_player) or _player.camera == null:
		return
	if on:
		_player.camera.attributes = attributes
	elif _player.camera.attributes == attributes:
		_player.camera.attributes = null


func _scan(delta: float) -> void:
	_person_s += delta if _person != null else 0.0
	_danger_left_s -= delta
	if _danger_left_s <= 0.0:
		_danger_left_s = tuning.danger_scan_s
		_danger = _enemy_about()
		_away = Clock.is_held() or _world.dreaming() or (controller != null and controller.override_depth() > 0)
	_person_left_s -= delta
	if _person_left_s <= 0.0:
		_person_left_s = tuning.person_scan_s
		_look()


## An enemy alerted to the player, a night ambush under way, or the grey wolf standing (blur would hide it).
func _enemy_about() -> bool:
	for n: Node in get_tree().get_nodes_in_group(ACTORS):
		var a: CombatActor = n as CombatActor
		if a != null and a.is_in_group(GroupNames.HOSTILE) and a.is_alive() and not a.dormant \
				and a.perception != null and a.perception.is_alerted():
			return true
	var wave: MusicWave = _world.wave()
	if wave != null and not wave.done:
		return true
	var miclet: MicletDirector = MicletDirector.current(get_tree())
	return miclet != null and miclet.wolf != null


## The living person nearest the middle of the view, walls between ruled out by one ray.
func _look() -> void:
	var camera: Camera3D = _player.camera
	var eye: Vector3 = camera.global_position
	var forward: Vector3 = -camera.global_basis.z
	var best: CombatActor = null
	var best_deg: float = INF
	for n: Node in get_tree().get_nodes_in_group(ACTORS):
		var a: CombatActor = n as CombatActor
		if a == null or not _is_person(a):
			continue
		var kept: bool = a == _person
		var deg: float = FocusRules.view_off_deg(eye, forward, a.global_position, _height(a),
				tuning.person_keep_range_m if kept else tuning.person_range_m)
		if deg <= (tuning.person_keep_view_deg if kept else tuning.person_view_deg) and deg < best_deg:
			best = a
			best_deg = deg
	if best != null and not _clear(eye, best.global_position + Vector3.UP * best.archetype.eye_height):
		best = null
	if best != _person:
		_person = best
		_person_s = 0.0
	_person_m = FocusRules.NO_PERSON if best == null else \
			FocusRules.person_focus_m(eye, forward, best.global_position, _height(best), tuning.person_margin_m)


func _is_person(a: CombatActor) -> bool:
	return a.body == CombatActor.Body.LIVE and not a.dormant and a.is_visible_in_tree() and a.archetype != null \
			and not a.archetype.perception_beast and not a.is_in_group(GroupNames.HOSTILE)


func _height(a: CombatActor) -> float:
	return a.archetype.eye_height + tuning.head_above_eye_m


func _clear(from: Vector3, to: Vector3) -> bool:
	var q: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(from, to, Layers.WORLD | Layers.DOOR | Layers.SIGHT)
	return _player.get_world_3d().direct_space_state.intersect_ray(q).is_empty()
