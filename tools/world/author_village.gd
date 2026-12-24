class_name AuthorVillage
extends Node
## Authors the village places (M1-10) as source scenes content_src/buildings/<poi id>.tscn:
## kit modules, props, doors and lights, one scene per POI, in the frame of VillageBuilder
## (origin = POI centre where the lane ends, door side towards +Z; PlaceLoader turns it by the POI's yaw).
## tools/world/bake_buildings.gd merges them into scenes/world/buildings and scenes/world/poi.
## Run: python tools/gd.py tool res://tools/world/author_village.tscn [-- --only=poi_baker]
## then: python tools/gd.py tool res://tools/world/bake_buildings.tscn
## Landmarks (art-direction.md 7, identity rule): church tower, forge glow, herbalist's hanging bundles.

const SRC_DIR: String = "res://content_src/buildings/"
const LAMP_WARM: Color = Color(1.0, 0.68, 0.34)
const FORGE_FIRE: Color = Color(1.0, 0.42, 0.14)
## Half the side of the tower's stone corner posts.
const TOWER_POST_HALF: float = 0.25
## Where the glass of the kit piece fp/lantern-wall sits from its foot, and the size of its glowing pane.
const WALL_LANTERN_GLASS: Vector3 = Vector3(0.0, 0.3, 0.82)
const WALL_LANTERN_PANE: Vector2 = Vector2(0.22, 0.3)
const WALL_LANTERN_FLOOR: Vector3 = Vector3(0.0, 0.14, 0.82)
const WALL_LANTERN_BASE: Vector2 = Vector2(0.22, 0.22)
const TOWER_LANTERN_ENERGY: float = 8.0
const TOWER_LANTERN_RANGE: float = 30.0
## The smithy's lantern on an arm from its front left post, and the light it gives (the former fill light of the open
## front, moved outside the gable so that the roof's edge and the trees catch it). The arm lies on the post's top and
## reaches this far from its middle, clear of the roof's overhang, with a brace below it.
const FORGE_ARM_LEN: float = 2.05
const FORGE_ARM_UP: float = 3.2             # the arm's top: its underside is the post's top
const FORGE_BRACE_RUN: float = 0.95
const FORGE_BRACE_DROP: float = 0.7
const FORGE_LANTERN_ENERGY: float = 3.7
const FORGE_LANTERN_RANGE: float = 14.0

## Where the market cross stands: at least 3.6 m stay free between its steps and whatever is next to it, on every side.
const MARKET_CROSS: Vector3 = Vector3(-5.8, 0.0, -1.4)
const MARKET_CROSS_SCALE: float = 0.93
## Hides beside the stalls: kind, place, yaw, scale. The first two hang from the start.
const HIDES: Array[Array] = [
	["hide_frame_a", Vector3(-6.4, 0.0, -7.4), 28.0, 1.0],
	["hide_frame_c", Vector3(11.9, 0.0, -7.2), -22.0, 1.0],
	["hide_frame_b", Vector3(-12.9, 0.0, -1.5), 74.0, 1.05],
	["hide_frame_a", Vector3(4.3, 0.0, -11.3), 9.0, 0.94],
	["hide_frame_b", Vector3(13.7, 0.0, -2.6), -58.0, 1.0],
	["hide_frame_c", Vector3(-7.4, 0.0, -14.7), 31.0, 0.9],
	["hide_frame_a", Vector3(-13.7, 0.0, -5.7), 52.0, 1.06],
]
## The bell tower in the frame of the church, half its side, its storeys below the belfry.
const TOWER: Vector3 = Vector3(-7.0, 0.0, -6.0)
const TOWER_HALF: float = 3.0
const TOWER_STOREYS: int = 3
const STOREY: float = 3.0
const TOWER_CAP_UP: float = 1.2
## Small openings of the tower: (storey, side, bay), true = lit at night. Side 0 looks to the yard, 1 to the nave, 2 back, 3 north.
const TOWER_SLITS: Dictionary[Vector3i, bool] = {
	Vector3i(1, 0, 1): false, Vector3i(2, 0, 0): true, Vector3i(1, 3, 2): false, Vector3i(2, 3, 1): true, Vector3i(2, 1, 1): true,
	Vector3i(2, 2, 1): true}
## Buttresses round the tower's foot: place from its middle, yaw, scale. None on the west side, where graves
## lie (graves.json), and none in front: the lane to the priest's house runs there.
const BUTTRESSES: Array[Array] = [
	[Vector3(-2.3, 0.0, -3.2), 180.0, 1.04],
	[Vector3(2.1, 0.0, -3.2), 180.0, 0.9]]
const TOWER_BUTTRESS_UP: float = 7.0
## The corner stones are solid from above a head on (the lantern hangs from one of them): below, the walls behind them stop a body and
## the lane to the priest's house keeps its width.
const TOWER_CORNER_HALF: float = 0.27
const TOWER_CORNER_FROM: float = 2.4
const GRAVES: String = "res://content_src/world/graves.json"
const OWN_MOUND: Array[String] = ["grave_cross_a", "grave_cross_b", "grave_cross_e"]
## Over the hole of the crypt stair: the quads of the terrain that touch it are missing from x 7 to 11, z 7 to 13 in the frame of the yard.
## It ends right behind the hole in the south: there the ground falls away and more would stand out as a ledge.
## Whoever builds the crypt stair takes this cover away (P3-90).
const CRYPT_AT: Vector3 = Vector3(9.0, 0.0, 9.885)
const CRYPT_COVER: Vector3 = Vector3(4.5, 0.4, 6.27)
const GRAVE_CROSS_SOLID: Vector3 = Vector3(0.5, 0.95, 0.22)
## Running numbers of the pieces whose names saves, rules and tests know.
const FIRST_SQUARE_LANTERN: int = 5
const ALTAR_LIGHT: int = 68
const TOWER_DOOR: int = 77
const BELFRY_LAMP: int = 179
const TOWER_LANTERN: int = 185
const PORCH_LAMP: int = 189
const FIRST_YARD_LANTERN: int = 112
## The posts' iron lantern is smaller than the inn's, which guides from the road: about the size of the kit's candle lantern it took the place of.
const POST_LANTERN_SCALE: float = 0.75

var _only: String = ""
var _failed: bool = false


func _ready() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--only="):
			_only = arg.substr(7)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(SRC_DIR))
	var ok: bool = _author_all()
	get_tree().quit(0 if ok and not _failed else 1)


func _wanted(id: String) -> bool:
	return _only == "" or _only == id


func _write(b: VillageBuilder, id: String) -> bool:
	var ok: bool = b.save(SRC_DIR + id + ".tscn")
	b.root.free()
	print("[AUTHOR] %s ok=%s" % [id, ok])
	return ok


func _author_all() -> bool:
	var ok: bool = true
	var jobs: Array[String] = ["poi_square", "poi_church", "poi_smith", "poi_herbalist"]
	var parts: Dictionary[String, String] = {
		"poi_square": "market", "poi_church": "yard", "poi_smith": "yard", "poi_herbalist": "garden"}
	for id: String in jobs:
		if not _wanted(id):
			continue
		var b: VillageBuilder = VillageBuilder.new(id)
		var part_id: String = id + "__" + parts[id]
		var p: VillageBuilder = VillageBuilder.new(part_id)
		match id:
			"poi_square":
				_square(b, p)
			"poi_church":
				_church(b, p)
			"poi_smith":
				_smith(b, p)
			"poi_herbalist":
				_herbalist(b, p)
		ok = _write(b, id) and ok
		ok = _write(p, part_id) and ok
		if id == "poi_square":
			var h: VillageBuilder = VillageBuilder.new("poi_square__hides")
			_hides(h)
			ok = _write(h, "poi_square__hides") and ok
	for spec: VillageHouses.Spec in _house_specs():
		if _wanted(spec.poi):
			var hb: VillageBuilder = VillageBuilder.new(spec.poi)
			VillageHouses.build(hb, spec)
			_door_dressing(hb, spec)
			ok = _write(hb, spec.poi) and ok
	return ok


# ----------------------------------------------------------------------------------------------- houses

## Ten footprints and four wall mixes (plaster, brick, half-timber, brick-base), three heights.
func _house_specs() -> Array[VillageHouses.Spec]:
	var out: Array[VillageHouses.Spec] = []
	var s: VillageHouses.Spec
	# Baker: long plaster house on a brick base, arched, big chimney for the oven, lit windows.
	s = VillageHouses.make("poi_baker", 6, 6, 1, "base")
	s.arch = true
	s.door_i = 1
	s.chimney = 3
	s.chimney_x = 1.5
	s.lit = 0.8
	s.shutters = "open"
	out.append(s)
	# Priest's house: tidy plaster cottage next to the church, shutters closed, one light.
	s = VillageHouses.make("poi_priest_house", 6, 6, 1, "plaster")
	s.door_i = 1
	s.corner_brick = true
	s.density = 0.7
	s.lit = 0.6
	s.shutters = "mix"
	out.append(s)
	# Housekeeper: small half-timbered house.
	s = VillageHouses.make("poi_housekeeper", 4, 6, 1, "grid")
	s.door_i = 1
	s.arch = true
	s.lit = 0.5
	s.shutters = "mix"
	out.append(s)
	# Rectory: the grand house, two storeys, brick below and plaster above, arched, chimney.
	s = VillageHouses.make("poi_rectory", 8, 10, 2, "brick")
	s.style_up = "plaster"
	s.arch = true
	s.door_i = 2
	s.chimney = 3
	s.chimney_x = -2.5
	s.density = 0.75
	s.lit = 0.5
	s.shutters = "open"
	out.append(s)
	# The square's row (PM1-F2): five fronts at the ring of the square, doors towards the well.
	s = VillageHouses.make("poi_square_row_1", 6, 8, 2, "plaster")
	s.style_up = "grid"
	s.door_i = 1
	s.chimney = 3
	s.chimney_x = 1.5
	s.lit = 0.6
	s.shutters = "open"
	out.append(s)
	s = VillageHouses.make("poi_square_row_2", 8, 6, 1, "brick")
	s.ridge_x = true
	s.arch = true
	s.door_i = 2
	s.lit = 0.5
	s.shutters = "mix"
	out.append(s)
	s = VillageHouses.make("poi_square_row_3", 6, 6, 2, "grid")
	s.style_up = "plaster"
	s.door_i = 1
	s.chimney = 3
	s.chimney_x = -1.5
	s.lit = 0.5
	s.shutters = "open"
	out.append(s)
	s = VillageHouses.make("poi_square_row_4", 8, 8, 1, "base")
	s.arch = true
	s.door_i = 1
	s.lit = 0.4
	s.shutters = "mix"
	out.append(s)
	s = VillageHouses.make("poi_square_row_5", 6, 6, 2, "plaster")
	s.style_up = "brick"
	s.door_i = 2
	s.chimney = 3
	s.chimney_x = 1.5
	s.lit = 0.5
	s.shutters = "open"
	out.append(s)
	# Houses 1..8
	s = VillageHouses.make("poi_house_1", 4, 6, 1, "grid")
	s.door_i = 0
	s.shutters = "closed"
	out.append(s)
	s = VillageHouses.make("poi_house_2", 6, 8, 2, "plaster")
	s.style_up = "grid"
	s.door_i = 2
	s.shutters = "mix"
	s.chimney = 3
	s.chimney_x = -1.5
	out.append(s)
	s = VillageHouses.make("poi_house_3", 6, 6, 1, "brick")
	s.arch = true
	s.door_i = 0
	s.shutters = "closed"
	s.density = 0.5
	out.append(s)
	s = VillageHouses.make("poi_house_4", 4, 4, 1, "plaster")
	s.door_i = 1
	s.shutters = "open"
	s.awning = false
	out.append(s)
	s = VillageHouses.make("poi_house_5", 10, 6, 1, "base")
	s.ridge_x = true
	s.door_i = 3
	s.shutters = "mix"
	s.chimney = 3
	s.chimney_x = 0.0
	out.append(s)
	s = VillageHouses.make("poi_house_6", 8, 8, 1, "brick")
	s.arch = true
	s.door_i = 1
	s.shutters = "closed"
	s.density = 0.5
	out.append(s)
	s = VillageHouses.make("poi_house_7", 4, 8, 1, "brick")
	s.door_i = 1
	s.shutters = "open"
	s.awning = false
	out.append(s)
	s = VillageHouses.make("poi_house_8", 8, 6, 1, "grid")
	s.ridge_x = true
	s.arch = true
	s.door_i = 1
	s.shutters = "mix"
	out.append(s)
	return out


## Barrels, crates, a bucket or hay beside the door: a different set at every house.
func _door_dressing(b: VillageBuilder, s: VillageHouses.Spec) -> void:
	var side: float = 1.0 if VillageBuilder.hash01(s.seed, 5) < 0.5 else -1.0
	var x: float = side * (s.w * 0.5 + 0.7)
	var z: float = s.front_z + 0.6
	var pick: int = int(VillageBuilder.hash01(s.seed, 9) * 4.0)
	match pick:
		0:
			b.mod("fp/barrel", Vector3(x, 0.0, z), 20.0)
			b.mod("fp/barrel", Vector3(x + side * 0.8, 0.0, z - 0.1), 80.0)
		1:
			b.mod("fp/crate-wooden", Vector3(x, 0.0, z), 15.0, 0.9)
			b.mod("fp/bucket-wooden-1", Vector3(x + side * 0.7, 0.0, z + 0.3), 0.0)
		2:
			b.mod("gy/hay-bale", Vector3(x, 0.0, z), 30.0, 1.6)
			b.mod("fp/barrel", Vector3(x + side * 1.0, 0.0, z - 0.2), 0.0)
		_:
			b.mod("fp/farm-crate-apple", Vector3(x, 0.0, z), 10.0, 1.2)
			b.mod("fp/crate-wooden", Vector3(x + side * 0.9, 0.0, z - 0.2), 40.0, 0.8)
	# A lantern by the door on some houses: a warm point of light for the lane at night.
	if VillageBuilder.hash01(s.seed, 13) < 0.5:
		var lamp_at: Vector3 = Vector3(-side * (s.w * 0.5 - 0.6), 2.2, s.front_z + 0.5)
		if s.thatch:
			# Under low thatch: smaller, on a board on the corner post, wholly below the straw and turned so that its arm shows and
			# the glass hangs where the light is.
			var post: float = -side * (s.w * 0.5 - 0.02)
			var face: float = s.front_z + (0.21 if s.style == "brick" or s.corner_brick else 0.12)
			b.mod("fp/lantern-wall", Vector3(post, 1.2, face + 0.105), 54.0 * side, 0.55)
			b.extra = true
			b.box(Vector3(0.17, 0.62, 0.09), Vector3(post, 1.68, face + 0.035), "mat_timber", 0.0, false)
			b.extra = false
		else:
			b.mod("fp/lantern-wall", Vector3(lamp_at.x, 1.4, s.front_z + 0.12), 0.0, 1.0)
		b.lamp(lamp_at, LAMP_WARM, 2.5, 10.0, "door_lamp")


# ----------------------------------------------------------------------------------------------- square

func _lantern_post(b: VillageBuilder, x: float, z: float, yaw: float) -> void:
	b.box(Vector3(0.16, 3.3, 0.16), Vector3(x, 1.65, z), "mat_timber")
	var glass: Vector3 = _arm_lantern(b, Vector3(x, 3.25, z), yaw, 1.1)
	b.lamp(glass, LAMP_WARM, 5.0, 18.0, "street_lamp")


## A timber arm of `length` out of the middle of a post, its top at `top`.y, turned by `yaw` (0 = towards +X), and an iron
## lantern hanging under its end. Returns where the light belongs, in the glass.
func _arm_lantern(b: VillageBuilder, top: Vector3, yaw: float, length: float, solid: bool = false) -> Vector3:
	var out: Vector3 = Basis(Vector3.UP, deg_to_rad(yaw)) * Vector3.RIGHT
	b.box(Vector3(length, 0.1, 0.1), top + out * (length * 0.5) - Vector3(0.0, 0.05, 0.0), "mat_timber", yaw, solid)
	var at: Vector3 = top + out * (length - 0.05)
	var glass: Vector3 = Vector3(at.x, top.y - 0.43, at.z)
	b.iron_lantern(Vector3(at.x, top.y - 0.47, at.z), top.y - 0.08, yaw, POST_LANTERN_SCALE)
	return glass - Vector3(0.0, 0.02, 0.0)


func _square(b: VillageBuilder, m: VillageBuilder) -> void:
	# The terrain splat is already cobble inside the square (A channel of the splat map); no overlay needed.
	b.mod("mv/well", Vector3.ZERO, 0.0, 2.0)
	# Market stands on the north-west and north-east sides, an empty cart, a wagon.
	m.mod("mv/market-stand-1", Vector3(-9.5, 0.0, -7.0), 25.0, 2.2)
	m.mod("mv/market-stand-1", Vector3(9.0, 0.0, -8.0), -20.0, 2.2)
	m.mod("mv/market-stand-1", Vector3(-12.0, 0.0, 1.8), 80.0, 2.2)   # PM1-R3-W: was z 4.5, in the herbalist-to-square lane
	m.mod("mv/market-stand-1", Vector3(12.8, 0.0, 0.5), -85.0, 2.2)
	m.mod("mv/market-stand-1", Vector3(6.5, 0.0, -12.5), 10.0, 2.2)
	m.mod("fp/stall-cart-empty", Vector3(10.0, 0.0, 7.5), -60.0)
	m.mod("mk/prop-wagon", Vector3(-6.5, 0.0, 10.5), 15.0)
	m.forged("pillory", Vector3(5.5, 0.0, -3.5), 160.0)
	# Stacks of goods round the stands.
	m.mod("fp/barrel", Vector3(-7.4, 0.0, -9.6), 10.0)
	m.mod("fp/barrel", Vector3(-6.7, 0.0, -9.2), 60.0)
	m.mod("fp/crate-wooden", Vector3(-11.2, 0.0, -5.6), 30.0, 0.9)
	m.mod("fp/crate-wooden", Vector3(11.4, 0.0, -9.6), 5.0, 0.9)
	m.mod("fp/farm-crate-apple", Vector3(7.5, 0.0, -9.8), 20.0, 1.3)
	m.mod("fp/barrel-apples", Vector3(12.2, 0.0, 5.0), 0.0)
	m.mod("gy/hay-bale", Vector3(12.4, 0.0, 9.2), 40.0, 1.6)
	m.mod("gy/hay-bale", Vector3(13.2, 0.0, 8.4), 70.0, 1.6)
	# The market cross on its worn steps (MOOD-8), the square's second landmark.
	b.extra = true
	b.forged("market_cross", MARKET_CROSS, 24.0, MARKET_CROSS_SCALE)
	b.extra = false
	b.number(FIRST_SQUARE_LANTERN)
	# Enclosure (PM1-F2): the row houses poi_square_row_1..5 close the ring at ~18 m; stalls, carts and crates fill the
	# gaps beside the lane mouths so that the open cobble reads as a 36 m room, not a car park.
	m.mod("mv/market-stand-1", Vector3(-15.5, 0.0, -9.5), 55.0, 2.2)
	m.mod("mv/market-stand-1", Vector3(15.0, 0.0, -6.5), -60.0, 2.2)
	m.mod("mv/market-stand-1", Vector3(15.6, 0.0, 11.5), -120.0, 2.2)
	m.mod("mv/market-stand-1", Vector3(-4.5, 0.0, -16.5), 0.0, 2.2)
	m.mod("fp/stall-cart-empty", Vector3(-15.8, 0.0, 15.5), 150.0)
	m.mod("fp/stall-cart-empty", Vector3(3.5, 0.0, -17.0), 175.0)
	m.mod("mk/prop-wagon", Vector3(16.5, 0.0, -13.0), -40.0)
	m.mod("fp/barrel", Vector3(-15.2, 0.0, -11.0), 10.0)
	m.mod("fp/crate-wooden", Vector3(-16.4, 0.0, -8.2), 30.0, 0.9)
	m.mod("fp/crate-wooden", Vector3(-16.9, 0.0, -9.0), 80.0, 0.9)
	m.mod("fp/barrel", Vector3(16.4, 0.0, -5.0), 40.0)
	m.mod("fp/farm-crate-apple", Vector3(16.4, 0.0, 10.2), 20.0, 1.3)
	m.mod("gy/hay-bale", Vector3(-16.6, 0.0, 17.0), 30.0, 1.6)
	m.mod("fp/crate-wooden", Vector3(5.0, 0.0, -15.6), 15.0, 0.9)
	# Three street lanterns carry the square at night.
	_lantern_post(b, -12.5, 10.5, 0.0)
	_lantern_post(b, 12.5, 11.0, 180.0)
	_lantern_post(b, -3.5, -13.0, 90.0)


# ----------------------------------------------------------------------------------------------- church

## Raw hides on their frames beside the stalls (MOOD-8), in the order in which they appear. HideFrames shows as many as the Shadow asks for.
func _hides(b: VillageBuilder) -> void:
	var frames: HideFrames = HideFrames.new()
	frames.name = "HideFrames"
	b.root.add_child(frames)
	frames.owner = b.root
	for i: int in range(HIDES.size()):
		var row: Array = HIDES[i]
		var kind: String = row[0]
		var frame: Node3D = (load(VillageBuilder.FORGED_PROPS + kind + ".tscn") as PackedScene).instantiate() as Node3D
		frame.name = "hide_%d" % (i + 1)
		var yaw: float = row[2]
		var scl: float = row[3]
		frame.position = row[1]
		frame.rotation_degrees.y = yaw
		frame.scale = Vector3.ONE * scl
		frames.add_child(frame)
		frame.owner = b.root


func _church_bays_side(b: VillageBuilder, x: float, yaw: float, z_from: float, z_to: float, plain: int = 1) -> void:
	# Along a long wall: `plain` closed bays, then gothic arch windows 4 m wide, a buttress column between.
	var z: float = z_from
	for i: int in range(plain):
		if i == 0:
			b.mod("ru/wall", Vector3(x, 0.0, z - 1.0), yaw)
			b.mod("ru/wall", Vector3(x, 2.0, z - 1.0), yaw)
		else:                                  # behind the tower, seen only from the dim nave: plain stone, each bay set a little apart
			b.box(Vector3(0.34 + 0.05 * (i % 2), 4.0, 2.02), Vector3(x + 0.015 * (i % 3), 2.0, z - 1.0), "mat_ruin_stone")
		z -= 2.0
	while z - 4.0 >= z_to - 0.01:
		b.mod("ru/wall-arch-gothic", Vector3(x, 0.0, z - 2.0), yaw)
		var inward: float = -1.0 if x > 0.0 else 1.0
		var pane: Vector3 = Vector3(x + inward * 0.12, 1.3, z - 2.0)
		b.glow(Vector2(2.1, 2.3), pane, yaw, "window_glow")
		z -= 4.0
		b.box(Vector3(0.5, 4.0, 0.5), Vector3(x + (0.22 if x > 0.0 else -0.22), 2.0, z), "mat_ruin_stone")


func _church(b: VillageBuilder, y: VillageBuilder) -> void:
	var z0: float = -1.0
	var nave_end: float = -15.0
	# Plinth and floor of the nave and tower.
	b.box(Vector3(8.6, 0.5, 14.6), Vector3(0.0, -0.15, (z0 + nave_end) * 0.5), "mat_church_stone")
	for ix: int in range(4):
		for iz: int in range(7):
			b.mod("mk/floor-uneven-brick", Vector3(-3.0 + 2.0 * ix, 0.12, z0 - 1.0 - 2.0 * iz))
	# Nave walls: ruins stone, 4 m high.
	_church_bays_side(b, 4.0, 90.0, z0, nave_end)
	_church_bays_side(b, -4.0, 270.0, z0, nave_end, 5)       # the tower stands against the first bays: one window is left behind it
	# East wall behind the altar, with one arch window.
	b.mod("ru/wall", Vector3(3.0, 0.0, nave_end), 180.0)
	b.mod("ru/wall", Vector3(3.0, 2.0, nave_end), 180.0)
	b.mod("ru/wall", Vector3(-3.0, 0.0, nave_end), 180.0)
	b.mod("ru/wall", Vector3(-3.0, 2.0, nave_end), 180.0)
	b.mod("ru/wall-arch-gothic", Vector3(0.0, 0.0, nave_end), 180.0)
	b.glow(Vector2(2.1, 2.3), Vector3(0.0, 1.3, nave_end + 0.12), 180.0, "window_glow")
	# West front with the great doors, closed.
	b.mod("ru/wall", Vector3(3.0, 0.0, z0), 0.0)
	b.mod("ru/wall", Vector3(3.0, 2.0, z0), 0.0)
	b.mod("ru/wall", Vector3(-3.0, 0.0, z0), 0.0)
	b.mod("ru/wall", Vector3(-3.0, 2.0, z0), 0.0)
	b.mod("ru/wall-arch-gothic", Vector3(0.0, 0.0, z0), 0.0)
	b.mod("ru/doors-gothic-arch", Vector3(0.0, 0.0, z0), 0.0)
	b.box(Vector3(4.4, 0.16, 1.6), Vector3(0.0, 0.0, z0 + 0.55), "mat_church_stone")
	# Altar and candles inside, seen through the windows.
	b.mod("gy/altar-stone", Vector3(0.0, 0.1, nave_end + 1.4), 0.0, 2.0)
	b.mod("ru/candles-1", Vector3(-0.7, 1.0, nave_end + 1.4), 0.0)
	b.number(ALTAR_LIGHT)
	b.lamp(Vector3(0.0, 2.2, nave_end + 2.5), LAMP_WARM, 3.5, 14.0, "altar_light")
	b.lamp(Vector3(0.0, 2.6, -6.0), LAMP_WARM, 3.0, 14.0, "nave_light")
	# Roof and gables.
	b.mod("mk/roof-round-tiles-8x14", Vector3(0.0, 4.6, (z0 + nave_end) * 0.5), 0.0)
	b.mod("mk/roof-front-brick8", Vector3(0.0, 4.1, z0), 0.0)
	b.mod("mk/roof-front-brick8", Vector3(0.0, 4.1, nave_end), 180.0)
	_tower(b, TOWER)
	_churchyard(y)
	b.number(PORCH_LAMP)
	b.lamp(Vector3(2.2, 3.2, 2.5), LAMP_WARM, 4.8, 16.0, "porch_lamp")
	b.mod("fp/lantern-wall", Vector3(2.2, 2.2, z0 - 0.1), 0.0)


## The bell tower (MOOD-9): broad, low and heavy, three storeys of rough stone and a belfry under worn battlements, without a pointed
## roof. It stands against the north wall of the nave, 6 x 6 m, its door towards the yard. Few and small openings.
func _tower(b: VillageBuilder, at: Vector3) -> void:
	var half: float = TOWER_HALF
	b.extra = true
	b.box(Vector3(2.0 * half + 0.5, 0.5, 2.0 * half + 0.5), Vector3(at.x, -0.15, at.z), "mat_church_stone")
	for storey: int in range(TOWER_STOREYS + 1):
		var y: float = STOREY * storey
		for side: int in range(4):
			var yaw: float = 90.0 * side
			var turn: Basis = Basis(Vector3.UP, deg_to_rad(yaw))
			for i: int in range(3):
				var pos: Vector3 = Vector3(at.x, y, at.z) + turn * Vector3(2.0 * i - 2.0, 0.0, half)
				var middle: bool = i == 1
				if middle and storey == 0 and side == 0:
					b.mod("mk/wall-uneven-brick-door-round", pos, yaw)
					b.mod("mk/door-frame-round-wood-dark", pos, yaw)
					b.extra = false
					b.number(TOWER_DOOR)
					b.door(&"door_church_tower", pos + turn * Vector3(-0.56, 0.0, 0.0), yaw, true, true)
					b.extra = true
				elif middle and storey == TOWER_STOREYS:
					b.mod("mk/wall-arch", pos, yaw)
				elif TOWER_SLITS.has(Vector3i(storey, side, i)):
					b.mod("mk/wall-uneven-brick-window-thin-round", pos, yaw)
					b.mod("mk/window-thin-round1", pos, yaw)
					b.mod("mk/window-shutters-thin-round-closed", pos, yaw)
					if TOWER_SLITS[Vector3i(storey, side, i)]:
						b.glow(Vector2(0.9, 1.7), pos + turn * Vector3(0.0, 1.75, 0.22), yaw, "window_glow")
				else:
					b.mod("mk/wall-uneven-brick-straight", pos, yaw)
	# Long and short corner stones; two worn kinds, so that no two corners in view are the same.
	for side: int in range(4):
		var turn: Basis = Basis(Vector3.UP, deg_to_rad(90.0 * side))
		var corner: Vector3 = at + turn * Vector3(half, 0.0, half)
		b.scene("res://assets/forged/props/tower_quoins_%s.glb" % ("a" if side % 2 == 0 else "b"), corner, 90.0 * side)
		var points: PackedVector3Array = PackedVector3Array()
		for sx: float in [-TOWER_CORNER_HALF, TOWER_CORNER_HALF]:
			for sz: float in [-TOWER_CORNER_HALF, TOWER_CORNER_HALF]:
				points.append(Vector3(sx, 0.0, sz))
				points.append(Vector3(sx, STOREY * (TOWER_STOREYS + 1) - TOWER_CORNER_FROM, sz))
		b.hull(points, corner + Vector3(0.0, TOWER_CORNER_FROM, 0.0))
	# Buttresses where nothing passes: clear of the door, the lane to the priest's house, the nave and the lantern.
	for row: Array in BUTTRESSES:
		var foot: Vector3 = row[0]
		var facing: float = row[1]
		var scl: float = row[2]
		b.model("res://assets/forged/props/tower_buttress.glb", at + foot, facing, Vector3(1.0, TOWER_BUTTRESS_UP, 1.05), scl, true)
	# Belfry: an arch on every side, the bell inside.
	var by: float = STOREY * TOWER_STOREYS
	for ix: int in range(3):
		for iz: int in range(3):
			b.mod("mk/floor-wood-dark", Vector3(at.x - 2.0 + 2.0 * ix, by, at.z - 2.0 + 2.0 * iz))
	b.box(Vector3(2.0 * half - 0.4, 0.24, 0.24), Vector3(at.x, by + 2.55, at.z), "mat_timber")
	b.mod("mv/bell", Vector3(at.x, by + 1.25, at.z), 0.0, 1.6)
	var top: float = by + STOREY
	b.scene("res://assets/forged/props/tower_cap.glb", Vector3(at.x, top, at.z))
	# A course of stone closes the gap between the walls and the ledge, and the joint above it: without it the sky showed through as bright slits.
	for side: int in range(4):
		var turn: Basis = Basis(Vector3.UP, deg_to_rad(90.0 * side))
		b.box(Vector3(2.0 * half, 0.56, 0.30), Vector3(at.x, top + 0.21, at.z) + turn * Vector3(0.0, 0.0, half - 0.1), "mat_church_stone", 90.0 * side)
	var out: float = half + 0.4
	b.hull(PackedVector3Array([
			Vector3(-out, 0.0, -out), Vector3(out, 0.0, -out), Vector3(out, 0.0, out), Vector3(-out, 0.0, out),
			Vector3(-out, TOWER_CAP_UP, -out), Vector3(out, TOWER_CAP_UP, -out), Vector3(out, TOWER_CAP_UP, out), Vector3(-out, TOWER_CAP_UP, out)]),
			Vector3(at.x, top, at.z))
	# Lit belfry: an amber pane behind every arch and a strong lamp inside carry the tower through the night; a lantern hangs outside (VIS-6).
	for side: int in range(4):
		var out_dir: Vector3 = Basis(Vector3.UP, deg_to_rad(90.0 * side)) * Vector3(0.0, 0.0, 1.0)
		b.glow(Vector2(1.9, 2.5), Vector3(at.x, by + 1.5, at.z) + out_dir * (half - 0.45), 90.0 * side, "window_glow")
	b.extra = false
	b.number(BELFRY_LAMP)
	b.lamp(Vector3(at.x, by + 1.4, at.z), LAMP_WARM, 14.0, 38.0, "belfry_lamp")
	_tower_lantern(b, Vector3(at.x - half, by + 1.4, at.z + half + TOWER_POST_HALF))


## The kit's wall lantern on the front face of a tower corner post, under the eaves. `mount` is the bracket's foot on
## the stone. It lights the post, the upper wall and the eaves from below; the roof slopes are lit by the dormer lamp.
## A lantern on the spire itself had nothing to hang from: the roof is too wide there for a bracket (VIS-6).
func _tower_lantern(b: VillageBuilder, mount: Vector3) -> void:
	b.mod("fp/lantern-wall", mount, 0.0)
	var glass: Vector3 = mount + WALL_LANTERN_GLASS
	for yaw: float in [0.0, 90.0, 270.0]:
		b.glow(WALL_LANTERN_PANE, glass, yaw, "window_glow")
	# A flat card under the glass: from the lane the crossed upright cards alone read as a bright X.
	var base: MeshInstance3D = b.glow(WALL_LANTERN_BASE, mount + WALL_LANTERN_FLOOR, 0.0, "window_glow")
	base.rotation_degrees.x = 90.0
	b.number(TOWER_LANTERN)
	b.lamp(glass, LAMP_WARM, TOWER_LANTERN_ENERGY, TOWER_LANTERN_RANGE, "tower_lantern")


## Old earth before the graves whose cross has none of its own; every fifth has long sunk back into the ground.
func _mounds(b: VillageBuilder, graves: Array) -> void:
	for i: int in range(graves.size()):
		var grave: Dictionary = graves[i]
		if OWN_MOUND.has(JsonUtil.get_string(grave, "piece")) or i % 5 == 3:
			continue
		var yaw: float = JsonUtil.get_float(grave, "yaw")
		var along: Vector3 = Basis(Vector3.UP, deg_to_rad(yaw)) * Vector3(0.0, 0.0, 1.0)
		var at: Vector3 = Vector3(JsonUtil.get_float(grave, "x"), 0.0, JsonUtil.get_float(grave, "z")) + along * 1.15
		b.scene("res://assets/forged/props/grave_mound_%s.glb" % ("a" if VillageBuilder.hash01(i, 3, 5) < 0.5 else "b"), at,
				yaw + (VillageBuilder.hash01(i, 7, 2) - 0.5) * 14.0 + (180.0 if VillageBuilder.hash01(i, 1, 9) < 0.5 else 0.0), 0.9 + 0.2 * VillageBuilder.hash01(i, 4, 4))


func _churchyard(b: VillageBuilder) -> void:
	# Iron fence round the yard, a gate in front of the great doors, a path of cobbles.
	var x0: float = -13.0
	var x1: float = 13.0
	var z_front: float = 12.0
	var x: float = x0 + 0.5
	while x < x1:
		var gate: bool = absf(x) < 1.6
		if gate:
			if absf(x) < 0.6:
				b.mod("gy/iron-fence-border-gate", Vector3(x, 0.0, z_front), 180.0)
		else:
			b.mod("gy/iron-fence-border", Vector3(x, 0.0, z_front), 180.0)
		x += 1.0
	var z: float = -9.5
	while z < z_front:
		b.mod("gy/iron-fence-border", Vector3(x0, 0.0, z), 90.0)
		b.mod("gy/iron-fence-border", Vector3(x1, 0.0, z), 270.0)
		z += 1.0
	# The ground is churned mud with sunken cobbles in it (MOOD-6), no clean slab to the great doors. Poor wooden crosses and a few
	# old stones in broken rows; the free plots wait for later graves (LOOK-5).
	var yard: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(GRAVES))
	for entry: Variant in JsonUtil.get_array(yard, "graves"):
		var grave: Dictionary = entry
		var piece: String = JsonUtil.get_string(grave, "piece")
		var at: Vector3 = Vector3(JsonUtil.get_float(grave, "x"), 0.0, JsonUtil.get_float(grave, "z"))
		var yaw: float = JsonUtil.get_float(grave, "yaw")
		var scl: float = JsonUtil.get_float(grave, "scale", 1.0)
		if piece.begins_with("grave_cross"):
			b.model("res://assets/forged/props/%s.glb" % piece, at, yaw, GRAVE_CROSS_SOLID, scl)
		else:
			b.mod("gy/" + piece, at + Vector3(0.0, -0.06, 0.0), yaw, scl).rotation_degrees.z = yaw * 0.35      # sunk and leaning
	_mounds(b, JsonUtil.get_array(yard, "graves"))
	var count: int = 0
	for entry: Variant in JsonUtil.get_array(yard, "plots"):
		var plot: Array = entry
		count += 1
		b.marker("grave_plot_%d" % count, Vector3(JsonUtil.to_float(plot[0]), 0.0, JsonUtil.to_float(plot[1])), JsonUtil.to_float(plot[2]))
	b.mod("gy/cross-column", Vector3(-7.0, -0.1, 6.0), 8.0, 1.8)
	b.number(FIRST_YARD_LANTERN)
	_lantern_post(b, -2.6, 10.8, 0.0)
	_lantern_post(b, 2.6, 10.8, 180.0)
	b.scene("res://assets/forged/props/crypt_seal.glb", CRYPT_AT, 5.0)
	# The terrain is cut out here for the crypt stair that comes later (holes.json): until then flush earth covers it. Last, so that the
	# numbered names of the lamps stay.
	# It wears a copy of the ground's material: that goes by the place in the world, so mud, rain and puddles run on over the
	# cover. The terrain's own material is the terrain's alone (GroundMaterials).
	var saved: Error = GroundMaterials.save_cover(load(GroundMaterials.TERRAIN) as ShaderMaterial)
	if saved != OK:
		push_error("author_village: cannot write %s: %s" % [GroundMaterials.EARTH_COVER, error_string(saved)])
		_failed = true
	b.box(CRYPT_COVER, CRYPT_AT + Vector3(0.0, -CRYPT_COVER.y * 0.5 - 0.004, 0.0), GroundMaterials.EARTH_COVER)


# ----------------------------------------------------------------------------------------------- smith

func _smith(b: VillageBuilder, y: VillageBuilder) -> void:
	var z0: float = -1.0
	var depth: float = 6.0
	var zb: float = z0 - depth
	b.box(Vector3(6.5, 0.5, 6.5), Vector3(0.0, -0.15, z0 - 3.0 + 0.05), "mat_church_stone")
	for ix: int in range(3):
		for iz: int in range(3):
			b.mod("mk/floor-brick", Vector3(-2.0 + 2.0 * ix, 0.12, z0 - 1.0 - 2.0 * iz))
	# Brick back and side walls; the front stays open between two heavy posts.
	for i: int in range(3):
		b.mod("mk/wall-uneven-brick-straight", Vector3(-2.0 + 2.0 * i, 0.0, zb), 180.0)
	for i: int in range(3):
		var zz: float = z0 - 1.0 - 2.0 * i
		b.mod("mk/wall-uneven-brick-straight" if i != 1 else "mk/wall-uneven-brick-window-wide-flat", Vector3(3.0, 0.0, zz), 90.0)
		b.mod("mk/wall-uneven-brick-straight", Vector3(-3.0, 0.0, zz), 270.0)
		if i == 1:
			b.mod("mk/window-wide-flat1", Vector3(3.0, 0.0, zz), 90.0)
	b.box(Vector3(0.5, 3.06, 0.5), Vector3(3.0, 1.53, zb), "mat_church_stone", 0.0, false)
	b.box(Vector3(0.5, 3.06, 0.5), Vector3(-3.0, 1.53, zb), "mat_church_stone", 0.0, false)
	for sx: float in [-3.0, 3.0]:
		b.mod("mk/corner-exterior-wide-wood", Vector3(sx, 0.0, z0), 0.0)
		b.box(Vector3(0.36, 3.1, 0.36), Vector3(sx, 1.55, z0 + 0.1), "mat_timber")
	b.box(Vector3(6.6, 0.3, 0.3), Vector3(0.0, 3.0, z0 + 0.1), "mat_timber", 0.0, false)
	b.mod("mk/roof-round-tiles-6x6", Vector3(0.0, 3.6, z0 - 3.0), 0.0)
	b.mod("mk/roof-front-brick6", Vector3(0.0, 3.1, z0), 0.0)
	b.mod("mk/roof-front-brick6", Vector3(0.0, 3.1, zb), 180.0)
	# The hearth on the back wall, left: a stone block with a glowing mouth, the forged brazier, the chimney.
	b.box(Vector3(2.0, 1.1, 1.3), Vector3(-1.6, 0.65, zb + 0.75), "mat_ruin_stone")
	b.box(Vector3(1.2, 0.6, 0.3), Vector3(-1.6, 0.75, zb + 0.12), "mat_church_stone", 0.0, false)
	b.glow(Vector2(1.04, 0.64), Vector3(-1.6, 0.8, zb + 1.42), 0.0, "forge_glow")    # coals 0.9 x 0.5 and their soot
	y.forged("brazier", Vector3(-1.6, 1.2, zb + 0.75), 0.0)
	b.lamp(Vector3(-1.6, 1.8, zb + 1.8), FORGE_FIRE, 9.0, 24.0, "forge_fire", 0.25)
	var forge_glass: Vector3 = _arm_lantern(b, Vector3(-3.0, FORGE_ARM_UP, z0 + 0.1), -90.0, FORGE_ARM_LEN, true)
	var brace: StaticBody3D = b.box(Vector3(Vector2(FORGE_BRACE_RUN, FORGE_BRACE_DROP).length(), 0.09, 0.09),
			Vector3(-3.0, FORGE_ARM_UP - 0.1 - FORGE_BRACE_DROP * 0.5, z0 + 0.1 + FORGE_BRACE_RUN * 0.5), "mat_timber", -90.0, false)
	brace.rotation.z = atan2(FORGE_BRACE_DROP, FORGE_BRACE_RUN)
	b.lamp(forge_glass, Color(1.0, 0.55, 0.25), FORGE_LANTERN_ENERGY, FORGE_LANTERN_RANGE, "forge_fill", 0.2)
	for k: int in range(3):
		b.mod("mk/prop-chimney" if k == 0 else "mk/prop-chimney2", Vector3(-1.6, 3.0 * k, zb - 0.45))
	# Tools of the trade.
	b.mod("fp/anvil-log", Vector3(0.6, 0.1, z0 - 3.2), 20.0, 1.2)
	b.mod("fp/whetstone", Vector3(2.0, 0.1, z0 - 1.4), -70.0)
	b.mod("fp/bucket-metal", Vector3(-0.6, 0.1, z0 - 3.0), 0.0)
	b.mod("fp/weapon-stand", Vector3(1.8, 0.1, zb + 0.7), 180.0)
	b.mod("fp/workbench", Vector3(2.5, 0.1, z0 - 3.6), 270.0)
	b.mod("fp/barrel", Vector3(-2.3, 0.1, z0 - 1.5), 0.0)
	y.forged("hanging_chains", Vector3(-0.4, 3.0, z0 - 0.4), 0.0)
	# Yard: stacked crates and barrels, a cart, charcoal.
	y.mod("fp/crate-wooden", Vector3(4.6, 0.0, z0 + 1.2), 20.0, 0.9)
	y.mod("fp/crate-metal", Vector3(5.4, 0.0, z0 + 0.5), 80.0)
	y.mod("fp/barrel", Vector3(-4.4, 0.0, z0 + 1.0), 40.0)
	y.mod("fp/barrel", Vector3(-4.9, 0.0, z0 + 0.2), 100.0)
	y.mod("mk/prop-wagon", Vector3(-6.0, 0.0, z0 - 4.2), 100.0)


# ----------------------------------------------------------------------------------------------- herbalist

func _herbalist(b: VillageBuilder, g: VillageBuilder) -> void:
	var s: VillageHouses.Spec = VillageHouses.make("poi_herbalist", 6, 6, 1, "plaster")
	s.front_z = -7.0
	s.arch = true
	s.door_i = 1
	s.shutters = "open"
	s.density = 0.8
	s.lit = 0.8
	s.chimney = 2
	s.chimney_x = -1.5
	VillageHouses.build(b, s)
	# Garden: wooden fence, a gate towards the lane, herb rows either side of a path.
	var gx: float = 8.0
	var gz_front: float = 6.0
	var gz_back: float = -6.0
	var x: float = -gx + 1.0
	while x < gx:
		if absf(x) > 1.2:
			g.mod("mk/prop-wooden-fence-single", Vector3(x, 0.0, gz_front), 0.0)
		x += 2.0
	var z: float = gz_back + 1.0
	while z < gz_front:
		g.mod("mk/prop-wooden-fence-single", Vector3(-gx, 0.0, z), 90.0)
		g.mod("mk/prop-wooden-fence-single", Vector3(gx, 0.0, z), 90.0)
		z += 2.0
	for col: int in range(2):
		for row: int in range(4):
			var rx: float = (-4.6 if col == 0 else 4.6) + (0.15 * VillageBuilder.hash01(col, row, 21))
			var rz: float = 3.6 - 2.1 * row
			g.forged("herb_rows", Vector3(rx, 0.0, rz), 90.0 if col == 0 else 90.0)
			g.forged("herb_rows", Vector3(rx - 1.8 if col == 0 else rx + 1.8, 0.0, rz), 90.0)
	g.slab(Vector2(2.0, 14.0), 0.04, Vector3(0.0, 0.02, 0.0), "mat_ground_mud")
	# Plants and flowers between the rows and along the fence.
	var plants: Array[String] = ["sn/plant-1", "sn/plant-7", "sn/plant-1", "sn/flower-3-group", "sn/bush-common-flowers"]
	for i: int in range(16):
		var px: float = -7.0 + 14.0 * VillageBuilder.hash01(i, 31)
		var pz: float = -5.0 + 10.5 * VillageBuilder.hash01(i, 32)
		if absf(px) < 1.6:
			continue
		var pick: int = int(VillageBuilder.hash01(i, 33) * plants.size())
		g.mod(plants[pick], Vector3(px, 0.0, pz), VillageBuilder.hash01(i, 34) * 360.0, 0.55 + 0.35 * VillageBuilder.hash01(i, 35))
	# The landmark: a drying gantry two storeys tall with hanging bundles on two beams, and bundles under the eaves.
	var gantry_z: float = 1.8
	for sx: float in [-3.6, 3.6]:
		g.box(Vector3(0.22, 5.4, 0.22), Vector3(sx, 2.7, gantry_z), "mat_timber")
	g.box(Vector3(7.6, 0.2, 0.2), Vector3(0.0, 5.0, gantry_z), "mat_timber", 0.0, false)
	g.box(Vector3(7.6, 0.2, 0.2), Vector3(0.0, 3.9, gantry_z), "mat_timber", 0.0, false)
	for k: int in range(4):
		var bx: float = -2.7 + 1.8 * k
		g.forged("hanging_bundles", Vector3(bx, 5.0, gantry_z), 0.0)
		g.forged("hanging_bundles", Vector3(bx + 0.9, 3.9, gantry_z), 0.0)
	# Two crooked poles on arms just outside the straw and below its edge; none over the door.
	for side: float in [-1.0, 1.0]:
		var lean: float = 3.2 if side < 0.0 else 1.7
		g.extra = side > 0.0
		var pole: Node3D = g.box(Vector3(2.5, 0.07, 0.07), Vector3(side * 2.05, 2.2 + 0.04 * side, s.front_z + 0.92 + 0.03 * side), "mat_timber", 0.0, false)
		pole.rotation_degrees = Vector3(0.0, 2.5 * side, lean)
		g.extra = false
		var herbs: StaticBody3D = g.forged("hanging_bundles", Vector3(side * 2.05, 2.15 + 0.04 * side, s.front_z + 0.92)) as StaticBody3D
		herbs.collision_layer = 0        # they hang at head height now: nobody bumps into herbs
		herbs.rotation_degrees = Vector3(0.0, 2.5 * side, lean)
		g.extra = true
		for end: float in [-1.05, 1.05]:
			g.box(Vector3(0.07, 0.07, 0.95), Vector3(side * 2.05 + end, 2.15 + 0.04 * side + end * tan(deg_to_rad(lean)), s.front_z + 0.5), "mat_timber", 0.0, false)
		g.extra = false
	g.skip()                           # a third bundle hung over the door before the straw came down
	# Basin, barrels, lanterns for the night.
	g.forged("washbasin", Vector3(5.8, 0.0, -1.5), 200.0)
	g.mod("fp/barrel", Vector3(6.6, 0.0, 0.5), 0.0)
	g.mod("fp/cauldron", Vector3(-6.2, 0.0, -2.2), 0.0)
	g.lamp(Vector3(0.0, 3.6, gantry_z + 1.0), LAMP_WARM, 4.5, 16.0, "gantry_lamp")
	g.lamp(Vector3(0.0, 2.4, s.front_z + 1.3), LAMP_WARM, 2.5, 10.0, "door_lamp")
