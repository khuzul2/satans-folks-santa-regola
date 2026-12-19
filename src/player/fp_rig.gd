class_name FpRig
extends Node3D
## The first-person rig under the camera (art-direction.md 5.5, architecture.md 6.2): the held weapon, the two arms and
## the layers on top. The weapon leads: PlayerCombat (or a preview) hands in the grip frame of the current move in
## camera space; the rig adds sway, bob and recoil last, keeps the grip within what the arms can reach, and the
## two-bone IK puts the hands on it. Everything runs in the physics tick, so physics interpolation smooths it.

const MAT_DIR: String = "res://assets/forged/materials/"
## glTF material name of a held mesh -> the kit material it takes.
const MATERIALS: Dictionary[String, String] = {
	"held_iron": "mat_iron.tres", "held_timber": "mat_timber.tres", "held_rust": "mat_rust.tres",
	"held_pewter": "mat_brass.tres", "held_wax": "mat_wax.tres",
}
const FEEL_PATH: String = "res://content/moves/combat_feel.tres"
## Game-design.md 8.4: the weapon is in the right hand, the left holds the lantern, torch, ward or shield. Bone `_r` is on
## the viewer's right (the model is turned half round, see FpArms.setup).
const DEFAULT_HAND: StringName = &"r"
const OFF_HAND: StringName = &"l"

var feel: CombatFeel
var arms: FpArms
var anchor: Node3D                 # the grip frame of the weapon, in this node's space (the camera's)
var weapon: WeaponDef
var model: Node3D
var grip_main: Node3D
var grip_off: Node3D
var sweep: WeaponSweep
var sway: ViewSway
var pose: Transform3D = Transform3D.IDENTITY      # grip frame of the move, camera space, before the layers
var final_pose: Transform3D = Transform3D.IDENTITY
var lantern: Node3D                # the off hand holds this when the weapon is one-handed
var off_item: Node3D               # whatever else the off hand carries (shield, ward); wins over the lantern
var off_item_grip: Vector3 = Vector3.ZERO     # where the hand takes it, from its origin (camera space)
var layers_on: bool = true
var _draw_t: float = 1.0
var _tuning: PlayerTuning
var _idle_pose: Transform3D = Transform3D.IDENTITY


func setup(c: CombatFeel = null, player_tuning: PlayerTuning = null) -> void:
	feel = c if c != null else load(FEEL_PATH) as CombatFeel
	_tuning = player_tuning
	sway = ViewSway.new(feel)
	arms = FpArms.new()
	arms.name = "Arms"
	add_child(arms)
	arms.setup(feel)
	anchor = Node3D.new()
	anchor.name = "Weapon"
	add_child(anchor)
	visible = false


func has_weapon() -> bool:
	return weapon != null


## Draws a weapon: loads its model, finds the grip markers, builds the sweep from the mesh bounds, raises it.
func equip(w: WeaponDef, idle: Transform3D, animate: bool = true) -> void:
	unequip()
	weapon = w
	_idle_pose = idle
	pose = idle
	model = w.model.instantiate() as Node3D
	anchor.add_child(model)
	grip_main = model.get_node_or_null("grip_main") as Node3D
	grip_off = model.get_node_or_null("grip_off") as Node3D
	if grip_main != null:
		model.position = -grip_main.position
	_dress(model)
	var bounds: AABB = _mesh_bounds(model)
	sweep = WeaponSweep.for_bounds(bounds, feel)
	_draw_t = 0.0 if animate else 1.0
	visible = true
	final_pose = _compose(idle, 0.0)
	_apply(0.0, Vector2.ZERO, Vector3.ZERO, 0.0, true)


func unequip() -> void:
	if model != null:
		anchor.remove_child(model)
		model.queue_free()
	model = null
	weapon = null
	grip_main = null
	grip_off = null
	sweep = null
	visible = false


func _mesh_bounds(n: Node) -> AABB:
	var box: AABB = AABB()
	var found: bool = false
	var todo: Array[Node] = [n]
	while not todo.is_empty():
		var cur: Node = todo.pop_back()
		for c: Node in cur.get_children():
			todo.append(c)
		var mi: MeshInstance3D = cur as MeshInstance3D
		if mi != null and mi.mesh != null:
			var rel: Transform3D = _relative(mi, anchor)
			var b: AABB = rel * mi.mesh.get_aabb()
			box = b if not found else box.merge(b)
			found = true
	return box


## Transform of `node` relative to `ancestor`, without needing the tree.
static func _relative(node: Node3D, ancestor: Node3D) -> Transform3D:
	var tf: Transform3D = Transform3D.IDENTITY
	var cur: Node3D = node
	while cur != null and cur != ancestor:
		tf = cur.transform * tf
		cur = cur.get_parent() as Node3D
	return tf


func _dress(node: Node) -> void:
	var mi: MeshInstance3D = node as MeshInstance3D
	if mi != null:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if mi.mesh != null:
			for s: int in range(mi.mesh.get_surface_count()):
				var src: Material = mi.mesh.surface_get_material(s)
				var key: String = src.resource_name if src != null else ""
				if MATERIALS.has(key):
					mi.set_surface_override_material(s, _kit(MATERIALS[key]))
	for c: Node in node.get_children():
		_dress(c)


## The forged kit material, tuned for a hand-held piece in firelight: warmer, less mirror-dark metal, so a lantern at arm's
## length lights it (the kit values are for the world, where a metallic sword against a night sky reads as a blue cut-out).
func _kit(file: String) -> Material:
	var m: ShaderMaterial = (load(MAT_DIR + file) as ShaderMaterial).duplicate() as ShaderMaterial
	var tint: Variant = m.get_shader_parameter(&"tint")
	if tint is Color:
		var c: Color = tint
		m.set_shader_parameter(&"tint", Color(c.r * 1.25 + 0.06, c.g * 1.1 + 0.03, c.b * 0.85))
	var metal: Variant = m.get_shader_parameter(&"metallic")
	if metal is float:
		var mv: float = metal
		m.set_shader_parameter(&"metallic", mv * feel.held_metallic_mult)
	return m


## A landed blow throws the weapon back.
func recoil(strength: float) -> void:
	sway.recoil(strength)


## Applies `move_pose` (camera space) this tick. `look`: the view turn of the frame. `local_vel`: velocity in the body frame.
func tick(delta: float, move_pose: Transform3D, look: Vector2, local_vel: Vector3, grounded: bool) -> void:
	if weapon == null:
		return
	pose = move_pose
	_draw_t = minf(_draw_t + delta / maxf(feel.draw_s, 0.01), 1.0)
	var ground_speed: float = Vector2(local_vel.x, local_vel.z).length()
	final_pose = _compose(move_pose, ground_speed)
	_apply(delta, look, local_vel, ground_speed, grounded)


func _compose(move_pose: Transform3D, _ground_speed: float) -> Transform3D:
	var drawn: float = smoothstep(0.0, 1.0, _draw_t)
	var lowered: Transform3D = Transform3D(Basis(Vector3.RIGHT, deg_to_rad(-55.0) * (1.0 - drawn)),
		Vector3(0.0, -feel.draw_drop_m * (1.0 - drawn), 0.0))
	return lowered * move_pose


func _apply(delta: float, look: Vector2, local_vel: Vector3, ground_speed: float, grounded: bool) -> void:
	var walk: float = _tuning.walk_speed if _tuning != null else 3.2
	var layer: Transform3D = Transform3D.IDENTITY
	if layers_on:
		layer = sway.tick(delta, look, local_vel, ground_speed, grounded, walk)
	var tf: Transform3D = layer * final_pose
	anchor.transform = tf
	_fit_reach(tf)
	_aim_arms()


## The grips never go further from their shoulders than the arms reach: the weapon follows the hands. With two hands
## the weapon is shifted until both are in reach (a few rounds are enough).
func _fit_reach(tf: Transform3D) -> void:
	var two: bool = weapon != null and weapon.hands >= 2 and grip_off != null
	for round_index: int in range(4):
		var moved: bool = false
		var pairs: Array = [[DEFAULT_HAND, Vector3.ZERO]]
		if two:
			pairs.append([OFF_HAND, tf.basis * (grip_off.position + model.position)])
		for pair: Array in pairs:
			var s: StringName = pair[0]
			var offset: Vector3 = pair[1]
			var a: FpArms.ArmSide = arms.sides[s]
			var limit: float = (a.upper_len + a.lower_len) * feel.arms_scale * feel.reach_margin * 0.97
			var d: Vector3 = tf.origin + offset - _shoulder_cam(s)
			if d.length() > limit:
				tf.origin = _shoulder_cam(s) + d.normalized() * limit - offset
				moved = true
		if not moved:
			break
	anchor.transform = tf


func _shoulder_cam(s: StringName) -> Vector3:
	var a: FpArms.ArmSide = arms.sides[s]
	return arms.transform * a.rest_upper.origin


func _pole_world(s: StringName) -> Vector3:
	var p: Vector3 = feel.pole_left if s == &"l" else feel.pole_right
	return global_transform.basis * p


func _aim_arms() -> void:
	var tip_dir: Vector3 = anchor.global_transform.basis.y
	var main_pos: Vector3 = anchor.global_position
	arms.aim(DEFAULT_HAND, main_pos, tip_dir, _pole_world(DEFAULT_HAND), 1.0)
	if weapon != null and weapon.hands >= 2 and grip_off != null:
		var off_pos: Vector3 = grip_off.global_position
		arms.aim(OFF_HAND, off_pos, tip_dir, _pole_world(OFF_HAND), 1.0)
		return
	if off_item != null and off_item.is_inside_tree() and off_item.visible:
		arms.aim(OFF_HAND, off_item.global_position + global_transform.basis * off_item_grip, global_transform.basis.y,
			_pole_world(OFF_HAND), 0.85)
		return
	if lantern != null and lantern.is_inside_tree():
		var handle: Vector3 = global_transform.basis * feel.lantern_handle_dir
		arms.aim(OFF_HAND, lantern.global_position + global_transform.basis * feel.lantern_grip, handle.normalized(),
			_pole_world(OFF_HAND), 0.8)
		return
	var rest: Vector3 = global_transform * feel.rest_hand_left
	arms.aim(OFF_HAND, rest, global_transform.basis * Vector3(-0.2, 1.0, -0.5), _pole_world(OFF_HAND), 0.45)


## World-space frame of the blade box (grip frame of the weapon).
func weapon_frame() -> Transform3D:
	return anchor.global_transform
