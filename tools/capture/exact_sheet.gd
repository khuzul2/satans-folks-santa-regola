extends CaptureRunner
## Contact sheets of the exact wounds (needs a renderer). --part=bodies: every body of every adult human enemy, by day, with
## a gash on the chest, one on the upper arm, a stab in the belly, a crushed patch on the other side and a gash on the head;
## two tiles per body (front, head), named NN_<body>_{a,b}.png.
## --part=weapons: the player strikes or shoots one brigand with each weapon through the game's own commands; each wound at
## night under the lantern and by day, named w<slot>_{night,day}.png.
## godot <project> res://tools/capture/exact_sheet.tscn -- --part=bodies|weapons --out=<dir> --size=480x540 [--from=0 --to=22]

const ARENA: String = "res://scenes/arenas/combat_arena.tscn"
const BODIES: Array[Array] = [
	[&"en_brigand", 0], [&"en_brigand", 1], [&"en_brigand", 2], [&"en_elite_brigand", 0], [&"en_watchman", 0],
	[&"en_villager", 0], [&"en_villager", 1], [&"en_villager", 2], [&"en_villager", 3], [&"en_villager", 4],
	[&"en_penitent", 0], [&"en_sister", 0], [&"en_thrall", 0], [&"en_cross_bearer", 0], [&"en_struck", 0], [&"en_struck", 1],
	[&"en_struck", 2], [&"en_elite_struck", 0], [&"en_revived", 0], [&"en_revived", 1], [&"en_revived", 2], [&"en_elite_revived", 0]]

const DT: float = 1.0 / 60.0
const WEAPONS: Array[String] = ["knife", "pitchfork", "club", "handaxe", "sword", "bow", "crossbow", "throwing_knife"]
const AT_M: Array[float] = [0.8, 1.5, 0.95, 0.95, 1.0, 4.0, 4.0, 4.0]     # nearer, a bow is a stab
const BOW: int = 5

var _p: Player
var _arena: CombatArena
var _spawn: Vector3
var _placed: Array[PackedVector3Array] = []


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
	_spawn = (_arena.get_node("PlayerSpawn") as Marker3D).global_position + Vector3(0.0, 0.05, 6.0)
	BloodFx.ensure(world_root)
	await get_tree().physics_frame


func _run_shots() -> void:
	ExactCuts.enabled = true
	if arg("part", "bodies") == "weapons":
		for slot: int in range(arg("from", "0").to_int(), mini(arg("to", "99").to_int(), WEAPONS.size())):
			await _weapon(slot)
		return
	apply_hour(12.0)
	for i: int in range(arg("from", "0").to_int(), mini(arg("to", "99").to_int(), BODIES.size())):
		var id: StringName = BODIES[i][0]
		var variant: int = BODIES[i][1]
		await _body(i, id, variant)


func _body(index: int, id: StringName, variant: int) -> void:
	viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	var foe: CombatActor = YardFights.spawn_one(_arena, id, _spawn + Vector3(0.0, 0.0, -1.5), _spawn, variant)
	for i: int in range(20):
		await get_tree().physics_frame
	foe.set_physics_process(false)
	var cutter: Dismemberment = foe.get_node("Dismemberment") as Dismemberment
	var body_name: String = String(MeshSlicer.body_name(cutter.body_mesh().mesh))
	var sk: Skeleton3D = foe.skeleton
	var front: Vector3 = foe.forward()
	var side: Vector3 = front.cross(Vector3.UP).normalized()
	var trunk: PackedVector3Array = _line(sk, DismemberRules.TORSO)
	var chest: Vector3 = trunk[0].lerp(trunk[1], 0.6)
	var arm: PackedVector3Array = _line(sk, DismemberRules.ARM_UP_L)
	var mid: Vector3 = arm[0].lerp(arm[1], 0.55)
	var head: PackedVector3Array = _line(sk, DismemberRules.HEAD)
	var face: Vector3 = head[0].lerp(head[1], 0.5)
	var exact: ExactBody = ExactBody.of(foe)
	_placed.clear()
	var out: PackedStringArray = PackedStringArray()
	var eye: Vector3 = chest + front * 1.25 + Vector3(0.0, 0.3, 0.0)
	var flat: Vector3 = (side - Vector3.UP * 0.45).normalized()
	out.append("chest=" + _cut(exact, eye, chest + Vector3(0.0, 0.03, 0.0), front.cross(flat).normalized(), flat, Enums.BodyPart.TORSO))
	var axis: Vector3 = (arm[1] - arm[0]).normalized()
	out.append("arm=" + _cut(exact, mid + front * 1.2 + Vector3(0.0, 0.2, 0.0), mid, axis, axis.cross(front).normalized(), Enums.BodyPart.ARM_L))
	var belly: Vector3 = trunk[0].lerp(trunk[1], 0.15) + side * 0.07
	out.append("stab=" + _poke(exact, eye, belly, ExactCuts.tuning().class_for(&"wpn_bow", Enums.TAG_PIERCE), Enums.BodyPart.TORSO))
	var breast: Vector3 = trunk[0].lerp(trunk[1], 0.72) - side * 0.11
	out.append("crush=" + _poke(exact, eye, breast, ExactCuts.tuning().class_for(&"wpn_club", Enums.TAG_BLUNT), Enums.BodyPart.TORSO))
	out.append("head=" + _cut(exact, face + front * 1.1, face, Vector3.UP, (side - Vector3.UP * 0.35).normalized(), Enums.BodyPart.HEAD))
	exact.wounds.tick(0.0)
	print("[CAPTURE] %02d %s %s %s wounds=%d" % [index, id, body_name, " ".join(out), exact.wounds.count()])
	camera.make_current()
	for k: int in range(2):
		if k == 0:
			point_camera(chest + front * 1.25 + Vector3(0.0, 0.12, 0.0), chest + Vector3(0.0, -0.06, 0.0), 45.0)
		else:
			point_camera(face + front * 0.8 + side * 0.2, face, 32.0)
		for f: int in range(6):
			await get_tree().physics_frame
		viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
		await RenderingServer.frame_post_draw
		if k == 0:
			for w: int in range(_placed.size()):
				var spots: PackedStringArray = PackedStringArray()
				for at: Vector3 in _placed[w]:
					spots.append(str(Vector2i(camera.unproject_position(sk.global_transform * at))))
				print("[CAPTURE]   wound %d at %s" % [w, " ".join(spots)])
		viewport.get_texture().get_image().save_png(out_dir.path_join("%02d_%s_%s.png" % [index, body_name, "a" if k == 0 else "b"]))
		viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	foe.free()
	DismemberGuard.clear()
	await get_tree().physics_frame


func _line(sk: Skeleton3D, segment: int) -> PackedVector3Array:
	var line: PackedVector3Array = ExactBody.bone_line(sk, segment)
	return PackedVector3Array([sk.global_transform * line[0], sk.global_transform * line[1]])


## A light sword blow whose blade, seen from `eye`, lies along `lie` over `at` and cuts along `sweep`.
func _cut(exact: ExactBody, eye: Vector3, at: Vector3, lie: Vector3, sweep: Vector3, part: Enums.BodyPart) -> String:
	var near: Vector3 = at + (eye - at).normalized() * 0.18
	var lean: Vector3 = lie.normalized()
	var now: PackedVector3Array = PackedVector3Array([near - lean * 0.3, near + lean * 0.3])
	var before: PackedVector3Array = PackedVector3Array([now[0] - sweep * 0.15, now[1] - sweep * 0.15])
	var blow: BladePlane.Blow = BladePlane.make(before, now, eye, Vector3.UP)
	blow.contact = at
	blow.wound = ExactCuts.tuning().class_for(&"wpn_sword", Enums.TAG_SLASH)
	return _land(exact, blow, part, Enums.TAG_SLASH)


func _poke(exact: ExactBody, eye: Vector3, at: Vector3, wound_class: ExactWoundClass, part: Enums.BodyPart) -> String:
	return _land(exact, BladePlane.point(eye, at - eye, at, wound_class), part, wound_class.tags)


func _land(exact: ExactBody, blow: BladePlane.Blow, part: Enums.BodyPart, tags: int) -> String:
	var info: HitInfo = HitInfo.new()
	info.attacker_id = &"player"
	info.kind = Enums.MoveKind.LIGHT
	info.damage = 24.0
	info.tags = tags
	info.point = blow.contact
	info.direction = blow.contact - blow.eye
	var result: HitResult = HitResult.new()
	result.outcome = Enums.HitOutcome.HIT
	result.part = part
	result.damage_dealt = 24.0
	if not exact.on_hit(blow, info, result):
		return "-"
	_placed.append(exact.last_posed.duplicate())
	return "y"


# ------------------------------------------------------------------------------------------ part: weapons
func _step(n: int, held: Array[StringName] = [], pressed: Array[StringName] = []) -> void:
	var none: Array[StringName] = []
	for i: int in range(n):
		Clock.advance(DT)
		Soul.update_effects()
		var now: Array[StringName] = pressed if i == 0 else none
		_p.feed(PlayerCommand.make(Vector2.ZERO, held, now))
		_p._physics_process(DT)


## One attack by the player's own commands; true when `a` took a blow.
func _attack(slot: int, a: CombatActor) -> bool:
	for i: int in range(6):
		_p.stamina.value = 100.0
		_p.stamina.winded_left = 0.0
		var attack: Array[StringName] = [InputActions.ATTACK]
		if slot < BOW:
			_step(1, attack, attack)
			_step(45)
		else:
			var aim: Array[StringName] = [InputActions.BLOCK]
			var both: Array[StringName] = [InputActions.BLOCK, InputActions.ATTACK]
			_step(20, aim, aim)
			_step(1, both, attack)
			_step(80 if slot == BOW else 30, both)
			_step(5, aim)
		for k: int in range(40):
			await get_tree().physics_frame
			if a.hits_taken > 0:
				return true
		_step(150)
	return false


func _weapon(slot: int) -> void:
	viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	ProjectilePool.reset()
	Rng.configure(99, 1)                          # (a seed at which no shaft breaks on the hit)
	_p = _arena.spawn()
	_p.set_physics_process(false)
	_p.global_position = _spawn
	_p.set_look(0.0, -0.12)
	_p.set_lantern_lit(true)
	_p.combat.equip_slot(slot)
	for i: int in range(3):
		await get_tree().physics_frame
	_step(40)
	var foe: CombatActor = YardFights.spawn_one(_arena, &"en_brigand", _spawn + Vector3(0.0, 0.0, -AT_M[slot]), _spawn, 0)
	for i: int in range(20):
		await get_tree().physics_frame
	foe.set_physics_process(false)
	foe.health = 1000.0
	for z: HitZone in foe.zones:
		if z.part != Enums.BodyPart.TORSO:
			z.collision_layer = 0
	await get_tree().physics_frame
	var landed: bool = await _attack(slot, foe)
	_step(60)
	for i: int in range(90):                      # blood in the air settles, the wound starts to run
		Clock.advance(DT)
		await get_tree().physics_frame
	var exact: ExactBody = foe.get_node_or_null(ExactBody.NAME) as ExactBody
	var count: int = exact.wounds.count() if exact != null else 0
	print("[CAPTURE] %s landed=%s wounds=%d points=%d" % [WEAPONS[slot], str(landed), count, exact.last_posed.size() if count > 0 else 0])
	if count > 0:
		exact.wounds.tick(0.0)
		var at: Vector3 = foe.skeleton.global_transform * exact.last_posed[floori(float(exact.last_posed.size()) / 2.0)]
		for node: Node in _p.find_children("*", "GeometryInstance3D", true, false):
			(node as GeometryInstance3D).visible = false      # the arms and the weapon, not the lantern's light
		_p.global_position = foe.global_position + foe.forward() * 1.1      # the lantern at sword distance for every weapon
		camera.make_current()
		for k: int in range(2):
			apply_hour(23.0 if k == 0 else 12.0)
			var aside: float = 0.45 if slot >= BOW else 0.0      # a shaft seen end on is a dot
			var side: Vector3 = foe.forward().cross(Vector3.UP).normalized()
			point_camera(at + foe.forward() * 0.85 + side * aside + Vector3(0.0, 0.18, 0.0), at, 42.0)
			viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS      # blood in the air falls only while drawn
			for f: int in range(14):
				Clock.advance(DT)
				await get_tree().physics_frame
			viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
			await RenderingServer.frame_post_draw
			viewport.get_texture().get_image().save_png(out_dir.path_join("w%d_%s_%s.png" % [slot, WEAPONS[slot], "night" if k == 0 else "day"]))
			viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	foe.free()
	_p.free()
	DismemberGuard.clear()
	await get_tree().physics_frame
