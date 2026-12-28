class_name BurialDirector
extends Node3D
## LOOK-5: the burial in the churchyard (rules: BurialRules). A child of the church POI, in its own coordinates. Sets the scene
## up on the morning of a burial and takes it down afterwards, both only when nobody is looking; leaves the mound and one cross
## for each burial. The mourners are villagers held still in a pose (CombatActor.staged); struck, or with a fight close by,
## they flee as villagers do. With the player near they turn their heads, one after another.

const GROUP: StringName = &"burial_director"
const MOURNER_GROUP: StringName = &"burial_mourner"
const BODIES: Array[String] = YardFights.VILLAGER_BODIES
const OPEN_GRAVE: String = "res://assets/forged/props/open_grave.glb"
const CROSS: String = "res://assets/forged/props/grave_cross_%s.glb"
const KIT: String = "res://assets/library/kenney-graveyard-kit/models/props/kenney-graveyard-kit/lowpoly_prop_kenney-graveyard-kit_%s_unrigged.glb"
const STAND_IN_GRAVE: String = "coffin"
const STAND_IN_CROSS: String = "gravestone-cross"
const MOUND: String = "res://scenes/world/props/dressing/grave_mound.tscn"
## The low earth mounds under the crosses that bring none; grave_mound.tscn stands in where they are missing.
const BARE_MOUNDS: Array[String] = ["res://assets/forged/props/grave_mound_a.glb", "res://assets/forged/props/grave_mound_b.glb"]
const CROSS_LETTERS: String = "abcdef"
const HEAD_OF_GRAVE: Vector2 = Vector2(0.0, -1.85)   # the foot of the cross; the grave runs from it to +Z
const BARE_CROSSES: String = "cdf"                  # these models bring no mound of their own
const HEAP_AT: Vector3 = Vector3(1.4, 0.3, 0.0)     # from the middle of the pit
const HEAP_SIZE: Vector3 = Vector3(1.4, 0.6, 3.2)
const DRESSING: String = "res://content_src/world/out/dressing.json"
## The old graves, built into the yard: author_village.gd lays them by the same list.
const GRAVES: String = "res://content_src/world/graves.json"
const OLD_GRAVE: Rect2 = Rect2(-0.55, -0.2, 1.1, 2.4)    # cross and mound, from the foot of the cross; the grave runs to its +Z
## The stone cross on its round base (churchyard x, z), which is part of the built yard and not of the dressing.
const COLUMN: Rect2 = Rect2(-7.7, 5.3, 1.4, 1.4)
const FAR_M: float = 45.0              # beyond this nothing is noticed
const NEVER_NEAR_M: float = 12.0       # nearer than this the scene is never changed, seen or not
const SCENE_RADIUS_M: float = 4.0
const FIGHT_M: float = 30.0
const ACTOR_LIMIT: int = 24
const CHECK_S: float = 0.25

var active: bool = false               # the open grave and the mourners are there
var mourners: Array[CombatActor] = []
var fled: bool = false
var head_turns: Array[MournerHeadTurn] = []
var crosses_shown: int = -1
var plot: int = 0                      # the plot of the burial that is on, or of the next one
var ground_from_field: bool = true    # off where there is no terrain (tests on the arena floor)

var _plan: Array[BurialRules.Mourner] = []
var _day_done: int = -1
var _check_left_s: float = 0.0
var _near_s: float = 0.0
var _turn_s: float = -1.0              # since the player stayed long enough; -1: heads down
var _grave_root: Node3D
var _cross_root: Node3D


func _ready() -> void:
	add_to_group(GROUP)
	_grave_root = Node3D.new()
	_grave_root.name = "Grave"
	add_child(_grave_root)
	_cross_root = Node3D.new()
	_cross_root.name = "Crosses"
	add_child(_cross_root)
	Bus.actor_damaged.connect(_on_actor_damaged)


func _exit_tree() -> void:
	if Bus.actor_damaged.is_connected(_on_actor_damaged):
		Bus.actor_damaged.disconnect(_on_actor_damaged)


func _physics_process(delta: float) -> void:
	_check_left_s -= delta
	if _check_left_s <= 0.0:
		_check_left_s = CHECK_S
		refresh()
	if active:
		_tick_heads(delta)


## Brings the churchyard up to date with the clock. `seen_matters` false sets it at once (console, loading, tests).
func refresh(seen_matters: bool = true) -> void:
	var day: int = Clock.day()
	var hour: float = Clock.now_hours()
	var deaths: Dictionary[StringName, int] = Game.state.valley.burial_days
	var forced: int = BurialRules.forced
	var room: bool = BurialRules.burials_before(deaths, day) < BurialRules.PLOTS.size()   # no burial once every plot is filled
	var want: bool = (forced == 1 and room) or (forced == -1 and BurialRules.is_time(deaths, day, hour) and _day_done != day)
	var may: bool = forced != -1 or not seen_matters or unseen(_world(grave()), SCENE_RADIUS_M)
	if want and not active and may and (forced == 1 or _quiet()):
		_set_up(day, _kind(deaths, day))
	elif not want and active and may:
		_take_down()
	if active:
		if not fled and _fight_near():
			flee_all()
		if fled:
			_remove_unseen_runners(seen_matters)
	var n: int = BurialRules.crosses(deaths, day, hour, Clock.tuning.day_start_hour)
	if n != crosses_shown and (crosses_shown < 0 or may):
		_show_crosses(n)


## The middle of the pit of the burial in hand.
func grave() -> Vector2:
	return BurialRules.PLOTS[mini(plot, BurialRules.PLOTS.size() - 1)]


## Everything in the churchyard nobody may stand on: the old graves, the solid dressing and the stone column.
static func props() -> Array[Rect2]:
	var out: Array[Rect2] = [COLUMN]
	out.append_array(old_graves())
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(DRESSING))
	if not parsed is Dictionary:
		return out
	var data: Dictionary = parsed
	var meshes: Array = JsonUtil.get_array(data, "meshes")
	var church: Vector2 = Vector2(0.0, -38.0)             # content_src/world/pois.json: poi_church, not turned
	for g: Variant in JsonUtil.get_array(data, "groups"):
		var group: Dictionary = g
		var poi: String = JsonUtil.get_string(group, "poi")
		if poi != "poi_church" and poi != "":
			continue
		for it: Variant in JsonUtil.get_array(group, "items"):
			var row: Array = it
			var mesh: Dictionary = meshes[int(JsonUtil.to_float(row[0]))]
			var mound: bool = JsonUtil.get_string(mesh, "path").get_file().begins_with("grave_mound")
			if not mound and not JsonUtil.get_bool(mesh, "solid", false):
				continue
			var at: Vector2 = Vector2(JsonUtil.to_float(row[1]), JsonUtil.to_float(row[2]))
			if poi == "":
				at -= church
			if at.x < -14.0 or at.x > -4.0 or absf(at.y) > 12.0:
				continue
			var size: Vector2 = Vector2(1.0, 2.0)
			if not mound:
				var box: Array = JsonUtil.get_array(mesh, "solid_box")
				size = Vector2(JsonUtil.to_float(box[0]), JsonUtil.to_float(box[2])) if box.size() == 3 else Vector2.ONE
			var yaw: float = deg_to_rad(JsonUtil.to_float(row[4]))
			var span: Vector2 = Vector2(absf(cos(yaw)) * size.x + absf(sin(yaw)) * size.y, absf(sin(yaw)) * size.x + absf(cos(yaw)) * size.y)
			out.append(Rect2(at - span * 0.5, span))
	return out


## The ground under each old grave on the west side, where the burials are, squared to the axes.
static func old_graves() -> Array[Rect2]:
	var out: Array[Rect2] = []
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(GRAVES))
	if not parsed is Dictionary:
		push_error("BurialDirector: cannot read %s" % GRAVES)
		return out
	var data: Dictionary = parsed
	for entry: Variant in JsonUtil.get_array(data, "graves"):
		var g: Dictionary = entry
		var foot: Vector2 = Vector2(JsonUtil.get_float(g, "x"), JsonUtil.get_float(g, "z"))
		if foot.x >= 0.0:
			continue
		var turned: Transform2D = Transform2D(-deg_to_rad(JsonUtil.get_float(g, "yaw")), foot)       # yaw turns +Z toward +X
		out.append(turned * OLD_GRAVE)
	return out


func _kind(deaths: Dictionary[StringName, int], day: int) -> BurialRules.Kind:
	var k: BurialRules.Kind = BurialRules.kind_for(deaths, day)
	return k if k != BurialRules.Kind.NONE else BurialRules.Kind.VILLAGER


## True when the player cannot see a change within `radius` of `centre`: far away, or not looking there.
func unseen(centre: Vector3, radius: float) -> bool:
	var cam: Camera3D = get_viewport().get_camera_3d()
	var player: Node3D = get_tree().get_first_node_in_group(GroupNames.PLAYER) as Node3D
	var eye: Vector3 = cam.global_position if cam != null else (player.global_position if player != null else Vector3.INF)
	if eye == Vector3.INF:
		return true
	var to: Vector3 = centre - eye
	var dist: float = Vector2(to.x, to.z).length()
	if dist > FAR_M:
		return true
	if dist < NEVER_NEAR_M or cam == null:
		return false
	var size: Vector2 = cam.get_viewport().get_visible_rect().size
	var half_wide: float = atan(tan(deg_to_rad(cam.fov) * 0.5) * size.x / maxf(size.y, 1.0))
	var off: float = (-cam.global_transform.basis.z).angle_to(to.normalized())
	return off > half_wide + asin(clampf(radius / dist, 0.0, 1.0)) + deg_to_rad(8.0)


## No ambush running and room for the mourners among the animated actors.
func _quiet() -> bool:
	var wave: WaveDirector = get_tree().get_first_node_in_group(WaveDirector.GROUP) as WaveDirector
	if wave != null and wave.phase != WaveDirector.Phase.IDLE:
		return false
	var live: int = 0
	for n: Node in get_tree().get_nodes_in_group(&"combat_actor"):
		var a: CombatActor = n as CombatActor
		if a.body != CombatActor.Body.DEAD and not a.civil:    # the village's people have a limit of their own (VillageDirector)
			live += 1
	return live + 9 <= ACTOR_LIMIT


func _fight_near() -> bool:
	var at: Vector3 = _world(grave())
	var wave: WaveDirector = get_tree().get_first_node_in_group(WaveDirector.GROUP) as WaveDirector
	if wave != null and wave.phase != WaveDirector.Phase.IDLE and wave.player != null and wave.player.global_position.distance_to(at) < FIGHT_M:
		return true
	for n: Node in get_tree().get_nodes_in_group(&"combat_actor"):
		var a: CombatActor = n as CombatActor
		if mourners.has(a) or a.body == CombatActor.Body.DEAD or a.brain == null or a.staged:
			continue
		if a.brain.state >= Brain.S.APPROACH and a.brain.state <= Brain.S.BLOCK and a.global_position.distance_to(at) < FIGHT_M:
			return true
	return false


func _set_up(day: int, kind: BurialRules.Kind) -> void:
	active = true
	fled = false
	_near_s = 0.0
	_turn_s = -1.0
	_day_done = -1
	plot = BurialRules.burials_before(Game.state.valley.burial_days, day)
	_plan = BurialRules.plan(Game.state.valley.world_seed, day, kind, plot, props())
	_clear(_grave_root)
	_place(_grave_root, _model(OPEN_GRAVE, STAND_IN_GRAVE), grave(), 0.0)
	_add_heap()
	crosses_shown = -1
	_show_crosses(BurialRules.crosses(Game.state.valley.burial_days, day, Clock.now_hours(), Clock.tuning.day_start_hour))
	var director: VillageDirector = VillageDirector.current()
	var people: Array[StringName] = []
	if director != null:
		people = director.mourner_ids(_plan.size())
	for m: BurialRules.Mourner in _plan:
		var a: CombatActor = _mourner(m, _look_for(director, people, m))
		if a != null:
			for other: CombatActor in mourners:          # shoulder to shoulder: they do not push each other off their places
				a.add_collision_exception_with(other)
				other.add_collision_exception_with(a)
			mourners.append(a)


## The look of one of the villagers who are away from their day for this burial, a man or a woman as the mourner's pose wants (else any);
## null without a village.
func _look_for(director: VillageDirector, people: Array[StringName], m: BurialRules.Mourner) -> VillageLooks.Look:
	if people.is_empty():
		return null
	var sex: String = "m" if BurialRules.MEN.has(m.body) else "f"
	var pick: int = 0
	for i: int in range(people.size()):
		if director.looks.sex_of(people[i]) == sex:
			pick = i
			break
	var id: StringName = people[pick]
	people.remove_at(pick)
	return director.wear_of(id)


func _mourner(m: BurialRules.Mourner, look: VillageLooks.Look) -> CombatActor:
	var def: ActorDef = Content.actor(BurialRules.VILLAGER_ID)
	var scene: PackedScene = def.scene if look == null else look.scene()
	var a: CombatActor = scene.instantiate() as CombatActor
	var unarmed: ActorDef = def.duplicate() as ActorDef
	unarmed.weapon_id = &""                              # nobody brings a pitchfork to a grave
	var arch: ArchetypeDef = (Content.get_def(&"arch_villager") as ArchetypeDef).duplicate() as ArchetypeDef
	if look == null:
		arch.model_candidates = [BODIES[m.body]] as Array[String]
	else:
		arch.models = [] as Array[PackedScene]
		arch.model_candidates = [] as Array[String]
		VillageDirector.dress_body(a, look)
		m.worn = look.body
	var clips: Dictionary[StringName, StringName] = arch.clips.duplicate()
	clips[&"mourn"] = m.pose                              # the animator takes only the clips its archetype names
	arch.clips = clips
	a.actor_def = unarmed
	a.archetype = arch
	a.variant = 0
	var at: Vector3 = _world(m.spot)
	add_child(a)
	a.global_position = at
	var to: Vector3 = _world(grave()) - at
	a.rotation.y = atan2(-to.x, -to.z) - global_rotation.y
	a.staged = true
	a.holds_place = true
	a.add_to_group(MOURNER_GROUP)            # still a person who sees, once they have fled
	for z: HitZone in a.zones:
		(z.get_parent() as ZoneMount).sync_zone()
	a.play(&"mourn", 1.0, true)
	var turn: MournerHeadTurn = null
	if a.skeleton != null:
		turn = MournerHeadTurn.new()
		turn.name = "HeadTurn"
		a.skeleton.add_child(turn)
		if not turn.setup(a, a.skeleton):
			turn.queue_free()
			turn = null
		elif look == null and BurialRules.HOODED_BODIES.has(m.body):
			turn.lift_deg = MournerHeadTurn.LIFT_HOODED_DEG
	head_turns.append(turn)
	return a


func _take_down() -> void:
	for a: CombatActor in mourners:
		if is_instance_valid(a) and a.body != CombatActor.Body.DEAD:     # the dead stay where they fell
			a.queue_free()
	mourners.clear()
	head_turns.clear()
	_plan.clear()
	active = false
	_day_done = Clock.day()
	_clear(_grave_root)
	crosses_shown = -1
	_show_crosses(BurialRules.crosses(Game.state.valley.burial_days, Clock.day(), Clock.now_hours(), Clock.tuning.day_start_hour))


## Those who ran and are out of sight are gone home.
func _remove_unseen_runners(seen_matters: bool) -> void:
	for i: int in range(mourners.size() - 1, -1, -1):
		var a: CombatActor = mourners[i]
		if is_instance_valid(a) and a.body != CombatActor.Body.DEAD and (not seen_matters or unseen(a.global_position, 1.0)):
			a.queue_free()
			mourners.remove_at(i)
			head_turns.remove_at(i)
			_plan.remove_at(i)


func _on_actor_damaged(actor_id: StringName, _hit: HitResult) -> void:
	for a: CombatActor in mourners:
		if is_instance_valid(a) and a.actor_id == actor_id:
			flee_all()
			return


func flee_all() -> void:
	if fled:
		return
	fled = true
	_turn_s = -1.0
	for i: int in range(mourners.size()):
		var a: CombatActor = mourners[i]
		if not is_instance_valid(a) or a.body == CombatActor.Body.DEAD:
			continue
		a.staged = false
		a.holds_place = false
		if head_turns[i] != null:
			head_turns[i].weight = 0.0
		(a.brain as HumanoidBrain).panic()


## Heads follow the player who stays near; they go down again when the player leaves.
func _tick_heads(delta: float) -> void:
	var player: Node3D = get_tree().get_first_node_in_group(GroupNames.PLAYER) as Node3D
	var nearest: float = INF
	if player != null and not fled:
		for a: CombatActor in mourners:
			if is_instance_valid(a):
				nearest = minf(nearest, a.global_position.distance_to(player.global_position))
	if nearest <= BurialRules.TURN_NEAR_M:
		_near_s += delta
	elif nearest > BurialRules.TURN_FAR_M:
		_near_s = 0.0
		_turn_s = -1.0
	if _turn_s < 0.0 and _near_s >= BurialRules.TURN_STAY_S:
		_turn_s = 0.0
	elif _turn_s >= 0.0:
		_turn_s += delta
	for i: int in range(mourners.size()):
		var turn: MournerHeadTurn = head_turns[i]
		var a: CombatActor = mourners[i]
		if turn == null or not is_instance_valid(a):
			continue
		var want: float = 0.0
		if _turn_s >= 0.0 and player != null and _turn_s >= BurialRules.turn_delay_s(_plan[i].turn_order, _plan.size()):
			var angle: float = head_angle_deg(a, player.global_position)
			if BurialRules.turns_at_all(angle):
				want = 1.0
				var ease: float = minf(delta * 4.0, 1.0) if turn.weight > 0.0 else 1.0
				turn.yaw_deg = lerpf(turn.yaw_deg, BurialRules.head_yaw_deg(angle, _plan[i].body, _plan[i].worn), ease)
				turn.spine_deg = lerpf(turn.spine_deg, BurialRules.spine_yaw_deg(angle, _plan[i].body, _plan[i].worn), ease)
		turn.weight = move_toward(turn.weight, want, delta / BurialRules.TURN_ONE_S)


## The angle of `target` from straight ahead of the mourner, positive to the left.
static func head_angle_deg(a: Node3D, target: Vector3) -> float:
	var ahead: Vector3 = -a.global_transform.basis.z
	var to: Vector3 = target - a.global_position
	return rad_to_deg(Vector2(ahead.x, -ahead.z).angle_to(Vector2(to.x, -to.z)))


## One cross on each filled plot, where it was first set; it never moves. While a burial is on, its own plot has none yet.
func _show_crosses(n: int) -> void:
	crosses_shown = n
	_clear(_cross_root)
	for i: int in range(n):
		var letter: String = CROSS_LETTERS[i]
		_place(_cross_root, _model(CROSS % letter, STAND_IN_CROSS), BurialRules.PLOTS[i] + HEAD_OF_GRAVE, 0.0)
		if BARE_CROSSES.contains(letter) or not ResourceLoader.exists(CROSS % letter):
			var mound: String = BARE_MOUNDS[i % BARE_MOUNDS.size()]
			var there: bool = ResourceLoader.exists(mound)
			_place(_cross_root, load(mound if there else MOUND) as PackedScene, BurialRules.PLOTS[i], 0.0 if there else 180.0)


## A low box where the spoil heap of the open grave lies: nobody walks through it.
func _add_heap() -> void:
	var body: StaticBody3D = StaticBody3D.new()
	body.name = "Heap"
	body.collision_layer = Layers.WORLD
	var shape: CollisionShape3D = CollisionShape3D.new()
	var box: BoxShape3D = BoxShape3D.new()
	box.size = HEAP_SIZE
	shape.shape = box
	body.add_child(shape)
	_grave_root.add_child(body)
	body.global_position = _world(grave()) + global_transform.basis * HEAP_AT


func _model(path: String, stand_in: String) -> PackedScene:
	return load(path if ResourceLoader.exists(path) else KIT % stand_in) as PackedScene


func _place(root: Node3D, packed: PackedScene, spot: Vector2, yaw_deg: float) -> void:
	if packed == null:
		return
	var n: Node3D = packed.instantiate() as Node3D
	root.add_child(n)
	n.global_position = _world(spot)
	n.rotation.y = deg_to_rad(yaw_deg)


func _clear(root: Node3D) -> void:
	for c: Node in root.get_children():
		root.remove_child(c)
		c.queue_free()


## A churchyard point on the ground, in the world.
func _world(p: Vector2) -> Vector3:
	var at: Vector3 = global_transform * Vector3(p.x, 0.0, p.y)
	var field: HeightField = HeightField.shared()
	if field != null and ground_from_field:
		at.y = field.height_at(at.x, at.z)
	return at
