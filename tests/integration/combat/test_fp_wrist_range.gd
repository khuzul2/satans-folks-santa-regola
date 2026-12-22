extends TestCase
## P3-V: no wrist is bent further than a real one comfortably goes, with the hand exactly on the handle. Every weapon, at the carried pose and through a light, a heavy and a
## chain (and the draw and release of the ranged ones), both hands: flexion <= 50, extension <= 45, radial deviation <= 15, ulnar deviation <= 30 degrees, forearm twist
## within 85 degrees of the handshake. Prints the table of the worst angle per weapon (FpWrist).
## P3-V: asserted for the weapon hand of the weapons of ACTIVE (their carried arm is authored, their swings made to fit). The weapons of PENDING and the lantern hand
## (its pose is not authored yet: radial deviation about 21 degrees) are measured and printed, not yet asserted.

const ARENA: String = "res://scenes/arenas/combat_arena.tscn"
const NAMES: Array[String] = ["knife", "pitchfork", "club", "handaxe", "sword", "bow", "crossbow", "throwing_knife"]
const FRAMES: int = 150
const EVERY: int = 2
const ACTIVE: Array[String] = ["sword", "club"]
const PENDING: Array[String] = ["knife", "pitchfork", "handaxe", "bow", "crossbow", "throwing_knife"]
const MODES: Array[String] = ["carried", "light", "heavy", "chain"]

var _root: Node
var _tree: SceneTree
var _p: Player


func after_each() -> void:
	if _root != null:
		_root.queue_free()
		_root = null


func _setup(slot: int) -> void:
	_tree = Engine.get_main_loop() as SceneTree
	Game.new_game(1)
	_root = Node.new()
	_tree.root.add_child(_root)
	var arena: CombatArena = (load(ARENA) as PackedScene).instantiate() as CombatArena
	arena.spawn_player = false
	_root.add_child(arena)
	_p = arena.spawn()
	_p.set_look(0.0, 0.0)
	_p.feed(PlayerCommand.new())
	_p.combat.equip_slot(slot)
	_p.combat.rig.interpolate_bones = false
	for i: int in range(50):
		await _tree.physics_frame


func _measure(side: StringName) -> Vector3:
	var arms: FpArms = _p.combat.rig.arms
	var up: Vector3 = arms.skeleton.global_transform.basis.inverse() * arms.global_transform.basis.y
	return FpWrist.measure(arms.sides[side], up.normalized())


func _geometry() -> String:
	var arms: FpArms = _p.combat.rig.arms
	var cam: Basis = _p.camera.global_transform.basis.inverse() * arms.skeleton.global_transform.basis
	var out: String = ""
	for side: StringName in FpArms.SIDES:
		var a: FpArms.ArmSide = arms.sides[side]
		var fore: Vector3 = (cam * (a.wrist - a.elbow)).normalized()
		var hand: Vector3 = (cam * (a.hand_tf.basis * FpWrist.hand_axes(a)[0])).normalized()
		var haft: Vector3 = (cam * a.grip_skel.basis.y).normalized()
		out += " %s fore(%.2f %.2f %.2f) hand(%.2f %.2f %.2f) haft(%.2f %.2f %.2f) wrist_cam(%s)" % [side, fore.x, fore.y, fore.z, hand.x, hand.y, hand.z, haft.x, haft.y, haft.z, str(_p.camera.global_transform.affine_inverse() * (arms.skeleton.global_transform * a.wrist))]
	return out


func _command(mode: String, f: int) -> PlayerCommand:
	var atk: Array[StringName] = [InputActions.ATTACK]
	var none: Array[StringName] = []
	var combat: PlayerCombat = _p.combat
	if mode == "light":
		return PlayerCommand.make(Vector2.ZERO, none, atk if f == 1 else none)
	if mode == "heavy":
		if f == 1:
			return PlayerCommand.make(Vector2.ZERO, atk, atk)
		if f < 40:
			return PlayerCommand.make(Vector2.ZERO, atk, none)
		return PlayerCommand.new()
	if mode == "chain":
		if f == 1 or (combat.phase == PlayerCombat.Phase.RECOVER and f % 7 == 0):
			return PlayerCommand.make(Vector2.ZERO, atk, atk)
	return PlayerCommand.new()


func test_every_wrist_stays_in_its_range() -> void:
	var table: Array[String] = []
	await _setup(0)
	for side: StringName in FpArms.SIDES:
		var arms0: FpArms = _p.combat.rig.arms
		print("[WRIST] rest %s: %s  axes %s" % [side, FpWrist.rest_measure(arms0.sides[side], Vector3.UP), FpWrist.hand_axes(arms0.sides[side])])
	after_each()
	for slot: int in range(NAMES.size()):
		for mode: String in MODES:
			await _setup(slot)
			var lo: Dictionary[StringName, Vector3] = {&"l": Vector3(999.0, 999.0, 999.0), &"r": Vector3(999.0, 999.0, 999.0)}
			var hi: Dictionary[StringName, Vector3] = {&"l": Vector3(-999.0, -999.0, -999.0), &"r": Vector3(-999.0, -999.0, -999.0)}
			var frames: int = 1 if mode == "carried" else FRAMES
			for f: int in range(frames):
				if mode != "carried":
					_p.feed(_command(mode, f))
					await _tree.physics_frame
				if f == 0 and mode == "carried":
					print("[WRIST] geometry %s: %s" % [NAMES[slot], _geometry()])
				if f % EVERY == 0:
					for side: StringName in FpArms.SIDES:
						var m: Vector3 = _measure(side)
						lo[side] = Vector3(minf(lo[side].x, m.x), minf(lo[side].y, m.y), minf(lo[side].z, m.z))
						hi[side] = Vector3(maxf(hi[side].x, m.x), maxf(hi[side].y, m.y), maxf(hi[side].z, m.z))
			for side: StringName in FpArms.SIDES:
				table.append("[WRIST] %-15s %-7s %s  flex %4.0f..%4.0f  dev %4.0f..%4.0f  twist %4.0f..%4.0f" % [NAMES[slot], mode, side, lo[side].x, hi[side].x, lo[side].y, hi[side].y, lo[side].z, hi[side].z])
				for ext: Vector3 in [lo[side], hi[side]]:
					var pr: String = FpWrist.problem(ext)
					if pr != "" and ACTIVE.has(NAMES[slot]) and side == FpRig.DEFAULT_HAND:
						fail("%s %s %s:%s (flex %.2f..%.2f dev %.2f..%.2f twist %.2f..%.2f)" % [NAMES[slot], mode, side, pr, lo[side].x, hi[side].x, lo[side].y, hi[side].y, lo[side].z, hi[side].z])
						break
			after_each()
			await _tree.physics_frame
	for line: String in table:
		print(line)
	print("[WRIST] pending (measured, not asserted): %s; the lantern hand of every weapon" % ", ".join(PENDING))
	for id: String in NAMES:
		assert_true(ACTIVE.has(id) != PENDING.has(id), "%s must be either active or pending" % id)
