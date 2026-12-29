class_name VillageHouses
extends RefCounted
## Parametric house shells for the village (M1-10). One house = plinth, four walls of megakit modules
## (door, windows with shutters, optional lit panes), corner posts, roof with gables, optional chimney,
## awning and one closed Door. The poor houses wear a hipped thatched roof instead of tiles, gables and awning.
## Everything follows the frame of VillageBuilder: the door wall is at
## z = front_z looking along +Z, the house stands behind it, ridge along Z (or along X with ridge_x).

const LIT_BONUS: float = 0.3
const ROOF_FOOT: float = 0.596     # origin of the roof pieces above the wall top
const WALL_IN: float = 0.3          # both walls' inner faces together lie this much inside the grid lines
const STACK_IN_END: float = 1.3    # a chimney through thatch: this far inside the end wall, or inside the long wall
const STACK_IN_SIDE: float = 1.7
const STACK_OVER: float = 0.5      # its mouth above the ridge
const SPILL_COLOR: Color = Color(1.0, 0.58, 0.26)
## The poor houses under low thatch (MOOD-7), and how each roof lies: x turned half round, y mirrored. The same few roof
## pieces serve them all, and no two houses of one size show the same side. Every other house keeps its tiles.
const THATCHED: Dictionary[String, Vector2i] = {
	"poi_house_1": Vector2i(0, 0), "poi_house_2": Vector2i(0, 0), "poi_house_3": Vector2i(0, 0), "poi_house_4": Vector2i(0, 0),
	"poi_house_5": Vector2i(0, 0), "poi_house_6": Vector2i(1, 1), "poi_house_7": Vector2i(0, 0), "poi_house_8": Vector2i(1, 1),
	"poi_square_row_1": Vector2i(1, 0), "poi_square_row_2": Vector2i(0, 1), "poi_square_row_3": Vector2i(1, 0),
	"poi_square_row_4": Vector2i(0, 0), "poi_square_row_5": Vector2i(0, 1),
	"poi_herbalist": Vector2i(1, 1), "poi_housekeeper": Vector2i(1, 1),
}


class Spec:
	extends RefCounted
	var poi: String = ""
	var w: int = 6                 # metres along X (even)
	var d: int = 6                 # metres along Z (even)
	var storeys: int = 1
	var style: String = "plaster"      # ground floor walls: plaster | brick | grid | base
	var style_up: String = ""          # upper storeys, "" = same as style
	var arch: bool = false             # round-headed doors and windows
	var ridge_x: bool = false          # ridge along X: the door is in a long wall
	var door_i: int = 0                # module index along the front wall
	var density: float = 0.6           # share of wall modules that carry a window
	var shutters: String = "closed"    # closed | open | mix | none
	var lit: float = 0.35              # share of windows with a glow pane
	var chimney: int = 0               # stack height in 3 m pieces on the back wall (0 = none)
	var chimney_x: float = 0.0
	var awning: bool = true
	var front_z: float = -1.0
	var seed: int = 1
	var corner_brick: bool = false
	var thatch: bool = false           # hipped thatched roof: no gables, no awning over the door


## Builds the house into `b`. Returns the ridge height above the ground.
static func build(b: VillageBuilder, s: Spec) -> float:
	var z0: float = s.front_z
	var half_w: float = s.w * 0.5
	_plinth(b, s)
	var style_up: String = s.style_up if s.style_up != "" else s.style
	for st: int in range(s.storeys):
		var style: String = s.style if st == 0 else style_up
		var y: float = 3.0 * st
		for side: int in range(4):
			_wall_side(b, s, side, st, style, y)
		_corners(b, s, style, y)
		# Floors: the ground floor tile sits on the plinth, upper floors close each storey.
		for ix: int in range(s.w >> 1):
			for iz: int in range(s.d >> 1):
				var fy: float = 0.12 if st == 0 else y
				b.mod("mk/floor-wood-dark", Vector3(-half_w + 1.0 + 2.0 * ix, fy, z0 - 1.0 - 2.0 * iz))
	var top: float = 3.0 * s.storeys
	var ridge: float = _roof(b, s, top)
	if s.shutters != "closed" and lit_share(s) > 0.0:
		# A warm pool on the lane in front of the lit windows, no shadow.
		var spill: OmniLight3D = b.lamp(Vector3(0.0, 1.7, z0 + 1.8), SPILL_COLOR, 1.8 + 0.6 * s.storeys, 9.0, "window_spill")
		spill.light_cull_mask &= ~HouseRoom.RENDER_LAYER      # not back into the room, through the wall
	if s.chimney > 0:
		var outside: int = mini(s.storeys, s.chimney) if s.thatch else s.chimney
		for k: int in range(outside):
			b.mod("mk/prop-chimney" if k == 0 else "mk/prop-chimney2", Vector3(s.chimney_x, 3.0 * k, z0 - s.d - 0.45))
		if s.thatch:
			# A hipped roof leans away from a stack on the end wall: the flue goes in under the eave and comes out near the ridge.
			b.stack(s.chimney_x, z0 - s.d + (STACK_IN_SIDE if s.ridge_x else STACK_IN_END), ridge + STACK_OVER * (1.7 if s.ridge_x else 1.0))
			# The tiled house had `chimney` pieces here; the stack counts as one. Where the wall side alone uses them all this is
			# skip(-1): the stack takes no number of its own, so that everything after it keeps its name.
			b.skip(s.chimney - outside - 1)
	b.inside(Vector3(0.0, top * 0.5, z0 - s.d * 0.5), Vector3(s.w - WALL_IN, top, s.d - WALL_IN))
	HouseRooms.furnish(b, s)
	b.bounce("home_" + s.poi.trim_prefix("poi_"))
	return ridge


static func _plinth(b: VillageBuilder, s: Spec) -> void:
	b.box(Vector3(s.w + 0.5, 0.5, s.d + 0.5), Vector3(0.0, -0.15, s.front_z - s.d * 0.5 + 0.05), "mat_church_stone")


static func _style_key(style: String, kind: String) -> String:
	var prefix: String = "wall-uneven-brick" if style == "brick" else "wall-plaster"
	match kind:
		"s":
			match style:
				"brick":
					return "mk/wall-uneven-brick-straight"
				"grid":
					return "mk/wall-plaster-wood-grid"
				"base":
					return "mk/wall-plaster-straight-base"
			return "mk/wall-plaster-straight"
		"df":
			return "mk/%s-door-flat" % prefix
		"dr":
			return "mk/%s-door-round" % prefix
		"wf":
			return "mk/%s-window-wide-flat" % prefix
		"wr":
			return "mk/%s-window-wide-round" % prefix
		"tr":
			return "mk/%s-window-thin-round" % prefix
	return "mk/wall-plaster-straight"


static func _window_kind(s: Spec, a: int, b2: int, c: int) -> String:
	var r: float = VillageBuilder.hash01(s.seed, a, b2, c + 7)
	if s.arch:
		return "wr" if r < 0.55 else "tr"
	if r < 0.55:
		return "wf"
	return "tr" if r < 0.8 else "wr"


## The door's piece of the front wall has none, whatever this says.
static func has_window(s: Spec, side: int, i: int, st: int) -> bool:
	return VillageBuilder.hash01(s.seed, side, i, st) < s.density


static func _wall_side(b: VillageBuilder, s: Spec, side: int, st: int, style: String, y: float) -> void:
	var run: int = (s.w if side % 2 == 0 else s.d) >> 1
	var half_w: float = s.w * 0.5
	var z0: float = s.front_z
	for i: int in range(run):
		var pos: Vector3 = Vector3.ZERO
		var yaw: float = 0.0
		match side:
			0:
				pos = Vector3(-half_w + 1.0 + 2.0 * i, y, z0)
				yaw = 0.0
			1:
				pos = Vector3(half_w, y, z0 - 1.0 - 2.0 * i)
				yaw = 90.0
			2:
				pos = Vector3(half_w - 1.0 - 2.0 * i, y, z0 - s.d)
				yaw = 180.0
			3:
				pos = Vector3(-half_w, y, z0 - s.d + 1.0 + 2.0 * i)
				yaw = 270.0
		var kind: String = "s"
		var is_door: bool = side == 0 and st == 0 and i == s.door_i
		if is_door:
			kind = "dr" if s.arch else "df"
		elif has_window(s, side, i, st):
			kind = _window_kind(s, side, i, st)
		b.mod(_style_key(style, kind), pos, yaw)
		if is_door:
			_door(b, s, pos, yaw)
		elif kind != "s":
			_window(b, s, kind, pos, yaw, side, i, st)


static func _door(b: VillageBuilder, s: Spec, pos: Vector3, yaw: float) -> void:
	var shape: String = "round" if s.arch else "flat"
	b.mod("mk/door-frame-%s-wood-dark" % shape, pos, yaw)
	var hinge: Vector3 = pos + Basis(Vector3.UP, deg_to_rad(yaw)) * Vector3(-0.56, 0.0, 0.0)
	b.door(StringName("door_%s_front" % s.poi.trim_prefix("poi_")), hinge, yaw, s.arch)
	if s.awning and s.thatch:
		b.skip()
	elif s.awning:
		b.mod("mk/overhang-roof-plaster", Vector3(pos.x, 2.45, pos.z + 1.0), 0.0)


## Share of windows that burn at night: the authored `lit` plus a bonus, so that windows carry across the lanes
## (PM1-F2: pinpricks at 60 m became warm panes).
static func lit_share(s: Spec) -> float:
	return clampf(s.lit + LIT_BONUS, 0.0, 1.0)


static func _window(b: VillageBuilder, s: Spec, kind: String, pos: Vector3, yaw: float, side: int, i: int, st: int) -> void:
	var glass: String = "window-wide-flat1"
	var shutter: String = "window-shutters-wide-flat"
	match kind:
		"wr":
			glass = "window-wide-round1"
			shutter = "window-shutters-wide-round"
		"tr":
			glass = "window-thin-round1"
			shutter = "window-shutters-thin-round"
	var frame: Node3D = b.mod("mk/" + glass, pos, yaw)
	var shut: String = s.shutters
	if shut == "mix":
		shut = "open" if VillageBuilder.hash01(s.seed, side, i, st + 31) < 0.5 else "closed"
	if shut != "none":
		var key: String = "mk/%s-%s" % [shutter, shut]
		if VillageBuilder.has_module(key):
			b.mod(key, pos, yaw)
	if shut == "closed":
		return
	# GLASS-1: one looks in through every window that is not shuttered; only its share of them glows from afar
	var lit: bool = VillageBuilder.hash01(s.seed, side, i, st + 53) < lit_share(s)
	b.clear_pane(frame, "mk/" + glass, pos, yaw, lit)


static func _corners(b: VillageBuilder, s: Spec, style: String, y: float) -> void:
	var half_w: float = s.w * 0.5
	var z0: float = s.front_z
	var spots: Array[Vector3] = [
		Vector3(-half_w, y, z0), Vector3(half_w, y, z0),
		Vector3(half_w, y, z0 - s.d), Vector3(-half_w, y, z0 - s.d)]
	for k: int in range(4):
		if style == "brick" or s.corner_brick:
			# Stone quoins: a plain box carries the shared stone material at 12 triangles (the kit corner costs 3,100).
			b.box(Vector3(0.42, 3.06, 0.42), spots[k] + Vector3(0.0, 1.53, 0.0), "mat_church_stone", 0.0, false)
		else:
			b.mod("mk/corner-exterior-wood", spots[k], 0.0)


static func _roof(b: VillageBuilder, s: Spec, top: float) -> float:
	var span: int = s.d if s.ridge_x else s.w
	var length: int = s.w if s.ridge_x else s.d
	var key: String = "mk/roof-round-tiles-%dx%d" % [span, length]
	var z0: float = s.front_z
	if s.thatch:
		var lie: Vector2i = THATCHED[s.poi]
		var rise_thatch: float = b.thatch(span, length, Vector3(0.0, top + ROOF_FOOT, z0 - s.d * 0.5),
				(90.0 if s.ridge_x else 0.0) + 180.0 * lie.x, lie.y == 1, s.storeys > 1)
		b.skip(2)                      # the two gables of a tiled roof
		return top + ROOF_FOOT + rise_thatch
	if not VillageBuilder.has_module(key):
		push_error("VillageHouses: no roof %s for %s" % [key, s.poi])
		return top
	var centre: Vector3 = Vector3(0.0, top + ROOF_FOOT, z0 - s.d * 0.5)
	b.mod(key, centre, 90.0 if s.ridge_x else 0.0)
	var gable: String = "mk/roof-front-brick%d" % span
	if VillageBuilder.has_module(gable):
		if s.ridge_x:
			b.mod(gable, Vector3(s.w * 0.5, top + 0.1, z0 - s.d * 0.5), 90.0)
			b.mod(gable, Vector3(-s.w * 0.5, top + 0.1, z0 - s.d * 0.5), 270.0)
		else:
			b.mod(gable, Vector3(0.0, top + 0.1, z0), 0.0)
			b.mod(gable, Vector3(0.0, top + 0.1, z0 - s.d), 180.0)
	var rise: float = 3.72
	if span == 6:
		rise = 4.89
	elif span == 8:
		rise = 6.0
	return top + ROOF_FOOT + rise


static func make(poi: String, w: int, d: int, storeys: int, style: String) -> Spec:
	var s: Spec = Spec.new()
	s.poi = poi
	s.w = w
	s.d = d
	s.storeys = storeys
	s.style = style
	s.seed = poi.hash() & 0xFFFF
	s.thatch = THATCHED.has(poi)
	return s
