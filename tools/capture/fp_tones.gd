extends Node
## P3-X3: hands and held things in the REAL game, through the player's own camera, with the grade and the film: on the forest road by day,
## at night without a light and at night with the lantern, and in the inn at night. Same staging every run, so before and after compare.
## `python tools/gd.py capture fp_tones --out <dir> --fixed-fps=60 [--conds=day,night,lantern,inn] [--shots=knife,...,buckler,torch,bow_draw]`
## Every shot has a `_mask` twin for tools/forge/fp_tones_measure.py: each material class in a flat colour of its own, all else black.

const MAIN: String = "res://scenes/main.tscn"
const DT: float = 1.0 / 60.0
const HOLD: StringName = &"fp_tones"
const NAMES: Array[String] = ["knife", "pitchfork", "club", "handaxe", "sword", "bow", "crossbow", "throwing_knife"]
const EXTRA: Array[String] = ["buckler", "torch", "bow_draw", "pitchfork_swing"]
const SWORD_SLOT: int = 4
const BOW_SLOT: int = 5
const DRAW_TICKS: int = 75
const FORK_SLOT: int = 1
const SWING_TICKS: int = 22        # the fork on its way through the picture
## condition -> hour, lantern lit, feet x, z, the point looked at
const CONDS: Dictionary[String, Array] = {
	"day": [12.0, false, Vector2(0.0, 330.0), Vector3(0.0, -0.1, 300.0)],
	"night": [23.0, false, Vector2(0.0, 330.0), Vector3(0.0, -0.1, 300.0)],
	"lantern": [23.0, true, Vector2(0.0, 330.0), Vector3(0.0, -0.1, 300.0)],
	"inn": [21.0, false, Vector2(16.76, 89.12), Vector3(23.5, -0.3, 90.0)],
}
const INN_FLOOR_Y: float = -7.7
## material name (start) -> flat colour of the mask
const PAINT: Dictionary[String, Vector3] = {
	"mat_held_ash": Vector3(0.0, 1.0, 0.0), "mat_held_shaft": Vector3(0.0, 1.0, 0.0),
	"held_knife_metal": Vector3(1.0, 0.0, 0.0), "held_knife_grip": Vector3(0.0, 1.0, 0.0),
	"held_throwing_knife_metal": Vector3(1.0, 0.0, 0.0), "held_throwing_knife_grip": Vector3(0.0, 1.0, 0.0),
	"held_handaxe_metal": Vector3(1.0, 0.0, 0.0), "held_handaxe_grip": Vector3(0.0, 1.0, 0.0),
	"held_club_metal": Vector3(1.0, 0.0, 0.0), "held_club_grip": Vector3(0.0, 1.0, 0.0),
	"held_arming_sword_metal": Vector3(1.0, 0.0, 0.0), "held_arming_sword_grip": Vector3(0.0, 1.0, 0.0),
	"held_pitchfork_metal": Vector3(1.0, 0.0, 0.0), "held_pitchfork_grip": Vector3(0.0, 1.0, 0.0),
	"mat_held_boards": Vector3(0.0, 1.0, 0.0), "mat_held_wood": Vector3(0.0, 1.0, 0.0), "mat_held_leather": Vector3(0.0, 0.0, 1.0),
	"mat_held_forged": Vector3(0.0, 1.0, 1.0), "mat_held_steel": Vector3(0.0, 1.0, 1.0),
}
const PAINT_ARM: Vector3 = Vector3(1.0, 0.0, 1.0)
const PAINT_OTHER: Vector3 = Vector3(1.0, 1.0, 0.0)      # brass, horn, string, rust, tow
const FLAT: String = """shader_type spatial;
render_mode unshaded, fog_disabled;
#include "res://shaders/inc/viewmodel.gdshaderinc"
#include "res://shaders/inc/viewmodel_projection.gdshaderinc"
uniform vec3 paint;
void vertex() {
	if (vm_params.x > 0.0) {
		PROJECTION_MATRIX = viewmodel_projection(PROJECTION_MATRIX, MODELVIEW_MATRIX, VERTEX, vm_params);
	}
}
void fragment() {
	ALBEDO = paint * 0.3;      // dim: the tonemapper bleaches a full colour
}
"""

var _out: String = ""
var _conds: PackedStringArray = PackedStringArray(["day", "night", "lantern", "inn"])
var _shots: PackedStringArray = PackedStringArray(NAMES + EXTRA)
var _main: GameMain
var _p: Player
var _env: WorldEnvironmentController
var _weather: WeatherSystem
var _flat: Shader
var _count: int = 0


func _ready() -> void:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			_out = a.substr(6)
		elif a.begins_with("--conds="):
			_conds = a.substr(8).split(",", false)
		elif a.begins_with("--shots="):
			_shots = a.substr(8).split(",", false)
	DirAccess.make_dir_recursive_absolute(_out)
	_flat = Shader.new()
	_flat.code = FLAT
	_run.call_deferred()


func _run() -> void:
	_main = (load(MAIN) as PackedScene).instantiate() as GameMain
	add_child(_main)
	while not _main.is_ready_to_play:
		await get_tree().process_frame
	var picture: Vector2i = Vector2i(1920, 1080)
	get_window().size = picture
	get_window().content_scale_size = picture
	get_window().content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT
	Clock.hold(HOLD, true)
	_env = WorldEnvironmentController.current()
	_weather = get_tree().get_first_node_in_group(WeatherSystem.GROUP) as WeatherSystem
	for n: Node in _main.find_children("*", "CanvasLayer", true, false):
		if not n.is_in_group(&"film_pass"):
			(n as CanvasLayer).visible = false
	_p = _main.player
	_p.set_physics_process(false)
	_p.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_p.combat.set_loadout(CombatArena.loadout(), SWORD_SLOT)
	for item: StringName in CombatArena.AMMO:
		Game.add_item(item, CombatArena.AMMO[item])
	for k: OffHand.Kind in [OffHand.Kind.TORCH, OffHand.Kind.SHIELD]:
		_p.off_hand.grant(k)
	for cond: String in _conds:
		await _place(cond)
		for shot: String in _shots:
			await _take(cond, shot)
	print("[CAPTURE] done shots=%d" % _count)
	get_tree().quit()


func _place(cond: String) -> void:
	var row: Array = CONDS[cond]
	var hour: float = row[0]
	var at: Vector2 = row[2]
	var to: Vector3 = row[3]
	Clock.set_hour(hour)
	Clock.debug_set_weather(Enums.Weather.CLEAR)
	_env.force_state(Enums.Weather.CLEAR, 0)
	_weather.force_weather(Enums.Weather.CLEAR)
	var feet: float = INN_FLOOR_Y if cond == "inn" else _main.ground_y(at.x, at.y)
	_p.global_position = Vector3(at.x, feet + 0.1, at.y)
	_p.velocity = Vector3.ZERO
	for i: int in range(600):
		if _main.streamer.is_settled():
			break
		await get_tree().physics_frame
	var way: Vector3 = Vector3(to.x - at.x, 0.0, to.z - at.y)
	_p.set_look(atan2(-way.x, -way.z), atan2(to.y, way.length()) if cond == "inn" else -0.05)
	_p.camera.make_current()
	await _settle(40)
	_env.snap()
	_weather.snap()
	for gn: Node in _main.find_children("*", "GrassField", true, false):
		(gn as GrassField).update_cells(at, true)
	await _settle(30)


func _settle(ticks: int, cmd: PlayerCommand = null) -> void:
	for i: int in range(ticks):
		_p.feed(cmd if cmd != null else PlayerCommand.new())
		_p._physics_process(DT)
		await get_tree().physics_frame
	await get_tree().process_frame


func _take(cond: String, shot: String) -> void:
	var lit: bool = CONDS[cond][1]
	_p.combat.equip_slot(SWORD_SLOT)
	await _settle(5)
	while not _p.off_hand.dropped.is_empty():
		if not _p.off_hand.pick_up(_p.off_hand.dropped[0]):
			push_error("fp_tones: the lantern stays on the ground")
			break
	var kind: OffHand.Kind = OffHand.Kind.LANTERN
	if shot == "buckler":
		kind = OffHand.Kind.SHIELD
	elif shot == "torch":
		kind = OffHand.Kind.TORCH
	_p.off_hand.select(kind)
	_p.set_lantern_lit(lit)
	await _settle(5)
	var drawn: bool = shot == "bow_draw"
	var swung: bool = shot == "pitchfork_swing"
	if NAMES.has(shot):
		_p.combat.equip_slot(NAMES.find(shot))
	elif drawn:
		_p.combat.equip_slot(BOW_SLOT)
	elif swung:
		_p.combat.equip_slot(FORK_SLOT)
	await _settle(75)
	var none: Array[StringName] = []
	var attack: Array[StringName] = [InputActions.ATTACK]
	if drawn:
		await _settle(1, PlayerCommand.make(Vector2.ZERO, attack, attack))
		await _settle(DRAW_TICKS, PlayerCommand.make(Vector2.ZERO, attack, none))
	if swung:
		await _settle(1, PlayerCommand.make(Vector2.ZERO, attack, attack))
		await _settle(SWING_TICKS)
	await _save("%s_%s" % [cond, shot])
	await _mask("%s_%s_mask" % [cond, shot])
	if drawn or swung:
		await _settle(1, PlayerCommand.make(Vector2.ZERO, none, none))
		await _settle(90)


func _save(label: String) -> void:
	await RenderingServer.frame_post_draw
	if get_viewport().get_texture().get_image().save_png("%s/%s.png" % [_out, label]) != OK:
		push_error("fp_tones: could not save " + label)
	_count += 1
	print("[SHOT] %s" % label)


func _mask(label: String) -> void:
	var kept: Array[Array] = []
	for node: Node in _p.find_children("*", "GeometryInstance3D", true, false):
		var mi: MeshInstance3D = node as MeshInstance3D
		if mi == null:
			continue
		if mi.mesh == null or not mi.is_visible_in_tree():
			continue
		kept.append([mi, mi.material_override])
		for s: int in range(mi.mesh.get_surface_count()):
			var paint: ShaderMaterial = ShaderMaterial.new()
			paint.shader = _flat
			paint.set_shader_parameter(&"paint", _paint_of(mi.get_active_material(s)))
			kept.append([mi, s, mi.get_surface_override_material(s)])
			mi.set_surface_override_material(s, paint)
		mi.material_override = null
	var strength: float = _env.mood.strength      # the grade would turn every paint but red grey; the controller writes it each frame
	_env.mood.strength = 0.0
	_main.world.visible = false
	var film: Array[Node] = get_tree().get_nodes_in_group(&"film_pass")
	for f: Node in film:
		f.set(&"visible", false)
	for i: int in range(3):
		await get_tree().process_frame
	await _save(label)
	for f: Node in film:
		f.set(&"visible", true)
	_main.world.visible = true
	_env.mood.strength = strength
	for k: Array in kept:
		var back: MeshInstance3D = k[0]
		var mat: Material = k[k.size() - 1]
		if k.size() == 2:
			back.material_override = mat
		else:
			var surface: int = k[1]
			back.set_surface_override_material(surface, mat)
	for i: int in range(3):
		await get_tree().process_frame


func _paint_of(m: Material) -> Vector3:
	var mat: ShaderMaterial = m as ShaderMaterial
	if mat == null or mat.shader == null:
		return Vector3.ZERO
	if mat.shader.resource_path.ends_with("master_skin.gdshader"):
		return PAINT_ARM
	for key: String in PAINT:
		if mat.resource_name.begins_with(key):
			return PAINT[key]
	return PAINT_OTHER if mat.shader.resource_path.contains("master_world") or mat.shader.resource_path.contains("viewmodel_cord") else Vector3.ZERO
