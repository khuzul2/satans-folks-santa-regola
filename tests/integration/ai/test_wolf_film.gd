extends AiTestBase
## The film-quality wolf (tools/forge/beasts): its jaw and lips are blend shapes that the clips move, so it has to open its mouth when
## it bites and close it again, and its body keeps the skeleton that the hit zones hang on.


func _coat(w: CombatActor) -> MeshInstance3D:
	for n: Node in w.get_node("Model").find_children("*", "MeshInstance3D", true, false):
		var m: MeshInstance3D = n as MeshInstance3D
		if m.mesh != null and m.get_blend_shape_count() > 0:
			return m
	return null


func test_the_wolf_opens_its_mouth_to_bite() -> void:
	await make_world()
	var w: CombatActor = spawn(&"en_wolf", Vector3(0.0, 0.05, -6.0), false)
	await frames(3)
	var coat: MeshInstance3D = _coat(w)
	assert_true(coat != null, "the wolf's body has shapes for jaw and lips")
	if coat == null:
		return
	var open: int = coat.find_blend_shape_by_name(&"open")
	var snarl: int = coat.find_blend_shape_by_name(&"snarl")
	assert_true(open >= 0 and snarl >= 0, "open and snarl")
	assert_true(coat.get_blend_shape_value(open) < 0.3, "nearly closed while it waits (%.2f)" % coat.get_blend_shape_value(open))
	w.set_physics_process(false)
	w.animator.play(&"Attack")
	var most: float = 0.0
	for f: int in range(60):
		w.animator.tick(1.0 / 60.0)
		await tree.physics_frame
		most = maxf(most, coat.get_blend_shape_value(open))
	assert_true(most > 0.7, "wide open in the bite (%.2f)" % most)


func test_the_body_is_inside_its_budget() -> void:
	await make_world()
	var coat: MeshInstance3D = _coat(spawn(&"en_wolf", Vector3(0.0, 0.05, -6.0), false))
	var tris: int = 0
	for s: int in range(coat.mesh.get_surface_count()):
		var idx: PackedInt32Array = coat.mesh.surface_get_arrays(s)[Mesh.ARRAY_INDEX]
		tris += idx.size() / 3
	assert_true(tris > 20000 and tris <= 45000, "%d triangles" % tris)
