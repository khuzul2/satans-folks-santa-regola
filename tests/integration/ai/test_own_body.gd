extends TestCase
## Questema (npc_madman) wears his own film body, whatever bodies the village deals out, and his seated clips play on it with the
## feet on the ground, the hips over the stone and the skirt's shape for that seat fully on.

const BODY: String = "res://assets/forged/characters/en_folk_madman/en_folk_madman.glb"
const CLIPS: String = "res://assets/forged/characters/clips/questema_clips.res"
const SHAPE: StringName = &"well"
const RIM_M: float = 0.265                  # the well's rim above the ground (tools/forge/seat_clips.py, SEAT)
const HIPS_OVER_RIM_M: float = 0.2
const ANKLE_M: float = 0.12
const FULL: float = 0.95

var _stage: Node3D


func before_each() -> void:
	Game.new_game(5)
	_stage = Node3D.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(_stage)


func after_each() -> void:
	_stage.free()


func test_the_madman_keeps_his_body() -> void:
	var def: ActorDef = Content.actor(&"npc_madman")
	for look: int in range(2):
		var actor: CombatActor = def.scene.instantiate() as CombatActor
		actor.actor_def = def
		actor.archetype = YardFights.villager_archetype().duplicate() as ArchetypeDef
		actor.archetype.model_candidates = [YardFights.VILLAGER_BODIES[look]] as Array[String]
		actor.variant = look
		_stage.add_child(actor)
		assert_eq(actor.model_root.scene_file_path, BODY)
		assert_true(actor.skeleton != null)
		actor.free()


func test_he_sits_on_the_rim() -> void:
	var body: Node3D = (load(BODY) as PackedScene).instantiate() as Node3D
	_stage.add_child(body)
	var player: AnimationPlayer = AnimationPlayer.new()
	body.add_child(player)
	var library: AnimationLibrary = load(CLIPS) as AnimationLibrary
	player.add_animation_library(&"", library)
	var mesh: MeshInstance3D = body.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
	var skeleton: Skeleton3D = body.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	var skirt: SkirtBend = SkirtBend.mount(_stage, body)
	assert_true(skirt != null)
	for clip: StringName in [&"questema_sit_idle", &"questema_sit_talk"]:
		assert_true(library.has_animation(clip), clip)
		assert_eq(library.get_animation(clip).loop_mode, Animation.LOOP_LINEAR, clip)
		player.play(clip)
		for share: float in [0.0, 0.3, 0.7]:
			player.seek(library.get_animation(clip).length * share, true)
			skirt.bend(1.0)
			for bone: String in ["foot_l", "foot_r"]:
				var ankle: float = (skeleton.global_transform * skeleton.get_bone_global_pose(skeleton.find_bone(bone))).origin.y
				assert_true(ankle > 0.0 and ankle < ANKLE_M, "%s %s at %.3f" % [clip, bone, ankle])
			var hips: float = (skeleton.global_transform * skeleton.get_bone_global_pose(skeleton.find_bone("thigh_l"))).origin.y
			assert_true(hips > RIM_M and hips < RIM_M + HIPS_OVER_RIM_M, "%s hips at %.3f" % [clip, hips])
			assert_true(mesh.get_blend_shape_value(mesh.find_blend_shape_by_name(SHAPE)) > FULL, clip)
