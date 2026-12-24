class_name HideFrames
extends Node3D
## The raw hides in the square (MOOD-8): its children hide_1 .. hide_7 stand on fixed places, and as many of them show as the Shadow
## asks for. A new one is put up between nightfall and first light, out of the player's sight; the number that hangs is kept in the run's flags, so a
## loaded game shows the same hides. Tuning: content/world/hide_frames.tres.

const TUNING_PATH: String = "res://content/world/hide_frames.tres"
const HIDE_MATERIAL: String = "res://assets/forged/materials/mat_hide.tres"
## Run flag: the number of hides that hang (absent = none was added since the run started).
const FLAG: StringName = &"square_hides"

var tuning: HideFramesTuning
var _frames: Array[Node3D] = []
var _shown: int = -1
var _left: float = 0.0


func _ready() -> void:
	tuning = load(TUNING_PATH) as HideFramesTuning
	for child: Node in get_children():
		if child is Node3D:
			_frames.append(child as Node3D)
	Bus.shadow_changed.connect(_on_shadow_changed)
	refresh()
	_keep_red(Soul.shadow())


func _process(delta: float) -> void:
	_left -= delta
	if _left > 0.0:
		return
	_left = tuning.check_s
	step()


func shown() -> int:
	return _shown


## Shows what the run says, at once (a loaded game, a new world).
func refresh() -> void:
	var run: RunState = Game.state.run
	var count: int = tuning.count_for(run.shadow_start)
	if run.flags.has(FLAG):
		count = run.flags[FLAG]
	_show(count)


## One look: puts up what is due where nobody sees it.
func step() -> void:
	var run: RunState = Game.state.run
	if run.flags.has(FLAG) and run.flags[FLAG] != _shown:       # another run was loaded
		refresh()
	var due: int = tuning.count_for(Soul.shadow())
	var hour: Enums.Phase = Clock.phase()
	# dawn too: whoever sleeps the night through wakes at first light, and the skins hang
	if due <= _shown or (hour != Enums.Phase.NIGHT and hour != Enums.Phase.DAWN):
		return
	while _shown < due and not _in_sight(_frames[_shown].global_position):
		run.flags[FLAG] = _shown + 1
		_show(_shown + 1)


func _show(count: int) -> void:
	_shown = clampi(count, 0, _frames.size())
	for i: int in range(_frames.size()):
		var on: bool = i < _shown
		_frames[i].visible = on
		for node: Node in _frames[i].find_children("*", "CollisionShape3D", true, false):
			(node as CollisionShape3D).set_deferred(&"disabled", not on)


func _in_sight(at: Vector3) -> bool:
	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera == null:
		return false
	var away: float = camera.global_position.distance_to(at)
	if away < tuning.near_m:
		return true
	if away > tuning.far_m:
		return false
	for side: float in [-tuning.margin_m, 0.0, tuning.margin_m]:
		for up: float in [0.0, tuning.margin_m, 2.0 * tuning.margin_m]:
			if camera.is_position_in_frustum(at + camera.global_basis.x * side + Vector3(0.0, up, 0.0)):
				return true
	return false


## From now on the run remembers what hangs: the Shadow level alone no longer tells it.
func _on_shadow_changed(_old_level: int, new_level: int) -> void:
	Game.state.run.flags[FLAG] = _shown
	_keep_red(new_level)


## The world pales from Shadow 4 on (master_world.gdshader, `sat`): the hides get back what it takes, else their red falls under what
## the colour grade keeps and they turn brown just when most of them hang.
static func red_kept(level: int) -> float:
	return 1.0 / (1.0 - 0.1 * clampf(level - 3.0, 0.0, 3.0))


func _keep_red(level: int) -> void:
	(load(HIDE_MATERIAL) as ShaderMaterial).set_shader_parameter(&"saturation", red_kept(level))

