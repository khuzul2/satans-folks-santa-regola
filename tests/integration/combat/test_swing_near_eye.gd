extends TestCase
## P3-V: the drawn melee weapon never comes at the eye. Through every light, heavy and chain swing and the way back, with a training post in front and without,
## no part of the weapon is nearer the eye than the artist's own track of that move (and of the move it comes out of, and the carried pose) has it, less
## NEAR_MARGIN_M, and it covers no more of the picture than it does there, plus SHARE_MARGIN. Both are measured on the weapon's meshes, the reference by
## standing the same meshes at the frames of fp_arms_swings.json.

const ARENA: String = "res://scenes/arenas/combat_arena.tscn"
const MELEE: Array[StringName] = [&"wpn_knife", &"wpn_pitchfork", &"wpn_club", &"wpn_handaxe", &"wpn_sword"]   # in slot order
const TICKS: Dictionary[String, int] = {"light": 60, "heavy": 110, "chain": 150}
const NEAR_MARGIN_M: float = 0.04
const SHARE_MARGIN: float = 0.05
const GRID: Vector2i = Vector2i(48, 27)
const EVERY: int = 2                        # ticks between samples
const TRACK_ROWS: int = 40                  # moments a track is read at

var _root: Node
var _p: Player
var _tree: SceneTree
var _faces: PackedVector3Array              # the weapon's triangles, in the anchor's space


func after_each() -> void:
	if _root != null:
		_root.queue_free()
		_root = null


func _setup(slot: int, target: bool) -> void:
	_tree = Engine.get_main_loop() as SceneTree
	Game.new_game(1)
	_root = Node.new()
	_tree.root.add_child(_root)
	var arena: CombatArena = (load(ARENA) as PackedScene).instantiate() as CombatArena
	arena.spawn_player = false
	_root.add_child(arena)
	_p = arena.spawn()
	if target:
		var post: Node3D = arena.get_node("Posts/Post3") as Node3D
		_p.global_position = post.global_position + Vector3(0.0, 0.05, 0.9)
	_p.set_look(0.0, 0.0)
	_p.feed(PlayerCommand.new())
	_p.combat.equip_slot(slot)
	_p.combat.rig.interpolate_bones = false
	_p.combat.rig.layers_on = false
	for i: int in range(60):
		await _tree.physics_frame


func _read_faces() -> PackedVector3Array:
	var rig: FpRig = _p.combat.rig
	var inv: Transform3D = rig.anchor.global_transform.affine_inverse()
	var out: PackedVector3Array = PackedVector3Array()
	for found: Node in rig.model.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = found as MeshInstance3D
		if mi.mesh != null and mi.is_visible_in_tree():
			for v: Vector3 in mi.mesh.get_faces():
				out.append(inv * (mi.global_transform * v))
	return out


## [distance from the eye of the nearest point (m), share of the picture covered] of the triangles `faces` at `tf` (camera space).
func _measure(tf: Transform3D, faces: PackedVector3Array) -> Vector2:
	var feel: CombatFeel = _p.combat.rig.feel
	var tw: float = tan(deg_to_rad(_p.camera.fov * 0.5))
	var f: float = maxf(tw / tan(deg_to_rad(feel.vm_fov_deg * 0.5)), 1.0)
	var push: float = feel.vm_ref_depth_m * (f - 1.0)
	var near: float = 1.0e9
	var cells: PackedByteArray = PackedByteArray()
	cells.resize(GRID.x * GRID.y)
	var corner: PackedVector2Array = PackedVector2Array([Vector2.ZERO, Vector2.ZERO, Vector2.ZERO])
	for i: int in range(0, faces.size(), 3):
		var seen: bool = true
		var p: PackedVector3Array = PackedVector3Array([tf * faces[i], tf * faces[i + 1], tf * faces[i + 2]])
		for k: int in range(3):
			var depth: float = push - p[k].z
			if depth < 0.03:
				seen = false
				break
			var s: float = f * feel.vm_scale / (depth * tw)
			corner[k] = Vector2((0.5 + 0.5 * p[k].x * s * 9.0 / 16.0) * GRID.x, (0.5 - 0.5 * p[k].y * s) * GRID.y)
		for k: int in range(3):
			near = minf(near, Geometry3D.get_closest_point_to_segment(Vector3.ZERO, p[k], p[(k + 1) % 3]).length())
		if not seen:
			continue
		var lo: Vector2 = corner[0].min(corner[1]).min(corner[2]).max(Vector2.ZERO)
		var hi: Vector2 = corner[0].max(corner[1]).max(corner[2]).min(Vector2(GRID) - Vector2(0.001, 0.001))
		for y: int in range(int(lo.y), int(hi.y) + 1 if hi.y >= lo.y else int(lo.y)):
			for x: int in range(int(lo.x), int(hi.x) + 1 if hi.x >= lo.x else int(lo.x)):
				if cells[y * GRID.x + x] == 0 and Geometry2D.point_is_inside_triangle(Vector2(x + 0.5, y + 0.5), corner[0], corner[1], corner[2]):
					cells[y * GRID.x + x] = 1
	return Vector2(near, float(cells.count(1)) / float(cells.size()))


## The nearest and the widest the artist's track of `move` has the weapon.
func _track_bounds(move: StringName) -> Vector2:
	var track: SwingTrack = SwingTrack.find(move, "forward")
	assert_not_null(track, "%s has an authored track" % move)
	var out: Vector2 = Vector2(1.0e9, 0.0)
	for i: int in range(TRACK_ROWS + 1):
		var got: Vector2 = _measure(track.sample(float(i) / TRACK_ROWS).frame, _faces)
		out = Vector2(minf(out.x, got.x), maxf(out.y, got.y))
	return out


func _command(mode: String, f: int) -> PlayerCommand:
	var atk: Array[StringName] = [InputActions.ATTACK]
	var none: Array[StringName] = []
	if mode == "light" and f == 0:
		return PlayerCommand.make(Vector2.ZERO, none, atk)
	if mode == "heavy" and f < 40:
		return PlayerCommand.make(Vector2.ZERO, atk, atk if f == 0 else none)
	if mode == "chain" and (f == 0 or (_p.combat.phase == PlayerCombat.Phase.RECOVER and f % 7 == 0)):
		return PlayerCommand.make(Vector2.ZERO, atk, atk)
	return PlayerCommand.new()


func _swing(slot: int, mode: String, target: bool) -> void:
	await _setup(slot, target)
	var rig: FpRig = _p.combat.rig
	_faces = _read_faces()
	var carried: Vector2 = _measure(_p.camera.global_transform.affine_inverse() * rig.anchor.global_transform, _faces)
	var bounds: Dictionary[StringName, Vector2] = {}
	var move: StringName = &""
	var before: StringName = &""
	var worst_near: float = 1.0e9          # how much nearer than allowed, negative is too near
	var worst_share: float = 1.0e9
	var said_near: String = ""
	var said_share: String = ""
	for f: int in range(TICKS[mode]):
		_p.feed(_command(mode, f))
		await _tree.physics_frame
		if _p.combat.move != null and _p.combat.phase != PlayerCombat.Phase.NONE and _p.combat.move.id != move:
			before = move
			move = _p.combat.move.id
		if f % EVERY != 0 or move == &"":
			continue
		var ref: Vector2 = carried
		# a held press draws the heavy's draw-back from its first tick, while the move is still the light one
		var drawn_back: StringName = _p.combat.weapon.move_ids[3] if _p.combat._drew_back else &""
		for id: StringName in [move, before, drawn_back]:
			if id == &"":
				continue
			if not bounds.has(id):
				bounds[id] = _track_bounds(id)
			ref = Vector2(minf(ref.x, bounds[id].x), maxf(ref.y, bounds[id].y))
		var got: Vector2 = _measure(_p.camera.global_transform.affine_inverse() * rig.anchor.global_transform, _read_faces())
		var spare_near: float = got.x - (ref.x - NEAR_MARGIN_M)
		var spare_share: float = ref.y + SHARE_MARGIN - got.y
		if spare_near < worst_near:
			worst_near = spare_near
			said_near = "tick %d %s: %.3f m from the eye, the track %.3f (pull %.2f)" % [f, move, got.x, ref.x, rig.wall_pull]
		if spare_share < worst_share:
			worst_share = spare_share
			said_share = "tick %d %s: covers %.2f of the picture, the track %.2f (pull %.2f)" % [f, move, got.y, ref.y, rig.wall_pull]
	var tag: String = "%s %s %s" % [MELEE[slot], mode, "post" if target else "open"]
	print("[P3V] near eye %s: %s | %s" % [tag, said_near, said_share])
	assert_true(move != &"", "%s: a swing was made" % tag)
	assert_true(worst_near >= 0.0, "%s: %s" % [tag, said_near])
	assert_true(worst_share >= 0.0, "%s: %s" % [tag, said_share])
	after_each()
	await _tree.physics_frame


func test_no_swing_comes_at_the_eye_in_the_open() -> void:
	for slot: int in range(MELEE.size()):
		for mode: String in TICKS:
			await _swing(slot, mode, false)


func test_no_swing_comes_at_the_eye_before_a_training_post() -> void:
	for slot: int in range(MELEE.size()):
		for mode: String in TICKS:
			await _swing(slot, mode, true)
