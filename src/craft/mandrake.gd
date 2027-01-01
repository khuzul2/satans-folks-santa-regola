class_name Mandrake
extends Node3D
## The mandrake at the crossroads (game-design.md 9.2, studio/craft/plan.md 1): in the small hours it is dug out, loudly, and
## then pulled, and it screams. By day only a withered top stands. After a rite that used it, it is back the next evening. The forged plant has a look for
## each (tools/forge/craft/root.py): `Withered`, `Whole`, `Dug`; its earth opens under the hands of RiteWork, and where it stood the hole stays.

const PROMPT_DIG: StringName = &"PROMPT_MANDRAKE_DIG"
const PROMPT_PULL: StringName = &"PROMPT_MANDRAKE_PULL"
## Shares of the digging: the first handful, and when the shoulders come bare under the hands.
const OPENS_AT: float = 0.10
const BARE_AT: float = 0.55
const HOLE_FROM: float = 0.35                 # how small the hole begins

var plant: Node3D                          # the growing plant of the crossroads scene (shown, withered or gone)
var interactable: Interactable
var dug: bool = false

var _tuning: RiteTuning
var _layer: int = 0
var _look: int = -1                        # of the plant now: 0 gone, 1 withered, 2 grown
var _opened: float = 0.0                   # how far it is dug, 0..1, as shown
var _hole: Node3D                          # the earth of the empty place
var _sound_s: float = 0.0
var _wait_s: float = 0.0                     # until the next look, with the player far off
var _who: Player                           # whose hands are at it


func _ready() -> void:
	_tuning = Rites.tuning()
	if plant != null:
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
	interactable.started.connect(_on_started)
	interactable.progress.connect(_on_progress)
	interactable.cancelled.connect(_on_let_go)
	refresh()


func _physics_process(delta: float) -> void:
	_sound_s -= delta
	_wait_s -= delta
	if _wait_s <= 0.0 or Rites.player_near(self):
		_wait_s = _tuning.refresh_far_s
		refresh()


## Whether it stands in the ground at all: not while the player has one (carried or in their chest), not again in the night
## one was pulled, nor until the day after it was used.
func is_grown() -> bool:
	var flags: Dictionary[StringName, int] = Game.state.run.flags
	if Game.has_item(_tuning.mandrake_item) or ChestRules.stored_anywhere(_tuning.mandrake_item):
		return false
	return flags.get(Rites.HARVEST_FLAG, 0) != Clock.day() + 1 and Clock.day() >= flags.get(Rites.MANDRAKE_FLAG, 0)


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
	return RiteWork.hands_full() or (circle != null and circle.busy())


func _show(look: int) -> void:
	if plant == null:
		return
	if look != 2 or (not dug and _work() == null):
		_opened = 0.0
	elif dug:
		_opened = 1.0
	if look != _look:
		_look = look
		plant.visible = look > 0
		var body: CollisionObject3D = plant as CollisionObject3D
		if body != null:
			body.collision_layer = _layer if look > 0 else 0
	var open: bool = look == 0 or _opened >= OPENS_AT
	_part(^"Mesh/Withered", look == 1)
	_part(^"Mesh/Whole", look == 2 and _opened < BARE_AT)
	_part(^"Mesh/Whole/WholeGround", not open)
	_part(^"Mesh/Dug", look == 2 and _opened >= BARE_AT)
	if open and _hole == null:
		_hole = _make_hole()
	if _hole == null:
		return
	_hole.visible = open
	var wide: float = lerpf(HOLE_FROM, 1.0, smoothstep(OPENS_AT, 1.0, _opened)) if look > 0 else 1.0
	_hole.scale = Vector3(wide, lerpf(0.5, 1.0, wide), wide)


## A look of the plant (`Whole`, `Withered`, `Dug`) is to be seen.
func shows(look: StringName) -> bool:
	var node: Node3D = plant.get_node_or_null(NodePath("Mesh/" + String(look))) as Node3D if plant != null else null
	return node != null and plant.visible and node.visible


func _part(path: NodePath, on: bool) -> void:
	var node: Node3D = plant.get_node_or_null(path) as Node3D
	if node != null:
		node.visible = on


## The opened earth, on its own: it widens with every handful, and stays when the plant is out of it.
func _make_hole() -> Node3D:
	var ground: Node3D = plant.get_node_or_null(^"Mesh/Dug/DugGround") as Node3D
	if ground == null:
		return null
	var hole: Node3D = ground.duplicate() as Node3D
	hole.name = "Hole"
	hole.visible = false
	ground.visible = false
	add_child(hole)
	hole.global_transform = plant.global_transform
	return hole


## The hands of whoever digs, or null.
func _work() -> RiteWork:
	var work: RiteWork = RiteWork.current()
	return work if work != null and [RiteWork.Kind.DIG, RiteWork.Kind.PULL].has(work.kind) else null


func _on_started(actor: Node) -> void:
	_sound_s = 0.0
	_who = actor as Player
	if not dug:
		Rites.begin_hush()
	RiteWork.begin(_who, self, RiteWork.Kind.PULL if dug else RiteWork.Kind.DIG, global_position)


func _on_progress(ratio: float) -> void:
	if ratio <= 0.0 or ratio >= 1.0:
		return
	if _sound_s <= 0.0:
		_sound_s = _tuning.dig_sound_every_s
		Audio.play_at(_tuning.dig_cue, global_position)
	var work: RiteWork = _work()
	if work == null:
		work = RiteWork.begin(_who, self, RiteWork.Kind.PULL if dug else RiteWork.Kind.DIG, global_position)      # his hands were not free when he began
	if work != null:
		work.progress(ratio)
	if not dug:
		_opened = ratio


func _on_let_go() -> void:
	var work: RiteWork = _work()
	if work != null:
		work.over = true


func _on_done(_actor: Node) -> void:
	var work: RiteWork = _work()
	if not dug:
		dug = true
		if work != null:
			work.dug()
		refresh()
		return
	dug = false
	Game.state.run.flags[Rites.HARVEST_FLAG] = Clock.day() + 1
	Game.add_item(_tuning.mandrake_item, 1)
	Audio.play_at(_tuning.scream_cue, global_position + Vector3.UP * 0.3)
	Bus.noise_made.emit(global_position, _tuning.scream_noise_m, &"player")
	Bus.line_said.emit(&"", &"RITE_SAY_SCREAM")
	if work != null:
		work.pulled()
	refresh()
