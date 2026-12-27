class_name PlayerTemptation
extends RefCounted
## The player's hand on a temptation check (game-design.md 4). Soul owns the check, its 3 s and its outcome; this moves the needle
## (NeedleRules) and takes from the command what steers it: A, D, the stick and the mouse's sideways turn. The legs still walk.
## With the setting "single timed press" the needle swings by itself and one press of the use key decides.
## While a check runs the use key and the bandage do nothing else: no check is played in a talk or over a dressing.

const RNG_STREAM: StringName = &"temptation"

var player: Player
var tuning: NeedleTuning = load(NeedleTuning.PATH) as NeedleTuning
var active: bool = false
var single: bool = false
var needle: float = 0.0
var elapsed: float = 0.0
var _shape: Vector2 = Vector2.ZERO


func _init(owner_player: Player) -> void:
	player = owner_player


## Once per physics frame, before the command is used by anything else.
func tick(delta: float, cmd: PlayerCommand) -> void:
	if not Soul.temptation_active():
		active = false
		return
	if player.dreaming or player.wounds.dead or player.state_id == PlayerFsm.Id.DOWN:
		Soul.cancel_temptation()
		active = false
		return
	if not active:
		active = true
		single = Settings.temptation_single_press
		elapsed = 0.0
		needle = 0.0
		_shape = NeedleRules.shape(Rng.stream(RNG_STREAM).randi())
		if single:
			needle = NeedleRules.swung(0.0, _shape, tuning)
	var pressed: bool = cmd.is_pressed(InputActions.INTERACT)
	cmd.pressed.erase(InputActions.INTERACT)
	cmd.held.erase(InputActions.INTERACT)
	cmd.pressed.erase(InputActions.BANDAGE)
	cmd.held.erase(InputActions.BANDAGE)
	if single:
		if pressed and elapsed > 0.0:
			Soul.resolve_temptation(NeedleRules.inside(needle, Soul.temptation_band_width()))
		else:
			elapsed += delta
			needle = NeedleRules.swung(elapsed, _shape, tuning)
			if elapsed >= Soul.sin_tuning.temptation_duration_s:
				Soul.resolve_temptation(false)
	else:
		needle = NeedleRules.held(needle, elapsed, delta, _shape, cmd.move.x, -cmd.look.x * tuning.look_gain, tuning)
		elapsed += delta
		cmd.move.x = 0.0
		cmd.look.x = 0.0
		Soul.temptation_tick(delta, NeedleRules.inside(needle, Soul.temptation_band_width()))
	active = Soul.temptation_active()
