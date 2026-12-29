extends SceneTree
## Turns bake_room.py's half floats into the game's room: content/light/bounce_<name>.tres and its 3D texture beside it.
## `godot --path . --script res://tools/forge/rooms/pack_room.gd -- <name> <in.bin>`; <name> is a recipe of recipes/.
## Needs a real renderer (a hidden window will do): saved with --headless the texture is empty.

const TEXEL_BYTES: int = 8
const DIRECTIONS: int = 6


func _init() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.size() != 2 or DisplayServer.get_name() == "headless":
		printerr("[ROOM] needs <name> <in.bin> and a renderer")
		quit(1)
		return
	var recipe: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tools/forge/rooms/recipes/%s.json" % args[0]))
	var grid: Array = recipe["grid"]
	var width: int = grid[0]
	var height: int = grid[1] * DIRECTIONS
	var depth: int = grid[2]
	var bytes: PackedByteArray = FileAccess.get_file_as_bytes(args[1])
	var slice: int = width * height * TEXEL_BYTES
	if bytes.size() != slice * depth:
		printerr("[ROOM] %s holds %d bytes, the recipe's grid needs %d" % [args[1], bytes.size(), slice * depth])
		quit(1)
		return
	var images: Array[Image] = []
	for z: int in depth:
		images.append(Image.create_from_data(width, height, false, Image.FORMAT_RGBAH, bytes.slice(z * slice, (z + 1) * slice)))
	var texture: ImageTexture3D = ImageTexture3D.new()
	texture.create(Image.FORMAT_RGBAH, width, height, depth, false, images)
	var path: String = "res://content/light/bounce_%s" % args[0]
	var failed: int = ResourceSaver.save(texture, path + "_texture.res", ResourceSaver.FLAG_COMPRESS)
	texture.take_over_path(path + "_texture.res")
	var box: Array = recipe["box"]
	var from: Array = box[0]
	var to: Array = box[1]
	var lo: Vector3 = _point(from)
	var def: RoomBounceDef = RoomBounceDef.new()
	def.texture = texture
	def.box = AABB(lo, _point(to) - lo)
	var hearth: String = recipe.get("hearth", "")
	def.hearth = NodePath(hearth)
	for lamp: String in recipe.get("lamps", []):
		def.lamps.append(NodePath(lamp))
	def.fire = recipe.get("fire", 1.0)
	def.sky = recipe.get("sky", 1.0)
	def.ambient = recipe.get("ambient", 1.0)
	def.yields_m = recipe.get("yields", 0.0)
	failed += ResourceSaver.save(def, path + ".tres")
	print("[ROOM] %s saved, errors=%d" % [path, failed])
	quit(1 if failed != OK else 0)


func _point(v: Array) -> Vector3:
	var x: float = v[0]
	var y: float = v[1]
	var z: float = v[2]
	return Vector3(x, y, z)
