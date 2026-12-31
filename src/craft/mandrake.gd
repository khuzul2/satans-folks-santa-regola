class_name Mandrake
extends Node3D
## The mandrake at the crossroads (game-design.md 9.2, studio/craft/plan.md 1): in the small hours it is dug out, loudly, and
## then pulled, and it screams. By day only a withered top stands. After a rite that used it, it is back the next evening.

const PROMPT_DIG: StringName = &"PROMPT_MANDRAKE_DIG"
const PROMPT_PULL: StringName = &"PROMPT_MANDRAKE_PULL"
const WITHERED_TINT: Color = Color(0.09, 0.06, 0.03, 0.6)

var plant: Node3D                          # the growing plant of the crossroads scene (shown, withered or gone)
var interactable: Interactable
var dug: bool = false

var _tuning: RiteTuning
var _height: float = 1.0
var _layer: int = 0
var _dust: StandardMaterial3D
var _look: int = -1                        # of the plant now: 0 gone, 1 withered, 2 grown
var _sound_s: float = 0.0


func _ready() -> void:
	_tuning = Rites.tuning()
	if plant != null:
		_height = plant.scale.y
		var body: CollisionObject3D = plant as CollisionObject3D
		_layer = body.collision_layer if body != null else 0
	interactable = Interactable.new()
	interactable.name = "Harvest"
	var shape: CollisionShape3D = CollisionShape3D.new()
	var ball: SphereShape3D = SphereShape3D.new()
	ball.radius = _tuning.mandrake_touch_m
	shape.shape = ball
	shape.position.y = _tuning.mandrake_touch_y_m
	interactable.add_child(shape)
	add_child(interactable)
	interactable.interacted.connect(_on_done)
	interactable.started.connect(func(_actor: Node) -> void: _sound_s = 0.0)
	interactable.progress.connect(_on_progress)
	refresh()


func _physics_process(delta: float) -> void:
	_sound_s -= delta
	refresh()


## Whether it stands in the ground at all: not while the player carries one, nor until the day after it was used.
func is_grown() -> bool:
	var back: int = Game.state.run.flags.get(Rites.MANDRAKE_FLAG, 0)
	return not Game.has_item(_tuning.mandrake_item) and Clock.day() >= back


func can_harvest() -> bool:
	return is_grown() and Rites.in_hours(Clock.now_hours())


func refresh() -> void:
	var ready_now: bool = can_harvest()
	if not ready_now:
		dug = false
	interactable.enabled = ready_now and not _rite_on()
	interactable.prompt_key = PROMPT_PULL if dug else PROMPT_DIG
	interactable.hold_time = _tuning.pull_s if dug else _tuning.dig_s
	interactable.hold_noise_radius = 0.0 if dug else _tuning.dig_noise_m
	interactable.hold_noise_interval = _tuning.dig_noise_every_s
	_show(0 if not is_grown() else (2 if ready_now else 1))


func _rite_on() -> bool:
	var circle: RiteCircle = RiteCircle.current()
	return circle != null and circle.busy()


func _show(look: int) -> void:
	if look == _look or plant == null:
		return
	_look = look
	plant.visible = look > 0
	plant.scale.y = _height * (_tuning.withered_height if look == 1 else 1.0)
	var body: CollisionObject3D = plant as CollisionObject3D
	if body != null:
		body.collision_layer = _layer if look > 0 else 0
	if _dust == null:
		_dust = StandardMaterial3D.new()
		_dust.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_dust.albedo_color = WITHERED_TINT
		_dust.roughness = 1.0
	for n: Node in plant.find_children("*", "MeshInstance3D", true, false):
		(n as MeshInstance3D).material_overlay = _dust if look == 1 else null


func _on_progress(ratio: float) -> void:
	if ratio > 0.0 and ratio < 1.0 and _sound_s <= 0.0:
		_sound_s = _tuning.dig_sound_every_s
		Audio.play_at(_tuning.dig_cue, global_position)


func _on_done(_actor: Node) -> void:
	if not dug:
		dug = true
		refresh()
		return
	dug = false
	Game.add_item(_tuning.mandrake_item, 1)
	Audio.play_at(_tuning.scream_cue, global_position + Vector3.UP * 0.3)
	Bus.noise_made.emit(global_position, _tuning.scream_noise_m, &"player")
	Bus.line_said.emit(&"", &"RITE_SAY_SCREAM")
	refresh()
