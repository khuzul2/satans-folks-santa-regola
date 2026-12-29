extends Node
## Turns bake_share.py's bytes into the village's sky share: content/light/sky_share.tres and its two textures beside it.
## `godot --path . res://tools/forge/sky/pack_share.tscn -- <folder>`; <folder> holds share.bin and ground_grid.bin.
## Needs a real renderer (a hidden window will do): saved with --headless the grid is empty.

const SETTINGS: String = "res://tools/forge/sky/village.json"
const SHARE_PATH: String = "res://content/light/sky_share_texture.res"
const GROUND_PATH: String = "res://content/light/sky_share_ground.res"
const DIRECTIONS: int = 6
const HEIGHT_BYTES: int = 4


func _ready() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.size() != 1 or DisplayServer.get_name() == "headless":
		printerr("[SKY] needs <folder> and a renderer")
		get_tree().quit(1)
		return
	var settings: Variant = JSON.parse_string(FileAccess.get_file_as_string(SETTINGS))
	if not settings is Dictionary:
		printerr("[SKY] cannot read %s" % SETTINGS)
		get_tree().quit(1)
		return
	var numbers: Dictionary = settings
	var cells: Array = numbers["cells"]
	var width: int = cells[0]
	var height: int = cells[1] * DIRECTIONS
	var depth: int = cells[2]
	var share: PackedByteArray = FileAccess.get_file_as_bytes(args[0].path_join("share.bin"))
	var ground: PackedByteArray = FileAccess.get_file_as_bytes(args[0].path_join("ground_grid.bin"))
	var slice: int = width * height
	if share.size() != slice * depth or ground.size() != width * depth * HEIGHT_BYTES:
		printerr("[SKY] share.bin holds %d bytes and ground_grid.bin %d, the grid needs %d and %d"
				% [share.size(), ground.size(), slice * depth, width * depth * HEIGHT_BYTES])
		get_tree().quit(1)
		return
	var images: Array[Image] = []
	for z: int in depth:
		images.append(Image.create_from_data(width, height, false, Image.FORMAT_R8, share.slice(z * slice, (z + 1) * slice)))
	var grid: ImageTexture3D = ImageTexture3D.new()
	grid.create(Image.FORMAT_R8, width, height, depth, false, images)
	var heights: ImageTexture = ImageTexture.create_from_image(Image.create_from_data(width, depth, false, Image.FORMAT_RF, ground))
	var failed: int = ResourceSaver.save(grid, SHARE_PATH, ResourceSaver.FLAG_COMPRESS)
	grid.take_over_path(SHARE_PATH)
	failed += ResourceSaver.save(heights, GROUND_PATH, ResourceSaver.FLAG_COMPRESS)
	heights.take_over_path(GROUND_PATH)
	var edges: Array = numbers["box"]
	var left: float = edges[0]
	var back: float = edges[1]
	var across: float = edges[2]
	var along: float = edges[3]
	var def: SkyShareDef = SkyShareDef.new()
	def.share = grid
	def.ground = heights
	def.box = Rect2(left, back, across, along)
	def.top_m = numbers["top_m"]
	def.strength = numbers["strength"]
	def.gain = numbers["gain"]
	failed += ResourceSaver.save(def, SkyShare.PATH)
	print("[SKY] %s saved, errors=%d" % [SkyShare.PATH, failed])
	get_tree().quit(1 if failed != OK else 0)
