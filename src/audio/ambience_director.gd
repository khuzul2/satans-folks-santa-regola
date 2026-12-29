class_name AmbienceDirector
extends Node
## Ambience beds and the Shadow drone (art-direction.md 11, game-design.md 2 and 7). Listens to the clock
## phase, the weather and the Shadow, asks AudioRules for target levels and fades every layer toward its
## target in dB (a crossfade). `set_indoors()` swaps rain on the ground for rain on the roof and muffles
## the outdoor beds. Accents (crows by day, a far dog at night) are placed around the listener.
## A layer is one looping AudioStreamPlayer made the first time it is needed and stopped when silent.

class Layer:
	var id: StringName
	var player: AudioStreamPlayer
	var db: float                # level while present; follows target_db at fade_db_per_s (weather and roof changes)
	var target_db: float
	var presence: float          # 0..1: faded in or out over crossfade_s, equal-power (sin) so two layers sum steady


var tuning: AudioTuning
var pool: AudioPool
var indoors: bool = false
var phase: Enums.Phase = Enums.Phase.DAY
var weather: Enums.Weather = Enums.Weather.CLEAR
var shadow: int = 1
var accents_played: int = 0
var last_accent: StringName = &""
var shadow_strokes: int = 0
var dreaming: bool = false            # in the church Dream or the dream village: no bed, no drone, no accent
var drone_stems: bool = true          # false while the music's Shadow bed plays (the sub rumble stays)
var quiet_dogs: bool = false          # no dog accent while the hunt in the sky passes (SkyHunt)
var near_dog_s: float = 0.0           # ...nor for this long after a dog of the village barked (VillageDogs)

var _layers: Dictionary[StringName, Layer] = {}
var _accent_left: float = 0.0
var _stroke_player: AudioStreamPlayer = null
var _world: MusicWorld = null


func setup(p_tuning: AudioTuning, p_pool: AudioPool) -> void:
	tuning = p_tuning
	pool = p_pool


func _ready() -> void:
	Bus.phase_changed.connect(_on_phase)
	Bus.weather_changed.connect(_on_weather)
	Bus.shadow_changed.connect(_on_shadow)
	_world = MusicWorld.new(get_tree())
	_stroke_player = AudioStreamPlayer.new()
	_stroke_player.name = "ShadowStroke"
	add_child(_stroke_player)
	_accent_left = _roll_accent()
	refresh()


func _process(delta: float) -> void:
	advance(delta)


func set_indoors(value: bool) -> void:
	if value == indoors:
		return
	indoors = value
	refresh()


## The composer's Shadow layers replace the synthesised drone (MusicDirector), or give it back.
func set_drone_stems(value: bool) -> void:
	drone_stems = value
	refresh()


## Re-reads the clock, the weather and the Shadow and sets every layer's target.
func refresh() -> void:
	phase = Clock.phase()
	weather = Game.state.time.weather
	shadow = Soul.shadow()
	_apply_targets()


func _apply_targets() -> void:
	var targets: Dictionary[StringName, float] = AudioRules.bed_targets(tuning, phase, weather, indoors)
	targets.merge(AudioRules.drone_targets(tuning, shadow))
	if not drone_stems:
		for i: int in range(1, tuning.max_shadow + 1):
			targets[AudioRules.drone_id(i)] = tuning.silent_db
	if dreaming:
		for id: StringName in targets:
			targets[id] = tuning.silent_db
	for id: StringName in targets:
		var layer: Layer = null
		if _layers.has(id):
			layer = _layers[id]
		else:
			if targets[id] <= tuning.silent_db + 0.5:
				continue
			layer = _make_layer(id)
			if layer == null:
				continue
		layer.target_db = targets[id]
	for id: StringName in _layers:
		if not targets.has(id):
			_layers[id].target_db = tuning.silent_db


func _make_layer(id: StringName) -> Layer:
	var cue: AudioCue = Content.get_def(id) as AudioCue
	if cue == null or cue.streams.is_empty():
		return null
	var layer: Layer = Layer.new()
	layer.id = id
	layer.db = tuning.silent_db
	layer.target_db = tuning.silent_db
	layer.presence = 0.0
	layer.player = AudioStreamPlayer.new()
	layer.player.name = String(id)
	layer.player.stream = cue.streams[0]
	layer.player.bus = cue.bus
	layer.player.volume_db = tuning.silent_db
	add_child(layer.player)
	_layers[id] = layer
	return layer


## Moves every layer toward its target by `delta` seconds; places accents. Layers fade in and out by
## `presence` (an equal-power crossfade of crossfade_s seconds); a level change of a present layer (rain
## starts, you step indoors) glides at fade_db_per_s.
func advance(delta: float) -> void:
	if _world != null and _world.dreaming() != dreaming:
		dreaming = not dreaming
		_apply_targets()
	var rate: float = delta / tuning.crossfade_s
	for id: StringName in _layers:
		var layer: Layer = _layers[id]
		var wanted: bool = layer.target_db > tuning.silent_db + 0.5
		if wanted:
			if layer.presence <= 0.0:
				layer.db = layer.target_db
			else:
				layer.db = move_toward(layer.db, layer.target_db, tuning.fade_db_per_s * delta)
		layer.presence = move_toward(layer.presence, 1.0 if wanted else 0.0, rate)
		if layer.presence > 0.0:
			layer.player.volume_db = layer.db + linear_to_db(sin(layer.presence * PI * 0.5))
			if not layer.player.playing:
				layer.player.play(_start_offset(layer))
		elif layer.player.playing:
			layer.player.stop()
	near_dog_s = maxf(near_dog_s - delta, 0.0)
	_accent_left -= delta
	if _accent_left <= 0.0:
		_accent_left = _roll_accent()
		if not dreaming:
			_play_accent()


## A random start point so beds do not all start at zero (deterministic through the Rng stream).
func _start_offset(layer: Layer) -> float:
	var length: float = layer.player.stream.get_length()
	return Rng.stream(&"audio_ambience").randf_range(0.0, length)


## Layers whose target is audible, sorted (what the director intends to play).
func active_layers() -> Array[StringName]:
	var out: Array[StringName] = []
	for id: StringName in _layers:
		if _layers[id].target_db > tuning.silent_db + 0.5:
			out.append(id)
	out.sort_custom(func(a: StringName, b: StringName) -> bool: return String(a) < String(b))      # by name: StringName's own order is where it happens to lie in memory
	return out


func target_db(id: StringName) -> float:
	if _layers.has(id):
		return _layers[id].target_db
	return tuning.silent_db


func current_db(id: StringName) -> float:
	if _layers.has(id) and _layers[id].presence > 0.0:
		return _layers[id].db + linear_to_db(sin(_layers[id].presence * PI * 0.5))
	return tuning.silent_db


func is_playing(id: StringName) -> bool:
	return _layers.has(id) and _layers[id].player.playing


func _roll_accent() -> float:
	var range_s: Vector2 = tuning.dog_interval_s if phase == Enums.Phase.NIGHT else tuning.crow_interval_s
	return Rng.stream(&"audio_ambience").randf_range(range_s.x, range_s.y)


func _play_accent() -> void:
	var id: StringName = AudioRules.accent_cue(phase, weather, indoors)
	if id == &"":
		return
	var cue: AudioCue = Content.get_def(id) as AudioCue
	var cam: Camera3D = get_viewport().get_camera_3d()
	if cue == null or cam == null:
		return
	var rng: RandomNumberGenerator = Rng.stream(&"audio_ambience")
	var ang: float = rng.randf_range(0.0, TAU)
	var dist: float = rng.randf_range(tuning.accent_distance_m.x, tuning.accent_distance_m.y)
	var pos: Vector3 = cam.global_position + Vector3(cos(ang) * dist, 6.0, sin(ang) * dist)
	if (quiet_dogs or near_dog_s > 0.0) and id == AudioRules.DOG:
		return
	pool.play(cue, pos)
	accents_played += 1
	last_accent = id


func _on_phase(_p: Enums.Phase) -> void:
	refresh()


func _on_weather(_w: Enums.Weather) -> void:
	refresh()


func _on_shadow(old_level: int, new_level: int) -> void:
	refresh()
	if new_level > old_level:
		var cue: AudioCue = Content.get_def(&"cue_bell_shadow") as AudioCue
		if cue != null and not cue.streams.is_empty():
			_stroke_player.stream = cue.streams[0]
			_stroke_player.bus = cue.bus
			_stroke_player.volume_db = cue.volume_db
			_stroke_player.play()
		shadow_strokes += 1
