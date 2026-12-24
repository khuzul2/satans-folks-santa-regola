extends TestCase
## P3-Z3: the crossbow nose to a wall, aimed and shot: no part of an arm or a hand is drawn huge (one huge thumb filled the corner).

const ARENA: String = "res://scenes/arenas/combat_arena.tscn"
const DT: float = 1.0 / 60.0
const CROSSBOW_SLOT: int = 6
const NEAR_M: float = 0.2                   # view-model depth; a carried weapon's hands are at 0.25 and more, the thumb of the playtest was at 0.06
const NONE: Array[StringName] = []
const BLOCK: Array[StringName] = [InputActions.BLOCK]
const BOTH: Array[StringName] = [InputActions.ATTACK, InputActions.BLOCK]

var _tree: SceneTree
var _root: Node3D
var _p: Player


func after_each() -> void:
	ProjectilePool.reset()
	if _root != null:
		_root.queue_free()
		_root = null


func _setup(wall_at: float) -> void:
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
	_p.set_look(0.0, 0.0)
	_p.feed(PlayerCommand.new())
	_p.combat.equip_slot(CROSSBOW_SLOT)
	for i: int in range(3):
		await _tree.physics_frame
	_step(60, NONE, NONE)
	if not _p.ranged.loaded:
		_step(1, [InputActions.ATTACK], [InputActions.ATTACK])
		_step(int(Projectile.tuning().crank_s * 60.0) + 40, NONE, NONE)
	var body: StaticBody3D = StaticBody3D.new()
	body.collision_layer = Layers.WORLD
	var col: CollisionShape3D = CollisionShape3D.new()
	var box: BoxShape3D = BoxShape3D.new()
	box.size = Vector3(6.0, 6.0, 0.2)
	col.shape = box
	body.add_child(col)
	_root.add_child(body)
	body.global_position = _p.camera.global_position + Vector3(0.0, 0.0, -(wall_at + 0.1))
	for i: int in range(3):
		await _tree.physics_frame


func _step(n: int, held: Array[StringName], pressed: Array[StringName]) -> void:
	for i: int in range(n):
		_p.feed(PlayerCommand.make(Vector2.ZERO, held, pressed if i == 0 else NONE))
		_p._physics_process(DT)


## [the depth of the nearest seen skin vertex of either arm, how many are nearer than NEAR_M].
func _near() -> Array:
	var nearest: float = 9.0
	var count: int = 0
	for side: StringName in [&"l", &"r"]:
		for d: float in FpSeen.depths(_p, side):
			nearest = minf(nearest, d)
			if d < NEAR_M:
				count += 1
	return [nearest, count]


## Vertices of the drawn weapon inside the view, by the projection of shaders/inc/viewmodel.gdshaderinc.
func _weapon_seen() -> int:
	var feel: CombatFeel = _p.combat.rig.feel
	var tw: float = tan(deg_to_rad(_p.camera.fov * 0.5))
	var f: float = maxf(tw / tan(deg_to_rad(feel.vm_fov_deg * 0.5)), 1.0)
	var seen: int = 0
	for n: Node in _p.combat.rig.anchor.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = n as MeshInstance3D
		if not mi.is_visible_in_tree() or mi.mesh == null or mi.skin != null:
			continue
		var cam: Transform3D = _p.camera.global_transform.affine_inverse() * mi.global_transform
		for si: int in range(mi.mesh.get_surface_count()):
			var verts: PackedVector3Array = mi.mesh.surface_get_arrays(si)[Mesh.ARRAY_VERTEX]
			for v: Vector3 in verts:
				var at: Vector3 = cam * v
				var depth: float = feel.vm_ref_depth_m * (f - 1.0) - at.z
				if depth <= 0.0:
					continue
				var k: float = f * feel.vm_scale / (depth * tw)
				if absf(at.x * k / FpSeen.ASPECT) <= 1.0 and absf(at.y * k) <= 1.0:
					seen += 1
	return seen


func test_nothing_of_the_arms_comes_up_to_the_eye_when_shooting_nose_to_a_wall() -> void:
	for wall_at: float in [0.36, 0.45, 0.6]:
		await _setup(wall_at)
		var bad: Array[String] = []
		for i: int in range(260):           # the playtest's: aim, attack held (the shot, then the crank), released, then nothing
			var held: Array[StringName] = BOTH if i >= 20 and i < 110 else (BLOCK if i < 160 else NONE)
			_step(1, held, held if i == 0 or i == 20 else NONE)
			if i % 5 == 0:
				var near: Array = _near()
				var nearest: float = near[0]
				if nearest < NEAR_M and bad.size() < 6:
					bad.append("tick %d: %.3f m" % [i, nearest])
				var skin: int = FpSeen.count(_p, &"l") + FpSeen.count(_p, &"r")
				var steel: int = _weapon_seen()
				if i >= 10 and skin + steel > 0 and bad.size() < 6:          # the pull is at its end, aimed or carried
					bad.append("tick %d: %d skin and %d weapon vertices in the picture" % [i, skin, steel])
		assert_eq(_p.ranged.shots_fired, 1, "%.2f: shot" % wall_at)
		assert_true(bad.is_empty(), "wall at %.2f m: %s" % [wall_at, str(bad)])
