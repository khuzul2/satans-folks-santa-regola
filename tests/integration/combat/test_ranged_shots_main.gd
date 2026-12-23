extends TestCase
## P3-Z: the ranged weapons' arms are drawn anew, and that is a drawn change only: every shot leaves from where main's left from, the same way, as fast and as hard.
## The table (ranged_shots_main.json) was recorded on main before the arms changed; with no table this test writes one and fails.

const ARENA: String = "res://scenes/arenas/combat_arena.tscn"
const TABLE: String = "res://tests/integration/combat/ranged_shots_main.json"
const DT: float = 1.0 / 60.0
const SLOTS: Dictionary[String, int] = {"bow": 5, "crossbow": 6, "throwing_knife": 7}
const ATTACK: Array[StringName] = [InputActions.ATTACK]
const BLOCK: Array[StringName] = [InputActions.BLOCK]
const POSITION_M: float = 0.001
const SPEED_MPS: float = 0.02

var _tree: SceneTree
var _root: Node3D
var _p: Player


func after_each() -> void:
	ProjectilePool.reset()
	if _root != null:
		_root.queue_free()
		_root = null


func _setup(slot: int, pitch: float) -> void:
	_tree = Engine.get_main_loop() as SceneTree
	after_each()
	Game.new_game(1)
	_root = Node3D.new()
	_tree.root.add_child(_root)
	var arena: CombatArena = (load(ARENA) as PackedScene).instantiate() as CombatArena
	arena.spawn_player = false
	_root.add_child(arena)
	_p = arena.spawn()
	_p.set_physics_process(false)
	_p.global_position = (arena.get_node("PlayerSpawn") as Marker3D).global_position + Vector3(0.0, 0.05, 2.0)
	_p.set_look(0.0, pitch)
	_p.feed(PlayerCommand.new())
	_p.combat.equip_slot(slot)
	for i: int in range(3):
		await _tree.physics_frame
	_step(60, [], [])


func _step(n: int, held: Array[StringName], pressed: Array[StringName]) -> void:
	for i: int in range(n):
		_p.feed(PlayerCommand.make(Vector2.ZERO, held, pressed if i == 0 else ([] as Array[StringName])))
		_p._physics_process(DT)


## Steps with `held` until a shot leaves (or `limit` ticks); [x, y, z, vx, vy, vz, damage] on the tick it left, empty when none did.
func _until_shot(limit: int, held: Array[StringName], pressed: Array[StringName]) -> Array:
	var before: int = _p.ranged.shots_fired
	for i: int in range(limit):
		_step(1, held, pressed if i == 0 else ([] as Array[StringName]))
		if _p.ranged.shots_fired > before:
			var q: Projectile = _p.ranged.last_projectile
			var out: Array = []
			for v: float in [q.global_position.x, q.global_position.y, q.global_position.z, q.velocity.x, q.velocity.y, q.velocity.z, _p.ranged.last_damage]:
				out.append(snappedf(v, 0.0001))
			return out
	return []


## The scripts of one weapon at one view pitch, by name.
func _shots(weapon: String, pitch: float) -> Dictionary:
	var out: Dictionary = {}
	var both: Array[StringName] = [InputActions.ATTACK, InputActions.BLOCK]
	match weapon:
		"bow":
			for held_ticks: int in [45, 90]:
				await _setup(SLOTS[weapon], pitch)
				_step(held_ticks, ATTACK, ATTACK)
				out["loosed after %d" % held_ticks] = _until_shot(30, [], [])
		"crossbow":
			var crank: int = int(Projectile.tuning().crank_s * 60.0) + 20
			for case: String in ["from the hip", "aimed", "at once after the aim"]:
				await _setup(SLOTS[weapon], pitch)
				if not _p.ranged.loaded:
					_step(1, ATTACK, ATTACK)
					_step(crank, [], [])
				if case == "aimed":
					_step(60, BLOCK, BLOCK)
					out[case] = _until_shot(30, both, ATTACK)
				elif case == "at once after the aim":
					_step(8, BLOCK, BLOCK)
					out[case] = _until_shot(30, both, ATTACK)
				else:
					out[case] = _until_shot(30, ATTACK, ATTACK)
		"throwing_knife":
			for case: String in ["thrown", "thrown while aiming"]:
				await _setup(SLOTS[weapon], pitch)
				if case == "thrown":
					out[case] = _until_shot(60, ATTACK, ATTACK)
				else:
					_step(40, BLOCK, BLOCK)
					out[case] = _until_shot(60, both, ATTACK)
	return out


## A wall `thick` metres deep whose near face is `dist` metres ahead of the eye, and a receiver 2.2 m ahead, behind it.
func _wall_and_plate(dist: float, thick: float) -> TrainingPost:
	var eye: Vector3 = _p.camera.global_position
	var body: StaticBody3D = StaticBody3D.new()
	body.collision_layer = Layers.WORLD
	var col: CollisionShape3D = CollisionShape3D.new()
	var box: BoxShape3D = BoxShape3D.new()
	box.size = Vector3(6.0, 6.0, thick)
	col.shape = box
	body.add_child(col)
	_root.add_child(body)
	body.global_position = eye + Vector3(0.0, 0.0, -(dist + thick * 0.5))
	var post: TrainingPost = TrainingPost.new()
	post.collision_layer = 0
	var zone: HitZone = HitZone.new()
	var part: CollisionShape3D = CollisionShape3D.new()
	var plate: BoxShape3D = BoxShape3D.new()
	plate.size = Vector3(1.2, 2.0, 0.1)
	part.shape = plate
	zone.add_child(part)
	post.add_child(zone)
	_root.add_child(post)
	post.global_position = eye + Vector3(0.0, -0.2, -2.2)
	return post


## The shot with a wall close ahead, by name: [the shot's row, how often the receiver behind the wall was hit].
func _wall_shots(weapon: String) -> Dictionary:
	var out: Dictionary = {}
	var both: Array[StringName] = [InputActions.ATTACK, InputActions.BLOCK]
	for dist: float in [0.40, 0.45, 0.55, 0.65]:
		for thick: float in [0.1, 0.2]:
			await _setup(SLOTS[weapon], 0.0)
			if weapon == "crossbow" and not _p.ranged.loaded:
				_step(1, ATTACK, ATTACK)
				_step(int(Projectile.tuning().crank_s * 60.0) + 20, [], [])
			var post: TrainingPost = _wall_and_plate(dist, thick)
			for i: int in range(3):
				await _tree.physics_frame
			var row: Array = []
			if weapon == "crossbow":
				_step(60, BLOCK, BLOCK)
				row = _until_shot(30, both, ATTACK)
			else:
				_step(90, ATTACK, ATTACK)
				row = _until_shot(30, [], [])
			for i: int in range(40):
				await _tree.physics_frame
			out["wall %.2f thick %.2f" % [dist, thick]] = [row, post.hit_count]
	return out


func _compare_walls(weapon: String) -> void:
	var table: Dictionary = {}
	var read: Variant = JSON.parse_string(FileAccess.get_file_as_string(TABLE))
	table = read
	var got: Dictionary = await _wall_shots(weapon)
	var wrong: Array[String] = []
	var through: Array[String] = []
	for case: String in got:
		var key: String = "%s|%s|0.0" % [weapon, case]
		var shot: Array = got[case]
		var row: Array = shot[0]
		var hits: int = shot[1]
		print("[SHOT] %s %s hits %d" % [key, JSON.stringify(row), hits])
		assert_false(row.is_empty(), "%s: a shot left" % key)
		if hits > 0:
			through.append(key)
		if weapon == "bow":        # main loosed an arrow from beyond these walls; it now starts this side of them
			continue
		var want: Array = table.get(key, [])
		if want.size() != row.size():
			wrong.append("%s has no recorded shot" % key)
			continue
		for i: int in range(row.size()):
			var a: float = row[i]
			var b: float = want[i]
			if absf(a - b) > (POSITION_M if i < 3 else SPEED_MPS):
				wrong.append("%s value %d: %.4f, main gave %.4f" % [key, i, a, b])
	assert_true(wrong.is_empty(), "%d values differ from main: %s" % [wrong.size(), str(wrong.slice(0, 10))])
	assert_true(through.is_empty(), "nothing shot reaches anyone behind a wall: %s" % str(through))


func test_the_crossbow_shoots_as_on_main_at_a_wall() -> void:
	await _compare_walls("crossbow")


func test_the_bow_shoots_nobody_behind_a_wall() -> void:
	await _compare_walls("bow")


func _compare(weapon: String) -> void:
	var table: Dictionary = {}
	if FileAccess.file_exists(TABLE):
		var read: Variant = JSON.parse_string(FileAccess.get_file_as_string(TABLE))
		table = read
	var wrong: Array[String] = []
	for pitch: float in [0.0, -0.3]:
		var got: Dictionary = await _shots(weapon, pitch)
		for case: String in got:
			var key: String = "%s|%s|%.1f" % [weapon, case, pitch]
			var row: Array = got[case]
			print("[SHOT] %s %s" % [key, JSON.stringify(row)])
			assert_false(row.is_empty(), "%s: a shot left" % key)
			var want: Array = table.get(key, [])
			if want.size() != row.size():
				wrong.append("%s has no recorded shot" % key)
				continue
			for i: int in range(row.size()):
				var a: float = row[i]
				var b: float = want[i]
				if absf(a - b) > (POSITION_M if i < 3 else SPEED_MPS):
					wrong.append("%s value %d: %.4f, main gave %.4f" % [key, i, a, b])
	assert_true(wrong.is_empty(), "%d values differ from main: %s" % [wrong.size(), str(wrong.slice(0, 10))])


func test_the_bow_shoots_as_on_main() -> void:
	await _compare("bow")


func test_the_crossbow_shoots_as_on_main() -> void:
	await _compare("crossbow")


func test_the_throwing_knife_flies_as_on_main() -> void:
	await _compare("throwing_knife")
