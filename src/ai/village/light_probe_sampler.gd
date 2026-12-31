class_name LightProbeSampler
extends RefCounted
## The 0..1 light on a spot for the eyes of the village (architecture.md 7): the hour's sun or moon, or the nearest lamp that has a
## clear line to the spot, whichever is more. The player's own light is not counted here (DetectionRules.player_light). Nothing
## reads the rendered image. All observers ask about the same spot in the same tick, so the last answer is kept.

const CHEST_M: float = 1.1
const HOUSING_M: float = 0.45          # a hit this near the flame is the lamp's own housing

static var _tuning: VillageTuning = null
static var _key: Vector4 = Vector4(INF, 0, 0, 0)
static var _value: float = 0.0


static func sample(position: Vector3, within: Node3D) -> float:
	var key: Vector4 = Vector4(position.x, position.y, position.z, float(Engine.get_physics_frames()) + Clock.now_hours() * 1000.0)
	if key == _key:
		return _value
	if _tuning == null:
		_tuning = load(VillageTuning.PATH) as VillageTuning
	_key = key
	_value = _ambient(_tuning)
	if _value < 1.0 and within.is_inside_tree():
		_value = maxf(_value, _lamps(position + Vector3.UP * CHEST_M, within, _tuning))
	return _value


## The lamps' share alone at `position`, without the hour's sun or moon: where a night ambush may set a body (ValleyGround).
static func lamps_at(position: Vector3, within: Node3D) -> float:
	if _tuning == null:
		_tuning = load(VillageTuning.PATH) as VillageTuning
	if not within.is_inside_tree():
		return 0.0
	return _lamps(position + Vector3.UP * CHEST_M, within, _tuning)


static func _ambient(t: VillageTuning) -> float:
	match Clock.phase():
		Enums.Phase.DAY:
			return t.light_day
		Enums.Phase.DAWN:
			return t.light_dawn
		Enums.Phase.DUSK:
			return t.light_dusk
	return t.light_night


static func _lamps(at: Vector3, within: Node3D, t: VillageTuning) -> float:
	var best: float = 0.0
	var player: Node = within.get_tree().get_first_node_in_group(GroupNames.PLAYER)
	var space: PhysicsDirectSpaceState3D = within.get_world_3d().direct_space_state
	for n: Node in within.get_tree().get_nodes_in_group(GroupNames.LAMP):
		var lamp: OmniLight3D = n as OmniLight3D
		if lamp == null or not lamp.is_visible_in_tree() or lamp.light_energy < t.lamp_min_energy or (player != null and player.is_ancestor_of(lamp)):
			continue
		var from: Vector3 = lamp.global_position
		var d: float = from.distance_to(at)
		if d >= lamp.omni_range:
			continue
		var lit: float = clampf((1.0 - d / lamp.omni_range) * t.lamp_gain * minf(lamp.light_energy, 1.0), 0.0, 1.0)
		if lit <= best:
			continue
		var hit: Dictionary = space.intersect_ray(PhysicsRayQueryParameters3D.create(at, from, Layers.WORLD | Layers.DOOR))
		if not hit.is_empty():
			var where: Vector3 = hit["position"]
			if where.distance_to(from) > HOUSING_M:
				continue
		best = lit
	return best
