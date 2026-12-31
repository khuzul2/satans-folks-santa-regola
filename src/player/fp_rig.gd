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
	"held_forged": "held/mat_held_forged.tres",       # P3-I: used as authored, see make_kit
}
const HELD_STEEL_GAIN: float = 0.9          # P3-G, see make_kit
const HELD_STEEL_METAL_MULT: float = 0.9
const HELD_WOOD_GAIN: float = 1.8
const HELD_STEEL_ROUGH: float = 0.34
const VIEW_PRIORITY: int = -100          # P3-V: the rig's physics process runs before anything that reads the weapon (the player's is 0)
const BREAK_S: float = 0.28                  # P3-Z: a ranged state broken off is left in this time
const TAKE_UP_S: float = 0.17                # ... and one taken up from a raised weapon (the crank) is reached in this
const CORD_SHADER: String = "res://shaders/viewmodel_cord.gdshader"
const FEEL_PATH: String = "res://content/moves/combat_feel.tres"
## Game-design.md 8.4: the weapon is in the right hand, the left holds the lantern, torch, ward or shield. Bone `_r` is on
## the viewer's right (the model is turned half round, see FpArms.setup).
## Held weapons are also on a render layer of their own (the 13th), which a soft warm fill lights while a flame burns in the left
## hand: a flat blade held side-on to the lantern would otherwise take no light at all and read as a blue cut-out.
const WEAPON_LAYER: int = 1 << 12
const DEFAULT_HAND: StringName = &"r"
const OFF_HAND: StringName = &"l"
## P3-U: the authored poses the rig picks itself (a weapon's own come from WeaponDef.grip, see GripSpec).
const POSE_OPEN: StringName = &"relaxed"
const POSE_BAIL: StringName = &"lantern_bail"
const POSE_TORCH: StringName = &"fist_30"
const POSE_ITEM: StringName = &"fist_30"
const POSE_CRANK: StringName = &"fist_30"
## P3-V: with an authored carried arm, the fists that leave it for an action: the bow's string hand, the crank of the crossbow.
const POSE_STRING: StringName = &"string_pinch"
const POSE_STOCK: StringName = &"pole_60"
const BLEND_EYE_PASSES: int = 3       # P3-V: how often an arm blend is pushed out from the eye

## Kit materials are made once and kept. A weapon drawn and put away within one frame (the loadout equips twice at the start)
## would otherwise free its fresh materials while the renderer still has an instance update queued for them, and the engine
## logs `Parameter "material" is null` (material_casts_shadows) once per surface.
static var _kit_cache: Dictionary[String, Material] = {}


class Cluster:
	var centre: Vector3
	var radius: float = 0.0
	var points: PackedVector3Array = PackedVector3Array()


class Geometry:
	var clusters: Array[Cluster]
	var bounds: AABB
	var tip: Vector3
	var surface: PackedVector3Array


static var _no_rids: Array[RID] = []
const CLUSTER_M: float = 0.12
const GRIP_RETURN_S: float = 0.2
static var _geometry: Dictionary[StringName, Geometry] = {}      # per weapon id


class ArmState:
	var wrist: Vector3
	var pole: Vector3
	var shoulder: Vector3
	var hand: Basis
	var forearm: Vector3
	var frame: Transform3D           # the weapon's frame (camera space) ...
	var near: float = -1.0           # ... and how near the eye it came (worked out when a blend first asks)


class ArmBlend:
	var frame: Transform3D
	var pole: Vector3
	var shoulder: Vector3

var _wall_query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(Vector3.ZERO, Vector3.ZERO, Layers.WORLD | Layers.DOOR)
var feel: CombatFeel
var arms: FpArms
var anchor: Node3D                 # the grip frame of the weapon, in this node's space (the camera's): where the weapon IS this tick (sweep, tests)
## P3-V: what the anchor holds is drawn under `view`. Neither is interpolated by the engine: the playtest found the engine drawing the anchor at a stale pose of
## an earlier swing while the hands (which the rig interpolates itself) were at the guard: an empty fist, the sword floating. Now blend_hands places
## the weapon and the hands from the same two ticks with the same fraction, so that one cannot be drawn without the other.
var view: Node3D
var weapon: WeaponDef
var model: Node3D
var grip_main: Node3D
var grip_off: Node3D
var sweep: WeaponSweep
var sway: ViewSway
var pose: Transform3D = Transform3D.IDENTITY      # grip frame of the move, camera space, before the layers
var final_pose: Transform3D = Transform3D.IDENTITY
var lantern: PlayerLantern         # the off hand holds this when the weapon is one-handed (the lantern or the torch)
var off_item: Node3D               # whatever else the off hand carries (shield, ward); wins over the lantern
var off_item_grip: Vector3 = Vector3.ZERO     # where the hand takes it, from its origin (camera space)
var layers_on: bool = true
## Crossbow cranking (PlayerRanged sets these each tick): the left hand leaves the fore-end for the winding handle at the stock and
## turns it round `crank_hand_local` (the weapon frame) by `crank_angle`; `crank_w` is 0 when not cranking.
var crank_w: float = 0.0
var crank_hand_local: Vector3 = Vector3.ZERO
var crank_axle_local: Vector3 = Vector3.ZERO     # P2-J: the axle of the winding handle (the weapon frame); the handle prop turns about it
var crank_prop: Node3D                           # the handle itself, drawn while the crank turns: the left fist closes round its knob
var weapon_fill: OmniLight3D
var arms_fill: OmniLight3D             # the arms' own faint light (fill_color)
var viewmodel_params: Vector4 = Vector4.ZERO   # P3-G: shaders/inc/viewmodel.gdshaderinc (x = 0: off)
## P2-B: pressed to a wall, the weapon is drawn back toward the body and its tip raised so that it does not poke through. PlayerCombat
## switches it off while the blade strikes (the sweep then meets the wall and the swing stops there).
var wall_pull_on: bool = true
var wall_pull: float = 0.0          # 0..1 of the most the weapon is drawn back (smoothed)
var wall_forward_m: float = 100.0   # P2-J: how far ahead of the eye the nearest wall under the weapon's rays is (what a long weapon laid across the body may reach)
var off_item_id: StringName = &""          # P3-V: the carried arm of what the off hand holds (&"shd_buckler"), when one is authored
var bow_raised: float = 0.0                 # P3-V: 0 carried, 1 raised to the aim (PlayerRanged): the bow arm and the string arm go to their authored states
var bow_draw: float = 0.0                   # P3-V: the share of the draw the string is at
var string_w: float = 0.0                   # P3-V: how far the bow's free hand has gone to the string (PlayerRanged): 0 free, 1 on it
var _offset_cam: Vector3 = Vector3.ZERO      # P3-V: the shoulder offset of the aim being made
var _grip_action: GripSpec                  # P3-V: the second hand's string or crank grip, when the weapon's carried arm is authored
var move_shoulder: Vector3 = Vector3.ZERO    # P3-V: the shoulder offset of the weapon hand in an authored swing (camera space)
var hit_pull_on: bool = true                 # P3-V: the hit path is drawn back from walls outside the live part of a blow, as it always was
var _hit_pull: float = 0.0
var _hit_forward_m: float = 100.0
var drawn_keys: bool = false                 # P3-V: the weapon is drawn on an authored swing track, not on the hit path
var _keep_grip_w: float = 1.0                # P3-V: how far the grip itself is held within the arm's reach: not on a swing track, and taken up again eased after one
var _layer: Transform3D = Transform3D.IDENTITY       # this tick's sway and bob
var _hit_local: Transform3D = Transform3D.IDENTITY   # P3-V: this tick's frame of the HIT path (rig space)
const OFF_TRAVEL_S: float = 0.18              # P3-V: the left hand from a two-handed haft to hanging free
var _off_grip: Transform3D = Transform3D.IDENTITY     # the last grip the left hand was aimed at (rig space) and its socket
var _off_socket: Transform3D = Transform3D.IDENTITY
var _off_from: Transform3D = Transform3D.IDENTITY
var _off_from_socket: Transform3D = Transform3D.IDENTITY
var _off_t: float = 1.0
var _tip: Vector3 = Vector3.ZERO     # P3-V: the drawn blade's real tip (weapon frame)
var _surface: PackedVector3Array = PackedVector3Array()   # P3-V: points over the whole drawn weapon (weapon frame), for how near the eye a turn brings it
var _clusters: Array[Cluster] = []
var _butt_y: float = 0.0             # P3-V: the drawn weapon's lowest point along its axis
var move_pole: Vector3 = Vector3.ZERO       # P3-V: where the move in progress points the elbow of the weapon hand (camera space); zero: not said
var move_pole_off: Vector3 = Vector3.ZERO   # the same for the other hand
var wall_pull_depth_m: float = 0.0  # how far the weapon would be inside the wall, this tick, before the pull
## P2-G: the engine interpolates the weapon (a node) between two physics ticks, but a bone pose set in the tick is not interpolated: at a
## render frame between two ticks the weapon would be up to a tick of swing ahead of the hand (the hand opened off the haft of the axe and the
## sword in the playtest). Every aim request of the tick is kept with the one before it, and each render frame the hands are put on the
## request interpolated by the fraction the engine uses (the sleeves stay as the tick placed them: they are nodes, and are interpolated).
class AimRequest:
	var side: StringName = &"r"
	var grip: Transform3D = Transform3D.IDENTITY    # P3-A: in the rig's own space (the camera's), never in the world: see blend_hands. P3-U: the whole handle frame
	var pole: Vector3 = Vector3.ZERO
	var socket: Transform3D = Transform3D.IDENTITY            # P3-Z: a tracked hand moves against its weapon
	var offset: Vector3 = Vector3.ZERO                       # P3-V: the shoulder's offset (camera space)

var _grip_main: GripSpec = null      # P3-T: how the hands take the weapon's handle (WeaponDef.grip)
var _grip_off: GripSpec = null
var dip_on: bool = false                     # P3-V: a one-handed blow is being struck: the other hand dips out of its way
var hit_shift: Vector3 = Vector3.ZERO           # P3-Y: MoveDef.hit_shift of the blow that runs (PlayerCombat)
var blow_on: bool = false                      # P3-V: a blow is running (PlayerCombat)
var off_dip: Vector3 = Vector3.ZERO          # P3-V: by this much now (camera space); OffHand moves what that hand holds
var _dip_w: float = 0.0
var ranged_sample: RangedArms.Sample = null      # P3-Z: the authored arms of a ranged state this tick (PlayerRanged); null: none
var _was_tracked: bool = false
var _break_s: float = BREAK_S
var _break_t: float = 1.0                        # P3-Z: 0..1 of the way back from a ranged state broken off half way
var _break_from: Dictionary[StringName, ArmState] = {}
var _break_pose: Dictionary[StringName, StringName] = {}
var carried: FpPoseTable.CarriedData = null      # P3-V: the authored carried arm of the weapon in hand; null when it has none
var interpolate_bones: bool = true
var _anchor_prev: Transform3D = Transform3D.IDENTITY   # the weapon of the two ticks blend_hands works between
var _anchor_cur: Transform3D = Transform3D.IDENTITY
var _aim_tick: int = -1
var _req_prev: Array[AimRequest] = []
var _req_cur: Array[AimRequest] = []
var _draw_t: float = 1.0
var slump: float = 0.0               # 0..1: the weapon sinks out of a dying player's view (DeathFraming), as it does when put away
var _tuning: PlayerTuning
var _idle_pose: Transform3D = Transform3D.IDENTITY
var _model_base: Vector3 = Vector3.ZERO     # where equip put the model (the wall pull slides it along the shaft from there)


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
	anchor.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(anchor)
	view = Node3D.new()
	view.name = "View"
	anchor.add_child(view)
	process_physics_priority = VIEW_PRIORITY
	weapon_fill = OmniLight3D.new()
	weapon_fill.name = "WeaponFill"
	weapon_fill.light_cull_mask = WEAPON_LAYER
	weapon_fill.shadow_enabled = false
	weapon_fill.light_color = feel.weapon_fill_color
	weapon_fill.omni_range = feel.weapon_fill_range
	weapon_fill.omni_attenuation = 1.0
	weapon_fill.position = feel.weapon_fill_pos
	weapon_fill.light_energy = 0.0
	add_child(weapon_fill)
	arms_fill = OmniLight3D.new()
	arms_fill.name = "ArmsFill"
	arms_fill.light_cull_mask = FpArms.LAYER_MASK
	arms_fill.shadow_enabled = false
	arms_fill.light_color = fill_color(feel.arms_fill_color, Clock.now_hours())
	arms_fill.omni_range = feel.arms_fill_range
	arms_fill.omni_attenuation = 1.0
	arms_fill.light_energy = feel.arms_fill_energy
	arms_fill.position = feel.arms_fill_pos
	add_child(arms_fill)
	visible = false
	viewmodel_params = Vector4(feel.vm_fov_deg, feel.vm_ref_depth_m, feel.vm_squash, feel.vm_scale)
	if is_inside_tree():
		get_tree().node_added.connect(_on_node_added)
		mark_viewmodel(get_parent())


## P3-G: everything under the camera that is drawn (arms, weapon, lantern, torch, shield, strings, bolts) goes through the viewmodel projection of
## shaders/inc/viewmodel.gdshaderinc: a narrower camera set back from the eye, in front of the world. Nodes are marked as they enter the tree.
func _on_node_added(node: Node) -> void:
	var gi: GeometryInstance3D = node as GeometryInstance3D
	if gi != null:
		var cam: Node = get_parent()
		if cam != null and cam.is_ancestor_of(gi):
			_mark_one(gi)


func mark_viewmodel(root: Node) -> void:
	if root == null:
		return
	var gi: GeometryInstance3D = root as GeometryInstance3D
	if gi != null:
		_mark_one(gi)
	for c: Node in root.get_children():
		mark_viewmodel(c)


## A held piece with a plain StandardMaterial3D (the bowstring) has no viewmodel projection: it takes the cord shader in the same colour.
func _cordify(gi: GeometryInstance3D) -> void:
	var std: StandardMaterial3D = gi.material_override as StandardMaterial3D
	if std != null:
		gi.material_override = _cord(std.albedo_color)
	var mi: MeshInstance3D = gi as MeshInstance3D
	if mi != null and mi.mesh != null:
		for k: int in range(mi.mesh.get_surface_count()):
			if mi.get_surface_override_material(k) == null:
				var own: StandardMaterial3D = mi.mesh.surface_get_material(k) as StandardMaterial3D
				if own != null:
					mi.set_surface_override_material(k, _cord(own.albedo_color))


static func _cord(color: Color) -> ShaderMaterial:
	var key: String = "cord|" + color.to_html()
	if _kit_cache.has(key):
		return _kit_cache[key] as ShaderMaterial
	var m: ShaderMaterial = ShaderMaterial.new()
	m.shader = load(CORD_SHADER) as Shader
	m.set_shader_parameter(&"color", color)
	_kit_cache[key] = m
	return m


func _mark_one(gi: GeometryInstance3D) -> void:
	_cordify(gi)
	gi.set_instance_shader_parameter(&"vm_params", viewmodel_params)
	gi.extra_cull_margin = maxf(gi.extra_cull_margin, 3.0)     # the picture is moved on the screen: the engine's frustum test must not drop it


func has_weapon() -> bool:
	return weapon != null


## Draws a weapon: loads its model, finds the grip markers, builds the sweep from the weapon's hit box, raises it.
func equip(w: WeaponDef, idle: Transform3D, animate: bool = true) -> void:
	_off_t = 0.0 if animate and weapon != null and weapon.hands >= 2 and w.hands < 2 else 1.0
	_off_from = _off_grip
	_off_from_socket = _off_socket
	unequip()
	arms.set_arm_shown(DEFAULT_HAND, true)
	weapon = w
	_keep_grip_w = 1.0
	_idle_pose = idle
	pose = idle
	model = w.model.instantiate() as Node3D
	_grip_main = GripSpec.from_array(w.grip, 0)
	_grip_off = GripSpec.from_array(w.grip, 1)
	carried = null
	if _grip_main != null and _grip_main.pose == GripSpec.CARRIED:        # P3-V: the authored arm: its own hand pose, socket and elbow
		carried = FpPoseTable.carried(w.id)
		_grip_main = GripSpec.new()
		_grip_main.pose = carried.pose
	elif _grip_main != null:
		_grip_main.auto_flip = feel.overhand_flip
		_grip_main.auto_roll_deg = _grip_main.overhand_roll(idle.basis, feel.overhand_knuckles)
	_grip_action = null
	string_w = 0.0
	bow_raised = 0.0
	bow_draw = 0.0
	if carried != null and carried.second != null:
		_grip_action = GripSpec.new()
		if w.id == &"wpn_crossbow":
			_grip_action.pose = POSE_STOCK
			_grip_action.roll_deg = -90.0
			_grip_action.axis = GripSpec.AXIS_NEG_Z
		else:
			_grip_action.pose = POSE_STRING
		_grip_action.auto_flip = feel.overhand_flip
		_grip_action.auto_roll_deg = _grip_action.overhand_roll(idle.basis, feel.overhand_knuckles * Vector3(-1.0, 1.0, 1.0))
		_grip_off = GripSpec.new()
		_grip_off.pose = carried.second.pose
	elif _grip_off != null:
		_grip_off.auto_flip = feel.overhand_flip
		_grip_off.auto_roll_deg = _grip_off.overhand_roll(idle.basis, feel.overhand_knuckles * Vector3(-1.0, 1.0, 1.0))
	view.add_child(model)
	grip_main = model.get_node_or_null("grip_main") as Node3D
	grip_off = model.get_node_or_null("grip_off") as Node3D
	_place_model(model, w)
	_model_base = model.position
	_dress(model)
	_build_crank_prop(w)
	var geometry: Geometry = _geometry_of(w, model, view)
	var bounds: AABB = geometry.bounds
	_tip = geometry.tip
	_butt_y = bounds.position.y
	_surface = geometry.surface
	_clusters = geometry.clusters
	sweep = WeaponSweep.for_bounds(model.transform * w.hit_box if w.hit_box.has_volume() else bounds, feel)
	_draw_t = 0.0 if animate else 1.0
	visible = true
	final_pose = _compose(idle, 0.0)
	_apply(0.0, Vector2.ZERO, Vector3.ZERO, 0.0, true)


## How the held model lies in the weapon's frame.
func _place_model(held: Node3D, w: WeaponDef) -> void:
	var main: Node3D = held.get_node_or_null("grip_main") as Node3D
	var scale_up: float = feel.held_scale[w.id] if feel.held_scale.has(w.id) else 1.0
	var slide: float = feel.held_slide_m[w.id] if feel.held_slide_m.has(w.id) else 0.0
	var yaw: float = deg_to_rad(feel.held_yaw_deg[w.id]) if feel.held_yaw_deg.has(w.id) else 0.0
	held.basis = Basis(Vector3.UP, yaw) * Basis.from_scale(Vector3.ONE * scale_up)
	var grip_at: Vector3 = main.position if main != null else Vector3.ZERO
	if feel.held_grip_at.has(w.id):
		grip_at = feel.held_grip_at[w.id]
	held.position = -(held.basis * grip_at) + Vector3(0.0, slide, 0.0)


## P3-V: the walks over a weapon's mesh (its box, its tip, the points over its surface), each weapon's once: they cost milliseconds.
func _geometry_of(w: WeaponDef, held: Node3D, frame: Node3D) -> Geometry:
	if not _geometry.has(w.id):
		var out: Geometry = Geometry.new()
		out.bounds = _mesh_bounds(held, frame)
		out.tip = _tip_of(held, frame)
		out.surface = _surface_of(held, frame)
		out.clusters = _clusters_of(out.surface)
		_geometry[w.id] = out
	return _geometry[w.id]


## P3-V: the same for weapons not in hand yet (the loadout, while the game loads), so that no change of weapon waits for them.
func prewarm(list: Array[WeaponDef]) -> void:
	for w: WeaponDef in list:
		if w.model == null or _geometry.has(w.id):
			continue
		var holder: Node3D = Node3D.new()
		var held: Node3D = w.model.instantiate() as Node3D
		holder.add_child(held)
		_place_model(held, w)
		_geometry_of(w, held, holder)
		holder.free()


func unequip() -> void:
	if crank_prop != null:
		crank_prop.queue_free()
		crank_prop = null
	if model != null:
		view.remove_child(model)
		model.queue_free()
	model = null
	weapon = null
	_grip_main = null
	_grip_off = null
	carried = null
	grip_main = null
	grip_off = null
	sweep = null
	crank_w = 0.0
	ranged_sample = null
	_was_tracked = false
	_break_t = 1.0
	drawn_keys = false
	move_pole = Vector3.ZERO
	move_pole_off = Vector3.ZERO
	move_shoulder = Vector3.ZERO
	_offset_cam = Vector3.ZERO
	off_dip = Vector3.ZERO
	_dip_w = 0.0
	_req_prev = []
	_req_cur = []
	if view != null:
		view.transform = Transform3D.IDENTITY
	visible = false


## Whether the free hand has something to hold with no weapon drawn: the lantern or torch, or a shield, ward or bandage.
func holds_without_weapon() -> bool:
	if off_item != null and off_item.is_inside_tree() and off_item.visible:
		return true
	return lantern != null and lantern.is_inside_tree() and lantern.held


## No weapon: the free hand holds what it holds, as it does beside a one-handed weapon, and the other arm is not shown. Nothing to hold: no arms.
func _tick_bare(delta: float) -> void:
	if arms == null:
		return
	visible = holds_without_weapon()
	arms.set_arm_shown(DEFAULT_HAND, false)
	weapon_fill.light_energy = 0.0
	if not visible:
		_req_prev = []
		_req_cur = []
		return
	_req_prev = _req_cur
	_req_cur = []
	arms.advance(delta)
	_anchor_prev = _anchor_cur
	_keep_anchor()
	_aim_off_hand()
	if delta <= 0.0 or _req_prev.is_empty():
		_req_prev = _req_cur
		_anchor_prev = _anchor_cur


## P2-J: the crossbow's winding handle (the forged model has none, so the left hand wound the air): an axle out of the side of the stock,
## a crank arm and a knob the fist closes on. Shown and turned only while the crank runs.
func _build_crank_prop(w: WeaponDef) -> void:
	if w.id != &"wpn_crossbow" or not w.move_ids.is_empty():
		return
	crank_prop = Node3D.new()
	crank_prop.name = "CrankHandle"
	crank_prop.visible = false
	view.add_child(crank_prop)
	var iron: Material = make_kit("mat_iron.tres", feel.held_metallic_mult)
	var wood: Material = make_kit("mat_timber.tres", feel.held_metallic_mult)
	for part: String in ["Axle", "Arm", "Knob"]:
		var mi: MeshInstance3D = MeshInstance3D.new()
		mi.name = part
		var cyl: CylinderMesh = CylinderMesh.new()
		cyl.radial_segments = 10
		cyl.rings = 1
		cyl.top_radius = 0.011
		cyl.bottom_radius = cyl.top_radius
		cyl.height = 1.0
		mi.mesh = cyl
		mi.material_override = wood if part == "Knob" else iron
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.layers = WEAPON_LAYER
		crank_prop.add_child(mi)


func _update_crank_prop() -> void:
	if crank_prop == null:
		return
	crank_prop.visible = crank_w > 0.02
	if not crank_prop.visible:
		return
	var axle: Vector3 = crank_axle_local
	var knob: Vector3 = crank_hand_local
	# axle: from the stock out to the arm plane (x runs across the stock)
	var stock_x: float = -0.02
	var plane_x: float = axle.x + 0.05
	_place_rod(crank_prop.get_node("Axle") as MeshInstance3D, Vector3(stock_x, axle.y, axle.z), Vector3(plane_x, axle.y, axle.z), 0.011)
	_place_rod(crank_prop.get_node("Arm") as MeshInstance3D, Vector3(plane_x, axle.y, axle.z), Vector3(plane_x, knob.y, knob.z), 0.009)
	_place_rod(crank_prop.get_node("Knob") as MeshInstance3D, Vector3(plane_x, knob.y, knob.z), Vector3(plane_x - 0.10, knob.y, knob.z), 0.019)


## A rod of `radius` from `a` to `b` (the weapon frame): a unit cylinder scaled and turned.
func _place_rod(mi: MeshInstance3D, a: Vector3, b: Vector3, radius: float) -> void:
	var d: Vector3 = b - a
	var length: float = maxf(d.length(), 0.002)
	var up: Vector3 = d / length
	var side: Vector3 = up.cross(Vector3.RIGHT if absf(up.x) < 0.9 else Vector3.UP).normalized()
	var fwd: Vector3 = side.cross(up)
	mi.transform = Transform3D(Basis(side * (radius / 0.011), up * length, fwd * (radius / 0.011)), (a + b) * 0.5)


func _mesh_bounds(n: Node, frame: Node3D = null) -> AABB:
	if frame == null:
		frame = view
	var box: AABB = AABB()
	var found: bool = false
	var todo: Array[Node] = [n]
	while not todo.is_empty():
		var cur: Node = todo.pop_back()
		for c: Node in cur.get_children():
			todo.append(c)
		var mi: MeshInstance3D = cur as MeshInstance3D
		if mi != null and mi.mesh != null:
			var rel: Transform3D = _relative(mi, frame)     # P3-V: the weapon's frame: `view` above it holds the between-tick offset of the drawn picture
			var b: AABB = rel * mi.mesh.get_aabb()
			box = b if not found else box.merge(b)
			found = true
	return box


## P3-V: the vertex of `n` farthest up the weapon's axis, in the weapon's frame.
func _tip_of(n: Node, frame: Node3D) -> Vector3:
	var tip: Vector3 = Vector3.ZERO
	for found: Node in n.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = found as MeshInstance3D
		if mi.mesh == null:
			continue
		var rel: Transform3D = _relative(mi, frame)
		for v: Vector3 in mi.mesh.get_faces():
			var at: Vector3 = rel * v
			if at.y > tip.y:
				tip = at
	return tip


## P3-V: points over the surface of `n` in the weapon's frame, one for every 3 cm cube the triangles' edges pass through.
func _surface_of(n: Node, frame: Node3D) -> PackedVector3Array:
	var cells: Dictionary[Vector3i, Vector3] = {}
	for found: Node in n.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = found as MeshInstance3D
		if mi.mesh == null:
			continue
		var rel: Transform3D = _relative(mi, frame)
		var faces: PackedVector3Array = mi.mesh.get_faces()
		for i: int in range(faces.size()):
			var a: Vector3 = rel * faces[i]
			var b: Vector3 = rel * faces[i - 2 if i % 3 == 2 else i + 1]
			var steps: int = ceili(a.distance_to(b) / 0.03) + 1
			for k: int in range(steps):
				var at: Vector3 = a.lerp(b, float(k) / float(steps))
				cells[Vector3i((at / 0.03).floor())] = at
	return PackedVector3Array(cells.values())


## The surface points gathered into balls of CLUSTER_M cubes, for near_eye.
func _clusters_of(points: PackedVector3Array) -> Array[Cluster]:
	var cells: Dictionary[Vector3i, Cluster] = {}
	for p: Vector3 in points:
		var at: Vector3i = Vector3i((p / CLUSTER_M).floor())
		if not cells.has(at):
			cells[at] = Cluster.new()
		cells[at].points.append(p)
	for c: Cluster in cells.values():
		for p: Vector3 in c.points:
			c.centre += p / float(c.points.size())
		for p: Vector3 in c.points:
			c.radius = maxf(c.radius, c.centre.distance_to(p))
	return Array(cells.values(), TYPE_OBJECT, &"RefCounted", Cluster)


## P3-V: points over the drawn weapon's surface, in its frame (weapon_frame()).
func weapon_points() -> PackedVector3Array:
	return _surface


## P3-V: how near the eye the weapon at `tf` (camera space), slid `slide` metres back through the hands, comes.
func near_eye(tf: Transform3D, slide: float) -> float:
	var best: float = 1.0e9
	var best_sq: float = 1.0e18
	var local_eye: Vector3 = tf.affine_inverse() * Vector3.ZERO + Vector3(0.0, slide, 0.0)
	for c: int in range(_clusters.size()):
		# a cluster whose ball is farther than the nearest point found holds none nearer
		if local_eye.distance_to(_clusters[c].centre) - _clusters[c].radius >= best:
			continue
		for p: Vector3 in _clusters[c].points:
			best_sq = minf(best_sq, p.distance_squared_to(local_eye))
		best = sqrt(best_sq)
	return best


## Transform of `node` relative to `ancestor`, without needing the tree.
## A second weapon like `w`, dressed as the one in hand, its grip at the origin: for hands that are not the rig's (UseGesture).
func copy_of(w: WeaponDef) -> Node3D:
	var holder: Node3D = Node3D.new()
	holder.name = "WeaponCopy"
	var held: Node3D = w.model.instantiate() as Node3D
	holder.add_child(held)
	_place_model(held, w)
	_dress(held)
	_geometry_of(w, held, holder)
	return holder


## From the grip to the point of a weapon that was in hand or copied.
func length_of(w: WeaponDef) -> float:
	return _geometry[w.id].tip.y if _geometry.has(w.id) else 0.5


## The pose of the fist on the handle of `w`.
static func fist_of(w: WeaponDef) -> StringName:
	var main: GripSpec = GripSpec.from_array(w.grip, 0)
	if main == null:
		return FpArms.POSE_REST
	return FpPoseTable.carried(w.id).pose if main.pose == GripSpec.CARRIED else main.pose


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
		mi.layers |= WEAPON_LAYER
		if mi.mesh != null:
			for s: int in range(mi.mesh.get_surface_count()):
				var src: Material = mi.mesh.surface_get_material(s)
				var key: String = src.resource_name if src != null else ""
				if MATERIALS.has(key):
					mi.set_surface_override_material(s, _kit(MATERIALS[key]))
	for c: Node in node.get_children():
		_dress(c)


## The forged kit material, tuned for a hand-held piece in firelight (see make_kit).
func _kit(file: String) -> Material:
	return make_kit(file, feel.held_metallic_mult)


## The kit material of a held piece. The kit values are for the world, where a metallic sword against a night sky reads as a blue
## cut-out; in hand it must catch the flame: warmer, a lighter steel with a tight highlight and dark grime in the crevices,
## wood with a worn grain. Object-space triplanar: the weapon moves, the weave and the grime must not swim over it.
static func make_kit(file: String, metallic_mult: float) -> Material:
	var key: String = "%s|%.4f" % [file, metallic_mult]
	if _kit_cache.has(key):
		return _kit_cache[key]
	var m: ShaderMaterial = (load(MAT_DIR + file) as ShaderMaterial).duplicate() as ShaderMaterial
	var tint: Variant = m.get_shader_parameter(&"tint")
	var steel: bool = file == "mat_iron.tres"
	if file.begins_with("held/"):                      # P3-I: authored for the hand (tint, metal, roughness): only the object-space triplanar is set
		m.set_shader_parameter(&"triplanar_object_space", true)
		_kit_cache[key] = m
		return m
	if tint is Color:
		var c: Color = tint
		if steel:
			m.set_shader_parameter(&"tint", Color(0.66, 0.72, 0.80))
		else:
			m.set_shader_parameter(&"tint", Color(c.r * 1.25 + 0.06, c.g * 1.1 + 0.03, c.b * 0.85))
	var metal: Variant = m.get_shader_parameter(&"metallic")
	if metal is float:
		var mv: float = metal
		m.set_shader_parameter(&"metallic", mv * (maxf(metallic_mult, HELD_STEEL_METAL_MULT) if steel else metallic_mult))
	m.set_shader_parameter(&"triplanar_object_space", true)
	m.set_shader_parameter(&"tile_metres", 0.30 if steel else 0.45)
	# P3-G: a held piece in firelight is seen from 40 cm and only ever lit by one small flame: the textures (a mean of 0.2 linear) swallow it,
	# so it is brought up (value_gain) and its shine spread (roughness): steel is satin, wood is worn and honey-brown.
	m.set_shader_parameter(&"value_gain", HELD_STEEL_GAIN if steel else HELD_WOOD_GAIN)
	if steel:
		m.set_shader_parameter(&"specular", 0.85)
		m.set_shader_parameter(&"roughness_min", HELD_STEEL_ROUGH)
		m.set_shader_parameter(&"rough_floor", 0.05)
		m.set_shader_parameter(&"grime_amount", 0.45)
		m.set_shader_parameter(&"normal_scale", 0.7)
	_kit_cache[key] = m
	return m


## A landed blow throws the weapon back.
func recoil(strength: float) -> void:
	sway.recoil(strength)


## Applies `move_pose` (camera space) this tick. `look`: the view turn of the frame. `local_vel`: velocity in the body frame.
## `hit_pose`: the hit path's pose when it is not the drawn one (P3-V).
func tick(delta: float, move_pose: Transform3D, look: Vector2, local_vel: Vector3, grounded: bool, hit_pose: Variant = null) -> void:
	_off_t = minf(_off_t + delta / OFF_TRAVEL_S, 1.0)
	_dip_w = move_toward(_dip_w, 1.0 if dip_on else 0.0, delta * feel.off_hand_dip_rate)
	off_dip = feel.off_hand_dip * smoothstep(0.0, 1.0, _dip_w)
	if weapon == null:
		_tick_bare(delta)
		return
	pose = move_pose
	_draw_t = minf(_draw_t + delta / maxf(feel.draw_s, 0.01), 1.0)
	var ground_speed: float = Vector2(local_vel.x, local_vel.z).length()
	final_pose = _compose(move_pose, ground_speed)
	var written: Transform3D = move_pose
	if hit_pose != null:
		written = hit_pose
	_apply(delta, look, local_vel, ground_speed, grounded)
	var swept: Transform3D = _layer * _compose(written, ground_speed)
	if delta > 0.0:
		swept = _pull_hit(swept, delta)
	_hit_local = fit_hit(swept, hit_shift)


func _compose(move_pose: Transform3D, _ground_speed: float) -> Transform3D:
	var drawn: float = smoothstep(0.0, 1.0, _draw_t) * (1.0 - slump)
	var lowered: Transform3D = Transform3D(Basis(Vector3.RIGHT, deg_to_rad(-55.0) * (1.0 - drawn)),
		Vector3(0.0, -feel.draw_drop_m * (1.0 - drawn), 0.0))
	return lowered * move_pose


func _apply(delta: float, look: Vector2, local_vel: Vector3, ground_speed: float, grounded: bool) -> void:
	var walk: float = _tuning.walk_speed if _tuning != null else 3.2
	var layer: Transform3D = Transform3D.IDENTITY
	if layers_on:
		layer = sway.tick(delta, look, local_vel, ground_speed, grounded, walk)
	_layer = layer
	var tf: Transform3D = layer * final_pose
	if delta > 0.0:
		tf = _pull_from_wall(tf, delta)
	var burning: bool = lantern != null and lantern.is_inside_tree() and lantern.is_burning()
	weapon_fill.light_energy = feel.weapon_fill_energy * (lantern.animation_progress() if burning else 0.0)
	anchor.transform = tf
	_keep_grip_w = 0.0 if drawn_keys else move_toward(_keep_grip_w, 1.0, delta / GRIP_RETURN_S)
	_break_t = minf(_break_t + delta / _break_s, 1.0)
	if ranged_sample == null:
		_fit_reach(tf)                               # an authored state is within the arms' reach as it is
	_update_crank_prop()
	_req_prev = _req_cur
	_req_cur = []
	arms.advance(delta)
	_anchor_prev = _anchor_cur
	_keep_anchor()
	_aim_arms()
	if delta <= 0.0 or _req_prev.is_empty():
		_req_prev = _req_cur
		_anchor_prev = _anchor_cur


## This tick's weapon, drawn as it is until blend_hands says otherwise.
func _keep_anchor() -> void:
	_anchor_cur = anchor.transform
	_aim_tick = Engine.get_physics_frames()
	view.transform = Transform3D.IDENTITY


func _physics_process(_delta: float) -> void:
	if view != null:
		view.transform = Transform3D.IDENTITY
	if arms_fill != null:
		var now: Color = fill_color(feel.arms_fill_color, Clock.now_hours())
		if not arms_fill.light_color.is_equal_approx(now):
			arms_fill.light_color = now


## The arms' own faint light at `hour`: `warm` in the night, a grey just as bright by day. Where a hand turns away from the day sky this light
## is the strongest there, and its warmth on warm skin was enough for the grade to keep it: orange streaks without any flame near. The hours
## are those of the people's day (people_day_factor in shaders/master_skin.gdshader).
static func fill_color(warm: Color, hour: float) -> Color:
	var day: float = smoothstep(5.2, 7.5, hour) * (1.0 - smoothstep(17.5, 19.0, hour))
	var linear: Color = warm.srgb_to_linear()
	var grey: float = linear.r * 0.2126 + linear.g * 0.7152 + linear.b * 0.0722
	return linear.lerp(Color(grey, grey, grey), day).linear_to_srgb()


func _process(_delta: float) -> void:
	if interpolate_bones and (weapon != null or visible) and is_physics_interpolated_and_enabled():
		blend_hands(Engine.get_physics_interpolation_fraction())


## The hands `fraction` of the way from the previous tick's aim to this tick's (what the renderer does to the weapon node).
func blend_hands(fraction: float) -> void:
	if _req_prev.size() != _req_cur.size() or _req_cur.is_empty():
		return
	var f: float = clampf(fraction, 0.0, 1.0)
	if Engine.get_physics_frames() > _aim_tick + 1:
		f = 1.0                        # the rig was not ticked: nothing moves, nothing is interpolated
	var was: Quaternion = _anchor_prev.basis.get_rotation_quaternion()
	var now: Quaternion = _anchor_cur.basis.get_rotation_quaternion()
	var drawn: Transform3D = Transform3D(Basis(was.slerp(now, f)), _anchor_prev.origin.lerp(_anchor_cur.origin, f))
	view.transform = _anchor_cur.affine_inverse() * drawn
	arms.freeze_sleeves = true
	# P3-A: the requests are in the rig's own space. In the world they were two tick positions of the body: between ticks the camera and the
	# skeleton are drawn interpolated while `global_transform` stays at the last tick, so a world-space blend put the hands one stride
	# (5 cm walking) behind the weapon at the start of every tick and on it at the end: the hands sawed back and forth against the render rate.
	var to_world: Transform3D = global_transform
	for i: int in range(_req_cur.size()):
		var a: AimRequest = _req_prev[i]
		var b: AimRequest = _req_cur[i]
		if a.side != b.side:
			continue
		var turn: Quaternion = a.grip.basis.get_rotation_quaternion().slerp(b.grip.basis.get_rotation_quaternion(), f)
		var frame: Transform3D = Transform3D(Basis(turn), a.grip.origin.lerp(b.grip.origin, f))
		_set_shoulder(b.side, a.offset.lerp(b.offset, f))
		arms.sides[b.side].socket = a.socket.interpolate_with(b.socket, f)
		arms.aim_frame(b.side, to_world * frame, to_world.basis * a.pole.lerp(b.pole, f))
		arms.sides[b.side].socket = b.socket
	arms.freeze_sleeves = false


## Moves the weapon `offset` (world space) at once and puts the hands back on it: a blade found inside a wall is brought out of it this tick.
func push_out(offset: Vector3) -> void:
	if weapon == null or offset.length() < 0.0005:
		return
	anchor.global_position += offset
	_keep_anchor()
	_anchor_prev = _anchor_cur
	_req_cur = []
	_aim_arms()
	_req_prev = _req_cur


## Where the engine draws the weapon's grip `fraction` of the way between the last two ticks (world space).
func grip_at(fraction: float) -> Vector3:
	if _req_cur.is_empty() or _req_prev.size() != _req_cur.size():
		return anchor.global_position
	return global_transform * _req_prev[0].grip.origin.lerp(_req_cur[0].grip.origin, clampf(fraction, 0.0, 1.0))


## The hands as the last tick put them (tests read them there).
func restore_tick_hands() -> void:
	blend_hands(1.0)


## Puts a hand on a handle frame (world space) in the pose `pose`, and remembers the request for the render frames between ticks.
func _aim(side: StringName, grip: Transform3D, pose: StringName, pole: Vector3) -> void:
	var r: AimRequest = AimRequest.new()
	var to_local: Transform3D = global_transform.affine_inverse()
	r.side = side
	r.grip = Transform3D(to_local.basis * grip.basis, to_local * grip.origin)
	r.pole = to_local.basis * pole
	r.offset = _offset_cam
	_offset_cam = Vector3.ZERO
	_set_shoulder(side, r.offset)
	_req_cur.append(r)
	arms.set_pose(side, pose)
	r.socket = arms.sides[side].socket
	arms.aim_frame(side, grip, pole)
	if side == OFF_HAND:
		_off_grip = r.grip
		_off_socket = arms.sides[side].socket


## Draws the weapon back from a wall it would poke into: three rays from the eye to the grip, the middle and the tip of the blade
## against the world and the doors; the deepest the weapon would be inside is the pull (smoothed), which moves the grip toward the
## body and tips the blade up. 0 when nothing is near, or when `wall_pull_on` is off.
func _pull_from_wall(tf: Transform3D, delta: float) -> Transform3D:
	var want: float = 0.0
	wall_pull_depth_m = 0.0
	if turns_from_walls():
		return _turn_from_wall(tf, delta)
	if wall_pull_on and sweep != null and is_inside_tree():
		var found: Vector2 = _drawn_wall_depth(tf)
		wall_pull_depth_m = found.x
		if found.y < 99.0:
			wall_forward_m = found.y
		want = clampf(found.x / maxf(feel.wall_pull_max_m, 0.001), 0.0, 1.0)
	var rate: float = feel.wall_pull_in_rate if want > wall_pull else feel.wall_pull_out_rate
	wall_pull = move_toward(wall_pull, want, rate * delta)
	if wall_pull <= 0.0001:
		_slide_model(0.0)
		return tf
	_slide_model(feel.wall_pull_long_slide_m * wall_pull if _long_weapon() else 0.0)
	if weapon != null and weapon.id == &"wpn_crossbow":
		# Drawn only (shots leave from the hit path). Tipped up and brought back like the other arms, the stock and the hand on it came up
		# to the eye and filled the view (P3-Z3): the crossbow is lowered out of the picture instead.
		var low: Transform3D = tf
		low.origin.y -= feel.crossbow_wall_sink_m * smoothstep(0.0, 1.0, wall_pull)
		low.basis = Basis(Vector3.RIGHT, deg_to_rad(-feel.crossbow_wall_dip_deg) * wall_pull) * low.basis     # P3-Z4: carried, the nose dips too
		return low
	return _pulled(tf, wall_pull, wall_forward_m)


## _wall_depth of the weapon at `tf` as the drawn weapon is judged.
func _drawn_wall_depth(tf: Transform3D) -> Vector2:
	var probes: Array[Vector3] = _wall_probes()
	if carried != null:        # P3-V: a head stands off the haft (the axe's by 23 cm), and the swing leaves the carried pose with it forward
		var half_z: float = sweep.box.size.z * 0.5
		var top: float = sweep.centre.y + sweep.box.size.y * 0.5
		probes.append(Vector3(0.0, top * 0.9, sweep.centre.z - half_z))
		probes.append(Vector3(0.0, top * 0.9, sweep.centre.z + half_z))
		probes.append(_tip)        # the real tip of the drawn blade, not the point over the grip
	return _wall_depth(tf, probes, feel.wall_pull_drawn_margin_m if carried != null else feel.wall_pull_margin_m, carried != null)


## A weapon that looses something: its shots leave from the hit path (shot_point).
func _shoots() -> bool:
	return weapon != null and (weapon.draw_damage_max > 0.0 or weapon.ammo_item != &"" or weapon.throw_count > 0)


## P3-Z: where `at` (world, a point on the drawn weapon) is on this tick's hit path: the written frame, drawn back from a wall exactly as far as the
## drawn weapon was when shots left from it, the model slid through the hands as far as that.
func shot_point(at: Vector3) -> Vector3:
	var local: Vector3 = weapon_frame().affine_inverse() * at
	if _long_weapon() and model != null:
		local.y += _model_base.y - model.position.y - feel.wall_pull_long_slide_m * _hit_pull
	return hit_frame() * local


## P3-V: a carried melee weapon is not dragged to the eye by a wall: it turns up and across the body about the fist.
func turns_from_walls() -> bool:
	return carried != null and weapon != null and weapon.draw_damage_max <= 0.0 and weapon.ammo_item == &"" and weapon.throw_count <= 0 and not weapon.is_shield


## P3-V: `wall_pull` is how far the weapon has turned from its pose toward standing upright: the least that takes it out of the wall in front.
## The turn is cut short where it would bring the weapon nearer the eye than the pose has it, less feel.wall_pull_near_margin_m.
func _turn_from_wall(tf: Transform3D, delta: float) -> Transform3D:
	_slide_model(0.0)
	var want: float = 0.0
	if wall_pull_on and sweep != null and is_inside_tree():
		var probes: Array[Vector3] = _wall_probes()
		var half_z: float = sweep.box.size.z * 0.5
		var top: float = sweep.centre.y + sweep.box.size.y * 0.5
		probes.append(Vector3(0.0, top * 0.9, sweep.centre.z - half_z))
		probes.append(Vector3(0.0, top * 0.9, sweep.centre.z + half_z))
		probes.append(_tip)
		probes.append(Vector3(0.0, _butt_y, 0.0))
		var found: Vector2 = _wall_depth(tf, probes, feel.wall_pull_drawn_margin_m, true)
		wall_pull_depth_m = found.x
		if found.x > 0.0:
			want = 1.0
			if _wall_depth(_turned(tf, 1.0), probes, feel.wall_pull_drawn_margin_m, true).x <= 0.0:
				var lo: float = 0.0
				for i: int in range(5):
					var mid: float = (lo + want) * 0.5
					if _wall_depth(_turned(tf, mid), probes, feel.wall_pull_drawn_margin_m, true).x <= 0.0:
						want = mid
					else:
						lo = mid
	wall_pull = move_toward(wall_pull, want, feel.wall_turn_rate * delta)
	# nothing turns it and the layers moved it less than the margin below allows (no point of it can have come nearer by more): the floor holds without being looked for
	var reach_m: float = sweep.centre.y + sweep.box.size.y * 0.5 - minf(_butt_y, 0.0) if sweep != null else 0.0
	if wall_pull <= 0.0001 and tf.origin.distance_to(final_pose.origin) + reach_m * tf.basis.get_rotation_quaternion().angle_to(final_pose.basis.get_rotation_quaternion()) \
			< feel.wall_pull_blow_margin_m:
		return tf
	# the eye floor: nothing (a recoil off a wall, a bounce, the turn) brings the weapon nearer the eye than its pose has it, less the margin
	var floor_m: float = near_eye(final_pose, 0.0) - (feel.wall_pull_blow_margin_m if blow_on else feel.wall_pull_near_margin_m)
	if near_eye(tf, 0.0) < floor_m:
		var far: float = 1.0         # share of the way from where the layer has it back to the pose
		var close: float = 0.0
		for i: int in range(6):
			var half: float = (far + close) * 0.5
			if near_eye(tf.interpolate_with(final_pose, half), 0.0) >= floor_m:
				far = half
			else:
				close = half
		tf = tf.interpolate_with(final_pose, far)
	if wall_pull <= 0.0001:
		return tf
	if near_eye(_turned(tf, wall_pull), 0.0) >= floor_m:
		return _turned(tf, wall_pull)
	var clear: float = 0.0
	var near: float = wall_pull
	for i: int in range(6):
		var mid: float = (clear + near) * 0.5
		if near_eye(_turned(tf, mid), 0.0) >= floor_m:
			clear = mid
		else:
			near = mid
	return _turned(tf, clear)


## `tf` turned about its grip toward feel.wall_turn_dir by the share `share`.
func _turned(tf: Transform3D, share: float) -> Transform3D:
	var out: Transform3D = tf
	var axis: Vector3 = tf.basis.y.normalized()
	var goal: Vector3 = (feel.wall_turn_long_dir if _long_weapon() else feel.wall_turn_dir).normalized()
	out.basis = Basis(Quaternion.IDENTITY.slerp(Quaternion(axis, goal), share)) * tf.basis
	out.origin += feel.wall_turn_shift * share
	return out


## P3-V: the same for the HIT path, which has its own: from its own three points on the shaft, and left to run out while the blow is live.
func _pull_hit(tf: Transform3D, delta: float) -> Transform3D:
	var want: float = 0.0
	if hit_pull_on and sweep != null and is_inside_tree():
		var found: Vector2 = _drawn_wall_depth(tf) if _shoots() else _wall_depth(tf, _wall_probes(), feel.wall_pull_margin_m)
		if found.y < 99.0:
			_hit_forward_m = found.y
		want = clampf(found.x / maxf(feel.wall_pull_max_m, 0.001), 0.0, 1.0)
	_hit_pull = move_toward(_hit_pull, want, (feel.wall_pull_in_rate if want > _hit_pull else feel.wall_pull_out_rate) * delta)
	return tf if _hit_pull <= 0.0001 else _pulled(tf, _hit_pull, _hit_forward_m)


func _wall_probes() -> Array[Vector3]:
	var top: float = sweep.centre.y + sweep.box.size.y * 0.5 if sweep != null else 0.0
	return [Vector3.ZERO, Vector3(0.0, top * 0.5, 0.0), Vector3(0.0, top, 0.0)] as Array[Vector3]


## (how deep behind a wall the points `probes` of the weapon at `tf` would be, how far ahead of the eye the nearest such wall is; 100 when there is none)
func _wall_depth(tf: Transform3D, probes: Array[Vector3], margin: float, past_targets: bool = false) -> Vector2:
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var eye: Vector3 = global_position
	var world_tf: Transform3D = global_transform * tf
	var worst: float = 0.0
	var nearest: float = 100.0
	for probe: Vector3 in probes:
		var point: Vector3 = world_tf * probe
		var span: Vector3 = point - eye
		var length: float = span.length()
		if length < 0.05:
			continue
		var q: PhysicsRayQueryParameters3D = _wall_query
		q.from = eye
		q.to = point + span / length * margin
		q.exclude = _no_rids
		var found: Dictionary = space.intersect_ray(q)
		if past_targets:       # P3-V: a training post is a target to be struck, not a wall: the drawn swing is the authored one in front of it, as in front of a man
			while not found.is_empty() and found["collider"] is TrainingPost:
				var skip: RID = found["rid"]
				q.exclude = q.exclude + [skip]
				found = space.intersect_ray(q)
		if not found.is_empty():
			var hit_at: Vector3 = found["position"]
			worst = maxf(worst, length + margin - eye.distance_to(hit_at))
			nearest = minf(nearest, -(global_transform.affine_inverse() * hit_at).z)
	return Vector2(worst, nearest)


func _long_weapon() -> bool:
	return sweep != null and sweep.centre.y + sweep.box.size.y * 0.5 > feel.wall_pull_long_len_m


## `tf` drawn back from a wall by the share `pull`.
func _pulled(tf: Transform3D, pull: float, forward_m: float) -> Transform3D:
	var out: Transform3D = tf
	if _long_weapon():
		# P2-J: a long shaft is not tipped up (it left the view, tines and all): it is slid back through the hands, so that less of it is in
		# front of them, and laid across toward the left and forward
		var reach_m: float = sweep.centre.y + sweep.box.size.y * 0.5
		var shaft: Vector3 = out.basis.y.normalized()
		var slide: float = feel.wall_pull_long_slide_m
		var forward: float = clampf((forward_m - feel.wall_pull_long_clear_m + out.origin.z + feel.wall_pull_max_m * pull) / maxf(reach_m - slide, 0.1), 0.0, -feel.wall_pull_long_dir.z)
		var lateral: Vector3 = Vector3(feel.wall_pull_long_dir.x, feel.wall_pull_long_dir.y, 0.0).normalized()
		var want_dir: Vector3 = lateral * sqrt(maxf(1.0 - forward * forward, 0.0)) + Vector3(0.0, 0.0, -forward)
		var across: Quaternion = Quaternion(shaft, want_dir)
		var target: Quaternion = across * Quaternion(out.basis.orthonormalized())
		out.basis = Basis(Quaternion(out.basis.orthonormalized()).slerp(target, pull))
		out.origin += Vector3(0.0, 0.03, 1.0) * feel.wall_pull_max_m * pull
		return out
	out.basis = Basis(Vector3.RIGHT, deg_to_rad(feel.wall_pull_pitch_deg) * pull) * out.basis   # the tip comes up
	out.origin += Vector3(0.0, 0.03, 1.0) * feel.wall_pull_max_m * pull                           # and the grip comes back
	return out


## The arms are thrown off a wall by a blow: both paths are drawn back at once.
func pull_on_hit(share: float) -> void:
	wall_pull = maxf(wall_pull, share)
	_hit_pull = maxf(_hit_pull, share)


## The model slid `distance` back along the shaft through the hands (toward the tip: the hands hold it nearer the tines).
func _slide_model(distance: float) -> void:
	if model != null:
		model.position = _model_base + Vector3(0.0, -distance, 0.0)


## P3-V: `tf`, a place on the way from `a` to `b` (grip frames, camera space), pushed out from the eye if it brings the weapon nearer than both ends do: the way back
## from a blow cut short is a straight blend, which can pass nearer the eye than where it starts or where it goes.
func keep_off_eye(tf: Transform3D, a: Transform3D, b: Transform3D) -> Transform3D:
	var out: Transform3D = tf
	var floor_m: float = minf(near_eye(a, 0.0), near_eye(b, 0.0))
	for pass_i: int in range(BLEND_EYE_PASSES):
		var short_m: float = floor_m - near_eye(out, 0.0)
		if short_m <= 0.0005:
			break
		out.origin += out.origin.normalized() * short_m
	return out


## The grips never go further from their shoulders than the arms reach: the weapon follows the hands. With two hands
## the weapon is shifted until both are in reach (a few rounds are enough).
func _fit_reach(tf: Transform3D) -> void:
	anchor.transform = fit_pose(tf)


## `tf` (the grip frame in camera space) as the arms can hold it.
func fit_pose(tf: Transform3D) -> Transform3D:
	var two: bool = weapon != null and weapon.hands >= 2 and grip_off != null
	var main: StringName = main_hand()
	var other: StringName = other_of(main)
	var ar: FpArms.ArmSide = arms.sides[main]
	var al: FpArms.ArmSide = arms.sides[other]
	var k: float = feel.arms_scale * feel.reach_margin * 0.985
	var wrist: Vector3 = ar.socket.affine_inverse().origin * feel.arms_scale        # P3-U: it is the wrist the arm has to reach, and the socket puts it behind the grip
	var off_local: Vector3 = Vector3.ZERO
	if carried != null:
		two = carried.second != null and weapon.id != &"wpn_bow"      # the bow's string hand is free in the carried pose
		if two:
			off_local = al.socket.affine_inverse().origin * feel.arms_scale
	elif _grip_main != null:
		var g: Transform3D = _grip_main.frame(Transform3D.IDENTITY)                 # ... turned by the weapon's own roll, slide and shift (the frame in the anchor's space)
		wrist = g.origin + g.basis * wrist
	if two and carried == null:
		off_local = off_grip_local()
	var keep: float = 0.0 if drawn_keys or (carried != null and weapon.id == &"wpn_bow") else _keep_grip_w
	var out: Transform3D = fit_grip(tf, _shoulder_cam(main) + move_shoulder, (ar.upper_len + ar.lower_len) * k,
			_shoulder_cam(other), (al.upper_len + al.lower_len) * k, off_local, two, wrist, keep >= 1.0)
	# just off a swing track, which holds the weapon where the grip clamp would not: taken up over GRIP_RETURN_S, or the weapon would jump there in one tick
	if keep > 0.0 and keep < 1.0:
		var held: Transform3D = fit_grip(tf, _shoulder_cam(main) + move_shoulder, (ar.upper_len + ar.lower_len) * k,
				_shoulder_cam(other), (al.upper_len + al.lower_len) * k, off_local, two, wrist, true)
		out.origin = out.origin.lerp(held.origin, smoothstep(0.0, 1.0, keep))
	return out


## P3-V: the frame the HIT path is swept with: clamped to what the arm reaches, as the drawn weapon always was, but by the weapon's own hit_wrist, so that
## the drawn hand's pose does not move the reach. A weapon without one is clamped as drawn.
func fit_hit(tf: Transform3D, shift: Vector3 = Vector3.ZERO) -> Transform3D:
	return _fit_hit_arm(tf).translated(shift)


func _fit_hit_arm(tf: Transform3D) -> Transform3D:
	if weapon == null or weapon.hit_wrist == Vector3.ZERO:
		return fit_pose(tf)
	var ar: FpArms.ArmSide = arms.sides[DEFAULT_HAND]
	var al: FpArms.ArmSide = arms.sides[OFF_HAND]
	var k: float = feel.arms_scale * feel.reach_margin * 0.985
	var two: bool = weapon.hands >= 2 and grip_off != null
	var off_local: Vector3 = off_grip_local() if two else Vector3.ZERO
	return fit_grip(tf, _shoulder_cam(DEFAULT_HAND), (ar.upper_len + ar.lower_len) * k,
			_shoulder_cam(OFF_HAND), (al.upper_len + al.lower_len) * k, off_local, two, weapon.hit_wrist)


## The frame the hit path would be swept with (world) for another of its poses, with this tick's sway, bob and shift: what a swing has ahead of it.
func hit_frame_for(hit_pose: Transform3D) -> Transform3D:
	return global_transform * fit_hit(_layer * _compose(hit_pose, 0.0), hit_shift)


## This tick's weapon frame on the hit path (world).
func hit_frame() -> Transform3D:
	return global_transform * _hit_local


## The hand that carries the weapon: the right, unless its authored carried arm says otherwise (the bow is in the left).
func main_hand() -> StringName:
	return carried.hand if carried != null else DEFAULT_HAND


static func other_of(s: StringName) -> StringName:
	return OFF_HAND if s == DEFAULT_HAND else DEFAULT_HAND


## The grip frame `tf` (camera space) moved until the main hand (at its origin) and, with `two`, the off hand (`off_local` in the
## frame) are within each arm's `limit` of its shoulder (a few rounds are enough). Static so that PlayerCombat.strike_reach and the
## content builder see the same limit the rig applies.
static func fit_grip(tf: Transform3D, shoulder_main: Vector3, limit_main: float, shoulder_off: Vector3, limit_off: float,
		off_local: Vector3, two: bool, wrist_main: Vector3 = Vector3.ZERO, keep_grip: bool = true) -> Transform3D:
	var out: Transform3D = tf
	for round_index: int in range(4):
		var moved: bool = false
		var wo: Vector3 = out.basis * wrist_main
		var d: Vector3 = out.origin + wo - shoulder_main
		if d.length() > limit_main:
			out.origin = shoulder_main + d.normalized() * limit_main - wo
			moved = true
		var g: Vector3 = out.origin - shoulder_main          # P3-U: and the grip itself stays within the table's reach too (the reach of every weapon is balanced on it)
		if keep_grip and g.length() > limit_main:
			out.origin = shoulder_main + g.normalized() * limit_main
			moved = true
		if two:
			var offset: Vector3 = out.basis * off_local
			var e: Vector3 = out.origin + offset - shoulder_off
			if e.length() > limit_off:
				out.origin = shoulder_off + e.normalized() * limit_off - offset
				moved = true
		if not moved:
			break
	return out


## The off-hand grip of a two-handed weapon in the anchor's space: on the shaft, at least feel.two_hand_span_m forward of the main
## hand, so that the left hand leads and the two hands do not touch (the forged marker of the pitchfork is 17 cm away).
func off_grip_local() -> Vector3:
	var off: Vector3 = model.transform * grip_off.position
	if not weapon.move_ids.is_empty():                 # a melee pole (the ranged weapons place their own off hand)
		off.y = feel.two_hand_span_m                     # always this far forward of the main hand, however far the hand slid down the shaft
	elif crank_w > 0.0 and weapon.id == &"wpn_crossbow":
		off = off.lerp(crank_hand_local, crank_w)
	return off


func _shoulder_cam(s: StringName) -> Vector3:
	var a: FpArms.ArmSide = arms.sides[s]
	return arms.transform * a.rest_upper.origin


## P3-V: where the elbow points when no move says (camera space): the weapon hand's, or the other one's.
func rest_pole(off_hand: bool) -> Vector3:
	var s: StringName = other_of(main_hand()) if off_hand else main_hand()
	var held: FpPoseTable.CarriedData = _carried_of_hand(s)
	if held != null:
		return held.pole_camera
	return feel.pole_left if s == &"l" else feel.pole_right


func _pole_world(s: StringName) -> Vector3:
	var p: Vector3 = feel.pole_left if s == &"l" else feel.pole_right
	var held: FpPoseTable.CarriedData = _carried_of_hand(s)
	if held != null:
		p = held.pole_camera
	var said: Vector3 = move_pole if s == main_hand() else move_pole_off
	if said != Vector3.ZERO:
		p = said
	return global_transform.basis * p


## P3-V: how the arm of a one-handed authored weapon stands now, in the skeleton's space, for a blend that starts from it (blend_arm).
func arm_state() -> ArmState:
	if carried == null or carried.second != null or arms == null:
		return null
	return _state_of(carried.hand)


func _state_of(s: StringName) -> ArmState:
	var a: FpArms.ArmSide = arms.sides[s]
	var out: ArmState = ArmState.new()
	var line: Vector3 = (a.wrist - a.shoulder).normalized()
	var bend: Vector3 = a.elbow - a.shoulder
	out.wrist = a.wrist
	out.pole = (bend - line * bend.dot(line)).normalized()
	out.shoulder = a.shoulder - a.rest_upper.origin
	out.hand = a.hand_tf.basis
	out.forearm = a.wrist - a.elbow
	out.frame = anchor.transform
	return out


func _skeleton_up() -> Vector3:
	return (arms.skeleton.global_transform.affine_inverse().basis * global_transform.basis.y).normalized()


## P3-V: a share `w` of the way from the arm `from` to the weapon frame `frame` with its elbow `pole` and shoulder offset (all camera space). The ARM is blended
## (wrist place, elbow, shoulder and the three wrist angles) and the weapon follows the hand: blending the weapon's frame and the elbow apart bends the wrist
## past its range on the way. Returns the weapon's frame, the pole and the shoulder offset to draw this tick.
func blend_arm(from: ArmState, frame: Transform3D, pole: Vector3, shoulder: Vector3, w: float, side: StringName = &"") -> ArmBlend:
	var a: FpArms.ArmSide = arms.sides[carried.hand if side == &"" else side]
	var to_cam: Transform3D = global_transform.affine_inverse() * arms.skeleton.global_transform
	var to_skel: Transform3D = to_cam.affine_inverse()
	var turn: Basis = to_skel.basis.orthonormalized()
	var up: Vector3 = _skeleton_up()
	var axes: PackedVector3Array = FpWrist.hand_axes(a)
	var end_hand: Transform3D = Transform3D(turn * frame.basis.orthonormalized(), to_skel * frame.origin) * a.socket.affine_inverse()
	var end_shoulder: Vector3 = to_skel.basis * shoulder
	var end_pole: Vector3 = (to_skel.basis * (pole if pole != Vector3.ZERO else rest_pole(false))).normalized()
	var end_ik: TwoBoneIk = TwoBoneIk.solve(a.rest_upper.origin + end_shoulder, end_hand.origin, a.upper_len, a.lower_len, end_pole, feel.reach_margin)
	var b: Basis = end_hand.basis.orthonormalized()
	var end_angles: Vector3 = FpWrist.measure_dir(b * axes[0], b * axes[1], b * axes[2], (end_ik.wrist - end_ik.elbow).normalized(), up)
	var mid_shoulder: Vector3 = from.shoulder.lerp(end_shoulder, w)
	var mid_pole: Vector3 = from.pole.lerp(end_pole, w).normalized()
	if from.near < 0.0:
		from.near = near_eye(from.frame, 0.0)
	var h: Basis = from.hand.orthonormalized()
	var from_angles: Vector3 = FpWrist.measure_dir(h * axes[0], h * axes[1], h * axes[2], from.forearm.normalized(), up)
	var floor_m: float = minf(from.near, near_eye(frame, 0.0))     # the way between two places is no nearer the eye than they are
	var wrist: Vector3 = from.wrist.lerp(end_ik.wrist, w)
	var out: ArmBlend = ArmBlend.new()
	var ik: TwoBoneIk
	for pass_n: int in range(BLEND_EYE_PASSES):
		ik = TwoBoneIk.solve(a.rest_upper.origin + mid_shoulder, wrist, a.upper_len, a.lower_len, mid_pole, feel.reach_margin)
		var hand: Basis = FpWrist.hand_basis(from_angles.lerp(end_angles, w), (ik.wrist - ik.elbow).normalized(), up, axes)
		var grip: Transform3D = Transform3D(hand, ik.wrist) * a.socket
		out.frame = Transform3D(to_cam.basis.orthonormalized() * grip.basis, to_cam * grip.origin)
		var short_m: float = floor_m - near_eye(out.frame, 0.0)
		if short_m <= 0.0:
			break
		wrist = ik.wrist + to_skel.basis * Vector3(0.0, 0.0, -short_m)      # held further from the eye
	out.pole = to_cam.basis * mid_pole
	out.shoulder = to_cam.basis * mid_shoulder
	return out


## The authored entry hand `s` is posed by now: the weapon's, or the lantern's or buckler's it holds.
func _carried_of_hand(s: StringName) -> FpPoseTable.CarriedData:
	if carried != null:
		if s == carried.hand:
			return carried
		if carried.second != null:
			return carried.second
	if s != OFF_HAND or (weapon != null and weapon.hands >= 2):
		return null
	if off_item != null and off_item.is_inside_tree() and off_item.visible:
		return FpPoseTable.carried(off_item_id)
	if lantern != null and lantern.is_inside_tree() and lantern.kind == PlayerLantern.KIND_LANTERN:
		return FpPoseTable.carried(&"off_lantern")
	return null


## P3-V: a hand on a frame it was authored on: the pose first (the socket), then the elbow that keeps the wrist in range.
func _aim_authored(s: StringName, grip: Transform3D, pose: StringName, search: bool = true) -> void:
	arms.set_pose(s, pose)
	# an authored swing has settled its elbows against the wrist already: they are used as they are
	if drawn_keys and (s == main_hand() or (carried != null and carried.second != null and move_pole_off != Vector3.ZERO)):
		arms.sides[s].swivel = 0.0       # where the slew starts from when the hand leaves the track
		arms.sides[s].has_swivel = true
		_aim(s, grip, pose, _pole_world(s))
		return
	_aim(s, grip, pose, arms.wrist_pole(s, grip, _pole_world(s), search))


## P3-V: both hands of a weapon with an authored carried arm, and what the free hand of a one-handed one holds.
func _aim_carried(base: Transform3D) -> void:
	var main: StringName = carried.hand
	var other: StringName = other_of(main)
	if ranged_sample != null:
		_aim_tracked(ranged_sample, base)
		return
	if _was_tracked:          # the pose of a track is not the pose by name: it is taken up afresh
		_was_tracked = false
		arms.sides[main].pose = carried.pose if weapon.id == &"wpn_bow" else &""      # the bow's mix starts from the carried pose (FpArms.mix_pose)
		if carried.second != null:
			arms.sides[other].pose = &""
	if _break_t < 1.0:
		_aim_broken(base)
		return
	if weapon.id == &"wpn_bow":
		_aim_bow(base)
		return
	_offset_cam = move_shoulder
	_aim_authored(main, base, _grip_main.pose)
	if carried.second == null:
		_aim_off_hand()
		return
	var stabbing: bool = model != null and not model.visible and weapon.id == &"wpn_crossbow"
	if stabbing:
		var at_off: Transform3D = Transform3D(base.basis, base * off_grip_local())
		_aim_authored(other, _grip_action.frame(at_off), _grip_action.pose)
	else:
		if turns_from_walls() and _long_weapon():
			_offset_cam = feel.wall_turn_long_off_shoulder * wall_pull
		_aim_authored(other, base, _grip_off.pose)


## P3-Z: both arms as a ranged state was authored: fingers, socket, elbow and shoulder, with no search on top.
func _aim_tracked(sample: RangedArms.Sample, base: Transform3D) -> void:
	_was_tracked = true
	var st: RangedArms.State = sample.state
	_aim_tracked_hand(st.main, sample, base, st.socket_main, sample.socket_main, sample.pole, sample.shoulder)
	var other: StringName = other_of(st.main)
	if st.off != &"" and not st.pole_off.is_empty():
		_aim_tracked_hand(st.off, sample, base, st.socket_off, sample.socket_off, sample.pole_off, sample.shoulder_off)
	elif weapon.id == &"wpn_bow":
		_aim_string_hand(base)
	else:
		_aim_off_hand()


func _aim_tracked_hand(s: StringName, sample: RangedArms.Sample, base: Transform3D, rows: Array[Transform3D], socket: Transform3D, pole: Vector3,
		shoulder: Vector3) -> void:
	var held: RangedArms.Fingers = sample.state.fingers[s]
	var own: StringName = held.poses[clampi(roundi(held.w[0]), 0, held.poses.size() - 1)]   # without a socket column: that of the pose the state begins in
	var pose: StringName = arms.pose_tracked(s, sample.finger_from[s], sample.finger_to[s], sample.finger_w[s],
			socket if not rows.is_empty() else FpPoseTable.get_pose(own, s).frame)
	arms.sides[s].swivel = 0.0
	arms.sides[s].has_swivel = true
	if _break_t < 1.0 and _break_from.has(s):          # into a track from where the arm was: the same arm blend as out of one
		var to_frame: Transform3D = global_transform.affine_inverse() * base
		var arm: ArmBlend = blend_arm(_break_from[s], to_frame, pole, shoulder, smoothstep(0.0, 1.0, _break_t), s)
		base = global_transform * arm.frame
		if s == carried.hand:
			anchor.global_transform = base
			_keep_anchor()
		pole = arm.pole
		shoulder = arm.shoulder
	_offset_cam = shoulder
	_aim(s, base, pose, global_transform.basis * pole)


## P3-Z: a ranged state is left half way (the crank broken off, a throw stopped): each arm that carries the weapon goes back to its carried place as an arm
## (blend_arm), from where it is now.
func break_ranged(seconds: float = BREAK_S) -> void:
	_break_s = seconds
	if carried == null or arms == null:
		return
	_break_from.clear()
	_break_pose.clear()
	for s: StringName in _weapon_hands():
		var from: ArmState = _state_of(s)
		if s != carried.hand:
			from.near = 0.0          # only the weapon hand's frame is the weapon: nothing to hold off the eye here
		_break_from[s] = from
		_break_pose[s] = arms.sides[s].pose
	_break_t = 0.0
	_was_tracked = false


func _weapon_hands() -> Array[StringName]:
	var out: Array[StringName] = [carried.hand]
	if carried.second != null and weapon.id != &"wpn_bow":
		out.append(other_of(carried.hand))
	return out


func _aim_broken(base: Transform3D) -> void:
	var w: float = smoothstep(0.0, 1.0, _break_t)
	var to_frame: Transform3D = global_transform.affine_inverse() * base       # blend_arm works in rig space
	for s: StringName in _weapon_hands():
		var held: FpPoseTable.CarriedData = carried if s == carried.hand else carried.second
		arms.pose_tracked(s, _break_pose[s], held.pose, w, FpPoseTable.get_pose(held.pose, s).frame)
		var arm: ArmBlend = blend_arm(_break_from[s], to_frame, held.pole_camera, Vector3.ZERO, w, s)
		var frame: Transform3D = global_transform * arm.frame
		if s == carried.hand:
			anchor.global_transform = frame
			_keep_anchor()
		_offset_cam = arm.shoulder
		_aim(s, frame, arms.sides[s].pose, global_transform.basis * arm.pole)
	if weapon.id != &"wpn_bow" and carried.second == null:
		_aim_off_hand()


## Hand `s` a share `w` of the way from grip `a` held with socket `sa` to grip `b` held with socket `sb`: the hand bone travels, not the frames.
func _aim_between(s: StringName, a: Transform3D, sa: Transform3D, b: Transform3D, sb: Transform3D, w: float, pose: StringName, pole: Vector3, arc: Vector3 = Vector3.ZERO) -> void:
	arms.set_pose(s, pose)
	var now: Transform3D = arms.sides[s].socket
	var from: Transform3D = _hand_of(a, sa)
	var to: Transform3D = _hand_of(b, sb)
	var k: float = clampf(w, 0.0, 1.0)
	var turn: Quaternion = from.basis.get_rotation_quaternion().slerp(to.basis.get_rotation_quaternion(), k)
	var hand: Transform3D = Transform3D(Basis(turn), from.origin.lerp(to.origin, k) + arc * sin(PI * k))
	var grip: Transform3D = Transform3D(hand.basis * now.basis, hand.origin + hand.basis * now.origin * feel.arms_scale)
	_aim(s, grip, pose, pole)


## P3-V: the bow and its two arms, carried (the free right hand stays in front of the eye) to raised and drawn (the authored states: the bow arm stands
## still between them, the string hand's turn is blended, its fingers stay at the nock, its shoulder and elbow are blended too).
func _aim_bow(base: Transform3D) -> void:
	var states: Array[FpPoseTable.BowState] = FpPoseTable.bow_states()
	var main: StringName = carried.hand
	var other: StringName = other_of(main)
	var first: FpPoseTable.BowState = states[0]
	var next: FpPoseTable.BowState = states[states.size() - 1]
	var draw_now: float = clampf(bow_draw, 0.0, 1.0)
	for i: int in range(states.size() - 1):
		if draw_now <= states[i + 1].draw:
			first = states[i]
			next = states[i + 1]
			break
	var k: float = clampf((draw_now - first.draw) / maxf(next.draw - first.draw, 0.001), 0.0, 1.0)
	var w: float = clampf(bow_raised, 0.0, 1.0)
	var bow_pole: Vector3 = carried.pole_camera.lerp(first.bow.pole_camera.lerp(next.bow.pole_camera, k), w)
	arms.mix_pose(main, carried.pose, first.bow.pose, w, feel.bow_blend_radius_m, feel.bow_blend_open)                # fingers, socket and bow move by one weight: the fingers stay on the grip
	_aim(main, base, arms.sides[main].pose, global_transform.basis * bow_pole)
	_aim_string_hand(base)


## The right hand of the bow: free and in front of the eye with the bow carried, on the string as it is raised and drawn.
func _aim_string_hand(base: Transform3D) -> void:
	var states: Array[FpPoseTable.BowState] = FpPoseTable.bow_states()
	var other: StringName = other_of(carried.hand)
	var first: FpPoseTable.BowState = states[0]
	var next: FpPoseTable.BowState = states[states.size() - 1]
	var draw_now: float = clampf(bow_draw, 0.0, 1.0)
	for i: int in range(states.size() - 1):
		if draw_now <= states[i + 1].draw:
			first = states[i]
			next = states[i + 1]
			break
	var k: float = clampf((draw_now - first.draw) / maxf(next.draw - first.draw, 0.001), 0.0, 1.0)
	var w: float = clampf(bow_raised, 0.0, 1.0)
	var rest: Transform3D = global_transform * PlayerRanged.transform_of(carried.idle_pose)      # the free hand does not follow the bow
	var free_socket: Transform3D = arms.socket_for(other, carried.second.pose)
	var sa: Transform3D = arms.socket_for(other, first.string.pose)
	var sb: Transform3D = arms.socket_for(other, next.string.pose)
	var turn: Basis = Basis(sa.basis.get_rotation_quaternion().slerp(sb.basis.get_rotation_quaternion(), k))
	var pinch: Vector3 = sa * (first.nock / feel.arms_scale)                       # where the nock is in the hand
	var string_socket: Transform3D = Transform3D(turn, pinch - turn * (first.nock.lerp(next.nock, k) / feel.arms_scale))
	var sw: float = clampf(string_w, 0.0, 1.0) * w
	var string_pole: Vector3 = carried.second.pole_camera.lerp(first.string.pole_camera.lerp(next.string.pole_camera, k), sw)
	_offset_cam = first.shoulder_offset.lerp(next.shoulder_offset, k) * sw
	var string_pose: StringName = carried.second.pose if sw < 0.5 else first.string.pose
	_aim_between(other, rest, free_socket, base, string_socket, sw, string_pose, global_transform.basis * string_pole,
			global_transform.basis * feel.string_travel_arc)


func _set_shoulder(s: StringName, offset_cam: Vector3) -> void:
	var a: FpArms.ArmSide = arms.sides[s]
	if offset_cam == Vector3.ZERO:
		a.shoulder_offset = Vector3.ZERO
		return
	a.shoulder_offset = arms.skeleton.global_transform.affine_inverse().basis * (global_transform.basis * offset_cam)


## Where the hand bone stands (world origin; the basis turns the skeleton's rest axes) for a grip frame and a socket.
func _hand_of(grip: Transform3D, socket: Transform3D) -> Transform3D:
	var turn: Basis = grip.basis.orthonormalized() * socket.basis.inverse()
	return Transform3D(turn, grip.origin - turn * socket.origin * feel.arms_scale)


func _aim_arms() -> void:
	if carried != null:
		_aim_carried(anchor.global_transform)
		return
	var string_hand: bool = weapon != null and weapon.id == &"wpn_bow" and weapon.move_ids.is_empty()
	var base: Transform3D = anchor.global_transform
	if _grip_main != null:
		var at_grip: Transform3D = _grip_main.frame(base)
		_aim(DEFAULT_HAND, at_grip, _grip_main.pose, _pole_world(DEFAULT_HAND))
	else:
		_aim(DEFAULT_HAND, _loose_frame(DEFAULT_HAND), POSE_OPEN, _pole_world(DEFAULT_HAND))
	if weapon != null and weapon.hands >= 2 and grip_off != null and _grip_off != null:
		var at: Transform3D = Transform3D(base.basis, base * off_grip_local())
		var off: Transform3D = _grip_off.frame(at)
		var pose: StringName = _grip_off.pose
		if crank_w > 0.0 and weapon.id == &"wpn_crossbow":         # the winding handle turns on an axle across the stock: the fist closes on its knob
			var across: Transform3D = _grip_off.frame_axis(at, GripSpec.AXIS_X)
			var q: Quaternion = off.basis.get_rotation_quaternion().slerp(across.basis.get_rotation_quaternion(), crank_w)
			off = Transform3D(Basis(q), off.origin)
			if crank_w >= 0.5:
				pose = POSE_CRANK
		_aim(OFF_HAND, off, pose, _pole_world(OFF_HAND))
		return
	_aim_off_hand()


## What the free hand does with a one-handed weapon: the shield or ward, the light, or nothing.
func _aim_off_hand() -> void:
	var other: StringName = other_of(main_hand())
	var authored: FpPoseTable.CarriedData = _carried_of_hand(other)
	if authored != null:
		var held: Node3D = off_item if off_item != null and off_item.is_inside_tree() and off_item.visible else lantern
		var at_held: Transform3D = Transform3D(held.global_transform.basis.orthonormalized(), held.global_position)
		var search: bool = true
		if held == lantern:
			# the fist may turn about the bar without moving the lantern: it does while the lantern is lowered, so the wrist stays in range as long as it is seen
			var up_share: float = lantern.animation_progress()
			at_held.basis = at_held.basis * Basis(Vector3.UP, deg_to_rad(feel.lantern_lower_roll_deg) * (1.0 - smoothstep(0.0, 1.0, up_share)))
			search = up_share > 0.0      # all the way down and dark, the hand is below the picture: nothing to spare
		_aim_authored(other, at_held, authored.pose, search)
		return
	if off_item != null and off_item.is_inside_tree() and off_item.visible:
		var at: Vector3 = off_item.global_position + global_transform.basis * off_item_grip
		_aim(OFF_HAND, _frame_along(at, global_transform.basis.y, -global_transform.basis.z, feel.off_item_roll_deg), POSE_ITEM, _pole_world(OFF_HAND))
		return
	if lantern != null and lantern.is_inside_tree():
		var torch: bool = lantern.kind == PlayerLantern.KIND_TORCH
		var grip: Vector3 = feel.torch_grip if torch else feel.lantern_grip
		var handle: Vector3 = lantern.global_transform.basis * (feel.torch_handle_dir if torch else feel.lantern_handle_dir)   # the bail swings with the lantern
		var up: Vector3 = lantern.global_transform.basis.y if not torch else -lantern.global_transform.basis.z
		var fist: Transform3D = _frame_along(lantern.global_transform * grip, handle, up, feel.torch_roll_deg if torch else feel.lantern_roll_deg)
		# the elbow gives way before the wrist leaves its range, as with the authored holds
		_aim(OFF_HAND, fist, POSE_TORCH if torch else POSE_BAIL, arms.wrist_pole(OFF_HAND, fist, _pole_world(OFF_HAND), lantern.animation_progress() > 0.0) if torch else _pole_world(OFF_HAND))
		return
	if _off_t < 1.0:           # P3-V: the hand that let go of a haft travels to where a free hand hangs
		_aim_between(OFF_HAND, global_transform * _off_from, _off_from_socket, _loose_frame(OFF_HAND), arms.socket_for(OFF_HAND, POSE_OPEN), smoothstep(0.0, 1.0, _off_t), POSE_OPEN,
				_pole_world(OFF_HAND))
		return
	_aim(OFF_HAND, _loose_frame(OFF_HAND), POSE_OPEN, _pole_world(OFF_HAND))


## The frame of a handle at `at` (world) that runs along `axis`, the knuckles facing `knuckles`, turned about the handle by `roll_deg`.
func _frame_along(at: Vector3, axis: Vector3, knuckles: Vector3, roll_deg: float) -> Transform3D:
	var y: Vector3 = axis.normalized()
	var z: Vector3 = (knuckles - y * knuckles.dot(y))
	if z.length() < 0.001:
		z = y.cross(Vector3.RIGHT)
	z = z.normalized()
	var b: Basis = Basis(y.cross(z), y, z) * Basis(Vector3.UP, deg_to_rad(roll_deg))
	return Transform3D(b, at)


## The frame of a hand with nothing in it (the open pose): where the palm rests, fingers forward, the back of the hand up and out.
func _loose_frame(s: StringName) -> Transform3D:
	var left: bool = s == &"l"
	var at: Vector3 = global_transform * (feel.rest_hand_left if left else feel.rest_hand_right)
	var dir: Vector3 = feel.rest_hand_dir * Vector3(-1.0 if left else 1.0, 1.0, 1.0)
	var up: Vector3 = global_transform.basis.y
	return _frame_along(at, global_transform.basis * dir, up, feel.rest_hand_roll_deg * (1.0 if left else -1.0))


## World-space frame of the blade box (grip frame of the weapon).
func weapon_frame() -> Transform3D:
	return anchor.global_transform
