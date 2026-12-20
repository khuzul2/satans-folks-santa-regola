extends TestCase
## P2-A: the aim dot, the ammunition count, the crank bar, the close-range stab of every ranged weapon, the yard's stock.

const ARENA: String = "res://scenes/arenas/combat_arena.tscn"
const HUD: String = "res://scenes/ui/hud.tscn"
const BOW_SLOT: int = 5
const CROSSBOW_SLOT: int = 6
const KNIFE_SLOT: int = 7
const ATTACK: Array[StringName] = [InputActions.ATTACK]
const BLOCK: Array[StringName] = [InputActions.BLOCK]

var _tree: SceneTree
var _root: Node3D
var _arena: CombatArena
var _p: Player
var _hud: Node


func before_each() -> void:
	_tree = Engine.get_main_loop() as SceneTree
	Game.new_game(1)
	ProjectilePool.reset()
	_root = Node3D.new()
	_tree.root.add_child(_root)


func after_each() -> void:
	ProjectilePool.reset()
	if _hud != null:
		_hud.queue_free()
		_hud = null
	if _root != null:
		_root.queue_free()
		_root = null


func _frames(n: int) -> void:
	for i: int in range(n):
		await _tree.physics_frame


func _have(id: StringName) -> int:
	var items: Dictionary[StringName, int] = Game.state.player.items
	return items[id] if items.has(id) else 0


func _setup_player(slot: int) -> void:
	_arena = (load(ARENA) as PackedScene).instantiate() as CombatArena
	_arena.spawn_player = false
	_root.add_child(_arena)
	_p = _arena.spawn()
	_p.set_physics_process(false)
	_p.global_position = (_arena.get_node("PlayerSpawn") as Marker3D).global_position + Vector3(0.0, 0.05, 2.0)
	_p.set_look(0.0, 0.0)
	_p.feed(PlayerCommand.new())
	_p.combat.equip_slot(slot)
	await _frames(3)
	_step(40)


func _step(n: int, cmd: PlayerCommand = null) -> void:
	for i: int in range(n):
		_p.feed(cmd if cmd != null else PlayerCommand.new())
		_p._physics_process(1.0 / 60.0)


func _press(held: Array[StringName] = ATTACK) -> void:
	_step(1, PlayerCommand.make(Vector2.ZERO, held, held))


func _plate(at: Vector3) -> TrainingPost:
	var post: TrainingPost = TrainingPost.new()
	post.collision_layer = 0
	var zone: HitZone = HitZone.new()
	zone.name = "Zone"
	var col: CollisionShape3D = CollisionShape3D.new()
	var box: BoxShape3D = BoxShape3D.new()
	box.size = Vector3(1.0, 1.4, 0.2)
	col.shape = box
	zone.add_child(col)
	post.add_child(zone)
	_root.add_child(post)
	post.global_position = at
	return post


func _mount_hud() -> RangedHud:
	_hud = (load(HUD) as PackedScene).instantiate()
	_tree.root.add_child(_hud)
	return _hud.get_node("RangedHud") as RangedHud


# --- aim dot and ammunition ---------------------------------------------------------------------------------------

func test_the_aim_dot_shows_only_while_aiming_a_ranged_weapon_with_the_aim_key() -> void:
	for slot: int in [BOW_SLOT, CROSSBOW_SLOT, KNIFE_SLOT]:
		await _setup_player(slot)
		var hud: RangedHud = _mount_hud()
		await _frames(2)
		hud._process(0.016)
		assert_false(hud.is_dot_showing(), "slot %d: no dot at rest" % slot)
		_step(30, PlayerCommand.make(Vector2.ZERO, BLOCK))
		hud._process(0.016)
		assert_true(_p.ranged.aiming, "slot %d aims while block is held" % slot)
		assert_true(hud.is_dot_showing(), "slot %d: the dot shows while RMB is held" % slot)
		_step(80)
		hud._process(0.016)
		assert_false(hud.is_dot_showing(), "slot %d: gone once the weapon is lowered" % slot)
		_hud.queue_free()
		_hud = null
		_root.queue_free()
		_root = Node3D.new()
		_tree.root.add_child(_root)
		await _frames(2)


func test_no_aim_dot_and_no_ammo_for_a_melee_weapon() -> void:
	await _setup_player(4)
	var hud: RangedHud = _mount_hud()
	await _frames(2)
	_step(30, PlayerCommand.make(Vector2.ZERO, BLOCK))
	hud._process(0.016)
	assert_false(hud.is_dot_showing(), "a sword shows no dot")
	assert_false(hud.is_ammo_showing(), "and no ammunition")


func test_the_ammunition_count_follows_the_quiver() -> void:
	await _setup_player(BOW_SLOT)
	var hud: RangedHud = _mount_hud()
	await _frames(2)
	hud._process(0.016)
	assert_true(hud.is_ammo_showing(), "the count shows with a bow in hand")
	var arrows: int = _have(&"itm_arrow")
	assert_true(hud.ammo_text.ends_with(str(arrows)), "shows %d arrows (%s)" % [arrows, hud.ammo_text])
	_press()
	_step(80, PlayerCommand.make(Vector2.ZERO, ATTACK))
	_step(1)
	hud._process(0.016)
	assert_eq(_p.ranged.shots_fired, 1)
	assert_true(hud.ammo_text.ends_with(str(arrows - 1)), "one fewer after the shot (%s)" % hud.ammo_text)
	_p.combat.equip_slot(0)
	_step(2)
	hud._process(0.016)
	assert_false(hud.is_ammo_showing(), "hidden again with a melee weapon")
	_p.combat.equip_slot(CROSSBOW_SLOT)
	_step(2)
	hud._process(0.016)
	assert_true(hud.is_ammo_showing())
	assert_true(hud.ammo_text.ends_with(str(_have(&"itm_bolt"))), "bolts: %s" % hud.ammo_text)
	_p.combat.equip_slot(KNIFE_SLOT)
	_step(2)
	hud._process(0.016)
	assert_true(hud.ammo_text.ends_with(str(_have(&"itm_throwing_knife"))), "knives: %s" % hud.ammo_text)


func test_the_crank_bar_shows_while_winding() -> void:
	await _setup_player(CROSSBOW_SLOT)
	var hud: RangedHud = _mount_hud()
	await _frames(2)
	hud._process(0.016)
	assert_false(hud.is_crank_showing())
	_press()
	_step(90)
	hud._process(0.016)
	assert_true(hud.is_crank_showing(), "the bar shows while the crank turns")
	assert_almost(hud.crank_fill.value, 0.5, 0.06, "half way at 1.5 s")
	_step(110)
	hud._process(0.016)
	assert_false(hud.is_crank_showing(), "gone when done")
	assert_true(_p.ranged.loaded)
	assert_true(hud.ammo_text.contains("loaded"), "the count says the bolt is laid (%s)" % hud.ammo_text)


# --- the stab ---------------------------------------------------------------------------------------------------

func test_an_enemy_in_reach_turns_the_attack_into_a_stab() -> void:
	var cases: Array = [
		[BOW_SLOT, &"itm_arrow", &"stab_wpn_bow"],
		[CROSSBOW_SLOT, &"itm_bolt", &"stab_wpn_crossbow"],
		[KNIFE_SLOT, &"itm_throwing_knife", &"stab_wpn_throwing_knife"],
	]
	for raw: Array in cases:
		var slot: int = raw[0]
		var ammo: StringName = raw[1]
		var move: StringName = raw[2]
		_root.queue_free()
		_root = Node3D.new()
		_tree.root.add_child(_root)
		await _setup_player(slot)
		var post: TrainingPost = _plate(_p.camera.global_position + Vector3(0.0, -0.1, -1.2))
		await _frames(3)
		var stock: int = _have(ammo)
		assert_true(_p.ranged.enemy_in_reach(), "%s: the post is within reach" % move)
		_press()
		_step(40)
		assert_eq(post.hit_count, 1, "%s: the point landed once" % move)
		assert_eq(_p.ranged.shots_fired, 0, "%s: nothing was shot" % move)
		assert_eq(_have(ammo), stock, "%s: no round spent" % move)
		assert_eq(_p.ranged.stabs, 1)
		assert_eq(post.last_info.move_id, move)
		assert_eq(post.last_info.kind, Enums.MoveKind.LIGHT, "the melee hit path")
		assert_almost(post.last_info.damage, _p.ranged.stab_damage(), 0.001)
		assert_true(post.last_info.damage < 14.0, "%s: lighter than a knife's light blow (%.1f)" % [move, post.last_info.damage])
		assert_eq(post.last_info.attacker_id, &"player")
		assert_true(post.last_result.damage_dealt > 0.0, "%s: it hurt" % move)
		assert_eq(_p.ranged.phase, PlayerRanged.Phase.READY, "%s: and the stab ended" % move)


func test_a_stab_works_with_an_empty_quiver_and_a_wound_crossbow() -> void:
	await _setup_player(BOW_SLOT)
	Game.state.player.items.erase(&"itm_arrow")
	var post: TrainingPost = _plate(_p.camera.global_position + Vector3(0.0, -0.1, -1.0))
	await _frames(3)
	_press()
	_step(40)
	assert_eq(post.hit_count, 1, "an empty quiver still stabs")
	post.free()
	await _frames(2)
	Game.state.player.items.erase(&"itm_bolt")
	_p.combat.equip_slot(CROSSBOW_SLOT)
	_step(5)
	_press()
	_step(int(Projectile.tuning().crank_s * 60.0) + 10)
	assert_false(_p.ranged.loaded, "no bolt, no crank")
	Game.add_item(&"itm_bolt", 3)
	_step(80)
	_press()
	_step(int(Projectile.tuning().crank_s * 60.0) + 20)
	assert_true(_p.ranged.loaded)


func test_a_far_enemy_is_still_shot_and_a_wound_crossbow_stabs_up_close() -> void:
	await _setup_player(KNIFE_SLOT)
	var far: TrainingPost = _plate(_p.camera.global_position + Vector3(0.0, -0.1, -6.0))
	await _frames(3)
	assert_false(_p.ranged.enemy_in_reach(), "6 m is out of stab reach")
	_press()
	_step(40)
	assert_eq(_p.ranged.shots_fired, 1, "the knife was thrown")
	assert_eq(_p.ranged.stabs, 0)
	assert_eq(far.hit_count, 0, "(still flying: not stepped here)")
	far.free()
	ProjectilePool.reset()
	await _frames(2)
	_p.combat.equip_slot(CROSSBOW_SLOT)
	_step(5)
	_press()
	_step(int(Projectile.tuning().crank_s * 60.0) + 10)
	assert_true(_p.ranged.loaded)
	var near: TrainingPost = _plate(_p.camera.global_position + Vector3(0.0, -0.1, -1.1))
	await _frames(3)
	_press()
	_step(40)
	assert_eq(near.hit_count, 1, "stabbed")
	assert_eq(_p.ranged.shots_fired, 1, "the loaded bolt was not shot")
	assert_true(_p.ranged.loaded, "and is still laid")


func test_a_wall_between_stops_the_stab() -> void:
	await _setup_player(KNIFE_SLOT)
	var body: StaticBody3D = StaticBody3D.new()
	body.collision_layer = Layers.WORLD
	var col: CollisionShape3D = CollisionShape3D.new()
	var box: BoxShape3D = BoxShape3D.new()
	box.size = Vector3(4.0, 4.0, 0.1)
	col.shape = box
	body.add_child(col)
	_root.add_child(body)
	body.global_position = _p.camera.global_position + Vector3(0.0, 0.0, -0.8)
	var post: TrainingPost = _plate(_p.camera.global_position + Vector3(0.0, -0.1, -1.4))
	await _frames(3)
	assert_false(_p.ranged.enemy_in_reach(), "an enemy behind a wall is not in reach")
	assert_not_null(post)


# --- the yard -------------------------------------------------------------------------------------------------------

func test_the_yard_arms_with_a_stock_and_rest_refills_it() -> void:
	await _setup_player(0)
	Game.state.player.items[&"itm_arrow"] = 1
	assert_true(YardFights.arm_weapon(_p, BOW_SLOT))
	assert_eq(_have(&"itm_arrow"), CombatArena.AMMO[&"itm_arrow"], "arming a bow with a nearly empty quiver restocks it")
	Game.state.player.items[&"itm_arrow"] = 0
	Game.state.player.items[&"itm_bolt"] = 0
	YardFights.rest(_p)
	assert_eq(_have(&"itm_arrow"), CombatArena.AMMO[&"itm_arrow"])
	assert_eq(_have(&"itm_bolt"), CombatArena.AMMO[&"itm_bolt"])
	assert_eq(_have(&"itm_throwing_knife"), CombatArena.AMMO[&"itm_throwing_knife"])


## P2-G: a bolt laid in the crossbow must not add itself to the arrow or knife count after a weapon switch.
func test_a_laid_bolt_is_counted_only_for_the_crossbow() -> void:
	await _setup_player(CROSSBOW_SLOT)
	_p.ranged.loaded = true
	assert_eq(_p.ranged.ammo_shown(), _have(&"itm_bolt") + 1, "a laid bolt shows with the crossbow")
	_p.combat.equip_slot(BOW_SLOT)
	_step(3)
	assert_eq(_p.ranged.ammo_shown(), _have(&"itm_arrow"), "the bow shows only its arrows")
	_p.combat.equip_slot(KNIFE_SLOT)
	_step(3)
	assert_eq(_p.ranged.ammo_shown(), _have(&"itm_throwing_knife"), "the knives show only their count")


## P2-G: the "Arm yourself" panel is refused in the middle of the crank, like the number keys, and works again once it is done.
func test_arming_from_the_panel_is_refused_mid_crank() -> void:
	await _setup_player(CROSSBOW_SLOT)
	_press()
	_step(40)
	assert_true(_p.ranged.locks_switch(), "the crank is turning")
	assert_false(YardFights.arm_weapon(_p, BOW_SLOT), "the panel's weapon is refused")
	assert_eq(_p.combat.weapon.id, &"wpn_crossbow", "still the crossbow")
	assert_false(YardFights.arm_off_hand(_p, OffHand.Kind.LANTERN), "and so is a change of the off hand")
	_step(160)
	assert_false(_p.ranged.locks_switch(), "the crank is done")
	assert_true(YardFights.arm_weapon(_p, BOW_SLOT), "now it is taken up")
	assert_eq(_p.combat.weapon.id, &"wpn_bow")
