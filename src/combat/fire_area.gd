class_name FireArea
extends Area3D
## A small fire (game-design.md 8.4, 8.2): lit by a dropped torch next to fire oil or something flammable. It burns for
## PlayerTuning.fire_burn_s, hurts what stands in it (12 damage per second, x3 on plague abominations, via
## CombatRules.fire_damage), and after a short delay lights the flammable things around it, up to fire_max fires at once.
## Flammable props join group `flammable` (fire oil pools: `fire_oil`); they may implement `ignite()`.

signal spread_to(node: Node3D)

const GROUP_FIRE: StringName = &"fire_area"
const GROUP_FLAMMABLE: StringName = &"flammable"
const GROUP_OIL: StringName = &"fire_oil"
const META_BURNED: StringName = &"burned"

var tuning: PlayerTuning
var rules: CombatTuning
var age_s: float = 0.0
var source: Node3D
var _light: OmniLight3D
var _spread_done: bool = false
var _flame_seed: float = -1.0
var _look: LivingFlameTuning = load(LivingFlameTuning.PATH) as LivingFlameTuning
var _flame: FlameMotion.Sample = FlameMotion.Sample.new()
const LIGHT_HOME: Vector3 = Vector3(0.0, 0.3, 0.0)


## Lights a fire at `at` (world). `from`: the flammable node it burns, if any. Returns null at the fire cap.
static func ignite(parent: Node, at: Vector3, from: Node3D = null) -> FireArea:
	var tree: SceneTree = parent.get_tree()
	var t: PlayerTuning = load("res://content/moves/player_tuning.tres") as PlayerTuning
	if tree.get_nodes_in_group(GROUP_FIRE).size() >= t.fire_max:
		return null
	var fire: FireArea = FireArea.new()
	fire.name = "FireArea"
	fire.tuning = t
	fire.source = from
	parent.add_child(fire)
	fire.global_position = at
	if from != null:
		from.set_meta(META_BURNED, true)
		if from.has_method(&"ignite"):
			from.call(&"ignite")
	return fire


func _ready() -> void:
	if tuning == null:
		tuning = load("res://content/moves/player_tuning.tres") as PlayerTuning
	rules = load("res://content/rules/combat.tres") as CombatTuning
	add_to_group(GROUP_FIRE)
	collision_layer = 0
	collision_mask = Layers.HURTBOX
	monitoring = true
	monitorable = false
	var shape: CollisionShape3D = CollisionShape3D.new()
	var sphere: SphereShape3D = SphereShape3D.new()
	sphere.radius = tuning.fire_radius_m
	shape.shape = sphere
	add_child(shape)
	_light = OmniLight3D.new()
	_light.light_color = _look.oil_fire_color
	_light.omni_range = _look.oil_fire_range_m
	_light.light_energy = _look.oil_fire_energy
	_light.position = LIGHT_HOME
	add_child(_light)
	add_child(_flames())


func _flames() -> CPUParticles3D:
	var p: CPUParticles3D = CPUParticles3D.new()
	p.amount = 18
	p.lifetime = 0.7
	p.direction = Vector3.UP
	p.spread = 20.0
	p.initial_velocity_min = 0.5
	p.initial_velocity_max = 1.2
	p.gravity = Vector3(0.0, 0.4, 0.0)
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = tuning.fire_radius_m * 0.6
	var quad: QuadMesh = QuadMesh.new()
	quad.size = Vector2(0.18, 0.28)
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 0.5, 0.12, 0.8)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.vertex_color_use_as_albedo = true
	quad.material = mat
	p.mesh = quad
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return p


func _physics_process(delta: float) -> void:
	age_s += delta
	_move_light()
	var burning: Dictionary[int, bool] = {}                  # a 13-zone body is hurt once per tick, not once per zone
	var per_s: float = CombatRules.fire_damage(1.0, false, rules)
	for zone_area: Area3D in get_overlapping_areas():
		var zone: HitZone = zone_area as HitZone
		if zone == null:
			continue
		var recv: Node = zone.receiver()
		if recv == null or not recv.has_method(&"apply_fire") or burning.has(recv.get_instance_id()):
			continue
		burning[recv.get_instance_id()] = true
		if recv is CombatActor:                            # every fire is one the player's torch lit: a death in it is theirs
			(recv as CombatActor).apply_fire(per_s, delta, &"player")
		else:
			recv.call(&"apply_fire", per_s, delta)         # damage per second, for `delta` seconds
	if not _spread_done and age_s >= tuning.fire_spread_delay_s:
		_spread_done = true
		_spread()
	if age_s >= tuning.fire_burn_s:
		queue_free()


## MOOD-17: the shared flame motion, as an open torch burns (1 - depth .. 1 of the energy). Look only.
func _move_light() -> void:
	if _flame_seed < 0.0:
		_flame_seed = FlameMotion.seed_of(str(global_position.snapped(Vector3.ONE * 0.1)))
	FlameMotion.sample(age_s, _flame_seed, FlameMotion.Kind.TORCH, _flame)
	var factor: float = HeldFlame.flicker_of(_flame, _look.oil_fire_depth)
	_light.light_energy = _look.oil_fire_energy * factor * clampf((tuning.fire_burn_s - age_s) / 1.5, 0.0, 1.0)
	_light.light_color = FlameMotion.tint(_look.oil_fire_color, factor / (1.0 - _look.oil_fire_depth * 0.5))
	_light.position = LIGHT_HOME + _flame.offset


func _spread() -> void:
	for raw: Node in get_tree().get_nodes_in_group(GROUP_FLAMMABLE):
		var n: Node3D = raw as Node3D
		if n == null or n.has_meta(META_BURNED) or n.global_position.distance_to(global_position) > tuning.fire_spread_radius_m:
			continue
		var f: FireArea = FireArea.ignite(get_parent(), n.global_position, n)
		if f != null:
			spread_to.emit(n)
