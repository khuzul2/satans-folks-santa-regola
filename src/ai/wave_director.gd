class_name WaveDirector
extends Node
## A night ambush (game-design.md 8.8; M2-18, P2-D): a tell (sound, its visual twin and a subtitle line; over its last 10 s a thick mist
## closes in round the player), then a seeded wave of fodder and elites in 2 or 3 bursts out of the mist, at most `alive_max` alive at once.
## Four kinds (AmbushType in content/rules/ambush_tuning.tres): the Struck (moaning), Red Eyes in the Night, the Brigands, the Revived.
## It spawns everything under `arena` (so "Clear the yard" frees it), counts what the fight does (peaks for the bot and the tests)
## and puts the weather back when it is over or when it is freed; the mist thins over 15 s after the last one. Seeded by the `ambush`
## random stream, so one seed is one wave.

signal tell_started
signal burst_spawned(index: int, actors: Array[CombatActor])
signal cleared

enum Phase { IDLE, TELL, BURSTS, FIGHT, DONE }

const GROUP: StringName = &"wave_director"
const SUBTITLE_LAYER: int = 9
const SUBTITLE_SIZE: int = 30
const SUBTITLE_COLOR: Color = Color(0.86, 0.82, 0.72, 0.95)
const SPOT_TRIES: int = 80
const GATE_TRIES: int = 120
const GATE_MIN_SEPARATION_RAD: float = 0.7
const GROUND_TOP_M: float = 0.25
const RAY_TOP_M: float = 6.0
const RAY_BOTTOM_M: float = -1.0
const LAMP_MARGIN_M: float = 2.0
const ROUTED_WAIT_S: float = 2.0            # everyone left has run: the wave is over after this long
const TYPE_STRUCK: StringName = &"struck"
const TYPE_RED_EYES: StringName = &"red_eyes"
const TYPE_BRIGANDS: StringName = &"brigands"
const TYPE_REVIVED: StringName = &"revived"
const TYPE_STRAW: StringName = &"straw"             # P3-F
const TYPE_PENITENTS: StringName = &"penitents"
const TYPE_MOB: StringName = &"mob"
const TYPE_SISTERS: StringName = &"sisters"
const TYPES: Array[StringName] = [TYPE_STRUCK, TYPE_RED_EYES, TYPE_BRIGANDS, TYPE_REVIVED, TYPE_STRAW, TYPE_PENITENTS, TYPE_MOB, TYPE_SISTERS]

var tuning: AmbushTuning
var type: AmbushType
var mist: AmbushMist
var tell: AmbushTell
var controller: WaveController = WaveController.new()    # P3-F: the perk of the type (straw, penitents, mob, sisters)
var arena: Node3D
var player: Player
var phase: Phase = Phase.IDLE
var actors: Array[CombatActor] = []        # every wave actor spawned so far (the yard controller's fight list)
var fodder_planned: int = 0
var elites_planned: int = 0
var bursts_planned: int = 0
var tell_scale: float = 1.0                # the bot plays the tell at a fraction of its length
var subtitle_host: Node = null             # where the subtitle line is drawn; the tree root when null (a capture passes its viewport)
var time_s: float = 0.0                    # since begin()
var fight_time_s: float = 0.0              # since the first burst
var peak_alive: int = 0
var peak_fodder_attackers: int = 0
var peak_elite_attackers: int = 0
var spawned_fodder: int = 0
var spawned_elites: int = 0
var kills: int = 0
var subtitle_log: Array[StringName] = []
var moans_played: int = 0
var escaped: int = 0                       # brigands that ran off into the dark
var sound_log: Array[StringName] = []      # cue ids of the tell, in order

var type_id: StringName = TYPE_STRUCK
var _rng: RandomNumberGenerator
var _tell_left_s: float = 0.0
var _tell_total_s: float = 1.0
var _routed_wait_s: float = 0.0
var _stranded: Dictionary[int, float] = {}   # actor instance id -> seconds it has stood near the player behind a wall
var _stranded_from: Dictionary[int, float] = {}   # ...and how far from the player it was when that window began
var stranded_moved: int = 0                  # bodies brought round again (a nook, the back of the platform)
var _subtitle_two_done: bool = false
var _burst_fodder: Array[int] = []
var _burst_elites: Array[int] = []
var _burst_at_s: Array[float] = []
var _gates: Array[Vector3] = []
var _next_burst: int = 0
var _backlog_fodder: int = 0
var _backlog_elites: int = 0
var _fog_on: bool = false
var _fade_saved_s: float = -1.0
var _weather_before: Enums.Weather = Enums.Weather.CLEAR
var _subtitle_layer: CanvasLayer
var _subtitle: Label
var _subtitle_left_s: float = 0.0


## A wave under `arena` against `p`. `scale_tell`: 1 = the tuned length; a bot passes a small number.
static func start(p_arena: Node3D, p_player: Player, scale_tell: float = 1.0, type_id: StringName = TYPE_STRUCK) -> WaveDirector:
	for old: Node in p_arena.get_tree().get_nodes_in_group(GROUP):
		old.queue_free()
	var d: WaveDirector = WaveDirector.new()
	d.name = "WaveDirector"
	d.tell_scale = scale_tell
	d.type_id = type_id
	p_arena.add_child(d)
	d.begin(p_arena, p_player)
	return d


func _enter_tree() -> void:
	add_to_group(GROUP)


func _exit_tree() -> void:
	_set_fog(false)
	if tell != null:
		tell.cleanup()
	controller.finish()
	if phase != Phase.DONE and mist != null and is_instance_valid(mist):
		mist.queue_free()                  # freed before it was over (Clear the yard): the mist goes with it
	if is_instance_valid(_subtitle_layer):
		_subtitle_layer.queue_free()


## Plans the wave from the random stream (counts, bursts, gates) and starts the tell.
func begin(p_arena: Node3D, p_player: Player) -> void:
	arena = p_arena
	player = p_player
	tuning = AmbushTuning.load_default()
	type = tuning.type_def(type_id)
	_rng = Rng.stream(&"ambush")
	elites_planned = _rng.randi_range(_i(type.elite_min, tuning.elite_min), _i(type.elite_max, tuning.elite_max))
	bursts_planned = _rng.randi_range(_i(type.bursts_min, tuning.bursts_min), _i(type.bursts_max, tuning.bursts_max))
	_plan_bursts()
	_gates = _pick_gates(bursts_planned)
	_tell_total_s = maxf(_f(type.tell_s, tuning.tell_s) * tell_scale, 0.01)
	_tell_left_s = _tell_total_s
	phase = Phase.TELL
	mist = AmbushMist.make(arena, player, tuning)
	mist.color = type.mist_color
	mist.density_scale = _f(type.mist_density, tuning.mist_density) / maxf(tuning.mist_density, 0.001)
	mist.emission_scale = _f(type.mist_emission, tuning.mist_emission) / maxf(tuning.mist_emission, 0.001)
	tell = AmbushTell.create(type.tell)
	tell.begin(self, type)
	controller = WaveController.create(type.controller)
	controller.begin(self)
	_set_fog(true)
	_say(type.subtitle_open)
	tell_started.emit()


func _i(own: int, base: int) -> int:
	return own if own >= 0 else base


func _f(own: float, base: float) -> float:
	return own if own >= 0.0 else base


func rng() -> RandomNumberGenerator:
	return _rng


func alive_cap() -> int:
	return _i(type.alive_max, tuning.alive_max)


## Spots for the visual twins of the tell, far from the player and in the dark (the gates first, then more of the same kind).
func mark_spots(count: int) -> Array[Vector3]:
	var out: Array[Vector3] = []
	if count <= 0:
		return out
	out.append_array(_pick_gates(count))
	for i: int in range(mini(_gates.size(), out.size())):
		out[i] = _gates[i]
	return out


## One sound of the tell: the cue at `at`, `extra_db` louder, with the attenuation unit set to `unit_m` (0 = the pool's own) so that it carries.
func play_tell(cue_id: StringName, at: Vector3, extra_db: float = 0.0, unit_m: float = 0.0) -> AudioStreamPlayer3D:
	sound_log.append(cue_id)
	if cue_id == type.tell_cue:
		moans_played += 1
	var cue: AudioCue = Content.get_def(AudioRules.cue_id(cue_id)) as AudioCue
	if cue == null or Audio.pool == null:
		return null
	var p: AudioStreamPlayer3D = Audio.pool.play(cue, at, null, extra_db)
	if p != null:
		if unit_m > 0.0:
			p.unit_size = unit_m
		p.pitch_scale *= tuning.tell_moan_pitch
	return p


func is_done() -> bool:
	return phase == Phase.DONE


## Alive and not yet run off: what a wave still has to beat. Brigands that broke and ran count as beaten.
func unresolved_count() -> int:
	var n: int = 0
	for a: CombatActor in actors:
		if is_instance_valid(a) and a.is_alive() and not a.is_routed():
			n += 1
	return n


func alive_count() -> int:
	var n: int = 0
	for a: CombatActor in actors:
		if is_instance_valid(a) and a.is_alive():
			n += 1
	return n


func fodder_alive() -> int:
	var n: int = 0
	for a: CombatActor in actors:
		if is_instance_valid(a) and a.is_alive() and a.is_fodder():
			n += 1
	return n


## The burst gates (where the bursts will come in), for tests and captures.
func gates() -> Array[Vector3]:
	return _gates


## Two bursts of 6 to 8 close together, then the stragglers; the elite comes in the second burst, so that the horde is read before its captain.
func _plan_bursts() -> void:
	_burst_fodder.clear()
	_burst_elites.clear()
	_burst_at_s.clear()
	var at: float = 0.0
	var total: int = 0
	for i: int in range(bursts_planned):
		var n: int
		if i < bursts_planned - 1 or bursts_planned < 2:
			n = _rng.randi_range(_i(type.burst_fodder_min, tuning.burst_fodder_min), _i(type.burst_fodder_max, tuning.burst_fodder_max))
		else:
			n = _rng.randi_range(_i(type.straggler_min, tuning.straggler_min), _i(type.straggler_max, tuning.straggler_max))
		if i == 1:
			at += _rng.randf_range(_f(type.burst_gap_min_s, tuning.burst_gap_min_s), _f(type.burst_gap_max_s, tuning.burst_gap_max_s))
		elif i >= 2:
			at += _f(type.straggler_delay_s, tuning.straggler_delay_s)
		_burst_fodder.append(n)
		_burst_elites.append(0)
		_burst_at_s.append(at)
		total += n
	fodder_planned = total
	for e: int in range(elites_planned):
		_burst_elites[mini(type.elite_burst, bursts_planned - 1)] += 1


func _physics_process(delta: float) -> void:
	time_s += delta
	_tick_subtitle(delta)
	match phase:
		Phase.TELL:
			_tick_tell(delta)
		Phase.BURSTS:
			fight_time_s += delta
			_tick_bursts()
			controller.tick(delta)
			_sample()
		Phase.FIGHT:
			fight_time_s += delta
			controller.tick(delta)
			_sample()
			_rescue_stranded(delta)
			if alive_count() == 0:
				_finish()
			elif unresolved_count() == 0:
				_routed_wait_s += delta
				if _routed_wait_s >= ROUTED_WAIT_S:
					_finish()
			else:
				_routed_wait_s = 0.0


## A body that has had a wall between it and the player for `stranded_s` without getting `stranded_progress_m` nearer (the yard's nook has a
## gap too narrow to walk through) comes in again from a gate that is open to the player: a wave must be finishable.
func _rescue_stranded(delta: float) -> void:
	var space: PhysicsDirectSpaceState3D = arena.get_world_3d().direct_space_state
	for a: CombatActor in actors:
		if not is_instance_valid(a) or not a.is_alive() or a.is_routed():
			continue
		var id: int = a.get_instance_id()
		var d: float = a.global_position.distance_to(player.global_position)
		if _open_to(space, a.global_position, player.global_position):
			_stranded.erase(id)
			_stranded_from.erase(id)
			continue
		if not _stranded.has(id):
			_stranded[id] = 0.0
			_stranded_from[id] = d
		_stranded[id] += delta
		if _stranded[id] < tuning.stranded_s:
			continue
		if d > _stranded_from[id] - tuning.stranded_progress_m:
			var gates: Array[Vector3] = _pick_gates(1)
			a.global_position = gates[0]
			a.velocity = Vector3.ZERO
			stranded_moved += 1
		_stranded[id] = 0.0
		_stranded_from[id] = d


func _tick_tell(delta: float) -> void:
	_tell_left_s -= delta
	var progress: float = clampf(1.0 - _tell_left_s / _tell_total_s, 0.0, 1.0)
	tell.tick(delta, progress)
	# The mist closes in over the last `mist_in_s` of the tell (a share of it, for a tell the bot plays short).
	var mist_share: float = clampf(tuning.mist_in_s * tell_scale / _tell_total_s, 0.05, 1.0)
	mist.set_strength(clampf((progress - (1.0 - mist_share)) / mist_share, 0.0, 1.0))
	if progress > 0.6 and not _subtitle_two_done:
		_subtitle_two_done = true
		_say(type.subtitle_close)
	if _tell_left_s <= 0.0:
		mist.set_strength(1.0)
		tell.finish()
		phase = Phase.BURSTS
		_next_burst = 0
		fight_time_s = 0.0


func _tick_bursts() -> void:
	while _next_burst < bursts_planned and fight_time_s >= _burst_at_s[_next_burst]:
		_spawn_burst(_next_burst)
		_next_burst += 1
	if _next_burst >= bursts_planned:
		if _backlog_fodder > 0 or _backlog_elites > 0:
			_spawn_backlog()
		else:
			phase = Phase.FIGHT


## Fodder and elites of burst `index`; what the cap of `alive_max` does not allow waits for the next free places.
func _spawn_burst(index: int, planned: bool = true) -> void:
	var gate: Vector3 = _gates[index] if index < _gates.size() else _gates[_gates.size() - 1]
	var made: Array[CombatActor] = []
	var want_f: int = (_burst_fodder[index] if planned else 0) + _backlog_fodder
	var want_e: int = (_burst_elites[index] if planned else 0) + _backlog_elites
	var room: int = alive_cap() - alive_count()
	var n_e: int = mini(want_e, maxi(room, 0))
	var n_f: int = mini(want_f, maxi(room - n_e, 0))
	_backlog_fodder = want_f - n_f
	_backlog_elites = want_e - n_e
	var spots: Array[Vector3] = _cluster(gate, n_f + n_e)
	var i: int = 0
	for e: int in range(n_e):
		var a: CombatActor = _spawn(type.elite_actor, spots[i])
		i += 1
		if a != null:
			made.append(a)
			spawned_elites += 1
	for f: int in range(n_f):
		var b: CombatActor = _spawn(type.fodder_actor, spots[i])
		i += 1
		if b != null:
			made.append(b)
			spawned_fodder += 1
	burst_spawned.emit(index, made)


func _spawn_backlog() -> void:
	if alive_count() >= alive_cap():
		return
	_spawn_burst(bursts_planned - 1, false)


func _spawn(actor_id: StringName, where: Vector3) -> CombatActor:
	var a: CombatActor = EnemySpawner.spawn(arena, actor_id, where, true, player.global_position)
	if a != null:
		a.in_wave = true
		actors.append(a)
		a.died.connect(func(who: CombatActor, _info: HitInfo) -> void:
			kills += 1
			controller.on_died(who))
		a.reacted.connect(func(kind: StringName) -> void:
			if kind == &"escaped":
				escaped += 1)
		if type.rises:
			a.begin_rise(tuning.rise_s)
		controller.on_spawn(a)
	return a


func _sample() -> void:
	var f: int = 0
	var e: int = 0
	var alive: int = 0
	for a: CombatActor in actors:
		if not is_instance_valid(a) or not a.is_alive():
			continue
		alive += 1
		if a.brain != null and a.brain.is_attacking():
			if a.is_fodder():
				f += 1
			else:
				e += 1
	peak_alive = maxi(peak_alive, alive)
	peak_fodder_attackers = maxi(peak_fodder_attackers, f)
	peak_elite_attackers = maxi(peak_elite_attackers, e)


func _finish() -> void:
	phase = Phase.DONE
	for a: CombatActor in actors:
		if is_instance_valid(a) and a.is_alive() and a.is_routed():
			escaped += 1
			a.queue_free()                    # the men that ran are gone into the dark
	if tell != null:
		tell.cleanup()
	controller.finish()
	if mist != null and is_instance_valid(mist):
		mist.thin_out(tuning.mist_out_s)
	_set_fog(false)
	cleared.emit()


# --- where --------------------------------------------------------------------------------------------------------------

## Spots on the yard's perimeter, as far from the player as the yard allows (25 to 40 m when it has room), not under a lamp,
## spread round the player.
func _pick_gates(count: int) -> Array[Vector3]:
	var cands: Array[Vector3] = []
	var space: PhysicsDirectSpaceState3D = arena.get_world_3d().direct_space_state
	var centre: Vector3 = player.global_position
	for i: int in range(GATE_TRIES):
		var p: Vector3 = _perimeter_point(_rng.randf())
		var ground: Vector3 = ground_at(space, p)
		if ground == Vector3.INF or _lit(ground) or not _open_to(space, ground, centre):
			continue
		cands.append(ground)
	var far: Array[Vector3] = _within(cands, centre, tuning.spawn_min_m, tuning.spawn_max_m)
	if far.size() < count:
		far = _within(cands, centre, tuning.spawn_fallback_min_m, INF)
	if far.is_empty():
		far = cands
	if far.is_empty():
		far.append(centre + Vector3(0.0, 0.05, -tuning.spawn_fallback_min_m))
	var chosen: Array[Vector3] = []
	for c: Vector3 in far:
		if chosen.size() >= count:
			break
		var apart: bool = true
		for o: Vector3 in chosen:
			if absf(angle_difference(atan2(c.x - centre.x, c.z - centre.z), atan2(o.x - centre.x, o.z - centre.z))) < GATE_MIN_SEPARATION_RAD:
				apart = false
		if apart:
			chosen.append(c)
	for c: Vector3 in far:
		if chosen.size() >= count:
			break
		if not chosen.has(c):
			chosen.append(c)
	while chosen.size() < count:
		chosen.append(chosen[chosen.size() - 1])
	return chosen


## No wall or crate between `from` and `to` at knee height: a gate in a walled nook, or behind the platform, would hold the horde in.
func _open_to(space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3) -> bool:
	var q: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(from + Vector3.UP * 0.5, Vector3(to.x, from.y + 0.5, to.z), Layers.WORLD)
	return space.intersect_ray(q).is_empty()


func _within(cands: Array[Vector3], centre: Vector3, lo: float, hi: float) -> Array[Vector3]:
	var out: Array[Vector3] = []
	for c: Vector3 in cands:
		var d: float = Vector2(c.x - centre.x, c.z - centre.z).length()
		if d >= lo and d <= hi:
			out.append(c)
	return out


## A point of the yard's edge (inset), `u` 0..1 once round.
func _perimeter_point(u: float) -> Vector3:
	var x0: float = tuning.yard_min_x + tuning.edge_inset_m
	var x1: float = tuning.yard_max_x - tuning.edge_inset_m
	var z0: float = tuning.yard_min_z + tuning.edge_inset_m
	var z1: float = tuning.yard_max_z - tuning.edge_inset_m
	var w: float = x1 - x0
	var h: float = z1 - z0
	var s: float = u * 2.0 * (w + h)
	if s < w:
		return Vector3(x0 + s, 0.0, z0)
	s -= w
	if s < h:
		return Vector3(x1, 0.0, z0 + s)
	s -= h
	if s < w:
		return Vector3(x1 - s, 0.0, z1)
	s -= w
	return Vector3(x0, 0.0, z1 - s)


## `count` spots round `gate`, on bare ground, `cluster_gap_m` apart, inside the yard.
func _cluster(gate: Vector3, count: int) -> Array[Vector3]:
	var out: Array[Vector3] = []
	var space: PhysicsDirectSpaceState3D = arena.get_world_3d().direct_space_state
	for i: int in range(count):
		var spot: Vector3 = Vector3.INF
		for t: int in range(SPOT_TRIES):
			var ang: float = _rng.randf() * TAU
			var rad: float = tuning.cluster_radius_m * sqrt(_rng.randf()) * (1.0 + float(t) / float(SPOT_TRIES))
			var p: Vector3 = gate + Vector3(cos(ang), 0.0, sin(ang)) * rad
			p.x = clampf(p.x, tuning.yard_min_x + 1.0, tuning.yard_max_x - 1.0)
			p.z = clampf(p.z, tuning.yard_min_z + 1.0, tuning.yard_max_z - 1.0)
			var ground: Vector3 = ground_at(space, p)
			if ground == Vector3.INF:
				continue
			var ok: bool = true
			for o: Vector3 in out:
				if o.distance_to(ground) < tuning.cluster_gap_m:
					ok = false
					break
			if ok:
				spot = ground
				break
		out.append(spot if spot != Vector3.INF else gate + Vector3(float(i) * 0.4, 0.0, 0.0))
	return out


static func ground_at(space: PhysicsDirectSpaceState3D, p: Vector3) -> Vector3:
	var q: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(Vector3(p.x, RAY_TOP_M, p.z), Vector3(p.x, RAY_BOTTOM_M, p.z), Layers.WORLD)
	var hit: Dictionary = space.intersect_ray(q)
	if hit.is_empty():
		return Vector3.INF
	var at: Vector3 = hit["position"]
	var n: Vector3 = hit["normal"]
	if at.y > GROUND_TOP_M or n.y < 0.9:
		return Vector3.INF
	return Vector3(at.x, at.y + 0.05, at.z)


## Inside the light of a lamp of the yard (a torch on a wall, a lantern)?
func _lit(p: Vector3) -> bool:
	for node: Node in arena.get_tree().get_nodes_in_group(&"lamp"):
		var l: OmniLight3D = node as OmniLight3D
		if l != null and l.is_visible_in_tree() and l.global_position.distance_to(p) < l.omni_range + LAMP_MARGIN_M:
			return true
	return false


# --- the tell ----------------------------------------------------------------------------------------------------------

func _set_fog(on: bool) -> void:
	if on == _fog_on:
		return
	_fog_on = on
	_fade_controllers(on)
	if on:
		_weather_before = Game.state.time.weather
		Game.state.time.weather = Enums.Weather.FOG
		Bus.weather_changed.emit(Enums.Weather.FOG)
	else:
		Game.state.time.weather = _weather_before
		Bus.weather_changed.emit(_weather_before)


## The weather cross-fade of the world's light takes 20 s: too slow for a tell of 12. While the ambush's fog is up the fade runs at
## `tell_fog_in_s`; when the fog is put away the old fade comes back (so the fog clears slowly).
func _fade_controllers(fast: bool) -> void:
	if not is_inside_tree():
		return
	for node: Node in get_tree().root.find_children("*", "WorldEnvironmentController", true, false):
		var ctl: WorldEnvironmentController = node as WorldEnvironmentController
		if ctl == null or ctl.tuning == null:
			continue
		if fast:
			if _fade_saved_s < 0.0:
				_fade_saved_s = ctl.tuning.weather_fade_s
			ctl.tuning.weather_fade_s = tuning.tell_fog_in_s
		elif _fade_saved_s >= 0.0:
			ctl.tuning.weather_fade_s = _fade_saved_s
	if not fast:
		_fade_saved_s = -1.0


## A line of subtitle from a controller or a brain (the vocal lines of the waves of P3-F).
func say(key: StringName) -> void:
	_say(key)


func _say(key: StringName) -> void:
	subtitle_log.append(key)
	if not Settings.subtitles or not is_inside_tree():
		return
	if _subtitle == null:
		_subtitle_layer = CanvasLayer.new()
		_subtitle_layer.layer = SUBTITLE_LAYER
		(subtitle_host if subtitle_host != null else get_tree().root).add_child(_subtitle_layer)
		_subtitle = Label.new()
		_subtitle.add_theme_font_size_override(&"font_size", SUBTITLE_SIZE)
		_subtitle.add_theme_color_override(&"font_color", SUBTITLE_COLOR)
		_subtitle.add_theme_color_override(&"font_outline_color", Color(0.0, 0.0, 0.0, 0.9))
		_subtitle.add_theme_constant_override(&"outline_size", 6)
		_subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_subtitle.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
		_subtitle.grow_horizontal = Control.GROW_DIRECTION_BOTH
		_subtitle.grow_vertical = Control.GROW_DIRECTION_BEGIN
		_subtitle.offset_bottom = -120.0
		_subtitle_layer.add_child(_subtitle)
	_subtitle.text = tr(key)
	_subtitle.visible = true
	_subtitle_left_s = tuning.subtitle_s


func _tick_subtitle(delta: float) -> void:
	if _subtitle_left_s <= 0.0:
		return
	_subtitle_left_s -= delta
	if _subtitle_left_s <= 0.0 and _subtitle != null:
		_subtitle.visible = false
