class_name WolfPacks
extends Node
## The two wolf packs of the valley's nights (game-design.md 3, 8.6; NIGHT-W). Far from the player a pack is only a point
## that wanders between the way points of its territory. Near him it howls, then gets bodies, one step of work a tick and
## only out of his view; calm they trot from way point to way point, and they notice by their own senses. A chase ends at
## the village, under a roof, with his death or at dawn: the pack trots off and is freed out of sight. What is saved of a
## pack is in `state` (WolfPackRules), which the night director binds to NightState.packs.

signal howled(pack: int, at: Vector3)
signal body_placed(wolf: CombatActor)
signal sent_away(pack: int, reason: StringName)

const GROUP: StringName = &"wolf_packs"
const WOLF: StringName = &"en_wolf"
const EYE_R_M: float = 1.2                    # a wolf is this far round its middle, for "is it in view"
const APART_M: float = 2.0                    # bodies do not appear nearer each other than this

## One pack as it is now; nothing of it is saved.
class Pack:
	var bodies: Array[CombatActor] = []       # alive and in the world
	var making: CombatActor                   # built ahead, not yet placed
	var hunting: bool = false
	var leaving: bool = false
	var howled: bool = false
	var howl_age_s: float = 0.0
	var rest_s: float = 0.0
	var stand_s: float = 0.0                  # the point stands at a way point
	var calm_s: float = 0.0
	var provoked_s: float = 0.0
	var offsets: Dictionary[CombatActor, Vector2] = {}
	var pace: Dictionary[CombatActor, float] = {}
	var sniff_in: Dictionary[CombatActor, float] = {}
	var sniff_s: Dictionary[CombatActor, float] = {}
	var reason: StringName = &""
	var hushed: bool = false                  # held off by a rite: its wolves circle at the edge of sight
	var ring_howl_s: float = 0.0

var tuning: WolfPackTuning = load(WolfPackTuning.PATH) as WolfPackTuning
var player: Player
var opening: OpeningDirector                  # null in tests and captures: the saved flag alone decides
var stage: Node3D                             # where the bodies are put
var state: Array[Dictionary] = []
var packs: Array[Pack] = []
var subtitle_log: Array[StringName] = []
var active_usec: int = 0                      # measured time in step(), and how often: the cost
var steps: int = 0

var _timer: Timer
var _rng: RandomNumberGenerator
var _key: int = 0
var _since_s: float = 0.0
var _talking: bool = false
var _label: Label
var _label_left: float = 0.0


static func current(tree: SceneTree) -> WolfPacks:
	return tree.get_first_node_in_group(GROUP) as WolfPacks


static func make(world: Node3D, p_player: Player, p_opening: OpeningDirector = null) -> WolfPacks:
	var d: WolfPacks = WolfPacks.new()
	d.name = "WolfPacks"
	d.stage = world
	d.player = p_player
	d.opening = p_opening
	world.add_child(d)
	return d


func _ready() -> void:
	add_to_group(GROUP)
	process_mode = Node.PROCESS_MODE_PAUSABLE
	for i: int in range(tuning.territories.size()):
		packs.append(Pack.new())
	_timer = Timer.new()
	_timer.wait_time = tuning.idle_s
	_timer.process_callback = Timer.TIMER_PROCESS_PHYSICS
	_timer.timeout.connect(_look)
	add_child(_timer)
	_timer.start()
	set_physics_process(false)
	Bus.dialogue_started.connect(_on_talk.bind(true))
	Bus.dialogue_ended.connect(_on_talk.bind(false))


func _on_talk(_npc_id: StringName, talking: bool) -> void:
	_talking = talking


func _look() -> void:
	step(tuning.idle_s)


func _physics_process(delta: float) -> void:
	step(delta)


## True while some pack is after the player.
func is_hunting() -> bool:
	for p: Pack in packs:
		if p.hunting and not p.bodies.is_empty():
			return true
	return false


## True while any wolf of a pack stands in the world.
func has_bodies() -> bool:
	for p: Pack in packs:
		if not p.bodies.is_empty():
			return true
	return false


## Whether a wolf of a pack stands within `metres` of the player.
func has_body_within(metres: float) -> bool:
	if player == null or not player.is_inside_tree():
		return false
	for p: Pack in packs:
		for w: CombatActor in p.bodies:
			if is_instance_valid(w) and w.is_inside_tree() and w.global_position.distance_to(player.global_position) <= metres:
				return true
	return false


## Why no pack may be given bodies now, or &"".
func blocker() -> StringName:
	if player == null or not player.is_inside_tree() or _player_dead():
		return &"player_dead"
	if not _out_now():
		return &"not_out"
	if Clock.is_held():
		return &"clock_held"
	if _talking:
		return &"talk"
	if _indoors():
		return &"indoors"
	if _ambush():
		return &"ambush"
	var miclet: MicletDirector = MicletDirector.current(get_tree())
	if miclet != null and miclet.wolf != null:
		return &"miclet"
	if SkyHunt.is_passing_in(get_tree()):
		return &"sky_hunt"
	return &""


## Every pack with bodies breaks off, trots away from the player and is freed out of sight.
func send_away(reason: StringName) -> void:
	for i: int in range(packs.size()):
		_send(i, reason)


## The console: the pack nearest the player stands `metres` behind them, whole, unheard and rested; false when the player is not there.
func bring_near(metres: float = 60.0) -> bool:
	if player == null or not player.is_inside_tree() or state.is_empty() and Game.state.night.packs.is_empty():
		return false
	_bind()
	var best: int = 0
	for i: int in range(packs.size()):
		if where(i).distance_to(_player_xz()) < where(best).distance_to(_player_xz()):
			best = i
	var back: Vector3 = player.global_basis.z
	var at: Vector2 = _player_xz() + Vector2(back.x, back.z).normalized() * metres
	WolfPackRules.set_place(state[best], WolfPackRules.keep_out(at, tuning))
	if WolfPackRules.wolves(state[best]) == 0:
		state[best]["wolves"] = tuning.size_min
	packs[best].howled = false
	packs[best].rest_s = 0.0
	return true


## One moment. The game calls it from the timer, and from the physics tick while a pack has bodies.
func step(delta: float) -> void:
	if player == null or not player.is_inside_tree():
		return
	var began: int = Time.get_ticks_usec()
	_tick_label(delta)
	_bind()
	_since_s += delta
	var control: bool = _since_s >= tuning.control_s - 0.0001
	var passed: float = _since_s
	if control:
		_since_s = 0.0
	var why: StringName = blocker() if control else &"wait"
	var busy: bool = false
	for i: int in range(packs.size()):
		var p: Pack = packs[i]
		_prune(p)
		if control:
			_tick_pack(i, passed, why)
		busy = busy or not p.bodies.is_empty() or p.making != null or _wants_bodies(i)
	if is_physics_processing():
		_build(delta)
	_set_active(busy or _label_on())
	steps += 1
	active_usec += Time.get_ticks_usec() - began


func _set_active(active: bool) -> void:
	if active == is_physics_processing():
		return
	set_physics_process(active)
	if active:
		_timer.stop()
	elif _timer.is_inside_tree():
		_timer.start()


func _bind() -> void:
	if opening != null and opening.stage == OpeningDirector.Stage.DONE:
		Game.state.miclet.opening_over = true
	var seed_value: int = Game.state.valley.world_seed
	var run: int = Game.state.valley.run_number
	WolfPackRules.ensure(state, seed_value, run, tuning)
	var key: int = WolfPackRules.key_of(seed_value, run)
	if key != _key:
		_key = key
		_rng = WolfPackRules.seeded([seed_value, run, "manner"])
	var day: int = Game.state.time.day
	for i: int in range(packs.size()):
		if WolfPackRules.refill_due(state[i], day):
			WolfPackRules.refill(state[i], day, WolfPackRules.pack_size(seed_value, run, i, tuning))


func _out_now() -> bool:
	return WolfPackRules.may_be_out(Game.state.time.hour, Soul.shadow(), Game.state.miclet.opening_over, tuning)


func _player_dead() -> bool:
	return Game.state.run.flags.has(NextRun.RUN_OVER) or (player.wounds != null and player.wounds.dead)


func _indoors() -> bool:
	if IndoorZone.player_is_indoors():
		return true
	var weather: WeatherSystem = get_tree().get_first_node_in_group(WeatherSystem.GROUP) as WeatherSystem
	return weather != null and weather.is_indoors()


func _ambush() -> bool:
	for n: Node in get_tree().get_nodes_in_group(WaveDirector.GROUP):
		var wave: WaveDirector = n as WaveDirector
		if wave != null and not wave.is_queued_for_deletion() and not wave.is_done():
			return true
	return false


func _player_xz() -> Vector2:
	return Vector2(player.global_position.x, player.global_position.z)


## Where the pack is: the middle of its bodies, or its point.
func where(i: int) -> Vector2:
	var p: Pack = packs[i]
	if p.bodies.is_empty():
		return WolfPackRules.place_of(state[i])
	var sum: Vector2 = Vector2.ZERO
	for w: CombatActor in p.bodies:
		sum += Vector2(w.global_position.x, w.global_position.z)
	return sum / float(p.bodies.size())


func _tick_pack(i: int, passed: float, why: StringName) -> void:
	var p: Pack = packs[i]
	var e: Dictionary = state[i]
	p.rest_s = maxf(p.rest_s - passed, 0.0)
	p.howl_age_s += passed
	var distance: float = where(i).distance_to(_player_xz())
	if distance > tuning.howl_again_m or not _out_now():
		p.howled = false
	if why == &"" and not p.howled and p.rest_s <= 0.0 and distance < tuning.howl_m and WolfPackRules.wolves(e) > 0:
		_howl(i)
	if p.bodies.is_empty():
		p.hunting = false
		p.leaving = false
		if p.making != null and why != &"":
			_drop_making(p)
		_wander(i, passed)
		return
	WolfPackRules.set_place(e, where(i) if p.leaving or p.hunting else WolfPackRules.place_of(e))
	var over: StringName = _over(p)
	if over != &"" and not p.leaving:
		_send(i, over)
	if p.leaving:
		_move_off(i)
		return
	p.provoked_s = maxf(p.provoked_s - passed, 0.0)
	var hushed: bool = Rites.is_hushed() and not _biting(p)
	if p.hushed and not hushed:
		_release(p)
	if hushed:
		_stand_off(i, passed)
		return
	var noticed: bool = false
	for w: CombatActor in p.bodies:
		noticed = noticed or w.brain.state != Brain.S.IDLE or w.perception.is_alerted()
	if noticed or p.provoked_s > 0.0:
		if not p.hunting:
			p.hunting = true
			for w: CombatActor in p.bodies:
				w.aggro()                     # one has noticed: the pack has
		p.calm_s = 0.0
		var lead: Vector3 = Vector3.ZERO
		var n: int = 0
		for w: CombatActor in p.bodies:
			if w.brain.state != Brain.S.IDLE:
				lead += w.global_position
				n += 1
		for w: CombatActor in p.bodies:
			var b: PackWolfBrain = w.brain as PackWolfBrain
			b.goal = lead / float(n) if n > 0 else Vector3.INF        # one that lost him keeps with the rest
			b.goal_speed = w.archetype.run_speed
		var over_now: StringName = _over(p)      # (noticed this very moment: at the village's edge it ends at once)
		if over_now != &"":
			_send(i, over_now)
		return
	if p.hunting:
		p.calm_s += passed
		if p.calm_s >= tuning.lost_s:
			p.hunting = false
			WolfPackRules.set_place(e, WolfPackRules.keep_out(where(i), tuning))
			WolfPackRules.rejoin(e, tuning.territories[i], where(i))
		return
	_roam(i, passed)
	if distance > tuning.free_m:
		for w: CombatActor in p.bodies:
			if hidden(w.global_position):
				_free_wolf(p, w)
				p.howled = not p.bodies.is_empty()        # come near again, it is heard again first
				break


# --- held off by a rite (game-design.md 9.3) ---------------------------------------------------------------------

## Already at him: struck, or one of a hunting pack within reach or in a blow.
func _biting(p: Pack) -> bool:
	if p.provoked_s > 0.0:
		return true
	if not p.hunting:
		return false
	for w: CombatActor in p.bodies:
		if w.brain.state == Brain.S.WINDUP or w.brain.state == Brain.S.ACTIVE \
				or w.global_position.distance_to(player.global_position) <= tuning.hush_bite_m:
			return true
	return false


## Every wolf goes to the edge of sight, round him and on round, and now and then the pack howls.
func _stand_off(i: int, passed: float) -> void:
	var p: Pack = packs[i]
	if not p.hushed:
		p.hushed = true
		p.hunting = false
		p.calm_s = 0.0
		p.ring_howl_s = _rng.randf_range(tuning.hush_howl_first_min_s, tuning.hush_howl_first_max_s)
	p.ring_howl_s -= passed
	if p.ring_howl_s <= 0.0:
		p.ring_howl_s = tuning.hush_howl_every_s
		_howl_from(i, where(i))
	var map: RID = stage.get_world_3d().navigation_map
	var me: Vector2 = _player_xz()
	for w: CombatActor in p.bodies:
		var b: PackWolfBrain = w.brain as PackWolfBrain
		b.hold()
		var out: Vector2 = Vector2(w.global_position.x, w.global_position.z) - me
		var turn: float = deg_to_rad(tuning.hush_turn_deg) if out.length() < tuning.hush_ring_max_m else 0.0
		var spot: Vector2 = WolfPackRules.keep_out(me + out.normalized().rotated(turn) * tuning.hush_ring_m, tuning)
		b.goal = NavigationServer3D.map_get_closest_point(map, Vector3(spot.x, _ground_y(spot, w.global_position.y), spot.y))
		b.goal_speed = tuning.catch_up_mps if out.length() < tuning.hush_ring_min_m or out.length() > tuning.hush_ring_max_m \
				else w.archetype.walk_speed * p.pace[w]


func _release(p: Pack) -> void:
	p.hushed = false
	for w: CombatActor in p.bodies:
		(w.brain as PackWolfBrain).holding = false


## Why the pack's time with the player is over now, or &"".
func _over(p: Pack) -> StringName:
	if not _out_now():
		return &"dawn"
	if not p.hunting:
		return &"ambush" if _ambush() else &""
	if _player_dead():
		return &"player_dead"
	if _indoors():
		return &"indoors"
	if _player_xz().length() < tuning.chase_player_m:
		return &"village"
	for w: CombatActor in p.bodies:
		if Vector2(w.global_position.x, w.global_position.z).length() < tuning.chase_wolf_m:
			return &"village"
	return &""


func _wander(i: int, passed: float) -> void:
	var p: Pack = packs[i]
	if p.stand_s > 0.0:
		p.stand_s -= passed
		return
	var speed: float = _walk_speed() * tuning.walk_share
	if WolfPackRules.wander(state[i], tuning.territories[i], speed * passed, _rng):
		p.stand_s = _rng.randf_range(tuning.stop_min_s, tuning.stop_max_s)


func _walk_speed() -> float:
	var arch: ArchetypeDef = Content.get_def(&"arch_wolf") as ArchetypeDef
	return arch.walk_speed


## Calm: the point goes its way and every wolf makes for its own place round it, in its own time.
func _roam(i: int, passed: float) -> void:
	var p: Pack = packs[i]
	var at: Vector2 = WolfPackRules.place_of(state[i])
	var behind: float = 0.0
	for w: CombatActor in p.bodies:
		behind += Vector2(w.global_position.x, w.global_position.z).distance_to(at + p.offsets[w])
	if behind / float(p.bodies.size()) < tuning.wait_for_pack_m:
		_wander(i, passed)
		at = WolfPackRules.place_of(state[i])
	var map: RID = stage.get_world_3d().navigation_map
	for w: CombatActor in p.bodies:
		var b: PackWolfBrain = w.brain as PackWolfBrain
		var spot: Vector2 = WolfPackRules.keep_out(at + p.offsets[w], tuning)
		var gap: float = Vector2(w.global_position.x, w.global_position.z).distance_to(spot)
		p.sniff_s[w] = p.sniff_s[w] - passed
		p.sniff_in[w] = p.sniff_in[w] - passed
		if p.sniff_in[w] <= 0.0:
			p.sniff_s[w] = _rng.randf_range(tuning.sniff_min_s, tuning.sniff_max_s)
			p.sniff_in[w] = p.sniff_s[w] + _rng.randf_range(tuning.sniff_every_min_s, tuning.sniff_every_max_s)
		if p.sniff_s[w] > 0.0 and gap < tuning.behind_m:
			b.goal = Vector3.INF
			continue
		b.goal = NavigationServer3D.map_get_closest_point(map, Vector3(spot.x, _ground_y(spot, w.global_position.y), spot.y))
		b.goal_speed = tuning.catch_up_mps if gap > tuning.behind_m else w.archetype.walk_speed * p.pace[w]


func _ground_y(at: Vector2, otherwise: float) -> float:
	var field: HeightField = HeightField.shared()
	return field.height_at(at.x, at.y) if field != null else otherwise


# --- the howl ----------------------------------------------------------------------------------------------------

func _howl(i: int) -> void:
	var p: Pack = packs[i]
	p.howled = true
	p.howl_age_s = 0.0
	_howl_from(i, where(i))


func _howl_from(i: int, at: Vector2) -> void:
	var from: Vector3 = Vector3(at.x, _ground_y(at, player.global_position.y) + 1.0, at.y)
	Audio.play_at(tuning.howl_cue, from)
	_say(tuning.howl_subtitle)
	howled.emit(i, from)


## A subtitle line, drawn as an ambush's are (WaveDirector.say).
func _say(key: StringName) -> void:
	subtitle_log.append(key)
	if not Settings.subtitles:
		return
	if _label == null:
		var layer: CanvasLayer = CanvasLayer.new()
		layer.layer = WaveDirector.SUBTITLE_LAYER
		add_child(layer)
		_label = Label.new()
		_label.add_theme_font_size_override(&"font_size", WaveDirector.SUBTITLE_SIZE)
		_label.add_theme_color_override(&"font_color", WaveDirector.SUBTITLE_COLOR)
		_label.add_theme_color_override(&"font_outline_color", Color(0.0, 0.0, 0.0, 0.9))
		_label.add_theme_constant_override(&"outline_size", 6)
		_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_label.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
		_label.grow_horizontal = Control.GROW_DIRECTION_BOTH
		_label.grow_vertical = Control.GROW_DIRECTION_BEGIN
		_label.offset_bottom = -160.0
		layer.add_child(_label)
	_label.text = tr(key)
	_label.visible = true
	_label_left = tuning.subtitle_s


func _label_on() -> bool:
	return _label_left > 0.0


func _tick_label(delta: float) -> void:
	if _label_left <= 0.0:
		return
	_label_left -= delta
	if _label_left <= 0.0 and _label != null:
		_label.visible = false


# --- bodies --------------------------------------------------------------------------------------------------------

func _wants_bodies(i: int) -> bool:
	var p: Pack = packs[i]
	return p.howled and p.howl_age_s >= tuning.howl_lead_s and p.rest_s <= 0.0 and not p.leaving \
			and p.bodies.size() < WolfPackRules.wolves(state[i]) and where(i).distance_to(_player_xz()) < tuning.body_m


## One step of work for one body: made, built part by part, then placed where nobody sees.
func _build(delta: float) -> void:
	for i: int in range(packs.size()):
		var p: Pack = packs[i]
		if not _wants_bodies(i) and not (p.making != null and p.bodies.size() < WolfPackRules.wolves(state[i]) and not p.leaving):
			continue
		if blocker() != &"":
			return
		if p.making == null:
			p.making = EnemySpawner.prepare(stage, WOLF)
			p.making.brain_maker = func() -> Brain: return PackWolfBrain.new()
		elif p.making.build_step():
			pass
		elif _wants_bodies(i):
			_try_place(i)
		return


func _try_place(i: int) -> void:
	var p: Pack = packs[i]
	var at: Vector2 = where(i)
	for n: int in range(tuning.place_tries):
		var reach: float = _rng.randf_range(tuning.spread_min_m, tuning.spread_max_m + (18.0 if n > 1 else 0.0))
		var spot: Vector2 = at + Vector2.from_angle(_rng.randf() * TAU) * reach
		var feet: Vector3 = standing_place(spot)
		if feet == Vector3.INF or not _may_appear_at(p, feet):
			continue
		var w: CombatActor = p.making
		p.making = null
		var way: Vector2 = WolfPackRules.way_of(state[i], tuning.territories[i])
		EnemySpawner.place(w, feet, false, Vector3(way.x, feet.y, way.y))
		_adopt(i, w)
		body_placed.emit(w)
		return


func _may_appear_at(p: Pack, feet: Vector3) -> bool:
	var xz: Vector2 = Vector2(feet.x, feet.z)
	if xz.distance_to(_player_xz()) < tuning.body_min_m or xz.length() < tuning.roam_keepout_m or not hidden(feet):
		return false
	for o: CombatActor in p.bodies:
		if o.global_position.distance_to(feet) < APART_M:
			return false
	return true


## The ground at `at` a wolf can be put on: loaded, on the navigation mesh and clear; INF when there is none.
func standing_place(at: Vector2) -> Vector3:
	if not WolfPackRules.on_ground(at, tuning):
		return Vector3.INF
	var streamer: WorldStreamer = WorldStreamer.current()
	if streamer != null and not streamer.is_chunk_loaded(Vector2i(floori((at.x + TerrainConsts.WORLD_HALF) / TerrainConsts.CHUNK_SIZE),
			floori((at.y + TerrainConsts.WORLD_HALF) / TerrainConsts.CHUNK_SIZE))):
		return Vector3.INF
	var world: World3D = stage.get_world_3d()
	var probe: Vector3 = Vector3(at.x, _ground_y(at, 0.0), at.y)
	var nav: Vector3 = NavigationServer3D.map_get_closest_point(world.navigation_map, probe)
	if Vector2(nav.x - at.x, nav.z - at.y).length() > 1.0 or absf(nav.y - probe.y) > 2.5:
		return Vector3.INF
	var space: PhysicsDirectSpaceState3D = world.direct_space_state
	var ray: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(Vector3(nav.x, probe.y + 1.5, nav.z),
			Vector3(nav.x, probe.y - 2.5, nav.z), Layers.WORLD)
	var hit: Dictionary = space.intersect_ray(ray)
	if hit.is_empty():
		return Vector3.INF                              # no collision here (not loaded)
	var feet: Vector3 = hit["position"]
	var ball: SphereShape3D = SphereShape3D.new()
	ball.radius = 0.45
	var q: PhysicsShapeQueryParameters3D = PhysicsShapeQueryParameters3D.new()
	q.shape = ball
	q.transform = Transform3D(Basis.IDENTITY, feet + Vector3(0.0, 0.85, 0.0))
	q.collision_mask = Layers.WORLD
	return feet + Vector3(0.0, 0.05, 0.0) if space.intersect_shape(q, 1).is_empty() else Vector3.INF


## True when the player cannot see a wolf standing at `feet`: outside his view, or behind the ground, a house or a trunk.
func hidden(feet: Vector3) -> bool:
	var cam: Camera3D = player.camera
	var middle: Vector3 = feet + Vector3(0.0, 0.6, 0.0)
	for plane: Plane in cam.get_frustum():
		if plane.distance_to(middle) > EYE_R_M:
			return true
	var space: PhysicsDirectSpaceState3D = stage.get_world_3d().direct_space_state
	var side: Vector3 = cam.global_basis.x * 0.8
	for to: Vector3 in [middle + Vector3(0.0, 0.4, 0.0), middle + side, middle - side]:
		if space.intersect_ray(PhysicsRayQueryParameters3D.create(cam.global_position, to, Layers.WORLD)).is_empty():
			return false
	return true


func _adopt(i: int, w: CombatActor) -> void:
	var p: Pack = packs[i]
	p.bodies.append(w)
	p.offsets[w] = Vector2.from_angle(TAU * (float(p.bodies.size()) + _rng.randf() * 0.7) / float(tuning.size_max)) \
			* _rng.randf_range(tuning.spread_min_m, tuning.spread_max_m)
	p.pace[w] = 1.0 + _rng.randf_range(-tuning.speed_spread, tuning.speed_spread)
	p.sniff_in[w] = _rng.randf_range(tuning.sniff_every_min_s, tuning.sniff_every_max_s)
	p.sniff_s[w] = 0.0
	if w.animator != null:
		for logical: StringName in [&"idle", &"walk", &"run"]:
			var clip: StringName = w.clip_of(logical)
			w.animator.start_s[clip] = _rng.randf() * w.animator.length_of(clip)
	w.died.connect(_on_died.bind(i))
	w.damaged.connect(_on_struck.bind(i))


func _on_died(w: CombatActor, _info: HitInfo, i: int) -> void:
	if packs[i].bodies.has(w):
		packs[i].bodies.erase(w)
		WolfPackRules.set_place(state[i], Vector2(w.global_position.x, w.global_position.z))
		WolfPackRules.kill_one(state[i], Game.state.time.day, tuning)


## Struck, from sight or from out of it: the pack answers, unless its time with the player is over anyway.
func _on_struck(info: HitInfo, _result: HitResult, i: int) -> void:
	var p: Pack = packs[i]
	if info.attacker_id != &"player":
		return
	p.provoked_s = tuning.provoked_s
	p.hunting = true
	_release(p)
	if p.leaving:
		if _over(p) != &"":
			return
		p.leaving = false
		p.rest_s = 0.0
	for w: CombatActor in p.bodies:
		(w.brain as PackWolfBrain).leaving = false
		(w.brain as PackWolfBrain).answer_s = tuning.provoked_s
		w.aggro()


func _prune(p: Pack) -> void:
	for i: int in range(p.bodies.size() - 1, -1, -1):
		if not is_instance_valid(p.bodies[i]) or not p.bodies[i].is_inside_tree() or p.bodies[i].is_dead():
			p.bodies.remove_at(i)


func _drop_making(p: Pack) -> void:
	if p.making != null and is_instance_valid(p.making):
		p.making.queue_free()
	p.making = null


func _free_wolf(p: Pack, w: CombatActor) -> void:
	p.bodies.erase(w)
	p.offsets.erase(w)
	p.pace.erase(w)
	p.sniff_in.erase(w)
	p.sniff_s.erase(w)
	w.queue_free()


# --- leaving -------------------------------------------------------------------------------------------------------

func _send(i: int, reason: StringName) -> void:
	var p: Pack = packs[i]
	_drop_making(p)
	if p.bodies.is_empty() or p.leaving:
		return
	_release(p)
	p.leaving = true
	p.hunting = false
	p.howled = false
	p.provoked_s = 0.0
	p.rest_s = tuning.rest_s
	p.reason = reason
	var to: Vector3 = _way_off(where(i))
	for w: CombatActor in p.bodies:
		var b: PackWolfBrain = w.brain as PackWolfBrain
		b.goal_speed = tuning.leave_mps
		b.leave(to)
	sent_away.emit(i, reason)


## A place to trot off to whose way on the navigation mesh stays clear of the village.
func _way_off(from: Vector2) -> Vector3:
	var map: RID = stage.get_world_3d().navigation_map
	var start: Vector3 = NavigationServer3D.map_get_closest_point(map, Vector3(from.x, _ground_y(from, 0.0), from.y))
	var floor_m: float = minf(from.length(), tuning.roam_keepout_m) - 2.0
	for spot: Vector2 in WolfPackRules.ways_off(from, _player_xz(), tuning):
		var goal: Vector3 = standing_place(spot)
		if goal == Vector3.INF:
			continue
		var path: PackedVector3Array = NavigationServer3D.map_get_path(map, start, goal, true)
		var clear: bool = not path.is_empty() and Vector2(path[path.size() - 1].x - goal.x, path[path.size() - 1].z - goal.z).length() < 2.0
		for point: Vector3 in path:
			clear = clear and Vector2(point.x, point.z).length() >= floor_m
		if clear:
			return goal
	var out: Vector2 = WolfPackRules.keep_out(from + from.normalized() * 25.0, tuning)
	return Vector3(out.x, _ground_y(out, start.y), out.y)


func _move_off(i: int) -> void:
	var p: Pack = packs[i]
	for w: CombatActor in p.bodies:
		var feet: Vector3 = w.global_position
		if Vector2(feet.x, feet.z).distance_to(_player_xz()) >= tuning.leave_free_m and hidden(feet):
			_free_wolf(p, w)
			break
		var b: PackWolfBrain = w.brain as PackWolfBrain
		if Vector2(feet.x - b.off_to.x, feet.z - b.off_to.z).length() < 4.0:
			b.off_to = _way_off(Vector2(feet.x, feet.z))      # still seen: on it goes
	if p.bodies.is_empty():
		p.leaving = false
		WolfPackRules.set_place(state[i], WolfPackRules.keep_out(WolfPackRules.place_of(state[i]), tuning))
		WolfPackRules.rejoin(state[i], tuning.territories[i], WolfPackRules.place_of(state[i]))
