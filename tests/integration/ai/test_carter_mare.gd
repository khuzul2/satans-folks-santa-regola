class_name TestCarterMare
extends TestCase
## The carter's mare in the real village: on her spot in his yard hours, led out at Sext and home at dawn, gone when he is, staying
## when he is dead, flinching at a blow and at blood.

const SPOT: Vector2 = Vector2(32.0, 84.0)               # the player: near the inn, out of her way
const AWAY: Vector3 = Vector3(600.0, 0.0, 9.0)          # the camera: everything is unseen from here
const BUILD_TICKS: int = 240
const FAST: float = 3.0
const OWNER: StringName = &"npc_carter"


## What was seen of her going.
class Seen:
	var walked: float = 0.0
	var sideways: float = 0.0                        # m a tick across her heading
	var turn: float = 0.0                            # deg/s
	var fast: float = 0.0                            # m/s
	var slide: float = 0.0                           # m/s the hooves are off
	var far: float = 0.0                             # from him while led
	var near: float = INF
	var done: bool = false

	func _to_string() -> String:
		return "walked=%.1f sideways=%.4f turn=%.0f fast=%.2f slide=%.3f near=%.2f far=%.2f done=%s" % [walked, sideways,
				turn, fast, slide, near, far, done]

var _tree: SceneTree
var _slice: VillageSlice
var _cam: Camera3D


func before_each() -> void:
	_tree = Engine.get_main_loop() as SceneTree
	Game.new_game(1)


func after_each() -> void:
	Engine.time_scale = 1.0
	if _slice != null:
		_slice.queue_free()
		_slice = null
	await _ticks(5)
	Game.new_game(1)


func _ticks(n: int) -> void:
	for i: int in range(n):
		await _tree.physics_frame


func _village_at(hour: float) -> VillageDirector:
	_slice = VillageSlice.build(_tree.root, hour, SPOT)
	Clock.hold(&"loading", true)
	_slice.director.process_mode = Node.PROCESS_MODE_DISABLED
	await _slice.settle()
	_slice.director.process_mode = Node.PROCESS_MODE_INHERIT
	Clock.hold(&"loading", false)
	_cam = Camera3D.new()
	_slice.add_child(_cam)
	_cam.global_position = AWAY
	_cam.make_current()
	_slice.player.process_mode = Node.PROCESS_MODE_DISABLED
	await _ticks(BUILD_TICKS)
	return _slice.director


func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


## What stands in the world where her barrel is ("" = nothing).
func _solid_at(mare: CarterMare) -> String:
	var shape: BoxShape3D = BoxShape3D.new()
	shape.size = mare.tuning.chest_size - Vector3(0.0, 0.7, 0.0)
	var q: PhysicsShapeQueryParameters3D = PhysicsShapeQueryParameters3D.new()
	q.shape = shape
	q.collision_mask = Layers.WORLD | Layers.DOOR
	q.transform = Transform3D(Basis(Vector3.UP, mare.yaw), mare.at + Vector3.UP * 1.0)
	var out: String = ""
	for hit: Dictionary in _slice.world.get_world_3d().direct_space_state.intersect_shape(q, 4):
		out += str(hit["collider"]) + " "
	return out


func _on_spot(mare: CarterMare, what: String) -> void:
	assert_true(mare.shown, what + ": shown")
	assert_true(_flat(mare.at, mare.spot) < 0.4, "%s: %.2f m off her spot" % [what, _flat(mare.at, mare.spot)])
	assert_true(absf(angle_difference(mare.yaw, mare.spot_yaw)) < 0.1, "%s: heading %.2f for %.2f" % [what, mare.yaw, mare.spot_yaw])
	assert_true((mare.get_node(^"Hay") as Node3D).visible, what + ": hay")


func test_stands_in_the_yard_and_is_in_the_way() -> void:
	var d: VillageDirector = await _village_at(9.0)
	var mare: CarterMare = d.mare
	assert_not_null(mare)
	_on_spot(mare, "morning")
	assert_eq(_solid_at(mare), "")
	assert_almost(mare.at.y, HeightField.shared().height_at(mare.at.x, mare.at.z), 0.25)
	# the player walks into her
	var ray: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(mare.at + Vector3(3.0, 1.0, 0.0),
			mare.at + Vector3(-3.0, 1.0, 0.0), Layers.BODY)
	assert_false(_slice.world.get_world_3d().direct_space_state.intersect_ray(ray).is_empty(), "solid")
	# villagers are turned aside, the carter at his place is left alone
	var beside: Vector3 = mare.at + Vector3(cos(mare.yaw), 0.0, -sin(mare.yaw)) * 0.5
	assert_true(CarterMare.push_on(beside).length() > 0.5, "push")
	assert_eq(CarterMare.push_on(d.position_of(OWNER)), Vector3.ZERO, "the carter at %s" % d.position_of(OWNER))
	var seen: Dictionary[int, bool] = {}
	Engine.time_scale = FAST
	for i: int in range(240):
		await _ticks(10)
		seen[mare.clip] = true
	Engine.time_scale = 1.0
	assert_true(seen.has(CarterMare.Clip.IDLE) and seen.has(CarterMare.Clip.EAT) and seen.has(CarterMare.Clip.LOOK), str(seen.keys()))
	assert_false(seen.has(CarterMare.Clip.WALK) or seen.has(CarterMare.Clip.HIT), str(seen.keys()))
	_on_spot(mare, "later")


## Watches her for `ticks`: she only goes the way she faces, turns no faster than tuned, walks no faster than tuned.
func _watch(d: VillageDirector, ticks: int, until: Callable) -> Seen:
	var mare: CarterMare = d.mare
	var out: Seen = Seen.new()
	var was: Vector3 = mare.at
	var was_yaw: float = mare.yaw
	var anim: AnimationPlayer = mare.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer
	var dt: float = Engine.time_scale / 60.0
	for i: int in range(ticks):
		await _tree.physics_frame
		var moved: Vector3 = mare.at - was
		moved.y = 0.0
		if moved.length() > 0.5:                      # set down
			was = mare.at
			was_yaw = mare.yaw
			continue
		var forward: Vector3 = Vector3(-sin(mare.yaw), 0.0, -cos(mare.yaw))
		out.sideways = maxf(out.sideways, (moved - forward * moved.dot(forward)).length())
		out.walked += moved.length()
		out.turn = maxf(out.turn, rad_to_deg(absf(angle_difference(was_yaw, mare.yaw))) / dt)
		out.fast = maxf(out.fast, moved.length() / dt)
		if mare.clip == CarterMare.Clip.WALK and mare.speed > 0.4:
			out.slide = maxf(out.slide, absf(anim.speed_scale * mare.tuning.walk_clip_mps - mare.speed))
		var body: CombatActor = d.body_of(OWNER)
		if body != null and d.slot_of(OWNER).from_place != d.slot_of(OWNER).to_place and mare.speed > 0.5:
			out.far = maxf(out.far, _flat(mare.at, body.global_position))
			out.near = minf(out.near, _flat(mare.at, body.global_position))
		was = mare.at
		was_yaw = mare.yaw
		if until.call():
			out.done = true
			break
	print("[MARE] ", out, " at=", mare.at, " owner=", d.position_of(OWNER))
	return out


func _check_going(d: VillageDirector, r: Seen) -> void:
	var t: CarterMareTuning = d.mare.tuning
	assert_true(r.sideways < 0.002, "slid sideways %.4f m" % r.sideways)
	assert_true(r.turn <= t.turn_rate_deg * 1.05, "turned at %.0f deg/s" % r.turn)
	assert_true(r.fast <= t.max_mps * 1.05, "%.2f m/s" % r.fast)
	assert_true(r.slide < 0.05, "Walk off her speed by %.2f m/s" % r.slide)


func test_led_out_at_sext() -> void:
	var d: VillageDirector = await _village_at(11.9)
	var mare: CarterMare = d.mare
	_on_spot(mare, "before Sext")
	var home: Vector3 = mare.spot
	var r: Seen = await _watch(d, 1500, func() -> bool: return false)
	_check_going(d, r)
	assert_true(r.walked > 15.0, "walked %.1f m" % r.walked)
	assert_true(r.far < 6.0 and r.near > 1.4, "behind him by %.1f to %.1f m" % [r.near, r.far])
	var body: CombatActor = d.body_of(OWNER)
	if body != null:
		assert_true(_flat(mare.at, body.global_position) < mare.tuning.gap_m + 1.5, "%.1f m" % _flat(mare.at, body.global_position))
	assert_true(_flat(mare.at, home) > 12.0, "left the yard")
	assert_false((mare.get_node(^"Hay") as Node3D).visible, "the hay stays behind")
	Engine.time_scale = FAST
	r = await _watch(d, 3000, func() -> bool: return d.body_of(OWNER) == null and not mare.shown)
	Engine.time_scale = 1.0
	assert_true(r.done, "gone with him: shown %s, his body %s" % [mare.shown, d.body_of(OWNER)])


func test_comes_home_at_dawn() -> void:
	var d: VillageDirector = await _village_at(3.0)
	var mare: CarterMare = d.mare
	Engine.time_scale = FAST
	var r: Seen = await _watch(d, 3600, func() -> bool:
		var slot: PlaceSlot = d.slot_of(OWNER)
		return mare.shown and slot.to_place == slot.from_place and slot.to_place == mare.tuning.yard_place \
				and _flat(mare.at, mare.spot) < 0.4 and absf(angle_difference(mare.yaw, mare.spot_yaw)) < 0.05)
	Engine.time_scale = 1.0
	assert_true(r.done, "on her spot: %.1f m off, shown %s" % [_flat(mare.at, mare.spot), mare.shown])
	assert_true(r.walked > 10.0, "walked %.1f m" % r.walked)
	assert_true(r.sideways < 0.002, "slid sideways %.4f m" % r.sideways)


func test_only_there_when_he_is() -> void:
	var d: VillageDirector = await _village_at(9.0)
	var mare: CarterMare = d.mare
	# in view she stays though his body is gone; out of view she goes
	_cam.global_position = mare.at + Vector3(0.0, 1.7, 8.0)
	_cam.look_at(mare.at + Vector3.UP)
	d.body_limit = 0                               # none is made anew
	d._drop(d._person(OWNER))
	await _ticks(120)
	assert_null(d.body_of(OWNER))
	assert_true(mare.shown, "watched")
	_cam.global_position = AWAY
	await _ticks(30)
	assert_false(mare.shown, "no body of his")
	assert_eq((mare.get_node(^"Mare") as Node3D).process_mode, Node.PROCESS_MODE_DISABLED)
	assert_eq(CarterMare.push_on(mare.at), Vector3.ZERO)
	d.body_limit = VillageDirector.ALL_BODIES
	await _ticks(400)
	assert_not_null(d.body_of(OWNER))
	_on_spot(mare, "back again")


func test_dead_before_the_load() -> void:
	Game.state.valley.dead_npcs[OWNER] = 1
	var d: VillageDirector = await _village_at(9.0)
	_on_spot(d.mare, "alone by day")
	Clock.set_hour(23.0)
	await _ticks(240)
	assert_null(d.body_of(OWNER))
	_on_spot(d.mare, "alone by night")


func test_stays_where_he_dies() -> void:
	var d: VillageDirector = await _village_at(11.9)
	var mare: CarterMare = d.mare
	await _watch(d, 900, func() -> bool: return false)
	assert_true(_flat(mare.at, mare.spot) > 4.0, "under way: %.1f m" % _flat(mare.at, mare.spot))
	Game.state.valley.dead_npcs[OWNER] = 1
	await _ticks(120)
	var stays: Vector3 = mare.at
	await _ticks(600)
	assert_true(mare.shown)
	assert_true(_flat(mare.at, stays) < 0.01, "moved %.2f m" % _flat(mare.at, stays))


func test_flinches_at_a_blow_and_at_blood() -> void:
	var d: VillageDirector = await _village_at(9.0)
	var mare: CarterMare = d.mare
	var at: Vector3 = mare.at
	var info: HitInfo = Projectile.default_hit(&"proj_bolt", &"player", Enums.Faction.VILLAGE)
	Projectile.fire(_slice.world, &"proj_bolt", at + Vector3(0.0, 3.5, 0.0), Vector3.DOWN * 40.0, info, _slice.player)
	await _ticks(10)
	assert_eq(mare.hits, 1, "the bolt met her")
	assert_eq(mare.clip, CarterMare.Clip.HIT)
	await _ticks(120)
	assert_eq(mare.clip, CarterMare.Clip.LOOK, "wary")
	assert_true(_flat(mare.at, at) < 0.01)
	# bloody hands near her: once, then not again for a while
	await _ticks(1800)
	var alarms: int = mare.alarms
	Audio.last_cue = &""
	Game.set_blood(0.8)
	_slice.player.global_position = at + Vector3(3.0, 0.0, 0.0)
	await _ticks(20)
	assert_eq(mare.alarms, alarms + 1, "blood")
	assert_eq(Audio.last_cue, mare.tuning.snort_cue)
	await _ticks(300)
	assert_eq(mare.alarms, alarms + 1, "cooldown")
