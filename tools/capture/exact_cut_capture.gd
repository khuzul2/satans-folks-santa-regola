extends CaptureRunner
## Proof of the exact-cuts trial in the combat arena (software or real GPU; it needs a renderer, so never --headless).
## --part=look: the brigand stands at 23:00 under the player's lantern with three hand-placed wounds (a slash across the chest,
##   a cut to the bone on the arm, a stab in the belly), at sword distance and closer, at noon, then with an arm sliced off.
## --part=clip: the real game path. First person, arming sword, brigand frozen: a light cut to the torso, one to the arm, a
##   heavy killing blow to the neck outside Ire, a second brigand parted through the trunk in Ire, a turn round the result.
##   Frames are JPGs at 30 per second of game time (f<segment><number>.jpg). --segments=torso,arm,kill,ire,orbit records
##   only those (the earlier ones are still played, unrendered), so they can render in separate processes.
## --part=weapons: one independent segment per player weapon, then an Ire parting and a bleeding enemy, each a fresh enemy,
##   frames s<segment>_<number>.jpg. --segments=1,4 records only those; --every=N renders every Nth tick only (stills);
##   --motion=N renders every Nth tick while things move and writes it N/2 times (software renderer: 4).
## godot <project> res://tools/capture/exact_cut_capture.tscn -- --part=clip --out=<dir> --size=960x540

const ARENA: String = "res://scenes/arenas/combat_arena.tscn"
const DT: float = 1.0 / 60.0
const SWORD_SLOT: int = 4
const BRIGAND: StringName = &"en_brigand"

var _arena: CombatArena
var _p: Player
var _spawn: Vector3


func _ready() -> void:
	hour = 23.0
	super._ready()


func _build_scene() -> void:
	Game.new_game(7)
	_arena = (load(ARENA) as PackedScene).instantiate() as CombatArena
	_arena.spawn_player = false
	var baked: Node = _arena.get_node_or_null("Environment")
	if baked != null and use_env:
		_arena.remove_child(baked)
		baked.free()
	world_root.add_child(_arena)
	Clock.hold(CombatArena.HOLD, false)
	_p = _arena.spawn()
	_p.set_physics_process(false)
	_spawn = (_arena.get_node("PlayerSpawn") as Marker3D).global_position + Vector3(0.0, 0.05, 6.0)
	_p.global_position = _spawn
	_p.set_look(0.0, -0.05)
	_p.set_lantern_lit(true)
	_p.combat.equip_slot(SWORD_SLOT)
	_p.camera.make_current()
	BloodFx.ensure(world_root)
	await _frames(10)
	_step(40)


func _frames(n: int) -> void:
	for i: int in range(n):
		await get_tree().physics_frame


func _step(n: int, cmd: PlayerCommand = null) -> void:
	for i: int in range(n):
		Clock.advance(DT)
		Soul.update_effects()
		_p.feed(cmd if cmd != null else PlayerCommand.new())
		_p._physics_process(DT)


func _run_shots() -> void:
	ExactCuts.enabled = true
	if arg("part", "look") == "weapons":
		await _weapons()
	elif arg("part", "look") == "clip":
		await _clip()
	elif arg("part", "look") == "caps":
		await _caps()
	elif arg("part", "look") == "gash":
		await _gash_debug()
	elif arg("part", "look") == "cost":
		await _cost()
	else:
		await _look()


# ------------------------------------------------------------------------------------------ part: look
func _look() -> void:
	var foe: CombatActor = YardFights.spawn_one(_arena, BRIGAND, _spawn + Vector3(0.0, 0.0, -1.5), _spawn, 0)
	await _frames(20)
	foe.set_physics_process(false)
	var sk: Skeleton3D = foe.model_root.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	var body: MeshInstance3D = sk.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
	print("[CAPTURE] body ", body.mesh.resource_path, " ", body.name)
	var exact_body: ExactBody = ExactBody.of(foe)
	var exact: ExactWounds = exact_body.wounds
	if arg("wounds", "1") == "1":
		_hand_wounds(exact, body)
	exact.tick(0.0)
	var chest: Vector3 = foe.global_position + Vector3(0.0, 1.22, 0.0)
	await _view(1.45, chest, 62.0)
	await save_shot("look_01_sword_distance")
	await _view(0.82, chest + Vector3(0.02, 0.02, 0.0), 55.0)
	await save_shot("look_02_close")
	_side(chest, Vector3(0.55, 0.2, 0.7), 38.0)
	await save_shot("look_03_quarter")
	await _view(0.82, foe.global_position + Vector3(0.05, 1.31, 0.0), 24.0)
	await save_shot("look_05_detail_chest")
	await _view(0.82, foe.global_position + Vector3(0.33, 1.42, 0.0), 24.0)
	await save_shot("look_06_detail_arm")
	await _view(0.82, foe.global_position + Vector3(-0.03, 1.08, 0.0), 24.0)
	await save_shot("look_07_detail_stab")
	apply_hour(12.0)
	await _view(1.2, chest, 55.0)
	await save_shot("look_04_noon")
	apply_hour(23.0)
	await _view(1.3, chest, 55.0)
	_sever_right_arm(foe, exact_body)
	await _frames(45)
	await save_shot("look_08_arm_off")
	var line: PackedVector3Array = ExactBody.bone_line(sk, DismemberRules.ARM_UP_R)
	var stump: Vector3 = sk.global_transform * line[0].lerp(line[1], 0.5)
	var outward: Vector3 = (sk.global_transform.basis * (line[1] - line[0])).normalized()
	await _view(0.9, stump, 24.0)
	await save_shot("look_09_stump_from_player")
	_side(stump, (outward + Vector3(0.0, 0.35, 0.6)).normalized() * 0.5, 34.0)
	await save_shot("look_10_stump_close")


## The player `dist` metres in front of the foe, looking at `target` (their lantern goes with them).
func _view(dist: float, target: Vector3, fov: float) -> void:
	_p.global_position = Vector3(target.x, _spawn.y, target.z + dist)
	_p.set_look(0.0, 0.0)
	_step(2)
	var eye: Vector3 = _p.camera.global_position
	var to: Vector3 = target - eye
	_p.set_look(atan2(-to.x, -to.z), atan2(to.y, Vector2(to.x, to.z).length()))
	_step(3)
	_p.camera.fov = fov
	_p.camera.make_current()
	await _frames(1)


func _side(target: Vector3, offset: Vector3, fov: float) -> void:
	camera.make_current()
	point_camera(target + offset, target, fov)


## The two kinds of cut face head on under the lantern: a limb (radius 5 cm) and a trunk (15 cm), at arm's length.
func _caps() -> void:
	await _view(0.75, _spawn + Vector3(0.0, 1.35, -1.5), 30.0)
	_swatch(Vector3(-0.09, 0.0, 0.0), 0.05, Vector3(0.45, 1.3, 0.0))
	_swatch(Vector3(0.09, 0.0, 0.0), 0.13, Vector3(0.0, 1.2, 0.0))
	await _frames(4)
	await save_shot("caps")


## A disc with the cap mesh contract, `beside` the middle of the view, 0.75 m from the eye.
func _swatch(beside: Vector3, radius: float, rest_centre: Vector3) -> void:
	var tool: SurfaceTool = SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_custom_format(0, SurfaceTool.CUSTOM_RGB_FLOAT)
	var sides: int = 24
	var rings: int = 6
	var wide: float = minf(radius, 0.085)
	var corner: Callable = func(ring: int, side: int) -> void:
		var angle: float = TAU * float(side) / float(sides)
		var r: float = wide * float(ring) / float(rings)
		var at: Vector2 = Vector2(cos(angle), sin(angle)) * r
		tool.set_uv(at)
		tool.set_uv2(Vector2(wide - r, radius))
		tool.set_normal(Vector3.BACK)
		var rest: Vector3 = rest_centre + Vector3(at.x, 0.0, at.y)
		tool.set_custom(0, Color(rest.x, rest.y, rest.z))
		tool.add_vertex(Vector3(at.x, at.y, 0.0))
	for ring: int in range(rings):
		for side: int in range(sides):
			for c: Vector2i in [Vector2i(0, 0), Vector2i(1, 1), Vector2i(1, 0), Vector2i(0, 0), Vector2i(0, 1), Vector2i(1, 1)]:
				corner.call(ring + c.x, side + c.y)
	var disc: MeshInstance3D = MeshInstance3D.new()
	disc.mesh = tool.commit()
	disc.material_override = ExactWounds.cap_material(0)
	world_root.add_child(disc)
	var eye: Transform3D = _p.camera.global_transform
	disc.global_transform = Transform3D(eye.basis, eye.origin - eye.basis.z * 0.75 + eye.basis * beside)


## The frame's GPU time with the body filling much of it: master_skin, exact_skin with no wound, with one, with six.
func _cost() -> void:
	var foe: CombatActor = await _foe(_spawn + Vector3(0.0, 0.0, -1.5))
	await _view(0.55, foe.global_position + Vector3(0.0, 1.2, 0.0), 45.0)
	var body: MeshInstance3D = (foe.get_node("Dismemberment") as Dismemberment).body_mesh()
	await save_shot("cost_0_master")
	var exact: ExactWounds = ExactBody.of(foe).wounds
	await save_shot("cost_1_exact_none")
	_hand_wounds(exact, body)
	exact.tick(0.0)
	await save_shot("cost_2_exact_three")
	_hand_wounds(exact, body)
	exact.tick(0.0)
	await save_shot("cost_3_exact_six")


## Takes the brigand's right upper arm off with a flat blow, as a killing blow in Ire would.
func _sever_right_arm(foe: CombatActor, exact_body: ExactBody) -> void:
	ExactCutProbe.sever_right_arm(foe, exact_body, _p.camera.global_position)
	exact_body.flush()


# ------------------------------------------------------------------------------------------ part: gash
## Where the drawn blade was (every tick of one blow, yellow to red; the tick the blow was sampled is white) against where the
## gash was put (green) and the struck bone (blue): gash_<name>.png is the frame of the sampled tick with the lines drawn on it.
func _gash_debug() -> void:
	var at: Vector3 = _spawn + Vector3(0.0, 0.0, -1.5)
	for name_: String in ["torso", "arm"]:
		var foe: CombatActor = await _foe(at)
		var sk: Skeleton3D = foe.model_root.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
		var layers: Dictionary[HitZone, int] = {}
		foe.health = 100000.0
		var arm: bool = name_ == "arm"
		_open_zones(foe, layers, [Enums.BodyPart.ARM_L if arm else Enums.BodyPart.TORSO])
		if arm:
			_aim(1.15, _bone_at(sk, "upperarm_l").lerp(_bone_at(sk, "lowerarm_l"), 0.5) + _offset("arm-aim", 0.0, 0.0))
		else:
			_aim(1.15, foe.global_position + Vector3(0.0, 1.1, 0.0) + _offset("torso-aim", 0.0, -0.12))
		_step(40)
		_p.stamina.value = 100.0
		var blades: Array[PackedVector2Array] = []
		var sampled: int = -1
		var still: Image = null
		for tick: int in range(70):
			var down: Array[StringName] = [InputActions.ATTACK]
			var pressed: Array[StringName] = [InputActions.ATTACK]
			viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
			_step(1, PlayerCommand.make(Vector2.ZERO, down, pressed) if tick == 0 else null)
			var half: float = _p.combat.rig.sweep.box.size.y * 0.5 - _p.combat.feel.sweep_grow
			var seen: PackedVector3Array = BladePlane.blade(_p.camera, _p.combat.rig.viewmodel_params,
					_p.combat.rig.weapon_frame(), _p.combat.rig.sweep.centre.y - half, _p.combat.rig.sweep.centre.y + half)
			blades.append(PackedVector2Array([_p.camera.unproject_position(seen[0]), _p.camera.unproject_position(seen[1])]))
			var hit: bool = foe.health < 100000.0
			if hit and sampled < 0:
				sampled = tick
				viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
				await get_tree().physics_frame
				await RenderingServer.frame_post_draw
				still = viewport.get_texture().get_image()
			else:
				await get_tree().physics_frame
		if sampled < 0:
			fail("no hit on " + name_)
			return
		var exact: ExactBody = ExactBody.of(foe)
		print("[CAPTURE] gash %s sampled at tick %d, segment zone %s" % [name_, sampled, "arm" if arm else "torso"])
		still.convert(Image.FORMAT_RGB8)
		for tick: int in range(maxi(sampled - 6, 0), mini(sampled + 9, blades.size())):
			var shade: Color = Color(1.0, lerpf(1.0, 0.0, clampf(float(tick - sampled + 6) / 14.0, 0.0, 1.0)), 0.0)
			_draw_line(still, blades[tick][0], blades[tick][1], Color.WHITE if tick == sampled else shade, 3 if tick == sampled else 1)
			print("[CAPTURE]   tick %d blade %s -> %s" % [tick, blades[tick][0].round(), blades[tick][1].round()])
		var segment: int = DismemberRules.ARM_UP_L if arm else DismemberRules.TORSO
		var line: PackedVector3Array = ExactBody.bone_line(sk, segment)
		_draw_line(still, _p.camera.unproject_position(sk.global_transform * line[0]),
				_p.camera.unproject_position(sk.global_transform * line[1]), Color(0.2, 0.4, 1.0), 3)
		for i: int in range(1, exact.last_posed.size()):
			_draw_line(still, _p.camera.unproject_position(sk.global_transform * exact.last_posed[i - 1]),
					_p.camera.unproject_position(sk.global_transform * exact.last_posed[i]), Color.GREEN, 4)
		still.save_png(out_dir.path_join("gash_%s.png" % name_))
		foe.queue_free()
		await _frames(2)


func _draw_line(image: Image, from: Vector2, to: Vector2, colour: Color, width: int) -> void:
	var steps: int = maxi(ceili(from.distance_to(to)), 1)
	for i: int in range(steps + 1):
		var at: Vector2i = Vector2i(from.lerp(to, float(i) / float(steps)))
		var spot: Rect2i = Rect2i(at, Vector2i(width, width)).intersection(Rect2i(Vector2i.ZERO, image.get_size()))
		if spot.has_area():
			image.fill_rect(spot, colour)


# ------------------------------------------------------------------------------------------ part: clip
var _segments: PackedStringArray = PackedStringArray()
var _record: bool = false
var _segment_index: int = 0
var _frame: int = 0
var _tick: int = 0
var _orbit_centre: Vector3 = Vector3.ZERO
var _orbit_ticks: int = -1
var _yaw: float = 0.0
var _pitch: float = 0.0
var _follow_to: float = 0.0          # pitch the eyes drop to after a killing blow (0 = stay)
var _followed: ExactBody = null      # the eyes go after what leaves this body
var _slow: bool = false              # x0.4: a frame every tick, every fourth twice
var _look_spot: Vector3 = Vector3.ZERO   # the eyes go to this point (zero: no)
var _retreat_m: float = 0.0          # the player still steps back this far
var _fov: float = 0.0                # the eyes' angle now (0: the game's own)
var _fov_to: float = 0.0
var _pattern: String = ""            # weapons: the segment's frame file name (empty: the clip's)
var _hold_every: int = 2             # one frame every so many ticks, written out to keep 30 per second of game time
var _stills_every: int = 0           # > 0: framing stills only
var _motion_every: int = 2           # weapons: --motion


func _segment(name_: String) -> void:
	_segment_index += 1
	_frame = 0
	_tick = 0
	_record = _segments.is_empty() or _segments.has(name_)
	print("[CAPTURE] segment ", name_, " record=", _record)


## `ticks` game ticks with the player stepped by hand; while recording every second one is rendered and saved.
func _play(ticks: int, held: bool = false, press: bool = false) -> void:
	for i: int in range(ticks):
		var cmd: PlayerCommand = null
		if held or press:
			var down: Array[StringName] = [InputActions.ATTACK]
			var pressed: Array[StringName] = []
			if press and i == 0:
				pressed.append(InputActions.ATTACK)
			cmd = PlayerCommand.make(Vector2.ZERO, down, pressed)
		_tick += 1
		var slow_every: int = 2 if _hold_every > 2 else 1
		var every: int = _stills_every if _stills_every > 0 else (slow_every if _slow else _hold_every)
		var shoot: bool = _record and _tick % every == 0
		if _orbit_ticks >= 0:
			_orbit(float(_orbit_ticks))
			_orbit_ticks += 1
		var part: Node3D = _followed.last_piece if _followed != null else null
		if _retreat_m > 0.0 and part != null:
			_p.global_position.z += 0.014
			_retreat_m -= 0.014
		var spot: Vector3 = _look_spot
		if part != null and is_instance_valid(part):
			spot = part.global_position
		if spot != Vector3.ZERO and not held:
			var v: Vector3 = spot - _p.camera.global_position
			_yaw = lerp_angle(_yaw, atan2(-v.x, -v.z), 0.09)
			_pitch = lerpf(_pitch, clampf(atan2(v.y, Vector2(v.x, v.z).length()), -1.25, 0.3), 0.09)
			_p.set_look(_yaw, _pitch)
		elif _follow_to != 0.0 and not held:
			_pitch = move_toward(_pitch, _follow_to, 0.008)
			_p.set_look(_yaw, _pitch)
		var own_fov: float = _p.camera.fov
		_step(1, cmd)
		# a slice on its way is applied now: unrendered ticks run faster than the worker, rendered ones far slower
		for actor: Node in get_tree().get_nodes_in_group(&"combat_actor"):
			var cutting: ExactBody = actor.get_node_or_null(ExactBody.NAME) as ExactBody
			if cutting != null:
				cutting.flush()
		if _fov_to > 0.0:
			_fov = move_toward(_fov if _fov > 0.0 else own_fov, _fov_to, 1.2)
			_p.camera.fov = _fov
		viewport.render_target_update_mode = SubViewport.UPDATE_ONCE if shoot else SubViewport.UPDATE_DISABLED
		await get_tree().physics_frame
		if shoot:
			await RenderingServer.frame_post_draw
			var debug: String = arg("hide", "")          # debugging: leave out the parted body's lower or upper half
			if not debug.is_empty():
				for actor: Node in get_tree().get_nodes_in_group(&"combat_actor"):
					var cut_body: ExactBody = actor.get_node_or_null(ExactBody.NAME) as ExactBody
					if cut_body != null and cut_body.last_piece != null and cut_body.last_piece.has_meta(&"ragdoll"):
						if debug == "lower":
							(actor as CombatActor).model_root.visible = false
						else:
							cut_body.last_piece.visible = false
			var image: Image = viewport.get_texture().get_image()
			var copies: int = 2 if _slow and _tick % 4 == 0 else 1
			if _slow and every == 2:
				copies = 2 if _tick % 4 == 0 else 3
			if not _slow and _stills_every == 0:
				copies = maxi(floori(float(_hold_every) / 2.0), 1)
			for c: int in range(copies):
				_frame += 1
				var file: String = "f%d%04d.jpg" % [_segment_index, _frame] if _pattern.is_empty() else _pattern % _frame
				image.save_jpg(out_dir.path_join(file), 0.93)


func _light_blow(after_ticks: int) -> void:
	_p.stamina.value = 100.0
	_p.stamina.winded_left = 0.0
	await _play(1, false, true)
	await _play(after_ticks)


func _heavy_blow(after_ticks: int) -> void:
	_p.stamina.value = 100.0
	_p.stamina.winded_left = 0.0
	await _play(34, true, true)
	await _play(after_ticks)


## Only the zones of `parts` can be struck (empty: all of them).
func _open_zones(foe: CombatActor, layers: Dictionary[HitZone, int], parts: Array[Enums.BodyPart]) -> void:
	for z: HitZone in foe.zones:
		if not layers.has(z):
			layers[z] = z.collision_layer
		z.collision_layer = layers[z] if parts.is_empty() or parts.has(z.part) else 0


func _aim(from_dist: float, target: Vector3) -> void:
	_p.global_position = Vector3(target.x, _spawn.y, target.z + from_dist)
	_p.set_look(0.0, 0.0)
	var eye: Vector3 = _p.camera.global_position
	var to: Vector3 = target - eye
	_yaw = atan2(-to.x, -to.z)
	_pitch = atan2(to.y, Vector2(to.x, to.z).length())
	_follow_to = 0.0
	_p.set_look(_yaw, _pitch)
	_p.camera.make_current()


## "x,y" metres added to an aim point, from the command line (for tuning which part a blow strikes).
func _offset(key: String, x: float, y: float) -> Vector3:
	var parts: PackedStringArray = arg(key, "%f,%f" % [x, y]).split(",")
	return Vector3(parts[0].to_float(), parts[1].to_float(), 0.0)


func _bone_at(sk: Skeleton3D, bone: String) -> Vector3:
	return sk.global_transform * sk.get_bone_global_pose(sk.find_bone(bone)).origin


func _foe(at: Vector3) -> CombatActor:
	var foe: CombatActor = YardFights.spawn_one(_arena, BRIGAND, at, at + Vector3(0.0, 0.0, 5.0), 0)
	await _frames(20)
	foe.set_physics_process(false)
	return foe


func _state(label: String, foe: CombatActor) -> void:
	var exact: ExactBody = foe.get_node_or_null(ExactBody.NAME) as ExactBody
	var cutter: Dismemberment = foe.get_node("Dismemberment") as Dismemberment
	print("[CAPTURE] %s: health=%.1f wounds=%d severed=%d piece=%s" % [label, foe.health,
			exact.wounds.count() if exact != null else 0, cutter.severed_mask, str(exact != null and exact.last_piece != null)])
	if exact != null and exact.last_wound != null:
		var points: PackedVector3Array = exact.last_wound.points
		print("[CAPTURE] %s: last gash from %s to %s (rest)" % [label, points[0], points[points.size() - 1]])


func _clip() -> void:
	var wanted: String = arg("segments", "")
	if not wanted.is_empty():
		_segments = wanted.split(",")
	viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	camera.current = false
	var at: Vector3 = _spawn + Vector3(0.0, 0.0, -1.5)
	var foe: CombatActor = await _foe(at)
	var sk: Skeleton3D = foe.skeleton
	var layers: Dictionary[HitZone, int] = {}
	foe.health = 100000.0
	_aim(1.15, foe.global_position + Vector3(0.0, 1.1, 0.0) + _offset("torso-aim", 0.0, -0.12))
	await _play(30)

	# 1: a light cut across the chest, then closer to read the wound
	_segment("torso")
	_open_zones(foe, layers, [Enums.BodyPart.TORSO])
	await _play(6)
	await _light_blow(40)
	_state("torso", foe)
	var exact: ExactBody = ExactBody.of(foe)
	var middle: Vector3 = sk.global_transform * exact.last_posed[floori(float(exact.last_posed.size()) / 2.0)]
	var usual_fov: float = _p.camera.fov
	_fov_to = usual_fov * 0.55                        # lean in to read it
	await _move(24, Vector3(middle.x + 0.05, _spawn.y, middle.z + 0.85), middle)
	await _play(60)

	# 2: the arm
	_segment("arm")
	_fov_to = 0.0
	_fov = 0.0
	_p.camera.fov = usual_fov
	_open_zones(foe, layers, [Enums.BodyPart.ARM_L])
	_aim(1.15, _bone_at(sk, "upperarm_l").lerp(_bone_at(sk, "lowerarm_l"), 0.5) + _offset("arm-aim", 0.0, 0.0))
	await _play(10)
	await _light_blow(36)
	var arm_wound: Vector3 = sk.global_transform * exact.last_posed[floori(float(exact.last_posed.size()) / 2.0)]
	_fov_to = usual_fov * 0.6
	await _move(18, Vector3(arm_wound.x, _spawn.y, arm_wound.z + 0.9), arm_wound)
	await _play(36)
	_state("arm", foe)

	# 3: the heavy kill outside Ire; the eyes go with what leaves the body
	_segment("kill")
	_fov_to = 0.0
	_fov = 0.0
	_p.camera.fov = usual_fov
	_open_zones(foe, layers, [Enums.BodyPart.HEAD])
	_aim(1.2, _bone_at(sk, "neck_01") + _offset("neck-aim", 0.0, 0.05))
	foe.health = 1.0
	await _play(8)
	_followed = exact                               # nothing to follow until the slice is applied
	_retreat_m = 0.8
	await _heavy_blow(110)
	_followed = null
	_state("kill", foe)

	# 4: in Ire, a fresh brigand turned a little so that the shield arm is out of the way, and without his torch
	_segment("ire")
	_record = false
	var second: CombatActor = await _foe(at + Vector3(1.6, 0.0, -0.1))
	second.rotation.y = PI + arg("turn", "0.2").to_float()      # (he had turned to where the player stood)
	for node_name: String in ["TorchMount"]:
		var mount: Node = second.skeleton.get_node_or_null(node_name)
		if mount != null:
			mount.free()
	await _frames(4)
	var layers2: Dictionary[HitZone, int] = {}
	_open_zones(second, layers2, [Enums.BodyPart.TORSO])
	second.health = 1.0
	_aim(1.3, _bone_at(second.skeleton, "spine_02") + _offset("ire-aim", 0.0, -0.05))
	_p.wounds._set_points(5)
	_p.wounds.note_combat()
	await _play(2)
	await _cede()
	_record = _segments.is_empty() or _segments.has("ire")
	_tick = 0
	await _play(16)
	_slow = true                                     # x0.4 while the blade goes through and he comes apart
	_fov_to = usual_fov * 0.8
	await _heavy_blow(1)
	_look_spot = second.global_position + Vector3(0.0, 0.65, 0.3)
	await _play(54)
	_slow = false
	await _play(48)
	_state("ire", second)

	_segment("orbit")
	_record = false
	_look_spot = Vector3.ZERO
	var spots: Array[Vector3] = [exact.last_piece.global_position]
	for fallen: CombatActor in [foe, second]:
		spots.append(fallen.ragdoll.bones[0].global_position if fallen.ragdoll != null else fallen.global_position)
	var upper: ActorRagdoll = ExactBody.of(second).last_piece.get_meta(&"ragdoll")
	spots.append(upper.bones[0].global_position)
	var low: Vector3 = spots[0]
	var high: Vector3 = spots[0]
	for spot: Vector3 in spots:
		low = low.min(spot)
		high = high.max(spot)
	_orbit_centre = (low + high) * 0.5
	camera.make_current()
	for node: Node in _p.find_children("*", "GeometryInstance3D", true, false):
		(node as GeometryInstance3D).visible = false          # the player's own arms and lantern, not the lantern's light
	_orbit_ticks = 0
	await _play(1)
	_record = _segments.is_empty() or _segments.has("orbit")
	await _play(150)


## The player walks to `to` over `ticks`, eyes going to `look`.
func _move(ticks: int, to: Vector3, look: Vector3) -> void:
	var from: Vector3 = _p.global_position
	var eye_height: float = _p.camera.global_position.y - from.y
	var v: Vector3 = look - (to + Vector3(0.0, eye_height, 0.0))
	var yaw: float = atan2(-v.x, -v.z)
	var pitch: float = atan2(v.y, Vector2(v.x, v.z).length())
	var yaw0: float = _yaw
	var pitch0: float = _pitch
	for i: int in range(ticks):
		var k: float = smoothstep(0.0, 1.0, float(i + 1) / float(ticks))
		_p.global_position = from.lerp(to, k)
		_yaw = lerp_angle(yaw0, yaw, k)
		_pitch = lerpf(pitch0, pitch, k)
		_p.set_look(_yaw, _pitch)
		await _play(1)


func _cede() -> void:
	var down: Array[StringName] = [InputActions.CEDE]
	for i: int in range(30):
		_step(1, PlayerCommand.make(Vector2.ZERO, down, [] as Array[StringName]))
		await get_tree().physics_frame
	_step(1)


## A quarter turn round the two fallen, looking down.
func _orbit(tick: float) -> void:
	var angle: float = lerpf(-0.75, 0.75, tick / 150.0)
	var from: Vector3 = _orbit_centre + Vector3(sin(angle) * 2.2, 1.5, cos(angle) * 2.2)
	point_camera(from, _orbit_centre, 55.0)


# ------------------------------------------------------------------------------------------ part: weapons
const KNIFE_SLOT: int = 0
const FORK_SLOT: int = 1
const CLUB_SLOT: int = 2
const AXE_SLOT: int = 3
const BOW_SLOT: int = 5
const THROWN_SLOT: int = 7

var _label: Label
var _foe_now: CombatActor = null


func _weapons() -> void:
	_stills_every = arg("every", "0").to_int()
	_motion_every = maxi(arg("motion", "2").to_int(), 2)
	camera.current = false
	var layer: CanvasLayer = CanvasLayer.new()
	viewport.add_child(layer)
	_label = Label.new()
	_label.position = Vector2(12.0, 8.0)
	_label.add_theme_font_size_override("font_size", maxi(floori(float(size.y) / 20.0), 14))
	_label.add_theme_color_override("font_color", Color(0.95, 0.92, 0.85))
	_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_label.add_theme_constant_override("outline_size", 5)
	layer.add_child(_label)
	viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	for n: String in arg("segments", "1,2,3,4,5,6,7,8,9,10").split(",", false):
		match n.to_int():
			1:
				await _knife()
			2:
				await _melee(2, "Pitchfork - stab", &"en_watchman", 0, FORK_SLOT, 21.5, Enums.BodyPart.TORSO, "spine_02", 1.55)
			3:
				await _melee(3, "Club - blow", &"en_penitent", 0, CLUB_SLOT, 16.0, Enums.BodyPart.TORSO, "spine_02", 1.0)
			4:
				await _melee(4, "Hand axe - into the arm", StringName(arg("arm-id", "en_revived")), arg("arm-variant", "0").to_int(), AXE_SLOT, 11.0,
						Enums.BodyPart.ARM_L, "arm", arg("arm-dist", "1.05").to_float())
			5:
				await _melee(5, "Arming sword - across the chest", &"en_revived", 0, SWORD_SLOT, 23.0, Enums.BodyPart.TORSO, "spine_02", 1.15)
			6:
				await _shot(6, "Bow", &"en_villager", 1, BOW_SLOT, 14.0)
			7:
				await _shot(7, "Throwing knife", &"en_villager", 4, THROWN_SLOT, 13.0)
			8:
				await _kill()
			9:
				await _ire()
			10:
				await _bleeding()


## A fresh enemy of `id` at sword distance and beyond, the player before them with the weapon of `slot`.
func _stage(number: int, text: String, id: StringName, variant: int, slot: int, at_hour: float, distance: float) -> CombatActor:
	_record = false
	_slow = false
	_hold_every = _motion_every
	_fov_to = 0.0
	_fov = 0.0
	_look_spot = Vector3.ZERO
	_followed = null
	_follow_to = 0.0
	_retreat_m = 0.0
	_step(180)                                      # the last swing ends, so that the hands can change weapon
	if _foe_now != null and is_instance_valid(_foe_now):
		for node: Node in get_tree().get_nodes_in_group(&"combat_actor"):
			if node != _p:
				node.queue_free()
	ProjectilePool.reset()
	DismemberGuard.clear()
	await _frames(4)
	var at: Vector3 = _spawn + Vector3(float(number % 4) * 2.4 - 3.6, 0.0, -1.5 - float(number % 3) * 0.8)
	apply_hour(at_hour)
	_p.set_lantern_lit(at_hour >= 17.0 or at_hour < 6.0)
	_p.global_position = at + Vector3(0.0, 0.0, distance)
	_p.set_look(0.0, -0.1)
	_p.combat.equip_slot(slot)
	_step(60)
	var foe: CombatActor = YardFights.spawn_one(_arena, id, at, at + Vector3(0.0, 0.0, 5.0), variant)
	await _frames(20)
	foe.set_physics_process(false)
	var mount: Node = foe.skeleton.get_node_or_null("TorchMount")
	if mount != null:
		mount.free()
	foe.health = 1000.0
	_foe_now = foe
	_segment_index = number
	_frame = 0
	_tick = 0
	_pattern = "s%02d" % number + "_%04d.jpg"
	_label.text = text
	print("[CAPTURE] segment ", number, " ", text, " ", id)
	return foe


func _spot_of(foe: CombatActor, where: String) -> Vector3:
	if where == "arm":
		return _bone_at(foe.skeleton, "upperarm_l").lerp(_bone_at(foe.skeleton, "lowerarm_l"), 0.5)
	return _bone_at(foe.skeleton, where)


## The middle of the last wound where the body holds it now (world); `fallback` without one.
func _wound_at(foe: CombatActor, fallback: Vector3) -> Vector3:
	var exact: ExactBody = foe.get_node_or_null(ExactBody.NAME) as ExactBody
	if exact == null or exact.last_wound == null:
		return fallback
	var rest: Vector3 = exact.last_wound.points[floori(float(exact.last_wound.points.size()) / 2.0)]
	var cutter: Dismemberment = foe.get_node("Dismemberment") as Dismemberment
	var src: MeshSlicer.Source = MeshSlicer.read(cutter.body_mesh().mesh as ArrayMesh)
	var posed: PackedVector3Array = MeshSlicer.skin(src, ExactBody.pose_of(cutter.skeleton(), cutter.segment_map()))
	var best: int = 0
	for v: int in range(src.verts.size()):
		if src.verts[v].distance_squared_to(rest) < src.verts[best].distance_squared_to(rest):
			best = v
	return cutter.skeleton().global_transform * posed[best]


func _report(label: String, foe: CombatActor) -> void:
	_state(label, foe)
	var exact: ExactBody = foe.get_node_or_null(ExactBody.NAME) as ExactBody
	if exact != null:
		for w: ExactWound in exact.wounds.wounds():
			print("[CAPTURE] %s: wound kind %d points %d half %.3f depth %.2f" % [label, w.kind, w.points.size(),
					w.half_width_m, w.depth])


## The player's own arms, weapon and lantern out of the picture (the lantern's light stays).
func _hide_hands() -> Array[Node]:
	var hidden: Array[Node] = []
	for node: Node in _p.find_children("*", "GeometryInstance3D", true, false):
		if (node as GeometryInstance3D).visible:
			(node as GeometryInstance3D).visible = false
			hidden.append(node)
	return hidden


func _show(hidden: Array[Node]) -> void:
	for node: Node in hidden:
		if is_instance_valid(node):
			(node as GeometryInstance3D).visible = true


## Toward the last wound, leaning in, then a still look.
func _study(foe: CombatActor, away: float, zoom: float, walk_ticks: int, hold_ticks: int) -> void:
	var at: Vector3 = _wound_at(foe, foe.global_position + Vector3(0.0, 1.2, 0.0))
	_fov_to = _p.camera.fov * zoom
	var hidden: Array[Node] = _hide_hands()
	await _move(walk_ticks, Vector3(at.x + 0.08, _spawn.y, at.z + away), at)
	_hold_every = 12
	await _play(hold_ticks)
	_hold_every = _motion_every
	_show(hidden)
	_p.camera.fov = _p.camera.fov / zoom
	_fov_to = 0.0
	_fov = 0.0


func _melee(number: int, text: String, id: StringName, variant: int, slot: int, at_hour: float, part: Enums.BodyPart,
		where: String, distance: float) -> void:
	var foe: CombatActor = await _stage(number, text, id, variant, slot, at_hour, distance)
	var layers: Dictionary[HitZone, int] = {}
	_open_zones(foe, layers, [part])
	_aim(distance, _spot_of(foe, where))
	await _play(6)
	_record = true
	await _play(14)
	await _light_blow(36)
	_report(text, foe)
	await _study(foe, 0.8, 0.55, 30, 54)


func _knife() -> void:
	var foe: CombatActor = await _stage(1, "Knife - slash", &"en_villager", 0, KNIFE_SLOT, 10.0, 0.82)
	var layers: Dictionary[HitZone, int] = {}
	_open_zones(foe, layers, [Enums.BodyPart.TORSO])
	_aim(0.82, _bone_at(foe.skeleton, "spine_02"))
	await _play(6)
	var exact: ExactBody = ExactBody.of(foe)
	_record = true
	await _play(10)
	# the chain's cuts, one after the other, until a gash (not only the point's puncture) is on him
	for i: int in range(3):
		await _light_blow(14)
		if exact.last_wound != null and exact.last_wound.kind == ExactWound.Kind.GASH:
			break
	await _play(10)
	_report("knife", foe)
	await _study(foe, 0.72, 0.55, 26, 48)


func _shot(number: int, text: String, id: StringName, variant: int, slot: int, at_hour: float) -> void:
	var foe: CombatActor = await _stage(number, text, id, variant, slot, at_hour, 3.6)
	var layers: Dictionary[HitZone, int] = {}
	_open_zones(foe, layers, [Enums.BodyPart.TORSO])
	_aim(3.6, _bone_at(foe.skeleton, "spine_03") + Vector3(0.0, 0.02, 0.0))
	await _play(10)
	var aim: Array[StringName] = [InputActions.BLOCK]
	var both: Array[StringName] = [InputActions.BLOCK, InputActions.ATTACK]
	var none: Array[StringName] = []
	_record = true
	for i: int in range(30):
		await _cmd(aim, aim if i == 0 else none)
	await _cmd(both, [InputActions.ATTACK] as Array[StringName])
	for i: int in range(80 if slot == BOW_SLOT else 30):
		if foe.hits_taken > 0:
			break
		await _cmd(both, none)
	for i: int in range(20):
		await _cmd(aim if foe.hits_taken == 0 else none, none)
	if foe.hits_taken == 0:
		await _play(30)
	_report(text, foe)
	print("[CAPTURE] %s hits %d stuck %d" % [text, foe.hits_taken, ProjectilePool.ensure(foe).stuck_list().size()])
	await _study(foe, 0.95, 0.55, 40, 48)


## One tick of the player with these buttons, rendered as _play would.
func _cmd(held: Array[StringName], pressed: Array[StringName]) -> void:
	_tick += 1
	_step(1, PlayerCommand.make(Vector2.ZERO, held, pressed))
	var every: int = _stills_every if _stills_every > 0 else _motion_every
	var shoot: bool = _record and _tick % every == 0
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE if shoot else SubViewport.UPDATE_DISABLED
	await get_tree().physics_frame
	if shoot:
		await RenderingServer.frame_post_draw
		var image: Image = viewport.get_texture().get_image()
		for c: int in range(1 if _stills_every > 0 else floori(float(_motion_every) / 2.0)):
			_frame += 1
			image.save_jpg(out_dir.path_join(_pattern % _frame), 0.93)


## The hand axe's killing blow outside Ire.
func _kill() -> void:
	var foe: CombatActor = await _stage(8, "Hand axe - killing blow (no Ire)", &"en_villager", 2, AXE_SLOT, 12.0, 1.1)
	var layers: Dictionary[HitZone, int] = {}
	var arm: bool = arg("kill", "arm") == "arm"
	_open_zones(foe, layers, [Enums.BodyPart.ARM_L if arm else Enums.BodyPart.HEAD])
	_aim(1.1, _spot_of(foe, "arm" if arm else "neck_01"))
	foe.health = 1.0
	await _play(6)
	var exact: ExactBody = ExactBody.of(foe)
	_record = true
	await _play(12)
	_followed = exact
	_retreat_m = 0.7
	await _heavy_blow(84)
	_followed = null
	_report("kill", foe)
	var part: Node3D = exact.last_piece
	if part != null and is_instance_valid(part):
		var at: Vector3 = part.global_position
		_fov_to = _p.camera.fov * 0.6
		await _move(30, Vector3(at.x + 0.2, _spawn.y, at.z + 1.0), at)
		_hold_every = 12
		await _play(48)


## In Ire the sword parts the trunk: from the eyes, then from the side.
func _ire() -> void:
	var foe: CombatActor = await _stage(9, "Arming sword in Ire", &"en_brigand", 0, SWORD_SLOT, 12.0, 1.3)
	foe.rotation.y = PI + arg("turn", "0.2").to_float()
	await _frames(4)
	var layers: Dictionary[HitZone, int] = {}
	_open_zones(foe, layers, [Enums.BodyPart.TORSO])
	foe.health = 1.0
	_aim(1.3, _bone_at(foe.skeleton, "spine_02") + Vector3(0.0, -0.05, 0.0))
	_p.wounds._set_points(5)
	_p.wounds.note_combat()
	await _play(2)
	await _cede()
	var usual_fov: float = _p.camera.fov
	_record = true
	await _play(14)
	_slow = true
	await _heavy_blow(1)
	_look_spot = foe.global_position + Vector3(0.0, 0.65, 0.3)
	await _play(40)
	_slow = false
	await _play(30)
	_report("ire", foe)
	_look_spot = Vector3.ZERO
	# from the side
	_record = false
	var spots: Array[Vector3] = []
	spots.append(foe.ragdoll.bones[0].global_position if foe.ragdoll != null else foe.global_position)
	var exact: ExactBody = ExactBody.of(foe)
	if exact.last_piece != null and exact.last_piece.has_meta(&"ragdoll"):
		var upper: ActorRagdoll = exact.last_piece.get_meta(&"ragdoll")
		spots.append(upper.bones[0].global_position)
	var centre: Vector3 = spots[0]
	for spot: Vector3 in spots:
		centre = centre.lerp(spot, 0.5)
	camera.make_current()
	var hidden: Array[Node] = _hide_hands()
	_label.text = "Arming sword in Ire - from the side"
	_record = true
	_hold_every = 8
	for i: int in range(12):
		var angle: float = lerpf(-1.7, -0.7, float(i) / 11.0)
		point_camera(centre + Vector3(sin(angle) * 1.25, 0.8, cos(angle) * 1.25), centre, 50.0)
		await _play(8)
	_record = false
	_show(hidden)
	camera.current = false
	_p.camera.make_current()
	_p.camera.fov = usual_fov


## Three sword cuts on bare skin, the runs and drips, then a light killing blow, the fall and the pool.
func _bleeding() -> void:
	var foe: CombatActor = await _stage(10, "Bleeding", &"en_penitent", 0, SWORD_SLOT, 9.0, 1.15)
	var layers: Dictionary[HitZone, int] = {}
	_open_zones(foe, layers, [Enums.BodyPart.TORSO])
	_aim(1.15, _bone_at(foe.skeleton, "spine_02"))
	await _play(6)
	await _light_blow(30)
	_aim(1.15, _bone_at(foe.skeleton, "spine_03"))
	await _light_blow(30)
	_report("bleed", foe)
	_aim(0.9, _bone_at(foe.skeleton, "spine_01") + Vector3(0.0, 0.05, 0.0))
	await _play(30)
	_record = true
	_hold_every = 12
	await _play(108)                                # bleeding on his feet
	_hold_every = _motion_every
	_aim(1.15, _bone_at(foe.skeleton, "spine_02"))
	foe.health = 1.0
	await _light_blow(30)
	_report("bleed-dead", foe)
	var body_at: Vector3 = foe.ragdoll.bones[0].global_position if foe.ragdoll != null else foe.global_position
	_record = false
	await _play(30)
	body_at = foe.ragdoll.bones[0].global_position if foe.ragdoll != null else body_at
	_record = true
	_fov_to = 0.0
	await _move(30, Vector3(body_at.x + 0.2, _spawn.y, body_at.z + 0.9), body_at)
	_hold_every = 12
	await _play(144)
	_hold_every = _motion_every
	print("[CAPTURE] drips %d pools_fed %s" % [ExactBody.of(foe).drips, str(ExactBody.of(foe).pools_fed)])


# ------------------------------------------------------------------------------------------ hand-placed wounds
func _hand_wounds(exact: ExactWounds, body: MeshInstance3D) -> void:
	var front: Vector3 = Vector3(0.0, 0.0, -1.0)
	# a slash from the left shoulder down across the chest
	var line: Array[Vector2] = []
	for i: int in range(8):
		var t: float = float(i) / 7.0
		line.append(Vector2(lerpf(0.13, -0.11, t), lerpf(1.40, 1.20, t) + sin(t * PI) * 0.015))
	exact.add(_wound(body, line, front, 0.014, 0.65))
	# to the bone across the upper arm (the rest pose holds the arms out along x)
	line = [Vector2(0.325, 1.482), Vector2(0.338, 1.465), Vector2(0.348, 1.447), Vector2(0.356, 1.428), Vector2(0.362, 1.408)]
	exact.add(_wound(body, line, front, 0.013, 1.0))
	# a stab in the belly
	line = [Vector2(-0.045, 1.085), Vector2(-0.022, 1.097)]
	exact.add(_wound(body, line, front, 0.009, 0.8))


func _wound(body: MeshInstance3D, line: Array[Vector2], dir: Vector3, half_width: float, depth: float) -> ExactWound:
	return ExactCutProbe.wound(body, body.mesh.surface_get_arrays(0), PackedVector2Array(line), dir, half_width, depth,
			arg("age", "25").to_float())
