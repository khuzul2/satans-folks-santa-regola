extends AiTestBase
## P3-V: the drawn swings changed nothing of what a blow strikes. A still villager, three distances by three offsets to the side, every move of every
## melee weapon in every direction: whether it lands, and the damage, are what main 9b19044 gave (hit_path_main.json, recorded there by this test).
## Since then 13 rows of the knife have been recorded again, on purpose: CombatFeel.hit_shift_m carries its blows further (P3-Y).
## And 3 of the 720 blows (P3-113, two of the knife, one of the club): at the hip the blade gets into torso and leg within the same 3 cm, and the engine's
## listing had decided for the torso; now the zone the blade is deeper in counts, the leg.
## And 4 more of the knife's, on purpose: its light blows from the side now land at arm's length on the mob's women too, who are slimmer.
## And 2 of the pitchfork's full heavies at the end of its reach, on purpose: the thrust now lunges 0.4 m, like the club's and the hand axe's.
## And 1 of the pitchfork's with the film-quality weapons: a light blow from the side at the end of its reach takes the arm (12.6), as the blows beside it do, no
## longer the chest. Every blow goes by the first models' boxes (WeaponDef.hit_box); how near the eye a swing comes still goes by the drawn model.
## The villager wears one of the slim bodies he had then (`models`): the detailed ones that came later have other heights and stoop, so other
## blows reach them at the edge of a weapon's range.
## The player is stepped by hand while no frame passes, so the villager stands perfectly still and every run is the same.

const TABLE: String = "res://tests/integration/combat/hit_path_main.json"
const WEAPONS: Dictionary[String, int] = {"knife": 0, "pitchfork": 1, "club": 2, "handaxe": 3, "sword": 4}
const AXES: Dictionary[String, Vector2] = {"forward": Vector2.ZERO, "right": Vector2(1.0, 0.0), "left": Vector2(-1.0, 0.0), "back": Vector2(0.0, -1.0)}
const OFFSETS: Array[float] = [-0.45, 0.0, 0.45]
const AIM_DROP_M: float = 0.45
const HEALTH: float = 9999.0

var _villagers: Array[CombatActor] = []
var _later: Array[String] = []            # the villager's detailed bodies, back after each test


func _step(n: int) -> void:
	for i: int in range(n):
		player.feed(PlayerCommand.new())
		player._physics_process(DT)


func before_each() -> void:
	var villager: ArchetypeDef = Content.get_def(&"arch_villager") as ArchetypeDef
	_later = villager.model_candidates
	villager.model_candidates = [] as Array[String]


func after_each() -> void:
	(Content.get_def(&"arch_villager") as ArchetypeDef).model_candidates = _later
	super()


func _blow(index: int, axis: Vector2, dist: float, offset: float) -> float:
	var v: CombatActor = spawn(&"en_villager", Vector3(0.0, 0.05, -3.0), false)
	v.set_physics_process(false)
	v.health = HEALTH
	await frames(3)
	var at: Vector3 = v.global_position
	player.global_position = Vector3(at.x + offset, 0.05, at.z + dist)
	player.velocity = Vector3.ZERO
	player.set_look(0.0, -atan2(player.camera.global_position.y - (v.chest().y - AIM_DROP_M), maxf(dist, 0.5)))
	player.combat.cancel()
	_step(45)
	player.global_position = Vector3(at.x + offset, 0.05, at.z + dist)
	player.velocity = Vector3.ZERO
	player.stamina.value = player.tuning.stamina_max
	player.stamina.winded_left = 0.0
	player.request_state(PlayerFsm.Id.ATTACK)
	player.combat._start_move(index, axis)
	var guard: int = 0
	while player.combat.is_busy() and guard < 300:
		_step(1)
		guard += 1
	var damage: float = HEALTH - v.health
	v.global_position += Vector3(0.0, -50.0, 0.0)      # out of the way before the next one stands there
	v.queue_free()
	await frames(2)
	return snappedf(damage, 0.01)


func _weapon_table(name: String) -> void:
	await make_world(91)
	player.combat.equip_slot(WEAPONS[name])
	await frames(30)
	player.set_physics_process(false)
	player.combat.rig.interpolate_bones = false
	_step(45)
	var expected: Dictionary = {}
	if FileAccess.file_exists(TABLE):
		var read: Variant = JSON.parse_string(FileAccess.get_file_as_string(TABLE))
		expected = read
	var reach: float = player.combat.strike_reach()
	var distances: Array[float] = [0.75, (0.75 + reach) * 0.5, reach]
	var moves: Array[StringName] = player.combat.weapon.move_ids
	var wrong: Array[String] = []
	for index: int in range(moves.size()):
		for direction: String in AXES:
			var got: Array[float] = []
			for dist: float in distances:
				for offset: float in OFFSETS:
					got.append(await _blow(index, AXES[direction], dist, offset))
			var key: String = "%s|%s" % [moves[index], direction]
			print("[HITTAB] %s %s" % [key, JSON.stringify(got)])
			var want: Array = expected.get(key, [])
			if want.size() != got.size():
				wrong.append("%s has no recorded values" % key)
				continue
			for i: int in range(got.size()):
				var w: float = want[i]
				if absf(got[i] - w) > 0.011:
					wrong.append("%s at %.2f m, %.2f to the side: %.2f, main gave %.2f" % [key, distances[i / 3], OFFSETS[i % 3], got[i], w])
	assert_true(wrong.is_empty(), "%s: %d blows differ from main: %s" % [name, wrong.size(), str(wrong.slice(0, 12))])


func test_hit_path_of_the_knife_is_mains() -> void:
	await _weapon_table("knife")


func test_hit_path_of_the_pitchfork_is_mains() -> void:
	await _weapon_table("pitchfork")


func test_hit_path_of_the_club_is_mains() -> void:
	await _weapon_table("club")


func test_hit_path_of_the_handaxe_is_mains() -> void:
	await _weapon_table("handaxe")


func test_hit_path_of_the_sword_is_mains() -> void:
	await _weapon_table("sword")
