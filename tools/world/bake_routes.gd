class_name BakeRoutes
extends Node
## P3-103: writes content/world/village_routes.res (VillageRoutes): the way over the baked ground for every pair of
## places that a schedule in content/schedules joins (entries that follow each other, round midnight too, and home with
## every place of the same schedule). A route that does not get there or meets a solid fails the run.
## Run after export_places (tools/world/bake_village.sh).

const SCHEDULE_DIR: String = "res://content/schedules/"
const PLACE_DIR: String = "res://content/places/"
const STEP_M: float = 1.5               # no two points of a route are farther apart, so that its height follows the ground
const TEST_PREFIX: String = "plc_test_"  # the sample schedule's places live in tests/fixtures

var errors: Array[String] = []


func _ready() -> void:
	var world: Node3D = (load(TerrainConsts.SLICE_STATIC_PATH) as PackedScene).instantiate() as Node3D
	add_child(world)
	get_tree().call_group(NamedStones.GROUP, &"prepare_nav_bake")     # no route runs through a place of Pontirol
	var probe: NavProbe = NavProbe.new(world, HeightField.shared())
	await probe.settle(get_tree())
	var places: Dictionary[StringName, PlaceDef] = load_places()
	var schedules: Array[ScheduleDef] = []
	for path: String in _tres(SCHEDULE_DIR):
		schedules.append(load(path) as ScheduleDef)
	var wanted: Array[PackedStringArray] = pairs(schedules)
	wanted.append_array(child_pairs(wanted))
	var routes: VillageRoutes = build(world, probe, places, wanted)
	if errors.is_empty():
		DirAccess.make_dir_recursive_absolute(VillageRoutes.PATH.get_base_dir())
		ResourceSaver.save(routes, VillageRoutes.PATH, ResourceSaver.FLAG_COMPRESS)
	for e: String in errors:
		push_error(e)
	var total: float = 0.0
	for key: String in routes.lengths:
		total += routes.lengths[key]
	print("[BAKE] routes ok=%s schedules=%d routes=%d metres=%.0f errors=%d" % [
			errors.is_empty(), schedules.size(), routes.paths.size(), total, errors.size()])
	get_tree().quit(0 if errors.is_empty() else 1)


static func load_places() -> Dictionary[StringName, PlaceDef]:
	var out: Dictionary[StringName, PlaceDef] = {}
	for path: String in _tres(PLACE_DIR):
		var place: PlaceDef = load(path) as PlaceDef
		out[place.id] = place
	return out


static func _tres(dir: String) -> Array[String]:
	var out: Array[String] = []
	for f: String in DirAccess.get_files_at(dir):
		var name: String = f.trim_suffix(".remap")
		if name.ends_with(".tres"):
			out.append(dir + name)
	out.sort()
	return out


## The pairs of places the schedules join, each once and in order.
static func pairs(schedules: Array[ScheduleDef]) -> Array[PackedStringArray]:
	var found: Dictionary[String, PackedStringArray] = {}
	for schedule: ScheduleDef in schedules:
		var entries: Array[ScheduleEntry] = schedule.entries.duplicate()
		entries.sort_custom(func(a: ScheduleEntry, b: ScheduleEntry) -> bool: return a.from_hour < b.from_hour)
		var home: StringName = ScheduleRules.home_place(schedule)
		for i: int in range(entries.size()):
			var here: StringName = entries[i].place_id
			for other: StringName in [entries[(i + 1) % entries.size()].place_id, home]:
				if other != here:
					var pair: PackedStringArray = PackedStringArray([String(here), String(other)])
					pair.sort()
					found[VillageRoutes.pair_key(here, other)] = pair
	var keys: Array[String] = found.keys()
	keys.sort()
	var out: Array[PackedStringArray] = []
	for key: String in keys:
		out.append(found[key])
	return out


## The ways a child may need that no schedule joins (VillageChildren): a little one between their own home or door and any
## place of the grown ones of their house, and everybody under age between the roof of a household that takes them in and their places.
## Only those not in `have`.
static func child_pairs(have: Array[PackedStringArray]) -> Array[PackedStringArray]:
	var known: Dictionary[String, bool] = {}
	for pair: PackedStringArray in have:
		known[VillageRoutes.pair_key(StringName(pair[0]), StringName(pair[1]))] = true
	var tuning: VillageTuning = load(VillageTuning.PATH) as VillageTuning
	var grown: Dictionary[String, Array] = {}          # house -> the places its grown ones go to
	var homes: Dictionary[String, StringName] = {}
	var children: Array[ActorDef] = []
	for path: String in _tres("res://content/actors/"):
		var def: ActorDef = load(path) as ActorDef
		if def == null or def.schedule_id == &"" or not (String(def.id).begins_with("amb_") or String(def.id).begins_with("npc_")):
			continue
		var schedule: ScheduleDef = load("%s%s.tres" % [SCHEDULE_DIR, def.schedule_id]) as ScheduleDef
		if def.age_group == Enums.AgeGroup.CHILD:
			if not def.infant:
				children.append(def)
			continue
		var home: StringName = ScheduleRules.home_place(schedule)
		var house: String = VillageChildren.house_of(home)
		if not homes.has(house) or String(home) == "%s%s" % [VillageChildren.HOME_PREFIX, house]:
			homes[house] = home
		var list: Array = grown.get(house, [])
		for e: ScheduleEntry in schedule.entries:
			list.append(e.place_id)
		grown[house] = list
	var out: Array[PackedStringArray] = []
	for def: ActorDef in children:
		var schedule: ScheduleDef = load("%s%s.tres" % [SCHEDULE_DIR, def.schedule_id]) as ScheduleDef
		var own: StringName = ScheduleRules.home_place(schedule)
		var house: String = VillageChildren.house_of(own)
		var tried: Array[String] = []
		while house != "" and not tried.has(house):
			tried.append(house)
			var home: StringName = own if tried.size() == 1 else homes.get(house, &"")
			var wanted: Array[PackedStringArray] = []
			if def.age_years < VillageChildren.LITTLE_UNDER:
				var door: StringName = StringName(VillageChildren.DOOR_PREFIX + house)
				wanted.append(PackedStringArray([String(home), String(door)]))
				for place: StringName in grown.get(house, []):
					wanted.append(PackedStringArray([String(place), String(home)]))
					wanted.append(PackedStringArray([String(place), String(door)]))
			elif home != own:
				for e: ScheduleEntry in schedule.entries:
					wanted.append(PackedStringArray([String(e.place_id), String(home)]))
			for pair: PackedStringArray in wanted:
				var key: String = VillageRoutes.pair_key(StringName(pair[0]), StringName(pair[1]))
				if home != &"" and pair[0] != pair[1] and not known.has(key):
					known[key] = true
					out.append(pair)
			house = VillageChildren.kin_of(tuning, house)
	return out


func build(world: Node3D, probe: NavProbe, places: Dictionary[StringName, PlaceDef],
		wanted: Array[PackedStringArray]) -> VillageRoutes:
	errors.clear()
	var doors: Dictionary[StringName, VillagePlacesSource.Door3] = VillagePlacesSource.doors(world)
	var routes: VillageRoutes = VillageRoutes.new()
	for pair: PackedStringArray in wanted:
		var a: StringName = StringName(pair[0])
		var b: StringName = StringName(pair[1])
		if pair[0].begins_with(TEST_PREFIX) or pair[1].begins_with(TEST_PREFIX):
			continue
		if not places.has(a) or not places.has(b):
			errors.append("%s - %s: unknown place" % [a, b])
			continue
		var route: PackedVector3Array = _route(places[a], places[b], doors, probe)
		if route.is_empty():
			errors.append("%s - %s: no way" % [a, b])
			continue
		var dense: PackedVector3Array = _densify(route, probe)
		for i: int in range(1, dense.size()):
			var hit: String = probe.solid_between(dense[i - 1], dense[i])
			if hit != "":
				errors.append("%s - %s: meets %s" % [a, b, hit])
				break
		routes.put(a, b, dense)
	return routes


## From the place to where one stands in the open: itself, or through its door.
func _way_out(place: PlaceDef, doors: Dictionary[StringName, VillagePlacesSource.Door3], probe: NavProbe) -> PackedVector3Array:
	if place.door_id == &"":
		return PackedVector3Array([place.position])
	var back: Vector3 = doors[place.door_id].at(0.0, -VillagePlacesSource.DOOR_STEP_M)
	var behind: Vector3 = probe.floor_at(back.x, back.z)
	var out: PackedVector3Array = PackedVector3Array()
	if place.indoors:
		out.append(place.position)            # a shut house has no baked floor: straight to the door
		out.append(behind)
	else:
		out = probe.path(place.position, behind)
		if out.is_empty():
			return out
		out[0] = place.position
	out.append(place.outside)
	return out


func _route(a: PlaceDef, b: PlaceDef, doors: Dictionary[StringName, VillagePlacesSource.Door3], probe: NavProbe) -> PackedVector3Array:
	if a.door_id != &"" and a.door_id == b.door_id and a.indoors == b.indoors:    # under one roof: no need to step outside
		if a.indoors and b.indoors:
			return PackedVector3Array([a.position, b.position])
		var across: PackedVector3Array = probe.path(a.position, b.position)
		if not across.is_empty():
			across[0] = a.position
			across[across.size() - 1] = b.position
		return across
	var out: PackedVector3Array = _way_out(a, doors, probe)
	var back: PackedVector3Array = _way_out(b, doors, probe)
	if out.is_empty() or back.is_empty():
		return PackedVector3Array()
	var middle: PackedVector3Array = probe.path(a.outside, b.outside)
	if middle.is_empty():
		return PackedVector3Array()
	out.append_array(middle)
	back.reverse()
	out.append_array(back)
	out[out.size() - 1] = b.position
	return out


## Drops doubled points, fills long stretches and sets every point between the ends on the ground or floor.
func _densify(route: PackedVector3Array, probe: NavProbe) -> PackedVector3Array:
	var out: PackedVector3Array = PackedVector3Array([route[0]])
	for i: int in range(1, route.size()):
		var from: Vector3 = route[i - 1]
		var to: Vector3 = route[i]
		var flat: float = Vector2(to.x - from.x, to.z - from.z).length()
		var steps: int = maxi(1, ceili(flat / STEP_M))
		for k: int in range(1, steps + 1):
			var p: Vector3 = from.lerp(to, float(k) / float(steps))
			p = probe.footing(p.x, p.z)
			if i == route.size() - 1 and k == steps:
				p = to
			if p.distance_to(out[out.size() - 1]) > 0.05:
				out.append(p)
	return out
