extends TestCase
## Gaze: head and eyes turn to the player in a talk, in a fight and for a while as they pass; the eyes are there first.

const DT: float = 1.0 / 60.0
const HEAD_Y: float = 1.6 - Gaze.EYES_ABOVE_M      # so that the eyes are level with the player's


## A CombatActor that is nothing but where it stands, its brain and its life.
class Still extends CombatActor:
	func _ready() -> void:
		pass

	func _physics_process(_delta: float) -> void:
		pass


var _made: Array[Node3D] = []


func after_each() -> void:
	for n: Node3D in _made:
		n.free()
	_made.clear()


func _add(n: Node3D) -> void:
	(Engine.get_main_loop() as SceneTree).root.add_child(n)
	_made.append(n)


func _host(brain: Brain) -> Still:
	var host: Still = Still.new()
	host.brain = brain
	_add(host)
	var sk: Skeleton3D = Skeleton3D.new()
	sk.add_bone(Gaze.NECK)
	sk.add_bone(Gaze.HEAD)
	sk.set_bone_parent(1, 0)
	sk.set_bone_rest(0, Transform3D(Basis.IDENTITY, Vector3(0.0, HEAD_Y - 0.1, 0.0)))
	sk.set_bone_rest(1, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.1, 0.0)))
	sk.reset_bone_poses()
	host.add_child(sk)
	host.skeleton = sk
	var skin: MeshInstance3D = MeshInstance3D.new()
	sk.add_child(skin)
	return host


## A villager in a talk who never glances aside, unless `brain` says otherwise.
func _gaze(host: Still) -> Gaze:
	var gaze: Gaze = Gaze.mount(host)
	gaze._starer = true
	gaze._skin = host.skeleton.get_child(0) as MeshInstance3D
	return gaze


func _talker() -> VillagerBrain:
	var brain: VillagerBrain = VillagerBrain.new()
	brain.talking = true
	return brain


## A player `degrees` to the left of the host's front, `far` metres off.
func _player(host: Still, degrees: float, far: float = 2.0) -> Node3D:
	var player: Node3D = Node3D.new()
	_add(player)
	var a: float = deg_to_rad(degrees)
	player.global_position = Vector3(-sin(a) * far, 0.0, -cos(a) * far)
	host._target = player
	return player


## The clip poses the skeleton anew, then the gaze turns it, as in the game.
func _run(gaze: Gaze, seconds: float) -> void:
	for i: int in range(roundi(seconds / DT)):
		gaze.think(DT)
		gaze.get_skeleton().reset_bone_poses()
		if gaze.active:
			gaze.turn(DT)


## Degrees the face is turned to the left.
func _yaw(host: Still) -> float:
	var face: Vector3 = host.skeleton.get_bone_global_pose(1).basis * Vector3.FORWARD
	return rad_to_deg(atan2(-face.x, -face.z))


func test_no_gaze_without_a_neck() -> void:
	var host: Still = Still.new()
	_add(host)
	assert_null(Gaze.mount(host), "no skeleton")
	var sk: Skeleton3D = Skeleton3D.new()
	sk.add_bone(Gaze.HEAD)
	host.add_child(sk)
	host.skeleton = sk
	assert_null(Gaze.mount(host), "no neck")


func test_the_head_turns_to_one_at_40_degrees() -> void:
	var host: Still = _host(_talker())
	var gaze: Gaze = _gaze(host)
	_player(host, 40.0)
	_run(gaze, 2.0)
	assert_eq(gaze.why, Gaze.Why.TALK)
	assert_almost(_yaw(host), 40.0 * gaze.tuning.head_share, 1.0, "its share of the way")
	assert_almost(_yaw(host) + rad_to_deg(gaze.eyes.x), 40.0, 1.5, "the eyes do the rest")


func test_one_behind_it_does_not_twist_the_head_off() -> void:
	var host: Still = _host(_talker())
	var gaze: Gaze = _gaze(host)
	_player(host, -150.0)
	var most: float = 0.0
	var most_eyes: float = 0.0
	for i: int in range(120):
		_run(gaze, DT)
		most = maxf(most, absf(_yaw(host)))
		most_eyes = maxf(most_eyes, absf(rad_to_deg(gaze.eyes.x)))
	assert_true(_yaw(host) < -30.0, "to their side: %.1f" % _yaw(host))
	assert_true(most <= gaze.tuning.head_yaw_deg, "head %.1f" % most)
	assert_true(most_eyes <= gaze.tuning.eyes_yaw_deg + 0.01, "eyes %.1f" % most_eyes)


func test_the_eyes_are_there_before_the_head() -> void:
	var host: Still = _host(_talker())
	var gaze: Gaze = _gaze(host)
	_player(host, 40.0)
	_run(gaze, 0.05)
	var eyes: float = rad_to_deg(gaze.eyes.x)
	assert_true(eyes > 10.0 and eyes > 4.0 * _yaw(host), "eyes %.1f, head %.1f" % [eyes, _yaw(host)])


func test_a_fighter_watches_as_far_as_the_reach_and_no_farther() -> void:
	var host: Still = _host(Brain.new())
	host.brain.state = Brain.S.APPROACH
	var gaze: Gaze = _gaze(host)
	var player: Node3D = _player(host, 40.0, gaze.tuning.fight_m + 1.0)
	_run(gaze, 1.0)
	assert_eq(gaze.why, Gaze.Why.NOTHING)
	assert_almost(_yaw(host), 0.0, 0.01, "beyond the reach")
	player.global_position *= (gaze.tuning.fight_m - 1.0) / (gaze.tuning.fight_m + 1.0)
	_run(gaze, 1.0)
	assert_eq(gaze.why, Gaze.Why.FIGHT)
	assert_almost(_yaw(host), 40.0 * gaze.tuning.fight_share, 1.0, "within it")


func test_a_passer_by_gets_a_look_for_a_while_and_the_head_comes_back() -> void:
	var host: Still = _host(VillagerBrain.new())
	var gaze: Gaze = _gaze(host)
	gaze._starer = false
	_player(host, 40.0, gaze.tuning.notice_m + 1.0)
	_run(gaze, gaze.tuning.away_min_s + 0.5)
	assert_eq(gaze.why, Gaze.Why.NOTHING, "too far to be noticed")
	assert_almost(_yaw(host), 0.0, 0.01)
	_player(host, 40.0)
	_run(gaze, 1.0)
	assert_eq(gaze.why, Gaze.Why.PASSING)
	assert_true(_yaw(host) > 20.0, "looks: %.1f" % _yaw(host))
	for i: int in range(roundi(gaze.tuning.look_max_s / DT)):
		_run(gaze, DT)
		if gaze.why == Gaze.Why.NOTHING:
			break
	assert_eq(gaze.why, Gaze.Why.NOTHING, "the look ends")
	_run(gaze, 2.0)
	assert_almost(_yaw(host), 0.0, 0.1, "the clip has the head again")
	assert_true(gaze.turned.length() < Gaze.REST * 2.0, "nothing left over: %s" % gaze.turned)


## Frame by frame, as in the game: whoever stands before somebody is looked at again and again, and never for good.
func test_a_passer_by_who_stays_is_looked_at_again_and_again() -> void:
	var host: Still = _host(VillagerBrain.new())
	var gaze: Gaze = _gaze(host)
	gaze._starer = false
	_player(host, 40.0)
	gaze._away_left_s = gaze.tuning.away_max_s
	var looks: int = 0
	var looked_s: float = 0.0
	var before: Gaze.Why = Gaze.Why.NOTHING
	for i: int in range(roundi(60.0 / DT)):
		_run(gaze, DT)
		if gaze.why == Gaze.Why.PASSING:
			looks += 1 if before != Gaze.Why.PASSING else 0
			looked_s += DT
		before = gaze.why
	print("[GAZE] looks in a minute: %d, %.1f s" % [looks, looked_s])
	var most: int = ceili(60.0 / (gaze.tuning.look_min_s + gaze.tuning.away_min_s))
	assert_true(looks >= 4 and looks <= most, "looks in a minute: %d" % looks)
	assert_true(looked_s > 5.0 and looked_s < 40.0, "seconds of them: %.1f" % looked_s)


func test_a_wall_between_puts_the_look_off_until_it_is_gone() -> void:
	var host: Still = _host(VillagerBrain.new())
	var gaze: Gaze = _gaze(host)
	gaze._starer = false
	gaze._away_left_s = 0.0
	_player(host, 0.0)
	var wall: StaticBody3D = StaticBody3D.new()
	wall.collision_layer = Layers.WORLD
	var shape: CollisionShape3D = CollisionShape3D.new()
	var box: BoxShape3D = BoxShape3D.new()
	box.size = Vector3(4.0, 4.0, 0.2)
	shape.shape = box
	wall.add_child(shape)
	_add(wall)
	wall.global_position = Vector3(0.0, 1.0, -1.0)
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	await tree.physics_frame
	await tree.physics_frame
	_run(gaze, 3.0)
	assert_eq(gaze.why, Gaze.Why.NOTHING, "nobody looks through a wall")
	wall.global_position = Vector3(0.0, -50.0, 0.0)
	await tree.physics_frame
	await tree.physics_frame
	_run(gaze, Gaze.BLOCKED_S + 0.1)
	assert_eq(gaze.why, Gaze.Why.PASSING, "it is gone: they look")


func test_the_dead_the_staggered_and_the_cowering_look_at_nobody() -> void:
	var host: Still = _host(_talker())
	var gaze: Gaze = _gaze(host)
	_player(host, 40.0)
	for posture: CombatActor.Body in [CombatActor.Body.DEAD, CombatActor.Body.STAGGER, CombatActor.Body.KNOCKDOWN]:
		host.body = CombatActor.Body.LIVE
		_run(gaze, 1.0)
		assert_true(_yaw(host) > 20.0, "looking first")
		host.body = posture
		_run(gaze, DT)
		assert_false(gaze.active, "posture %d" % posture)
		assert_true(gaze.turned == Vector2.ZERO and gaze.eyes == Vector2.ZERO, "let go")
		assert_almost(_yaw(host), 0.0, 0.01, "the clip's pose")
	host.body = CombatActor.Body.LIVE
	host.brain.state = Brain.S.COWER
	_run(gaze, 1.0)
	assert_eq(gaze.why, Gaze.Why.NOTHING, "cowering")
	assert_almost(_yaw(host), 0.0, 0.01)


func test_a_look_moves_no_hit_zone() -> void:
	var host: Still = _host(_talker())
	var mounts: Array[ZoneMount] = []
	for bone: StringName in [Gaze.NECK, Gaze.HEAD]:
		var mount_of: ZoneMount = ZoneMount.new()
		mount_of.bone_name = String(bone)
		host.skeleton.add_child(mount_of)
		var zone: Node3D = Node3D.new()
		zone.top_level = true
		mount_of.zone = zone
		mount_of.add_child(zone)
		mounts.append(mount_of)
	var gaze: Gaze = _gaze(host)
	host.global_position = Vector3(3.0, 0.5, -2.0)
	var player: Node3D = _player(host, 60.0)
	player.global_position += host.global_position
	_run(gaze, 2.0)
	assert_true(_yaw(host) > 25.0, "the head is turned: %.1f" % _yaw(host))
	for i: int in range(2):
		mounts[i].sync_zone()
		var clip: Transform3D = host.skeleton.global_transform * host.skeleton.get_bone_global_rest(i)
		assert_true(mounts[i].zone.global_transform.is_equal_approx(clip), "%s is struck where the clip has it" % mounts[i].bone_name)
	(host.brain as VillagerBrain).talking = false
	player.global_position = Vector3(50.0, 0.0, 0.0)
	_run(gaze, 3.0)
	host.skeleton.set_bone_pose_rotation(1, Quaternion(Vector3.UP, 0.4))
	host.skeleton.force_update_all_bone_transforms()
	mounts[1].global_transform = host.skeleton.global_transform * host.skeleton.get_bone_global_pose(1)
	mounts[1].sync_zone()
	assert_true(mounts[1].zone.global_transform.basis.is_equal_approx(Basis(Vector3.UP, 0.4)), "and the zone follows the bone again once nobody is looked at")


func test_light_eyes_belong_to_a_person() -> void:
	var t: GazeTuning = GazeTuning.load_default()
	assert_eq(t.light_of(&"npc_madman"), Vector2.ONE, "both of them")
	assert_eq(t.light_of(&"npc_housekeeper"), Vector2.ZERO, "who has a name has them only by it")
	var odd: int = 0
	for id: StringName in t.light_eyes:
		odd += int(t.light_eyes[id].x != t.light_eyes[id].y)
	assert_eq(odd, 2, "two people have one eye of each colour")
	var light: int = 0
	for i: int in range(66):
		var id: StringName = StringName("amb_%02d" % i)
		light += int(t.light_of(id) == Vector2.ONE)
		assert_eq(t.light_of(id), t.light_of(id), "always the same")
	assert_true(light >= 5 and light <= 18, "some of the village: %d of 66" % light)


func test_the_skin_shows_light_eyes_and_keeps_them_while_the_eyes_move() -> void:
	var host: Still = _host(_talker())
	_player(host, 60.0)
	var gaze: Gaze = _gaze(host)
	gaze._light = Vector2(0.0, 1.0)
	_run(gaze, 1.0)
	var sent: Vector4 = gaze._skin.get_instance_shader_parameter(Gaze.EYES)
	assert_almost(sent.x, gaze.eyes.x, Gaze.STEP + 0.001)
	assert_eq(Vector2(sent.z, sent.w), Vector2(0.0, 1.0))


## film_skin tells the left eye by COLOR's blue (tools/forge/people/odd_eyes.py); on a body without it both would be the same.
func test_bodies_of_people_with_odd_eyes_have_a_marked_left_eye() -> void:
	var looks: VillageLooks = load("res://content/rules/village_looks.tres") as VillageLooks
	var t: GazeTuning = GazeTuning.load_default()
	for id: StringName in t.light_eyes:
		if t.light_eyes[id].x == t.light_eyes[id].y:
			continue
		var who: Dictionary = looks.people[String(id)]
		var body: String = who["wears"]
		var model: Node = (load("res://assets/forged/characters/%s/%s.glb" % [body, body]) as PackedScene).instantiate()
		var marked: int = 0
		for n: Node in model.find_children("*", "MeshInstance3D", true, false):
			var arrays: Array = (n as MeshInstance3D).mesh.surface_get_arrays(0)
			var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var colours: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
			for i: int in range(colours.size()):
				if colours[i].b > 0.5:
					marked += 1
					assert_true(points[i].x > 0.0, "%s: on the left" % body)
		assert_true(marked > 100, "%s: %d points marked" % [body, marked])
		model.free()
