class_name DreamTown
extends Node3D
## STAND-IN, to be replaced by the dream village itself (tasks.csv P3-150): a flat floor under a dim sky, with a post that
## stands for the well. It keeps the contract DreamVisit is written against: SCENE_PATH, `enter`, `leave`, `finished`,
## `fade_out_candle` and `prewarm`.

signal finished

const SCENE_PATH: String = "res://scenes/world/poi/dream_town.tscn"
const DEPTH_M: float = -300.0
const WELL_AT: Vector3 = Vector3(0.0, 0.0, -6.0)

var candle_share: float = 1.0
var well: Interactable

var _player: Player
var _pushed: bool = false
var _hidden: Node3D


static func prewarm(_host: Node) -> void:
	pass


func enter(player: Player) -> void:
	_player = player
	top_level = true
	global_position = Vector3(player.global_position.x, DEPTH_M, player.global_position.z)
	_build()
	player.velocity = Vector3.ZERO
	player.global_position = global_position + Vector3(0.0, 0.1, 0.0)
	player.set_look(0.0, 0.0)
	var main: GameMain = player.get_parent() as GameMain
	if main != null and main.world != null:
		_hidden = main.world
		_hidden.visible = false
	var ctrl: WorldEnvironmentController = WorldEnvironmentController.current()
	if ctrl != null:
		var env: Environment = Environment.new()
		env.background_mode = Environment.BG_COLOR
		env.background_color = Color(0.008, 0.011, 0.018)
		env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		env.ambient_light_color = Color(0.13, 0.17, 0.26)
		env.ambient_light_energy = 0.35
		env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
		env.glow_enabled = true
		env.fog_enabled = true
		env.fog_light_color = Color(0.02, 0.028, 0.045)
		env.fog_density = 0.05
		ctrl.push_override(env)
		_pushed = true


func leave() -> void:
	if _pushed and WorldEnvironmentController.current() != null:
		WorldEnvironmentController.current().pop_override()
	_pushed = false
	if _hidden != null and is_instance_valid(_hidden):
		_hidden.visible = true
	_hidden = null


func fade_out_candle(share: float) -> void:
	candle_share = share


func _exit_tree() -> void:
	leave()


func _build() -> void:
	var floor_body: StaticBody3D = StaticBody3D.new()
	floor_body.collision_layer = Layers.WORLD
	var shape: CollisionShape3D = CollisionShape3D.new()
	var box: BoxShape3D = BoxShape3D.new()
	box.size = Vector3(40.0, 1.0, 40.0)
	shape.shape = box
	shape.position = Vector3(0.0, -0.5, 0.0)
	floor_body.add_child(shape)
	add_child(floor_body)
	var stone: StandardMaterial3D = StandardMaterial3D.new()
	stone.albedo_color = Color(0.2, 0.21, 0.24)
	stone.roughness = 0.9
	_block(Vector3(40.0, 1.0, 40.0), Vector3(0.0, -0.5, 0.0), stone)
	for i: int in range(5):
		_block(Vector3(0.5, 2.6, 0.5), Vector3(-4.0 + 2.0 * float(i), 1.3, -8.0), stone)
	_block(Vector3(1.2, 0.8, 1.2), WELL_AT + Vector3(0.0, 0.4, 0.0), stone)
	well = Interactable.new()
	well.prompt_key = &"PROMPT_DREAM_TOWN_WELL"
	well.position = WELL_AT
	var reach: CollisionShape3D = CollisionShape3D.new()
	var reach_box: BoxShape3D = BoxShape3D.new()
	reach_box.size = Vector3(1.6, 1.6, 1.6)
	reach.shape = reach_box
	reach.position = Vector3(0.0, 0.8, 0.0)
	well.add_child(reach)
	add_child(well)
	well.interacted.connect(func(_actor: Node) -> void: finished.emit())


func _block(size: Vector3, at: Vector3, material: Material) -> void:
	var mesh: BoxMesh = BoxMesh.new()
	mesh.size = size
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = material
	mi.position = at
	add_child(mi)
