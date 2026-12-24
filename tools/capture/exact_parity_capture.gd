extends "res://tools/capture/exact_cut_capture.gd"
## Exact cuts after a merge, on the brigand, watchman and villager bodies (needs a renderer):
## --part=parity (default): each unwounded body with master_skin twice and then with exact_skin, at noon and at 23:00 under
##   the lantern; <name>_off.png, _on.png, _diff.png (differences x20) and a line with the counts. The first pair is the noise.
## --part=cuts: each body after one light sword cut across the chest, and again with the right arm off, noon and night.
## --part=revived: the Revived at night out of the lantern's light (the pale hand): unwounded off and on, wounded, arm off.
## --only=0,3 takes those bodies of BODIES. --hours=12,23.

const BODIES: Array[Array] = [[&"en_brigand", 0], [&"en_brigand", 1], [&"en_brigand", 2], [&"en_watchman", 0],
		[&"en_villager", 0], [&"en_villager", 1], [&"en_villager", 2], [&"en_villager", 3], [&"en_villager", 4]]


var _energy: Dictionary = {}


func _run_shots() -> void:
	ExactCuts.enabled = true
	Settings.film_grain = 0                              # the grain changes every frame; a tool run saves nothing
	viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	var part: String = arg("part", "parity")
	if part == "revived":
		await _revived()
		return
	var only: PackedStringArray = arg("only", "0,1,2,3,4,5,6,7,8").split(",")
	for hour_text: String in arg("hours", "12,23").split(","):
		for i: int in range(BODIES.size()):
			if not only.has(str(i)):
				continue
			apply_hour(hour_text.to_float())
			var id: StringName = BODIES[i][0]
			var variant: int = BODIES[i][1]
			var label: String = "%s_%d_h%s" % [id, variant, hour_text]
			if part == "parity":
				await _parity(id, variant, label)
			else:
				await _cuts(id, variant, label)


func _body_at(id: StringName, variant: int, at: Vector3) -> CombatActor:
	var foe: CombatActor = YardFights.spawn_one(_arena, id, at, at + Vector3(0.0, 0.0, 5.0), variant)
	await _frames(20)
	foe.set_physics_process(false)
	if foe.is_rising():
		foe._finish_rise()
		await _frames(30)
	foe.process_mode = Node.PROCESS_MODE_DISABLED
	return foe


func _still_flames() -> void:
	for node: Node in world_root.find_children("*", "OmniLight3D", true, false):
		var flame: HeldFlame = node as HeldFlame
		if flame != null:
			flame.set_process(false)
			flame.light_energy = flame.base_energy
	for node: Node in world_root.find_children("*", "OmniLight3D", true, false):
		var lamp: OmniLight3D = node as OmniLight3D
		if not _energy.has(lamp):
			_energy[lamp] = lamp.light_energy
		lamp.set_process(false)
		lamp.light_energy = _energy[lamp]


func _grab(file: String) -> Image:
	_still_flames()
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	for i: int in range(2):
		await RenderingServer.frame_post_draw
	viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	var image: Image = viewport.get_texture().get_image()
	image.convert(Image.FORMAT_RGB8)
	if not file.is_empty():
		image.save_png(out_dir.path_join(file + ".png"))
	return image


## [pixels that differ by more than 2 steps, the largest difference in steps, the picture of the differences x20].
func _diff(a: Image, b: Image) -> Array:
	var x: PackedByteArray = a.get_data()
	var y: PackedByteArray = b.get_data()
	var out: PackedByteArray = PackedByteArray()
	out.resize(x.size())
	var count: int = 0
	var most: int = 0
	for p: int in range(0, x.size(), 3):
		var d: int = maxi(absi(x[p] - y[p]), maxi(absi(x[p + 1] - y[p + 1]), absi(x[p + 2] - y[p + 2])))
		most = maxi(most, d)
		count += 1 if d > 2 else 0
		for c: int in range(3):
			out[p + c] = mini(d * 20, 255)
	return [count, most, Image.create_from_data(a.get_width(), a.get_height(), false, Image.FORMAT_RGB8, out)]


func _parity(id: StringName, variant: int, label: String) -> void:
	var foe: CombatActor = await _body_at(id, variant, _spawn + Vector3(0.0, 0.0, -1.5))
	await _view(1.5, foe.global_position + Vector3(0.0, 1.15, 0.0), 58.0)
	await _frames(3)
	await _grab("")
	var off: Image = await _grab(label + "_off")
	await _frames(40)                                    # the same wait as below: what moves by itself shows as noise
	var again: Image = await _grab("")
	var exact: ExactBody = ExactBody.of(foe)
	await _frames(40)                                    # the warm-up specks go
	var on: Image = await _grab(label + "_on")
	var noise: Array = _diff(off, again)
	var changed: Array = _diff(off, on)
	var picture: Image = changed[2]
	picture.save_png(out_dir.path_join(label + "_diff.png"))
	var near: Array = _diff(again, on)
	print("[CAPTURE] parity %s: exact=%s noise %d px (max %d), on/off %d px (max %d), on against the second off %d px (max %d)" % [
			label, exact != null, noise[0], noise[1], changed[0], changed[1], near[0], near[1]])
	foe.free()
	await _frames(2)


func _cuts(id: StringName, variant: int, label: String) -> void:
	var foe: CombatActor = await _body_at(id, variant, _spawn + Vector3(0.0, 0.0, -1.5))
	await _view(1.5, foe.global_position + Vector3(0.0, 1.15, 0.0), 58.0)
	var exact: ExactBody = ExactBody.of(foe)
	var front: Vector3 = foe.forward()
	var side: Vector3 = front.cross(Vector3.UP).normalized()
	var trunk: PackedVector3Array = ExactCutProbe.line(foe.skeleton, DismemberRules.TORSO)
	var chest: Vector3 = trunk[0].lerp(trunk[1], 0.6)
	var flat: Vector3 = (side - Vector3.UP * 0.45).normalized()
	var cut_ok: bool = ExactCutProbe.cut(exact, chest + front * 1.25 + Vector3(0.0, 0.3, 0.0), chest,
			front.cross(flat).normalized(), flat, Enums.BodyPart.TORSO)
	exact.wounds.tick(0.0)
	await _frames(40)
	await _grab(label + "_cut")
	ExactCutProbe.sever_right_arm(foe, exact, _p.camera.global_position)
	exact.flush()
	foe.process_mode = Node.PROCESS_MODE_INHERIT
	foe.set_physics_process(false)
	await _frames(45)
	await _grab(label + "_arm")
	print("[CAPTURE] cuts %s: cut %s, slice %s" % [label, cut_ok, exact.last_result != null and exact.last_result.ok])
	DismemberGuard.clear()
	foe.free()
	await _frames(2)


func _revived() -> void:
	apply_hour(23.0)
	_p.set_lantern_lit(false)
	var at: Vector3 = _spawn + Vector3(0.0, 0.0, -5.0)
	var foe: CombatActor = await _body_at(&"en_revived", 0, at)
	await _view(5.0, foe.global_position + Vector3(0.0, 1.0, 0.0), 30.0)
	_p.set_lantern_lit(false)
	await _frames(30)
	var pale: PaleDetail = foe.get_node_or_null(NodePath(PaleDetail.NODE_NAME)) as PaleDetail
	pale.refresh(INF)
	var off: Image = await _grab("revived_off")
	var exact: ExactBody = ExactBody.of(foe)
	await _frames(40)
	pale.refresh(INF)
	var on: Image = await _grab("revived_on")
	var changed: Array = _diff(off, on)
	print("[CAPTURE] revived: pale level %.2f worn %s, on/off %d px (max %d)" % [pale.level, pale.worn(), changed[0], changed[1]])
	var front: Vector3 = foe.forward()
	var bone: PackedVector3Array = ExactCutProbe.line(foe.skeleton, DismemberRules.ARM_LO_R)
	var hand: Vector3 = bone[0].lerp(bone[1], 0.8)
	var axis: Vector3 = (bone[1] - bone[0]).normalized()
	var ok: bool = ExactCutProbe.cut(exact, hand + front * 1.2 + Vector3(0.0, 0.2, 0.0), hand, axis,
			axis.cross(front).normalized(), Enums.BodyPart.ARM_R)
	exact.wounds.tick(0.0)
	await _frames(5)
	await _grab("revived_wounded")
	ExactCutProbe.sever_right_arm(foe, exact, _p.camera.global_position)
	exact.flush()
	foe.process_mode = Node.PROCESS_MODE_INHERIT
	foe.set_physics_process(false)
	await _frames(60)
	pale.refresh(INF)
	await _grab("revived_arm")
	print("[CAPTURE] revived: wound %s, slice %s, overlay on piece %s" % [ok,
			exact.last_result != null and exact.last_result.ok, _overlay_on(exact.last_piece)])


func _overlay_on(piece: Node) -> bool:
	if piece == null:
		return false
	for node: Node in piece.find_children("*", "MeshInstance3D", true, false):
		if (node as MeshInstance3D).material_overlay != null:
			return true
	return false
