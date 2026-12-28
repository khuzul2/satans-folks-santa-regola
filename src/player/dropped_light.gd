class_name DroppedLight
extends RigidBody3D
## A lantern or torch lying on the ground (game-design.md 8.4): it keeps burning until it is picked up, drowned (water, or
## the open in rain), or trampled (a body running over it). A lit torch that lands by fire oil or something flammable
## starts a FireArea. Picking it up is an Interactable.

signal extinguished(reason: StringName)

const REASON_DROWNED: StringName = &"drowned"
const REASON_RAIN: StringName = &"rain"
const REASON_TRAMPLED: StringName = &"trampled"
const REASON_BURNT_OUT: StringName = &"burnt_out"
const MAT_DIR: String = "res://assets/forged/materials/"
const MATERIALS: Dictionary[String, String] = {
	"held_iron": "mat_iron.tres", "held_pewter": "mat_brass.tres", "held_wax": "mat_wax.tres",
}
const PANE_DARK: String = "held/mat_lantern_horn_dark.tres"     # P3-X: the panes of a lantern that is out; lit, the model's own glowing panes

var kind: StringName = PlayerLantern.KIND_LANTERN
var lit: bool = true
var burn_left_s: float = -1.0
var out_reason: StringName = &""
var interactable: Interactable
var flame: HeldFlame
var _mesh: Node3D
var fire_started: bool = false
var from_foe: bool = false        # P3-46: a torch that fell from a cut hand (make_fallen): not to be picked up, sets nothing on fire
var last: bool = false            # a dying player's (OffHand.let_fall): as from_foe, and no foot puts it out
var tuning: PlayerTuning
var _rain_t: float = 0.0
var _rested_t: float = 0.0
var _base_energy: float = 3.0
var _picker: Callable = Callable()
var _flame_at: Vector3 = Vector3.ZERO       # where the flame is on the body (local), before the lift


## Builds the node from the forged scene of the light. `picker`: func(actor: Node, light: DroppedLight) -> void.
static func make(light_kind: StringName, is_lit: bool, burn_s: float, t: PlayerTuning, picker: Callable) -> DroppedLight:
	var d: DroppedLight = DroppedLight.new()
	d.name = "Dropped%s" % String(light_kind).capitalize()
	d.kind = light_kind
	d.lit = is_lit
	d.burn_left_s = burn_s
	d.tuning = t
	d._picker = picker
	d._build()
	return d


## P3-46: the carried torch of a foe whose hand is gone, falling: `mesh` and `light` move from the hand into the new node under `parent`,
## where they are drawn now, and keep their look, range and energy. It burns for `burn_s` (rain, water and feet put it out sooner; feet only
## once it lies still), casts no shadow, has no pick-up and starts no fire.
static func make_fallen(parent: Node, mesh: Node3D, light: HeldFlame, burn_s: float, t: PlayerTuning) -> DroppedLight:
	var d: DroppedLight = DroppedLight.new()
	d.name = "FallenTorch"
	d.kind = PlayerLantern.KIND_TORCH
	d.from_foe = true
	d.burn_left_s = burn_s
	d.tuning = t
	d.collision_layer = Layers.DEBRIS
	d.collision_mask = Layers.WORLD
	d.mass = 0.6
	d.continuous_cd = true
	var drawn: Transform3D = mesh.global_transform
	var at: Transform3D = Transform3D(drawn.basis.orthonormalized(), drawn.origin)
	var size: float = drawn.basis.get_scale().x
	var src: Node = (load(PlayerLantern.TORCH_SCENE) as PackedScene).instantiate()
	var shaft: CollisionShape3D = src.get_node("Shape") as CollisionShape3D
	var box: BoxShape3D = (shaft.shape as BoxShape3D).duplicate() as BoxShape3D
	box.size *= size
	var shape: CollisionShape3D = CollisionShape3D.new()
	shape.shape = box
	shape.position = shaft.position * size
	src.free()
	d.add_child(shape)
	var light_at: Vector3 = at.affine_inverse() * FlameMotion.home_of(light)
	for n: Node in mesh.find_children("*", "CPUParticles3D", true, false):
		(n as CPUParticles3D).preprocess = (n as CPUParticles3D).lifetime       # the flame goes on, it is not lit anew
	mesh.get_parent().remove_child(mesh)
	light.get_parent().remove_child(light)
	d.add_child(mesh)
	d.add_child(light)
	mesh.transform = Transform3D(Basis.from_scale(Vector3.ONE * size), Vector3.ZERO)
	light.position = light_at
	light.visible = true                      # an ambush reveal may have had it out
	d._mesh = mesh
	d.flame = light
	d._flame_at = light_at
	d.lit = light.lit
	parent.add_child(d)
	d.global_transform = at
	return d


func _build() -> void:
	collision_layer = Layers.DEBRIS
	collision_mask = Layers.WORLD
	mass = 0.6
	var src_path: String = PlayerLantern.TORCH_SCENE if kind == PlayerLantern.KIND_TORCH else PlayerLantern.SCENE
	var src: Node = (load(src_path) as PackedScene).instantiate()
	var mesh: Node3D = src.get_node("Mesh") as Node3D
	var shape: CollisionShape3D = src.get_node("Shape") as CollisionShape3D
	var light: HeldFlame = src.get_node("Light") as HeldFlame
	for n: Node in [mesh, shape, light]:
		src.remove_child(n)
	src.free()
	var s: float = tuning.dropped_light_scale
	mesh.scale = Vector3.ONE * s
	add_child(mesh)
	_mesh = mesh
	shape.scale = Vector3.ONE * s
	add_child(shape)
	light.remove_from_group(GroupNames.LAMP)
	light.position = light.position * s
	light.omni_range = tuning.torch_range if kind == PlayerLantern.KIND_TORCH else tuning.lantern_range
	_base_energy = (tuning.torch_energy if kind == PlayerLantern.KIND_TORCH else tuning.lantern_energy) * tuning.dropped_energy_mult
	light.base_energy = _base_energy
	light.shadow_enabled = true
	add_child(light)
	flame = light
	_flame_at = light.position
	_dress(mesh)
	flame.lit = lit
	interactable = Interactable.new()
	interactable.name = "Pickup"
	interactable.prompt_key = tuning.pickup_prompt
	interactable.condition = func(actor: Node) -> bool:
		var p: Player = actor as Player
		return p != null and p.combat != null and (p.combat.weapon == null or p.combat.weapon.hands < 2)
	var area_shape: CollisionShape3D = CollisionShape3D.new()
	var sph: SphereShape3D = SphereShape3D.new()
	sph.radius = 0.4
	area_shape.shape = sph
	interactable.add_child(area_shape)
	add_child(interactable)
	interactable.interacted.connect(_on_interacted)


func _dress(node: Node) -> void:
	var mi: MeshInstance3D = node as MeshInstance3D
	if mi != null:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if mi.mesh != null:
			for i: int in range(mi.mesh.get_surface_count()):
				var src: Material = mi.mesh.surface_get_material(i)
				var key: String = src.resource_name if src != null else ""
				if MATERIALS.has(key):
					mi.set_surface_override_material(i, load(MAT_DIR + MATERIALS[key]) as Material)
				elif key == "held_flame":
					var m: ShaderMaterial = (load(MAT_DIR + "mat_ember.tres") as ShaderMaterial).duplicate() as ShaderMaterial
					m.set_shader_parameter(&"emission_color", Color(1.0, 0.55, 0.16))
					m.set_shader_parameter(&"emission_energy", tuning.lantern_glow_energy if lit else 0.0)
					mi.set_surface_override_material(i, m)
				elif key == "held_pane":
					mi.set_surface_override_material(i, null if lit else load(MAT_DIR + PANE_DARK) as Material)
	for c: Node in node.get_children():
		_dress(c)


func _on_interacted(actor: Node) -> void:
	if _picker.is_valid():
		_picker.call(actor, self)


func is_burning() -> bool:
	return lit


func extinguish(reason: StringName) -> void:
	if not lit:
		return
	lit = false
	out_reason = reason
	flame.lit = false
	_dress(_mesh)                  # P3-V: a lantern put out on the ground has dark panes
	extinguished.emit(reason)


func _physics_process(delta: float) -> void:
	if not lit:
		return
	_lift_light()
	if burn_left_s >= 0.0:
		burn_left_s = maxf(burn_left_s - delta, 0.0)
		if burn_left_s <= 0.0:
			extinguish(REASON_BURNT_OUT)
			return
	if _in_water():
		extinguish(REASON_DROWNED)
		return
	if _rain_check(delta):
		extinguish(REASON_RAIN)
		return
	if from_foe:
		_rested_t = _rested_t + delta if linear_velocity.length() < 0.3 else 0.0
	if (not from_foe or _rested_t > 0.25) and _trampled():    # a foe's torch leaves a running man's hand: not trodden on in the air
		extinguish(REASON_TRAMPLED)
		return
	if kind == PlayerLantern.KIND_TORCH and not fire_started and not from_foe:
		_rested_t = _rested_t + delta if linear_velocity.length() < 0.3 else 0.0
		if _rested_t > 0.25:
			fire_started = true
			_light_fire()


## P3-66: the light stays at the flame, but never lower than dropped_light_lift_m over what lies under it: a few centimetres
## from the soil and the grass it burned them out to a pale blue-white spot. In the air it is where the flame is.
func _lift_light() -> void:
	var at: Vector3 = global_transform * _flame_at
	var q: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(
			at + Vector3.UP * 0.5, at + Vector3.DOWN * tuning.dropped_light_lift_m, Layers.WORLD)
	var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(q)
	if not hit.is_empty():
		var floor_at: Vector3 = hit["position"]
		at.y = maxf(at.y, floor_at.y + tuning.dropped_light_lift_m)
	var local: Vector3 = global_transform.affine_inverse() * at
	if not flame.home_position().is_equal_approx(local):    # written only when it moved: the flame's own travel goes on
		flame.position = local


func _in_water() -> bool:
	var q: PhysicsPointQueryParameters3D = PhysicsPointQueryParameters3D.new()
	q.position = global_position + Vector3.UP * 0.1
	q.collision_mask = Layers.WATER
	q.collide_with_areas = true
	q.collide_with_bodies = true
	return not get_world_3d().direct_space_state.intersect_point(q, 1).is_empty()


## Rain puts out a light in the open after rain_out_s (storm_out_s in a storm); under a roof it burns on. True when out.
func _rain_check(delta: float) -> bool:
	var weather: WeatherSystem = get_tree().get_first_node_in_group(WeatherSystem.GROUP) as WeatherSystem
	if weather == null or not weather.is_raining() or _sheltered():
		_rain_t = maxf(_rain_t - delta, 0.0)
		return false
	_rain_t += delta
	return _rain_t >= (tuning.storm_out_s if weather.is_storming() else tuning.rain_out_s)


func _sheltered() -> bool:
	var from: Vector3 = global_position + Vector3.UP * 0.3
	var q: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(from, from + Vector3.UP * 10.0, Layers.WORLD)
	return not get_world_3d().direct_space_state.intersect_ray(q).is_empty()


func _trampled() -> bool:
	if last:
		return false
	var sph: SphereShape3D = SphereShape3D.new()
	sph.radius = tuning.trample_radius_m
	var q: PhysicsShapeQueryParameters3D = PhysicsShapeQueryParameters3D.new()
	q.shape = sph
	q.transform = Transform3D(Basis.IDENTITY, global_position + Vector3.UP * 0.3)
	q.collision_mask = Layers.BODY
	for hit: Dictionary in get_world_3d().direct_space_state.intersect_shape(q, 4):
		var collider: Object = hit["collider"]
		var body: CharacterBody3D = collider as CharacterBody3D
		if body != null and Vector2(body.velocity.x, body.velocity.z).length() >= tuning.trample_min_speed:
			return true
	return false


func _light_fire() -> void:
	var best: Node3D = null
	var best_d: float = tuning.fire_ignite_radius_m
	for group: StringName in [FireArea.GROUP_OIL, FireArea.GROUP_FLAMMABLE]:
		for raw: Node in get_tree().get_nodes_in_group(group):
			var n: Node3D = raw as Node3D
			if n == null or n.has_meta(FireArea.META_BURNED):
				continue
			var d: float = n.global_position.distance_to(global_position)
			if d <= best_d:
				best_d = d
				best = n
	if best != null:
		FireArea.ignite(get_parent(), best.global_position, best)
