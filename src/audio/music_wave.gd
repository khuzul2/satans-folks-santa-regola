class_name MusicWave
extends RefCounted
## A snapshot of a night ambush, as the music needs it (built from a WaveDirector; tests fill it by hand).

var id: int = 0                  # the wave it was taken from
var type_id: StringName
var in_tell: bool = false
var done: bool = false
var tell_progress: float = 0.0
var blow: bool = false           # a blow of this wave has landed, either way
var alive: int = 0
var close: int = 0               # alive within MusicTuning.close_m of the player
var elite_alive: bool = false
var bursts_in: int = 0
var from: Vector3 = Vector3.INF  # the first gate
var marks: Array[Vector3] = []   # the tell's lights
var sisters: Array[Vector3] = [] # where each sister stands, in the order they appeared; INF = dead
var lullaby_db: float = 0.0      # the sisters' voice rises with every blow out of order
var close_m: float = 12.0


static func of(w: WaveDirector) -> MusicWave:
	var v: MusicWave = MusicWave.new()
	v.id = w.get_instance_id()
	v.type_id = w.type_id
	v.in_tell = w.phase == WaveDirector.Phase.TELL
	v.done = w.is_done()
	v.bursts_in = w.bursts_in()
	v.close_m = (load(MusicTuning.PATH) as MusicTuning).close_m
	if v.in_tell and w.pre_runner != null:
		v.tell_progress = clampf(w.time_s / maxf(w.tell_total_s(), 0.01), 0.0, 1.0)
	var gates: Array[Vector3] = w.gates()
	if not gates.is_empty():
		v.from = gates[0]
	if w.tell != null:
		v.marks = w.tell.marks
	var at: Vector3 = w.player.global_position if is_instance_valid(w.player) else Vector3.INF
	for a: CombatActor in w.actors:
		if not is_instance_valid(a):
			continue
		if a.attacks_landed > 0 or a.last_result != null:
			v.blow = true
		if not a.is_alive() or a.is_routed():
			continue
		v.alive += 1
		if not a.is_fodder():
			v.elite_alive = true
		if at != Vector3.INF and a.is_inside_tree() and a.global_position.distance_to(at) <= v.close_m:
			v.close += 1
	var sisters: SisterController = w.controller as SisterController
	if sisters != null:
		v.lullaby_db = sisters.lullaby_db
		for s: CombatActor in sisters.order:
			v.sisters.append(s.global_position if is_instance_valid(s) and s.is_alive() else Vector3.INF)
	return v
