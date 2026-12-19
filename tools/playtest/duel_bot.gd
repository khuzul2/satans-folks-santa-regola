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


func _reset_player(yaw: float) -> void:
	Game.set_wounds(0, 0.0)
	player.global_position = Vector3(0.0, 0.05, 0.0)
	player.velocity = Vector3.ZERO
	player.set_look(yaw, 0.0)
	player.stamina.value = 100.0
	player.stamina.winded_left = 0.0
	player.debug_force_state(PlayerFsm.Id.FREE)
	player.combat.equip_slot(weapon_slot - 1)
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
