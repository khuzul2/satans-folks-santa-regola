class_name DreamTownShadow
extends RefCounted
## What Satan's Shadow does to the drowned village (DreamTown, game-design.md 12.5), read once as a visit's town is
## built: fewer candles; heads that turn after the visitor; the grey wolf walking on the village overhead; chalk
## crosses on doors; Vigilio praying the wrong way round; at last everybody awake, work stopped, facing the cave.
## The numbers are DreamShadowTuning's. While prewarming, everything is built so that it is loaded, and the sleepers
## are as at Shadow 1.

const CROSS_SHADER: String = "res://shaders/dream_chalk_cross.gdshader"
const DOORS_PATH: String = "res://content_src/world/out/doors.json"
const VIGILIO: StringName = &"npc_inquisitor"
const VIGILIO_BODY: StringName = &"en_folk_priest"    # stands in until he has a body of his own
const VIGILIO_SAYS: StringName = &"TOWN_VIGILIO"
const MAX_LEVEL: int = 5
const DOOR_HALF_M: float = 0.55                   # from a door's hinge to its middle
const CROSS_OFF_M: float = 0.012                  # in front of the wood
const CROSS_ROUGH_M: float = 0.08                 # how uneven the wood under one may be
const WET_M: float = 0.14                         # a cross's foot stays this high over the water

var level: int = 1
var tuning: DreamShadowTuning = DreamShadowTuning.load_default()
var wolf: DreamSkyWolf = null
var crosses: MultiMeshInstance3D = null
var cross_at: Array[Transform3D] = []            # where each lies (town space)...
var cross_on: Array[StringName] = []             # ...and on whose door
var vigilio: DreamSleeper = null
var _all: bool = false


## `override` below 1: the run's own Shadow.
static func read(override: int, prewarming: bool) -> DreamTownShadow:
	var out: DreamTownShadow = DreamTownShadow.new()
	out._all = prewarming
	if not prewarming:
		out.level = clampi(override if override >= 1 else Soul.shadow(), 1, MAX_LEVEL)
	return out


func candle_share() -> float:
	return tuning.candle_share[level - 1]


func has_wolf() -> bool:
	return _all or level >= tuning.wolf_from


func has_crosses() -> bool:
	return _all or level >= tuning.crosses_from


func has_vigilio() -> bool:
	return _all or (level >= tuning.vigilio_from and not DreamTown.is_dead(VIGILIO))


## Candles held in a hand beside the sleepers'.
func extra_holders() -> int:
	return 1 if has_vigilio() else 0


## Where no free candle may stand.
func bare_spots() -> PackedVector2Array:
	return PackedVector2Array([tuning.vigilio_at]) if has_vigilio() else PackedVector2Array()


func act_of(e: DreamRoster.Entry) -> DreamSleeperPose.Act:
	if e.awake:
		return DreamSleeperPose.Act.AWAKE
	return DreamSleeperPose.Act.WATCH if level >= tuning.wake_from else e.act


## The yaw `e` stands at: toward the well and `turn` from it, or, awake in their sleep, toward the cave.
func yaw_of(e: DreamRoster.Entry) -> float:
	if not e.awake and level >= tuning.wake_from:
		var to: Vector2 = tuning.cave_at - e.at
		return atan2(to.x, to.y)
	return atan2(-e.at.x, -e.at.y) + e.turn


## Before the sleeper is built.
func prepare(s: DreamSleeper, who: StringName, awake: bool) -> void:
	if awake or level < tuning.wake_from:
		return
	s.eyes_open = true
	s.bare_handed = true
	s.follows = false
	var n: int = absi(String(who).hash()) % tuning.wake_lines + 1
	s.opening = [StringName("DREAM_TOWN_FIVE_%d_1" % n)] as Array[StringName]


## After the sleeper is built.
func settle(s: DreamSleeper) -> void:
	if s.awake:
		return
	if level >= tuning.heads_from:
		s.notice_m = tuning.notice_m
	if not s.follows:
		s.pose.lift = 1.0                       # the head up, out of its bow


## Before the sky is built: the way the wolf walks is left free of houses.
func clear_sky(village: DreamVillage) -> void:
	if has_wolf():
		village.lane_at = tuning.wolf_loop_at
		village.lane_m = tuning.wolf_loop_m
		village.lane_half_m = tuning.wolf_lane_m


## Once the town stands.
func populate(place: DreamTown, ceiling_y: float) -> void:
	if has_wolf():
		wolf = DreamSkyWolf.new()
		place.add_child(wolf)
		wolf.build(tuning, ceiling_y)
	if has_crosses():
		_build_crosses(place)


## Vigilio, who holds the last of the hand candles.
func build_vigilio(place: DreamTown, candle: int) -> DreamSleeper:
	if not has_vigilio():
		return null
	var look: VillageLooks.Look = VillageLooks.Look.new()
	look.body = VIGILIO_BODY
	look.owner = VIGILIO_BODY
	var s: DreamSleeper = DreamSleeper.new()
	s.cloth = tuning.vigilio_cloth
	s.eyes_open = level >= tuning.wake_from
	s.follows = level < tuning.wake_from
	place.add_child(s)
	s.build(VIGILIO_SAYS, VIGILIO, look, DreamSleeperPose.Act.PRAY, tuning.vigilio_lines, &"PROMPT_DREAM_TOWN_SLEEPER")
	settle(s)
	var at: Vector2 = tuning.vigilio_at
	s.position = Vector3(at.x, maxf(place.town.ground_y(at.x, at.y), -0.12), at.y)
	var away: Vector2 = at - tuning.vigilio_back_to
	s.rotation.y = atan2(away.x, away.y)
	s.candle_index = candle
	vigilio = s
	return s


## Chalk crosses on every `cross_every`th door that stands clear of the water, within the haze.
func _build_crosses(place: DreamTown) -> void:
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(DOORS_PATH))
	var all: Dictionary = data
	var doors: Dictionary = JsonUtil.get_dict(all, "doors")
	var eligible: int = 0
	for house: DreamTownBuild.House in place.town.houses:
		if not doors.has(String(house.id)) or house.mesh == null or house.far_from_well > tuning.cross_reach_m:
			continue
		# above the water, and above what the town cut away under it
		var up: float = maxf(tuning.cross_up_m, WET_M + tuning.cross_size.y * 0.5 - house.at.y)
		if up > tuning.cross_top_up_m:
			continue
		var hinge: Array = JsonUtil.get_array(doors, String(house.id))[0]
		var spot: Variant = _on_door(house, hinge, up)
		if spot == null:
			continue
		if eligible % tuning.cross_every == 0:
			cross_at.append(spot)
			cross_on.append(house.id)
		eligible += 1
	var quad: QuadMesh = QuadMesh.new()
	quad.size = tuning.cross_size
	var mat: ShaderMaterial = ShaderMaterial.new()
	mat.shader = load(CROSS_SHADER) as Shader
	mat.set_shader_parameter(&"chalk", tuning.cross_colour)
	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = quad
	mm.instance_count = cross_at.size()
	for i: int in range(cross_at.size()):
		mm.set_instance_transform(i, cross_at[i])
		mm.set_instance_custom_data(i, Color(fposmod(float(i) * 0.618 + 0.13, 1.0), 0.0, 0.0, 0.0))
	crosses = MultiMeshInstance3D.new()
	crosses.name = "Crosses"
	crosses.multimesh = mm
	crosses.material_override = mat
	crosses.layers = DreamPlace.RENDER_LAYER
	crosses.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	place.add_child(crosses)


## Where a cross lies on `house`'s door (`hinge`: in the house's frame), its middle `up` over the doorstep, found on
## the house's own mesh: the plane of the wood there (the walls lean), a little in front of its proudest part; null
## where there is no even wood.
func _on_door(house: DreamTownBuild.House, hinge: Array, up: float) -> Variant:
	var mesh: TriangleMesh = house.mesh.generate_triangle_mesh()
	var frame: Transform3D = DreamTownBuild.house_frame(house)
	var into: Transform3D = frame.affine_inverse()
	var x: float = JsonUtil.to_float(hinge[0]) + DOOR_HALF_M
	var z: float = JsonUtil.to_float(hinge[1])
	var half: Vector2 = tuning.cross_size * 0.5
	var depth: PackedFloat32Array = PackedFloat32Array()
	var high: PackedFloat32Array = PackedFloat32Array()
	for row: int in range(5):
		for column: int in range(5):
			var at: Vector3 = Vector3(x + half.x * (float(column) * 0.5 - 1.0), up + half.y * (float(row) * 0.5 - 1.0), z)
			var hit: Dictionary = mesh.intersect_segment(frame * at + frame.basis.z * 1.2, frame * at - frame.basis.z * 0.5)
			if hit.is_empty():
				return null
			var there: Vector3 = hit["position"]
			depth.append((into * there).z)
			high.append(at.y - up)
	var mean: float = 0.0
	var slope: float = 0.0
	var spread: float = 0.0
	for i: int in range(depth.size()):
		mean += depth[i] / depth.size()
		slope += depth[i] * high[i]
		spread += high[i] * high[i]
	slope /= spread
	var proud: float = -INF
	var deep: float = INF
	for i: int in range(depth.size()):
		var off: float = depth[i] - mean - slope * high[i]
		proud = maxf(proud, off)
		deep = minf(deep, off)
	if proud - deep > CROSS_ROUGH_M or absf(mean - z) > 0.3 or absf(slope) > 0.35:
		return null
	var rise: Vector3 = Vector3(0.0, 1.0, slope).normalized()
	var normal: Vector3 = Vector3(0.0, -slope, 1.0).normalized()
	var local: Transform3D = Transform3D(Basis(Vector3.RIGHT, rise, normal), Vector3(x, up, mean + proud + CROSS_OFF_M))
	return frame * local
