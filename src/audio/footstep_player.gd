class_name FootstepPlayer
extends Node
## One sound per footstep: a random variant for the surface under the feet (never the same file twice
## in a row), quieter crouched and louder sprinting. Connect a Player with connect_player(); the Audio
## autoload does that for every Player that enters the tree.

enum Stance { CROUCH, WALK, SPRINT }

signal step_played(cue_id: StringName, variant: int, stance: Stance)

var pool: AudioPool
var tuning: AudioTuning
var steps_played: int = 0

var _last: Dictionary[StringName, int] = {}
var _player: Player = null


func setup(p_pool: AudioPool, p_tuning: AudioTuning) -> void:
	pool = p_pool
	tuning = p_tuning


func connect_player(p: Player) -> void:
	if _player != null and is_instance_valid(_player) and _player.footstep.is_connected(_on_footstep):
		_player.footstep.disconnect(_on_footstep)
	_player = p
	p.footstep.connect(_on_footstep)


static func cue_for(surface: Enums.Surface) -> StringName:
	match surface:
		Enums.Surface.GRASS:
			return &"cue_step_grass"
		Enums.Surface.STONE:
			return &"cue_step_stone"
		Enums.Surface.WOOD:
			return &"cue_step_wood"
		Enums.Surface.WATER:
			return &"cue_step_water"
		Enums.Surface.SNOW:
			return &"cue_step_snow"
	return &"cue_step_mud"


func stance_of(p: Player) -> Stance:
	if p.crouched:
		return Stance.CROUCH
	if p.sprinting:
		return Stance.SPRINT
	return Stance.WALK


func db_for(stance: Stance) -> float:
	match stance:
		Stance.CROUCH:
			return tuning.step_db_crouch
		Stance.SPRINT:
			return tuning.step_db_sprint
	return tuning.step_db_walk


## Plays one step; returns the variant index used (-1 when the cue is missing).
func play_step(surface: Enums.Surface, position: Vector3, stance: Stance) -> int:
	var cue_id: StringName = cue_for(surface)
	var cue: AudioCue = Content.get_def(cue_id) as AudioCue
	if cue == null or cue.streams.is_empty():
		return -1
	var last: int = -1
	if _last.has(cue_id):
		last = _last[cue_id]
	var idx: int = AudioRules.pick_no_repeat(cue.streams.size(), last, Rng.stream(&"audio_steps"))
	_last[cue_id] = idx
	pool.play(cue, position, cue.streams[idx], db_for(stance))
	steps_played += 1
	step_played.emit(cue_id, idx, stance)
	return idx


func _on_footstep(position: Vector3, _radius: float, surface: Enums.Surface) -> void:
	play_step(surface, position, stance_of(_player))
