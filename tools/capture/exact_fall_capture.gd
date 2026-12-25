extends CaptureRunner
## Pictures of exact severing, fallen bodies and flowing blood in the combat arena (needs a renderer).
## --part=axe: the player's own hand axe on a brigand: a killing blow to an arm, outside Ire.
## --part=part: in Ire, a brigand parted by the axe and a villager parted by the sword.
## --part=pile: two brigands fall one on the other; the blood runs and pools.
## --part=neck: the neck cut on the two bodies whose cut face lies farthest from the neck bone.
## godot <project> res://tools/capture/exact_fall_capture.tscn -- --part=axe --out=<dir> --size=640x360

const ARENA: String = "res://scenes/arenas/combat_arena.tscn"
const DT: float = 1.0 / 60.0
const AXE_SLOT: int = 3

var _arena: CombatArena
var _p: Player
var _spawn: Vector3


func _ready() -> void:
	hour = 12.0
	super._ready()


func _build_scene() -> void:
	Game.new_game(7)
	_arena = (load(ARENA) as PackedScene).instantiate() as CombatArena
	_arena.spawn_player = false
	var baked: Node = _arena.get_node_or_null("Environment")
	if baked != null and use_env:
		_arena.remove_child(baked)
		baked.free()
	world_root.add_child(_arena)
	Clock.hold(CombatArena.HOLD, false)
	_p = _arena.spawn()
	_p.set_physics_process(false)
	_spawn = (_arena.get_node("PlayerSpawn") as Marker3D).global_position + Vector3(0.0, 0.05, 6.0)
	_p.global_position = _spawn
	_p.set_look(0.0, -0.1)
	_p.combat.equip_slot(AXE_SLOT)
	_p.camera.make_current()
	BloodFx.ensure(world_root)
	viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	await _frames(10)
	_step(40)


func _frames(n: int) -> void:
	for i: int in range(n):
		await get_tree().physics_frame


func _step(n: int, held: Array[StringName] = [], pressed: Array[StringName] = []) -> void:
	var none: Array[StringName] = []
	for i: int in range(n):
		Clock.advance(DT)
		Soul.update_effects()
		var now: Array[StringName] = pressed if i == 0 else none
		_p.feed(PlayerCommand.make(Vector2.ZERO, held, now))
		_p._physics_process(DT)


func _shot(name_: String) -> void:
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	await save_shot(name_)
	viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED


func _run_shots() -> void:
	ExactCuts.enabled = true
	ExactCuts.tuning().wait_ticks_max = 100000
	match arg("part", "axe"):
		"axe":
			await _axe()
		"part":
			await _part()
		"pile":
			await _pile()
		"neck":
			await _neck()
		"stack":
			await _stack()


func _foe(id: StringName, at: Vector3, variant: int = 0) -> CombatActor:
	var foe: CombatActor = YardFights.spawn_one(_arena, id, at, _spawn, variant)
	await _frames(20)
	foe.set_physics_process(false)
	return foe


func _only(foe: CombatActor, parts: Array[Enums.BodyPart]) -> void:
	for z: HitZone in foe.zones:
		if not parts.has(z.part):
			z.collision_layer = 0
	await _frames(2)


## A heavy swing of what is in hand; `during` ticks after the blow lands the eyes' picture is taken.
func _heavy(foe: CombatActor, name_: String) -> void:
	var had: int = foe.hits_taken
	_p.stamina.value = 100.0
	var attack: Array[StringName] = [InputActions.ATTACK]
	_step(1, attack, attack)
	_step(34, attack)
	for i: int in range(60):
		_step(1)
		await get_tree().physics_frame
		if foe.hits_taken > had:
			break
	var e: ExactBody = foe.get_node_or_null(ExactBody.NAME) as ExactBody
	if e != null:
		e.flush()
	for i: int in range(3):
		_step(1)
		await get_tree().physics_frame
	if foe.hits_taken > had:
		await _shot(name_ + "_eyes")
	else:
		fail("no hit for " + name_)


func _look_from(target: Vector3, offset: Vector3, fov: float, name_: String) -> void:
	camera.make_current()
	point_camera(target + offset, target, fov)
	var lamp: OmniLight3D = OmniLight3D.new()                # the arena is dark: a plain lamp for the picture only
	lamp.omni_range = 6.0
	lamp.light_energy = 2.2
	lamp.light_color = Color(1.0, 0.95, 0.88)
	world_root.add_child(lamp)
	lamp.global_position = target + offset * 0.7 + Vector3(-0.4, 0.8, 0.0)
	await _shot(name_)
	lamp.queue_free()
	_p.camera.make_current()


func _axe() -> void:
	var foe: CombatActor = await _foe(&"en_brigand", _spawn + Vector3(0.0, 0.0, -0.95))
	await _only(foe, [Enums.BodyPart.ARM_L, Enums.BodyPart.ARM_R])
	foe.health = 1.0
	await _heavy(foe, "axe_limb")
	await _frames(90)
	var at: Vector3 = foe.global_position + Vector3(0.0, 0.3, 0.0)
	await _look_from(at, Vector3(1.3, 1.3, 1.3), 50.0, "axe_limb_after")
	var e: ExactBody = foe.get_node(ExactBody.NAME) as ExactBody
	var d: Dismemberment = foe.get_node("Dismemberment") as Dismemberment
	print("[CAPTURE] axe: mask %x exact %x piece %s" % [d.severed_mask, d.exact_mask, e.last_piece])
	if e.last_piece != null:
		await _look_from((e.last_piece as Node3D).global_position, Vector3(0.45, 0.5, 0.45), 45.0, "axe_limb_piece")


func _cede() -> void:
	_p.wounds._set_points(5)
	_p.wounds.note_combat()
	_step(2)
	var held: Array[StringName] = [InputActions.CEDE]
	_step(30, held)
	_step(1)


func _part() -> void:
	var at: Vector3 = _spawn + Vector3(0.0, 0.0, -1.0)
	var index: int = 0
	for entry: Array in [[&"en_brigand", AXE_SLOT, "brigand_axe"], [&"en_villager", 4, "villager_sword"]]:
		var id: StringName = entry[0]
		var slot: int = entry[1]
		var label: String = entry[2]
		var here: Vector3 = at + Vector3(2.6 * float(index), 0.0, 0.0)
		_p.global_position = _spawn + Vector3(2.6 * float(index), 0.0, 0.0)
		_p.set_look(0.0, -0.12)
		_p.combat.equip_slot(slot)
		_step(60)
		var foe: CombatActor = await _foe(id, here)
		await _only(foe, [Enums.BodyPart.TORSO])
		foe.health = 1.0
		_cede()
		await _heavy(foe, "part_" + label)
		_where(foe, label)
		await _frames(20)
		_where(foe, label)
		var e: ExactBody = foe.get_node_or_null(ExactBody.NAME) as ExactBody
		print("[CAPTURE] %s: ire %s piece %s" % [label, Soul.is_in_ire(), e != null and e.last_piece != null])
		await _shot("part_%s_eyes_later" % label)
		await _frames(90)
		_where(foe, label)
		await _look_from(here + Vector3(0.0, 0.2, -0.2), Vector3(1.5, 1.4, 1.1), 55.0, "part_%s_side" % label)
		index += 1


## Level distance from the eyes of each half's root bone and of the point of each nearest the eyes.
func _where(foe: CombatActor, label: String) -> void:
	var e: ExactBody = foe.get_node_or_null(ExactBody.NAME) as ExactBody
	if e == null or e.last_piece == null or foe.ragdoll == null:
		return
	var eye: Vector3 = _p.camera.global_position
	var upper: ActorRagdoll = e.last_piece.get_meta(&"ragdoll")
	var line: String = "[CAPTURE] %s off the eyes:" % label
	for half: ActorRagdoll in [upper, foe.ragdoll]:
		var near: float = INF
		for pb: PhysicalBone3D in half.bones:
			near = minf(near, Vector2(pb.global_position.x - eye.x, pb.global_position.z - eye.z).length())
		var at: Vector3 = half.bones[0].global_position
		line += " %s first %.2f nearest %.2f height %.2f;" % ["upper" if half == upper else "lower",
				Vector2(at.x - eye.x, at.z - eye.z).length(), near, at.y]
	print(line)


func _pile() -> void:
	var at: Vector3 = _spawn + Vector3(0.0, 0.0, -2.0)
	var first: CombatActor = await _foe(&"en_brigand", at)
	ExactCutProbe.six(first)
	first.set_physics_process(true)
	var info: HitInfo = HitInfo.new()
	info.direction = Vector3(1.0, 0.0, 0.0)
	first.die(info)
	await _frames(100)
	var second: CombatActor = await _foe(&"en_villager", at + Vector3(0.1, 0.0, 0.85))
	ExactCutProbe.six(second)
	ExactCutProbe.sever_right_arm(second, ExactBody.of(second), _p.camera.global_position)
	ExactBody.of(second).flush()
	await _frames(90)
	var chest: Vector3 = second.global_position + Vector3(0.0, 1.2, 0.0)
	await _look_from(chest, second.forward() * 1.4 + Vector3(0.3, 0.2, 0.0), 45.0, "blood_standing")
	await _frames(600)
	var bone: PackedVector3Array = ExactBody.bone_line(second.skeleton, DismemberRules.ARM_UP_R)
	var stump: Vector3 = second.skeleton.global_transform * bone[0] + Vector3(0.0, -0.2, 0.0)
	var out: Vector3 = (stump - second.global_position) * Vector3(1.0, 0.0, 1.0)
	await _look_from(stump, (out.normalized() * 0.8 + second.forward() * 0.6).normalized() * 0.95, 45.0, "blood_stump")
	second.set_physics_process(true)
	info.direction = Vector3(0.0, 0.0, -1.0)                   # onto the first, which lies 0.85 m on
	second.die(info)
	await _frames(150)
	var low: Vector3 = at + Vector3(0.0, 0.2, 0.0)
	await _look_from(low, Vector3(1.6, 1.4, 1.0), 55.0, "pile_fallen")
	await _frames(600)
	await _look_from(low, Vector3(1.6, 1.4, 1.0), 55.0, "pile_pooled")
	await _look_from(low, Vector3(0.05, 2.8, 0.4), 55.0, "pile_top")
	for foe: CombatActor in [first, second]:
		var heights: Array[String] = []
		for pb: PhysicalBone3D in foe.ragdoll.bones:
			heights.append("%s %.2f" % [pb.get(&"bone_name"), pb.global_position.y])
		print("[CAPTURE] heights ", heights)
	await _look_from(low, Vector3(1.7, 0.35, 0.2), 45.0, "pile_low_x")
	await _look_from(low, Vector3(0.1, 0.4, 1.7), 45.0, "pile_low_z")
	print("[CAPTURE] pile: drips %d fed %s %s" % [ExactBody.of(second).drips, ExactBody.of(first).pools_fed, ExactBody.of(second).pools_fed])


## Six die one after the other on the same spot.
func _stack() -> void:
	var at: Vector3 = _spawn + Vector3(0.0, 0.0, -2.0)
	var foes: Array[CombatActor] = []
	for i: int in range(6):
		var foe: CombatActor = await _foe(&"en_brigand" if i % 2 == 0 else &"en_villager", at)
		ExactCutProbe.six(foe)
		foe.set_physics_process(true)
		var info: HitInfo = HitInfo.new()
		info.direction = Vector3(sin(float(i) * 2.4), 0.0, cos(float(i) * 2.4)) * 0.15
		foe.die(info)
		foes.append(foe)
		await _frames(90)
	await _frames(300)
	var line: String = "[CAPTURE] stack chest heights"
	for foe: CombatActor in foes:
		for pb: PhysicalBone3D in foe.ragdoll.bones:
			if pb.get(&"bone_name") == "spine_01":
				line += " %.2f" % pb.global_position.y
	print(line)
	var mid: Vector3 = at + Vector3(0.0, 0.2, 0.0)
	await _look_from(mid, Vector3(1.9, 0.55, 0.5), 45.0, "stack_low_x")
	await _look_from(mid, Vector3(0.4, 0.7, 1.9), 45.0, "stack_low_z")
	await _look_from(mid, Vector3(1.2, 1.7, 1.0), 50.0, "stack_high")


func _neck() -> void:
	var index: int = 0
	for entry: Array in [[&"en_struck", 2, "struck_c"], [&"en_elite_struck", 0, "elite_struck"]]:
		var id: StringName = entry[0]
		var variant: int = entry[1]
		var label: String = entry[2]
		var at: Vector3 = _spawn + Vector3(2.5 * float(index), 0.0, -1.5)
		index += 1
		var foe: CombatActor = await _foe(id, at, variant)
		var e: ExactBody = ExactBody.of(foe)
		print("[CAPTURE] neck %s body %s" % [label, e._body.mesh])
		var line: PackedVector3Array = ExactBody.bone_line(foe.skeleton, DismemberRules.HEAD)
		var point: Vector3 = foe.skeleton.global_transform * line[0].lerp(line[1], 0.45)
		var blow: BladePlane.Blow = BladePlane.Blow.new()
		blow.wound = ExactCuts.tuning().class_for(&"wpn_sword", Enums.TAG_SLASH)
		blow.may_sever = true
		blow.plane = Plane(Vector3(0.1, 1.0, 0.0).normalized(), point)
		blow.eye = point + foe.forward() * 1.2
		blow.along = Vector3.RIGHT
		blow.contact = point
		blow.drawn = [PackedVector3Array([point - Vector3.RIGHT * 0.3, point + Vector3.RIGHT * 0.3])]
		var info: HitInfo = HitInfo.new()
		info.attacker_id = &"player"
		info.kind = Enums.MoveKind.HEAVY
		info.damage = 42.0
		info.tags = Enums.TAG_SLASH
		info.is_ire = true
		info.direction = -foe.forward()
		var result: HitResult = HitResult.new()
		result.outcome = Enums.HitOutcome.HIT
		result.part = Enums.BodyPart.HEAD
		result.killed = true
		result.damage_dealt = 40.0
		e.on_hit(blow, info, result)
		e.flush()
		var side: Vector3 = foe.forward().cross(Vector3.UP).normalized()
		await _frames(2)
		await _look_from(point, side * 1.3 + foe.forward() * 0.3, 40.0, "neck_%s" % label)
