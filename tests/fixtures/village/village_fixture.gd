class_name VillageFixture
extends RefCounted
## Stand-in places for the village (M3-06) while the exported ones (content/places, P3-103) are not there: homes at the POI centres
## of content_src/world/pois.json with the door towards the well, the other spots spread round the village. Flat ground at y = 0.

const DOOR_SCENE: String = "res://scenes/world/props/village_door_flat.tscn"
const DOOR_FROM_OUTSIDE_M: float = 1.2      # the door plane, seen from the spot in front of it
const OUTSIDE_M: float = 3.0                # the spot in front of the door, from the middle of the house

const HOMES: Dictionary[StringName, String] = {
	&"plc_home_house_1": "poi_house_1", &"plc_home_house_2": "poi_house_2", &"plc_home_house_3": "poi_house_3",
	&"plc_home_house_4": "poi_house_4", &"plc_home_house_5": "poi_house_5", &"plc_home_house_6": "poi_house_6",
	&"plc_home_house_7": "poi_house_7", &"plc_home_house_8": "poi_house_8", &"plc_home_square_row_1": "poi_square_row_1",
	&"plc_home_square_row_2": "poi_square_row_2", &"plc_home_square_row_3": "poi_square_row_3",
	&"plc_home_square_row_4": "poi_square_row_4", &"plc_home_square_row_5": "poi_square_row_5", &"plc_home_baker": "poi_baker",
	&"plc_home_smith": "poi_smith", &"plc_home_herbalist": "poi_herbalist", &"plc_home_housekeeper": "poi_housekeeper",
	&"plc_home_priest_house": "poi_priest_house", &"plc_home_rectory": "poi_rectory",
}
## Open places: x, z, room_for.
const OPEN: Dictionary[StringName, Vector3] = {
	&"plc_well": Vector3(2.0, 2.0, 3), &"plc_market_1": Vector3(-6.0, 6.0, 2), &"plc_market_2": Vector3(6.0, 6.0, 2),
	&"plc_market_3": Vector3(-6.0, -6.0, 2), &"plc_market_4": Vector3(6.0, -6.0, 2),
	&"plc_talk_1a": Vector3(14.0, -4.0, 1), &"plc_talk_1b": Vector3(15.3, -4.0, 1), &"plc_talk_2a": Vector3(-14.0, -4.0, 1),
	&"plc_talk_2b": Vector3(-15.3, -4.0, 1), &"plc_talk_3a": Vector3(14.0, 10.0, 1), &"plc_talk_3b": Vector3(15.3, 10.0, 1),
	&"plc_talk_4a": Vector3(-14.0, 10.0, 1), &"plc_talk_4b": Vector3(-15.3, 10.0, 1), &"plc_talk_5a": Vector3(4.0, -18.0, 1),
	&"plc_talk_5b": Vector3(5.3, -18.0, 1), &"plc_talk_6a": Vector3(-4.0, 22.0, 1), &"plc_talk_6b": Vector3(-2.7, 22.0, 1),
	&"plc_inn_common": Vector3(20.0, 96.0, 12), &"plc_inn_counter": Vector3(14.0, 96.0, 2), &"plc_forge_work": Vector3(42.0, 26.0, 2),
	&"plc_bakery_front": Vector3(-23.0, 22.0, 3), &"plc_herb_garden_1": Vector3(-66.0, 46.0, 1),
	&"plc_herb_garden_2": Vector3(-68.0, 56.0, 1), &"plc_churchyard": Vector3(-10.0, -36.0, 4), &"plc_church_door": Vector3(0.0, -28.0, 4),
	&"plc_field_1": Vector3(-36.0, -48.0, 3), &"plc_field_2": Vector3(38.0, 44.0, 3), &"plc_field_3": Vector3(40.0, -26.0, 3),
	&"plc_field_4": Vector3(-44.0, 36.0, 3), &"plc_watch_gate": Vector3(0.0, 112.0, 2), &"plc_watch_square": Vector3(-4.0, -2.0, 2),
	&"plc_watch_church": Vector3(8.0, -28.0, 2), &"plc_watch_inn": Vector3(22.0, 82.0, 2),
}
const HOME_ROOM: int = 3


static func places() -> Dictionary[StringName, PlaceDef]:
	var out: Dictionary[StringName, PlaceDef] = {}
	for id: StringName in OPEN:
		var v: Vector3 = OPEN[id]
		var p: PlaceDef = PlaceDef.new()
		p.id = id
		p.position = Vector3(v.x, 0.0, v.y)
		p.room_for = int(v.z)
		out[id] = p
	var pois: Dictionary[String, Vector2] = {}
	var parsed: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://content_src/world/pois.json"))
	for entry: Variant in JsonUtil.get_array(parsed, "pois"):
		var poi: Dictionary = entry
		pois[JsonUtil.get_string(poi, "id")] = Vector2(JsonUtil.get_float(poi, "x"), JsonUtil.get_float(poi, "z"))
	for id: StringName in HOMES:
		var at: Vector2 = pois[HOMES[id]]
		var toward: Vector2 = -at.normalized()
		var p: PlaceDef = PlaceDef.new()
		p.id = id
		p.position = Vector3(at.x, 0.0, at.y)
		p.outside = p.position + Vector3(toward.x, 0.0, toward.y) * OUTSIDE_M
		p.indoors = true
		p.door_id = StringName("door_fixture_%s" % String(id).trim_prefix("plc_home_"))
		p.room_for = HOME_ROOM
		out[id] = p
	_add_the_rest(out)
	return out


## Every other exported place a schedule may name (the 66 souls' work spots), stood in round the well: the houses all face it, so
## a straight stand-in way from a house passes by its door. A place out of the village stays where it really is, without a door.
static func _add_the_rest(out: Dictionary[StringName, PlaceDef]) -> void:
	var round_well: int = 0
	for res: Resource in Content.all_of(PlaceDef):
		var real: PlaceDef = res as PlaceDef
		if not String(real.id).begins_with("plc_") or out.has(real.id):
			continue
		var p: PlaceDef = PlaceDef.new()
		p.id = real.id
		p.facing = real.facing
		p.indoors = real.indoors
		p.room_for = real.room_for
		if real.indoors:
			p.position = Vector3(real.position.x, 0.0, real.position.z)
		else:
			var a: float = float(round_well) * 2.4                  # a sunflower's spread: no two near each other
			p.position = Vector3(sin(a), 0.0, cos(a)) * (3.0 + 1.0 * sqrt(float(round_well)))
			round_well += 1
		p.outside = p.position
		out[p.id] = p


## The village is wider than the combat arena and has no navigation mesh there, so people walk straight: the arena's walls, ramps
## and crates, which are no part of it, must not be in the way. Call before laying the village's own ground.
static func clear_arena(arena: Node) -> void:
	for n: Node in arena.find_children("*", "StaticBody3D", true, false):
		(n as StaticBody3D).collision_layer = 0


## A locked house door for every indoor place of `places`, under `parent`: across the way from `outside` to `position`.
static func doors(parent: Node3D, list: Dictionary[StringName, PlaceDef]) -> Dictionary[StringName, Door]:
	var out: Dictionary[StringName, Door] = {}
	var packed: PackedScene = load(DOOR_SCENE) as PackedScene
	for id: StringName in list:
		var p: PlaceDef = list[id]
		if not p.indoors or p.door_id == &"":
			continue
		var inward: Vector3 = (p.position - p.outside).normalized()
		var side: Vector3 = Vector3(-inward.z, 0.0, inward.x)
		var door: Door = packed.instantiate() as Door
		door.door_id = p.door_id
		door.locked = true
		door.position = p.outside + inward * DOOR_FROM_OUTSIDE_M - side * 0.51
		door.rotation.y = atan2(-side.z, side.x)
		parent.add_child(door)
		out[p.door_id] = door
	return out
