class_name BurialPictures
extends CaptureRunner
## The burial props and clips as the game lights them by day, on a piece of ground with real holes in it. Without a graphics card a picture takes
## seconds: only what is kept is drawn.
##   godot --path . res://tools/forge/burial_pictures.tscn -- --out=<dir> --size=640x480 --shot=pits,common,props [--hour=10] [--rise=0.05,0.03]
## pits: a man's grave at each of --states=depth:fill:dead,...   common: the common grave at each of --states=depth:dead:earth[:covered],...
## props: wrapped dead, bier with four, spades.   --views=yaw:height:distance:fov:aim_height:aim_x,...  (yaw 0 from the foot, 90 from the heap's side)
## Files: <shot>_<state>_<view>.png.

const PIT: PackedScene = preload("res://scenes/props/burial/grave_pit.tscn")
const COMMON: PackedScene = preload("res://scenes/props/burial/common_grave.tscn")
const DEAD: PackedScene = preload("res://scenes/props/burial/wrapped_dead.tscn")
const BIER: PackedScene = preload("res://scenes/props/burial/hand_bier.tscn")
const SPADE: PackedScene = preload("res://scenes/props/burial/spade_held.tscn")
const WIDE_M: float = 14.0

var _ground: MeshInstance3D
var _rise: Vector2
var _subject: Node3D


func _build_scene() -> void:
	_draw(false)
	get_tree().physics_interpolation = false
	Clock.hold(&"pictures", false)
	Clock.set_hour(hour)
	apply_hour(hour)
	var rise: PackedStringArray = arg("rise", "0,0").split(",")
	_rise = Vector2(rise[0].to_float(), rise[1].to_float())
	_ground = MeshInstance3D.new()
	world_root.add_child(_ground)
	camera.make_current()


func _run_shots() -> void:
	for shot: String in arg("shot", "pits").split(","):
		match shot:
			"pits":
				await _pits()
			"common":
				await _common()
			"props":
				await _props()


# ------------------------------------------------------------------------------------------------------------ the graves
func _pits() -> void:
	for state: String in arg("states", "0.1:0:0,0.4:0:0,0.7:0:0,1:0:1,1:0.5:1,1:1:1").split(","):
		var s: PackedStringArray = state.split(":")
		var pit: GravePit = PIT.instantiate() as GravePit
		world_root.add_child(pit)
		pit.depth = s[0].to_float()
		pit.fill = s[1].to_float()
		pit.dead = s[2].to_int()
		pit.fit_ground(func(at: Vector2) -> float: return _height(at.x, at.y))
		_open_ground([pit.cut_rect()])
		await _views("pit_%s" % state.replace(":", "_"))
		pit.free()


func _common() -> void:
	for state: String in arg("states", "1:0:0,1:3:0,1:12:0,1:40:0").split(","):
		var s: PackedStringArray = state.split(":")
		var pit: CommonGrave = COMMON.instantiate() as CommonGrave
		world_root.add_child(pit)
		pit.depth = s[0].to_float()
		pit.covered = s[3].to_int() if s.size() > 3 else 0
		pit.dead = s[1].to_int()
		pit.earth = s[2].to_float()
		pit.fit_ground(func(at: Vector2) -> float: return _height(at.x, at.y))
		_open_ground([pit.cut_rect()])
		await _views("common_%s" % state.replace(":", "_"))
		pit.free()


func _props() -> void:
	_open_ground([])
	_subject = Node3D.new()
	world_root.add_child(_subject)
	for i: int in range(3):
		var one: WrappedDead = DEAD.instantiate() as WrappedDead
		_subject.add_child(one)
		one.variant = i
		one.position = Vector3(-1.9 + 0.75 * float(i), WrappedDead.RESTS_M, 0.0)
	var bier: HandBier = BIER.instantiate() as HandBier
	_subject.add_child(bier)
	bier.position.x = 1.2
	for i: int in range(arg("on_bier", "4").to_int()):
		var one: WrappedDead = DEAD.instantiate() as WrappedDead
		bier.add_child(one)
		one.variant = i % 3
		one.transform = bier.place_of(i)
	for i: int in range(2):
		var spade: SpadeHeld = SPADE.instantiate() as SpadeHeld
		spade.rest = SpadeHeld.Rest.LYING if i == 0 else SpadeHeld.Rest.STUCK
		_subject.add_child(spade)
		spade.position = Vector3(2.3, 0.0, 0.3 - 0.9 * float(i))
	await _views("props")
	_subject.free()


# ------------------------------------------------------------------------------------------------------------ ground, light, camera
func _height(x: float, z: float) -> float:
	return _rise.x * x + _rise.y * z + arg("bumps", "0").to_float() * sin(x * 2.1 + 1.0) * sin(z * 1.7)


## A meadow with holes: every line of its grid runs along a hole's edge or beside it.
func _open_ground(holes: Array[Rect2]) -> void:
	var xs: Array[float] = []
	var zs: Array[float] = []
	for i: int in range(57):
		xs.append((float(i) / 56.0 - 0.5) * WIDE_M)
		zs.append(xs[i])
	for hole: Rect2 in holes:
		if hole.has_area():
			xs.append_array([hole.position.x, hole.end.x])
			zs.append_array([hole.position.y, hole.end.y])
	xs.sort()
	zs.sort()
	var made: SurfaceTool = SurfaceTool.new()
	made.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i: int in range(xs.size() - 1):
		for j: int in range(zs.size() - 1):
			var middle: Vector2 = Vector2(xs[i] + xs[i + 1], zs[j] + zs[j + 1]) * 0.5
			var open: bool = false
			for hole: Rect2 in holes:
				open = open or hole.has_point(middle)
			if open:
				continue
			for k: int in [0, 1, 2, 1, 3, 2]:
				var x: float = xs[i + (k & 1)]
				var z: float = zs[j + (k >> 1)]
				made.add_vertex(Vector3(x, _height(x, z), z))
	made.index()
	made.generate_normals()
	_ground.mesh = made.commit()
	var mat: ShaderMaterial = (load("res://assets/forged/materials/mat_grave_soil.tres") as ShaderMaterial).duplicate() as ShaderMaterial
	for map: String in ["albedo", "normal", "roughness", "ao"]:
		mat.set_shader_parameter(StringName(map + "_tex"), load("res://assets/forged/textures/tex_forest_floor/%s.png" % map))
	mat.set_shader_parameter(&"tint", Color(1.1, 1.15, 0.95))
	_ground.material_override = mat


func _views(base: String) -> void:
	var n: int = 0
	for view: String in arg("views", "35:1.6:3.4:50:-0.3:0").split(","):
		var v: PackedFloat64Array = PackedFloat64Array()
		for q: String in view.split(":"):
			v.append(q.to_float())
		var yaw: float = deg_to_rad(v[0])
		var aim: Vector3 = Vector3(v[5] if v.size() > 5 else 0.0, v[4] if v.size() > 4 else 0.0, 0.0)
		point_camera(Vector3(sin(yaw) * v[2], v[1], cos(yaw) * v[2]), aim, v[3] if v.size() > 3 else 50.0)
		await _keep("%s_%d.png" % [base, n])
		n += 1


func _draw(on: bool) -> void:
	RenderingServer.render_loop_enabled = on
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS if on else SubViewport.UPDATE_DISABLED


func _keep(file: String) -> void:
	_draw(true)
	for i: int in range(arg("settle", "3").to_int()):
		await RenderingServer.frame_post_draw
	var image: Image = viewport.get_texture().get_image()
	if file.ends_with(".jpg"):
		image.save_jpg(out_dir.path_join(file), 0.92)
	else:
		image.save_png(out_dir.path_join(file))
	outputs.append(file)
	_draw(false)
