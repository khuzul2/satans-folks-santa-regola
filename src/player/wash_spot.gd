class_name WashSpot
extends Interactable
## Where the blood comes off (game-design.md 6): a hold at the well on the square or at the basin of the inn room. Offered only to
## somebody who has blood on them. VillageWatch puts one on each with `place_all`; both are found in the placed scenes, not by
## world coordinates (the well is part of the square's building and stands at the square's own centre).

const WELL_POI: StringName = &"poi_square"
const INN_POI: StringName = &"poi_inn"
const BASIN_NODE: String = "Washbasin"
const PROMPT: StringName = &"PROMPT_WASH"
const WELL_NAME: StringName = &"WashWell"
const BASIN_NAME: StringName = &"WashBasin"
## The reach of each, a little wider than the thing itself so that the eye's ray meets it before the stone or the wood.
const WELL_SIZE: Vector3 = Vector3(2.6, 1.6, 2.6)
const BASIN_SIZE: Vector3 = Vector3(0.8, 1.2, 0.75)


static func make(spot_name: StringName, size: Vector3) -> WashSpot:
	var s: WashSpot = WashSpot.new()
	s.name = String(spot_name)
	s.prompt_key = PROMPT
	s.hold_time = (load(VillageTuning.PATH) as VillageTuning).wash_hold_s
	var shape: CollisionShape3D = CollisionShape3D.new()
	var box: BoxShape3D = BoxShape3D.new()
	box.size = size
	shape.shape = box
	shape.position = Vector3(0.0, size.y * 0.5, 0.0)
	s.add_child(shape)
	s.condition = func(_actor: Node) -> bool: return Game.state.player.blood > 0.0
	s.interacted.connect(func(actor: Node) -> void:
		var player: Player = actor as Player
		if player != null:
			player.blood_on.wash())
	return s


static func place_all(loader: PlaceLoader) -> void:
	var square: Node3D = loader.place(WELL_POI)
	if square != null and square.get_node_or_null(String(WELL_NAME)) == null:
		square.add_child(make(WELL_NAME, WELL_SIZE))
	var inn: Node3D = loader.place(INN_POI)
	var basin: Node = inn.find_child(BASIN_NODE, true, false) if inn != null else null
	if basin != null and basin.get_node_or_null(String(BASIN_NAME)) == null:
		basin.add_child(make(BASIN_NAME, BASIN_SIZE))
