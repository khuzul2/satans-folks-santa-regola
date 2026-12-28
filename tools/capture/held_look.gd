extends CaptureRunner
## P3-X proof: what the hands hold and wear, through the player's own camera: every weapon, the lantern and the buckler, by day, at
## night without a light, at night with the lantern, and in a closed room by one candle. Same staging every run, so before and after compare.
## `python tools/gd.py capture held_look --out <dir> --size=1920x1080 [--slots=0,1,..,7,buckler,torch,buckler_front,lantern_down] [--conds=day,night,lantern,candle] [--mask=1] [--blood=1]`
## --mask=1 adds a `_mask` shot (arms magenta, wood and grips green, metal blue, the rest black) for tools that measure brightness.

const ARENA: String = "res://scenes/arenas/combat_arena.tscn"
const DT: float = 1.0 / 60.0
const NAMES: Array[String] = ["knife", "pitchfork", "club", "handaxe", "sword", "bow", "crossbow", "throwing_knife"]
const SWORD_SLOT: int = 4
const DAY_HOUR: float = 12.0
const NIGHT_HOUR: float = 23.0
const FLAT: String = """shader_type spatial;
render_mode unshaded;
#include "res://shaders/inc/viewmodel.gdshaderinc"
#include "res://shaders/inc/viewmodel_projection.gdshaderinc"
uniform vec3 paint;
void vertex() {
	if (vm_params.x > 0.0) {
		PROJECTION_MATRIX = viewmodel_projection(PROJECTION_MATRIX, MODELVIEW_MATRIX, VERTEX, vm_params);
	}
}
void fragment() {
	ALBEDO = paint;
}
"""

var _arena: CombatArena
var _p: Player
var _room: Node3D
var _paints: Dictionary[String, ShaderMaterial] = {}


func _build_scene() -> void:
	Game.new_game(7)
	_arena = (load(ARENA) as PackedScene).instantiate() as CombatArena
	_arena.spawn_player = false
	var baked: Node = _arena.get_node_or_null("Environment")
	if baked != null and use_env:
		_arena.remove_child(baked)
		baked.free()
	world_root.add_child(_arena)
	Clock.hold(CombatArena.HOLD, false)
	Clock.set_hour(hour)
	apply_hour(hour)
	_p = _arena.spawn()
	_p.set_physics_process(false)
	_p.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_p.global_position = (_arena.get_node("PlayerSpawn") as Marker3D).global_position + Vector3(0.0, 0.05, 6.0)
	_p.set_look(0.0, -0.05)
	_p.camera.make_current()
	BloodFx.ensure(world_root)
	BloodFx.instance().set_process(false)
	for part: Array in [["arm", Vector3(1.0, 0.0, 1.0)], ["grip", Vector3(0.0, 1.0, 0.0)], ["metal", Vector3(0.0, 0.0, 1.0)], ["other", Vector3.ZERO]]:
		var flat: Shader = Shader.new()
		flat.code = FLAT
		var paint: ShaderMaterial = ShaderMaterial.new()
		paint.shader = flat
		paint.set_shader_parameter(&"paint", part[1])
		var key: String = part[0]
		_paints[key] = paint
	await _settle(40)


func _settle(ticks: int) -> void:
	for i: int in range(ticks):                      # one tick a physics frame: the lantern swings and rises in _process, in real time
		_p.feed(PlayerCommand.new())
		_p._physics_process(DT)
		await get_tree().physics_frame
	await get_tree().process_frame


func _run_shots() -> void:
	for cond: String in arg("conds", "day,night,lantern,candle").split(",", false):
		var at_hour: float = DAY_HOUR if cond == "day" else NIGHT_HOUR
		Clock.set_hour(at_hour)
		apply_hour(at_hour)
		if cond == "candle":
			_room = _make_room(_p.global_position)
		for slot: String in arg("slots", "0,1,2,3,4,5,6,7,buckler").split(",", false):
			var shot: String = slot
			if slot == "buckler_front":
				await _front_shot(cond)
				continue
			if slot == "lantern_down":
				await _down_shots(cond)
				continue
			await _take_lantern(cond == "lantern")
			if slot == "buckler":
				_p.combat.equip_slot(SWORD_SLOT)
				_p.off_hand.grant(OffHand.Kind.SHIELD)
				_p.off_hand.select(OffHand.Kind.SHIELD)
			elif slot == "torch":
				_p.combat.equip_slot(SWORD_SLOT)
				_p.off_hand.grant(OffHand.Kind.TORCH)
				_p.off_hand.select(OffHand.Kind.TORCH)
			else:
				_p.combat.equip_slot(slot.to_int())     # a two-hander sets the lantern on the ground, as in play
				shot = NAMES[slot.to_int()]
			await _settle(70)
			if arg("blood", "") != "":
				_bloody()
			await _settle(30)
			if _p.off_hand.held_light() != null and slot != "torch":
				print("[held_look] %s_%s: from the left hand to the lantern's bar %.3f m" % [cond, shot, _bar_gap()])
			await save_shot("%s_%s" % [cond, shot])
			if arg("mask", "") != "":
				await _mask_shot("%s_%s_mask" % [cond, shot])
		if _room != null:
			_room.free()
			_room = null


## How far the left hand's bone is from the bar of the lantern it holds: the same few centimetres in every shot when the hand holds it.
func _bar_gap() -> float:
	var light: PlayerLantern = _p.off_hand.held_light()
	var bar: Vector3 = light.global_transform * Vector3(0.0, light._pivot_y, 0.0)
	return _p.combat.rig.arms.bone_world(&"l", "hand").distance_to(bar)


## The face of the buckler, which the player who carries it never sees: the same model stood in the world.
func _front_shot(cond: String) -> void:
	_p.combat.rig.visible = false
	_p.lantern.held = false
	var shield: Node3D = Content.weapon(OffHand.SHIELD_PATH).model.instantiate() as Node3D
	world_root.add_child(shield)
	shield.global_transform = _p.camera.global_transform * Transform3D(Basis.from_euler(Vector3(0.15, PI - 0.45, 0.0)), Vector3(0.0, 0.0, -0.75))
	await get_tree().physics_frame
	await save_shot("%s_buckler_front" % cond)
	shield.free()
	_p.lantern.held = true
	_p.combat.rig.visible = true


## The lantern on the ground: set down unlit, set down burning, and that one put out where it lies.
func _down_shots(cond: String) -> void:
	for lit: bool in [false, true]:
		await _take_lantern(lit)
		_p.combat.equip_slot(1)
		await _settle(60)
		var light: DroppedLight = _p.off_hand.dropped[0]
		_p.combat.rig.visible = false
		var to: Vector3 = light.global_position + Vector3(0.0, 0.05, 0.0) - _p.camera.global_position
		_p.set_look(atan2(-to.x, -to.z), atan2(to.y, Vector2(to.x, to.z).length()))
		await _settle(5)
		await save_shot("%s_down_%s" % [cond, "lit" if lit else "unlit"])
		if lit:
			light.extinguish(DroppedLight.REASON_DROWNED)
			await _settle(5)
			await save_shot("%s_down_put_out" % cond)
		_p.set_look(0.0, -0.05)
		_p.combat.rig.visible = true


## The lantern back in the left hand (a two-handed weapon drops it), lit or not.
func _take_lantern(lit: bool) -> void:
	_p.combat.equip_slot(SWORD_SLOT)
	await _settle(5)
	while not _p.off_hand.dropped.is_empty():
		if not _p.off_hand.pick_up(_p.off_hand.dropped[0]):
			fail("the lantern stays on the ground")
			return
	_p.off_hand.select(OffHand.Kind.LANTERN)
	_p.set_lantern_lit(lit)
	await _settle(5)


func _bloody() -> void:
	BloodFx.wash(_p)
	BloodFx.stain(_p, 1.0)
	var rig: Skeleton3D = _p.combat.rig.arms.skeleton
	for bone: int in range(rig.get_bone_count()):
		if rig.get_bone_name(bone).begins_with("hand"):
			BloodFx.stain_at(_p, rig.global_transform * rig.get_bone_global_pose(bone).origin, 1.0)


func _mask_shot(shot: String) -> void:
	var kept: Array[Array] = []
	for node: Node in _p.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = node as MeshInstance3D
		if mi.mesh == null or not mi.is_visible_in_tree():
			continue
		kept.append([mi, mi.material_override])
		for s: int in range(mi.mesh.get_surface_count()):
			var mat: ShaderMaterial = mi.get_active_material(s) as ShaderMaterial
			var key: String = "other"
			if mat != null and mat.shader != null and mat.shader.resource_path.ends_with("master_skin.gdshader"):
				key = "arm"
			elif mat != null and mat.resource_name.ends_with("_grip"):
				key = "grip"
			elif mat != null and mat.resource_name.ends_with("_metal"):
				key = "metal"
			kept.append([mi, s, mi.get_surface_override_material(s)])
			mi.set_surface_override_material(s, _paints[key])
		mi.material_override = null
	await save_shot(shot)
	for k: Array in kept:
		var back: MeshInstance3D = k[0]
		var mat: Material = k[k.size() - 1]
		if k.size() == 2:
			back.material_override = mat
		else:
			var surface: int = k[1]
			back.set_surface_override_material(surface, mat)


## A closed plaster room with one candle in it, open behind the player.
func _make_room(at: Vector3) -> Node3D:
	var room: Node3D = Node3D.new()
	world_root.add_child(room)
	room.global_position = at
	var plaster: StandardMaterial3D = StandardMaterial3D.new()
	plaster.albedo_color = Color(0.3, 0.27, 0.23)
	plaster.roughness = 0.95
	for part: Array in [[Vector3(0.0, 1.3, -3.6), Vector3(3.6, 2.6, 0.2)], [Vector3(-1.8, 1.3, -1.6), Vector3(0.2, 2.6, 4.2)],
			[Vector3(1.8, 1.3, -1.6), Vector3(0.2, 2.6, 4.2)], [Vector3(0.0, 2.7, -1.6), Vector3(3.8, 0.2, 4.4)]]:
		var wall: MeshInstance3D = MeshInstance3D.new()
		var box: BoxMesh = BoxMesh.new()
		box.size = part[1]
		wall.mesh = box
		wall.material_override = plaster
		wall.position = part[0]
		room.add_child(wall)
	var candle: OmniLight3D = OmniLight3D.new()
	candle.light_color = Color(1.0, 0.62, 0.3)
	candle.light_energy = 0.6
	candle.omni_range = 4.0
	candle.shadow_enabled = true
	room.add_child(candle)
	candle.position = Vector3(0.7, 1.2, -1.1)
	return room
