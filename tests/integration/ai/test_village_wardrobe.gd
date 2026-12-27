extends TestCase
## The film bodies on the village's people, in the real village: everybody in the body their sex, age and trade give them, faces and dyes
## dealt so that one house and one place of work differ, the same in every build of a valley, and pace and size with the legs.

const SPOT: Vector2 = Vector2(5.0, 9.0)
const NAMED: Dictionary[StringName, StringName] = {&"npc_priest": &"en_folk_priest", &"npc_innkeeper": &"en_folk_host",
		&"npc_blacksmith": &"en_folk_smith", &"npc_housekeeper": &"en_folk_keeper", &"npc_herbalist": &"en_folk_herbs",
		&"npc_captain": &"en_folk_captain", &"npc_sacristan": &"en_folk_sacristan", &"npc_baker": &"en_folk_baker",
		&"npc_carter": &"en_folk_carter", &"npc_hunter": &"en_folk_hunter", &"npc_madman": &"en_folk_madman"}
const DYED: Dictionary[StringName, StringName] = {&"npc_carter": &"rust", &"npc_hunter": &"slate"}     # of en_villager_film's cloth
const FIVE: Array[StringName] = [&"npc_captain", &"npc_sacristan", &"npc_baker", &"npc_carter", &"npc_hunter"]

var _tree: SceneTree
var _slice: VillageSlice


func before_each() -> void:
	_tree = Engine.get_main_loop() as SceneTree
	Game.new_game(1)


func after_each() -> void:
	await _free()
	Game.new_game(1)


func _free() -> void:
	if _slice != null:
		_slice.queue_free()
		_slice = null
	for i: int in range(5):
		await _tree.physics_frame


func _village(valley: int) -> VillageDirector:
	await _free()
	Game.new_game(valley)
	_slice = VillageSlice.build(_tree.root, 12.0, SPOT)
	await _slice.settle()
	return _slice.director


func _worn(d: VillageDirector) -> Dictionary[StringName, String]:
	var out: Dictionary[StringName, String] = {}
	for id: StringName in d.people():
		var look: VillageLooks.Look = d.wear_of(id)
		if look != null:
			out[id] = String(look.key())
	return out


func test_everybody_wears_the_body_of_their_sex_age_and_trade() -> void:
	var d: VillageDirector = await _village(1)
	var looks: VillageLooks = d.looks
	var bodies: Dictionary[StringName, int] = {}
	var grown: int = 0
	for p: VillageDirector.Person in d._people:
		if p.child:
			continue                                  # their bodies are not of the wardrobe (test_village_child_bodies)
		assert_not_null(p.wear, "%s is dressed" % p.id)
		if p.wear == null:
			continue
		grown += 1
		bodies[p.wear.body] = bodies.get(p.wear.body, 0) + 1
		assert_false(String(p.wear.body).contains("child") or String(p.wear.body).contains("infant"), "%s: no child body" % p.id)
		if NAMED.has(p.id):
			assert_eq(p.wear.body, NAMED[p.id], "%s: their own body" % p.id)
		elif p.watch:
			assert_eq(p.wear.body, &"en_folk_watch", "%s: the watch" % p.id)
		else:
			var row: Dictionary = looks.wardrobe[String(looks.family_of(p.id))]
			var faces: Array = row["faces"]
			var dyes: Array = row["dyes"]
			assert_true(faces.has(String(p.wear.body)), "%s: %s is not of %s" % [p.id, p.wear.body, looks.family_of(p.id)])
			assert_true(dyes.has(String(p.wear.dye)), "%s: dye %s" % [p.id, p.wear.dye])
	assert_eq(grown, 66, "the grown")
	assert_eq(bodies.get(&"en_folk_watch", 0), 8, "eight watchmen")
	assert_eq(bodies.get(&"en_folk_captain", 0), 1, "and the captain in his own")
	print("[WARDROBE] bodies %s" % [bodies])
	# one house and one place of work: not the same face in the same dye
	var roof: Array[String] = []
	var work: int = 0
	var near: Array[String] = []
	for a: VillageDirector.Person in d._people:
		for b: VillageDirector.Person in d._people:
			if a.id >= b.id or a.watch or b.watch or a.child or b.child or a.wear.key() != b.wear.key():
				continue
			if a.home == b.home:
				roof.append("%s %s in %s" % [a.id, b.id, a.wear.key()])
			for place: StringName in d._work_places(a):
				if d._work_places(b).has(place):
					work += 1
					near.append("%s %s at %s in %s" % [a.id, b.id, place, a.wear.key()])
					break
	assert_true(roof.is_empty(), "alike under one roof: %s" % [roof])
	print("[WARDROBE] alike at one place of work: %d %s" % [work, near])
	assert_true(work <= 2, "%s" % [near])


func test_the_same_valley_dresses_the_same_and_another_does_not() -> void:
	var first: Dictionary[StringName, String] = _worn(await _village(3))
	var again: Dictionary[StringName, String] = _worn(await _village(3))
	assert_eq(again, first, "the same valley, built again")
	assert_ne(_worn(await _village(4)), first, "another valley")


func test_the_body_in_the_world_is_the_one_dealt_and_walks_at_the_pace_of_its_legs() -> void:
	var d: VillageDirector = await _village(1)
	for i: int in range(200):
		await _tree.physics_frame
	var seen: int = 0
	for p: VillageDirector.Person in d._people:
		if p.child:
			continue
		var size: Vector2 = VillageLooks.size_of(p.wear.body)
		var base: float = (Content.get_def(&"arch_watchman" if p.watch else &"arch_villager") as ArchetypeDef).walk_speed
		assert_almost(p.arch.walk_speed, base * size.x, 0.001, "%s: stride" % p.id)
		assert_true(p.speed <= p.arch.walk_speed * (1.0 + VillageDirector.SPEED_SPREAD) + 0.001, "%s: pace %.2f" % [p.id, p.speed])
		var body: CombatActor = d.body_of(p.id)
		if body == null:
			continue
		seen += 1
		assert_eq(body.model_root.scene_file_path.get_file(), "%s.glb" % p.wear.body, "%s: the model" % p.id)
		assert_almost(body.stride, size.x, 0.001, "%s: the run's steps" % p.id)
		var mesh: MeshInstance3D = (body.get_node("Dismemberment") as Dismemberment).body_mesh()
		if p.wear.dye != &"":
			assert_eq(mesh.get_surface_override_material(0), p.wear.material(), "%s: the dye" % p.id)
		assert_not_null(body.get_node_or_null(NodePath(BodyDistance.NODE_NAME)), "%s: a light mesh far off" % p.id)
		assert_true(body.skeleton.find_bone(body.archetype.hand_bone) >= 0, "%s: a hand" % p.id)
		if p.watch:
			assert_not_null(body.get_node_or_null("Model/Armature/Skeleton3D/HipLantern/Hang/Flame"), "%s: lantern" % p.id)
			assert_not_null(body.weapon_node, "%s: sword" % p.id)
	assert_true(seen >= 20, "%d bodies" % seen)


## The five men with bodies of their own: the scene stands, the dye is on the clothes' mesh only (faces and beards are other surfaces of
## the material's own textures: a dye material differs from the plain one in the cloth alone), and the captain keeps the watch's lantern.
func test_the_five_men_wear_their_own_bodies_and_dyes() -> void:
	var d: VillageDirector = await _village(1)
	for id: StringName in FIVE:
		var look: VillageLooks.Look = d.wear_of(id)
		assert_eq(look.body, NAMED[id], String(id))
		assert_eq(look.dye, DYED.get(id, &""), "%s: dye" % id)
		var root: CombatActor = look.scene().instantiate() as CombatActor
		assert_not_null(root, "%s: the scene loads" % id)
		if root == null:
			continue
		assert_eq(root.get_node("Model").scene_file_path.get_file(), "%s.glb" % NAMED[id], "%s: the model" % id)
		var skinned: Array[MeshInstance3D] = []
		for n: Node in root.find_children("*", "MeshInstance3D", true, false):
			if (n as MeshInstance3D).skin != null:
				skinned.append(n)
		VillageLooks.dye(root, look.material())
		for mesh: MeshInstance3D in skinned:
			if look.dye == &"":
				assert_null(mesh.get_surface_override_material(0), "%s: undyed" % id)
			else:
				assert_eq(mesh.get_surface_override_material(0), look.material(), "%s: %s" % [id, mesh.name])
				# the cloth is the one the dye was made for: the body's own skin material shares it with en_villager_film
				assert_true(mesh.mesh.surface_get_material(0).resource_path.contains("en_villager_film")
						or mesh.mesh.surface_get_material(0).resource_name.contains("en_villager_film"), "%s: %s wears %s" % [id, mesh.name,
						mesh.mesh.surface_get_material(0).resource_path])
		for extra: String in ["Model/Armature/Skeleton3D/HipLantern/Hang/Flame", "Model/Armature/Skeleton3D/BeltBell/Hang/Bell"]:
			assert_eq(root.get_node_or_null(extra) != null, id == &"npc_captain", "%s: %s" % [id, extra])
		root.free()


## The valley makes one body of each look ahead and throws it away before a picture is drawn (VillageDirector._prewarm). Its dye must
## outlive it: the renderer still lists it, and says 'Parameter "material" is null' four times for one that went with the body.
func test_a_dye_outlives_the_last_body_that_wears_it() -> void:
	var looks: VillageLooks = VillageLooks.load_default()
	var dyed: int = 0
	for look: VillageLooks.Look in looks.all_looks():
		if look.dye == &"":
			continue
		dyed += 1
		var dye: WeakRef = weakref(look.material())
		assert_not_null(dye.get_ref(), "%s: the look holds its dye" % look.key())
	assert_true(dyed > 0, "the wardrobe has dyes")
