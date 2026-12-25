class_name DuelBot
extends Node
## A scripted player that fights enemies in the combat arena (M2-07; grows into the milestone's 100-duel bot).
## It drives the real Player with PlayerCommand through `feed()` like a test, one duel per seed:
##   walks to weapon reach, faces the enemy, taps attack, sometimes sidesteps a telegraphed blow.
## `run_duel(archetype, seed)` returns a Result; `run_batch` runs `count` seeds; `summarize` makes the report.
## Parameters: weapon_slot (1..5 of the arena loadout), enemies_per_duel, sidestep_skill (0..1), timeout_s.

class Result:
	var archetype: StringName = &""
	var seed_value: int = 0
	var outcome: StringName = &""          # win, loss, timeout
	var time_s: float = 0.0
	var wounds: int = 0
	var hits_dealt: int = 0
	var hits_taken: int = 0
	var enemy_swings: int = 0
	var peak_melee: int = 0
	var errors: Array[String] = []
	var type: StringName = &""
	var escaped: int = 0                   # brigands that ran off into the dark
	var risen: int = 0                     # times a Revived got up again


const EXHAUSTED_STAMINA: float = 5.0         # below this the bot gives ground instead of standing in the crowd
const ARENA: String = "res://scenes/arenas/combat_arena.tscn"
const DT: float = 1.0 / 60.0
const DUMMY_HITS_TO_WIN: int = 6
const AIM_DROP_M: float = 0.5            # eye to the middle of the chest

var weapon_slot: int = 5
var enemies_per_duel: int = 1
var sidestep_skill: float = 0.5
var timeout_s: float = 20.0
var spawn_distance: float = 7.0
var torch: bool = false

var arena: CombatArena
var player: Player

var _tree: SceneTree
var _rng: RandomNumberGenerator
var _wounded_events: int = 0
var _side: float = 0.0
var _side_until: int = 0
var _swing_seen: int = -1
var _tap_cooldown: int = 0


var _parent: Node


func setup(parent: Node) -> void:
	_parent = parent
	_tree = parent.get_tree()
	if not Bus.player_wounded.is_connected(_on_wounded):
		Bus.player_wounded.connect(_on_wounded)
	await _tree.physics_frame


## A fresh arena and player per duel, built after Rng.configure, so one seed is one duel.
func _build() -> void:
	_dispose()
	await _tree.physics_frame
	var packed: PackedScene = load(ARENA) as PackedScene
	arena = packed.instantiate() as CombatArena
	arena.spawn_player = false
	_parent.add_child(arena)
	player = arena.spawn()
	player.visible = false
	player.feed(PlayerCommand.new())
	await _tree.physics_frame


func _dispose() -> void:
	if is_instance_valid(arena):
		arena.get_parent().remove_child(arena)
		arena.free()
	arena = null
	player = null


func teardown() -> void:
	if Bus.player_wounded.is_connected(_on_wounded):
		Bus.player_wounded.disconnect(_on_wounded)
	_dispose()


func _on_wounded(points: int, _tier: Enums.WoundTier) -> void:
	if points > 0:
		_wounded_events += 1


func _reset_player(yaw: float, at: Vector3 = Vector3(0.0, 0.05, 0.0)) -> void:
	Game.set_wounds(0, 0.0)
	player.global_position = at
	player.velocity = Vector3.ZERO
	player.set_look(yaw, 0.0)
	player.stamina.value = 100.0
	player.stamina.winded_left = 0.0
	player.debug_force_state(PlayerFsm.Id.FREE)
	player.combat.equip_slot(weapon_slot - 1)
	if torch:
		YardFights.arm_off_hand(player, OffHand.Kind.LANTERN)
	player.set_lantern_lit(torch)
	player.feed(PlayerCommand.new())


## A free spot `spawn_distance` from the player: random bearing, tried again when it lies inside something.
func _spot(rng: RandomNumberGenerator) -> Vector3:
	var space: PhysicsDirectSpaceState3D = player.get_world_3d().direct_space_state
	var probe: SphereShape3D = SphereShape3D.new()
	probe.radius = 0.5
	for attempt: int in range(12):
		var ang: float = rng.randf() * TAU
		var p: Vector3 = Vector3(cos(ang), 0.05, sin(ang)) * spawn_distance
		var q: PhysicsShapeQueryParameters3D = PhysicsShapeQueryParameters3D.new()
		q.shape = probe
		q.transform = Transform3D(Basis.IDENTITY, p + Vector3.UP * 0.9)
		q.collision_mask = Layers.WORLD
		var line: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(Vector3(0.0, 1.0, 0.0), p + Vector3.UP * 0.9, Layers.WORLD)
		if space.intersect_shape(q, 1).is_empty() and space.intersect_ray(line).is_empty():
			return p
	return Vector3(0.0, 0.05, -spawn_distance)


func run_duel(archetype: StringName, seed_value: int) -> Result:
	var res: Result = Result.new()
	res.archetype = archetype
	res.seed_value = seed_value
	Rng.configure(seed_value, 1)
	_rng = Rng.stream(&"duel_bot")
	CombatActor.reset_serial()
	await _build()
	var coord: AttackCoordinator = AttackCoordinator.of(player)
	coord.reset()
	var first: Vector3 = _spot(_rng)
	_reset_player(atan2(-first.x, -first.z))
	_wounded_events = 0
	var actors: Array[CombatActor] = []
	for i: int in range(enemies_per_duel):
		var where: Vector3 = first if i == 0 else _spot(_rng)
		var id: StringName = StringName("en_" + String(archetype))
		var a: CombatActor = EnemySpawner.spawn(arena, id, where, true, player.global_position)
		if a == null:
			res.errors.append("no enemy %s" % id)
			res.outcome = &"error"
			return res
		actors.append(a)
	await _tree.physics_frame
	var frames_left: int = int(timeout_s / DT)
	var frame: int = 0
	var rules: CombatTuning = load("res://content/rules/combat.tres") as CombatTuning
	_side = 0.0
	_side_until = 0
	_swing_seen = -1
	_tap_cooldown = 0
	while frame < frames_left:
		var target: CombatActor = _nearest(actors)
		if target == null:
			res.outcome = &"win"
			break
		if archetype == &"dummy" and _hits_on(actors) >= DUMMY_HITS_TO_WIN:
			res.outcome = &"win"
			break
		if Game.state.player.wound_points >= rules.wound_points_max:
			res.outcome = &"loss"
			break
		_drive(target, frame)
		await _tree.physics_frame
		frame += 1
		_audit(res, actors, coord)
	if res.outcome == &"":
		res.outcome = &"timeout"
	res.time_s = float(frame) * DT
	res.wounds = Game.state.player.wound_points
	res.hits_dealt = _hits_on(actors)
	res.hits_taken = _wounded_events
	res.peak_melee = coord.peak_melee
	for a: CombatActor in actors:
		if is_instance_valid(a):
			res.enemy_swings += a.attacks_started
	player.feed(PlayerCommand.new())
	await _tree.physics_frame
	return res


func _hits_on(actors: Array[CombatActor]) -> int:
	var n: int = 0
	for a: CombatActor in actors:
		if is_instance_valid(a):
			n += a.hits_taken
	return n


func _nearest(actors: Array[CombatActor]) -> CombatActor:
	var best: CombatActor = null
	var best_d: float = INF
	for a: CombatActor in actors:
		if not is_instance_valid(a) or not a.is_alive():
			continue
		var d: float = a.global_position.distance_to(player.global_position)
		if d < best_d:
			best_d = d
			best = a
	return best


func _drive(target: CombatActor, frame: int) -> void:
	var to: Vector3 = target.global_position - player.global_position
	to.y = 0.0
	var dist: float = to.length()
	player.set_look(atan2(-to.x, -to.z), -atan2(AIM_DROP_M, maxf(dist, 0.8)))
	var reach: float = player.combat.strike_reach() if player.combat.weapon != null else 1.0   # what the blade touches, not the table's reach
	var move: Vector2 = Vector2.ZERO
	if dist > reach * 0.9:
		move.y = 1.0
	elif dist < reach * 0.45:
		move.y = -1.0
	# A telegraphed blow: sometimes step out of its arc.
	if target.brain.state == Brain.S.WINDUP and target.swing_id != _swing_seen:
		_swing_seen = target.swing_id
		if _rng.randf() < sidestep_skill and dist < 3.0:
			_side = 1.0 if _rng.randf() < 0.5 else -1.0
			_side_until = frame + 40
	if frame < _side_until:
		move.x = _side
	var attack: Array[StringName] = []
	_tap_cooldown -= 1
	if dist <= reach + 0.2 and not player.combat.is_busy() and _tap_cooldown <= 0 and frame >= _side_until - 20:
		attack = [InputActions.ATTACK] as Array[StringName]
		_tap_cooldown = 4
	var held: Array[StringName] = []
	held.append_array(attack)
	if dist > reach * 2.5:
		held.append(InputActions.SPRINT)         # a fleeing villager has to be run down
	player.feed(PlayerCommand.make(move.normalized() if move.length() > 1.0 else move, held, attack))


func _audit(res: Result, actors: Array[CombatActor], coord: AttackCoordinator) -> void:
	if res.errors.size() > 8:
		return
	if not player.global_position.is_finite():
		res.errors.append("player position not finite")
	if coord.count(AttackCoordinator.Kind.MELEE) > 2:
		res.errors.append("more than 2 melee tokens")
	for a: CombatActor in actors:
		if not is_instance_valid(a):
			continue
		if not a.global_position.is_finite():
			res.errors.append("%s position not finite" % a.actor_id)
		elif a.global_position.y < -5.0 or a.global_position.length() > 60.0:
			res.errors.append("%s left the arena" % a.actor_id)
		if is_nan(a.health):
			res.errors.append("%s health NaN" % a.actor_id)


# --- night ambush waves (M2-18) -----------------------------------------------------------------------------------------

## What one wave did to the bot.
class WaveResult:
	var weapon: StringName = &""
	var seed_value: int = 0
	var outcome: StringName = &""          # win, loss, timeout
	var time_s: float = 0.0                # first burst to the last body down
	var wounds_end: int = 0                # wound points when the wave ended
	var wounds_peak: int = 0
	var hits_taken: int = 0
	var peak_fodder_attackers: int = 0
	var peak_elite_attackers: int = 0
	var peak_fodder_tokens: int = 0
	var peak_melee_tokens: int = 0
	var peak_alive: int = 0
	var fodder: int = 0
	var elites: int = 0
	var landed_fodder: int = 0             # blows of fodder and of elites that reached the player (blocked ones included)
	var landed_elite: int = 0
	var started_fodder: int = 0            # blows begun
	var started_elite: int = 0
	var kills: int = 0
	var errors: Array[String] = []
	var type: StringName = &""
	var escaped: int = 0                   # brigands that ran off into the dark
	var risen: int = 0                     # times a Revived got up again
	var perk: Dictionary = {}              # P3-F: what the type's controller did (blows warded, kneels, burned straw men, whether the mob broke)


var shove_skill: float = 0.5               # chance to shove when three or more are close
var block_skill: float = 0.4               # chance to raise the guard against a blow that is winding up near
var kite_skill: float = 0.0                # chance to back away from a crowd of three or more
var wave_tell_scale: float = 0.1           # the bot plays the tell at a tenth of its length
var wave_timeout_s: float = 150.0
var wave_type: StringName = WaveDirector.TYPE_STRUCK   # P2-D: which night ambush the bot fights
var lights_out: bool = false               # the arena torches are put out first (the shades keep out of every light, so the bot fights them in the dark)
var trace_s: float = 0.0                   # > 0: a line about the crowd every so many seconds
var _shove_cooldown: int = 0
var _last_probe: Vector3 = Vector3.ZERO
var _kite_until: int = 0
var _block_until: int = 0
var _kite_away: Vector3 = Vector3.ZERO
var _wounds_peak: int = 0
var _stuck_health: float = 0.0
var _stuck_frames: int = 0


## One seeded wave in the yard against the bot with `weapon_slot`'s weapon.
func run_wave(slot: int, seed_value: int) -> WaveResult:
	var res: WaveResult = WaveResult.new()
	res.seed_value = seed_value
	weapon_slot = slot
	Rng.configure(seed_value, 1)
	_rng = Rng.stream(&"duel_bot")
	CombatActor.reset_serial()
	await _build()
	res.weapon = player.combat.weapon.id if player.combat.weapon != null else &""
	var coord: AttackCoordinator = AttackCoordinator.of(player)
	coord.reset()
	var spawn_at: Vector3 = (arena.get_node("PlayerSpawn") as Marker3D).global_position
	_reset_player(0.0, spawn_at)
	res.weapon = player.combat.weapon.id
	_wounded_events = 0
	_wounds_peak = 0
	_side = 0.0
	_side_until = 0
	_swing_seen = -1
	_tap_cooldown = 0
	_shove_cooldown = 0
	await _tree.physics_frame
	if lights_out or wave_type == WaveDirector.TYPE_RED_EYES:
		for lamp: Node in _tree.get_nodes_in_group(GroupNames.LAMP):
			(lamp as Light3D).visible = false
	AmbushReveal.mark_all_seen()      # LOOK-8: the bot measures the wave, not its first-meeting reveal
	var director: WaveDirector = WaveDirector.start(arena, player, wave_tell_scale, wave_type)
	res.type = wave_type
	var rules: CombatTuning = load("res://content/rules/combat.tres") as CombatTuning
	var frames_left: int = int(wave_timeout_s / DT)
	var frame: int = 0
	var started: int = -1
	while frame < frames_left:
		if director.is_done():
			res.outcome = &"win"
			break
		if Game.state.player.wound_points >= rules.wound_points_max:
			res.outcome = &"loss"
			break
		if started < 0 and director.phase != WaveDirector.Phase.TELL:
			started = frame
		_drive_wave(director, frame)
		await _tree.physics_frame
		frame += 1
		_wounds_peak = maxi(_wounds_peak, Game.state.player.wound_points)
		_audit_wave(res, director, coord)
		if frame >= 1800 and frame <= 2520:
			_diag(director, frame)
		if trace_s > 0.0 and frame % int(trace_s / DT) == 0:
			_trace_wave(director, frame)
	if res.outcome == &"":
		res.outcome = &"timeout"
	res.time_s = float(frame - maxi(started, 0)) * DT
	res.wounds_end = Game.state.player.wound_points
	res.wounds_peak = _wounds_peak
	res.hits_taken = _wounded_events
	res.peak_fodder_attackers = director.peak_fodder_attackers
	res.peak_elite_attackers = director.peak_elite_attackers
	res.peak_fodder_tokens = coord.peak_fodder
	res.peak_melee_tokens = coord.peak_melee
	res.peak_alive = director.peak_alive
	res.fodder = director.spawned_fodder
	res.kills = director.kills
	res.escaped = director.escaped
	for a: CombatActor in director.actors:
		if not is_instance_valid(a):
			continue
		res.risen += a.revives_used
		if a.is_fodder():
			res.landed_fodder += a.attacks_landed
			res.started_fodder += a.attacks_started
		else:
			res.landed_elite += a.attacks_landed
			res.started_elite += a.attacks_started
	res.elites = director.spawned_elites
	res.perk = director.controller.stats()
	if res.peak_fodder_attackers > 4 or res.peak_fodder_tokens > 4:
		res.errors.append("more than 4 fodder attackers (%d, tokens %d)" % [res.peak_fodder_attackers, res.peak_fodder_tokens])
	if res.peak_elite_attackers > 2 or res.peak_melee_tokens > 2:
		res.errors.append("more than 2 elite attackers (%d, tokens %d)" % [res.peak_elite_attackers, res.peak_melee_tokens])
	if res.peak_alive > director.tuning.alive_max:
		res.errors.append("more than %d wave actors alive (%d)" % [director.tuning.alive_max, res.peak_alive])
	player.feed(PlayerCommand.new())
	await _tree.physics_frame
	return res


func _diag(director: WaveDirector, frame: int) -> void:
	print("[DIAG] %d player %s %s v%s mv=%s t=%.6f ph=%d st=%.5f" % [frame, var_to_str(player.global_position), var_to_str(player.head.global_basis.z), var_to_str(player.velocity),
			player.combat.move.id if player.combat.move != null else &"", player.combat.t_move, player.combat.phase, player.stamina.value])
	for a: CombatActor in director.actors:
		if not is_instance_valid(a):
			continue
		var zones: String = ""
		for n: Node in a.find_children("*", "Area3D", true, false):
			var zone: HitZone = n as HitZone
			if zone != null:
				zones += "%s:%d " % [zone.name, hash(zone.global_transform)]
		print("[DIAG] %d %s %s hp=%.4f %s body=%d zones %s" % [frame, a.name, var_to_str(a.global_position), a.health, a.brain.state_name(), a.body, zones])


func _trace_wave(director: WaveDirector, frame: int) -> void:
	var states: Dictionary[String, int] = {}
	var nearest: float = INF
	var alive: int = 0
	for a: CombatActor in director.actors:
		if not is_instance_valid(a) or not a.is_alive():
			continue
		alive += 1
		var key: String = "%s%s" % ["F" if a.is_fodder() else "E", a.brain.state_name()]
		states[key] = states.get(key, 0) + 1
		nearest = minf(nearest, a.global_position.distance_to(player.global_position))
	var first: String = ""
	for a: CombatActor in director.actors:
		if is_instance_valid(a) and a.is_alive() and first.length() < 120:
			first += " %s@(%.1f,%.1f)v%.1f" % [a.actor_id, a.global_position.x, a.global_position.z, a.horizontal_speed()]
	print("[WAVE] t=%.0fs phase=%s alive=%d/%d nearest=%.1f wounds=%d %s player=%s state=%d busy=%s ts=%.2f%s" % [float(frame) * DT, WaveDirector.Phase.keys()[director.phase],
			alive, director.actors.size(), nearest, Game.state.player.wound_points, JSON.stringify(states), player.global_position, player.state_id,
			player.combat.is_busy(), Engine.time_scale, first])


func _nearest_alive(director: WaveDirector) -> CombatActor:
	var best: CombatActor = null
	var best_d: float = INF
	for pass_no: int in range(2):                      # first the ones that stand, then (nothing else left) the downed, the routed and the warded
		for a: CombatActor in director.actors:
			if not is_instance_valid(a) or not a.is_alive():
				continue
			if pass_no == 0 and (a.body == CombatActor.Body.DOWNED or a.body == CombatActor.Body.RISING or a.is_routed() or a.is_warded()):
				continue                                   # AN-18: a warded body (a sister out of order) is not worth a blow while another stands
			var d: float = a.global_position.distance_to(player.global_position)
			if d < best_d:
				best_d = d
				best = a
		if best != null:
			break
	return best


## Drives the player against a crowd: turns to the nearest, closes to the weapon's reach, taps attack, steps out of the
## arc of a body that starts a blow, shoves when three or more are close.
func _drive_wave(director: WaveDirector, frame: int) -> void:
	var target: CombatActor = director.controller.preferred_target(director.actors, player.global_position)      # P3-F: who a player who knows the rules goes for
	if target == null:
		target = _nearest_alive(director)
	if target == null:
		player.feed(PlayerCommand.new())
		return
	var to: Vector3 = target.global_position - player.global_position
	to.y = 0.0
	var dist: float = to.length()
	player.set_look(atan2(-to.x, -to.z), -atan2(AIM_DROP_M, maxf(dist, 0.8)))
	var reach: float = player.combat.strike_reach() if player.combat.weapon != null else 1.0
	# P3-F: a body that stands still against a wall can be out of the sweep of a player who stands against the same wall: after 10 s in which
	# nobody of the wave lost any health, the bot steps back toward the middle of the yard for two seconds (as a person would).
	var signature: float = 0.0
	for a: CombatActor in director.actors:
		if is_instance_valid(a):
			signature += (a.health if a.is_alive() else -1.0)
	if absf(signature - _stuck_health) < 0.01:
		_stuck_frames += 1
	else:
		_stuck_health = signature
		_stuck_frames = 0
	if _stuck_frames > 600:
		_stuck_frames = 0
		_kite_until = frame + 120
		var centre: Vector3 = Vector3(0.0, 0.0, 2.0) - player.global_position
		centre.y = 0.0
		_kite_away = centre.normalized()
	var move: Vector2 = Vector2.ZERO
	var close: int = 0
	var crowd: Vector3 = Vector3.ZERO
	var threat: CombatActor = null
	for a: CombatActor in director.actors:
		if not is_instance_valid(a) or not a.is_alive():
			continue
		var d: float = a.global_position.distance_to(player.global_position)
		if d < 2.2:
			close += 1
			crowd += a.global_position - player.global_position
		if d < 2.8 and a.brain.state == Brain.S.WINDUP and a.swing_id != _swing_seen and threat == null:
			threat = a
	if dist > reach * 0.9:
		move.y = 1.0
	elif dist < reach * 0.45:
		move.y = -1.0
	if threat != null:
		_swing_seen = threat.swing_id
		if _rng.randf() < block_skill:
			_block_until = frame + 28
		elif _rng.randf() < sidestep_skill:
			var away: Vector3 = player.global_position - threat.global_position
			away.y = 0.0
			var right: Vector3 = player.global_transform.basis.x
			_side = 1.0 if away.dot(right) >= 0.0 else -1.0
			_side_until = frame + 36
	# A wall in the way (the yard has crates and a platform): when walking forward gets nowhere, slide along it for a moment.
	if frame % 30 == 0:
		if move.y > 0.5 and frame >= _side_until and player.global_position.distance_to(_last_probe) < 0.25:
			_side = 1.0 if _rng.randf() < 0.5 else -1.0
			_side_until = frame + 60
		_last_probe = player.global_position
	if close >= 3 and frame >= _kite_until and _rng.randf() < kite_skill * 0.1:
		_kite_until = frame + 45
		var away: Vector3 = -crowd
		away.y = 0.0
		_kite_away = away.normalized() if away.length() > 0.01 else Vector3.ZERO
	# P3-W: live bodies are solid, so a crowd holds the bot among them. As a person would, it backs out to get its breath back when it has none.
	if close >= 1 and frame >= _kite_until and player.stamina.value < EXHAUSTED_STAMINA:
		_kite_until = frame + 90
		var out: Vector3 = -crowd
		out.y = 0.0
		_kite_away = out.normalized() if out.length() > 0.01 else Vector3.ZERO
	if frame < _kite_until and _kite_away != Vector3.ZERO:
		var local: Vector3 = player.global_transform.basis.inverse() * _kite_away
		move = Vector2(local.x, -local.z)
	elif frame < _side_until:
		move.x = _side
	var pressed: Array[StringName] = []
	var held: Array[StringName] = []
	_tap_cooldown -= 1
	_shove_cooldown -= 1
	if close >= 3 and _shove_cooldown <= 0 and not player.combat.is_busy() and not player.combat.is_shoving() and _rng.randf() < shove_skill:
		pressed = [InputActions.SHOVE] as Array[StringName]
		_shove_cooldown = 150
	elif dist <= reach + 0.2 and not player.combat.is_busy() and not player.combat.is_shoving() and _tap_cooldown <= 0 and frame >= _side_until - 20:
		pressed = [InputActions.ATTACK] as Array[StringName]
		_tap_cooldown = 4
	held.append_array(pressed)
	if dist > reach * 3.0:
		held.append(InputActions.SPRINT)
	if frame < _block_until and pressed.is_empty() and not player.combat.is_busy():
		held.append(InputActions.BLOCK)
	player.feed(PlayerCommand.make(move.normalized() if move.length() > 1.0 else move, held, pressed))


func _audit_wave(res: WaveResult, director: WaveDirector, coord: AttackCoordinator) -> void:
	if res.errors.size() > 8:
		return
	if not player.global_position.is_finite():
		res.errors.append("player position not finite")
	if coord.count(AttackCoordinator.Kind.MELEE) > 2:
		res.errors.append("more than 2 melee tokens")
	if coord.count(AttackCoordinator.Kind.FODDER) > 4:
		res.errors.append("more than 4 fodder tokens")
	for a: CombatActor in director.actors:
		if not is_instance_valid(a):
			continue
		if not a.global_position.is_finite() or is_nan(a.health):
			res.errors.append("%s position or health not finite" % a.actor_id)
		elif a.global_position.y < -5.0 or absf(a.global_position.x) > 40.0 or absf(a.global_position.z) > 40.0:
			res.errors.append("%s left the yard" % a.actor_id)


func run_waves(slots: Array[int], count: int, base_seed: int) -> Array[WaveResult]:
	var out: Array[WaveResult] = []
	for slot: int in slots:
		for i: int in range(count):
			out.append(await run_wave(slot, base_seed + i))
	return out


## Wins, losses, wounds (mean and max, end of wave), the biggest crowds and the time to clear.
static func summarize_waves(results: Array[WaveResult]) -> Dictionary:
	var wins: int = 0
	var losses: int = 0
	var timeouts: int = 0
	var errors: int = 0
	var wound_sum: float = 0.0
	var wound_max: int = 0
	var peak_f: int = 0
	var peak_e: int = 0
	var clear: Array[float] = []
	for r: WaveResult in results:
		match r.outcome:
			&"win":
				wins += 1
				clear.append(r.time_s)
			&"loss":
				losses += 1
			&"timeout":
				timeouts += 1
		errors += r.errors.size()
		wound_sum += float(r.wounds_end)
		wound_max = maxi(wound_max, r.wounds_peak)
		peak_f = maxi(peak_f, r.peak_fodder_attackers)
		peak_e = maxi(peak_e, r.peak_elite_attackers)
	clear.sort()
	var clear_mean: float = 0.0
	for t: float in clear:
		clear_mean += t
	clear_mean = clear_mean / maxf(float(clear.size()), 1.0)
	return {"waves": results.size(), "wins": wins, "losses": losses, "timeouts": timeouts, "errors": errors,
			"wounds_end_mean": snappedf(wound_sum / maxf(float(results.size()), 1.0), 0.01), "wounds_peak_max": wound_max,
			"peak_fodder_attackers": peak_f, "peak_elite_attackers": peak_e,
			"clear_mean_s": snappedf(clear_mean, 0.1), "clear_max_s": snappedf(clear[clear.size() - 1] if not clear.is_empty() else 0.0, 0.1)}


func run_batch(archetype: StringName, count: int, base_seed: int) -> Array[Result]:
	var out: Array[Result] = []
	for i: int in range(count):
		out.append(await run_duel(archetype, base_seed + i))
	return out


class Summary:
	var duels: int = 0
	var wins: int = 0
	var losses: int = 0
	var timeouts: int = 0
	var errors: int = 0
	var ttk_mean_s: float = 0.0
	var ttk_median_s: float = 0.0
	var ttk_min_s: float = 0.0
	var ttk_max_s: float = 0.0
	var wounds_taken_mean: float = 0.0

	func to_dict() -> Dictionary:
		return {"duels": duels, "wins": wins, "losses": losses, "timeouts": timeouts, "errors": errors,
				"ttk_mean_s": ttk_mean_s, "ttk_median_s": ttk_median_s, "ttk_min_s": ttk_min_s, "ttk_max_s": ttk_max_s,
				"wounds_taken_mean": wounds_taken_mean}


static func summarize(results: Array[Result]) -> Summary:
	var s: Summary = Summary.new()
	var ttk: Array[float] = []
	var taken: int = 0
	for r: Result in results:
		match r.outcome:
			&"win":
				s.wins += 1
				ttk.append(r.time_s)
			&"loss":
				s.losses += 1
			&"timeout":
				s.timeouts += 1
		s.errors += r.errors.size()
		taken += r.hits_taken
	s.duels = results.size()
	ttk.sort()
	if not ttk.is_empty():
		var total: float = 0.0
		for t: float in ttk:
			total += t
		s.ttk_mean_s = snappedf(total / float(ttk.size()), 0.01)
		s.ttk_median_s = snappedf(ttk[ttk.size() / 2], 0.01)
		s.ttk_min_s = snappedf(ttk[0], 0.01)
		s.ttk_max_s = snappedf(ttk[ttk.size() - 1], 0.01)
	s.wounds_taken_mean = snappedf(float(taken) / maxf(float(results.size()), 1.0), 0.01)
	return s
