class_name InfantPictures
extends CaptureRunner
## The infant in a village woman's arms and in the cradle, as the game shows them: the real CombatActor with a VillagerBrain, in the combat
## arena. Without a graphics card a picture takes seconds: only what is kept is drawn.
##   godot --path . res://tools/forge/infant_pictures.tscn -- --out=<dir> --size=640x800 --shot=stand,walk,look,film,cradle
##         [--id=en_folk_f,en_folk_maid] [--yaw=0,35,90] [--acts=hold|idle|act_arms] [--hour=10] [--every=2] [--dist=1.9] [--fov=30]
##         [--up=0.22] [--at=1.17] [--fill=2]
## stand, walk and look: <id>_<shot>_<yaw>.png (yaw 0 from the front, 90 from her left). film: film_%04d.jpg, one every `every` ticks.
## cradle: cradle_with_<yaw>.png and cradle_empty_<yaw>.png (yaw 0 from the head's end). `at`: the height looked at; `up`: the camera above it.
## `acts`: what her body plays while she stands: the hold clips themselves, or another clip that the arms go over.

const SCENE: String = "res://scenes/props/village/infant_in_arms.tscn"
const CRADLE: String = "res://scenes/props/village/cradle.tscn"
const HOLDS: Dictionary[StringName, StringName] = {&"act_hold": &"Hold_Infant", &"act_hold_look": &"Hold_Infant_Look", &"act_arms": &"Idle_FoldArms"}
const STRIDE: float = 0.8406                            # her legs as a share of the library's
const STAND_S: float = 0.7                              # of the film: stands...
const LOOK_S: float = 4.2                               # ...looks down...
const WALK_S: float = 2.9                               # ...and walks on

var _arena: CombatArena
var _who: CombatActor
var _mind: VillagerBrain
var _held: InfantInArms
var _here: Vector3
var _yaw: float


func _build_scene() -> void:
	_draw(false)
	Game.new_game(7)
	get_tree().physics_interpolation = false
	_arena = (load("res://scenes/arenas/combat_arena.tscn") as PackedScene).instantiate() as CombatArena
	_arena.spawn_player = false
	var baked: Node = _arena.get_node_or_null("Environment")
	if baked != null and use_env:
		_arena.remove_child(baked)
		baked.free()
	world_root.add_child(_arena)
	hour = arg("hour", "10").to_float()
	Clock.hold(CombatArena.HOLD, false)
	Clock.set_hour(hour)
	apply_hour(hour)
	var kind: ArchetypeDef = load("res://content/actors/arch_villager.tres") as ArchetypeDef
	kind.models.clear()                                 # in memory only: the body of the scene is worn...
	kind.model_candidates.clear()
	kind.clips.merge(HOLDS)
	kind.walk_speed *= STRIDE
	(Content.actor(&"en_villager") as ActorDef).weapon_id = &""      # ...with nothing in its hand
	_here = (_arena.get_node("PlayerSpawn") as Marker3D).global_position + Vector3(0.0, 0.05, 0.0)
	var to_sun: Vector3 = sun.global_transform.basis.z if sun != null else Vector3.BACK
	_yaw = atan2(-to_sun.x, -to_sun.z) + 0.6
	if arg("fill", "0").to_float() > 0.0:                # to look at a thing, not to show it
		var fill: OmniLight3D = OmniLight3D.new()
		fill.light_energy = arg("fill").to_float()
		fill.omni_range = 6.0
		fill.light_specular = 0.0
		fill.position = Vector3(0.4, 0.5, 0.0)
		camera.add_child(fill)
	camera.make_current()


func _run_shots() -> void:
	for shot: String in arg("shot", "stand,walk").split(","):
		if shot == "cradle":
			await _cradle()
			continue
		for id: String in arg("id", "en_folk_f").split(","):
			await _open(id)
			match shot:
				"film":
					await _film()
				_:
					await _stills(id, shot)
			_who.free()


func _open(id: String) -> void:
	_who = (load("res://scenes/actors/%s.tscn" % id) as PackedScene).instantiate() as CombatActor
	_mind = VillagerBrain.new()
	_who.brain_maker = func() -> Brain: return _mind
	_who.civil = true
	_who.position = _here
	_who.rotation.y = _yaw
	_arena.add_child(_who)
	_mind.face_yaw = _yaw
	_mind.goal_speed = _who.archetype.walk_speed
	_mind.passing = true
	_acts([&"act_hold"])
	_held = (load(SCENE) as PackedScene).instantiate() as InfantInArms
	_held.look_every_s = Vector2.ZERO
	_who.add_child(_held)
	_draw(false)
	await _wait(1.5)


## What she does while she stands, by --acts.
func _acts(hold: Array[StringName]) -> void:
	var asked: StringName = StringName(arg("acts", "hold"))
	if asked == &"hold":
		_mind.acts = hold
	else:
		_mind.acts = [asked]


func _wait(seconds: float) -> void:
	for i: int in range(roundi(seconds * 60.0)):
		await get_tree().physics_frame


func _walk_on() -> void:
	_mind.goal = _who.global_position + _who.forward() * 30.0


func _draw(on: bool) -> void:
	RenderingServer.render_loop_enabled = on
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS if on else SubViewport.UPDATE_DISABLED


func _stills(id: String, shot: String) -> void:
	match shot:
		"walk":
			_walk_on()
			await _wait(1.6)
		"look":
			_held.look_down()
			if arg("acts", "hold") == "hold":
				_mind.acts = [&"act_hold_look"]
			await _wait(1.9)
		"stand":
			await _wait(1.0)
	_who.set_physics_process(false)
	_who.animator.tree.active = false                    # as she is, from every side
	for yaw_: String in arg("yaw", "0,35,90").split(","):
		_aim(yaw_.to_float(), arg("dist", "1.9").to_float(), arg("fov", "30").to_float())
		await _keep("%s_%s_%s.png" % [id, shot, yaw_])
	_draw(false)


func _aim(yaw_deg: float, dist: float, fov: float) -> void:
	var chest: Vector3 = _who.global_position + Vector3(0.0, arg("at", "1.17").to_float(), 0.0)
	var from: Vector3 = chest + _who.forward().rotated(Vector3.UP, deg_to_rad(yaw_deg)) * dist + Vector3(0.0, arg("up", "0.22").to_float(), 0.0)
	point_camera(from, chest, fov)


func _keep(file: String) -> void:
	_draw(true)
	for i: int in range(arg("settle", "2").to_int()):
		await RenderingServer.frame_post_draw
	var image: Image = viewport.get_texture().get_image()
	if file.ends_with(".jpg"):
		image.save_jpg(out_dir.path_join(file), 0.93)
	else:
		image.save_png(out_dir.path_join(file))
	_draw(false)


func _film() -> void:
	var every: int = arg("every", "2").to_int()
	var frame: int = 0
	var looks_at: int = roundi(STAND_S * 60.0)
	var walks_at: int = roundi((STAND_S + LOOK_S) * 60.0)
	var at: Vector3 = _who.global_position
	for tick: int in range(roundi((STAND_S + LOOK_S + WALK_S) * 60.0)):
		if tick == looks_at:
			_mind.acts = [&"act_hold_look"]
		if tick == walks_at:
			_walk_on()
		await get_tree().physics_frame
		at = at.lerp(_who.global_position, 0.12)
		if tick % every != 0:
			continue
		var turn: float = lerpf(12.0, 42.0, smoothstep(0.0, 1.0, float(tick) / (60.0 * (STAND_S + LOOK_S + WALK_S))))
		var chest: Vector3 = at + Vector3(0.0, 1.12, 0.0)
		var from: Vector3 = chest + _who.forward().rotated(Vector3.UP, deg_to_rad(turn)) * 2.35 + Vector3(0.0, 0.2, 0.0)
		point_camera(from, chest, 32.0)
		await _keep("film_%04d.jpg" % frame)
		frame += 1
	print("[CAPTURE] infant film frames=%d" % frame)


func _cradle() -> void:
	var cradle: Node3D = (load(CRADLE) as PackedScene).instantiate() as Node3D
	cradle.position = _here - Vector3(0.0, 0.05, 0.0)
	cradle.rotation.y = _yaw
	_arena.add_child(cradle)
	var lies: Node3D = cradle.get_node("Infant") as Node3D
	await _wait(0.2)
	for with: bool in [true, false]:
		lies.visible = with
		await _wait(0.1)
		for yaw_: String in arg("yaw", "0,35,90").split(","):
			var mid: Vector3 = cradle.global_position + Vector3(0.0, 0.16, 0.0)
			var from: Vector3 = mid + Vector3(0.0, 0.62, -1.25).normalized().rotated(Vector3.UP, _yaw + deg_to_rad(yaw_.to_float())) * arg("dist", "1.7").to_float()
			point_camera(from, mid, arg("fov", "30").to_float())
			await _keep("cradle_%s_%s.png" % ["with" if with else "empty", yaw_])
	cradle.free()
