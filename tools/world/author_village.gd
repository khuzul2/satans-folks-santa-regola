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
const CHURCH_DOOR: String = "res://scenes/world/props/church_door.tscn"
const FORGED_THINGS: String = "res://assets/forged/props/village/%s.glb"
const HERB_BED_SOLID: Vector3 = Vector3(2.0607, 0.4655, 1.634)
const HERB_BED_ASIDE: Vector3 = Vector3(-0.0198, 0.0, 0.019)
const FORGE_FIRE_NUMBER: int = 34              # `forge_fire_34`: tools/forge/rooms/recipes/smithy.json and saves know it by this name
const FORGE_FIRE_AT: Vector3 = Vector3(0.0, 1.36, 0.90)
const TOWER_MODEL: String = "res://assets/forged/props/bell_tower"
const TOWER_BEAM: Vector3 = Vector3(3.3, 0.2, 0.2)
## The opening behind the kit's round door frame, and the thickness of the walls round the bell (forge_bell_tower.py).
const TOWER_DOOR_HALF: float = 0.65
const TOWER_DOOR_TOP: float = 2.4
const TOWER_BELL_WALL: float = 0.42
## At full size the kit's frame leaves a sliver of 6 by 15 mm open beside the leaf, where the arch begins.
const TOWER_FRAME_SCALE: float = 0.99
## The high lantern's arm runs out from the corner, between the front and the side towards the nave.
const TOWER_CORNER_YAW: float = 45.0
## Running numbers of the kit pieces the tower no longer has: before the door, from there to the bell's lamp, from its lantern to the high one.
const TOWER_SKIP_TO_DOOR: int = 3
const TOWER_SKIP_TO_BELFRY: int = 101
const TOWER_SKIP_TO_ROOF: int = 2
## Where the glass of the kit piece fp/lantern-wall sits from its foot, and the size of its glowing pane.
const WALL_LANTERN_GLASS: Vector3 = Vector3(0.0, 0.3, 0.82)
const WALL_LANTERN_PANE: Vector2 = Vector2(0.22, 0.3)
const WALL_LANTERN_FLOOR: Vector3 = Vector3(0.0, 0.14, 0.82)
const WALL_LANTERN_BASE: Vector2 = Vector2(0.22, 0.22)
const TOWER_LANTERN_ENERGY: float = 8.0
const TOWER_LANTERN_RANGE: float = 30.0
## The lamp of the tower's high lantern, under the eaves.
const DORMER_LAMP_ENERGY: float = 8.0
const DORMER_LAMP_RANGE: float = 30.0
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
const GRAVES: String = "res://content_src/world/graves.json"
const OWN_MOUND: Array[String] = ["grave_cross_a", "grave_cross_b", "grave_cross_e"]
## Over the hole of the crypt stair: the quads of the terrain that touch it are missing from x 7 to 11, z 7 to 13 in the frame of the yard.
## It ends right behind the hole in the south: there the ground falls away and more would stand out as a ledge.
## Whoever builds the crypt stair takes this cover away (P3-90).
const CRYPT_AT: Vector3 = Vector3(9.0, 0.0, 9.885)
const CRYPT_COVER: Vector3 = Vector3(4.5, 0.4, 6.27)
const GRAVE_CROSS_SOLID: Vector3 = Vector3(0.5, 0.95, 0.22)
## The churchyard's gate (GATE, wooden_gate and iron_gate in tools/forge/houses/churchyard.py): its posts, and where its open leaves hang (x, z).
const GATE_POST: Vector3 = Vector3(0.36, 1.8, 0.36)
const GATE_POST_AT: Vector2 = Vector2(2.11, 12.325)
const GATE_HINGE: Vector2 = Vector2(2.06, 12.14)       # on the yard's side of the posts, so that the whole opening stays free
const GATE_LEAF: Vector3 = Vector3(0.10, 1.2, 1.62)
const GATE_LEAF_TURN: float = 0.209                    # radians past the right angle; as LEAF_OPEN in tools/forge/houses/churchyard.py
## Running numbers of the pieces whose names saves, rules and tests know.
const FIRST_SQUARE_LANTERN: int = 5
const ALTAR_LIGHT: int = 68
const NAVE_THINGS: String = "res://content_src/houses/nave_things.json"
const OIL_LAMP_AT: Vector3 = Vector3(0.56, 2.45, -9.78)      # over its flame (OIL_LAMP_AT in tools/forge/houses/nave_things.py)
const FIRST_TOWER_PIECE: int = 73
const PORCH_LAMP: int = 189
## The Dance of Death on the long wall towards the graves (tools/forge/paint_dance.py): the picture, where it hangs and its torn sheet.
const DANCE: String = "res://assets/forged/textures/tex_dance/"
const DANCE_BAYS: int = 2                  # window bays closed for it, counted from the front
const DANCE_DEEP: float = 0.10             # the plaster's edge runs back this far, into the stones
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


## A church window in the kit's arch wall: a splayed stone frame, two lights under a forked mullion, iron bars, and the pane behind them.
func _church_window(b: VillageBuilder, pos: Vector3, yaw: float) -> void:
	var inner: PackedVector2Array = VillageBuilder.arch_profile(1.15, 0.85, 2.0, 3.45)
	b.arch_wall(inner, 0.12, pos, yaw, "mat_church_stone")
	b.arch_pane(inner, pos, yaw, VillageBuilder.material(VillageBuilder.CLEAR_LIT))
	_window_bar(b, pos, yaw, Vector2(0.0, 0.8), Vector2(0.0, 2.36), 0.12, "mat_church_stone")
	for side: float in [-1.0, 1.0]:
		_window_bar(b, pos, yaw, Vector2(0.0, 2.3), Vector2(side * 0.24, 2.84), 0.10, "mat_church_stone")
		_window_bar(b, pos, yaw, Vector2(side * 0.22, 2.80), Vector2(side * 0.62, 3.20), 0.10, "mat_church_stone")
		_window_bar(b, pos, yaw, Vector2(side * 0.58, 0.82), Vector2(side * 0.58, 2.9), 0.026, "mat_iron")
	for up: float in [1.28, 1.72, 2.16]:
		_window_bar(b, pos, yaw, Vector2(-1.17, up), Vector2(1.17, up), 0.03, "mat_iron")


## A straight bar in the plane of a window, from `from` to `to` (x, height), before its pane.
func _window_bar(b: VillageBuilder, pos: Vector3, yaw: float, from: Vector2, to: Vector2, thick: float, mat_name: String) -> void:
	var mid: Vector2 = (from + to) * 0.5
	var at: Vector3 = pos + Basis(Vector3.UP, deg_to_rad(yaw)) * Vector3(mid.x, mid.y, VillageBuilder.ARCH_BACK + thick * 0.5)
	b.extra = true
	var bar: StaticBody3D = b.box(Vector3(from.distance_to(to), thick, thick), at, mat_name, yaw, false)
	bar.rotation.z = (to - from).angle()
	b.extra = false


## The great doors behind a splayed stone frame that laps over their edges: the right leaf is barred for good and belongs to the forged front
## (tools/forge/houses/church.py), the left one opens into the nave.
func _great_doors(b: VillageBuilder, pos: Vector3) -> void:
	b.arch_wall(VillageBuilder.arch_profile(1.04, 0.08, 1.9, 3.42), 0.14, pos, 0.0, "mat_church_stone", false)
	b.skip()
	var body: StaticBody3D = StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	body.name = "extra_great_door_solid"
	body.position = pos
	b.root.add_child(body)
	body.owner = b.root
	var front: float = VillageBuilder.ARCH_FRONT
	var back: float = VillageBuilder.ARCH_BACK - 0.13                                  # the leaves' own back
	var blocks: Array[AABB] = [_span(Vector3(-1.5, 0.0, back), Vector3(-1.04, 3.7, front)), _span(Vector3(-0.025, 0.0, back), Vector3(1.5, 3.7, front)),
		_span(Vector3(-1.04, 2.3, VillageBuilder.ARCH_BACK), Vector3(-0.9, 3.7, front)), _span(Vector3(-0.9, 2.6, VillageBuilder.ARCH_BACK), Vector3(0.0, 3.7, front))]
	for block: AABB in blocks:
		var shape_node: CollisionShape3D = CollisionShape3D.new()
		var shape: BoxShape3D = BoxShape3D.new()
		shape.size = block.size
		shape_node.shape = shape
		shape_node.position = block.get_center()
		body.add_child(shape_node)
		shape_node.owner = b.root


func _church_bays_side(b: VillageBuilder, x: float, yaw: float, z_from: float, z_to: float, closed: int = 0) -> void:
	# Along a long wall: one plain bay, then gothic arch windows 4 m wide, a buttress column between. The first `closed` of them are
	# plain wall without columns between: the numbers of their arch, pane and column are left out.
	var z: float = z_from
	b.mod("ru/wall", Vector3(x, 0.0, z - 1.0), yaw)
	b.mod("ru/wall", Vector3(x, 2.0, z - 1.0), yaw)
	z -= 2.0
	var bay: int = 0
	while z - 4.0 >= z_to - 0.01:
		bay += 1
		if bay <= closed:
			b.extra = true
			for along: float in [1.0, 3.0]:
				for up: float in [0.0, 2.0]:
					b.mod("ru/wall", Vector3(x, up, z - along), yaw)
			# A body of stone inside the wall: the joints of the kit's plain wall let a thin ray through.
			b.box(Vector3(0.13, 3.97, 4.0), Vector3(x - signf(x) * 0.115, 1.985, z - 2.0), "mat_church_stone")
			b.extra = false
			b.skip(2)
		else:
			b.mod("ru/wall-arch-gothic", Vector3(x, 0.0, z - 2.0), yaw)
			_church_window(b, Vector3(x, 0.0, z - 2.0), yaw)
		z -= 4.0
		if bay < closed:
			b.skip()
			continue
		b.box(Vector3(0.5, 4.0, 0.5), Vector3(x + (0.22 if x > 0.0 else -0.22), 2.0, z), "mat_ruin_stone")


## The painted plaster of the Dance of Death: one torn sheet a few centimetres before the stones, with holes down to them; its rims thin
## out over the stones or stand up thick, and go back into them. The picture's own dance.json says where it hangs and how large it is, as
## for whatever is put on it later; its mesh comes from edge.json, made together with the picture.
func _dance_of_death(b: VillageBuilder) -> void:
	var made: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DANCE + "dance.json"))
	var panel: Dictionary = JsonUtil.get_dict(made, "panel")
	var size: Vector2 = Vector2(JsonUtil.get_float(panel, "width_m"), JsonUtil.get_float(panel, "height_m"))
	var at: Array = JsonUtil.get_array(panel, "origin")
	var right: Array = JsonUtil.get_array(panel, "right")
	var yaw: float = rad_to_deg(atan2(-JsonUtil.to_float(right[2]), JsonUtil.to_float(right[0])))
	var torn: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DANCE + "edge.json"))
	var points: PackedVector3Array = PackedVector3Array()
	for entry: Variant in JsonUtil.get_array(torn, "points_m"):
		var point: Array = entry
		points.append(Vector3(JsonUtil.to_float(point[0]), JsonUtil.to_float(point[1]), JsonUtil.to_float(point[2])))
	var corners: Array = JsonUtil.get_array(torn, "corners")
	if points.is_empty() or corners.is_empty() or corners.size() % 3 != 0:
		push_error("author_village: the painting has no sheet")
		_failed = true
		return
	var tool: SurfaceTool = SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_smooth_group(0)
	for i: int in range(0, corners.size(), 3):
		for k: int in [0, 2, 1]:                          # counter-clockwise in the file, clockwise from the front here
			_dance_corner(tool, points[JsonUtil.to_int(corners[i + k])], size)
	tool.set_smooth_group(-1)
	for entry: Variant in JsonUtil.get_array(torn, "rims"):      # the plaster is on the left of the way round
		var rim: Array = entry
		for i: int in range(rim.size()):
			var a: Vector3 = points[JsonUtil.to_int(rim[i])]
			var c: Vector3 = points[JsonUtil.to_int(rim[(i + 1) % rim.size()])]
			var deep_a: Vector3 = Vector3(a.x, a.y, -DANCE_DEEP)
			var deep_c: Vector3 = Vector3(c.x, c.y, -DANCE_DEEP)
			for corner: Vector3 in [a, c, deep_c, a, deep_c, deep_a]:
				_dance_corner(tool, corner, size)
	tool.generate_normals()
	tool.generate_tangents()
	tool.index()
	b.extra = true
	b.sheet(tool.commit(), "dance_of_death", Vector3(JsonUtil.to_float(at[0]), JsonUtil.to_float(at[1]), JsonUtil.to_float(at[2])), yaw, "mat_dance")
	b.extra = false


func _dance_corner(tool: SurfaceTool, p: Vector3, size: Vector2) -> void:
	tool.set_uv(Vector2(p.x / size.x, 1.0 - p.y / size.y))
	tool.add_vertex(p)


func _church(b: VillageBuilder, y: VillageBuilder) -> void:
	var z0: float = -1.0
	var nave_end: float = -15.0
	# Plinth and floor of the nave and tower.
	b.box(Vector3(8.6, 0.5, 14.6), Vector3(0.0, -0.15, (z0 + nave_end) * 0.5), "mat_church_stone")
	b.box(Vector3(4.6, 0.5, 4.6), Vector3(-6.0, -0.15, z0 - 2.0), "mat_church_stone")
	for ix: int in range(4):
		for iz: int in range(7):
			b.mod("mk/floor-uneven-brick", Vector3(-3.0 + 2.0 * ix, 0.12, z0 - 1.0 - 2.0 * iz))
	# Nave walls: ruins stone, 4 m high.
	b.inside(Vector3(0.0, 3.0, (z0 + nave_end) * 0.5), Vector3(7.5, 6.0, z0 - nave_end - 0.5))
	b.bounce("church")
	_church_bays_side(b, 4.0, 90.0, z0, nave_end, DANCE_BAYS)
	_church_bays_side(b, -4.0, 270.0, z0, nave_end)
	_dance_of_death(b)
	# East wall behind the altar, with one arch window.
	b.mod("ru/wall", Vector3(3.0, 0.0, nave_end), 180.0)
	b.mod("ru/wall", Vector3(3.0, 2.0, nave_end), 180.0)
	b.mod("ru/wall", Vector3(-3.0, 0.0, nave_end), 180.0)
	b.mod("ru/wall", Vector3(-3.0, 2.0, nave_end), 180.0)
	b.mod("ru/wall-arch-gothic", Vector3(0.0, 0.0, nave_end), 180.0)
	_church_window(b, Vector3(0.0, 0.0, nave_end), 180.0)
	# West front with the great doors.
	b.mod("ru/wall", Vector3(3.0, 0.0, z0), 0.0)
	b.mod("ru/wall", Vector3(3.0, 2.0, z0), 0.0)
	b.mod("ru/wall", Vector3(-3.0, 0.0, z0), 0.0)
	b.mod("ru/wall", Vector3(-3.0, 2.0, z0), 0.0)
	b.mod("ru/wall-arch-gothic", Vector3(0.0, 0.0, z0), 0.0)
	_great_doors(b, Vector3(0.0, 0.0, z0))
	b.box(Vector3(4.4, 0.16, 1.6), Vector3(0.0, 0.0, z0 + 0.55), "mat_church_stone")
	# The inside is forged (tools/forge/houses/nave.py) and comes with the bake; here only what of it is solid.
	_nave_solids(b)
	b.number(ALTAR_LIGHT)
	b.lamp(Vector3(0.0, 2.2, nave_end + 2.5), LAMP_WARM, 3.5, 14.0, "altar_light")
	b.lamp(Vector3(0.0, 2.6, -6.0), LAMP_WARM, 3.0, 14.0, "nave_light")
	b.extra = true
	b.lamp(OIL_LAMP_AT, LAMP_WARM, 2.2, 2.6, "oil_lamp").omni_attenuation = 1.0      # it reaches the carved Christ and no wall
	# Roof and gables. A last course of stone closes the walls up to the tiles: the nave's light showed under the eaves.
	for side: float in [-1.0, 1.0]:
		b.box(Vector3(0.24, 0.66, z0 - nave_end), Vector3(side * 3.87, 4.29, (z0 + nave_end) * 0.5), "mat_church_stone", 0.0, false)
	b.extra = false
	b.mod("mk/roof-round-tiles-8x14", Vector3(0.0, 4.6, (z0 + nave_end) * 0.5), 0.0)
	b.mod("mk/roof-front-brick8", Vector3(0.0, 4.1, z0), 0.0)
	b.mod("mk/roof-front-brick8", Vector3(0.0, 4.1, nave_end), 180.0)
	b.number(FIRST_TOWER_PIECE)
	_tower(b, Vector3(-6.0, 0.0, z0 - 2.0))
	_churchyard(y)
	b.number(PORCH_LAMP)
	b.lamp(Vector3(2.2, 3.2, 2.5), LAMP_WARM, 4.8, 16.0, "porch_lamp")
	b.mod("fp/lantern-wall", Vector3(2.2, 2.2, z0 - 0.1), 0.0)
	b.hang(CHURCH_DOOR, &"door_church", Vector3(-1.085, 0.0, z0 - 0.28), 0.0, false)


## What stops a body in the forged nave, as its forge wrote it down: the walls that stand before the kit's, altar, benches, stoup.
func _nave_solids(b: VillageBuilder) -> void:
	var things: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(NAVE_THINGS))
	var body: StaticBody3D = StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	body.name = "extra_nave_solid"
	b.root.add_child(body)
	body.owner = b.root
	for entry: Variant in JsonUtil.get_array(things, "solids"):
		var solid: Dictionary = entry
		var shape: BoxShape3D = BoxShape3D.new()
		shape.size = JsonUtil.get_vec3(solid, "size")
		var shape_node: CollisionShape3D = CollisionShape3D.new()
		shape_node.shape = shape
		shape_node.position = JsonUtil.get_vec3(solid, "at")
		shape_node.rotation_degrees.y = JsonUtil.get_float(solid, "turn_deg")
		body.add_child(shape_node)
		shape_node.owner = b.root


## The bell tower: a forged campanile (tools/forge/forge_bell_tower.py), hollow, with the kit's round door, the bell in its open
## storey and the lamps where the model's markers say. `at` is the centre of its 4 x 4 m footprint.
## The door and the lamps keep the running numbers they had when the tower was built from kit pieces: rules and tests know their names.
func _tower(b: VillageBuilder, at: Vector3) -> void:
	var made: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(TOWER_MODEL + ".json"))
	b.box(Vector3(4.5, 0.5, 4.5), Vector3(at.x, -0.15, at.z), "mat_church_stone")
	b.extra = true
	b.scene(TOWER_MODEL + ".glb", at)
	_tower_solid(b, at, JsonUtil.get_dict(made, "params"))
	var made_of: Dictionary = JsonUtil.get_dict(made, "params")
	var room: float = (JsonUtil.get_float(made_of, "half") - JsonUtil.get_float(made_of, "wall")) * 2.0
	var high_up: float = JsonUtil.get_float(made_of, "floor")
	b.inside(at + Vector3(0.0, high_up * 0.5, 0.0), Vector3(room, high_up, room))      # up to the bell's floor
	var door_at: Vector3 = at + Vector3(JsonUtil.get_float(JsonUtil.get_dict(made, "params"), "door"), 0.0, 2.0)
	b.mod("mk/door-frame-round-wood-dark", door_at, 0.0, TOWER_FRAME_SCALE)
	b.box(TOWER_BEAM, at + _tower_marker(made, "beam"), "mat_timber", 0.0, false)
	var bell: Node3D = b.mod("mv/bell", at + _tower_marker(made, "bell"), 0.0, 1.3)
	b.root.set_editable_instance(bell, true)      # or the bake would find the kit's bright brass again
	for part: Node in bell.find_children("*", "MeshInstance3D", true, false):
		(part as MeshInstance3D).material_override = VillageBuilder.material("mat_iron")
	b.extra = false
	b.skip(TOWER_SKIP_TO_DOOR)
	b.door(&"door_church_tower", door_at + Vector3(-0.56, 0.0, 0.0), 0.0, true, true)
	b.skip(TOWER_SKIP_TO_BELFRY)
	# Under the bell's mouth: it lights walls, columns and boards round the bell and leaves the bell's outside dark.
	b.lamp(at + _tower_marker(made, "belfry_lamp"), LAMP_WARM, 14.0, 38.0, "belfry_lamp")
	_tower_lantern(b, at + _tower_marker(made, "lantern"))
	var low: OmniLight3D = b.lamp(at + _tower_marker(made, "lantern") + WALL_LANTERN_GLASS, LAMP_WARM, TOWER_LANTERN_ENERGY, TOWER_LANTERN_RANGE, "tower_lantern")
	low.light_specular = 0.0      # its shine on the stone right behind it burned out to a pale spot
	b.skip(TOWER_SKIP_TO_ROOF)
	# A second lantern on the corner, right under the eaves and clear of the arches: it lights the upper walls, the arches and the roof's edge, so the
	# tower still reads from 60 m at night (art-direction.md 7). Its lamp has kept the name of the dormer it once stood before.
	b.extra = true
	_tower_lantern(b, at + _tower_marker(made, "high_lantern"), TOWER_CORNER_YAW)
	b.extra = false
	var glass: Vector3 = WALL_LANTERN_GLASS.rotated(Vector3.UP, deg_to_rad(TOWER_CORNER_YAW))
	var high: OmniLight3D = b.lamp(at + _tower_marker(made, "high_lantern") + glass, LAMP_WARM, DORMER_LAMP_ENERGY, DORMER_LAMP_RANGE, "dormer_lamp")
	high.light_specular = 0.0


## A marker of a forged model, from the report beside it.
func _tower_marker(made: Dictionary, label: String) -> Vector3:
	return JsonUtil.get_vec3(JsonUtil.get_dict(made, "markers"), label)


## The tower's collider, in simple blocks: hollow walls with the doorway, the bell floor, the corner piers and the wall over the bell
## arches, the roof. The openings of the bell storey stay open.
func _tower_solid(b: VillageBuilder, at: Vector3, p: Dictionary) -> void:
	var half: float = JsonUtil.get_float(p, "half")
	var wall: float = JsonUtil.get_float(p, "wall")
	var sill: float = JsonUtil.get_float(p, "sill")
	var top: float = JsonUtil.get_float(p, "top")
	var head: float = JsonUtil.get_float(p, "spring") + JsonUtil.get_float(p, "arch")
	var open: float = JsonUtil.get_float(p, "pair") + JsonUtil.get_float(p, "arch")
	var bell_floor: float = JsonUtil.get_float(p, "floor")
	var left: float = JsonUtil.get_float(p, "door") - TOWER_DOOR_HALF
	var right: float = JsonUtil.get_float(p, "door") + TOWER_DOOR_HALF
	var foot: float = -0.3
	var inner: float = half - wall
	var body: StaticBody3D = StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	body.name = "extra_tower_solid"
	body.position = at
	b.root.add_child(body)
	body.owner = b.root
	var blocks: Array[AABB] = [
		_span(Vector3(-half, foot, -half), Vector3(half, sill, -inner)),
		_span(Vector3(-half, foot, -inner), Vector3(-inner, sill, inner)),
		_span(Vector3(inner, foot, -inner), Vector3(half, sill, inner)),
		_span(Vector3(-half, foot, inner), Vector3(left, sill, half)),
		_span(Vector3(right, foot, inner), Vector3(half, sill, half)),
		_span(Vector3(left, TOWER_DOOR_TOP, inner), Vector3(right, sill, half)),
		_span(Vector3(-inner, bell_floor - 0.1, -inner), Vector3(inner, bell_floor, inner)),
	]
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			blocks.append(_span(Vector3(sx * open, sill, sz * open), Vector3(sx * half, top, sz * half)))
	for s: float in [-1.0, 1.0]:
		blocks.append(_span(Vector3(-open, head, s * (half - TOWER_BELL_WALL)), Vector3(open, top, s * half)))
		blocks.append(_span(Vector3(s * (half - TOWER_BELL_WALL), head, -open), Vector3(s * half, top, open)))
	for block: AABB in blocks:
		var shape: BoxShape3D = BoxShape3D.new()
		shape.size = block.size
		_add_tower_shape(b, body, shape, block.get_center())
	var roof: Array = JsonUtil.get_array(p, "roof")
	for i: int in range(roof.size() - 1):
		var low: Array = roof[i]
		var high: Array = roof[i + 1]
		var points: PackedVector3Array = PackedVector3Array()
		for ring: Array in [low, high]:
			var r: float = maxf(JsonUtil.to_float(ring[1]), 0.02)
			for corner: Vector2 in [Vector2(-r, -r), Vector2(r, -r), Vector2(r, r), Vector2(-r, r)]:
				points.append(Vector3(corner.x, JsonUtil.to_float(ring[0]), corner.y))
		var hull: ConvexPolygonShape3D = ConvexPolygonShape3D.new()
		hull.points = points
		_add_tower_shape(b, body, hull, Vector3.ZERO)


func _add_tower_shape(b: VillageBuilder, body: StaticBody3D, shape: Shape3D, at: Vector3) -> void:
	var node: CollisionShape3D = CollisionShape3D.new()
	node.name = "Shape%d" % body.get_child_count()
	node.shape = shape
	node.position = at
	body.add_child(node)
	node.owner = b.root


## The box between two opposite corners.
static func _span(a: Vector3, b: Vector3) -> AABB:
	return AABB(a, b - a).abs()


## The kit's wall lantern on the front of the tower, without its lamp. `mount` is the bracket's foot on the stone.
func _tower_lantern(b: VillageBuilder, mount: Vector3, turn: float = 0.0) -> void:
	b.mod("fp/lantern-wall", mount, turn)
	var round_up: Basis = Basis(Vector3.UP, deg_to_rad(turn))
	var glass: Vector3 = mount + round_up * WALL_LANTERN_GLASS
	for yaw: float in [0.0, 90.0, 270.0]:
		b.glow(WALL_LANTERN_PANE, glass, turn + yaw, "window_glow")
	# A flat card under the glass: from the lane the crossed upright cards alone read as a bright X.
	var base: MeshInstance3D = b.glow(WALL_LANTERN_BASE, mount + round_up * WALL_LANTERN_FLOOR, turn, "window_glow")
	base.rotation_degrees.x = 90.0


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


## The solids of the churchyard's gate: its posts and its two leaves, which stand open into the yard.
func _yard_gate(b: VillageBuilder) -> void:
	var body: StaticBody3D = StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	body.name = "extra_gate_solid"
	b.root.add_child(body)
	body.owner = b.root
	for way: float in [-1.0, 1.0]:
		var pillar: BoxShape3D = BoxShape3D.new()
		pillar.size = GATE_POST
		_add_tower_shape(b, body, pillar, Vector3(way * GATE_POST_AT.x, GATE_POST.y * 0.5, GATE_POST_AT.y))
		var leaf: BoxShape3D = BoxShape3D.new()
		leaf.size = GATE_LEAF
		var turn: float = way * GATE_LEAF_TURN
		_add_tower_shape(b, body, leaf, Vector3(way * GATE_HINGE.x, GATE_LEAF.y * 0.5, GATE_HINGE.y) + Vector3(sin(turn), 0.0, -cos(turn)) * GATE_LEAF.z * 0.5)
		(body.get_child(-1) as Node3D).rotation.y = -turn


func _churchyard(b: VillageBuilder) -> void:
	# A fence round the yard, open before the great doors. What one sees of it is forged (tools/forge/houses/churchyard.py), the kit's
	# pieces give the collision.
	var x0: float = -13.0
	var x1: float = 13.0
	var z_front: float = 12.0
	var x: float = x0 + 0.5
	while x < x1:
		if absf(x) > 1.6:
			b.mod("gy/iron-fence-border", Vector3(x, 0.0, z_front), 180.0)
		x += 1.0
	_yard_gate(b)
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
	b.inside(Vector3(0.0, 1.55, z0 - depth * 0.5), Vector3(5.7, 3.1, depth - 0.3))
	b.bounce("smithy")
	# Brick back and side walls; the front stays open between two heavy posts.
	for i: int in range(3):
		b.mod("mk/wall-uneven-brick-straight", Vector3(-2.0 + 2.0 * i, 0.0, zb), 180.0)
	for i: int in range(3):
		var zz: float = z0 - 1.0 - 2.0 * i
		b.mod("mk/wall-uneven-brick-straight" if i != 1 else "mk/wall-uneven-brick-window-wide-flat", Vector3(3.0, 0.0, zz), 90.0)
		b.mod("mk/wall-uneven-brick-straight", Vector3(-3.0, 0.0, zz), 270.0)
		if i == 1:
			b.clear_pane(b.mod("mk/window-wide-flat1", Vector3(3.0, 0.0, zz), 90.0), "mk/window-wide-flat1", Vector3(3.0, 0.0, zz), 90.0, false)
	b.box(Vector3(0.5, 3.06, 0.5), Vector3(3.0, 1.53, zb), "mat_church_stone", 0.0, false)
	b.box(Vector3(0.5, 3.06, 0.5), Vector3(-3.0, 1.53, zb), "mat_church_stone", 0.0, false)
	for sx: float in [-3.0, 3.0]:
		b.mod("mk/corner-exterior-wide-wood", Vector3(sx, 0.0, z0), 0.0)
		b.box(Vector3(0.36, 3.1, 0.36), Vector3(sx, 1.55, z0 + 0.1), "mat_timber")
	b.box(Vector3(6.6, 0.3, 0.3), Vector3(0.0, 3.0, z0 + 0.1), "mat_timber", 0.0, false)
	b.mod("mk/roof-round-tiles-6x6", Vector3(0.0, 3.6, z0 - 3.0), 0.0)
	b.mod("mk/roof-front-brick6", Vector3(0.0, 3.1, z0), 0.0)
	b.mod("mk/roof-front-brick6", Vector3(0.0, 3.1, zb), 180.0)
	# The hearth on the back wall, left (tools/forge/props/smithy.py): walled, charcoal burning on it, a hood up to the chimney,
	# the bellows at its right side. The fire's lamp hangs under the hood.
	var hearth: Vector3 = Vector3(-1.6, 0.1, zb + 0.12)
	b.model(FORGED_THINGS % "forge_hearth", hearth, 0.0, Vector3(2.04, 1.0, 1.32), 1.0, Vector3(0.0, 0.0, 0.62))
	b.model(FORGED_THINGS % "forge_hood", hearth, 0.0)
	b.model(FORGED_THINGS % "forge_coals", hearth, 0.0)
	b.number(FORGE_FIRE_NUMBER)
	b.lamp(hearth + FORGE_FIRE_AT, FORGE_FIRE, 10.5, 24.0, "forge_fire", 0.25)
	var forge_glass: Vector3 = _arm_lantern(b, Vector3(-3.0, FORGE_ARM_UP, z0 + 0.1), -90.0, FORGE_ARM_LEN, true)
	var brace: StaticBody3D = b.box(Vector3(Vector2(FORGE_BRACE_RUN, FORGE_BRACE_DROP).length(), 0.09, 0.09),
			Vector3(-3.0, FORGE_ARM_UP - 0.1 - FORGE_BRACE_DROP * 0.5, z0 + 0.1 + FORGE_BRACE_RUN * 0.5), "mat_timber", -90.0, false)
	brace.rotation.z = atan2(FORGE_BRACE_DROP, FORGE_BRACE_RUN)
	b.lamp(forge_glass, Color(1.0, 0.55, 0.25), FORGE_LANTERN_ENERGY, FORGE_LANTERN_RANGE, "forge_fill", 0.2)
	for k: int in range(3):
		b.mod("mk/prop-chimney" if k == 0 else "mk/prop-chimney2", Vector3(-1.6, 3.0 * k, zb - 0.45))
	# Tools of the trade.
	b.model(FORGED_THINGS % "anvil_stump", Vector3(0.6, 0.1, z0 - 3.2), 20.0, Vector3(0.62, 0.84, 0.56))
	b.model(FORGED_THINGS % "grindstone", Vector3(2.0, 0.1, z0 - 1.4), -70.0, Vector3(0.70, 1.08, 0.80), 1.0, Vector3(0.06, 0.0, 0.0))
	b.model(FORGED_THINGS % "slack_tub", Vector3(-0.6, 0.1, z0 - 3.0), 0.0, Vector3(0.58, 0.40, 0.58))
	b.model(FORGED_THINGS % "iron_stock", Vector3(1.65, 0.1, zb + 0.55), 0.0, Vector3(1.55, 1.30, 0.62), 1.0, Vector3(0.10, 0.0, -0.08))
	b.model(FORGED_THINGS % "smith_bench", Vector3(2.42, 0.1, z0 - 3.6), 270.0, Vector3(1.88, 0.86, 0.66), 1.0, Vector3(0.0, 0.0, -0.08))
	b.mod("fp/barrel", Vector3(-2.3, 0.1, z0 - 1.5), 0.0)
	b.model(FORGED_THINGS % "forge_bellows", hearth + Vector3(1.10, 0.0, 0.46), 0.0, Vector3(1.32, 1.32, 0.90), 1.0, Vector3(0.62, 0.0, 0.09))
	b.model(FORGED_THINGS % "tool_rail", Vector3(-2.80, 0.1, z0 - 2.75), 90.0)
	for hung: Vector2 in [Vector2(-2.3, 25.0), Vector2(-0.4, 80.0), Vector2(1.35, -15.0)]:      # x along the front beam, turn
		y.model(FORGED_THINGS % "hook_chain", Vector3(hung.x, 2.92, z0 - 0.08), hung.y)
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
			for far: int in range(2):
				var bed: String = ["a", "b", "c"][(row + 2 * col + 2 * far) % 3]
				var turned: bool = (row + far) % 2 == 1
				g.model(FORGED_THINGS % ("herb_bed_" + bed), Vector3(rx + (0.0 if far == 0 else (-1.8 if col == 0 else 1.8)), 0.0, rz),
						270.0 if turned else 90.0, HERB_BED_SOLID, 1.0, -HERB_BED_ASIDE if turned else HERB_BED_ASIDE)
	g.skip()                           # the path was a slab with straight edges; the trodden ground does without it
	# Herbs that found a place of their own between the beds and along the fence.
	for i: int in range(16):
		var px: float = -7.0 + 14.0 * VillageBuilder.hash01(i, 31)
		var pz: float = -5.0 + 10.5 * VillageBuilder.hash01(i, 32)
		if absf(px) < 1.6:
			continue
		var clump: String = "herb_clump_a" if VillageBuilder.hash01(i, 33) < 0.5 else "herb_clump_b"
		g.model(FORGED_THINGS % clump, Vector3(px, 0.0, pz), VillageBuilder.hash01(i, 34) * 360.0, Vector3.ZERO, 0.8 + 0.4 * VillageBuilder.hash01(i, 35))
	# The landmark: a drying gantry two storeys tall with hanging bundles on two beams, and bundles under the eaves.
	var gantry_z: float = 1.8
	for sx: float in [-3.6, 3.6]:
		g.block(Vector3(0.22, 5.4, 0.22), Vector3(sx, 2.7, gantry_z))
	g.model(FORGED_THINGS % "drying_frame", Vector3(0.0, 0.0, gantry_z), 0.0)
	g.skip(8)                          # once a second beam and eight poles with bundles; the lantern below takes one number
	g.extra = true
	g.iron_lantern(Vector3(0.35, 3.16, gantry_z), 3.90, 12.0, 0.85)      # what the lamp below burns in
	g.extra = false
	# Two crooked poles on arms just outside the straw and below its edge; none over the door.
	for side: float in [-1.0, 1.0]:
		var lean: float = 3.2 if side < 0.0 else 1.7
		g.extra = side > 0.0
		var herbs: Node3D = g.model(FORGED_THINGS % "eaves_herbs", Vector3(side * 2.05, 2.2 + 0.04 * side, s.front_z + 0.92 + 0.03 * side), 0.0)
		herbs.rotation_degrees = Vector3(0.0, 2.5 * side, lean)
		g.extra = false
		g.skip()                       # the bundles were a piece of their own
	g.skip()                           # a third bundle hung over the door before the straw came down
	# Basin, barrels, lanterns for the night.
	g.forged("washbasin", Vector3(5.8, 0.0, -1.5), 200.0)
	g.mod("fp/barrel", Vector3(6.6, 0.0, 0.5), 0.0)
	g.mod("fp/cauldron", Vector3(-6.2, 0.0, -2.2), 0.0)
	g.lamp(Vector3(0.35, 3.1, gantry_z + 0.55), LAMP_WARM, 4.5, 16.0, "gantry_lamp")
	g.lamp(Vector3(0.0, 2.4, s.front_z + 1.3), LAMP_WARM, 2.5, 10.0, "door_lamp")
