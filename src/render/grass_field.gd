class_name GrassField
extends Node3D
## Dense ground cover around the camera (PM1-L5, art-direction.md forest row). Three levels of baked clump patches
## (GrassMeshBuilder) in MultiMeshes per cell; shaders/grass.gdshader puts every clump on the terrain from the height
## texture and decides what grows there from the splat, ground_ctl and footprint masks, so nothing is baked in y and the
## field follows whatever HeightField says. Cells are created lazily around the camera and switched by distance; the
## player pushes blades aside; wind and wetness are the global shader parameters.

const SHADER_PATH: String = "res://shaders/grass.gdshader"
const TUNING_PATH: String = "res://content/light/grass_tuning.tres"
const FOOTPRINTS_PATH: String = "res://content_src/world/out/footprints.json"
const SPLAT_PATH: String = "res://assets/forged/world/splat.png"
const CTL_PATH: String = "res://assets/forged/world/ground_ctl.png"
## MOOD-6: the inn yard of shaders/inc/puddle.gdshaderinc (inn_yard: x, z, outer radius; inn_mud_bare). The splat holds
## 0.55 bare everywhere off the path there. From INN_BARE no turf stands on the path's churned rim; on its paving (from
## INN_PAVED), within INN_CORE of its middle, only INN_PAVED_CUT of the square metres are cleared, so grass still grows
## between the stones there; beyond the core the path lies in mud.
## tests/unit/render/test_inn_yard.gd ties these to the shader.
const INN_YARD: Vector3 = Vector3(12.2, 96.8, 7.0)
const INN_BARE: float = 0.63
const INN_CORE: float = 4.5
const INN_PAVED: float = 0.85
const INN_PAVED_CUT: float = 0.6
const ROAD_PATH: String = "res://assets/forged/world/ground_road.png"
## Blood this close to the terrain's height lies on the ground itself (higher: a floor, a step, a table).
const TURF_PAVED_MAX: float = 0.15
const TURF_REACH_M: float = 0.25
# VIS-36: the hours between which the cards draw the day turf (grass_cover.gdshader: day_k > 0)
const TURF_DAY_FROM_H: float = 5.2
const TURF_DAY_TO_H: float = 20.0
const GROUND_PARAMS: Array[StringName] = [&"sward_noise", &"sward_mask", &"autumn_mask_on", &"sward_gain", &"road_map", &"sward_ground_value",
		&"sward_ground_value_far", &"sward_ground_green", &"sward_ground_matte"]
const COVER_SHADER_PATH: String = "res://shaders/grass_cover.gdshader"
const COVER_ATLAS_PATH: String = "res://assets/forged/groundcover/cover_atlas.png"
const COVER_SWARD_PATH: String = "res://assets/forged/groundcover/cover_sward.png"
const FERN_SHADER_PATH: String = "res://shaders/grass_fern.gdshader"
const FERN_MODELS: Array[String] = ["res://assets/forged/nature/fern-wood-1.glb", "res://assets/forged/nature/fern-wood-2.glb"]
const FERN_TEXTURE_PATH: String = "res://assets/forged/textures/tex_fern/albedo.webp"
const WEED_SHADER_PATH: String = "res://shaders/weed.gdshader"
const WEED_TEXTURE_PATH: String = "res://assets/forged/textures/tex_weeds/albedo.webp"
## What stands in for the kit's low plants and flowers (P3-155, tools/forge/build_weeds.py), by the first of these names that theirs begins
## with: every MultiMesh gets one of the models. Rosettes of real dock leaves, stems of heart-shaped leaves, dry stalks where flowers were.
const WEED_MODELS: Dictionary[String, Array] = {
	"plant-1-big": ["res://assets/forged/nature/weed-dock.glb"],
	"plant-1": ["res://assets/forged/nature/weed-burdock.glb", "res://assets/forged/nature/weed-burdock.glb", "res://assets/forged/nature/weed-dock.glb"],
	"plant-7": ["res://assets/forged/nature/weed-balm.glb"],
	"flower-": ["res://assets/forged/nature/weed-stalks.glb"],
}
## The mask before anything is painted on it: where leaves, needles and moss lie under the trees instead of turf (tools/world/scatter_forest.py).
const WOODS_BARE_PATH: String = "res://assets/forged/world/woods_bare.png"
const KIT_NATURE_KEY: String = "_nature_quaternius-stylized-nature-megakit_"
## Shrubs in place of the kit's bushes (P3-157, tools/forge/build_bushes.py); those with flowers stand bare in this season.
const BUSHES: Array[String] = [
	"res://assets/forged/nature/bush-hazel-a.glb", "res://assets/forged/nature/bush-dogwood-a.glb", "res://assets/forged/nature/bush-bramble-a.glb",
	"res://assets/forged/nature/bush-hazel-b.glb", "res://assets/forged/nature/bush-dogwood-b.glb", "res://assets/forged/nature/bush-bramble-b.glb",
	"res://assets/forged/nature/bush-bare-a.glb",
]
const BARE_BUSHES: Array[String] = ["res://assets/forged/nature/bush-bare-a.glb", "res://assets/forged/nature/bush-bare-b.glb"]
const BUSH_TEXTURE_PATH: String = "res://assets/forged/textures/tex_bushes/albedo.webp"
const BUSH_SWAY_M: float = 1.5                    # at this height a bush sways as far as a weed does at its tip
const BUSH_VALUE: float = 0.030                   # darker than the weeds and with more of the leaves' own light and dark:
const BUSH_EVENING: float = 0.55                  # a bush is a mass, and its leaves would run together
const BUSH_MESH_KEY: String = "_nature_quaternius-stylized-nature-megakit_bush-common"
const GROUP: StringName = &"grass_field"
const MASK_SIZE: int = 1024
const NOISE_SIZE: int = 256
## The sward's tuft ranks (VIS-36, tools/forge/forge_groundcover.py): one tile of blades and its size on the ground.
const COVER_TUFTS_PATH: String = "res://assets/forged/groundcover/sward_tufts.png"
const TUFT_TILE_M: float = 2.56
## A sward card lives while its root has at least this margin (grass_cover.gdshader).
const SWARD_ROOT_MARGIN: float = -0.9
const INSIDE_MARGIN_M: float = 0.5
const RING_WIDTH_M: float = 1.3
const REBUILD_MASK_FRAMES: Array[int] = [3, 240]
const FERN_FRAME: int = 6

var tuning: GrassTuning
var lod_count: int = 3
var enabled: bool = true
var materials: Array[ShaderMaterial] = []
## [lod][variant] -> ArrayMesh
var meshes: Array[Array] = []
## [lod] -> the day variants of a cover level's mesh (empty for the others); meshes holds the night ones
var day_meshes: Array[Array] = []
var _day: bool = true
## [lod] -> Vector2i cell -> MultiMeshInstance3D
var cells: Array[Dictionary] = []
var mask_image: Image
var built: bool = false
static var _current: GrassField = null
var _splat_image: Image = null
var _road_image: Image = null

var _field: HeightField
var _height_tex: ImageTexture
var _mask_tex: ImageTexture
var _noise_tex: ImageTexture
var _timer: float = 0.0
var _last_cam: Vector3 = Vector3(1.0e9, 0.0, 0.0)
var _frames: int = 0
var _player: Node3D = null
var _has_cells: bool = false
var _fern_meshes: Array[Mesh] = []
var _fern_material: ShaderMaterial = null
var _bush_material: ShaderMaterial = null
var _weed_meshes: Dictionary[String, Mesh] = {}
var _weed_material: ShaderMaterial = null


func _ready() -> void:
	add_to_group(GROUP)
	top_level = true
	build()


## Loads tuning, textures and the three patch meshes. Safe to call twice.
func build() -> void:
	if built:
		return
	tuning = load(TUNING_PATH) as GrassTuning
	_field = HeightField.shared()
	if tuning == null or _field == null:
		push_warning("GrassField: no tuning or no height field; no grass")
		enabled = false
		return
	lod_count = mini(tuning.lod_patch_m.size(), tuning.lod_clumps_per_m2.size())
	var shader: Shader = load(SHADER_PATH) as Shader
	var cover_shader: Shader = load(COVER_SHADER_PATH) as Shader
	var cover_atlas: Texture2D = load(COVER_ATLAS_PATH) as Texture2D
	var splat: Texture2D = load(SPLAT_PATH) as Texture2D
	var ctl: Texture2D = load(CTL_PATH) as Texture2D
	_height_tex = _make_height_texture(_field)
	mask_image = Image.create(MASK_SIZE, MASK_SIZE, false, Image.FORMAT_RGBA8)
	rebuild_mask()
	_mask_tex = ImageTexture.create_from_image(mask_image)
	_noise_tex = _make_noise_texture()
	for lod: int in range(lod_count):
		var mat: ShaderMaterial = ShaderMaterial.new()
		var is_cover: bool = lod < tuning.lod_cover.size() and tuning.lod_cover[lod] > 0.5
		mat.shader = cover_shader if is_cover else shader
		if is_cover:
			mat.set_shader_parameter(&"cover_atlas", cover_atlas)
			mat.set_shader_parameter(&"sward_tex", load(COVER_SWARD_PATH) as Texture2D)
			mat.set_shader_parameter(&"card_size_m", tuning.cover_card_m)
			mat.set_shader_parameter(&"sward_gain", tuning.sward_gain)
			mat.set_shader_parameter(&"sward_bias", tuning.sward_bias)
			mat.set_shader_parameter(&"edge_big_m", tuning.sward_edge_big_m)
			mat.set_shader_parameter(&"edge_small_m", tuning.sward_edge_small_m)
			mat.set_shader_parameter(&"edge_small_share", tuning.sward_edge_small_share)
			mat.set_shader_parameter(&"edge_warp_m", tuning.sward_edge_warp_m)
			mat.set_shader_parameter(&"edge_band", tuning.sward_edge_band)
			mat.set_shader_parameter(&"edge_lift", tuning.sward_edge_lift)
			mat.set_shader_parameter(&"stray_share", tuning.sward_stray_share)
			mat.set_shader_parameter(&"turf_day_lift", tuning.sward_turf_day_lift)
			mat.set_shader_parameter(&"rim_bite", tuning.sward_rim_bite)
			mat.set_shader_parameter(&"road_fade", tuning.sward_road_fade)
			mat.set_shader_parameter(&"tuft_tex", load(COVER_TUFTS_PATH) as Texture2D)
			mat.set_shader_parameter(&"tuft_tile_m", TUFT_TILE_M)
		mat.set_shader_parameter(&"height_tex", _height_tex)
		mat.set_shader_parameter(&"splat_map", splat)
		mat.set_shader_parameter(&"ground_ctl", ctl)
		mat.set_shader_parameter(&"road_map", load(ROAD_PATH) as Texture2D)
		mat.set_shader_parameter(&"mask_tex", _mask_tex)
		mat.set_shader_parameter(&"noise_tex", _noise_tex)
		mat.set_shader_parameter(&"fade_in", tuning.lod_fade_in[lod])
		mat.set_shader_parameter(&"fade_out", tuning.lod_fade_out[lod])
		mat.set_shader_parameter(&"lod_width", tuning.lod_width_scale[lod])
		mat.set_shader_parameter(&"cover", tuning.lod_cover[lod] if lod < tuning.lod_cover.size() else 0.0)
		mat.set_shader_parameter(&"tuft_density", tuning.tuft_density)
		mat.set_shader_parameter(&"wall_ring_density", tuning.wall_ring_density)
		materials.append(mat)
		var variants: Array = []
		var by_day: Array = []
		for variant: int in range(maxi(tuning.mesh_variants, 1)):
			if is_cover:
				variants.append(GrassMeshBuilder.build_cover(tuning.lod_patch_m[lod], tuning.lod_clumps_per_m2[lod], variant + lod * 13, tuning.cover_sward_share))
				by_day.append(GrassMeshBuilder.build_cover(tuning.lod_patch_m[lod], tuning.lod_clumps_per_m2[lod], variant + lod * 13, tuning.cover_sward_share, true))
				continue
			variants.append(GrassMeshBuilder.build(tuning.lod_patch_m[lod], tuning.lod_clumps_per_m2[lod],
					tuning.lod_blades[lod], tuning.lod_segments[lod], tuning.lod_width_scale[lod], tuning.lod_heads[lod],
					tuning.lod_flowers[lod], tuning.blade_half_width_m, tuning.clump_radius_m, variant + lod * 13))
		meshes.append(variants)
		day_meshes.append(by_day)
		cells.append({})
	_tint_ground()
	# the copies turf_at reads, taken now: the first splash of a fight must not read two textures back
	_splat_image = splat.get_image()
	_road_image = (load(ROAD_PATH) as Texture2D).get_image().duplicate() as Image     # get_image() may hand out a shared copy
	_road_image.convert(Image.FORMAT_RG8)     # only the road's distance and width are read
	_current = self
	built = true


## The field in the running world, for what must know where the turf is (BloodFx); null without one.
static func current() -> GrassField:
	return _current if is_instance_valid(_current) else null


## VIS-36: blood lying here lies in turf: ground level, outside floors, paving, rock and roads.
func on_turf(at: Vector3) -> bool:
	if _splat_image == null or absf(at.y - _field.height_at(at.x, at.z)) > TURF_REACH_M:
		return false
	return turf_at(at.x, at.z, _splat_image, _road_image, mask_image)


## Whether the turf cards stand at x, z. Trodden yards count (the cards stand there, thinner), paving does not.
static func turf_at(x: float, z: float, splat: Image, day: Image, mask: Image) -> bool:
	var sw: Color = splat.get_pixel(clampi(floori(x + TerrainConsts.WORLD_HALF), 0, MASK_SIZE - 1),
			clampi(floori(z + TerrainConsts.WORLD_HALF), 0, MASK_SIZE - 1))
	var paved: float = sw.a / maxf(sw.r + sw.g + sw.b + sw.a, 0.0001)
	return paved < TURF_PAVED_MAX and base_density(x, z, splat, day, mask, 1.0, 0.0) > 0.3


## The terrain material is a shared, cached resource: what was set on it goes when the field goes.
func _exit_tree() -> void:
	if _current != self:
		return
	_current = null
	for ground: ShaderMaterial in GroundMaterials.all():
		for param: StringName in GROUND_PARAMS:
			ground.set_shader_parameter(param, null)


## VIS-36: the terrain material tints the ground under and around the turf with the same noise, mask and patch values.
func _tint_ground() -> void:
	for ground: ShaderMaterial in GroundMaterials.all():
		ground.set_shader_parameter(&"sward_noise", _noise_tex)
		ground.set_shader_parameter(&"sward_mask", _mask_tex)
		ground.set_shader_parameter(&"autumn_mask_on", true)
		ground.set_shader_parameter(&"sward_gain", tuning.sward_gain)
		ground.set_shader_parameter(&"road_map", load(ROAD_PATH) as Texture2D)
		ground.set_shader_parameter(&"sward_ground_value", tuning.sward_ground_value)
		ground.set_shader_parameter(&"sward_ground_value_far", tuning.sward_ground_value_far)
		ground.set_shader_parameter(&"sward_ground_green", tuning.sward_ground_green)
		ground.set_shader_parameter(&"sward_ground_matte", tuning.sward_ground_matte)


## Two seamless fbm fields (R, G), eight features across the 256 px tile: the shader's cheap world noise.
static func _make_noise_texture() -> ImageTexture:
	var chans: Array[Image] = []
	for seed_value: int in [11, 47]:
		var n: FastNoiseLite = FastNoiseLite.new()
		n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		n.seed = seed_value
		n.frequency = 8.0 / float(NOISE_SIZE)
		n.fractal_type = FastNoiseLite.FRACTAL_FBM
		n.fractal_octaves = 2
		chans.append(n.get_seamless_image(NOISE_SIZE, NOISE_SIZE, false, false, 0.1))
	var img: Image = Image.create(NOISE_SIZE, NOISE_SIZE, false, Image.FORMAT_RG8)
	for y: int in range(NOISE_SIZE):
		for x: int in range(NOISE_SIZE):
			var r: float = clampf((chans[0].get_pixel(x, y).r - 0.5) * 1.7 + 0.5, 0.0, 1.0)
			var g: float = clampf((chans[1].get_pixel(x, y).r - 0.5) * 1.7 + 0.5, 0.0, 1.0)
			img.set_pixel(x, y, Color(r, g, 0.0, 1.0))
	return ImageTexture.create_from_image(img)


static func _make_height_texture(field: HeightField) -> ImageTexture:
	var img: Image = Image.create_from_data(TerrainConsts.SAMPLES, TerrainConsts.SAMPLES, false, Image.FORMAT_RF,
			field.heights.to_byte_array())
	return ImageTexture.create_from_image(img)


## Footprints of the buildings (their IndoorZone boxes) and the holes, painted at 1 m: R 1 inside (a hair outside the
## walls), 0.5 in a ring around the walls where tufts may grow; G the holes and the bare floor under the trees (WOODS_BARE_PATH).
## B and A are the autumn's (AutumnGround).
func rebuild_mask() -> void:
	if mask_image == null:
		return
	mask_image.copy_from((load(WOODS_BARE_PATH) as Texture2D).get_image())
	var root: Node = get_tree().root if is_inside_tree() else null
	if root != null:
		for zone: IndoorZone in _find_zones(root):
			for child: Node in zone.get_children():
				var shape_node: CollisionShape3D = child as CollisionShape3D
				if shape_node == null:
					continue
				var box: BoxShape3D = shape_node.shape as BoxShape3D
				if box != null:
					_paint_box(shape_node.global_transform, box.size)
	for b: Dictionary in _building_boxes():
		var bxf: Transform3D = b["xf"]
		var bsize: Vector3 = b["size"]
		_paint_box(bxf, bsize)
	for rect: Rect2 in _field.hole_rects:
		_paint_rect(rect.grow(0.5), 1)
	_paint_inn_yard()
	AutumnGround.paint(mask_image, _field)
	if _mask_tex != null:
		_mask_tex.update(mask_image)


## The baked houses have no IndoorZone: their footprints (content_src/world/out/footprints.json, written by
## tools/world/author_dressing.py from the real buildings) keep the ground cover off their floors. Returns one
## {xf, size} per building.
static func _building_boxes() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not FileAccess.file_exists(FOOTPRINTS_PATH):
		return out
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(FOOTPRINTS_PATH))
	if not parsed is Dictionary:
		return out
	var root: Dictionary = parsed
	for entry: Variant in JsonUtil.get_array(root, "rects"):
		var r: Dictionary = entry
		if JsonUtil.get_string(r, "poi").ends_with("_yard"):
			continue
		var hx: float = maxf(JsonUtil.get_float(r, "hx") + 0.2, 0.5)
		var hz: float = maxf(JsonUtil.get_float(r, "hz") + 0.2, 0.5)
		var basis: Basis = Basis(Vector3.UP, deg_to_rad(JsonUtil.get_float(r, "yaw")))
		out.append({"xf": Transform3D(basis, Vector3(JsonUtil.get_float(r, "x"), 0.0, JsonUtil.get_float(r, "z"))), "size": Vector3(hx * 2.0, 1.0, hz * 2.0)})
	return out


static func _find_zones(node: Node) -> Array[IndoorZone]:
	var out: Array[IndoorZone] = []
	var zone: IndoorZone = node as IndoorZone
	if zone != null:
		out.append(zone)
	for child: Node in node.get_children():
		out.append_array(_find_zones(child))
	return out


func _paint_box(xf: Transform3D, size: Vector3) -> void:
	var half: Vector2 = Vector2(size.x * xf.basis.x.length(), size.z * xf.basis.z.length()) * 0.5
	var yaw: float = atan2(-xf.basis.x.z, xf.basis.x.x)
	var centre: Vector2 = Vector2(xf.origin.x, xf.origin.z)
	var reach: float = half.length() + RING_WIDTH_M + 1.0
	var x0: int = floori(centre.x - reach + TerrainConsts.WORLD_HALF)
	var x1: int = ceili(centre.x + reach + TerrainConsts.WORLD_HALF)
	var z0: int = floori(centre.y - reach + TerrainConsts.WORLD_HALF)
	var z1: int = ceili(centre.y + reach + TerrainConsts.WORLD_HALF)
	var cs: float = cos(-yaw)
	var sn: float = sin(-yaw)
	for pz: int in range(maxi(z0, 0), mini(z1, MASK_SIZE - 1) + 1):
		for px: int in range(maxi(x0, 0), mini(x1, MASK_SIZE - 1) + 1):
			var d: Vector2 = Vector2(float(px) + 0.5 - TerrainConsts.WORLD_HALF, float(pz) + 0.5 - TerrainConsts.WORLD_HALF) - centre
			var local: Vector2 = Vector2(d.x * cs - d.y * sn, d.x * sn + d.y * cs)
			var q: Vector2 = local.abs() - half
			var sdf: float = maxf(q.x, q.y) if (q.x < 0.0 and q.y < 0.0) else q.maxf(0.0).length()
			var value: float = 0.0
			if sdf < INSIDE_MARGIN_M:
				value = 1.0
			elif sdf < RING_WIDTH_M:
				value = 0.5
			if value > 0.0:
				var c: Color = mask_image.get_pixel(px, pz)
				if value > c.r:
					c.r = value
					mask_image.set_pixel(px, pz, c)


## The yard's churned mud and part of its stones take the holes' channel: no turf cards or tufts stand on mud and pools.
func _paint_inn_yard() -> void:
	var splat: Image = (load(SPLAT_PATH) as Texture2D).get_image()
	if splat.is_compressed():
		splat.decompress()
	var centre: Vector2 = Vector2(INN_YARD.x, INN_YARD.y)
	var lo: Vector2i = Vector2i((centre - Vector2.ONE * INN_YARD.z + Vector2.ONE * TerrainConsts.WORLD_HALF).floor())
	var hi: Vector2i = Vector2i((centre + Vector2.ONE * INN_YARD.z + Vector2.ONE * TerrainConsts.WORLD_HALF).ceil())
	for pz: int in range(lo.y, hi.y + 1):
		for px: int in range(lo.x, hi.x + 1):
			var at: Vector2 = Vector2(float(px) + 0.5, float(pz) + 0.5) - Vector2.ONE * TerrainConsts.WORLD_HALF
			var w: Color = splat.get_pixel(px, pz)
			var bare: float = w.r / maxf(w.r + w.g + w.b + w.a, 0.0001)
			var kept: bool = at.distance_to(centre) <= INN_CORE and bare >= INN_PAVED and float(posmod(px * 73856093 ^ pz * 19349663, 1000)) >= INN_PAVED_CUT * 1000.0
			if at.distance_to(centre) <= INN_YARD.z and bare >= INN_BARE and not kept:
				var c: Color = mask_image.get_pixel(px, pz)
				c.g = 1.0
				mask_image.set_pixel(px, pz, c)


func _paint_rect(rect: Rect2, channel: int) -> void:
	var x0: int = maxi(floori(rect.position.x + TerrainConsts.WORLD_HALF), 0)
	var x1: int = mini(ceili(rect.end.x + TerrainConsts.WORLD_HALF), MASK_SIZE - 1)
	var z0: int = maxi(floori(rect.position.y + TerrainConsts.WORLD_HALF), 0)
	var z1: int = mini(ceili(rect.end.y + TerrainConsts.WORLD_HALF), MASK_SIZE - 1)
	for pz: int in range(z0, z1 + 1):
		for px: int in range(x0, x1 + 1):
			var c: Color = mask_image.get_pixel(px, pz)
			if channel == 1:
				c.g = 1.0
			mask_image.set_pixel(px, pz, c)


func _process(delta: float) -> void:
	if not built or not enabled:
		return
	_frames += 1
	if REBUILD_MASK_FRAMES.has(_frames):
		rebuild_mask()
	if _frames == FERN_FRAME:
		restyle_ferns()
		if not get_tree().node_added.is_connected(_on_node_added):
			# vegetation cells stream in for the whole walk: every fern MultiMesh that appears later gets the same foliage
			get_tree().node_added.connect(_on_node_added)
	var cam: Camera3D = get_viewport().get_camera_3d()
	if cam == null:
		return
	_push_player()
	_timer += delta
	var cp: Vector3 = cam.global_position
	var moved: float = Vector2(cp.x - _last_cam.x, cp.z - _last_cam.z).length()
	if _has_cells and _timer < tuning.update_interval_s and moved < 2.0:
		return
	_timer = 0.0
	_last_cam = cp
	update_cells(Vector2(cp.x, cp.z), not _has_cells)
	_has_cells = true


func _push_player() -> void:
	if _player == null or not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group(GroupNames.PLAYER) as Node3D
	var v: Vector4 = Vector4(0.0, -1000.0, 0.0, 0.0)
	if _player != null:
		var p: Vector3 = _player.global_position
		v = Vector4(p.x, p.y, p.z, tuning.player_push_radius_m)
	for mat: ShaderMaterial in materials:
		mat.set_shader_parameter(&"player_pos", v)


## Creates the cells that are in range of `centre` (x, z) and shows exactly those; frees the ones far away.
## `unlimited` builds every missing cell now (the first update); otherwise tuning.cells_per_frame per call, nearest first.
func update_cells(centre: Vector2, unlimited: bool = false) -> void:
	var made: int = 0
	# The ground cover (the continuous carpet) is built before the tufts, so a teleport never shows bare earth first.
	var order: Array[int] = []
	for lod: int in range(lod_count):
		if lod < tuning.lod_cover.size() and tuning.lod_cover[lod] > 0.5:
			order.append(lod)
	for lod: int in range(lod_count):
		if not order.has(lod):
			order.append(lod)
	for lod: int in order:
		var cs: float = tuning.lod_cell_m[lod]
		var out_end: float = tuning.lod_fade_out[lod].y
		var in_begin: float = tuning.lod_fade_in[lod].x
		var reach: int = ceili((out_end + cs) / cs)
		var cc: Vector2i = Vector2i(floori(centre.x / cs), floori(centre.y / cs))
		var wanted: Array[Vector2i] = []
		for dz: int in range(-reach, reach + 1):
			for dx: int in range(-reach, reach + 1):
				var key: Vector2i = cc + Vector2i(dx, dz)
				var rect: Rect2 = Rect2(Vector2(key) * cs, Vector2(cs, cs))
				var near_d: float = _rect_near(rect, centre)
				var far_d: float = _rect_far(rect, centre)
				if near_d <= out_end and far_d >= in_begin:
					wanted.append(key)
		wanted.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
			return (Vector2(a) + Vector2(0.5, 0.5)).distance_squared_to(centre / cs) < (Vector2(b) + Vector2(0.5, 0.5)).distance_squared_to(centre / cs))
		var lod_cells: Dictionary = cells[lod]
		var shown: Dictionary = {}
		for key: Vector2i in wanted:
			shown[key] = true
			if not lod_cells.has(key):
				if not unlimited and made >= tuning.cells_per_frame:
					continue
				lod_cells[key] = _make_cell(lod, key)
				made += 1
		for key: Variant in lod_cells.keys():
			var k: Vector2i = key
			var inst: MultiMeshInstance3D = lod_cells[k]
			inst.visible = shown.has(k)
			if not shown.has(k):
				var rect2: Rect2 = Rect2(Vector2(k) * cs, Vector2(cs, cs))
				if _rect_near(rect2, centre) > out_end + tuning.free_beyond_m:
					inst.queue_free()
					lod_cells.erase(k)


static func _rect_near(rect: Rect2, p: Vector2) -> float:
	var cx: float = clampf(p.x, rect.position.x, rect.end.x)
	var cz: float = clampf(p.y, rect.position.y, rect.end.y)
	return Vector2(cx, cz).distance_to(p)


static func _rect_far(rect: Rect2, p: Vector2) -> float:
	var fx: float = maxf(absf(p.x - rect.position.x), absf(p.x - rect.end.x))
	var fz: float = maxf(absf(p.y - rect.position.y), absf(p.y - rect.end.y))
	return Vector2(fx, fz).length()


## The hour, from WorldEnvironmentController: the cover cells carry the day mesh or the night mesh, never both.
func set_hour(hour: float) -> void:
	var day: bool = hour > TURF_DAY_FROM_H and hour < TURF_DAY_TO_H
	if day == _day:
		return
	_day = day
	for lod: int in range(day_meshes.size()):
		if day_meshes[lod].is_empty():
			continue
		var lod_cells: Dictionary = cells[lod]
		for key: Variant in lod_cells.keys():
			var k: Vector2i = key
			var inst: MultiMeshInstance3D = lod_cells[k]
			inst.multimesh.mesh = _cell_mesh(lod, k)


func _cell_mesh(lod: int, key: Vector2i) -> ArrayMesh:
	var variants: Array = day_meshes[lod] if _day and not day_meshes[lod].is_empty() else meshes[lod]
	var mesh: ArrayMesh = variants[posmod(key.x * 3 + key.y * 5, variants.size())]
	return mesh


func _make_cell(lod: int, key: Vector2i) -> MultiMeshInstance3D:
	var cs: float = tuning.lod_cell_m[lod]
	var patch: float = tuning.lod_patch_m[lod]
	var per_side: int = maxi(roundi(cs / patch), 1)
	var mesh: ArrayMesh = _cell_mesh(lod, key)
	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = per_side * per_side
	var origin: Vector2 = Vector2(key) * cs
	var half: Vector3 = Vector3(patch * 0.5, 0.0, patch * 0.5)
	var i: int = 0
	for pz: int in range(per_side):
		for px: int in range(per_side):
			var id: float = float(key.x * 7919 + key.y * 104729 + (pz * per_side + px) * 31 + lod * 977)
			var quarter: int = floori(GrassMeshBuilder.hash01(id * 1.3) * 4.0)
			var basis: Basis = Basis(Vector3.UP, float(quarter) * PI * 0.5)
			var corner: Vector3 = Vector3(origin.x + float(px) * patch, 0.0, origin.y + float(pz) * patch)
			mm.set_instance_transform(i, Transform3D(basis, corner + half - basis * half))
			mm.set_instance_custom_data(i, Color(GrassMeshBuilder.hash01(id * 2.1), GrassMeshBuilder.hash01(id * 3.3),
					GrassMeshBuilder.hash01(id * 4.7), GrassMeshBuilder.hash01(id * 5.9)))
			i += 1
	var lo: float = 1.0e9
	var hi: float = -1.0e9
	for sz: int in range(5):
		for sx: int in range(5):
			var h: float = _field.height_at(origin.x + cs * float(sx) / 4.0, origin.y + cs * float(sz) / 4.0)
			lo = minf(lo, h)
			hi = maxf(hi, h)
	mm.custom_aabb = AABB(Vector3(origin.x - 1.5, lo - 2.0, origin.y - 1.5), Vector3(cs + 3.0, hi - lo + 4.0, cs + 3.0))
	var inst: MultiMeshInstance3D = MultiMeshInstance3D.new()
	inst.name = "g%d_%d_%d" % [lod, key.x, key.y]
	inst.multimesh = mm
	inst.material_override = materials[lod]
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	inst.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	add_child(inst)
	return inst


## Number of cells currently shown (draw calls the field costs before frustum culling).
func shown_cells() -> int:
	var n: int = 0
	for lod_cells: Dictionary in cells:
		for inst: Variant in lod_cells.values():
			var mmi: MultiMeshInstance3D = inst
			if mmi.visible:
				n += 1
	return n


## CPU mirror of grass_cover.gdshader's sward shape (VIS-36): how far inside a patch the world point lies (noise units,
## negative outside) for the given covered share. `noise` is the field's own noise image (_make_noise_texture).
static func sward_margin(p: Vector2, share: float, noise: Image, t: GrassTuning) -> float:
	var warp: Color = _noise_at(noise, p * 0.2375 + Vector2(0.31, 0.31))
	var w: Vector2 = p + Vector2(warp.r - 0.5, warp.g - 0.5) * t.sward_edge_warp_m
	var big: float = _noise_at(noise, w / t.sward_edge_big_m * 0.125).r
	var slow: float = _noise_at(noise, (p * 0.09 + Vector2(71.0, 71.0)) * 0.125).r
	var m: float = lerpf(0.1, 0.9, share) + t.sward_bias - (big + (slow - 0.5) * 0.15)
	m = lerpf(-1.0, m, smoothstep(0.0, 0.08, share))
	return lerpf(m, 1.0, smoothstep(0.85, 1.0, share))


## CPU mirror: which tufts stand at a point with that margin (1 the closed middle, 0 none).
static func sward_edge_density(p: Vector2, margin: float, noise: Image, t: GrassTuning) -> float:
	if margin >= 0.25 * t.sward_edge_band:
		return 1.0
	var r: Vector2 = Vector2(p.x * 0.825 - p.y * 0.565, p.x * 0.565 + p.y * 0.825)
	var small: float = _noise_at(noise, (r / t.sward_edge_small_m + Vector2(23.0, 23.0)) * 0.125).r
	var d: float = clampf(margin / t.sward_edge_band + 0.75
			+ (small - 0.5) * 2.0 * t.sward_edge_small_share * (1.0 - smoothstep(0.0, 0.25 * t.sward_edge_band, margin)), 0.0, 1.0)
	return d * smoothstep(0.0, 0.4, d)


## CPU mirror: how much of its tufts a sward card keeps at `rr` (distance from its centre in card sides).
static func sward_card_rim(rr: float) -> float:
	return 1.6 * (1.0 - smoothstep(0.18, 0.48, rr))


## Share of the ground the sward covers, from its density and the distance fade (mirrors the shader).
static func sward_cover(density: float, fade: float, t: GrassTuning) -> float:
	return (1.0 - exp(-t.sward_gain * density)) * fade


## Bilinear, repeating sample as the sampler does it.
static func _noise_at(noise: Image, uv: Vector2) -> Color:
	var x: float = uv.x * float(noise.get_width()) - 0.5
	var y: float = uv.y * float(noise.get_height()) - 0.5
	var x0: int = floori(x)
	var y0: int = floori(y)
	var fx: float = x - float(x0)
	var fy: float = y - float(y0)
	var w: int = noise.get_width()
	var h: int = noise.get_height()
	var a: Color = noise.get_pixel(posmod(x0, w), posmod(y0, h)).lerp(noise.get_pixel(posmod(x0 + 1, w), posmod(y0, h)), fx)
	var b: Color = noise.get_pixel(posmod(x0, w), posmod(y0 + 1, h)).lerp(noise.get_pixel(posmod(x0 + 1, w), posmod(y0 + 1, h)), fx)
	return a.lerp(b, fy)


## CPU mirror of the shader's deterministic density terms (no noise): the share of ground that may carry full cover
## at world (x, z), 0..1. Tests use it to hold roads, ruts, cobbles and building floors clear.
static func base_density(x: float, z: float, splat: Image, ctl: Image, mask: Image, tuft: float, wall_ring: float) -> float:
	var px: int = clampi(floori(x + TerrainConsts.WORLD_HALF), 0, MASK_SIZE - 1)
	var pz: int = clampi(floori(z + TerrainConsts.WORLD_HALF), 0, MASK_SIZE - 1)
	var sw: Color = splat.get_pixel(px, pz)
	var total: float = maxf(sw.r + sw.g + sw.b + sw.a, 0.0001)
	var c: Color = ctl.get_pixel(px, pz)
	var m: Color = mask.get_pixel(px, pz)
	var edge_m: float = c.r * 8.0 - 3.0
	var road_k: float = (1.0 - smoothstep(-0.2, 0.7, edge_m)) if c.g > 0.01 else 0.0
	var dens: float = 1.0
	dens *= 1.0 - smoothstep(0.25, 0.75, sw.b / total)
	if c.g > 0.01:
		dens *= smoothstep(0.5, 2.4, edge_m)
	var yard: float = (sw.r / total) * (1.0 - road_k)
	var cobble: float = sw.a / total
	var sparse: float = maxf(smoothstep(0.35, 0.8, yard), smoothstep(0.3, 0.9, cobble)) * (1.0 - road_k)
	dens = lerpf(dens, tuft * 1.9, sparse)
	var inside_k: float = smoothstep(0.62, 0.88, m.r)
	var ring_k: float = smoothstep(0.12, 0.4, m.r) * (1.0 - inside_k)
	dens = lerpf(dens, wall_ring * 1.6, ring_k)
	dens *= 1.0 - inside_k
	dens *= 1.0 - smoothstep(0.3, 0.6, m.g)
	return clampf(dens, 0.0, 1.0)


## The vegetation field's fern MultiMeshes get one of the forged clumps each and the foliage shader (own greens, sway,
## translucency): the recipe and the VegetationField are not touched.
func restyle_ferns() -> int:
	var shader: Shader = load(FERN_SHADER_PATH) as Shader
	if _fern_meshes.is_empty():
		for path: String in FERN_MODELS:
			_fern_meshes.append(model_mesh(path))
	var mat: ShaderMaterial = ShaderMaterial.new()
	mat.shader = shader
	mat.set_shader_parameter(&"mesh_height", maxf(_fern_meshes[0].get_aabb().size.y, 0.05))
	mat.set_shader_parameter(&"leaf_tex", load(FERN_TEXTURE_PATH) as Texture2D)
	_fern_material = mat
	var done: int = 0
	for node: Node in _find_fern_nodes(get_tree().root):
		var mmi: MultiMeshInstance3D = node as MultiMeshInstance3D
		if mmi == null or mmi.multimesh == null:
			continue
		_restyle_node(mmi)
		done += 1

	return done


static func model_mesh(path: String) -> Mesh:
	var root: Node = (load(path) as PackedScene).instantiate()
	var holder: MeshInstance3D = root.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
	var mesh: Mesh = holder.mesh
	root.free()
	return mesh


func _on_node_added(node: Node) -> void:
	var mmi: MultiMeshInstance3D = node as MultiMeshInstance3D
	if mmi == null or mmi.multimesh == null:
		return
	_restyle_node(mmi)


func _restyle_node(mmi: MultiMeshInstance3D) -> void:
	var nm: String = String(mmi.name)
	if nm.begins_with("fern-"):
		if _fern_material != null and not _fern_meshes.is_empty():
			mmi.multimesh.mesh = _fern_meshes[posmod(nm.hash(), _fern_meshes.size())]
			mmi.material_override = _fern_material
		return
	var mesh: Mesh = mmi.multimesh.mesh
	# the dressing field's MultiMeshes carry no species name: the kit plants and bushes are told by their mesh file
	var rp: String = mesh.resource_path if mesh != null else ""
	if nm.begins_with("bush-") or rp.contains(BUSH_MESH_KEY):
		_restyle_bush(mmi, nm.contains("flowers") or rp.contains("bush-common-flowers"))
		return
	for kind: String in WEED_MODELS:
		if nm.begins_with(kind) or rp.contains(KIT_NATURE_KEY + kind):
			var models: Array = WEED_MODELS[kind]
			_restyle_weed(mmi, str(models[posmod(nm.hash(), models.size())]))
			return


## The shrub that stands at a place (the names of its cell and node).
static func bush_model(place: String, flowers: bool) -> String:
	var models: Array[String] = BARE_BUSHES if flowers else BUSHES
	return models[posmod(place.hash(), models.size())]


## The kit's bushes become shrubs of the late autumn. A cell of the vegetation field has one kind of them, its neighbours others.
func _restyle_bush(mmi: MultiMeshInstance3D, flowers: bool) -> void:
	var path: String = bush_model(String(mmi.get_parent().name) + String(mmi.name), flowers)
	if not _weed_meshes.has(path):
		_weed_meshes[path] = model_mesh(path)
	if _bush_material == null:
		_bush_material = ShaderMaterial.new()
		_bush_material.shader = load(WEED_SHADER_PATH) as Shader
		_bush_material.set_shader_parameter(&"leaf_tex", load(BUSH_TEXTURE_PATH) as Texture2D)
		_bush_material.set_shader_parameter(&"mesh_height", BUSH_SWAY_M)
		_bush_material.set_shader_parameter(&"round_shape", true)
		_bush_material.set_shader_parameter(&"value", BUSH_VALUE)
		_bush_material.set_shader_parameter(&"evening", BUSH_EVENING)
	mmi.multimesh.mesh = _weed_meshes[path]
	mmi.material_override = _bush_material


## The kit's low plants become weeds with real leaves; the material tells green leaves from withered ones by their picture.
func _restyle_weed(mmi: MultiMeshInstance3D, path: String) -> void:
	if not _weed_meshes.has(path):
		_weed_meshes[path] = model_mesh(path)
	if _weed_material == null:
		_weed_material = ShaderMaterial.new()
		_weed_material.shader = load(WEED_SHADER_PATH) as Shader
		_weed_material.set_shader_parameter(&"leaf_tex", load(WEED_TEXTURE_PATH) as Texture2D)
	mmi.multimesh.mesh = _weed_meshes[path]
	mmi.material_override = _weed_material


static func _find_fern_nodes(node: Node) -> Array[Node]:
	var out: Array[Node] = []
	if node is MultiMeshInstance3D:
		out.append(node)
	for child: Node in node.get_children():
		out.append_array(_find_fern_nodes(child))
	return out
