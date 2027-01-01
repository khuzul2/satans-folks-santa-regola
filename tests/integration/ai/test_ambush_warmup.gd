extends AiTestBase
## P3-Z3: a wave does not freeze the game as it arrives: what its bodies load is asked for during the tell and held, and a burst is built
## one body a tick.


## Ticks until all is in, -1 if it is not in after `most`. No faster than the clock: without a picture the ticks outrun the reading of files,
## and on a busy machine the wave then stood before its bodies were in.
func _read(w: AmbushWarmup, most: int) -> int:
	for i: int in range(most):
		if w.is_done():
			return i
		OS.delay_usec(15000)
		await frames(1)
	return -1


func test_the_tell_holds_what_the_bodies_load_and_a_burst_is_built_a_body_a_tick() -> void:
	await make_world(33)
	player.global_position = (arena.get_node("PlayerSpawn") as Marker3D).global_position
	var d: WaveDirector = WaveDirector.start(arena, player, 0.25)
	var wanted: Array[String] = d.warmup.paths()
	assert_true(wanted.size() >= 2, "bodies and clips are asked for: %s" % str(wanted))
	var ready: int = await _read(d.warmup, 60 * 10)
	assert_true(ready >= 0, "all of it is in before long")
	for path: String in wanted:
		assert_true(AmbushWarmup.held(path) and ResourceLoader.has_cached(path), "%s is held" % path)
	assert_eq(d.warmup.get_child_count(), 0, "nothing of it is left behind")
	var made: Array[int] = []
	d.burst_spawned.connect(func(_i: int, burst: Array[CombatActor]) -> void: made.append(burst.size()))
	var most: int = 0
	var seen: int = 0
	for i: int in range(60 * 25):
		await frames(1)
		most = maxi(most, d.actors.size() - seen)
		seen = d.actors.size()
		if d.phase == WaveDirector.Phase.FIGHT:
			break
	assert_eq(most, 1, "never more than one body in a tick")
	var total: int = 0
	for n: int in made:
		total += n
	assert_eq(total, d.actors.size(), "each burst is told whole, once all of it stands")


# --- the exact-wound data of the bodies, read ahead -----------------------------------------------------------------

const BANDITS: Array[StringName] = [&"en_brigand", &"en_elite_brigand"]


## The body meshes the warm-up plans for the brigands and their captain, as path -> [mesh, skin].
func _bandit_meshes(w: AmbushWarmup) -> Dictionary[String, Array]:
	var out: Dictionary[String, Array] = {}
	for path: String in w.paths():
		if path.ends_with(".glb") and not path.ends_with("_light.glb"):
			var root: Node = (load(path) as PackedScene).instantiate()
			var body: MeshInstance3D = Dismemberment.skinned_body(root)
			if body != null:
				out[path] = [body.mesh, body.skin]
			root.free()
	return out


## As if no body had been read yet (the tests before this one have read some).
func _forget() -> void:
	for id: StringName in BANDITS:
		var scene: CombatActor = Content.actor(id).scene.instantiate() as CombatActor
		var arch: ArchetypeDef = scene.archetype if scene.archetype != null else Content.get_def(scene.archetype_id) as ArchetypeDef
		scene.free()
		for path: String in arch.model_candidates:
			var root: Node = (load(path) as PackedScene).instantiate()
			var body: MeshInstance3D = Dismemberment.skinned_body(root)
			var light: Mesh = ExactBody.light_mesh(body)
			if light != null:
				light.remove_meta(MeshSlicer.REST_META)
			body.mesh.remove_meta(MeshSlicer.REST_META)
			ExactBody._prepared.erase(body.mesh)
			ExactBody._lights.erase(body.mesh)
			root.free()
	SegmentMap.clear_cache()


func _mesh(pair: Array) -> Mesh:
	return pair[0]


func _skin(pair: Array) -> Skin:
	return pair[1]


func _cached(mesh: Mesh) -> bool:
	if not ExactBody._prepared.has(mesh):
		return false
	var cut: ArrayMesh = ExactBody._prepared[mesh]
	return MeshSlicer.has_source(cut) and SegmentMap.cached(cut) and SegmentMap.cached(mesh)


## Everything that is read of one body, by name.
func _read_of(mesh: Mesh, skin: Skin) -> Dictionary:
	var cut: ArrayMesh = ExactBody._prepared[mesh]
	var src: MeshSlicer.Source = MeshSlicer.read(cut)
	var out: Dictionary = {}
	for key: String in ["verts", "normals", "tangents", "colors", "uv", "uv2", "bones", "weights", "rest", "indices", "stride", "weld",
			"weld_count", "tri_seg", "tri_cap", "tri_comp", "comp_kind", "comp_count", "comp_caps", "comp_head", "comp_one", "comp_lo",
			"comp_hi", "key_of_weld", "same"]:
		out[key] = src.get(key)
	out["gear"] = src.gear()
	var blocks: MeshSlicer.Blocks = src.blocked()
	for key: String in ["tris", "verts", "gear", "segments", "ends", "binds", "boxes", "rest"]:
		out["blocks " + key] = blocks.get(key)
	out["runs"] = src.runs.map(func(r: MeshSlicer.Run) -> Array:
		return [r.start, r.count, r.seg, r.cap, r.comp, r.idx, r.verts, r.reps, r.patches, r.bound, r.one_bone, r.lo, r.hi])
	for pair: Array in [["map", SegmentMap.for_mesh(mesh, skin)], ["cut map", SegmentMap.for_mesh(cut, skin)]]:
		var map: SegmentMap = pair[1]
		for key: String in ["vertices", "indices", "seg_of", "bones", "weights", "stride", "bind_names", "binds", "present_mask",
				"main_bind", "centre", "cap_pos", "cap_dir", "patch_tris", "patch_bind", "patch_centre", "patch_radius", "patch_others",
				"patch_loose", "patch_share", "patch_mid", "patch_reach"]:
			out["%s %s" % [pair[0], key]] = map.get(key)
	out["materials"] = range(cut.get_surface_count()).map(func(s: int) -> Material: return cut.surface_get_material(s))
	return out


func test_the_warm_up_reads_the_exact_wounds_ahead_as_the_spawn_would() -> void:
	await make_world(33)
	_forget()
	ExactBody.stats.clear()
	var w: AmbushWarmup = AmbushWarmup.make(arena, BANDITS)
	var begun: int = Time.get_ticks_msec()
	var ready: int = await _read(w, 60 * 20)
	assert_true(ready >= 0, "all of it is in before long")
	print("[WARM] all read after %d ms" % (Time.get_ticks_msec() - begun))
	var meshes: Dictionary[String, Array] = _bandit_meshes(w)
	assert_eq(meshes.size(), 4, "three brigands and the captain: %s" % str(meshes.keys()))
	var ahead: Dictionary = {}
	for path: String in meshes:
		assert_true(_cached(_mesh(meshes[path])), "%s is read" % path)
		ahead[path] = _read_of(_mesh(meshes[path]), _skin(meshes[path]))
	for stage: String in ExactBody.stats:
		var list: PackedInt32Array = ExactBody.stats[stage].duplicate()
		list.sort()
		print("[WARM] %s: longest %.1f ms of %d" % [stage, list[list.size() - 1] / 1000.0, list.size()])
	var before: int = MeshSlicer.readbacks
	ExactBody.stats.clear()
	for id: StringName in BANDITS:
		for variant: int in range(3 if id == &"en_brigand" else 1):
			var a: CombatActor = EnemySpawner.spawn(arena, id, Vector3(float(variant), 0.1, 0.0), false, Vector3.INF, variant)
			a.queue_free()
	assert_eq(MeshSlicer.readbacks, before, "a spawn after it reads nothing back")
	print("[WARM] prewarm at the spawn after it, us: %s" % str(ExactBody.stats.get("prewarm")))
	# the same bodies, read the direct way
	_forget()
	for path: String in meshes:
		var root: Node3D = (load(path) as PackedScene).instantiate() as Node3D
		var body: MeshInstance3D = Dismemberment.skinned_body(root)
		var start: int = Time.get_ticks_usec()
		SegmentMap.for_mesh(body.mesh, body.skin)
		var cut: ArrayMesh = ExactBody.cut_mesh(body)
		MeshSlicer.read(cut).gear()
		MeshSlicer.read(cut).blocked()
		SegmentMap.for_mesh(cut, body.skin)
		print("[WARM] direct %s: %.1f ms" % [path.get_file(), float(Time.get_ticks_usec() - start) / 1000.0])
		var direct: Dictionary = _read_of(body.mesh, body.skin)
		for key: String in direct:
			var same: bool = direct[key] == ahead[path][key]
			assert_true(same, "%s: %s is as read directly" % [path.get_file(), key])
		root.free()


func test_a_burst_before_the_warm_up_is_done_reads_the_rest_once() -> void:
	await make_world(33)
	# once through, for the number of read-backs a whole warm-up takes
	_forget()
	var whole: AmbushWarmup = AmbushWarmup.make(arena, BANDITS)
	var start: int = MeshSlicer.readbacks
	await wait_for(func() -> bool: return whole.is_done(), 60 * 20)
	# a burst that overtakes it reads a body the direct way: four read-backs a body (its two maps, its copy, its Source) and
	# the maps of the two bodies the actor scenes come in
	var most: int = maxi(MeshSlicer.readbacks - start, 4 * 4 + 2)
	var needed: int = MeshSlicer.readbacks - start
	var meshes: Dictionary[String, Array] = _bandit_meshes(whole)
	whole.free()
	# the burst lands in each step of the first body in turn, a task running or not
	for after: int in range(9):
		_forget()
		start = MeshSlicer.readbacks
		var w: AmbushWarmup = AmbushWarmup.make(arena, BANDITS)
		await wait_for(func() -> bool: return not w._wounds.is_empty() and w._wounds[0]._stage >= after, 60 * 20)
		var made: Array[CombatActor] = []
		for variant: int in range(3):
			made.append(EnemySpawner.spawn(arena, &"en_brigand", Vector3(float(variant), 0.1, 0.0), false, Vector3.INF, variant))
		made.append(EnemySpawner.spawn(arena, &"en_elite_brigand", Vector3(3.0, 0.1, 0.0)))
		for path: String in meshes:
			assert_true(_cached(_mesh(meshes[path])), "after step %d: %s is read at the spawn" % [after, path.get_file()])
		var ready: int = await _read(w, 60 * 20)
		assert_true(ready >= 0, "after step %d: the warm-up ends" % after)
		# (at step 0 only the first body's job is sure to be there; from then on all four are)
		var bound: int = most if after == 0 else needed
		assert_true(MeshSlicer.readbacks - start <= bound, "after step %d: nothing read twice (%d of %d)" % [after,
				MeshSlicer.readbacks - start, bound])
		for a: CombatActor in made:
			a.free()
		w.free()
	# the scene is left while it reads
	_forget()
	var left: AmbushWarmup = AmbushWarmup.make(arena, BANDITS)
	await wait_for(func() -> bool: return not left._wounds.is_empty() and left._wounds[0]._task >= 0, 60 * 20)
	left.free()
	assert_true(ExactBody._warming.is_empty(), "nothing is left being read")


func test_bodies_without_candidates_are_read_ahead_too() -> void:
	await make_world(33)
	var ids: Array[StringName] = [&"en_villager", &"en_zealot", &"en_watchman"]
	var w: AmbushWarmup = AmbushWarmup.make(arena, ids)
	var ready: int = await _read(w, 60 * 30)
	assert_true(ready >= 0, "all of it is in before long")
	var before: int = MeshSlicer.readbacks
	for id: StringName in ids:
		for variant: int in range(5):
			EnemySpawner.spawn(arena, id, Vector3(float(variant), 0.1, 0.0), false, Vector3.INF, variant).free()
	assert_eq(MeshSlicer.readbacks, before, "a spawn after it reads nothing back")


## One of each kind stands whole in the little viewport before the wave, and goes again; the specks of its wound materials wait to be drawn.
func test_a_whole_figure_stands_hidden_before_the_wave() -> void:
	await make_world(33)
	var w: AmbushWarmup = AmbushWarmup.make(arena, [&"en_brigand", &"en_shade"])
	var whole: Dictionary[StringName, bool] = {}
	var hidden_first: bool = true
	for i: int in range(60 * 20):
		OS.delay_usec(5000)
		await frames(1)
		if w._figure != null and w._figure_whole:
			if not whole.has(w._figure.actor_def.id):
				hidden_first = hidden_first and not w._figure.visible
			whole[w._figure.actor_def.id] = w._figure.skeleton != null
		if w.is_done():
			break
	assert_true(w.is_done(), "done before long")
	assert_eq(whole.size(), 2, "both kinds stood: %s" % str(whole))
	assert_true(hidden_first and not whole.values().has(false), "whole, and hidden at first")
	assert_eq(w.get_child_count(), 0, "nothing of it is left behind")
	w.queue_free()


func test_bodies_not_cut_exactly_have_their_maps_read_ahead() -> void:
	await make_world(33)
	SegmentMap.clear_cache()
	var w: AmbushWarmup = AmbushWarmup.make(arena, [&"en_shade", &"en_straw_man"])
	assert_true(await _read(w, 60 * 20) >= 0, "done before long")
	var kept: int = SegmentMap._cache.size()
	for id: StringName in [&"en_shade", &"en_straw_man"]:
		for variant: int in range(4):
			EnemySpawner.spawn(arena, id, Vector3(float(variant), 0.1, 0.0), false, Vector3.INF, variant).queue_free()
	assert_eq(SegmentMap._cache.size(), kept, "a spawn after it reads no map")
	w.queue_free()


func test_specks_stay_until_the_body_has_been_seen() -> void:
	await make_world(33)
	var a: CombatActor = EnemySpawner.prepare(arena, &"en_brigand")
	a.finish_build()
	var name_is: String = "%s*" % ExactBody.WARM_NAME
	await frames(ceili(ExactBody.WARM_S * 60.0) * 3)
	assert_eq(a.find_children(name_is, "", true, false).size(), 1, "kept while the body is hidden")
	EnemySpawner.place(a, Vector3(0.0, 0.1, 0.0))
	await frames(ceili(ExactBody.WARM_S * 60.0) * 2)
	assert_eq(a.find_children(name_is, "", true, false).size(), 0, "gone once it has been seen")
	a.queue_free()


## The torch of the tell is drawn once in the little viewport: it is no lamp there, or places near the world's middle count as lit (and a
## leader then found no spot for his shaft of moonlight).
func test_what_is_drawn_ahead_is_no_lamp_of_the_world() -> void:
	await make_world(33)
	var d: WaveDirector = WaveDirector.start(arena, player, 1.0, &"mob")
	assert_true(d.warmup.paths().any(func(p: String) -> bool: return p.ends_with(".tscn")), "a scene with a light is drawn")
	var lamps: Array[String] = []
	for i: int in range(60 * 20):
		for n: Node in d.get_tree().get_nodes_in_group(GroupNames.LAMP):
			if d.warmup.is_ancestor_of(n):
				lamps.append(str(n.get_path()))
		if d.warmup.is_done():
			break
		OS.delay_usec(5000)
		await frames(1)
	assert_true(d.warmup.is_done(), "done before long")
	assert_true(lamps.is_empty(), "a lamp: %s" % str(lamps.slice(0, 1)))
	d.dismiss()


## The hidden figure is drawn a mesh at a time, each for a few frames: the waits for what the card has to compile are spread out.
func test_the_figure_is_drawn_a_mesh_at_a_time() -> void:
	await make_world(33)
	var w: AmbushWarmup = AmbushWarmup.make(arena, [&"en_brigand"])
	var most: int = 0
	var before: int = -1
	var all: int = 0
	for i: int in range(60 * 30):
		if w._figure != null and w._figure.visible:
			var shown: int = 0
			var parts: int = 0
			for n: Node in w._figure.find_children("*", "GeometryInstance3D", true, false):
				parts += 1
				shown += 1 if (n as GeometryInstance3D).visible else 0
			if before >= 0:
				most = maxi(most, shown - before)
			before = shown
			all = parts - shown if w._figure_parts.is_empty() else parts
		if w.is_done():
			break
		OS.delay_usec(5000)
		await frames(1)
	assert_true(w.is_done(), "done before long")
	assert_true(before >= 5, "the body, his weapon and the specks of his wounds were drawn: %d" % before)
	assert_eq(most, 1, "one more at a time")
	assert_true(all <= 1, "%d meshes never drawn" % all)
	w.queue_free()
