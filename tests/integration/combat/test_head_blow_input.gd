extends AiTestBase
## P3-61 in play: a real heavy blow from the player's input, the view held on a Revived's head, ends it; one aimed at the chest leaves it to rise.
## The view is held where the b4 playtest held it: on the Head bone, which lies low in the skull and inside the torso's capsule.

const SLOTS: Dictionary[String, int] = {"sword": 4, "club": 2, "handaxe": 3, "pitchfork": 1}
## Metres to the Revived at which this heavy blow, aimed there, does reach its head; further out the club and the axe pass under it.
const HEAD_AT_M: Dictionary[String, Array] = {"sword": [1.1, 1.3, 1.5], "club": [1.1, 1.3], "handaxe": [1.1, 1.3], "pitchfork": [1.1, 1.3, 1.5]}

var _parts: Array[int] = []


func _on_hit(info: HitInfo, _result: HitResult, _point: Vector3) -> void:
	_parts.append(info.part)


func _aim(v: CombatActor, bone: String) -> void:
	var at: Vector3 = v.skeleton.global_transform * v.skeleton.get_bone_global_pose(v.skeleton.find_bone(bone)).origin
	var to: Vector3 = at - player.camera.global_position
	player.set_look(atan2(-to.x, -to.z), atan2(to.y, Vector2(to.x, to.z).length()))


## Attack held into the heavy move, then let go; the Revived stands still until the swing is over.
func _heavy(v: CombatActor, bone: String) -> void:
	var attack: Array[StringName] = [InputActions.ATTACK]
	var none: Array[StringName] = []
	player.stamina.value = player.tuning.stamina_max
	player.stamina.winded_left = 0.0
	_aim(v, bone)
	player.feed(PlayerCommand.make(Vector2.ZERO, attack, attack))
	await frames(1)
	for i: int in range(45):
		player.feed(PlayerCommand.make(Vector2.ZERO, attack, none))
		await frames(1)
	for i: int in range(90):
		player.feed(PlayerCommand.new())
		await frames(1)


func _blow(seed_value: int, weapon: String, dist: float, bone: String) -> CombatActor:
	await make_world(seed_value)
	player.combat.equip_slot(SLOTS[weapon])
	await frames(30)
	player.hit_landed.connect(_on_hit)
	var v: CombatActor = spawn(&"en_revived", Vector3(0.0, 0.05, -dist), false)
	v.health = 5.0
	await frames(20)
	v.set_physics_process(false)
	player.global_position = Vector3(0.0, 0.05, 0.0)
	player.velocity = Vector3.ZERO
	await frames(5)
	_parts = []
	await _heavy(v, bone)
	v.set_physics_process(true)
	return v


func test_a_heavy_blow_aimed_at_the_head_ends_it() -> void:
	var i: int = 0
	for weapon: String in HEAD_AT_M:
		for dist: float in HEAD_AT_M[weapon]:
			var v: CombatActor = await _blow(81 + i, weapon, dist, "Head")
			i += 1
			var how: String = "%s at %.1f m" % [weapon, dist]
			assert_false(_parts.is_empty(), "%s: the blow landed" % how)
			if _parts.is_empty():
				continue
			assert_eq(_parts[0], Enums.BodyPart.HEAD, "%s: counted on the head" % how)
			assert_true(v.ended_by_head_blow, how)
			assert_eq(v.body, CombatActor.Body.DEAD, "%s: and it stays down" % how)


func test_a_heavy_blow_aimed_at_the_chest_leaves_it_to_rise() -> void:
	for weapon: String in ["sword", "club"]:
		var v: CombatActor = await _blow(95, weapon, 1.3, "spine_02")
		assert_false(_parts.is_empty(), "%s: the blow landed" % weapon)
		assert_false(v.ended_by_head_blow, weapon)
		assert_eq(v.body, CombatActor.Body.DOWNED, "%s: down, not dead" % weapon)
		await frames(ceili(AmbushTuning.load_default().revive_s * 60.0) + 120)
		assert_eq(v.revives_used, 1, "%s: and it rose" % weapon)


## The training post has its own zones (a ball for a head): a blow at it, view on its head, is judged and lands.
func test_a_blow_at_the_training_posts_head_counts_on_it() -> void:
	await make_world(97)
	player.combat.equip_slot(SLOTS["pitchfork"])
	await frames(30)
	player.hit_landed.connect(_on_hit)
	var post: TrainingPost = (load("res://scenes/arenas/training_post.tscn") as PackedScene).instantiate() as TrainingPost
	root.add_child(post)
	post.global_position = Vector3(0.0, 0.0, -1.3)
	await frames(3)
	player.global_position = Vector3(0.0, 0.05, 0.0)
	var to: Vector3 = Vector3(0.0, 1.68, -1.3) - player.camera.global_position
	player.set_look(0.0, atan2(to.y, 1.3))
	_parts = []
	var attack: Array[StringName] = [InputActions.ATTACK]
	var none: Array[StringName] = []
	player.feed(PlayerCommand.make(Vector2.ZERO, attack, attack))
	await frames(1)
	for i: int in range(45):
		player.feed(PlayerCommand.make(Vector2.ZERO, attack, none))
		await frames(1)
	for i: int in range(90):
		player.feed(PlayerCommand.new())
		await frames(1)
	assert_false(_parts.is_empty(), "the blow landed")
	if not _parts.is_empty():
		assert_eq(_parts[0], Enums.BodyPart.HEAD, "counted on the post's head")
