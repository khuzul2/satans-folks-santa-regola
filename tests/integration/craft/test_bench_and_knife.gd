extends AiTestBase
## The rented room: the Rusty knife lies on the same table as the brewing bench, and both must be easy to look at. Measured as a
## player meets them: rays from standing places in the room, at the standing eye's height and the interactor's reach.

const INN: String = "res://scenes/world/poi/poi_inn.tscn"
const AT: Vector3 = Vector3(40.0, 0.0, 40.0)
const FLOOR_Y: float = 3.01                  # of the upper floor, in the inn's frame
const PLACES: int = 450                      # the standing places nearest the table
const KNIFE_FROM_LEAST: int = 60

var _poi: Node3D
var _bench: BrewBench
var _knife: Interactable
var _player_tuning: PlayerTuning
var _reach: float = 0.0


func _stand_up() -> void:
	await make_world()
	_poi = (load(INN) as PackedScene).instantiate() as Node3D
	root.add_child(_poi)
	_poi.global_position = AT
	await frames(4)
	var view: BrewViewTuning = load(BrewViewTuning.PATH) as BrewViewTuning
	_bench = BrewBench.make(&"Probe", true)
	_bench.position = view.inn_at
	_bench.rotation.y = deg_to_rad(view.inn_yaw_deg)
	_poi.add_child(_bench)
	var spots: WeaponSpots = WeaponSpots.new()          # not in the tree: only its way of making a thing that lies there
	for e: Dictionary in WeaponSpots.load_entries():
		if e["id"] == "spot_knife":
			_knife = spots._spot("spot_knife", &"wpn_knife", 1, Vector3.ZERO)
			var turn: Vector3 = JsonUtil.get_vec3(e, "rotation_deg") * (PI / 180.0)
			_poi.add_child(_knife)
			_knife.transform = Transform3D(Basis.from_euler(turn), JsonUtil.get_vec3(e, "position"))
	spots.free()
	_player_tuning = load("res://content/rules/player_tuning.tres") as PlayerTuning if ResourceLoader.exists("res://content/rules/player_tuning.tres") else PlayerTuning.new()
	_reach = (load("res://content/rules/interact_tuning.tres") as InteractTuning).reach_m
	await frames(3)


## Where a standing player fits on the room's floor, the nearest to the table first; feet, world.
func _standing_places() -> Array[Vector3]:
	var space: PhysicsDirectSpaceState3D = _poi.get_world_3d().direct_space_state
	var table: Vector3 = _bench.global_position
	var body: CapsuleShape3D = CapsuleShape3D.new()
	body.radius = _player_tuning.radius
	body.height = _player_tuning.height_standing
	var out: Array[Vector3] = []
	for ix: int in range(-30, 31):
		for iz: int in range(-30, 31):
			var feet: Vector3 = Vector3(table.x + float(ix) * 0.08, AT.y + FLOOR_Y, table.z + float(iz) * 0.08)
			var down: Dictionary = space.intersect_ray(PhysicsRayQueryParameters3D.create(feet + Vector3.UP * 0.5, feet + Vector3.DOWN * 0.3, Layers.WORLD))
			if down.is_empty():
				continue
			var ground: Vector3 = down["position"]
			if absf(ground.y - feet.y) > 0.05:
				continue
			var fits: PhysicsShapeQueryParameters3D = PhysicsShapeQueryParameters3D.new()
			fits.shape = body
			fits.transform = Transform3D(Basis.IDENTITY, feet + Vector3.UP * (body.height * 0.5 + 0.03))
			fits.collision_mask = Layers.WORLD | Layers.DOOR
			if space.intersect_shape(fits, 1).is_empty():
				out.append(feet)
	var flat: Callable = func(p: Vector3) -> float: return Vector2(p.x - table.x, p.z - table.z).length_squared()
	out.sort_custom(func(a: Vector3, b: Vector3) -> bool: return flat.call(a) < flat.call(b))
	return out.slice(0, PLACES)


## What the eye of somebody standing at `feet` is offered when it looks at `at`.
func _offered(feet: Vector3, at: Vector3) -> Object:
	var eye: Vector3 = feet + Vector3.UP * _player_tuning.eye_height_standing
	var q: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(eye, eye + (at - eye).normalized() * _reach,
			Layers.INTERACT | Layers.WORLD | Layers.DOOR)
	q.collide_with_areas = true
	var hit: Dictionary = _poi.get_world_3d().direct_space_state.intersect_ray(q)
	return hit.get("collider")


func _middle(thing: Node) -> Vector3:
	return (thing.find_children("*", "CollisionShape3D", true, false)[0] as Node3D).global_position


func test_the_knife_is_seen_from_many_places_and_the_bench_from_before_it() -> void:
	await _stand_up()
	var places: Array[Vector3] = _standing_places()
	assert_eq(places.size(), PLACES, "standing places in the room")
	var knife: int = 0
	var bench: int = 0
	var work: Vector3 = _bench.global_transform * Vector3(0.0, 0.05, 0.0)
	for feet: Vector3 in places:
		knife += 1 if _offered(feet, _middle(_knife)) == _knife else 0
		bench += 1 if _offered(feet, work) == _bench else 0
	print("[TEST] knife from %d of %d standing places, the bench's work from %d" % [knife, places.size(), bench])
	assert_true(knife >= KNIFE_FROM_LEAST, "the knife from %d of %d places" % [knife, places.size()])
	var view: BrewViewTuning = load(BrewViewTuning.PATH) as BrewViewTuning
	# the natural place: before the work, a step back from the board's edge, and a little to either side
	for side: float in [-0.25, 0.0, 0.25]:
		var feet: Vector3 = _bench.global_transform * Vector3(side, 0.0, 0.65)
		feet.y = AT.y + FLOOR_Y
		for thing: Vector3 in [Vector3(0.0, 0.05, 0.0), view.mortar_at, view.coals_at, view.vial_at]:
			assert_true(_offered(feet, _bench.global_transform * thing) == _bench, "the bench, looking at %s from %.2f aside" % [thing, side])
		if side <= 0.0:                     # the leaf lies on the left: from the far right the bench's things are before it
			assert_true(_offered(feet, _middle(_bench.leaf)) == _bench.leaf, "the leaf from %.2f aside" % side)
