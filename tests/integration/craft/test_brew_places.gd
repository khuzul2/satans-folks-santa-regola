extends AiTestBase
## The two benches stand on the tables of the placed scenes (BrewViewTuning), with the eye's ray able to meet them.

const SCENES: Dictionary[String, String] = {"inn": "res://scenes/world/poi/poi_inn.tscn", "herbalist": "res://scenes/world/poi/poi_herbalist.tscn"}


func test_each_bench_lies_on_a_table_top() -> void:
	await make_world()
	var view: BrewViewTuning = load(BrewViewTuning.PATH) as BrewViewTuning
	for name_of: String in SCENES:
		var poi: Node3D = (load(SCENES[name_of]) as PackedScene).instantiate() as Node3D
		root.add_child(poi)
		poi.global_position = Vector3(40.0, 0.0, 40.0) if name_of == "inn" else Vector3(-40.0, 0.0, -40.0)
		await frames(4)
		var bench: BrewBench = BrewBench.make(&"Probe", name_of == "inn")
		bench.position = view.inn_at if name_of == "inn" else view.herbalist_at
		bench.rotation.y = deg_to_rad(view.inn_yaw_deg if name_of == "inn" else view.herbalist_yaw_deg)
		poi.add_child(bench)
		await frames(3)
		var space: PhysicsDirectSpaceState3D = bench.get_world_3d().direct_space_state
		for at: Vector3 in [view.mortar_at, view.coals_at, view.vial_at, view.pot_at, view.rest_hand_at]:
			var from: Vector3 = bench.global_transform * (at + Vector3(0.0, 0.3, 0.0))
			var hit: Dictionary = space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from - Vector3(0.0, 0.6, 0.0), Layers.WORLD))
			assert_false(hit.is_empty(), "%s: something under %s" % [name_of, at])
			if not hit.is_empty():
				var where: Vector3 = hit["position"]
				var y: float = where.y
				assert_almost(y, bench.global_position.y, 0.03, "%s: the table's top under %s" % [name_of, at])
		var eye: Vector3 = bench.global_transform * view.eye_at
		var ray: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(eye, bench.global_transform * Vector3(0.0, 0.05, 0.0), Layers.WORLD | Layers.DOOR)
		assert_true(space.intersect_ray(ray).is_empty(), name_of + ": nothing between the leaning eye and the work")
		poi.queue_free()
		await frames(3)
