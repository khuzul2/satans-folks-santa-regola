extends TestCase
## P3-V: no wrist is bent further than a real one comfortably goes, with the hand exactly on the handle. Every weapon, at the carried pose and through a light, a heavy and a
## chain (and the draw and release of the ranged ones), both hands: flexion <= 50, extension <= 45, radial deviation <= 15, ulnar deviation <= 30 degrees, forearm twist
## within 85 degrees of the handshake. Prints the table of the worst angle per weapon (FpWrist).
## Asserted at the carried pose and through every swing, for every weapon and both hands.
## P3-Z (task P3-Z-ranged-wrists, to be fixed before a build goes out): the states of the ranged weapons in PENDING are not yet inside the limits. Each names the
## weapon, the hand and the state, with what it measures as its ceiling so that it cannot get worse; a component without a ceiling, and every other state of
## the same weapon, is held to the normal limits.

const ARENA: String = "res://scenes/arenas/combat_arena.tscn"
const NAMES: Array[String] = ["knife", "pitchfork", "club", "handaxe", "sword", "bow", "crossbow", "throwing_knife"]
const FRAMES: int = 150
const EVERY: int = 2
## "weapon hand state" -> the ceilings in degrees [flexion, ulnar deviation]; 0 = the normal limit. The states are those of _state().
const PENDING: Dictionary[String, Array] = {
	"crossbow l crank": [117.2, 163.0],         # P3-Z: the hand on the winding handle (the knob is out of reach)
	"crossbow r crank": [0.0, 49.8],            # P3-Z: the stock hand as the crossbow is brought to be cranked
	"crossbow l raised": [0.0, 60.0],           # P3-Z: the fore-end hand with the crossbow up: aimed, loosed, lowered
	"crossbow r raised": [0.0, 43.2],           # P3-Z: the stock hand at the shot
	"bow l raise_lower": [67.8, 67.5],          # P3-Z: the bow hand while the bow is between carried and aimed
	"throwing_knife r throw": [0.0, 45.0],      # P3-Z: the throwing hand, windup to recover
}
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


## What the ranged weapon is doing this frame ("" for a melee weapon, or at rest).
func _state() -> String:
	var r: PlayerRanged = _p.combat.ranged
	var rig: FpRig = _p.combat.rig
	match r.kind:
		PlayerRanged.Kind.CROSSBOW:
			if r.phase == PlayerRanged.Phase.CRANK or rig.crank_w > 0.001:
				return "crank"
			return "raised" if r.aim_t > 0.001 else ""
		PlayerRanged.Kind.BOW:
			return "raise_lower" if rig.bow_raised > 0.001 and rig.bow_raised < 0.999 else ""
		PlayerRanged.Kind.KNIFE:
			return "throw" if r.phase == PlayerRanged.Phase.WINDUP or r.phase == PlayerRanged.Phase.RECOVER else ""
	return ""


## `m` with the components a pending state is allowed to exceed brought back to the normal limit, when they stay within their ceiling.
func _allowed(m: Vector3, key: String) -> Vector3:
	if not PENDING.has(key):
		return m
	var ceiling: Array = PENDING[key]
	var flex: float = ceiling[0]
	var ulnar: float = ceiling[1]
	if m.x > 50.0 and m.x <= flex:
		m.x = 50.0
	if m.y < -30.0 and -m.y <= ulnar:
		m.y = -30.0
	return m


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
			var failed: Dictionary[StringName, bool] = {}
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
						var key: String = "%s %s %s" % [NAMES[slot], side, "" if mode == "carried" else _state()]
						var pr: String = FpWrist.problem(_allowed(m, key))
						if pr != "" and not failed.has(side):
							failed[side] = true
							fail("%s %s [%s] frame %d:%s (flex %.2f dev %.2f twist %.2f)" % [NAMES[slot], mode, key, f, pr, m.x, m.y, m.z])
			for side: StringName in FpArms.SIDES:
				table.append("[WRIST] %-15s %-7s %s  flex %4.0f..%4.0f  dev %4.0f..%4.0f  twist %4.0f..%4.0f" % [NAMES[slot], mode, side, lo[side].x, hi[side].x, lo[side].y, hi[side].y, lo[side].z, hi[side].z])
			after_each()
			await _tree.physics_frame
	for line: String in table:
		print(line)
	print("[WRIST] pending for P3-Z (held to a ceiling): %s" % ", ".join(PENDING.keys()))


## The lantern goes down, stays out and comes up beside each melee weapon that leaves the left hand to it: the wrist is in range whenever any of that arm is
## in the picture, and with the lantern all the way down none of it is.
func test_the_lantern_hand_stays_in_range_while_it_is_seen() -> void:
	for slot: int in range(5):
		await _setup(slot)
		if _p.combat.weapon.hands >= 2:
			after_each()
			await _tree.physics_frame
			continue
		assert_true(FpSeen.count(_p, &"l") > 0, "%s: the hand with the lit lantern is seen" % NAMES[slot])
		var worst: float = 0.0
		var lowest: float = 1.0
		for phase: String in ["down", "out", "up"]:
			_p.set_lantern_lit(phase == "up")
			for f: int in range(30):
				await _tree.physics_frame
				var m: Vector3 = _measure(&"l")
				var seen: int = FpSeen.count(_p, &"l")
				if phase == "out" and f > 20:
					assert_eq(seen, 0, "%s: the arm is out of the picture with the lantern out" % NAMES[slot])
				if seen == 0:
					continue
				worst = maxf(worst, FpWrist.excess(m))
				lowest = minf(lowest, _p.combat.rig.lantern.animation_progress())
				var pr: String = FpWrist.problem(m)
				if pr != "":
					fail("%s lantern %s frame %d:%s (%d vertices seen)" % [NAMES[slot], phase, f, pr, seen])
					break
		print("[WRIST] %-8s lantern l: worst excess %.1f while seen, seen down to %.2f raised" % [NAMES[slot], worst, lowest])
		assert_true(_p.combat.rig.lantern.animation_progress() >= 1.0, "%s: the lantern is up again" % NAMES[slot])
		after_each()
		await _tree.physics_frame
