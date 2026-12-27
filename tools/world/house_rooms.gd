class_name HouseRooms
extends RefCounted
## GLASS-1: what stands in the village houses behind their clear windows, and the light one sees it by. One poor room a house: a bed, a
## table with a candle, stools, a chest, crocks on a shelf, barrels, a hearth where the house has a chimney; the priest and the baker have
## theirs. Everything keeps clear of the way in from the door. The pieces take no running number (VillageBuilder.extra), so that
## the names of doors and lamps stay; the bake moves what stands inside the walls into the house's "Room" mesh.

const FLOOR: float = 0.13
const IN: float = 0.34                       # the inner face of a wall, beams included, from its grid line
const DOOR_WAY: float = 0.75                  # half the width kept free in front of the door ...
const DOOR_DEEP: float = 1.9                 # ... and how far into the room
const BED: Vector2 = Vector2(1.05, 2.0)
const TABLE: Vector3 = Vector3(0.72, 0.76, 1.5)
const SMALL_TABLE: float = 0.95
const CANDLE_HIGH: float = 0.125
const SHELF_UP: float = 1.55
const HEARTH: Vector3 = Vector3(1.5, 1.15, 0.7)


static func furnish(b: VillageBuilder, s: VillageHouses.Spec) -> void:
	b.extra = true
	var half: float = s.w * 0.5
	var door_x: float = -half + 1.0 + 2.0 * s.door_i
	var front: float = s.front_z - IN
	var back: float = s.front_z - s.d + IN
	var open_side: float = -signf(door_x) if door_x != 0.0 else (1.0 if VillageBuilder.hash01(s.seed, 71) < 0.5 else -1.0)
	# The smallest room has bed and table on one side, or the bed would stand in the way in.
	var small: bool = s.d <= 4
	var table_long: float = SMALL_TABLE if small else TABLE.z
	var bed_side: float = open_side
	if not small and s.chimney > 0 and s.chimney_x != 0.0:
		bed_side = -signf(s.chimney_x)
	_ceiling(b, s)
	_bed(b, Vector3(bed_side * (half - IN - BED.x * 0.5), FLOOR, back + BED.y * 0.5 + 0.03), s.seed)
	var table: Vector3 = Vector3(open_side * (half - IN - 0.12 - TABLE.x * 0.5), FLOOR, front - (0.1 if small else 0.25) - table_long * 0.5)
	_table(b, table, open_side, s.seed, table_long)
	var chest_at: Vector3 = Vector3(bed_side * (half - IN - 0.3), FLOOR, back + BED.y + 0.55)
	if chest_at.z < table.z - table_long * 0.5 - 0.4 or bed_side != open_side:
		if absf(chest_at.x - door_x) > DOOR_WAY + 0.3 or chest_at.z < front - DOOR_DEEP - 0.4:
			_chest(b, chest_at, 90.0)
	_corner_goods(b, s, Vector3(-open_side * (half - IN - 0.4), FLOOR, front - 0.45), door_x)
	_shelves(b, s)
	var flame: HouseRoom.Flame = HouseRoom.Flame.CANDLE
	var foot: Vector3 = table + Vector3(-open_side * 0.05, TABLE.y + CANDLE_HIGH, 0.12 * table_long / TABLE.z)
	if s.chimney > 0:
		var at: Vector3 = Vector3(clampf(s.chimney_x, -half + IN + HEARTH.x * 0.5, half - IN - HEARTH.x * 0.5), FLOOR, back)
		foot = _hearth(b, at, 3.0)
		flame = HouseRoom.Flame.HEARTH
		b.mod("fp/stool", at + Vector3(-0.55, 0.0, 1.45), 25.0)
	else:
		b.mod("fp/barrel", Vector3(-bed_side * (half - IN - 0.4), FLOOR, back + 0.42), 40.0)
		b.mod("fp/crate-wooden", Vector3(-bed_side * (half - IN - 1.2), FLOOR, back + 0.5), 8.0, 0.8)
	_own(b, s, back, bed_side)
	var lit: bool = s.shutters != "closed"
	_light(b, s, 0, flame if lit else HouseRoom.Flame.NONE, foot)
	for storey: int in range(1, s.storeys):
		var up: Vector3 = Vector3(open_side * 0.5, 3.0 * storey + 0.02, (front + back) * 0.5)
		b.mod("fp/stool", up, 10.0)
		b.mod("fp/candle-1", up + Vector3(0.0, 0.575, 0.0))
		_chest(b, up + Vector3(open_side * (half - IN - 0.8), 0.0, 0.4), 90.0)
		_light(b, s, storey, HouseRoom.Flame.CANDLE if lit else HouseRoom.Flame.NONE, up + Vector3(0.0, 0.575 + CANDLE_HIGH, 0.0))
	b.extra = false


static func _light(b: VillageBuilder, s: VillageHouses.Spec, storey: int, flame: HouseRoom.Flame, foot: Vector3) -> void:
	var room: HouseRoom = HouseRoom.new()
	room.name = "HouseRoom%d" % storey
	room.flame = flame
	room.flame_at = foot
	room.day_at = Vector3(0.0, 3.0 * storey + 1.7, s.front_z - s.d * 0.5)
	room.position = room.day_at
	room.visible = false
	b.root.add_child(room)
	room.owner = b.root


## Boards under the roof: through a window one looked up into the bare inside of the tiles or the straw.
static func _ceiling(b: VillageBuilder, s: VillageHouses.Spec) -> void:
	for ix: int in range(s.w >> 1):
		for iz: int in range(s.d >> 1):
			b.mod("mk/floor-wood-dark", Vector3(-s.w * 0.5 + 1.0 + 2.0 * ix, 3.0 * s.storeys - 0.02, s.front_z - 1.0 - 2.0 * iz), 0.0)


## A plank frame on short posts, a straw tick, a blanket thrown back, a sack for a pillow. The head is at the back wall.
static func _bed(b: VillageBuilder, at: Vector3, seed_value: int) -> void:
	b.box(Vector3(BED.x, 0.12, BED.y), at + Vector3(0.0, 0.30, 0.0), "mat_planks")
	for x: float in [-1.0, 1.0]:
		b.box(Vector3(0.05, 0.2, BED.y), at + Vector3(x * (BED.x * 0.5 - 0.02), 0.38, 0.0), "mat_timber", 0.0, false)
		for z: float in [-1.0, 1.0]:
			b.box(Vector3(0.09, 0.34 if z > 0.0 else 0.8, 0.09), at + Vector3(x * (BED.x * 0.5 - 0.04), 0.17 if z > 0.0 else 0.4, z * (BED.y * 0.5 - 0.05)), "mat_timber", 0.0, false)
	b.box(Vector3(BED.x, 0.38, 0.05), at + Vector3(0.0, 0.56, -BED.y * 0.5 + 0.04), "mat_planks", 0.0, false)
	b.box(Vector3(BED.x - 0.1, 0.14, BED.y - 0.12), at + Vector3(0.0, 0.42, 0.0), "mat_inn_straw_tick", 0.6, false)
	b.box(Vector3(BED.x + 0.02, 0.07, BED.y * 0.62), at + Vector3(0.01, 0.50, BED.y * 0.17), "mat_inn_wool", (VillageBuilder.hash01(seed_value, 72) - 0.5) * 5.0, false)
	b.box(Vector3(BED.x * 0.6, 0.12, 0.34), at + Vector3(0.03, 0.54, -BED.y * 0.5 + 0.28), "mat_inn_sack", 7.0, false)


static func _table(b: VillageBuilder, at: Vector3, side: float, seed_value: int, long: float) -> void:
	var near: float = long / TABLE.z
	for i: int in range(3):
		b.box(Vector3(TABLE.x / 3.0 - 0.012, 0.045, long - 0.05 * VillageBuilder.hash01(seed_value, 73, i)),
				at + Vector3((i - 1) * TABLE.x / 3.0, TABLE.y - 0.0225, 0.0), "mat_planks", 0.0, i == 1)
	for z: float in [-1.0, 1.0]:
		b.box(Vector3(TABLE.x - 0.1, 0.08, 0.07), at + Vector3(0.0, TABLE.y - 0.085, z * (long * 0.5 - 0.2 * near)), "mat_timber", 0.0, false)
		for x: float in [-1.0, 1.0]:
			b.box(Vector3(0.07, TABLE.y - 0.08, 0.07), at + Vector3(x * (TABLE.x * 0.5 - 0.09), (TABLE.y - 0.08) * 0.5, z * (long * 0.5 - 0.2 * near)), "mat_timber", 0.0, false)
	var top: Vector3 = at + Vector3(0.0, TABLE.y, 0.0)
	b.mod("fp/candle-1", top + Vector3(-side * 0.05, 0.0, 0.12 * near))
	b.mod("fp/mug", top + Vector3(-side * 0.18, 0.0, -0.22 * near), 200.0 * VillageBuilder.hash01(seed_value, 74))
	b.mod("fp/table-plate", top + Vector3(-side * 0.15, 0.0, 0.45 * near), 0.0)
	b.mod("fp/vase-4", top + Vector3(side * 0.18, 0.0, -0.5 * near), 0.0, 0.55)
	for i: int in range(2):
		b.mod("fp/stool", at + Vector3(-side * 0.72, 0.0, (0.38 - 0.85 * i) * near), 35.0 * i + 90.0 * VillageBuilder.hash01(seed_value, 75, i), 0.85)


static func _chest(b: VillageBuilder, at: Vector3, yaw: float) -> void:
	b.box(Vector3(0.9, 0.42, 0.46), at + Vector3(0.0, 0.25, 0.0), "mat_planks", yaw)
	b.box(Vector3(0.94, 0.06, 0.5), at + Vector3(0.0, 0.49, 0.0), "mat_timber", yaw, false)


## Barrels or sacks and a bucket in the front corner beside the door, if that is wide enough.
static func _corner_goods(b: VillageBuilder, s: VillageHouses.Spec, at: Vector3, door_x: float) -> void:
	if absf(at.x - door_x) < DOOR_WAY + 0.4:
		return
	if VillageBuilder.hash01(s.seed, 76) < 0.5:
		b.mod("fp/barrel", at, 70.0)
		b.mod("fp/bucket-wooden-1", at + Vector3(0.0, 0.0, -0.68), 30.0)
	else:
		b.mod("fp/bag", at, 20.0)
		b.mod("fp/bag", at + Vector3(0.0, 0.0, -0.62), 110.0, 0.85)


## A board with crocks on every side wall that has a piece without a window, one a wall.
static func _shelves(b: VillageBuilder, s: VillageHouses.Spec) -> void:
	for side: int in [1, 3]:
		var out: float = 1.0 if side == 1 else -1.0
		for i: int in range(1, s.d >> 1):
			if VillageHouses.has_window(s, side, i, 0):
				continue
			var z: float = s.front_z - 1.0 - 2.0 * i if side == 1 else s.front_z - s.d + 1.0 + 2.0 * i
			var at: Vector3 = Vector3(out * (s.w * 0.5 - 0.22), FLOOR + SHELF_UP, z)
			var yaw: float = 270.0 if side == 1 else 90.0
			b.mod("fp/shelf-simple", at, yaw)
			var top: Vector3 = at + Vector3(-out * 0.19, 0.115, 0.0)
			b.mod("fp/vase-4", top + Vector3(0.0, 0.0, -0.36), 0.0, 0.5)
			b.mod("fp/pot-1", top + Vector3(0.0, 0.0, 0.02), 40.0, 0.5)
			b.mod("fp/bottle-1", top + Vector3(0.02 * out, 0.0, 0.34), 0.0, 0.8)
			break


## A stone hearth under a hood on the back wall, open to the room. Returns the foot of its fire.
static func _hearth(b: VillageBuilder, at: Vector3, storey: float) -> Vector3:
	var stone: String = "mat_ruin_stone"
	b.box(Vector3(HEARTH.x, 0.22, HEARTH.z + 0.25), at + Vector3(0.0, 0.11, (HEARTH.z + 0.25) * 0.5), stone)
	for x: float in [-1.0, 1.0]:
		b.box(Vector3(0.24, HEARTH.y, HEARTH.z), at + Vector3(x * (HEARTH.x * 0.5 - 0.12), HEARTH.y * 0.5, HEARTH.z * 0.5), stone)
	b.box(Vector3(HEARTH.x - 0.4, HEARTH.y, 0.06), at + Vector3(0.0, HEARTH.y * 0.5, 0.05), "mat_black", 0.0, false)
	b.box(Vector3(HEARTH.x + 0.12, 0.14, HEARTH.z + 0.08), at + Vector3(0.0, HEARTH.y + 0.07, HEARTH.z * 0.5 + 0.02), "mat_timber", 0.0, false)
	b.box(Vector3(HEARTH.x * 0.72, storey - HEARTH.y - 0.25, HEARTH.z * 0.66), at + Vector3(0.0, (storey + HEARTH.y - 0.05) * 0.5, HEARTH.z * 0.33), stone)
	for i: int in range(3):
		b.box(Vector3(0.5, 0.085, 0.085), at + Vector3(0.02 * i, 0.265 + 0.055 * (i / 2), 0.32 + 0.11 * (i % 2) + 0.05 * (i / 2)), "mat_timber", 14.0 - 21.0 * i, false)
	b.mod("fp/cauldron", at + Vector3(HEARTH.x * 0.5 + 0.35, 0.0, 0.5), 0.0, 0.5)
	return at + Vector3(0.0, 0.29, 0.38)


## What tells whose room it is.
static func _own(b: VillageBuilder, s: VillageHouses.Spec, back: float, bed_side: float) -> void:
	var other: float = -bed_side * (s.w * 0.5 - IN)
	match s.poi:
		"poi_rectory":
			b.mod("fp/bookcase-2", Vector3(other - signf(other) * 0.22, FLOOR, back + 3.4), 90.0 if other < 0.0 else 270.0)
			b.mod("fp/table-large", Vector3(0.0, FLOOR, back + 4.6), 0.0)
			b.mod("fp/chair-1", Vector3(-0.6, FLOOR, back + 3.7), 0.0)
			b.mod("fp/chair-1", Vector3(0.7, FLOOR, back + 5.5), 180.0)
			b.mod("fp/book-stack-1", Vector3(0.5, FLOOR + 0.81, back + 4.6), 20.0)
		"poi_priest_house":
			b.mod("fp/book-stand", Vector3(0.0, FLOOR, back + 0.6), 0.0)
			b.mod("fp/book-group-small-1", Vector3(bed_side * 0.6, FLOOR, back + 0.4), 0.0)
		"poi_baker":
			b.mod("fp/bag", Vector3(other - signf(other) * 0.4, FLOOR, back + 1.9), 60.0)
			b.mod("fp/bag", Vector3(other - signf(other) * 0.4, FLOOR, back + 2.5), 200.0, 0.9)
