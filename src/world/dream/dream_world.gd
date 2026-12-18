class_name DreamWorld
extends Node3D
## The Dream World (game-design.md 3, 16; art-direction.md 7): a church hung upside down over a black
## water plane, no sky, one amber light, 300 m below the village. Three stations along the nave
## (a pew, the font, the altar under the inverted tower) each speak one placeholder line of Satan's.
## The text is placeholder until M4-03.
##
## Contract with OpeningDirector (src/meta/opening.gd): a node with `finished`, and `enter(player)`, which
## moves the player in and gives the controls back. The same scene serves Satan's final command (the
## `dream` console command): `leave()` puts the player back where they stood.
## `finished` is emitted once: after the third station (and a short pause), after `idle_timeout_s` of
## standing still, or by `skip()` (console command `dream_skip`).
##
## There is one WorldEnvironment in the game and the WorldEnvironmentController has no override API (see
## the M1-12 report), so the Dream hides the world's sky behind a black unshaded shell and takes the sun
## and the moon off its own render layer while it is up. Nothing in src/render/ is touched.
##
## Cost (PM1-F5): the overworld (`GameMain.world`) is hidden while the Dream is up and shown again when it
## leaves or is freed, so nothing of the village (or its sun shadow cascades) is drawn 300 m above. All the
## static church kit is merged once into one ArrayMesh (one surface per material) and shared by every Dream
## instance; `prewarm()` builds it and compiles the shaders during loading, so entering has no hitch.

signal finished
signal station_used(index: int)

const SCENE_PATH: String = "res://scenes/world/poi/dream.tscn"
const GROUP: StringName = &"dream_world"
const DEPTH_M: float = -300.0
## All the Dream's meshes sit on this render layer (20); the world's sun and moon do not light it.
const RENDER_LAYER: int = 1 << 19
const DRONE_CUE: StringName = &"cue_drone_rumble"
const WATER_SHADER: String = "res://shaders/dream_water.gdshader"
const KIT: String = "res://assets/library/quaternius-modular-ruins/models/structures/quaternius-modular-ruins/lowpoly_structure_quaternius-modular-ruins_%s_unrigged.glb"
const PROP: String = "res://assets/library/%s/models/props/%s/lowpoly_prop_%s_%s_unrigged.glb"
const TOWER: String = "res://assets/library/quaternius-medieval-village-megakit/models/structures/quaternius-medieval-village-megakit/lowpoly_structure_quaternius-medieval-village-megakit_roof-tower-round-tiles_unrigged.glb"
const MAT_STONE: String = "res://assets/forged/materials/mat_church_stone.tres"
const MAT_PLANKS: String = "res://assets/forged/materials/mat_planks.tres"
## Subtitle size in the 1920x1080 reference (about 33 px at 900p; the theme's body text is 22 px at 900p).
const SUBTITLE_SIZE: int = 40
const AMBER: Color = Color(1.0, 0.62, 0.26)
## The merged church kit, built once (see `_bake`) and shared by every Dream.
static var _baked: ArrayMesh = null

## Geometry, in metres, local to the scene root. The player enters at +Z and walks to -Z.
const CEILING_Y: float = 8.0
const NAVE_HALF_WIDTH: float = 7.0
const NAVE_Z_FRONT: float = 6.0
const NAVE_Z_BACK: float = -44.0
const COLUMN_X: float = 4.0
const SPAWN: Vector3 = Vector3(0.0, 0.2, 4.0)
const LANTERN: Vector3 = Vector3(0.0, 3.4, -16.0)
const TOWER_Z: float = -34.0
const FONT_Z: float = -20.0
const PEW_Z: float = -8.0

@export var idle_timeout_s: float = 60.0
@export var outro_delay_s: float = 4.5
@export var line_hold_s: float = 7.0

var player: Player = null
var stations: Array[DreamStation] = []
var used: int = 0
var is_finished: bool = false
var idle_s: float = 0.0
var subtitle: Label
var lantern: OmniLight3D
var water_material: ShaderMaterial = null

var _saved_position: Vector3 = Vector3.ZERO
var _saved_yaw: float = 0.0
var _saved_pitch: float = 0.0
var _saved_scripted: bool = false
var _saved_masks: Dictionary[DirectionalLight3D, int] = {}
var _last_position: Vector3 = Vector3.ZERO
var _last_yaw: float = 0.0
var _line_tween: Tween = null
var _entered: bool = false
var _static_root: Node3D = null
var _hidden_world: Node3D = null
var _wake: float = 0.0


func _ready() -> void:
	add_to_group(GROUP)
	top_level = true
	global_position = Vector3(0.0, DEPTH_M, 0.0)
	_build()


func _exit_tree() -> void:
	_restore_lights()
	_show_world()


## Moves the player into the Dream and gives them the controls. The Dream is placed 300 m below the player
## (same x and z, so the streamer has nothing new to load).
func enter(p_player: Player) -> void:
	player = p_player
	_entered = true
	_saved_position = player.global_position
	_saved_yaw = player.rotation.y
	_saved_pitch = player.head.rotation.x if player.head != null else 0.0
	_saved_scripted = player.scripted
	global_position = Vector3(player.global_position.x, DEPTH_M, player.global_position.z)
	if water_material != null:
		water_material.set_shader_parameter(&"lantern_pos", global_position + LANTERN)
	player.velocity = Vector3.ZERO
	player.global_position = global_position + SPAWN
	player.set_look(0.0, 0.0)
	player.scripted = false
	_last_position = player.global_position
	_last_yaw = player.rotation.y
	_dim_world_lights()
	_hide_world()
	Audio.play_at(DRONE_CUE, player.global_position)
	Log.info(&"world", &"dream_enter", {})


## Puts the player back where they stood (the console command; the opening places the player itself).
func leave() -> void:
	if player != null and is_instance_valid(player):
		player.velocity = Vector3.ZERO
		player.global_position = _saved_position
		player.set_look(_saved_yaw, _saved_pitch)
		player.scripted = _saved_scripted
	_restore_lights()
	_show_world()


## `dream_skip`: ends the Dream now.
func skip() -> void:
	_finish()


func station_count() -> int:
	return stations.size()


func _physics_process(delta: float) -> void:
	if not _entered or player == null:
		return
	_update_water(delta)
	if is_finished:
		return
	var moved: bool = player.global_position.distance_to(_last_position) > 0.02 \
			or absf(player.rotation.y - _last_yaw) > 0.002
	_last_position = player.global_position
	_last_yaw = player.rotation.y
	idle_s = 0.0 if moved else idle_s + delta
	if idle_s >= idle_timeout_s:
		Log.info(&"world", &"dream_idle_exit", {})
		_finish()


func _on_station(station: DreamStation) -> void:
	if station.done:
		return
	station.done = true
	station.interactable.enabled = false
	used += 1
	_say(station.line_key)
	station_used.emit(stations.find(station))
	if used >= stations.size() and not is_finished:
		await get_tree().create_timer(outro_delay_s, false).timeout
		if not is_inside_tree():
			return
		_finish()


func _finish() -> void:
	if is_finished:
		return
	is_finished = true
	finished.emit()


func _say(key: StringName) -> void:
	subtitle.text = tr(key)
	if _line_tween != null:
		_line_tween.kill()
	subtitle.modulate.a = 0.0
	_line_tween = create_tween()
	_line_tween.tween_property(subtitle, "modulate:a", 1.0, 0.8)
	_line_tween.tween_interval(line_hold_s)
	_line_tween.tween_property(subtitle, "modulate:a", 0.0, 1.6)


## The ripples follow the player: they spread from where they stand, stronger while they walk.
func _update_water(delta: float) -> void:
	if water_material == null:
		return
	var speed: float = Vector2(player.velocity.x, player.velocity.z).length()
	_wake = lerpf(_wake, clampf(speed / 3.0, 0.0, 1.0), clampf(delta * 4.0, 0.0, 1.0))
	water_material.set_shader_parameter(&"player_pos", player.global_position)
	water_material.set_shader_parameter(&"wake", _wake)


# --- the overworld is not drawn while the Dream is up ---------------------------------------------------

func _hide_world() -> void:
	if _hidden_world != null:
		return
	var main: GameMain = player.get_parent() as GameMain
	if main == null or main.world == null:
		return
	_hidden_world = main.world
	_hidden_world.visible = false


func _show_world() -> void:
	if _hidden_world != null and is_instance_valid(_hidden_world):
		_hidden_world.visible = true
	_hidden_world = null


## True while the overworld is hidden by the Dream.
func world_hidden() -> bool:
	return _hidden_world != null


# --- the sun and the moon stay out ----------------------------------------------------------------

func _dim_world_lights() -> void:
	var ctrl: WorldEnvironmentController = WorldEnvironmentController.current()
	if ctrl == null:
		return
	for light: DirectionalLight3D in [ctrl.sun, ctrl.moon]:
		if light != null and not _saved_masks.has(light):
			_saved_masks[light] = light.light_cull_mask
			light.light_cull_mask = light.light_cull_mask & ~RENDER_LAYER


func _restore_lights() -> void:
	for light: DirectionalLight3D in _saved_masks:
		if is_instance_valid(light):
			light.light_cull_mask = _saved_masks[light]
	_saved_masks.clear()


# --- building ---------------------------------------------------------------------------------------

func _build() -> void:
	_build_shell()
	_build_water()
	_build_collision()
	_build_statics()
	_build_stations()
	_build_light()
	_build_ui()


## The church, the tower, the altar, the pews and the font's stem: merged into one mesh the first time, and
## the same mesh every time after.
func _build_statics() -> void:
	if _baked == null:
		_static_root = Node3D.new()
		_build_nave()
		_build_tower_and_altar()
		_build_pews()
		_build_font()
		_baked = _bake(_static_root)
		_static_root.free()
		_static_root = null
	var node: MeshInstance3D = MeshInstance3D.new()
	node.name = "Church"
	node.mesh = _baked
	node.layers = RENDER_LAYER
	add_child(node)


## Merges every mesh under `root` into one ArrayMesh with one surface per material.
static func _bake(root: Node3D) -> ArrayMesh:
	var tools: Dictionary[Material, SurfaceTool] = {}
	_collect(root, Transform3D.IDENTITY, tools)
	var mesh: ArrayMesh = ArrayMesh.new()
	for mat: Material in tools:
		tools[mat].commit(mesh)
	return mesh


static func _collect(node: Node, parent_xf: Transform3D, tools: Dictionary[Material, SurfaceTool]) -> void:
	for child: Node in node.get_children():
		var n3: Node3D = child as Node3D
		if n3 == null:
			continue
		var xf: Transform3D = parent_xf * n3.transform
		var mi: MeshInstance3D = n3 as MeshInstance3D
		if mi != null and mi.mesh != null:
			for surf: int in range(mi.mesh.get_surface_count()):
				var mat: Material = mi.material_override
				if mat == null:
					mat = mi.get_surface_override_material(surf)
				if mat == null:
					mat = mi.mesh.surface_get_material(surf)
				if mat == null:
					mat = StandardMaterial3D.new()
				if not tools.has(mat):
					var st: SurfaceTool = SurfaceTool.new()
					st.begin(Mesh.PRIMITIVE_TRIANGLES)
					st.set_material(mat)
					tools[mat] = st
				tools[mat].append_from(mi.mesh, surf, xf)
		_collect(n3, xf, tools)


## Builds the merged church and compiles the Dream's shaders in a tiny off-screen viewport, so that
## entering it later costs nothing. Call it while the game is loading; it is safe to call twice.
static func prewarm(host: Node) -> void:
	if _baked != null or host == null or not host.is_inside_tree():
		return
	var port: SubViewport = SubViewport.new()
	port.own_world_3d = true
	port.size = Vector2i(64, 64)
	port.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	host.add_child(port)
	var dream: DreamWorld = (load(SCENE_PATH) as PackedScene).instantiate() as DreamWorld
	port.add_child(dream)
	var cam: Camera3D = Camera3D.new()
	cam.position = Vector3(0.0, 1.6, 4.0)
	cam.rotation.y = 0.0
	cam.far = 200.0
	port.add_child(cam)
	cam.global_position = dream.global_position + Vector3(0.0, 1.6, 4.0)
	cam.current = true
	var tree: SceneTree = host.get_tree()
	for i: int in range(3):
		await tree.process_frame
	port.queue_free()


func _build_shell() -> void:
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_color = Color.BLACK
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_FRONT          # seen from the inside
	mat.disable_fog = true
	var box: BoxMesh = BoxMesh.new()
	box.size = Vector3(90.0, 40.0, 130.0)
	var shell: MeshInstance3D = MeshInstance3D.new()
	shell.name = "Shell"
	shell.mesh = box
	shell.material_override = mat
	shell.layers = RENDER_LAYER
	shell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shell.position = Vector3(0.0, 4.0, -20.0)
	add_child(shell)


func _build_water() -> void:
	var mat: ShaderMaterial = ShaderMaterial.new()
	mat.shader = load(WATER_SHADER) as Shader
	mat.set_shader_parameter(&"lantern_pos", global_position + LANTERN)
	water_material = mat
	var plane: PlaneMesh = PlaneMesh.new()
	plane.size = Vector2(80.0, 120.0)
	plane.subdivide_width = 1
	plane.subdivide_depth = 1
	var water: MeshInstance3D = MeshInstance3D.new()
	water.name = "Water"
	water.mesh = plane
	water.material_override = mat
	water.layers = RENDER_LAYER
	water.position = Vector3(0.0, 0.0, -20.0)
	add_child(water)


func _build_collision() -> void:
	var body: StaticBody3D = StaticBody3D.new()
	body.name = "Collision"
	body.collision_layer = Layers.WORLD
	body.collision_mask = 0
	add_child(body)
	# The floor: a few centimetres under the water, so the player walks on it.
	_box_shape(body, Vector3(0.0, -0.53, -20.0), Vector3(40.0, 1.0, 70.0))
	var wall_x: float = NAVE_HALF_WIDTH + 2.0
	_box_shape(body, Vector3(wall_x + 0.5, 5.0, -20.0), Vector3(1.0, 12.0, 70.0))
	_box_shape(body, Vector3(-wall_x - 0.5, 5.0, -20.0), Vector3(1.0, 12.0, 70.0))
	_box_shape(body, Vector3(0.0, 5.0, NAVE_Z_FRONT + 2.5), Vector3(40.0, 12.0, 1.0))
	_box_shape(body, Vector3(0.0, 5.0, NAVE_Z_BACK - 1.5), Vector3(40.0, 12.0, 1.0))


func _box_shape(body: StaticBody3D, at: Vector3, size: Vector3) -> void:
	var shape: CollisionShape3D = CollisionShape3D.new()
	var box: BoxShape3D = BoxShape3D.new()
	box.size = size
	shape.shape = box
	shape.position = at
	body.add_child(shape)


## The church kit, turned over: floor tiles become the ceiling, columns and arches hang from it.
func _build_nave() -> void:
	var hung: Basis = Basis(Vector3.RIGHT, PI)               # upside down: the kit's top faces the water
	var side: Basis = Basis(Vector3.UP, PI * 0.5) * hung      # same, turned to run along Z
	var x: float = -NAVE_HALF_WIDTH + 1.0
	while x <= NAVE_HALF_WIDTH - 0.5:
		var z: float = NAVE_Z_FRONT - 1.0
		while z >= NAVE_Z_BACK + 0.5:
			_kit("floor-standard", Transform3D(hung, Vector3(x, CEILING_Y, z)))
			z -= 2.0
		x += 2.0
	var z_col: float = 2.0
	while z_col >= NAVE_Z_BACK + 4.0:
		for sx: float in [-1.0, 1.0]:
			_kit("column-round", Transform3D(hung, Vector3(sx * COLUMN_X, CEILING_Y, z_col)))
			_kit("column-round", Transform3D(hung, Vector3(sx * COLUMN_X, CEILING_Y - 4.0, z_col)))
			_kit("arch-gothic", Transform3D(side, Vector3(sx * COLUMN_X, CEILING_Y, z_col - 2.0)))
		z_col -= 4.0
	# The end wall: three pointed arches over the dark.
	for ex: float in [-4.0, 0.0, 4.0]:
		_kit("wall-arch-gothic", Transform3D(hung, Vector3(ex, CEILING_Y, NAVE_Z_BACK + 0.4)))
	_kit("window-open-double", Transform3D(hung, Vector3(-6.0, CEILING_Y, NAVE_Z_BACK + 0.4)))
	_kit("window-open-double", Transform3D(hung, Vector3(6.0, CEILING_Y, NAVE_Z_BACK + 0.4)))


func _build_tower_and_altar() -> void:
	var hung: Basis = Basis(Vector3.RIGHT, PI)
	var tower: Node3D = _place(TOWER, Transform3D(hung, Vector3(0.0, CEILING_Y + 0.4, TOWER_Z)))
	tower.name = "InvertedTower"
	var altar: Node3D = _place(PROP % ["kenney-graveyard-kit", "kenney-graveyard-kit", "kenney-graveyard-kit", "altar-stone"],
			Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 2.2), Vector3(0.0, 0.0, TOWER_Z)))
	altar.name = "Altar"
	_candles(Vector3(-0.6, 1.07, TOWER_Z))
	_candles(Vector3(0.6, 1.07, TOWER_Z))


func _candles(at: Vector3) -> void:
	_place(PROP % ["quaternius-modular-ruins", "quaternius-modular-ruins", "quaternius-modular-ruins", "candles-1"],
			Transform3D(Basis.IDENTITY, at))


func _build_pews() -> void:
	var z: float = -2.0
	while z >= -16.0:
		for sx: float in [-1.0, 1.0]:
			_pew(Vector3(sx * 2.6, 0.0, z))
		z -= 3.0


## A bench of planks, standing in the water.
func _pew(at: Vector3) -> void:
	var mat: Material = load(MAT_PLANKS) as Material
	var pew: Node3D = Node3D.new()
	pew.name = "Pew"
	pew.position = at
	_static_root.add_child(pew)
	_mesh_box(pew, Vector3(2.2, 0.08, 0.5), Vector3(0.0, 0.45, 0.0), mat)
	_mesh_box(pew, Vector3(2.2, 0.55, 0.07), Vector3(0.0, 0.8, 0.28), mat)
	_mesh_box(pew, Vector3(0.08, 0.45, 0.5), Vector3(-1.05, 0.22, 0.0), mat)
	_mesh_box(pew, Vector3(0.08, 0.45, 0.5), Vector3(1.05, 0.22, 0.0), mat)


func _build_font() -> void:
	var stone: Material = load(MAT_STONE) as Material
	var pedestal: Node3D = _place(KIT % "column-round-short", Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, FONT_Z)))
	pedestal.name = "FontPedestal"
	var bowl: CylinderMesh = CylinderMesh.new()
	bowl.top_radius = 0.6
	bowl.bottom_radius = 0.45
	bowl.height = 0.22
	var bowl_node: MeshInstance3D = MeshInstance3D.new()
	bowl_node.name = "FontBowl"
	bowl_node.mesh = bowl
	bowl_node.material_override = stone
	bowl_node.layers = RENDER_LAYER
	bowl_node.position = Vector3(0.0, 1.85, FONT_Z)
	_static_root.add_child(bowl_node)
	var pool: CylinderMesh = CylinderMesh.new()
	pool.top_radius = 0.5
	pool.bottom_radius = 0.5
	pool.height = 0.02
	var pool_mat: StandardMaterial3D = StandardMaterial3D.new()
	pool_mat.albedo_color = Color.BLACK
	pool_mat.roughness = 0.02
	pool_mat.metallic = 0.0
	pool_mat.emission_enabled = true
	pool_mat.emission = AMBER
	pool_mat.emission_energy_multiplier = 0.25
	var pool_node: MeshInstance3D = MeshInstance3D.new()
	pool_node.name = "FontWater"
	pool_node.mesh = pool
	pool_node.material_override = pool_mat
	pool_node.layers = RENDER_LAYER
	pool_node.position = Vector3(0.0, 1.97, FONT_Z)
	_static_root.add_child(pool_node)


## The three places that speak, in the order of the walk's stations.
func _build_stations() -> void:
	_station(&"PROMPT_DREAM_ALTAR", &"DREAM_ALTAR", Vector3(0.0, 0.7, TOWER_Z), 1.9)
	_station(&"PROMPT_DREAM_PEW", &"DREAM_PEW", Vector3(-2.6, 0.6, PEW_Z + 1.0), 1.7)
	_station(&"PROMPT_DREAM_FONT", &"DREAM_FONT", Vector3(0.0, 1.5, FONT_Z), 1.7)


func _build_light() -> void:
	lantern = OmniLight3D.new()
	lantern.name = "Lantern"
	lantern.light_color = AMBER
	lantern.light_energy = 16.0
	lantern.omni_range = 46.0
	lantern.omni_attenuation = 1.1
	lantern.shadow_enabled = true
	lantern.position = LANTERN
	add_child(lantern)
	var bulb: SphereMesh = SphereMesh.new()
	bulb.radius = 0.16
	bulb.height = 0.32
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_color = AMBER
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.emission_enabled = true
	mat.emission = AMBER
	mat.emission_energy_multiplier = 3.0
	var node: MeshInstance3D = MeshInstance3D.new()
	node.name = "LanternBulb"
	node.mesh = bulb
	node.material_override = mat
	node.layers = RENDER_LAYER
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.position = LANTERN
	add_child(node)
	# A local haze so the single light has something to light in the air.
	var fog: FogVolume = FogVolume.new()
	fog.name = "Haze"
	fog.size = Vector3(30.0, 12.0, 60.0)
	fog.position = Vector3(0.0, 4.0, -18.0)
	var fog_mat: FogMaterial = FogMaterial.new()
	fog_mat.density = 0.03
	fog_mat.albedo = Color(0.35, 0.28, 0.2)
	fog_mat.emission = Color(0.0, 0.0, 0.0)
	fog.material = fog_mat
	add_child(fog)


func _build_ui() -> void:
	var layer: CanvasLayer = CanvasLayer.new()
	layer.name = "Subtitles"
	layer.layer = 105          # above the fade overlay (100), below the dream placeholder (110) and the pause menu
	add_child(layer)
	var ui: Control = Control.new()
	UiTheme.fill(ui)
	layer.add_child(ui)
	subtitle = Label.new()
	subtitle.anchor_left = 0.0
	subtitle.anchor_right = 1.0
	subtitle.anchor_top = 1.0
	subtitle.anchor_bottom = 1.0
	subtitle.offset_left = 320.0
	subtitle.offset_right = -320.0
	subtitle.offset_top = -330.0
	subtitle.offset_bottom = -230.0
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	subtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	subtitle.add_theme_font_size_override(&"font_size", SUBTITLE_SIZE)
	subtitle.add_theme_color_override(&"font_color", Color(1.0, 0.86, 0.66))
	subtitle.add_theme_color_override(&"font_outline_color", Color.BLACK)
	subtitle.add_theme_constant_override(&"outline_size", 10)
	subtitle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	subtitle.modulate.a = 0.0
	ui.add_child(subtitle)


func _station(prompt: StringName, line: StringName, at: Vector3, reach: float) -> void:
	var s: DreamStation = DreamStation.new()
	s.name = "Station%d" % (stations.size() + 1)
	s.line_key = line
	s.position = at
	var area: Interactable = Interactable.new()
	area.name = "Interactable"
	area.prompt_key = prompt
	var shape: CollisionShape3D = CollisionShape3D.new()
	var sphere: SphereShape3D = SphereShape3D.new()
	sphere.radius = reach * 0.5
	shape.shape = sphere
	area.add_child(shape)
	s.add_child(area)
	s.interactable = area
	add_child(s)
	area.interacted.connect(func(_actor: Node) -> void: _on_station(s))
	stations.append(s)


func _kit(piece: String, at: Transform3D) -> Node3D:
	return _place(KIT % piece, at)


func _place(path: String, at: Transform3D) -> Node3D:
	var node: Node3D = (load(path) as PackedScene).instantiate() as Node3D
	node.transform = at
	_static_root.add_child(node)
	return node


func _mesh_box(parent: Node3D, size: Vector3, at: Vector3, mat: Material) -> void:
	var box: BoxMesh = BoxMesh.new()
	box.size = size
	var node: MeshInstance3D = MeshInstance3D.new()
	node.mesh = box
	node.material_override = mat
	node.layers = RENDER_LAYER
	node.position = at
	parent.add_child(node)


# --- console commands (DebugCommands calls these) -----------------------------------------------------

static func active(tree: SceneTree) -> DreamWorld:
	return tree.get_first_node_in_group(GROUP) as DreamWorld


## `dream`: enters the Dream for testing; leaves when it is finished. Returns the console line.
static func debug_enter(tree: SceneTree) -> String:
	if active(tree) != null:
		return "error: the dream is already running"
	var p: Player = tree.get_first_node_in_group(GroupNames.PLAYER) as Player
	if p == null:
		return "error: no player"
	var dream: DreamWorld = (load(SCENE_PATH) as PackedScene).instantiate() as DreamWorld
	p.get_parent().add_child(dream)
	dream.enter(p)
	dream.finished.connect(func() -> void:
		dream.leave()
		dream.queue_free(), CONNECT_ONE_SHOT)
	return "dream: entered (dream_skip leaves)"


## `dream_skip`: ends the running Dream.
static func debug_skip(tree: SceneTree) -> String:
	var dream: DreamWorld = active(tree)
	if dream == null:
		return "error: no dream is running"
	dream.skip()
	return "dream: skipped"
