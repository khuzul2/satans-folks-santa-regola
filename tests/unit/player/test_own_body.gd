extends TestCase
## The player's own body (OwnBody): footfalls at whole phases, what is seen and what only shades, turning on the spot, hiding, cost.

const DT: float = 1.0 / 60.0
const PLAYER: String = "res://scenes/player/player.tscn"

var _root: Node3D
var _p: Player
var _b: OwnBody
var _tree: SceneTree


## A player standing on a flat floor.
func _setup() -> void:
	_tree = Engine.get_main_loop() as SceneTree
	Game.new_game(1)
	_root = Node3D.new()
	_tree.root.add_child(_root)
	var floor_body: StaticBody3D = StaticBody3D.new()
	floor_body.collision_layer = Layers.WORLD
	var shape: CollisionShape3D = CollisionShape3D.new()
	var box: BoxShape3D = BoxShape3D.new()
	box.size = Vector3(60.0, 1.0, 60.0)
	shape.shape = box
	floor_body.add_child(shape)
	floor_body.position = Vector3(0.0, -0.5, 0.0)
	_root.add_child(floor_body)
	_p = (load(PLAYER) as PackedScene).instantiate() as Player
	_root.add_child(_p)
	_p.global_position = Vector3(0.0, 0.02, 0.0)
	_p.feed(PlayerCommand.new())
	await _frames(40)
	_b = _p.own_body


func after_each() -> void:
	if _root != null:
		_root.queue_free()
		_root = null


func _frames(n: int) -> void:
	for i: int in range(n):
		await _tree.physics_frame


## The player and the body stop ticking by themselves; the body is posed at `phase` with the player going at `velocity` (world).
func _pose(phase: float, velocity: Vector3, times: int = 1) -> void:
	_p.velocity = velocity
	_p.head_motion.phase = phase
	_p.head_motion.phase_prev = phase
	for i: int in range(times):
		_b.tick(DT)


func _hold_still() -> void:
	_p.set_physics_process(false)
	_b.set_process(false)


## Where the ankle is from the body's root along `travel` (world).
func _along(side: int, travel: Vector3) -> float:
	return (_b.foot_world(side) - _b.global_position).dot(travel)


func _angle_of(travel: Vector3) -> String:
	return "(%.0f, %.0f)" % [travel.x, travel.z]


func test_footfalls_at_whole_phases_alternate() -> void:
	await _setup()
	_hold_still()
	var t: PlayerTuning = _p.tuning
	var ways: Array[Vector3] = [Vector3.FORWARD, Vector3.BACK, Vector3.LEFT, Vector3.RIGHT]
	for speed: float in [t.crouch_speed, t.walk_speed, t.sprint_speed]:
		for travel: Vector3 in ways:
			_pose(0.0, travel * speed, 60)
			for n: int in range(4):
				var side: int = n % 2
				_pose(float(n), travel * speed)
				var height: float = _b.sole_world_y(side) - _p.global_position.y
				var before: float = _along(side, travel)
				_pose(float(n) + 0.1, travel * speed)
				var after: float = _along(side, travel)
				var say: String = "%.1f m/s %s phase %d: sole %.1f cm, then %.1f cm on" % [speed, _angle_of(travel), n, height * 100.0, (after - before) * 100.0]
				# a long stride lifts the toe of a foot that is set down, backwards the heel
				assert_true(absf(height) <= (0.05 if travel == Vector3.FORWARD else 0.12), "foot down, " + say)
				assert_true(after < before, "planted foot goes back, " + say)


func test_stride_and_slide_are_printed() -> void:
	await _setup()
	_hold_still()
	var t: PlayerTuning = _p.tuning
	for i: int in [OwnBody.C.WALK, OwnBody.C.RUN, OwnBody.C.CROUCH_WALK]:
		var c: OwnBody.Clip = _b.clips[i]
		print("[own_body] clip %s: %.2f s, feet down at %s, backwards at %s, own step %.2f m" % [OwnBody.C.keys()[i], c.anim.length, c.downs, c.ups, c.step_m * _b.body_scale])
	for speed: float in [t.crouch_speed, t.walk_speed, t.sprint_speed]:
		for travel: Vector3 in [Vector3.FORWARD, Vector3.BACK, Vector3.LEFT, Vector3.RIGHT]:
			_pose(0.0, travel * speed, 60)
			var step: float = _p.head_motion.step_length(speed)
			# how far the planted foot goes back under the body while the body goes one step on, read in the part of the step it is down
			var went: float = 0.0
			var shares: int = 0
			for n: int in range(2):
				var last: float = NAN
				var last_down: bool = false
				for k: int in range(21):
					_pose(float(n) + float(k) / 20.0, travel * speed)
					var at: float = _along(n % 2, travel)
					var down: bool = _b.sole_world_y(n % 2) - _p.global_position.y <= 0.02
					if down and last_down:
						went += last - at
						shares += 1
					last = at
					last_down = down
			var carried: float = went / float(maxi(shares, 1)) * 20.0
			print("[own_body] %.1f m/s %s: step %.2f m, planted foot goes back %.2f m per step, slide %.0f cm per step (down in %d of 40 twentieths)"
					% [speed, _angle_of(travel), step, carried, (step - carried) * 100.0, shares])


func test_seen_and_shade() -> void:
	await _setup()
	assert_eq(_b.seen.cast_shadow, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "seen casts no shadow")
	assert_eq(_b.seen.layers, OwnBody.LAYER, "seen on its layer")
	assert_eq(_b.shade.cast_shadow, GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY, "shade only shades")
	assert_eq(_b.shade.layers, OwnBody.SHADE_LAYER, "shade on its layer")
	for bone: String in ["neck_01", "upperarm_l", "upperarm_r"]:
		var at: int = _b.skeleton.find_bone(bone)
		assert_true(_b.skeleton.get_bone_pose_scale(at).x < 0.001, "hidden in seen: " + bone)
		assert_true(_b.shade_skeleton.get_bone_pose_scale(at).x > 0.999, "whole in shade: " + bone)
	assert_true(_b.seen.is_visible_in_tree() and _b.shade.is_visible_in_tree(), "shown when standing")


func test_stands_under_the_eye() -> void:
	await _setup()
	var eye: Vector3 = _p.camera.global_position
	var neck: Vector3 = _b.bone_world("neck_01")
	var head: Vector3 = _b.bone_world("Head", true)
	print("[own_body] standing: eye %s, neck %s, shade head %s, scale %.3f" % [eye, neck, head, _b.body_scale])
	assert_true(neck.z > eye.z + 0.05 and neck.y < eye.y - 0.08, "neck behind and under the eye")
	assert_almost(_b.sole_world_y(0), _p.global_position.y, 0.02, "left foot on the floor")
	_p.feed(PlayerCommand.make(Vector2.ZERO, [InputActions.CROUCH]))
	await _frames(60)
	eye = _p.camera.global_position
	neck = _b.bone_world("neck_01")
	print("[own_body] crouched: eye %s, neck %s, feet %.3f %.3f" % [eye, neck, _b.sole_world_y(0), _b.sole_world_y(1)])
	assert_true(neck.z > eye.z + 0.02 and neck.y < eye.y - 0.06, "crouched: neck behind and under the eye")
	assert_almost(minf(_b.sole_world_y(0), _b.sole_world_y(1)), _p.global_position.y, 0.02, "crouched: on the floor")


func test_turning_on_the_spot() -> void:
	await _setup()
	_hold_still()
	_pose(0.0, Vector3.ZERO, 90)
	var left: Vector3 = _b.foot_world(0)
	var right: Vector3 = _b.foot_world(1)
	var yaw: float = _b.hips_yaw
	_p.rotation.y = yaw + deg_to_rad(30.0)
	_p.reset_physics_interpolation()
	_pose(0.0, Vector3.ZERO, 30)                      # half a second: less than settle_s
	assert_almost(angle_difference(yaw, _b.hips_yaw), 0.0, 0.001, "30 degrees: the hips stay")
	assert_true(_b.foot_world(0).distance_to(left) < 0.015 and _b.foot_world(1).distance_to(right) < 0.015,
			"30 degrees: feet stay (%.3f %.3f)" % [_b.foot_world(0).distance_to(left), _b.foot_world(1).distance_to(right)])
	_p.rotation.y = yaw + deg_to_rad(60.0)
	_p.reset_physics_interpolation()
	_b.tick(DT)
	assert_true(_b.stepping >= 0.0, "60 degrees: a step starts")
	var lifted: float = 0.0
	var right_moved: float = 0.0
	for i: int in range(8):
		_b.tick(DT)
		lifted = maxf(lifted, _b.sole_world_y(0) - _p.global_position.y)
		right_moved = maxf(right_moved, _b.foot_world(1).distance_to(right))
	assert_true(lifted > 0.02, "the left foot lifts first (%.3f)" % lifted)
	assert_true(right_moved < 0.015, "the right foot stands meanwhile (%.3f)" % right_moved)
	_pose(0.0, Vector3.ZERO, 30)
	assert_almost(angle_difference(yaw, _b.hips_yaw), deg_to_rad(60.0), 0.01, "60 degrees: stepped round")
	assert_true(_b.foot_world(0).distance_to(left) > 0.05, "60 degrees: the feet have moved")
	# a small angle left over is stepped out after settle_s
	_p.rotation.y = yaw + deg_to_rad(80.0)
	_p.reset_physics_interpolation()
	_pose(0.0, Vector3.ZERO, 100)
	assert_almost(angle_difference(yaw, _b.hips_yaw), deg_to_rad(80.0), 0.01, "20 degrees left over: steps round after a while")


func test_hidden_when_the_camera_is_not_the_eye() -> void:
	await _setup()
	assert_true(_b.visible, "shown")
	assert_true(_p.request_state(PlayerFsm.Id.DOWN), "down")
	await _frames(3)
	assert_false(_b.visible, "hidden while down")
	_p.request_state(PlayerFsm.Id.FREE)
	await _frames(3)
	assert_true(_b.visible, "back")
	var other: Camera3D = Camera3D.new()
	_root.add_child(other)
	other.make_current()
	await _frames(2)
	assert_false(_b.visible, "hidden under another camera")
	_p.camera.make_current()
	await _frames(2)
	assert_true(_b.visible, "back again")
	_p.set_physics_process(false)
	_p.view_roll = 0.1
	_b.tick(DT)
	assert_false(_b.visible, "hidden while the view is rolled")


func test_lantern_masks() -> void:
	await _setup()
	var flame: Light3D = _p.off_hand.held_light().flame
	assert_true(flame.light_cull_mask & OwnBody.LAYER != 0, "lights the body")
	assert_true(flame.shadow_caster_mask & OwnBody.SHADE_LAYER != 0, "the body shades it")
	var t: OwnBodyTuning = _b.tuning.duplicate() as OwnBodyTuning
	t.lantern_lights_body = false
	t.lantern_casts_body = false
	_b.tuning = t
	_b.tick(DT)
	assert_true(flame.light_cull_mask & OwnBody.LAYER == 0, "switched off: does not light it")
	assert_true(flame.shadow_caster_mask & OwnBody.SHADE_LAYER == 0, "switched off: not shaded by it")


## How much slower than a quiet machine (at least 1.0) this one turns the bones of a plain skeleton at the moment: GitHub's takes
## twice as long for everything at times.
func _slowness(plain: Skeleton3D) -> float:
	const TURNS: int = 1000
	const QUIET_MS: float = 3.55                                        # cloud, 2026-12-30
	var from: int = Time.get_ticks_usec()
	for k: int in range(TURNS):
		var turn: Quaternion = Quaternion(Vector3.UP, float(k) * 0.01)
		for i: int in range(plain.get_bone_count()):
			plain.set_bone_pose_rotation(i, turn)
		plain.get_bone_global_pose(plain.get_bone_count() - 1)
	return maxf(float(Time.get_ticks_usec() - from) / 1000.0 / QUIET_MS, 1.0)


func _plain_skeleton() -> Skeleton3D:
	var plain: Skeleton3D = Skeleton3D.new()
	for i: int in range(65):
		plain.add_bone("b%d" % i)
		if i > 0:
			plain.set_bone_parent(i, i - 1)
	_root.add_child(plain)
	return plain


## The quickest of several rounds, each over whole strides and a whole turn: what the code costs, not what else the machine does. A
## slow machine is allowed for by what a plain skeleton takes right before and after the round.
func test_cost() -> void:
	await _setup()
	_hold_still()
	var plain: Skeleton3D = _plain_skeleton()
	var speed: float = _p.tuning.walk_speed
	var travel: Vector3 = Vector3(1.0, 0.0, -1.0).normalized()          # two clips and the walk's neighbour
	_pose(0.0, travel * speed, 30)
	var n: int = 126                                                    # 0.05 rad a frame: once round
	var ms: float = INF
	var turning: float = INF
	var slow: PackedFloat32Array = [_slowness(plain)]
	for lap: int in range(6):
		var from: int = Time.get_ticks_usec()
		for i: int in range(n):
			_pose(float(lap * n + i) * 0.035, travel * speed)
			_b.skeleton.get_bone_global_pose(0)
			_b.shade_skeleton.get_bone_global_pose(0)
		var took: float = float(Time.get_ticks_usec() - from) / 1000.0 / float(n)
		slow.append(_slowness(plain))
		ms = minf(ms, took / minf(slow[-2], slow[-1]))
	_pose(0.0, Vector3.ZERO, 30)
	for lap: int in range(6):
		var from: int = Time.get_ticks_usec()
		for i: int in range(n):
			_p.rotation.y = float(lap * n + i) * 0.05                    # stepping round all the time: the dearest case standing
			_p.reset_physics_interpolation()
			_pose(0.0, Vector3.ZERO)
			_b.shade_skeleton.get_bone_global_pose(0)
		var took: float = float(Time.get_ticks_usec() - from) / 1000.0 / float(n)
		slow.append(_slowness(plain))
		turning = minf(turning, took / minf(slow[-2], slow[-1]))
	print("[own_body] cost a frame: walking %.3f ms, turning %.3f ms, the machine slower by %s" % [ms, turning, slow])
	assert_true(ms < 0.15 and turning < 0.15, "under 0.15 ms: walking %.3f, turning %.3f, slower by %s" % [ms, turning, slow])
