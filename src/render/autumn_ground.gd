class_name AutumnGround
extends Object
## LORE-5: paints the autumn's two channels into GrassField's footprint mask (1 m a pixel): B where fallen leaves lie under
## the broad-leaved trees of the village, A how readily frost settles (high in hollows and on open ground, low under trees
## and by walls). Read by shaders/inc/autumn.gdshaderinc's users.

const TREES_PATH: String = "res://content_src/world/out/village_trees.json"
const BROADLEAF: PackedStringArray = ["gnarled-tree", "pollard", "lime"]
const OPEN_FROST: float = 0.5                  # A outside the village: plain open ground
const AREA: Rect2i = Rect2i(-160, -160, 320, 420)   # metres: where the frost's hollows are read
const STEP_M: int = 2
const RING_M: float = 9.0                      # a hollow lies under the ground this far round it
const HOLLOW_M: float = 0.45                   # this much lower is a full hollow
const LITTER_M: float = 4.5                    # leaves lie this far round a broad-leaved trunk
const SHADE_M: float = 3.5

static var _frost_grid: Image = null


static func paint(mask: Image, field: HeightField) -> void:
	if mask.get_format() != Image.FORMAT_RGBA8 or field == null:
		return
	if _frost_grid == null:
		_frost_grid = _hollows(field)
	var smooth: Image = _frost_grid.duplicate() as Image
	smooth.resize(AREA.size.x, AREA.size.y, Image.INTERPOLATE_BILINEAR)
	var half: int = int(TerrainConsts.WORLD_HALF)
	for z: int in range(AREA.size.y):
		for x: int in range(AREA.size.x):
			var px: int = AREA.position.x + x + half
			var pz: int = AREA.position.y + z + half
			var c: Color = mask.get_pixel(px, pz)
			c.a = smooth.get_pixel(x, z).r * (1.0 - 0.6 * c.r)      # the wall ring lies in the house's shade
			mask.set_pixel(px, pz, c)
	for tree: Array in trees():
		var name: String = tree[0]
		var at: Vector2 = Vector2(JsonUtil.to_float(tree[1]), JsonUtil.to_float(tree[2]))
		var broad: bool = is_broadleaf(name)
		var reach: float = LITTER_M if broad else SHADE_M
		for z: int in range(floori(at.y - reach), ceili(at.y + reach) + 1):
			for x: int in range(floori(at.x - reach), ceili(at.x + reach) + 1):
				var near: float = 1.0 - clampf(Vector2(float(x) + 0.5, float(z) + 0.5).distance_to(at) / reach, 0.0, 1.0)
				if near <= 0.0:
					continue
				var c: Color = mask.get_pixel(x + half, z + half)
				if broad:
					c.b = maxf(c.b, smoothstep(0.0, 0.6, near))
				c.a *= 1.0 - 0.7 * smoothstep(0.0, 0.5, near)
				mask.set_pixel(x + half, z + half, c)


static func is_broadleaf(species: String) -> bool:
	for prefix: String in BROADLEAF:
		if species.begins_with(prefix):
			return true
	return false


## [species, x, z, yaw, scale] of the authored village trees.
static func trees() -> Array:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(TREES_PATH))
	if not parsed is Dictionary:
		return []
	var root: Dictionary = parsed
	return JsonUtil.get_array(root, "trees")


static func _hollows(field: HeightField) -> Image:
	var w: int = AREA.size.x / STEP_M
	var h: int = AREA.size.y / STEP_M
	var out: Image = Image.create(w, h, false, Image.FORMAT_RF)
	for j: int in range(h):
		for i: int in range(w):
			var x: float = float(AREA.position.x + i * STEP_M) + 1.0
			var z: float = float(AREA.position.y + j * STEP_M) + 1.0
			var ring: float = field.height_at(x - RING_M, z) + field.height_at(x + RING_M, z) \
					+ field.height_at(x, z - RING_M) + field.height_at(x, z + RING_M)
			var low: float = clampf((ring * 0.25 - field.height_at(x, z)) / HOLLOW_M, -1.0, 1.0)
			out.set_pixel(i, j, Color(clampf(OPEN_FROST + 0.5 * low, 0.0, 1.0), 0.0, 0.0))
	return out
