extends Node
## Cost and behaviour of a pile of corpses (exact cuts): ten brigands fall one on another in the combat arena. Headless:
##   godot --headless --path <project> --fixed-fps 60 res://tools/capture/exact_pile.tscn [-- --exact-cuts]
## Prints the wall milliseconds per physics tick (the whole loop: with no renderer it is scripts and physics) with no corpse,
## while they fall and after they settled; how many bones still move and sleep; how high the pile stands.

const ARENA: String = "res://scenes/arenas/combat_arena.tscn"
const CORPSES: int = 10
const APART_TICKS: int = 45
const SETTLE_TICKS: int = 600
const MEASURE_TICKS: int = 300

var _arena: CombatArena


func _ready() -> void:
	_run.call_deferred()


func _ticks(n: int, into: PackedFloat32Array) -> void:
	var last: int = Time.get_ticks_usec()
	for i: int in range(n):
		await get_tree().physics_frame
		var now: int = Time.get_ticks_usec()
		into.append(float(now - last) / 1000.0)
		last = now


static func _line(values: PackedFloat32Array) -> String:
	var sorted: PackedFloat32Array = values.duplicate()
	sorted.sort()
	var n: int = sorted.size()
	return "median %.3f  p95 %.3f  max %.3f ms" % [sorted[floori(float(n) / 2.0)], sorted[mini(ceili(float(n) * 0.95) - 1, n - 1)], sorted[n - 1]]


func _run() -> void:
	Game.new_game(7)
	Rng.configure(7, 1)
	_arena = (load(ARENA) as PackedScene).instantiate() as CombatArena
	add_child(_arena)
	var player: Player = _arena.player
	player.set_physics_process(false)
	var spot: Vector3 = player.global_position + Vector3(0.0, 0.05, 2.0)
	var empty: PackedFloat32Array = PackedFloat32Array()
	await _ticks(60, PackedFloat32Array())
	await _ticks(MEASURE_TICKS, empty)
	var falling: PackedFloat32Array = PackedFloat32Array()
	var foes: Array[CombatActor] = []
	var fastest: float = 0.0
	for i: int in range(CORPSES):
		var at: Vector3 = spot + Vector3(0.12 * float(i % 3 - 1), 0.0, 0.12 * float(floori(float(i) / 3.0) % 3 - 1))
		var foe: CombatActor = EnemySpawner.spawn(_arena, &"en_brigand", at, true, player.global_position, 0)
		foes.append(foe)
		await _ticks(3, PackedFloat32Array())
		var info: HitInfo = HitInfo.new()
		info.direction = Vector3(sin(float(i) * 2.4), 0.0, cos(float(i) * 2.4)) * 0.3
		info.attacker_id = &"player"
		foe.die(info)
		CombatActor._corpses.clear()                  # the game keeps 8; the cost is asked for 10
		for k: int in range(APART_TICKS):
			await _ticks(1, falling)
			for pb: PhysicalBone3D in foe.ragdoll.bones:
				if k > 12:
					fastest = maxf(fastest, pb.linear_velocity.length())
	await _ticks(SETTLE_TICKS, PackedFloat32Array())
	var settled: PackedFloat32Array = PackedFloat32Array()
	await _ticks(MEASURE_TICKS, settled)
	var speed: float = 0.0
	var asleep: int = 0
	var total: int = 0
	var top: float = -INF
	var floor_y: float = INF
	var far: float = 0.0
	for foe: CombatActor in foes:
		for pb: PhysicalBone3D in foe.ragdoll.bones:
			total += 1
			asleep += 1 if PhysicsServer3D.body_get_state(pb.get_rid(), PhysicsServer3D.BODY_STATE_SLEEPING) else 0
			speed = maxf(speed, pb.linear_velocity.length())
			top = maxf(top, pb.global_position.y)
			floor_y = minf(floor_y, pb.global_position.y)
			far = maxf(far, Vector2(pb.global_position.x - spot.x, pb.global_position.z - spot.z).length())
	print("[PILE] switch %s, %d corpses, %d bones" % ["on" if ExactCuts.enabled else "off", CORPSES, total])
	print("[PILE] tick, no corpse: %s" % _line(empty))
	print("[PILE] tick, falling:   %s" % _line(falling))
	print("[PILE] tick, settled:   %s" % _line(settled))
	print("[PILE] settled: %d of %d bones asleep, fastest %.3f m/s; fastest while falling %.2f m/s; bone heights %.2f..%.2f, farthest %.2f m" % [
			asleep, total, speed, fastest, floor_y, top, far])
	get_tree().quit()
