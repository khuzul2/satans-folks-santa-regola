class_name TorchGripCapture
extends CaptureRunner
## P3-44, P3-50 proof: the hand of an actor round what it carries (the left one: the torch; `--hand=r`: the weapon), close, from five sides,
## and the whole body, over the clips of its archetype.
## One sheet per body and light: a row per pose, columns = front, outer side, along the thumb, palm, back of the hand, whole body.
## `python tools/gd.py capture torch_grip_capture --out <dir> [--ids=en_brigand:0,en_brigand:1,en_brigand:2,en_zealot] [--poses=idle@0.3,..]
## [--hand=l|r] [--hours=12,23] [--tile=400] [--model=res://other.glb] [--weapon_grip=<HandGripDef .tres>] [--strips=1] [--dump=1]`. `--weapon_grip` tries another grip of the weapon for this run
## (`none`: the bare clip hand). `--strips=1` draws, instead of the hands, every attack of the body as the player sees it: a row per attack, columns =
## half way into the windup, its peak, the hit, the middle and the end of the hit window, the recovery. `--model` puts another body on the actor for this run; a pose is a logical
## clip name or attack<n> and the share of the clip (a pose the body has no clip for is left out); `--dump` prints the finger joints in the frame of the hand.
## Without `--hand=r` only torch carriers are taken (the zealot wears en_villager.glb: ask for en_zealot, not en_villager); with it, whoever is armed.

const IDS: String = "en_brigand:0,en_brigand:1,en_brigand:2,en_zealot"
const POSES: String = "idle@0.3,walk@0.0,walk@0.5,run@0.25,block@0.6,stagger@0.4,attack0@0.25,attack0@0.5,attack1@0.5"
const CLOSE_M: float = 0.62
const COLUMNS: int = 6
const PLAYER_M: float = 2.1                  # the player stands this far off in the strips

var _lantern: OmniLight3D
var _tile: int = 400
var _s: String = "_l"                       # the bones of the hand looked at


func _ready() -> void:
	_parse_args()
	_tile = arg("tile", "400").to_int()
	size = Vector2i(_tile, _tile)
	_s = "_r" if arg("hand", "l") == "r" else "_l"
	super._ready()


func _build_scene() -> void:
	apply_hour(hour)
	CaptureDemo.ground(world_root, 60.0)
	_lantern = OmniLight3D.new()
	_lantern.light_color = Color(1.0, 0.66, 0.36)
	_lantern.light_energy = 2.2
	_lantern.omni_range = 7.0
	_lantern.visible = false
	world_root.add_child(_lantern)


func _spawn(id: String, variant: int) -> CombatActor:
	var a: CombatActor = (load("res://scenes/actors/%s.tscn" % id) as PackedScene).instantiate() as CombatActor
	a.variant = variant
	if arg("model") != "" or arg("weapon_grip") != "":
		var def: ArchetypeDef = (Content.get_def(a.archetype_id) as ArchetypeDef).duplicate() as ArchetypeDef
		if arg("model") != "":
			def.model_candidates = [arg("model")]
		if arg("weapon_grip") != "":
			def.weapon_grip = null if arg("weapon_grip") == "none" else load(arg("weapon_grip")) as HandGripDef
		a.archetype = def
	world_root.add_child(a)
	a.set_physics_process(false)
	a.animator.tree.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	for p: Node in a.find_children("*", "CPUParticles3D", true, false):
		(p as CPUParticles3D).preprocess = 0.6
	return a


## The clip of a pose; empty when this body has none.
func _clip(a: CombatActor, pose: String) -> StringName:
	var logical: String = pose.get_slice("@", 0)
	if logical.begins_with("attack"):
		var n: int = logical.trim_prefix("attack").to_int()
		return a.archetype.attacks[n].clip if n < a.archetype.attacks.size() else &""
	return a.clip_of(StringName(logical))


func _pose(a: CombatActor, pose: String) -> void:
	var clip: StringName = _clip(a, pose)
	a.animator.play(clip, 1.0, true)
	a.animator.tick(5.0)
	a.animator.tree.advance(0.0)
	a.animator.tree.advance(a.animator.length_of(clip) * pose.get_slice("@", 1).to_float())
	if a.torch_grip != null:
		a.torch_grip.settle()


func _bone(a: CombatActor, bone: String) -> Transform3D:
	var at: BoneAttachment3D = a.skeleton.get_node_or_null("Probe_" + bone) as BoneAttachment3D
	if at == null:
		at = BoneAttachment3D.new()
		at.name = "Probe_" + bone
		at.bone_name = bone
		a.skeleton.add_child(at)
	return at.global_transform


func _run_shots() -> void:
	for entry: String in arg("ids", IDS).split(","):
		var id: String = entry.get_slice(":", 0)
		var variant: int = entry.get_slice(":", 1).to_int() if entry.contains(":") else 0
		var a: CombatActor = _spawn(id, variant)
		if (a.torch_grip if _s == "_l" else a.weapon_node) == null:
			push_error("torch_grip_capture: %s carries no %s, left out" % [id, "torch" if _s == "_l" else "weapon"])
			a.queue_free()
			continue
		var poses: PackedStringArray = PackedStringArray()
		for pose: String in arg("poses", POSES).split(","):
			if _clip(a, pose) != &"":
				poses.append(pose)
			else:
				print("[GRIP] %s has no clip for %s, left out" % [id, pose])
		for bone: String in ["hand", "middle_01", "index_01", "pinky_01"]:
			_bone(a, bone + _s)
		for h: String in arg("hours", "12,23").split(","):
			var night: bool = h.to_float() > 20.0
			if arg("strips") != "":
				await _strips(a, h.to_float(), "%s_%d_strips_%s.png" % [id, variant, "night" if night else "day"])
				continue
			apply_hour(h.to_float())
			_lantern.visible = night
			var sheet: Image = Image.create(_tile * COLUMNS, _tile * poses.size(), false, Image.FORMAT_RGB8)
			for row: int in range(poses.size()):
				_pose(a, poses[row])
				for i: int in range(3):
					await get_tree().process_frame
				await _row(a, sheet, row)
			var file: String = "%s_%d_%s%s.png" % [id, variant, "right_" if _s == "_r" else "", "night" if night else "day"]
			if sheet.save_png(out_dir.path_join(file)) == OK:
				outputs.append(file)
		if arg("dump") != "":
			_dump(a)
		a.queue_free()
		await get_tree().process_frame


func _strips(a: CombatActor, h: float, file: String) -> void:
	apply_hour(h)
	_lantern.visible = h > 20.0
	var sheet: Image = Image.create(_tile * COLUMNS, _tile * a.archetype.attacks.size(), false, Image.FORMAT_RGB8)
	for row: int in range(a.archetype.attacks.size()):
		var plan: Brain.Plan = a.brain._plan(a.archetype.attacks[row])
		var length: float = a.animator.length_of(a.archetype.attacks[row].clip)
		var over: float = plan.hit_s + plan.active
		var times: Array[float] = [plan.apex_s * 0.5, plan.apex_s, plan.hit_s, plan.hit_s + plan.active * 0.5, over, lerpf(over, length, 0.5)]
		for col: int in range(COLUMNS):
			_pose(a, "attack%d@%f" % [row, times[col] / length])
			point_camera(Vector3(0.0, 1.62, -PLAYER_M), Vector3(0.0, 1.15, 0.0), 75.0)
			_lantern.global_position = Vector3(-0.4, 1.2, -PLAYER_M + 0.3)
			for i: int in range(3):
				await get_tree().process_frame
			var img: Image = await capture_image("tmp", 3, false)
			img.convert(Image.FORMAT_RGB8)
			sheet.blit_rect(img, Rect2i(0, 0, _tile, _tile), Vector2i(col * _tile, row * _tile))
	if sheet.save_png(out_dir.path_join(file)) == OK:
		outputs.append(file)


func _row(a: CombatActor, sheet: Image, row: int) -> void:
	var wrist: Vector3 = _bone(a, "hand" + _s).origin
	var reach: Vector3 = (_bone(a, "middle_01" + _s).origin - wrist).normalized()
	var thumbward: Vector3 = (_bone(a, "index_01" + _s).origin - _bone(a, "pinky_01" + _s).origin).normalized()
	var side: float = -1.0 if _s == "_r" else 1.0
	var back: Vector3 = thumbward.cross(reach).normalized() * side               # out of the back of the hand
	var at: Vector3 = wrist + reach * 0.07
	var own: ArchetypeDef = Content.get_def(a.archetype_id) as ArchetypeDef      # with --weapon_grip=none too: the same view before and after
	if _s == "_r" and own.weapon_grip != null:
		at += _bone(a, "hand" + _s).basis.orthonormalized() * own.weapon_grip.hand_shift
	var dirs: Array[Vector3] = [Vector3(0.0, 0.1, -1.0), Vector3(-side, 0.1, 0.0), thumbward + reach * 0.35, -back, back]
	for col: int in range(COLUMNS):
		if col < dirs.size():
			camera.fov = 28.0
			camera.global_position = at + dirs[col].normalized() * CLOSE_M
			var up: Vector3 = Vector3.UP if absf(dirs[col].normalized().dot(Vector3.UP)) < 0.9 else Vector3.FORWARD
			camera.look_at(at, up)
		else:
			point_camera(Vector3(-1.6 * side, 1.4, -2.9), Vector3(0.0, 1.0, 0.0), 38.0)
		_lantern.global_position = camera.global_position + Vector3(0.3, 0.5, 0.0)
		var img: Image = await capture_image("tmp", 3, false)
		img.convert(Image.FORMAT_RGB8)
		sheet.blit_rect(img, Rect2i(0, 0, _tile, _tile), Vector2i(col * _tile, row * _tile))


func _dump(a: CombatActor) -> void:
	var sk: Skeleton3D = a.skeleton
	var hand: int = sk.find_bone("hand" + _s)
	var inv: Transform3D = sk.get_bone_global_rest(hand).affine_inverse()
	for i: int in range(sk.get_bone_count()):
		if sk.get_bone_name(i).ends_with(_s) and (sk.get_bone_global_rest(i).origin.distance_to(sk.get_bone_global_rest(hand).origin) < 0.3):
			var r: Transform3D = inv * sk.get_bone_global_rest(i)
			print("[GRIP] %s o=%s x=%s y=%s z=%s q=%s" % [sk.get_bone_name(i), r.origin, r.basis.x, r.basis.y, r.basis.z, sk.get_bone_rest(i).basis.get_rotation_quaternion()])
