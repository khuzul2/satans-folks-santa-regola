class_name BurialDirector
extends Node3D
## LOOK-5 and studio/village/plan-graves.md: the graves in the churchyard (rules: BurialRules; hours: BurialTuning). A child of
## the church POI, in its own coordinates. On the morning after the player has killed, two of the village come with spades
## (BurialCrew), dig the grave, the mourners walk over from church, the dead are lowered, the grave filled, and the others swung
## into the common grave behind the church. Everything is a function of the hour: while anybody looks only a body's work changes
## the graves; what lags behind is made good when nobody looks, and nothing appears or goes in view. The mourners and diggers are
## villagers in their own bodies (VillageDirector.summon/hold); without a village (arenas) the mourners are stand-ins set up
## unseen. Struck, or with a fight close by, everybody flees.

const GROUP: StringName = &"burial_director"
const MOURNER_GROUP: StringName = &"burial_mourner"
const BODIES: Array[String] = YardFights.VILLAGER_BODIES
const CROSS: String = "res://assets/forged/props/grave_cross_%s.glb"
const KIT: String = "res://assets/library/kenney-graveyard-kit/models/props/kenney-graveyard-kit/lowpoly_prop_kenney-graveyard-kit_%s_unrigged.glb"
const STAND_IN_CROSS: String = "gravestone-cross"
const MOUND: String = "res://scenes/world/props/dressing/grave_mound.tscn"
## The low earth mounds under the crosses that bring none; grave_mound.tscn stands in where they are missing.
const BARE_MOUNDS: Array[String] = ["res://assets/forged/props/grave_mound_a.glb", "res://assets/forged/props/grave_mound_b.glb"]
const CROSS_LETTERS: String = "abcdef"
const BARE_CROSSES: String = "cdf"                  # these models bring no mound of their own
const DRESSING: String = "res://content_src/world/out/dressing.json"
## The old graves, built into the yard: author_village.gd lays them by the same list.
const GRAVES: String = "res://content_src/world/graves.json"
const OLD_GRAVE: Rect2 = Rect2(-0.55, -0.2, 1.1, 2.4)    # cross and mound, from the foot of the cross; the grave runs to its +Z
## The stone cross on its round base (churchyard x, z), which is part of the built yard and not of the dressing.
const COLUMN: Rect2 = Rect2(-7.7, 5.3, 1.4, 1.4)
const PRIEST: StringName = &"npc_priest"
const FAR_M: float = 45.0              # beyond this nothing is noticed
const NEVER_NEAR_M: float = 12.0       # nearer than this the scene is never changed, seen or not
const SCENE_RADIUS_M: float = 4.0
const CUT_NEAR_M: float = 80.0         # farther from the eye the ground is not opened: nobody could tell
const PEOPLE_FAR_M: float = 125.0      # farther the village takes bodies away: nobody is held
const ACTOR_LIMIT: int = 24
const CHECK_S: float = 0.25
const JUMP_HOURS: float = 0.1
const HEAP_RECT: Rect2 = Rect2(0.65, -1.15, 1.05, 2.3)   # the spoil heap in the pit's own frame (x mirrored by the side)
const HEAP_HIGH_M: float = 0.6
const BLOCK_HIGH_M: float = 2.4
const BIER_LOCAL: Vector2 = Vector2(0.0, 3.1)             # beside the common grave, on the church's side of it (BurialSpots moves it)
const LAY_OUT_NEAR_M: float = 3.0
const THROW_DEPTH: float = 0.12                           # what one spadeful may add while looked at, at most
const THROW_FILL: float = 0.2
const THROW_COMMON: float = 0.25
const MOURN_NEAR_M: float = 60.0                          # who is this near is asked first: the others may not be there in time
const OWN_DEAD_X: float = -1.15                           # the wrapped dead beside their grave, away from the heap
const PIT_DEPTH_M: float = 1.4                            # floor of a pit without the model to ask
const PIT_OPEN: Rect2 = Rect2(-0.55, -1.15, 1.1, 2.3)     # all a grave will take of the ground, and the common grave
const COMMON_OPEN: Rect2 = Rect2(-2.29, -1.14, 4.58, 2.28)
const RIM_OUT_M: float = 0.65                             # from a pit's edge to where a man stands clear of its wall
const DEATH_REACH: Vector3 = Vector3(0.0, 0.0, 0.62)     # the death clip lays a man down backwards, this far to his middle from his feet

## The props (tools/forge); tests put their own stand-ins here.
static var pit_scene: String = "res://scenes/props/burial/grave_pit.tscn"
static var common_scene: String = "res://scenes/props/burial/common_grave.tscn"
static var dead_scene: String = "res://scenes/props/burial/wrapped_dead.tscn"
static var bier_scene: String = "res://scenes/props/burial/hand_bier.tscn"

var active: bool = false               # a morning is on
var facts: BurialRules.Facts = BurialRules.Facts.new()
var mourners: Array[CombatActor] = []
var fled: bool = false
var head_turns: Array[MournerHeadTurn] = []
var crosses_shown: int = -1
var plot: int = 0                      # the grave of the morning that is on, or of the next one (-1: all are taken)
var ground_from_field: bool = true    # off where there is no terrain (tests on the arena floor)
var crew: BurialCrew
## What is there to see (the rule may be ahead of it while looked at).
var depth: float = 0.0
var fill: float = 0.0
var own_down: bool = false
var common_in: int = 0
var pit: Node3D
var common: Node3D
var over: bool = false                 # the morning is over with work left and somebody looking: everything stays as it is

var _plan: Array[BurialRules.Mourner] = []
var _mourner_ids: Array[StringName] = []          # parallel: the villager, &"" for a stand-in
var _called: Dictionary[StringName, BurialRules.Mourner] = {}
var _mourners_over: bool = false
var _common_depth: float = 0.0
var _day: int = -1
var _day_done: int = -1
var _last_hours: float = -1.0
var _check_left_s: float = 0.0
var _near_s: float = 0.0
var _turn_s: float = -1.0              # since the player stayed long enough; -1: heads down
var _grave_root: Node3D
var _cross_root: Node3D
var _common_root: Node3D
var _dead_root: Node3D
var _own_dead: Node3D
var _rest_dead: Array[Node3D] = []
var _bier: Node3D
var _block: StaticBody3D
var _common_block: StaticBody3D
var _left_pit: Node3D                  # a filled grave's model, until it may be swapped for the mound
var _left_site: BurialRules.Site       # ...and where it is: the ground stays open under it as long as it stands
var _cut_key: String = ""
var _in_pit: Array[CombatActor] = [null, null]    # one of the diggers lying dead in the grave [0], in the common grave [1]
var _in_pit_site: Array[BurialRules.Site] = [null, null]


func _ready() -> void:
	add_to_group(GROUP)
	_grave_root = _child("Grave")
	_cross_root = _child("Crosses")
	_common_root = _child("Common")
	_dead_root = _child("Dead")
	crew = BurialCrew.new(self)
	Bus.actor_damaged.connect(_on_actor_damaged)
	PitCuts.prewarm(self)
	process_priority = 100                                 # after the diggers' clips have moved on (BurialCrew.pose_steps)


func _process(_delta: float) -> void:
	crew.pose_steps()


func _child(n: String) -> Node3D:
	var out: Node3D = Node3D.new()
	out.name = n
	add_child(out)
	return out


func _exit_tree() -> void:
	if VillageDirector.current() != null:                  # nobody stays in our hands
		_release_mourners()
		crew.dismiss(false, true)
	PitCuts.set_open([] as Array[PitCuts.Cut])
	if Bus.actor_damaged.is_connected(_on_actor_damaged):
		Bus.actor_damaged.disconnect(_on_actor_damaged)


func _physics_process(delta: float) -> void:
	_check_left_s -= delta
	if _check_left_s <= 0.0:
		_check_left_s = CHECK_S
		refresh()
	crew.tick_leaving(delta)                  # whoever was let go down in a pit is got out of it, whatever else is on
	if active:
		crew.tick(delta)
		if not fled and not over:
			_hold_mourners()
		_tick_heads(delta)


## The hour the morning is read at: the clock's, or the console's. Before the day begins it is the evening of the day before.
func hour() -> float:
	if BurialRules.forced == 1 and BurialRules.forced_hour >= 0.0:
		return BurialRules.forced_hour
	var h: float = Clock.now_hours()
	if BurialRules.forced == 1 and (h < BurialRules.tuning().leave_home_hour or h >= BurialRules.tuning().end_hour):
		return BurialRules.tuning().gather_end_hour + 0.1       # "now" outside a morning: they stand at the grave
	return h + 24.0 if h < Clock.tuning.day_start_hour else h


func _facts_now() -> BurialRules.Facts:
	var f: BurialRules.Facts = BurialRules.facts(Game.state.valley.burial_days, Game.state.valley.burial_counts, Clock.day())
	if BurialRules.forced == 1:
		if f.kind == BurialRules.Kind.NONE:
			f.kind = BurialRules.Kind.VILLAGER
			f.count = 1
			f.grave = BurialRules.burials_before(Game.state.valley.burial_days, Clock.day())
			if f.grave >= BurialRules.tuning().plots:
				f.grave = -1
		if BurialRules.forced_count > 0:
			f.count = BurialRules.forced_count
		if BurialRules.forced_plot >= 0:
			f.grave = BurialRules.forced_plot if BurialRules.forced_plot < BurialRules.tuning().plots else -1
		f.extras = maxi(f.count - (1 if f.grave >= 0 else 0), 0)
		f.common_existed = f.common_before > 0
	return f


## Brings the churchyard up to date with the clock. `seen_matters` false sets it at once (console, loading, tests).
func refresh(seen_matters: bool = true) -> void:
	var day: int = Clock.day()
	var h: float = hour()
	var absolute: float = float(day) * 24.0 + h
	var jumped: bool = _last_hours < 0.0 or absolute < _last_hours - 0.001 or absolute - _last_hours > JUMP_HOURS
	_last_hours = absolute
	if Game.state.time.held_by == &"loading":     # behind the loading screen: what belongs there is there at once
		seen_matters = false
	if active and (day != _day or not seen_matters and BurialRules.forced == 1):
		_take_down(seen_matters)
	var f: BurialRules.Facts = _facts_now()
	var deaths: Dictionary[StringName, int] = Game.state.valley.burial_days
	# from the start of the day the dead are laid out by the graves; the people set out later (BurialTuning)
	var want: bool = (BurialRules.forced == 1) or (BurialRules.forced == -1 and deaths.size() > 0 and _day_done != day)
	want = want and f.kind != BurialRules.Kind.NONE and h < BurialRules.tuning().end_hour
	if want and not active:
		_set_up(f)
		jumped = true
	elif not want and active:
		if seen_matters and BurialRules.forced != 0 and h >= BurialRules.tuning().end_hour and _unfinished() and not _all_unseen():
			over = true                       # nothing pops: it stays until nobody looks
		else:
			_take_down(seen_matters)
	facts = f
	plot = f.grave
	_haul_out(seen_matters)
	if active and over:
		_release_mourners()
		crew.end_of_work()
	elif active:
		if fled and crew.held_count() > 0 and _fight_near():
			crew.flee()
		elif not fled and (_fight_near() or mourners.any(_is_dead)):
			flee_all()                        # a death at the grave scatters them
		_bring_up(seen_matters, h)
		_people(seen_matters, h, jumped)
		if fled:
			_remove_unseen_runners(seen_matters)
	_keep_common(seen_matters, h)
	_tidy(seen_matters)
	var n: int = _graves_filled(h)
	if n != crosses_shown and (crosses_shown < 0 or not seen_matters or _crosses_may_change()):
		_show_crosses(n)
	_open_ground()


## The graves with a cross: those of the mornings before, and this one once its pit is filled.
func _graves_filled(h: float) -> int:
	var before: int = mini(BurialRules.burials_before(Game.state.valley.burial_days, Clock.day()), BurialRules.tuning().plots)
	var today: int = facts.grave
	if facts.kind == BurialRules.Kind.NONE or today < 0:
		return before
	var done: bool = fill >= 1.0 if active else (h >= BurialRules.tuning().filled_hour and BurialRules.forced != 0)
	return maxi(before, today + 1) if done else before


## A cross appears with the diggers' work, or unseen.
func _crosses_may_change() -> bool:
	if active and fill >= 1.0 and crew.held_count() > 0:
		return true
	return unseen(world(grave()), SCENE_RADIUS_M)


## The middle of the pit of the grave in hand (the common grave when all others are taken).
func grave() -> Vector2:
	return site_now().at


## Work of this morning still to be done.
func _unfinished() -> bool:
	if plot >= 0 and (not own_down or fill < 1.0):
		return true
	return facts.extras > 0 and (_common_depth < 1.0 or common_wanted() > 0 or crew.busy())


func _all_unseen() -> bool:
	if plot >= 0 and not unseen(world(site_now().at), SCENE_RADIUS_M):
		return false
	return facts.extras <= 0 or unseen(world(BurialRules.common_site().at), SCENE_RADIUS_M)


func grave_index() -> int:
	return facts.grave


func site_now() -> BurialRules.Site:
	return BurialRules.common_site() if plot < 0 else BurialRules.site(plot)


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
			if not BurialRules.tuning().yard.grow(1.0).has_point(at):
				continue
			var size: Vector2 = Vector2(1.0, 2.0)
			if not mound:
				var box: Array = JsonUtil.get_array(mesh, "solid_box")
				size = Vector2(JsonUtil.to_float(box[0]), JsonUtil.to_float(box[2])) if box.size() == 3 else Vector2.ONE
			var yaw: float = deg_to_rad(JsonUtil.to_float(row[4]))
			var span: Vector2 = Vector2(absf(cos(yaw)) * size.x + absf(sin(yaw)) * size.y, absf(sin(yaw)) * size.x + absf(cos(yaw)) * size.y)
			out.append(Rect2(at - span * 0.5, span))
	return out


## The ground under each old grave of the yard, squared to the axes.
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
		var turned: Transform2D = Transform2D(-deg_to_rad(JsonUtil.get_float(g, "yaw")), foot)       # yaw turns +Z toward +X
		out.append(turned * OLD_GRAVE)
	return out


## True when the player cannot see a change within `radius` of `centre`: far away, or not looking there.
func unseen(centre: Vector3, radius: float, never_near: float = NEVER_NEAR_M) -> bool:
	var cam: Camera3D = get_viewport().get_camera_3d()
	var player: Node3D = get_tree().get_first_node_in_group(GroupNames.PLAYER) as Node3D
	var eye: Vector3 = cam.global_position if cam != null else (player.global_position if player != null else Vector3.INF)
	if eye == Vector3.INF:
		return true
	var to: Vector3 = centre - eye
	var dist: float = Vector2(to.x, to.z).length()
	if dist > FAR_M:
		return true
	if dist < never_near or cam == null:
		return false
	var size: Vector2 = cam.get_viewport().get_visible_rect().size
	var half_wide: float = atan(tan(deg_to_rad(cam.fov) * 0.5) * size.x / maxf(size.y, 1.0))
	var off: float = (-cam.global_transform.basis.z).angle_to(to.normalized())
	return off > half_wide + asin(clampf(radius / dist, 0.0, 1.0)) + deg_to_rad(8.0)


## No ambush, muster or Regola running.
func _quiet() -> bool:
	var wave: WaveDirector = get_tree().get_first_node_in_group(WaveDirector.GROUP) as WaveDirector
	if wave != null and wave.phase != WaveDirector.Phase.IDLE:
		return false
	var watch: WitnessService = WitnessService.current()
	if watch != null and watch.watch != null and watch.watch.muster.active:
		return false
	return not Regola.is_on()


## ...and room for stand-in mourners among the animated actors.
func _room() -> bool:
	var live: int = 0
	for n: Node in get_tree().get_nodes_in_group(&"combat_actor"):
		var a: CombatActor = n as CombatActor
		if a.body != CombatActor.Body.DEAD and not a.civil:    # the village's people have a limit of their own (VillageDirector)
			live += 1
	return live + 9 <= ACTOR_LIMIT


static func _is_dead(a: CombatActor) -> bool:
	return is_instance_valid(a) and a.body == CombatActor.Body.DEAD


func _fight_near() -> bool:
	var at: Vector3 = world(grave())
	var near_m: float = BurialRules.tuning().flee_fight_m
	var wave: WaveDirector = get_tree().get_first_node_in_group(WaveDirector.GROUP) as WaveDirector
	if wave != null and wave.phase != WaveDirector.Phase.IDLE and wave.player != null and wave.player.global_position.distance_to(at) < near_m:
		return true
	for n: Node in get_tree().get_nodes_in_group(&"combat_actor"):
		var a: CombatActor = n as CombatActor
		if mourners.has(a) or crew.holds(a) or a.body == CombatActor.Body.DEAD or a.brain == null or a.staged:
			continue
		if a.brain.state >= Brain.S.APPROACH and a.brain.state <= Brain.S.BLOCK and a.global_position.distance_to(at) < near_m:
			return true
	return false


# --- setting up and taking down -------------------------------------------------------------------------------------

func _set_up(f: BurialRules.Facts) -> void:
	active = true
	facts = f
	plot = f.grave
	_day = Clock.day()
	fled = false
	_mourners_over = false
	_near_s = 0.0
	_turn_s = -1.0
	_day_done = -1
	depth = 0.0
	fill = 0.0
	own_down = false
	common_in = f.common_before
	_common_depth = 1.0 if f.common_existed else 0.0
	crew.reset()
	over = false
	_retire_pit(false)
	if plot >= 0:
		var s: BurialRules.Site = site_now()
		pit = _prop(_grave_root, pit_scene, s.at, s.yaw)
		if pit != null:
			pit.visible = false
			_set_pit()
		_own_dead = _prop(_dead_root, dead_scene, s.to_yard(Vector2(OWN_DEAD_X, 0.0)), s.yaw)
		if _own_dead != null:
			_own_dead.position.y += WrappedDead.RESTS_M
			_own_dead.visible = false
	if f.extras > 0:
		var c: BurialRules.Site = BurialRules.common_site()
		var bier_at: Vector2 = c.to_yard(BurialSpots.bier(self))
		_bier = _prop(_dead_root, bier_scene, bier_at, c.yaw + PI * 0.5)
		if _bier != null:
			_bier.visible = false
		for i: int in range(mini(f.extras, BurialRules.tuning().watched_common)):
			var body: Node3D = _prop(_dead_root, dead_scene, bier_at, c.yaw)
			if body != null:
				body.set(&"variant", i % 3)
				body.visible = false
				_rest_dead.append(body)
				_lay_on_bier(body, i)
	_show_crosses(_graves_filled(hour()))


func _take_down(seen_matters: bool) -> void:
	_release_mourners()
	crew.dismiss()
	_haul_out(seen_matters)
	active = false
	over = false
	_day_done = _day
	_retire_pit(seen_matters)
	for c: Node in _dead_root.get_children():
		c.set_meta(&"gone", true)
		if not seen_matters or unseen((c as Node3D).global_position, 1.5):
			_dead_root.remove_child(c)
			c.queue_free()
	_own_dead = null
	_bier = null
	_rest_dead.clear()
	crosses_shown = -1


## The model of a grave that is done with: gone at once when it may, else when nobody looks.
func _retire_pit(seen_matters: bool) -> void:
	if _block != null:
		_block.queue_free()
		_block = null
	if pit == null:
		return
	if _left_pit != null:
		_left_pit.get_parent().remove_child(_left_pit)
		_left_pit.queue_free()
	_left_pit = pit
	_left_site = site_now()
	pit = null
	if not seen_matters or not _left_pit.visible:
		_left_pit.get_parent().remove_child(_left_pit)
		_left_pit.queue_free()
		_left_pit = null


func _tidy(seen_matters: bool) -> void:
	if _left_pit != null and (not seen_matters or unseen(_left_pit.global_position, SCENE_RADIUS_M)):
		_left_pit.get_parent().remove_child(_left_pit)
		_left_pit.queue_free()
		_left_pit = null
		crosses_shown = -1
	if active:
		return
	for c: Node in _dead_root.get_children():
		if not seen_matters or unseen((c as Node3D).global_position, 1.5):
			_dead_root.remove_child(c)
			c.queue_free()


func _prop(root: Node3D, path: String, spot: Vector2, yaw: float) -> Node3D:
	if not ResourceLoader.exists(path):
		return null
	var n: Node3D = (load(path) as PackedScene).instantiate() as Node3D
	root.add_child(n)
	n.global_position = world(spot)
	n.rotation.y = yaw
	if ground_from_field and n is BurialEarth:            # rim and heap lie as the churchyard slopes
		(n as BurialEarth).fit_ground(func(at: Vector2) -> float: return HeightField.shared().height_at(at.x, at.y))
	return n


# --- what is to be seen ---------------------------------------------------------------------------------------------

## What nobody sees change follows the rule; what is looked at waits for the diggers' work.
func _bring_up(seen_matters: bool, h: float) -> void:
	var site: BurialRules.Site = site_now()
	var here: bool = not seen_matters or unseen(world(site.at), SCENE_RADIUS_M)
	if plot >= 0 and here and not fouled(false):
		var want: float = BurialRules.pit_depth(plot, h)
		if want > depth and _may_open(depth, false):
			depth = want
		if want > 0.0 and depth > 0.0 and pit != null:
			pit.visible = true
		fill = maxf(fill, BurialRules.pit_fill(h))
		own_down = own_down or BurialRules.lowered(h)
	# the wrapped dead are small: they may be laid out behind the back of one who stands near
	if _own_dead != null and not own_down and not _own_dead.visible:
		_own_dead.visible = not seen_matters or unseen(_own_dead.global_position, 1.0, LAY_OUT_NEAR_M)
	var at_common: bool = not seen_matters or unseen(world(BurialRules.common_site().at), SCENE_RADIUS_M)
	if at_common and facts.extras + facts.common_before > 0 and not fouled(true):
		var want_depth: float = BurialRules.common_depth(facts, h)
		if want_depth > _common_depth and _may_open(_common_depth, true):
			_common_depth = want_depth
		common_in = maxi(common_in, BurialRules.common_dead(facts, h))
	_show_bier(seen_matters, at_common)
	_set_pit()


## The hand bier by the common grave, with those still to go into it.
func _show_bier(seen_matters: bool, at_common: bool) -> void:
	if _bier == null:
		return
	var may_appear: bool = not seen_matters or unseen(_bier.global_position, 1.5, LAY_OUT_NEAR_M)
	_bier.visible = _bier.visible or may_appear
	var left: int = facts.common_before + facts.extras - common_in
	for i: int in range(_rest_dead.size()):
		var body: Node3D = _rest_dead[i]
		if crew.carrying(body):
			continue
		if body.has_meta(&"dropped"):               # where the two let it fall, until nobody looks
			if not at_common:
				continue
			body.remove_meta(&"dropped")
		var want: bool = i < left
		if want and not body.visible and may_appear:
			body.visible = true
		elif not want and at_common:
			body.visible = false
		if body.visible:
			_lay_on_bier(body, i)


func _set_pit() -> void:
	if pit == null:
		return
	pit.set(&"depth", depth)
	pit.set(&"fill", fill)
	pit.set(&"dead", 1 if own_down else 0)
	if own_down and _own_dead != null:
		_own_dead.visible = false


## The common grave is there from the first morning it is needed, for good.
func _keep_common(seen_matters: bool, h: float) -> void:
	var total: int = facts.common_before
	var needed: bool = facts.common_existed
	var want_depth: float = 1.0 if needed else 0.0
	if facts.kind != BurialRules.Kind.NONE and facts.extras > 0 and BurialRules.forced != 0:
		if active:
			needed = needed or _common_depth > 0.0
			want_depth = _common_depth
			total = common_in
		elif h >= BurialRules.tuning().leave_home_hour:
			needed = true
			want_depth = 1.0 if h >= BurialRules.tuning().end_hour else BurialRules.common_depth(facts, h)
			total = BurialRules.common_dead(facts, h)
	if not needed or want_depth <= 0.0:
		if common != null and (not seen_matters or unseen(common.global_position, SCENE_RADIUS_M)) and not facts.common_existed:
			_drop_common()
		return
	var site: BurialRules.Site = BurialRules.common_site()
	if common == null:
		common = _prop(_common_root, common_scene, site.at, site.yaw)
		if common == null:
			return
		common.visible = false
	if not common.visible:
		if seen_matters and not unseen(common.global_position, SCENE_RADIUS_M) and not (active and crew.held_count() > 0):
			return
		common.visible = true
	elif not active and seen_matters and not unseen(common.global_position, SCENE_RADIUS_M):
		return                                # the morning is over with work left: it is made good behind the player's back
	common.set(&"depth", want_depth)
	common.set(&"covered", mini(facts.common_before if active else total, 60))      # yesterday's lie under earth
	common.set(&"dead", mini(total, 60))
	common.set(&"earth", BurialRules.common_earth(facts, h) if active else 1.0)


func _drop_common() -> void:
	common.get_parent().remove_child(common)
	common.queue_free()
	common = null


func common_depth_now() -> float:
	return _common_depth


## How many of this morning's are still to be carried into the common grave by hand.
func common_wanted() -> int:
	return maxi(mini(facts.extras, BurialRules.tuning().watched_common) - (common_in - facts.common_before), 0)


# --- the diggers' work (BurialCrew) ----------------------------------------------------------------------------------

func on_dug() -> void:
	var want: float = BurialRules.pit_depth(plot, hour())
	if want <= depth or fouled(false) or not _may_open(depth, false):
		return
	depth = minf(want, depth + THROW_DEPTH)      # what lagged is made good spade by spade
	if pit != null:
		pit.visible = true
	_set_pit()
	_open_ground()                               # the wall follows the opening at once


func on_common_dug() -> void:
	var want: float = BurialRules.common_depth(facts, hour())
	if want <= _common_depth or fouled(true) or not _may_open(_common_depth, true):
		return
	_common_depth = minf(want, _common_depth + THROW_COMMON)      # loose and shallow: it goes faster
	_keep_common(true, hour())
	_open_ground()


func on_filled() -> void:
	if fouled(false):
		return
	fill = maxf(fill, minf(BurialRules.pit_fill(hour()), fill + THROW_FILL))
	_set_pit()
	_open_ground()


func on_own_released() -> void:
	own_down = true
	_set_pit()


func on_common_released() -> void:
	common_in = mini(common_in + 1, facts.common_before + facts.extras)
	_keep_common(true, hour())


## How far below the ground the floor of a pit is (negative).
func floor_of(of_common: bool) -> float:
	var node: Node3D = common if of_common else pit
	if node != null and node.has_method(&"floor_y"):
		return node.call(&"floor_y")
	return -PIT_DEPTH_M * (_common_depth if of_common else depth)


## The wrapped dead of the own grave, or the next to be lifted off the bier; null when there is none.
func dead_to_carry(own: bool) -> Node3D:
	if own:
		return _own_dead if _own_dead != null and _own_dead.visible and not crew.carrying(_own_dead) else null
	for i: int in range(_rest_dead.size() - 1, -1, -1):
		if is_instance_valid(_rest_dead[i]) and _rest_dead[i].visible and not crew.carrying(_rest_dead[i]):
			return _rest_dead[i]
	return null


## The two ran off with it: unseen it is back where it lay, else it stays on the ground where they let it fall.
func put_back(carried: Node3D) -> void:
	if carried == null or not is_instance_valid(carried) or not carried.is_inside_tree():
		return
	carried.set(&"sag", 0.0)
	if not unseen(carried.global_position, 1.5):
		var at: Vector3 = to_local(carried.global_position)
		var yaw: float = carried.global_rotation.y
		carried.global_position = world(Vector2(at.x, at.z)) + Vector3.UP * WrappedDead.RESTS_M
		carried.global_rotation = Vector3(0.0, yaw, 0.0)
		carried.set_meta(&"dropped", true)
	elif carried == _own_dead:
		var s: BurialRules.Site = site_now()
		carried.global_position = world(s.to_yard(Vector2(OWN_DEAD_X, 0.0))) + Vector3.UP * WrappedDead.RESTS_M
		carried.global_rotation = Vector3(0.0, s.yaw + global_rotation.y, 0.0)
	else:
		_lay_on_bier(carried, maxi(_rest_dead.find(carried), 0))


# --- in the pits ----------------------------------------------------------------------------------------------------

## A digger has died down in a pit: he lies on its floor, and nothing is dug or filled over him while anybody looks.
func lies_in(body: CombatActor, s: BurialRules.Site, in_common: bool) -> void:
	var yaw: float = s.yaw + global_rotation.y + (PI * 0.5 if in_common else 0.0)     # along the pit
	var off: Vector2 = Vector2(-1.3, 0.0) if in_common else Vector2.ZERO
	var at: Vector3 = world(s.to_yard(off)) + Vector3.UP * floor_of(in_common)
	body.lies_in_hole = true
	body.seated = true
	if body.animator != null:                 # one of the village whose clips were stepped by hand (far off): it falls to the end
		body.animator.tree.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_IDLE
	body.velocity = Vector3.ZERO
	body.global_transform = Transform3D(Basis(Vector3.UP, yaw), at - Basis(Vector3.UP, yaw) * DEATH_REACH)
	_in_pit[int(in_common)] = body
	_in_pit_site[int(in_common)] = s


func fouled(in_common: bool) -> bool:
	var body: CombatActor = _in_pit[int(in_common)]
	return body != null and is_instance_valid(body)


## Unseen he is lifted out and laid beside it (the whole of him on the ground, BurialSpots), and the work can go on.
func _haul_out(seen_matters: bool) -> void:
	for k: int in range(2):
		var body: CombatActor = _in_pit[k]
		if body == null or not is_instance_valid(body):
			continue
		var s: BurialRules.Site = _in_pit_site[k]
		if not seen_matters or unseen(world(s.at), SCENE_RADIUS_M):
			var here: Vector3 = to_local(body.global_position)
			var lie: BurialSpots.Lie = BurialSpots.lie(self, Vector2(here.x, here.z), s, k == 1, body)
			var basis_of: Basis = Basis(Vector3.UP, atan2(lie.way.x, lie.way.y) + global_rotation.y)
			body.global_transform = Transform3D(basis_of, world(lie.mid) - basis_of * DEATH_REACH)
			body.lies_in_hole = false
			_in_pit[k] = null


## The nearest free ground beside a pit (churchyard x, z) for `who`, from `local` (this node's frame).
func rim_spot(local: Vector3, s: BurialRules.Site, in_common: bool, who: Node3D = null) -> Vector2:
	return BurialSpots.stand(self, Vector2(local.x, local.z), s, in_common, who)


## The ground the wrapped dead and the hand bier take (churchyard, squared).
func dead_rects() -> Array[Rect2]:
	var out: Array[Rect2] = []
	var lying: Array[Node3D] = _rest_dead.duplicate()
	if _own_dead != null:
		lying.append(_own_dead)
	for n: Node3D in lying:
		if is_instance_valid(n) and n.visible:
			out.append(_node_rect(n, Vector2(0.35, 1.0)))
	if _bier != null and _bier.visible:
		out.append(_node_rect(_bier, Vector2(BurialSpots.BIER_HALF.y, BurialSpots.BIER_HALF.x)))
	return out


func _node_rect(n: Node3D, half: Vector2) -> Rect2:
	var at: Vector3 = to_local(n.global_position)
	return PitCuts.world_rect(Transform3D(Basis(Vector3.UP, n.global_rotation.y - global_rotation.y), Vector3(at.x, 0.0, at.z)),
			Rect2(-half, half * 2.0))


## True for one of the village who is, or is to be, at the grave as a mourner.
func is_mourner(id: StringName) -> bool:
	return _called.has(id) or _mourner_ids.has(id)


## True while `local` is still within the wall round that pit.
func in_pit_block(local: Vector3, s: BurialRules.Site, in_common: bool) -> bool:
	var rect: Rect2 = COMMON_OPEN if in_common else PIT_OPEN
	return rect.grow(0.45).has_point(s.to_grave(Vector2(local.x, local.z)))


func _lay_on_bier(body: Node3D, i: int) -> void:
	if _bier != null and _bier.has_method(&"place_of"):
		var place: Transform3D = _bier.call(&"place_of", i)
		body.global_transform = _bier.global_transform * place


## The frame of the dead lying at `node` (BurialPair): on the ground under its middle, -Z toward its head.
func frame_of(node: Node3D) -> Transform3D:
	var at: Vector3 = node.global_position
	at.y = global_position.y
	return Transform3D(Basis(Vector3.UP, node.global_rotation.y), at)


## ...and where the two set it down: in the own grave's own frame, or by the common grave for a swing.
func goal_frame(own: bool) -> Transform3D:
	if own:
		var s: BurialRules.Site = site_now()
		return Transform3D(Basis(Vector3.UP, s.yaw + global_rotation.y), world(s.at))
	var c: BurialRules.Site = BurialRules.common_site()
	var base: Transform3D = Transform3D(Basis(Vector3.UP, c.yaw + global_rotation.y), world(c.at))
	if common != null and common.has_method(&"swing_from"):
		var from: Transform3D = common.call(&"swing_from", common_in)
		return base * from
	return base * Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(0.0, 0.0, 1.65))


## Where the thrown dead comes to rest (world).
func landing() -> Transform3D:
	var c: BurialRules.Site = BurialRules.common_site()
	var base: Transform3D = Transform3D(Basis(Vector3.UP, c.yaw + global_rotation.y), world(c.at))
	if common != null and common.has_method(&"landing"):
		var spot: Transform3D = common.call(&"landing", common_in)
		if common is CommonGrave:                          # its places are those of the finished grave
			spot.origin.y += CommonGrave.DEEP_M - CommonGrave.metres(_common_depth)
		return base * spot
	return base.translated(Vector3.DOWN * PIT_DEPTH_M)


# --- the people -----------------------------------------------------------------------------------------------------

func _people(seen_matters: bool, h: float, jumped: bool) -> void:
	var t: BurialTuning = BurialRules.tuning()
	var village: VillageDirector = VillageDirector.current()
	if not _quiet():
		_release_mourners()
		crew.dismiss(false)
		return
	var gathering: bool = h >= t.mass_out_hour and h < t.mourners_leave_hour
	if not gathering and h >= t.mourners_leave_hour and not fled:
		_release_mourners()
		_mourners_over = true
	if fled and crew.replaced and crew.diggers.is_empty():
		return
	if village == null:
		if gathering and not fled and mourners.is_empty() and _room() and (not seen_matters or unseen(world(grave()), SCENE_RADIUS_M)):
			_stand_in_mourners()
		return
	var player: Node3D = get_tree().get_first_node_in_group(GroupNames.PLAYER) as Node3D
	if player != null and player.global_position.distance_to(world(grave())) > PEOPLE_FAR_M:
		_release_mourners()
		crew.dismiss()                        # far off nothing is to be seen: the rule does the work
		return
	if (not fled or not _fight_near()) and h >= t.leave_home_hour:
		var late: bool = jumped and h > t.dig_start_hour
		crew.muster(late, _seconds_to(h, t.dig_start_hour) * t.walk_late_share)
	if gathering and not fled and not _mourners_over:
		if _called.is_empty() and mourners.is_empty():
			_call_mourners(village)
		for id: StringName in _called:
			if not village.is_summoned(id):
				var m: BurialRules.Mourner = _called[id]
				village.summon(id, world(m.spot), facing(m.spot, grave()), jumped and h >= t.gather_end_hour,
						_seconds_to(h, t.gather_end_hour) * t.walk_late_share)


func _seconds_to(from_hour: float, to_hour: float) -> float:
	return maxf(ClockRules.seconds_of_hour(to_hour, Clock.tuning) - ClockRules.seconds_of_hour(from_hour, Clock.tuning), 0.0)


## Who stands at the grave: the priest at its head, then those of the village who are not digging.
func _call_mourners(village: VillageDirector) -> void:
	var plan: Array[BurialRules.Mourner] = _plan_now()
	var busy: Array[StringName] = crew.used.duplicate()
	var pool: Array[StringName] = []
	var at_grave: Vector3 = world(grave())
	var far: Array[StringName] = []
	for id: StringName in village.mourner_ids(village.people().size()):
		if busy.has(id) or id == PRIEST or not village.is_grown(id) or village.carries(id):
			continue
		if village.position_of(id).distance_to(at_grave) <= MOURN_NEAR_M:
			pool.append(id)
		else:
			far.append(id)
	pool.append_array(far)
	pool = pool.slice(0, plan.size())
	if village.people().has(PRIEST):
		var s: BurialRules.Site = site_now()
		var head: BurialRules.Mourner = BurialRules.Mourner.new()
		head.spot = s.to_yard(Vector2(0.0, -1.95))
		head.pose = &"Mourn"
		head.turn_order = plan.size()
		_called[PRIEST] = head
		plan = plan.filter(func(m: BurialRules.Mourner) -> bool: return m.spot.distance_to(head.spot) > 0.55)
	for m: BurialRules.Mourner in plan:
		if pool.is_empty():
			break
		var pick: int = 0
		var sex: String = "m" if BurialRules.MEN.has(m.body) else "f"
		for i: int in range(pool.size()):
			if village.looks.sex_of(pool[i]) == sex:
				pick = i
				break
		var id: StringName = pool[pick]
		pool.remove_at(pick)
		var look: VillageLooks.Look = village.wear_of(id)
		m.worn = look.body if look != null else &""
		if m.pose == BurialRules.POSE_MEN and village.looks.sex_of(id) != "m":
			m.pose = &"Mourn"
		_called[id] = m


func _plan_now() -> Array[BurialRules.Mourner]:
	var blocked: Array[Rect2] = props()
	if facts.extras > 0 or facts.common_before > 0:
		blocked.append(PitCuts.world_rect(Transform3D(Basis(Vector3.UP, BurialRules.common_site().yaw),
				Vector3(BurialRules.common_site().at.x, 0.0, BurialRules.common_site().at.y)), Rect2(-2.25, -1.1, 4.5, 2.2)))
	if plot >= 0:
		var s: BurialRules.Site = site_now()
		for spot: Vector2 in [Vector2(OWN_DEAD_X, -0.6), Vector2(OWN_DEAD_X, 0.6), BurialCrew.REST_A, BurialCrew.REST_B]:
			blocked.append(Rect2(s.to_yard(spot), Vector2.ZERO))       # where the dead lie and the two stand
	if facts.extras > 0:                                               # the bier, the second pair, and the bearers' swing
		var c: BurialRules.Site = BurialRules.common_site()
		if _bier != null:
			blocked.append(_node_rect(_bier, Vector2(BurialSpots.BIER_HALF.y, BurialSpots.BIER_HALF.x)))
		for spot: Vector2 in BurialCrew.COMMON_REST:
			blocked.append(Rect2(c.to_yard(spot), Vector2.ZERO))
		blocked.append(BurialSpots.yard_rect(c, BurialSpots.SWING_AREA))
	return BurialRules.plan(Game.state.valley.world_seed, _day, facts.kind as BurialRules.Kind, plot, blocked)


## Those who have come are held by the grave, heads down.
func _hold_mourners() -> void:
	if _called.is_empty() or _mourners_over:
		return
	var village: VillageDirector = VillageDirector.current()
	if village == null:
		return
	for id: StringName in _called.keys():
		if not village.has_come(id):
			continue
		if village.carries(id):                  # she has taken up her infant since
			village.dismiss(id)
			_called.erase(id)
			continue
		var a: CombatActor = village.hold(id)
		if a == null:
			continue
		var m: BurialRules.Mourner = _called[id]
		_called.erase(id)
		a.global_position = world(m.spot)
		a.rotation.y = facing(m.spot, grave())
		_pose(a, m)
		mourners.append(a)
		_mourner_ids.append(id)
		_plan.append(m)


func _stand_in_mourners() -> void:
	_plan = _plan_now()
	for m: BurialRules.Mourner in _plan:
		var a: CombatActor = _mourner(m)
		for other: CombatActor in mourners:          # shoulder to shoulder: they do not push each other off their places
			a.add_collision_exception_with(other)
			other.add_collision_exception_with(a)
		mourners.append(a)
		_mourner_ids.append(&"")


func _mourner(m: BurialRules.Mourner) -> CombatActor:
	var def: ActorDef = Content.actor(BurialRules.VILLAGER_ID)
	var a: CombatActor = def.scene.instantiate() as CombatActor
	var unarmed: ActorDef = def.duplicate() as ActorDef
	unarmed.weapon_id = &""                              # nobody brings a pitchfork to a grave
	var arch: ArchetypeDef = (Content.get_def(&"arch_villager") as ArchetypeDef).duplicate() as ArchetypeDef
	arch.model_candidates = [BODIES[m.body]] as Array[String]
	var clips: Dictionary[StringName, StringName] = arch.clips.duplicate()
	clips[&"mourn"] = m.pose                              # the animator takes only the clips its archetype names
	arch.clips = clips
	a.actor_def = unarmed
	a.archetype = arch
	a.variant = 0
	var at: Vector3 = world(m.spot)
	add_child(a)
	a.global_position = at
	a.rotation.y = facing(m.spot, grave()) - global_rotation.y
	a.staged = true
	a.holds_place = true
	a.add_to_group(MOURNER_GROUP)            # still a person who sees, once they have fled
	for z: HitZone in a.zones:
		(z.get_parent() as ZoneMount).sync_zone()
	a.play(&"mourn", 1.0, true)
	_add_head_turn(a, m.body if BurialRules.HOODED_BODIES.has(m.body) else -1)
	return a


func _pose(a: CombatActor, m: BurialRules.Mourner) -> void:
	for z: HitZone in a.zones:
		(z.get_parent() as ZoneMount).sync_zone()
	a.add_to_group(MOURNER_GROUP)
	var logical: StringName = &"mourn_c" if m.pose == &"Mourn_C" else (&"mourn_b" if m.pose == &"Mourn_B" else &"mourn")
	a.play(logical, 1.0, true)
	_add_head_turn(a, -1)


func _add_head_turn(a: CombatActor, hooded_stand_in: int) -> void:
	var turn: MournerHeadTurn = null
	if a.skeleton != null:
		turn = MournerHeadTurn.new()
		turn.name = "HeadTurn"
		a.skeleton.add_child(turn)
		if not turn.setup(a, a.skeleton):
			turn.queue_free()
			turn = null
		elif hooded_stand_in >= 0:
			turn.lift_deg = MournerHeadTurn.LIFT_HOODED_DEG
	head_turns.append(turn)


## The service is over (or broken off): villagers go back to their day, stand-ins are gone.
func _release_mourners() -> void:
	var village: VillageDirector = VillageDirector.current()
	for i: int in range(mourners.size()):
		var a: CombatActor = mourners[i]
		if head_turns[i] != null and is_instance_valid(head_turns[i]):
			head_turns[i].queue_free()
		if not is_instance_valid(a):
			continue
		a.remove_from_group(MOURNER_GROUP)
		if _mourner_ids[i] != &"":
			if village != null:
				village.release(_mourner_ids[i])
				village.dismiss(_mourner_ids[i])
		elif a.body != CombatActor.Body.DEAD:     # the dead stay where they fell
			a.queue_free()
	if village != null:
		for id: StringName in _called:
			village.dismiss(id)
	_called.clear()
	mourners.clear()
	head_turns.clear()
	_mourner_ids.clear()
	_plan.clear()


## Those who ran and are out of sight are gone home (stand-ins); villagers go on with their day.
func _remove_unseen_runners(seen_matters: bool) -> void:
	for i: int in range(mourners.size() - 1, -1, -1):
		var a: CombatActor = mourners[i]
		if is_instance_valid(a) and _mourner_ids[i] == &"" and a.body != CombatActor.Body.DEAD \
				and (not seen_matters or unseen(a.global_position, 1.0)):
			a.queue_free()
			mourners.remove_at(i)
			head_turns.remove_at(i)
			_mourner_ids.remove_at(i)
			_plan.remove_at(i)


func _on_actor_damaged(actor_id: StringName, _hit: HitResult) -> void:
	if fled:                                   # those who came after are no braver
		for d: BurialCrew.Digger in crew.diggers:
			if d.held and is_instance_valid(d.body) and d.body.actor_id == actor_id:
				crew.flee()
				return
	for a: CombatActor in mourners:
		if is_instance_valid(a) and a.actor_id == actor_id:
			flee_all()
			return
	for d: BurialCrew.Digger in crew.diggers:
		if d.held and is_instance_valid(d.body) and d.body.actor_id == actor_id:
			flee_all()
			return


func flee_all() -> void:
	if fled:
		return
	fled = true
	_turn_s = -1.0
	crew.ran.append_array(_mourner_ids)
	crew.ran.append_array(_called.keys())
	var village: VillageDirector = VillageDirector.current()
	for i: int in range(mourners.size()):
		var a: CombatActor = mourners[i]
		if head_turns[i] != null:
			head_turns[i].weight = 0.0
		if not is_instance_valid(a) or a.body == CombatActor.Body.DEAD:
			continue
		if _mourner_ids[i] != &"" and village != null:
			village.release(_mourner_ids[i])
			village.dismiss(_mourner_ids[i])
		scare(a)
	if village != null:
		for id: StringName in _called:
			village.dismiss(id)
	_called.clear()
	crew.flee()


## Lets go of a held body and sends it running.
static func scare(a: CombatActor) -> void:
	a.staged = false
	a.holds_place = false
	a.seated = false
	if a.brain is VillagerBrain:
		(a.brain as VillagerBrain).provoked = true
	(a.brain as HumanoidBrain).panic()


# --- the ground -----------------------------------------------------------------------------------------------------

func _pit_rect() -> Rect2:
	if pit != null and pit.has_method(&"cut_rect"):
		var cut: Rect2 = pit.call(&"cut_rect")
		if cut.has_area():                       # none while it is not dug: the ground it will take
			return cut
	return PIT_OPEN


func _common_rect() -> Rect2:
	if common != null and common.has_method(&"cut_rect"):
		var cut: Rect2 = common.call(&"cut_rect")
		if cut.has_area():
			return cut
	return COMMON_OPEN


## The ground opens (while the turf is cut) only with nobody on the whole of what it will take.
func _may_open(now: float, in_common: bool) -> bool:
	return now >= BurialEarth.TURF or not _occupied(COMMON_OPEN if in_common else PIT_OPEN, in_common)


## True while somebody who is not at work here stands on `rect` (in the frame of the grave of `of_common`).
func _occupied(rect: Rect2, of_common: bool = false) -> bool:
	if not rect.has_area():
		return false
	var s: BurialRules.Site = BurialRules.common_site() if of_common else site_now()
	var people: Array[Node] = get_tree().get_nodes_in_group(&"combat_actor")
	var player: Node = get_tree().get_first_node_in_group(GroupNames.PLAYER)
	if player != null:
		people.append(player)
	for n: Node in people:
		var body: Node3D = n as Node3D
		var actor: CombatActor = n as CombatActor
		if actor != null and (actor.body == CombatActor.Body.DEAD or crew.holds(actor) or mourners.has(actor)):
			continue
		var local: Vector3 = to_local(body.global_position)
		if rect.grow(0.4).has_point(s.to_grave(Vector2(local.x, local.z))):
			return true
	return false


## The open pits the ground is cut for, and round which bodies cannot walk.
func _open_ground() -> void:
	var eye: Node3D = get_viewport().get_camera_3d()
	if eye == null:
		eye = get_tree().get_first_node_in_group(GroupNames.PLAYER) as Node3D
	var cuts: Array[PitCuts.Cut] = []
	var key: String = ""
	var pit_open: bool = pit != null and pit.visible and depth > 0.05
	if pit_open and _pit_rect().has_area():
		cuts.append(_cut(site_now(), _pit_rect()))
	if _left_pit != null and _left_pit.visible:
		var left: Rect2 = _left_pit.call(&"cut_rect") if _left_pit.has_method(&"cut_rect") else Rect2()
		cuts.append(_cut(_left_site, left if left.has_area() else PIT_OPEN))
	var common_open: bool = common != null and common.visible and _common_rect().has_area()
	if common_open:
		cuts.append(_cut(BurialRules.common_site(), _common_rect()))
	if eye != null:
		cuts = cuts.filter(func(c: PitCuts.Cut) -> bool: return c.at.origin.distance_to(eye.global_position) < CUT_NEAR_M)
	for c: PitCuts.Cut in cuts:
		key += "%s%s;" % [c.at, c.rect]
	if key != _cut_key:
		_cut_key = key
		PitCuts.set_open(cuts)
	var walls: Array[Rect2] = [_pit_rect().grow(0.08), _heap_rect(site_now())]
	_block = _keep_block(_block, pit_open and fill < 1.0, site_now(), walls, false)
	_common_block = _keep_block(_common_block, common_open, BurialRules.common_site(), [_common_rect().grow(0.08)] as Array[Rect2], true)


func _cut(s: BurialRules.Site, rect: Rect2) -> PitCuts.Cut:
	var out: PitCuts.Cut = PitCuts.Cut.new()
	out.at = Transform3D(Basis(Vector3.UP, s.yaw + global_rotation.y), world(s.at))
	out.rect = rect
	return out


## The ground the spoil heap stands on, in the pit's frame: it grows as the pit does.
func _heap_rect(s: BurialRules.Site) -> Rect2:
	var side: Rect2 = HEAP_RECT
	if s.heap < 0.0:
		side.position.x = -HEAP_RECT.end.x
	var share: float = clampf(sqrt(depth), 0.3, 1.0)
	return Rect2(side.get_center() - side.size * share * 0.5, side.size * share)


## A wall round an open pit and its heap that stops bodies only: nobody falls in or stands on air. It grows as they do, each
## part only when nobody stands where it comes to be: never shut on somebody.
func _keep_block(have: StaticBody3D, want: bool, s: BurialRules.Site, parts: Array[Rect2], in_common: bool) -> StaticBody3D:
	if not want:
		if have != null:
			have.queue_free()
		return null
	var body: StaticBody3D = have
	if body == null:
		body = StaticBody3D.new()
		body.name = "CommonBlock" if in_common else "PitBlock"
		body.collision_layer = Layers.PIT
		body.collision_mask = 0
		for i: int in range(parts.size()):
			var made: CollisionShape3D = CollisionShape3D.new()
			made.shape = BoxShape3D.new()
			made.disabled = true
			body.add_child(made)
		add_child(body)
		body.global_position = world(s.at)
		body.rotation.y = s.yaw
	for i: int in range(parts.size()):
		var shape: CollisionShape3D = body.get_child(i) as CollisionShape3D
		var part: Rect2 = parts[i]
		var has: Rect2 = shape.get_meta(&"rect", Rect2())
		if part == has or _occupied(part.grow(-0.08), in_common):
			continue
		(shape.shape as BoxShape3D).size = Vector3(part.size.x, BLOCK_HIGH_M, part.size.y)
		shape.position = Vector3(part.get_center().x, BLOCK_HIGH_M * 0.5, part.get_center().y)
		shape.disabled = false
		shape.set_meta(&"rect", part)
	return body


## The open pits (churchyard, squared), for the walk of a held body; with `inside` its own goal's pit is left out.
func rects_to_avoid(inside: bool) -> Array[Rect2]:
	var out: Array[Rect2] = []
	if pit != null and depth > 0.05 and fill < 1.0 and not inside:
		out.append(BurialSpots.yard_rect(site_now(), _pit_rect()))
	if common != null and _common_depth > 0.05 and not inside:
		out.append(BurialSpots.yard_rect(BurialRules.common_site(), _common_rect()))
	if _bier != null and _bier.visible:
		out.append(_node_rect(_bier, Vector2(BurialSpots.BIER_HALF.y, BurialSpots.BIER_HALF.x)))
	return out


## The yaw with which somebody at `from` faces `to` (churchyard points).
func facing(from: Vector2, to: Vector2) -> float:
	var d: Vector2 = to - from
	return atan2(-d.x, -d.y) + global_rotation.y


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


## One cross on each filled grave, where it was first set; it never moves. Today's gets its mound once its pit model has gone.
func _show_crosses(n: int) -> void:
	crosses_shown = n
	_clear(_cross_root)
	for i: int in range(n):
		var letter: String = CROSS_LETTERS[i % CROSS_LETTERS.length()]
		var site: BurialRules.Site = BurialRules.site(i)
		_place(_cross_root, _model(CROSS % letter, STAND_IN_CROSS), BurialRules.head_of(site), rad_to_deg(site.yaw))
		if (pit != null and i == plot and pit.visible) or (_left_pit != null and i == n - 1):
			continue
		if BARE_CROSSES.contains(letter) or not ResourceLoader.exists(CROSS % letter):
			var mound: String = BARE_MOUNDS[i % BARE_MOUNDS.size()]
			var there: bool = ResourceLoader.exists(mound)
			_place(_cross_root, load(mound if there else MOUND) as PackedScene, site.at, rad_to_deg(site.yaw) + (0.0 if there else 180.0))


func _model(path: String, stand_in: String) -> PackedScene:
	return load(path if ResourceLoader.exists(path) else KIT % stand_in) as PackedScene


func _place(root: Node3D, packed: PackedScene, spot: Vector2, yaw_deg: float) -> void:
	if packed == null:
		return
	var n: Node3D = packed.instantiate() as Node3D
	root.add_child(n)
	n.global_position = world(spot)
	n.rotation.y = deg_to_rad(yaw_deg)


func _clear(root: Node3D) -> void:
	for c: Node in root.get_children():
		root.remove_child(c)
		c.queue_free()


## A churchyard point on the ground, in the world.
func world(p: Vector2) -> Vector3:
	var at: Vector3 = global_transform * Vector3(p.x, 0.0, p.y)
	var field: HeightField = HeightField.shared()
	if field != null and ground_from_field:
		at.y = field.height_at(at.x, at.z)
	return at
