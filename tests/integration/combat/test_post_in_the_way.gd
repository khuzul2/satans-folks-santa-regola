extends AiTestBase
## P2-H: a training post in the line of a blow takes its hit without using up the swing's one body, so the dummy or villager behind it is struck too
## (the duel bot's seed 101 stood a dummy behind a post and landed no blow in twenty seconds).

const SWORD_SLOT: int = 4
const NONE: Array[StringName] = []
const ATTACK: Array[StringName] = [InputActions.ATTACK]
const POST: String = "res://scenes/arenas/training_post.tscn"

var _on_post: int = 0
var _on_actor: int = 0


func _on_hit(_info: HitInfo, _result: HitResult, _pt: Vector3) -> void:
	pass


func test_a_post_in_front_does_not_swallow_the_blow() -> void:
	await make_world(79)
	player.combat.equip_slot(SWORD_SLOT)
	await frames(30)
	var post: TrainingPost = (load(POST) as PackedScene).instantiate() as TrainingPost
	arena.add_child(post)
	post.global_position = Vector3(0.12, 0.0, -2.25)
	var v: CombatActor = spawn(&"en_dummy", Vector3(0.0, 0.05, -2.85), false)
	v.set_physics_process(false)
	v.health = 9999.0
	await frames(3)
	player.global_position = Vector3(0.0, 0.05, -1.65)
	player.velocity = Vector3.ZERO
	player.set_look(0.0, -0.25)
	for i: int in range(6):
		player.stamina.value = player.tuning.stamina_max
		player.feed(PlayerCommand.make(Vector2.ZERO, ATTACK, ATTACK))
		await frames(1)
		player.feed(PlayerCommand.new())
		var guard: int = 0
		while (player.combat.is_busy() or player.combat.arms_stagger_left > 0.0) and guard < 200:
			await frames(1)
			guard += 1
		await frames(6)
	print("[P2H] post hits %d, dummy hits %d" % [post.hit_count, v.hits_taken])
	assert_true(post.hit_count >= 1, "the post took blows (%d)" % post.hit_count)
	assert_true(v.hits_taken >= 1, "the dummy behind it was struck too (%d)" % v.hits_taken)
