extends AiTestBase
## P2-G: the knife's moves reach the belly of a still villager at the weapon's stated reach (the playtest: the light blows missed
## two in three, the heavy one never landed).

const KNIFE_SLOT: int = 0
const NONE: Array[StringName] = []
const ATTACK: Array[StringName] = [InputActions.ATTACK]

const AIM_DROP_M: float = 0.45          # the view aims at the belly, not at the chest

var _hits: int = 0
var _by_move: Dictionary[StringName, int] = {}
var _tried: Dictionary[StringName, int] = {}


func _on_hit(info: HitInfo, _result: HitResult, _pt: Vector3) -> void:
	_hits += 1
	_by_move[info.move_id] = _by_move.get(info.move_id, 0) + 1


func _stand_at(target: CombatActor, dist: float) -> void:
	var dir: Vector3 = Vector3(0.0, 0.0, 1.0)
	player.global_position = Vector3(target.global_position.x, 0.05, target.global_position.z) + dir * dist
	player.velocity = Vector3.ZERO
	var chest: Vector3 = target.chest()
	var eye: float = player.camera.global_position.y
	player.set_look(0.0, -atan2(eye - (chest.y - AIM_DROP_M), maxf(dist, 0.5)))


## One swing (a press, or a hold for the heavy blow) at `dist`; true when it landed.
func _swing(target: CombatActor, dist: float, heavy: bool) -> bool:
	player.stamina.value = player.tuning.stamina_max
	player.stamina.winded_left = 0.0
	_stand_at(target, dist)
	player.feed(PlayerCommand.new())
	await frames(3)
	var before: int = _hits
	if heavy:
		for f: int in range(45):
			player.feed(PlayerCommand.make(Vector2.ZERO, ATTACK, ATTACK if f == 0 else NONE))
			await frames(1)
		player.feed(PlayerCommand.new())
	else:
		player.feed(PlayerCommand.make(Vector2.ZERO, NONE, ATTACK))
		await frames(1)
		player.feed(PlayerCommand.new())
	var guard: int = 0
	while (player.combat.is_busy() or player.combat.arms_stagger_left > 0.0) and guard < 200:
		await frames(1)
		guard += 1
	await frames(8)
	return _hits > before


func test_the_knife_lands_on_a_still_belly_at_its_reach() -> void:
	await make_world(77)
	player.combat.equip_slot(KNIFE_SLOT)
	await frames(30)
	player.hit_landed.connect(_on_hit)
	var reach: float = player.combat.strike_reach()
	var dist: float = minf(reach - 0.25, 1.4)
	for heavy: bool in [false, true]:
		var landed: int = 0
		var tries: int = 12
		for i: int in range(tries):
			var v: CombatActor = spawn(&"en_villager", Vector3(0.0, 0.05, -3.0), false)
			v.set_physics_process(false)
			v.health = 9999.0
			await frames(3)
			if await _swing(v, dist, heavy):
				landed += 1
			v.queue_free()
			await frames(2)
		print("[P2G] knife %s at %.2f m (reach %.2f): %d/%d" % ["heavy" if heavy else "light", dist, reach, landed, tries])
		assert_true(landed >= tries - 1, "the knife's %s blow lands %d/%d on a still target %.2f m away (reach %.2f)" % ["heavy" if heavy else "light", landed, tries, dist, reach])


## The chain on one target, the way the playtest swung (the same body, a swing after a swing): every move of the knife lands, not only the third.
func test_every_move_of_the_knife_lands_in_a_chain_on_one_target() -> void:
	await make_world(78)
	player.combat.equip_slot(KNIFE_SLOT)
	await frames(30)
	player.hit_landed.connect(_on_hit)
	var dist: float = minf(player.combat.strike_reach() - 0.25, 1.4)
	var v: CombatActor = spawn(&"en_villager", Vector3(0.0, 0.05, -3.0), false)
	v.set_physics_process(false)
	v.health = 9999.0
	await frames(3)
	var started: Array[StringName] = []
	player.combat.move_started.connect(func(id: StringName) -> void: started.append(id))
	for i: int in range(12):
		var n0: int = started.size()
		var landed: bool = await _swing(v, dist, false)
		print("[P2G] knife chain swing %d moves %s landed %s" % [i, str(started.slice(n0)), landed])
	print("[P2G] knife chain hits by move %s" % str(_by_move))
	for m: StringName in [&"mv_knife_light_1", &"mv_knife_light_2", &"mv_knife_light_3"]:
		var n_landed: int = _by_move[m] if _by_move.has(m) else 0
		assert_true(n_landed >= 1, "%s landed in the chain (%s)" % [m, str(_by_move)])


## P3-V: a body closer than where the blade's path starts is still struck: a thrust aimed at anything within reach lands. Distances are between the two bodies' middles.
func test_a_thrust_at_a_near_body_lands() -> void:
	await make_world(79)
	player.combat.equip_slot(KNIFE_SLOT)
	await frames(30)
	player.hit_landed.connect(_on_hit)
	var cases: Array[Array] = [["chest", 0.65, 0.0], ["belly", 0.65, AIM_DROP_M], ["level", 1.0, -1.0]]
	for c: Array in cases:
		var name: String = c[0]
		var dist: float = c[1]
		var drop: float = c[2]
		for heavy: bool in [false, true]:
			var landed: int = 0
			for i: int in range(3):
				var v: CombatActor = spawn(&"en_villager", Vector3(0.0, 0.05, -3.0), false)
				v.set_physics_process(false)
				v.health = 9999.0
				await frames(3)
				player.stamina.value = player.tuning.stamina_max
				player.stamina.winded_left = 0.0
				_stand_at(v, dist)
				var pitch: float = 0.0 if drop < 0.0 else -atan2(player.camera.global_position.y - (v.chest().y - drop), maxf(dist, 0.5))
				player.set_look(0.0, pitch)
				player.feed(PlayerCommand.new())
				await frames(3)
				var before: int = _hits
				if heavy:
					for f: int in range(45):
						player.feed(PlayerCommand.make(Vector2.ZERO, ATTACK, ATTACK if f == 0 else NONE))
						await frames(1)
					player.feed(PlayerCommand.new())
				else:
					player.feed(PlayerCommand.make(Vector2.ZERO, NONE, ATTACK))
					await frames(1)
					player.feed(PlayerCommand.new())
				var guard: int = 0
				while (player.combat.is_busy() or player.combat.arms_stagger_left > 0.0) and guard < 200:
					await frames(1)
					guard += 1
				await frames(8)
				if _hits > before:
					landed += 1
				v.queue_free()
				await frames(2)
			print("[P3V] knife %s %s at %.2f m: %d/3" % ["heavy" if heavy else "light", name, dist, landed])
			assert_eq(landed, 3, "the knife's %s blow aimed %s at a body %.2f m away lands (%d/3)" % ["heavy" if heavy else "light", name, dist, landed])

