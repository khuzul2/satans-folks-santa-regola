class_name YardFights
extends RefCounted
## The combat yard's fight list and the things the chooser does to the arena and the player (M2-P): which enemies a fight is
## made of, where they stand (8 to 15 m around the player, on bare ground), which bodies villagers wear, what "Arm yourself"
## and "Rest" do. Pure helpers; the panel (FightPanel) and YardController call them. Public APIs of combat and AI only.

const FIGHT_DUMMY: StringName = &"fight_dummy"
const FIGHT_VILLAGER: StringName = &"fight_villager"
const FIGHT_VILLAGERS_3: StringName = &"fight_villagers_3"
const FIGHT_WATCHMAN: StringName = &"fight_watchman"
const FIGHT_WATCHMEN_2: StringName = &"fight_watchmen_2"
const FIGHT_WOLVES: StringName = &"fight_wolves"
const FIGHT_BRAWL: StringName = &"fight_brawl"
## The night ambush (prototype, M2-18, game-design.md 8.8): not in FIGHTS (it is no roster at 8 to 15 m), listed after them.
const FIGHT_AMBUSH: StringName = &"fight_ambush"                       # The Struck (moaning)
const FIGHT_AMBUSH_RED_EYES: StringName = &"fight_ambush_red_eyes"
const FIGHT_AMBUSH_BRIGANDS: StringName = &"fight_ambush_brigands"
const FIGHT_AMBUSH_REVIVED: StringName = &"fight_ambush_revived"
const FIGHT_AMBUSH_STRAW: StringName = &"fight_ambush_straw"           # P3-F: the other four waves of 8.8
const FIGHT_AMBUSH_PENITENTS: StringName = &"fight_ambush_penitents"
const FIGHT_AMBUSH_MOB: StringName = &"fight_ambush_mob"
const FIGHT_AMBUSH_SISTERS: StringName = &"fight_ambush_sisters"
## The ambush entries of the chooser, in order: fight id -> the wave type of WaveDirector.
const AMBUSH_FIGHTS: Dictionary[StringName, StringName] = {
	FIGHT_AMBUSH: WaveDirector.TYPE_STRUCK, FIGHT_AMBUSH_RED_EYES: WaveDirector.TYPE_RED_EYES,
	FIGHT_AMBUSH_BRIGANDS: WaveDirector.TYPE_BRIGANDS, FIGHT_AMBUSH_REVIVED: WaveDirector.TYPE_REVIVED,
	FIGHT_AMBUSH_STRAW: WaveDirector.TYPE_STRAW, FIGHT_AMBUSH_PENITENTS: WaveDirector.TYPE_PENITENTS,
	FIGHT_AMBUSH_MOB: WaveDirector.TYPE_MOB, FIGHT_AMBUSH_SISTERS: WaveDirector.TYPE_SISTERS,
}

## The chooser's order. "Clear the yard" is not a fight: it is its own entry in the panel.
const FIGHTS: Array[StringName] = [FIGHT_DUMMY, FIGHT_VILLAGER, FIGHT_VILLAGERS_3, FIGHT_WATCHMAN, FIGHT_WATCHMEN_2,
		FIGHT_WOLVES, FIGHT_BRAWL]
const NAME_KEYS: Dictionary[StringName, StringName] = {
	FIGHT_DUMMY: &"FIGHT_DUMMY", FIGHT_VILLAGER: &"FIGHT_VILLAGER", FIGHT_VILLAGERS_3: &"FIGHT_VILLAGERS_3",
	FIGHT_WATCHMAN: &"FIGHT_WATCHMAN", FIGHT_WATCHMEN_2: &"FIGHT_WATCHMEN_2", FIGHT_WOLVES: &"FIGHT_WOLVES",
	FIGHT_BRAWL: &"FIGHT_BRAWL", FIGHT_AMBUSH: &"FIGHT_AMBUSH", FIGHT_AMBUSH_RED_EYES: &"FIGHT_AMBUSH_RED_EYES",
	FIGHT_AMBUSH_BRIGANDS: &"FIGHT_AMBUSH_BRIGANDS", FIGHT_AMBUSH_REVIVED: &"FIGHT_AMBUSH_REVIVED",
	FIGHT_AMBUSH_STRAW: &"FIGHT_AMBUSH_STRAW", FIGHT_AMBUSH_PENITENTS: &"FIGHT_AMBUSH_PENITENTS",
	FIGHT_AMBUSH_MOB: &"FIGHT_AMBUSH_MOB", FIGHT_AMBUSH_SISTERS: &"FIGHT_AMBUSH_SISTERS",
}

const DUMMY: StringName = &"en_dummy"
const VILLAGER: StringName = &"en_villager"
const WATCHMAN: StringName = &"en_watchman"
const WOLF: StringName = &"en_wolf"
const ARCHETYPE_VILLAGER: StringName = &"arch_villager"
## All five villager bodies (assets/forged/characters); the archetype file lists two of them, so the yard widens its own copy.
const VILLAGER_BODIES: Array[String] = [
	"res://assets/forged/characters/en_villager/en_villager.glb",
	"res://assets/forged/characters/en_villager_b/en_villager_b.glb",
	"res://assets/forged/characters/en_villager_c/en_villager_c.glb",
	"res://assets/forged/characters/en_villager_f/en_villager_f.glb",
	"res://assets/forged/characters/en_villager_f_b/en_villager_f_b.glb",
]

const MIN_DISTANCE_M: float = 8.0
const MAX_DISTANCE_M: float = 15.0
const MIN_SEPARATION_M: float = 1.8
const PLACE_TRIES: int = 60
const FALLBACK_DISTANCE_M: float = 8.0
const GROUND_TOP_M: float = 0.25
const RAY_TOP_M: float = 6.0
const RAY_BOTTOM_M: float = -1.0
const WOLVES_MIN: int = 3
const WOLVES_MAX: int = 4
const STREAM: StringName = &"yard"
const WALL_MARGIN_M: float = 1.2         # enemies stand at least this far inside the yard walls

## Off-hand entries of "Arm yourself", in the order shown: name key, OffHand.Kind.
const OFF_HAND_ENTRIES: Array[Dictionary] = [
	{"key": &"OFF_LANTERN", "kind": OffHand.Kind.LANTERN},
	{"key": &"OFF_TORCH", "kind": OffHand.Kind.TORCH},
	{"key": &"OFF_RELIC", "kind": OffHand.Kind.WARD},
	{"key": &"OFF_BUCKLER", "kind": OffHand.Kind.SHIELD},
]

static var _villager_archetype: ArchetypeDef = null


## Actor ids of a fight, in spawn order. Wolf packs are three or four, from the yard's own random stream.
static func roster(fight_id: StringName) -> Array[StringName]:
	var out: Array[StringName] = []
	match fight_id:
		FIGHT_DUMMY:
			out.append(DUMMY)
		FIGHT_VILLAGER:
			out.append(VILLAGER)
		FIGHT_VILLAGERS_3:
			out.append_array([VILLAGER, VILLAGER, VILLAGER])
		FIGHT_WATCHMAN:
			out.append(WATCHMAN)
		FIGHT_WATCHMEN_2:
			out.append_array([WATCHMAN, WATCHMAN])
		FIGHT_WOLVES:
			var n: int = Rng.stream(STREAM).randi_range(WOLVES_MIN, WOLVES_MAX)
			for i: int in range(n):
				out.append(WOLF)
		FIGHT_BRAWL:
			out.append_array([VILLAGER, VILLAGER, WATCHMAN, WOLF, WOLF])
	return out


## Clears the yard, then puts the fight's enemies around the player. Returns them (empty for an unknown fight).
static func start(arena: Node3D, player: Player, fight_id: StringName) -> Array[CombatActor]:
	clear(arena)
	var made: Array[CombatActor] = []
	if AMBUSH_FIGHTS.has(fight_id):
		if player == null:
			return made
		return WaveDirector.start(arena, player, 1.0, AMBUSH_FIGHTS[fight_id]).actors      # the list fills as the bursts come in
	var ids: Array[StringName] = roster(fight_id)
	if ids.is_empty() or player == null:
		return made
	var spots: Array[Vector3] = places(arena, player, ids.size())
	var bodies: int = VILLAGER_BODIES.size()
	var first_body: int = Rng.stream(STREAM).randi_range(0, bodies - 1)
	var villagers: int = 0
	for i: int in range(ids.size()):
		var variant: int = -1
		if ids[i] == VILLAGER:
			variant = (first_body + villagers) % bodies      # three villagers wear three different bodies
			villagers += 1
		var a: CombatActor = spawn_one(arena, ids[i], spots[i], player.global_position, variant)
		if a != null:
			made.append(a)
	return made


## One enemy at `where`, facing `face_to`. Everyone but the dummy knows the player at once.
static func spawn_one(arena: Node3D, actor_id: StringName, where: Vector3, face_to: Vector3, variant: int = -1) -> CombatActor:
	if actor_id != VILLAGER:
		return EnemySpawner.spawn(arena, actor_id, where, actor_id != DUMMY, face_to, variant)
	var def: ActorDef = Content.actor(actor_id)
	if def == null or def.scene == null:
		push_error("YardFights: no actor %s" % actor_id)
		return null
	var a: CombatActor = def.scene.instantiate() as CombatActor
	a.archetype = villager_archetype()
	a.variant = variant
	a.start_aware = true
	arena.add_child(a)
	a.global_position = where
	var d: Vector3 = face_to - where
	a.rotation.y = atan2(-d.x, -d.z)
	return a


## The villager archetype with all five bodies (a copy: the resource on disk is not touched).
static func villager_archetype() -> ArchetypeDef:
	if _villager_archetype == null:
		var base: ArchetypeDef = Content.get_def(ARCHETYPE_VILLAGER) as ArchetypeDef
		var copy: ArchetypeDef = base.duplicate() as ArchetypeDef
		var models: Array[PackedScene] = []
		for path: String in VILLAGER_BODIES:
			var scene: PackedScene = load(path) as PackedScene
			if scene != null:
				models.append(scene)
		if not models.is_empty():
			copy.models = models
		_villager_archetype = copy
	return _villager_archetype


## `count` spots 8 to 15 m from the player on bare ground (no crate, stair, platform, wall top), at least MIN_SEPARATION_M apart.
## A spot that cannot be found falls back to a place straight ahead of the player.
static func places(arena: Node3D, player: Player, count: int) -> Array[Vector3]:
	var rng: RandomNumberGenerator = Rng.stream(STREAM)
	var space: PhysicsDirectSpaceState3D = arena.get_world_3d().direct_space_state
	var out: Array[Vector3] = []
	var centre: Vector3 = player.global_position
	var fwd: Vector3 = -player.global_transform.basis.z
	var inside: Rect2 = walls_inside(arena)
	for i: int in range(count):
		var found: bool = false
		for t: int in range(PLACE_TRIES):
			var ang: float = rng.randf_range(0.0, TAU)
			var dist: float = rng.randf_range(MIN_DISTANCE_M, MAX_DISTANCE_M)
			var xz: Vector3 = centre + Vector3(cos(ang), 0.0, sin(ang)) * dist
			var ground: Vector3 = _ground_at(space, xz)
			if ground == Vector3.INF or not _apart(out, ground) or not _within(inside, ground):
				continue
			out.append(ground)
			found = true
			break
		if not found:
			var side: float = (float(i) - float(count - 1) * 0.5) * MIN_SEPARATION_M * 1.5
			var right: Vector3 = player.global_transform.basis.x
			var fallback: Vector3 = centre + fwd * FALLBACK_DISTANCE_M + right * side
			if inside.has_area():
				fallback.x = clampf(fallback.x, inside.position.x, inside.end.x)
				fallback.z = clampf(fallback.z, inside.position.y, inside.end.y)
			out.append(fallback)
	return out


## The floor inside the yard's walls (x, z), shrunk by WALL_MARGIN_M; an empty Rect2 when the arena has no BackWall/WestWall/EastWall
## (the strip of ground behind them is sealed off: nobody may be put there).
static func walls_inside(arena: Node3D) -> Rect2:
	var back: Node3D = arena.get_node_or_null("Boxes/BackWall") as Node3D
	var west: Node3D = arena.get_node_or_null("Boxes/WestWall") as Node3D
	var east: Node3D = arena.get_node_or_null("Boxes/EastWall") as Node3D
	if back == null or west == null or east == null:
		return Rect2()
	var z0: float = back.global_position.z + _half_thickness(back, 2) + WALL_MARGIN_M
	var x0: float = west.global_position.x + _half_thickness(west, 0) + WALL_MARGIN_M
	var x1: float = east.global_position.x - _half_thickness(east, 0) - WALL_MARGIN_M
	return Rect2(x0, z0, x1 - x0, 1000.0)


static func _half_thickness(wall: Node3D, axis: int) -> float:
	var shape: CollisionShape3D = wall.get_node_or_null("Shape") as CollisionShape3D
	var box: BoxShape3D = shape.shape as BoxShape3D if shape != null else null
	return box.size[axis] * 0.5 if box != null else 0.3


static func _within(inside: Rect2, p: Vector3) -> bool:
	return not inside.has_area() or inside.has_point(Vector2(p.x, p.z))


static func _apart(spots: Array[Vector3], p: Vector3) -> bool:
	for s: Vector3 in spots:
		if s.distance_to(p) < MIN_SEPARATION_M:
			return false
	return true


## The ground point under (x, z) when it is low flat floor, else Vector3.INF.
static func _ground_at(space: PhysicsDirectSpaceState3D, p: Vector3) -> Vector3:
	var q: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(Vector3(p.x, RAY_TOP_M, p.z), Vector3(p.x, RAY_BOTTOM_M, p.z), Layers.WORLD)
	var hit: Dictionary = space.intersect_ray(q)
	if hit.is_empty():
		return Vector3.INF
	var at: Vector3 = hit["position"]
	var n: Vector3 = hit["normal"]
	if at.y > GROUND_TOP_M or n.y < 0.9:
		return Vector3.INF
	return Vector3(at.x, at.y + 0.05, at.z)


## Frees every enemy, severed limb, dropped weapon and fire under `arena` and forgets the blood decals. Returns the enemies freed.
static func clear(arena: Node) -> int:
	var tree: SceneTree = arena.get_tree()
	var n: int = 0
	for director: Node in tree.get_nodes_in_group(WaveDirector.GROUP):
		if arena.is_ancestor_of(director):
			(director as WaveDirector).dismiss()
	for node: Node in tree.get_nodes_in_group(&"combat_actor"):
		if arena.is_ancestor_of(node):
			node.queue_free()
			n += 1
	for node: Node in tree.get_nodes_in_group(&"pickup"):
		if arena.is_ancestor_of(node):
			node.queue_free()
	for node: Node in tree.get_nodes_in_group(FireArea.GROUP_FIRE):
		if arena.is_ancestor_of(node):
			node.queue_free()
	for limb: Node in arena.find_children("*", "SeveredLimb", true, false):
		limb.queue_free()
	var fx: BloodFx = BloodFx.instance()
	if fx != null:
		fx.clear_decals()
	return n


# --- Arm yourself and Rest --------------------------------------------------------------------------------------------

## Weapon ids of "Arm yourself", in key order (the arena's own list).
static func weapon_ids() -> Array[StringName]:
	return CombatArena.WEAPON_IDS


static func arm_weapon(player: Player, index: int) -> bool:
	give_bandages()
	if player == null or player.combat == null or index < 0 or index >= player.combat.weapons.size():
		return false
	if player.ranged != null and player.ranged.locks_switch():
		return false                                  # the crossbow is winding: refused like the number keys
	player.combat.cancel()
	player.combat.equip_slot(index)
	_restock(player.combat.weapon)
	return player.combat.slot == index


## Arming a bow, crossbow or throwing knives with less than half the yard's stock of its ammunition tops the quiver up to it.
static func _restock(w: WeaponDef) -> void:
	if w == null or not CombatArena.AMMO.has(w.ammo_item):
		return
	var have: int = Game.state.player.items[w.ammo_item] if Game.state.player.items.has(w.ammo_item) else 0
	var stock: int = CombatArena.AMMO[w.ammo_item]
	if have * 2 < stock:
		Game.add_item(w.ammo_item, stock - have)


## False when a two-handed weapon keeps the hand busy.
static func arm_off_hand(player: Player, kind: OffHand.Kind) -> bool:
	give_bandages()
	if player == null or player.off_hand == null:
		return false
	if player.ranged != null and player.ranged.locks_switch():
		return false
	player.off_hand.grant(kind)
	return player.off_hand.select(kind)


## "Arm yourself" and Rest hand out bandages up to the yard's count (WoundTuning.bandage_count_max): never fewer than the player has.
static func give_bandages() -> void:
	var tuning: WoundTuning = load("res://content/rules/wounds.tres") as WoundTuning
	Game.state.player.bandage_charge = maxi(Game.state.player.bandage_charge, tuning.bandage_count_max)


## Fills the quiver, closes the wounds, gives the stamina back and lights the lantern.
static func rest(player: Player) -> void:
	for item: StringName in CombatArena.AMMO:
		var have: int = Game.state.player.items[item] if Game.state.player.items.has(item) else 0
		if have < CombatArena.AMMO[item]:
			Game.add_item(item, CombatArena.AMMO[item] - have)
	Game.set_wounds(0, 0.0)
	give_bandages()
	Game.state.player.bandage_used_tonight = false
	if player == null:
		return
	if player.wounds != null:
		player.wounds.apply_true_healing(0)
	player.stamina.value = player.tuning.stamina_max
	player.stamina.winded_left = 0.0
	if player.off_hand != null and player.off_hand.held_light() != null:
		player.set_lantern_lit(true)
