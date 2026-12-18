extends Node
## Windowed captures of the slice terrain into captures/m1-07/ (not headless).
## Run: Godot --path . res://tools/world/capture_terrain.tscn --resolution 1280x720

## Each view: eye position, look-at target, name.
const VIEWS: Array[Dictionary] = [
	{"name": "square_from_above", "eye": Vector3(0, 70, 55), "at": Vector3(0, 0, -15)},
	{"name": "arrival_road", "eye": Vector3(0, 0, 478), "at": Vector3(0, 0, 380), "eye_height": 1.7},
	{"name": "south_road_mid", "eye": Vector3(0, 0, 300), "at": Vector3(0, 0, 200), "eye_height": 1.7},
	{"name": "edge_east_fog", "eye": Vector3(215, 0, 100), "at": Vector3(256, 0, 100), "eye_height": 1.7},
	{"name": "valley_overview", "eye": Vector3(0, 160, 420), "at": Vector3(0, 0, 100)},
	{"name": "lod_seam", "eye": Vector3(-60, 25, 150), "at": Vector3(60, 0, 100)},
]


func _ready() -> void:
	var field: HeightField = HeightField.load_default()
	var packed: PackedScene = load(TerrainConsts.SLICE_WORLD_PATH) as PackedScene
	var world: Node3D = packed.instantiate() as Node3D
	add_child(world)
	var cam: Camera3D = Camera3D.new()
	cam.far = 1500.0
	cam.fov = 75.0
	add_child(cam)
	cam.current = true
	var dir: String = ProjectSettings.globalize_path("res://captures/m1-07")
	DirAccess.make_dir_recursive_absolute(dir)
	for view: Dictionary in VIEWS:
		var eye: Vector3 = view["eye"]
		var at: Vector3 = view["at"]
		var view_name: String = view["name"]
		if view.has("eye_height"):
			var eh: float = view["eye_height"]
			eye.y = field.height_at(eye.x, eye.z) + eh
			at.y = eye.y - 2.0
		cam.global_position = eye
		cam.look_at(at, Vector3.UP)
		for k: int in range(12):
			await get_tree().process_frame
		var img: Image = get_viewport().get_texture().get_image()
		var path: String = "%s/%s.png" % [dir, view_name]
		img.save_png(path)
		print("[CAPTURE] %s %dx%d" % [path, img.get_width(), img.get_height()])
	get_tree().quit(0)
