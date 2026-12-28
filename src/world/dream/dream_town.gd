class_name DreamTown
extends DreamPlace
## The dream village: Santa Regola drowned, pulled out of shape and hung over with itself, far below the world. The
## real buildings stand round the well (DreamTownBuild), the water is at the well's height so the south is under it,
## the village hangs upside down overhead (DreamVillage) with the church's tower hanging down to the church's tower,
## the village sleeps and works without a sound (DreamRoster, DreamSleeper, DreamCrowd), Mestema sits at the well, and
## past the haze all roads lead to the well: who walks out of one side walks in at the other. Touching the water of the well ends the visit.
##
## Contract (DreamVisit): `enter(player)` moves the player to the well facing the church and pushes the look,
## `leave()` undoes everything without moving the player, `finished` is emitted when the well is touched,
## `fade_out_candle(share)` tells how much of the visit is left.

signal finished

const SCENE_PATH: String = "res://scenes/world/poi/dream_town.tscn"
const GROUP: StringName = &"dream_town"
const DEPTH_M: float = -600.0
## Meshes the water does not mirror: small things that would cost a second drawing for nothing.
const NO_MIRROR_LAYER: int = 1 << 15
## Far sleepers wear this beside NO_MIRROR_LAYER, so that the lamps and candles still light them.
const FAR_LAYER: int = 1 << 16
const SPAWN: Vector3 = Vector3(-0.3, 0.15, 4.4)
const FLOOR_Y: float = -0.04
const DRONE_CUE: StringName = &"cue_drone_rumble"
## The haze closes at this distance from the well, further out toward the drowned inn.
const EDGE_M: float = 70.0
const EDGE_INN_M: float = 34.0
const INN_AT: Vector2 = Vector2(18.0, 92.0)
const CLOSE_OVER_M: float = 13.0
## Depth fog from and to, in the open and with the haze closed; the water fades with it.
const FOG_OPEN: Vector2 = Vector2(14.0, 175.0)
const FOG_SHUT: Vector2 = Vector2(1.0, 14.0)
## The candles start to go out at this share of the visit.
const FADE_FROM: float = 0.25
## The town's haze, darker than the church Dream's: out of doors the same grey reads as milk. Sky, fog and water.
const HAZE: Color = Color(0.215, 0.262, 0.325)
## The underside of the village overhead, lit from nowhere: the houses must stand dark against it.
const SKY_GROUND: Color = Color(1.05, 1.45, 1.95)
const SKY_SUNK_M: float = 21.0
## The moon draws its shadows from coarser levels of the houses than the eye sees: near the well their masonry in full detail
## cost more in the shadow maps than in the picture, and no shadow looks different (compared picture by picture).
const SHADOW_LOD_BIAS: float = 0.12
## Pixels by which a coarser level may stray in the water's mirror, which waves and blurs what it shows anyway.
const MIRROR_LOD_PX: float = 3.0
## How much the water still mirrors when looked at from above (the Dream's 0.32 turns the open square grey).
const MIRROR_FLOOR: float = 0.2
## Between the church's tower and the one hanging over it.
const TOWER_GAP_M: float = 4.0
const MET_FLAG: StringName = &"dream_met_mestema"      # set by his talk once the story is told
const ANSWERED_FLAG: StringName = &"mestema_answered"  # one answer a visit
const QUIET_FLAG: StringName = &"mestema_quiet"        # he has fallen silent for the rest of the visit
const HEARD_FLAG: String = "dream_heard_"              # + the sleeper's actor id: heard to the last line
const GLOWS_MAX: int = 24
const LOOK_DOT: float = 0.96
const LOOK_M: float = 14.0
## On the rim of the well, under its roof: the seat his clips are made for (tools/forge/seat_clips.py).
const MESTEMA_AT: Vector3 = Vector3(0.571, -0.07, 0.101)
const MESTEMA_DEAD_AT: Vector3 = Vector3(1.9, -0.1, 0.336)

static var _held: Array[Resource] = []      # what the prewarm loaded: freed, it would load and compile again
static var _prewarmed: bool = false

var inside: bool = false
var is_finished: bool = false
var town: DreamTownBuild.Town = null
var lights: DreamTownLight = null
var sleepers: Array[DreamSleeper] = []
var roster: Array[DreamRoster.Entry] = []  # everybody of the village, here tonight or not
var crowd: DreamCrowd = DreamCrowd.new()
var prewarming: bool = false               # only a few stand-ins, for the loading
var mestema: DreamSleeper = null
var mestema_talk: DreamMestemaTalk = null
var loud: DreamRoster.Loud = null          # tonight's loud house and its owner
var well: Interactable = null
var candle_share: float = 1.0
var shadow_override: int = -1           # set before it enters the tree; below 1: the run's Shadow
var shade: DreamTownShadow = null
var wrapped: int = 0                    # times the player has walked out of the haze and in again
var _closing: float = -1.0
var _out: int = 0                       # candles put out
var _speaker: DreamSleeper = null        # whose speech was begun last


func _ready() -> void:
	add_to_group(GROUP)
	top_level = true
	global_position = Vector3(0.0, DEPTH_M, 0.0)
	town = DreamTownBuild.town()
	shade = DreamTownShadow.read(shadow_override, prewarming)
	_build_environment()
	_build_water()
	_build_town()
	_build_floor()
	var there: Array[DreamRoster.Entry] = _who_is_there()
	loud = _tonights_loud()
	_build_well()
	_build_light(there)
	_build_people(there)
	_build_sky()
	_build_ui()
	speech.line_started.connect(_on_line_started)
	_apply_level()
	Settings.graphics_changed.connect(_apply_level)


func enter(p_player: Player) -> void:
	if not inside and not prewarming:
		Game.set_flag(ANSWERED_FLAG, false)       # a visit begins
		Game.set_flag(QUIET_FLAG, false)
	player = p_player
	inside = true
	is_finished = false
	_saved_scripted = player.scripted
	player.velocity = Vector3.ZERO
	player.global_position = global_position + SPAWN
	player.set_look(0.0, 0.08)
	player.scripted = false
	_dim_world_lights()
	_hide_world()
	_begin_look()
	_close(0.0)
	Audio.play_at(DRONE_CUE, player.global_position)
	Log.info(&"world", &"dream_town_enter", {})


## Undoes everything `enter` did; the player stays where they are (the caller places them).
func leave() -> void:
	mestema_talk.close()
	inside = false
	if player != null and is_instance_valid(player):
		player.velocity = Vector3.ZERO
		player.scripted = _saved_scripted
	_end_look()
	_restore_lights()
	_show_world()


func _exit_tree() -> void:
	if mestema_talk != null:
		mestema_talk.close()
	super()


## `share` 1..0 of the visit is left: below a quarter the candles go out one by one and the haze comes in.
func fade_out_candle(share: float) -> void:
	candle_share = clampf(share, 0.0, 1.0)
	var gone: float = clampf(1.0 - candle_share / FADE_FROM, 0.0, 1.0)
	var order: PackedInt32Array = lights.order()
	var want: int = int(float(order.size()) * gone)
	if want > _out:
		lights.candles.put_out(order.slice(_out, want))
		_out = want
	lights.dim(1.0 - gone)
	if candle_share <= 0.0:
		mestema_talk.close()


## One house burns more than the others: a POI id, with or without its "poi_".
func set_loud_house(id: StringName) -> void:
	var full: StringName = id if id == &"" or String(id).begins_with("poi_") else StringName("poi_" + String(id))
	lights.set_loud_house(full, town)
	_show_glows()


## How far out the haze closes, toward `dir` (unit, town xz).
static func edge_at(dir: Vector2) -> float:
	return EDGE_M + EDGE_INN_M * smoothstep(0.86, 0.985, dir.dot(INN_AT.normalized()))


func _look_began() -> void:
	lights.moon.visible = true


func _look_ended() -> void:
	if lights != null and is_instance_valid(lights):
		lights.moon.visible = false


func _dream_layers() -> int:
	return super() | NO_MIRROR_LAYER | FAR_LAYER


func _physics_process(delta: float) -> void:
	if not inside or player == null:
		return
	var at: Vector3 = to_local(player.global_position)
	water.follow(player.global_position, Vector2(player.velocity.x, player.velocity.z).length(), delta)
	lights.candles.follow(player.global_position, _calm)
	var flat: Vector2 = Vector2(at.x, at.z)
	if flat.length() > edge_at(flat.normalized()):
		_wrap(flat.normalized(), at.y)
		flat = Vector2(to_local(player.global_position).x, to_local(player.global_position).z)
	var edge: float = edge_at(flat.normalized())
	var fade: float = clampf(1.0 - candle_share / FADE_FROM, 0.0, 1.0)
	_close(maxf(smoothstep(edge - CLOSE_OVER_M, edge - 1.0, flat.length()), fade * 0.72))
	_watch(delta)


## All roads lead to the well: out of the haze on one side, in again on the other, facing the well.
func _wrap(dir: Vector2, height: float) -> void:
	var from: float = edge_at(-dir) - 1.0
	var to: Vector2 = -dir * from
	# not into a wall: on round the edge until there is room
	var turn: float = 0.0
	while town.indoors(to, 0.8) and turn < TAU:
		turn += 0.04
		to = (-dir).rotated(turn) * from
	var y: float = maxf(town.ground_y(to.x, to.y), FLOOR_Y)
	var speed: float = Vector2(player.velocity.x, player.velocity.z).length()
	player.global_position = global_position + Vector3(to.x, maxf(y, height - 1.0) + 0.05, to.y)
	player.set_look(atan2(to.x, to.y), player.head.rotation.x)
	player.velocity = Vector3(-to.normalized().x, 0.0, -to.normalized().y) * speed
	player.reset_physics_interpolation()     # a jump, not a walk across the village (the camera goes with it)
	wrapped += 1


## 0: the open air; 1: nothing but haze.
func _close(amount: float) -> void:
	if absf(amount - _closing) < 0.002:
		return
	_closing = amount
	var fog: Vector2 = FOG_OPEN.lerp(FOG_SHUT, amount)
	for env: Environment in [dream_environment, reflection.camera.environment]:
		env.fog_depth_begin = fog.x
		env.fog_depth_end = fog.y
	water_material.set_shader_parameter(&"fade_near", fog.x + 8.0 * (1.0 - amount))
	water_material.set_shader_parameter(&"fade_far", fog.y)


## The sleepers' heads follow, and their hands work.
func _watch(delta: float) -> void:
	var eye: Vector3 = player.camera.global_position
	var ahead: Vector3 = -player.camera.global_basis.z
	for m: DreamCrowd.Member in crowd.members:
		var s: DreamSleeper = m.sleeper
		var to: Vector3 = s.global_position + Vector3(0.0, 1.55, 0.0) - eye
		var looked: bool = to.length() < LOOK_M and ahead.dot(to.normalized()) > LOOK_DOT
		s.watch(player.global_position, looked, delta * _calm)


func _process(delta: float) -> void:
	super(delta)
	if not inside:
		return
	crowd.step(delta, _calm, lights.candles, player.camera, player.global_position, dream_environment.fog_depth_end)


func _on_sleeper(s: DreamSleeper) -> void:
	if is_finished or candle_share <= 0.0 or mestema_talk.is_open():
		return
	if s == mestema:
		if mestema_talk.open():
			speech.stop()
	elif s == _speaker and speech.is_speaking():
		speech.advance()
	else:
		_speaker = s
		var says: StringName = loud.says if loud != null and loud.who == s.actor_id else s.id
		speech.say(says, s.opening + DreamSpeech.line_keys(says, DreamRoster.lines_of(says)))


## A sleeper counts as heard once the last line of their speech has begun.
func _on_line_started(_id: StringName, index: int) -> void:
	if _speaker != null and index == speech.keys.size() - 1:
		Game.set_flag(StringName(HEARD_FLAG + String(_speaker.actor_id)))


func _on_well(_actor: Node) -> void:
	if is_finished:
		return
	mestema_talk.close()
	is_finished = true
	well.enabled = false
	finished.emit()


func _apply_level() -> void:
	var t: GraphicsTuning = GraphicsQuality.tuning()
	var level: int = Settings.graphics_level
	reflection.scale_factor = t.dream_mirror_scale[level]
	lights.moon.shadow_enabled = t.dream_moon_shadow[level]
	dream_environment.volumetric_fog_enabled = t.dream_mist[level]
	for fog: FogVolume in lights.mist:
		fog.visible = t.dream_mist[level]
	dream_environment.ssao_enabled = t.dream_ssao[level]


# --- building ---------------------------------------------------------------------------------------

func _build_environment() -> void:
	dream_environment = DreamLook.environment()
	dream_environment.fog_mode = Environment.FOG_MODE_DEPTH
	dream_environment.fog_density = 1.0
	dream_environment.fog_depth_curve = 1.15
	dream_environment.fog_height = DEPTH_M + 0.4
	dream_environment.fog_height_density = 0.04
	dream_environment.ambient_light_energy = 0.36
	dream_environment.fog_light_color = HAZE
	(dream_environment.sky.sky_material as ShaderMaterial).set_shader_parameter(&"haze_color", HAZE)
	dream_environment.volumetric_fog_anisotropy = 0.4


func _build_water() -> void:
	reflection = DreamReflection.new()
	reflection.setup(DreamLook.reflection_environment(dream_environment), 0.5)
	reflection.mesh_lod_threshold = MIRROR_LOD_PX
	add_child(reflection)
	water = DreamWater.new()
	water.build(reflection.get_texture())
	water.position = Vector3.ZERO
	water_material = water.material
	water_material.set_shader_parameter(&"origin", global_position)
	water_material.set_shader_parameter(&"haze_color", HAZE)
	water_material.set_shader_parameter(&"deep_color", Color(0.012, 0.018, 0.026))
	water_material.set_shader_parameter(&"mirror_floor", MIRROR_FLOOR)
	water_material.set_shader_parameter(&"warm_hold", 1.0)
	add_child(water)


func _build_town() -> void:
	var places: Node3D = Node3D.new()
	places.name = "Houses"
	add_child(places)
	for h: DreamTownBuild.House in town.houses:
		var layer: int = NO_MIRROR_LAYER if h.id == &"poi_square" else RENDER_LAYER
		if h.mesh != null:
			_coarse_shadow(_mesh(places, String(h.id), h.mesh, layer))
		if h.forge != null:
			var forge: MeshInstance3D = _mesh(places, String(h.id) + "_forge", h.forge, RENDER_LAYER)
			forge.set_instance_shader_parameter(&"night_level", 1.0)
	_mesh(places, "Ground", town.ground, RENDER_LAYER)


## `mi` casts no shadow itself any more; a copy of it does, with a coarser level of detail.
func _coarse_shadow(mi: MeshInstance3D) -> void:
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var shade: MeshInstance3D = _mesh(mi.get_parent() as Node3D, String(mi.name) + "_shade", mi.mesh, mi.layers)
	shade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	shade.lod_bias = SHADOW_LOD_BIAS


func _mesh(parent: Node3D, node_name: String, mesh: Mesh, layer: int) -> MeshInstance3D:
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = mesh
	mi.layers = layer
	parent.add_child(mi)
	return mi


func _build_floor() -> void:
	var body: StaticBody3D = StaticBody3D.new()
	body.name = "Collision"
	body.collision_layer = Layers.WORLD
	body.collision_mask = 0
	for i: int in range(town.shapes.size()):
		var solid: CollisionShape3D = CollisionShape3D.new()
		solid.shape = town.shapes[i]
		solid.transform = town.shape_at[i]
		body.add_child(solid)
	var ground: CollisionShape3D = CollisionShape3D.new()
	ground.shape = town.floor_shape
	body.add_child(ground)
	var floor_: CollisionShape3D = CollisionShape3D.new()
	var box: BoxShape3D = BoxShape3D.new()
	box.size = Vector3(260.0, 1.0, 260.0)
	floor_.shape = box
	floor_.position.y = FLOOR_Y - 0.5
	body.add_child(floor_)
	add_child(body)          # last: a body already in the world is made anew with every shape that joins it


## The dead stand there awake; whoever has the watch at the held hour is not there. Decided once, as the visit
## begins; without a village (tests, the loading) everybody sleeps.
func _who_is_there() -> Array[DreamRoster.Entry]:
	roster = DreamRoster.load_default()
	if prewarming:
		return DreamRoster.samples(roster)
	var village: VillageDirector = VillageDirector.current()
	DreamRoster.dress(roster, village.wear_of if village != null else Callable())
	var out: Array[DreamRoster.Entry] = []
	for e: DreamRoster.Entry in roster:
		e.awake = is_dead(e.who)
		if e.awake or village == null or not village.on_watch(e.who):
			out.append(e)
	return out


## Without a village (tests, the loading) the first of the valley's order.
func _tonights_loud() -> DreamRoster.Loud:
	var list: Array[DreamRoster.Loud] = DreamRoster.load_loud(roster)
	var village: VillageDirector = null if prewarming else VillageDirector.current()
	return DreamRoster.loud_of(list, Game.state.valley.world_seed, Clock.day() if village != null else 0, is_dead,
			village.on_watch if village != null else Callable())


static func is_dead(who: StringName) -> bool:
	return Game.state.valley.dead_npcs.has(who) or (Game.state.npcs.has(who) and not Game.npc(who).alive)


func _build_people(there: Array[DreamRoster.Entry]) -> void:
	var candle: int = lights.candles.candles.size() - _candle_holders(there) - shade.extra_holders()
	for e: DreamRoster.Entry in there:
		var s: DreamSleeper = _sleeper_node(StringName(e.says), e.who, e.wear, shade.act_of(e), DreamRoster.lines_of(e.says),
				&"PROMPT_DREAM_TOWN_SLEEPER", e.awake, shade.prepare.bind(e.who, e.awake))
		shade.settle(s)
		s.position = Vector3(e.at.x, maxf(town.ground_y(e.at.x, e.at.y), -0.12), e.at.y)
		s.rotation.y = shade.yaw_of(e)
		if not e.awake:
			s.candle_index = candle
			candle += 1
		sleepers.append(s)
		crowd.add(s)
	var praying: DreamSleeper = shade.build_vigilio(self, lights.candles.candles.size() - 1)
	if praying != null:
		praying.interactable.interacted.connect(func(_actor: Node) -> void: _on_sleeper(praying))
		crowd.add(praying)
	var his: VillageLooks.Look = VillageLooks.load_default().looks_for(&"npc_madman")[0]
	var gone: bool = not prewarming and is_dead(&"npc_madman")      # then he stands before his seat like all the dead
	mestema = _sleeper_node(&"TOWN_MESTEMA", &"npc_madman", his, DreamSleeperPose.Act.AWAKE if gone else DreamSleeperPose.Act.SIT, 0,
			&"PROMPT_DREAM_TOWN_MESTEMA", gone)
	mestema.position = MESTEMA_DEAD_AT if gone else MESTEMA_AT
	mestema.rotation.y = atan2(MESTEMA_AT.x, MESTEMA_AT.z)
	crowd.add(mestema)
	mestema_talk = DreamMestemaTalk.new()
	mestema_talk.sitter = mestema
	add_child(mestema_talk)


static func _candle_holders(there: Array[DreamRoster.Entry]) -> int:
	return there.reduce(func(n: int, e: DreamRoster.Entry) -> int: return n if e.awake else n + 1, 0)


func _sleeper_node(id: StringName, actor: StringName, wear: VillageLooks.Look, act: DreamSleeperPose.Act, lines: int,
		prompt: StringName, awake: bool = false, prepare: Callable = Callable()) -> DreamSleeper:
	var s: DreamSleeper = DreamSleeper.new()
	add_child(s)
	if prepare.is_valid():
		prepare.call(s)
	s.build(id, actor, wear, act, lines, prompt, awake)
	if s.interactable != null:
		s.interactable.interacted.connect(func(_actor: Node) -> void: _on_sleeper(s))
	return s


func _build_well() -> void:
	well = Interactable.new()
	well.name = "Well"
	well.prompt_key = &"PROMPT_DREAM_TOWN_WELL"
	var shape: CollisionShape3D = CollisionShape3D.new()
	var cylinder: CylinderShape3D = CylinderShape3D.new()
	cylinder.radius = 0.86
	cylinder.height = 1.5
	shape.shape = cylinder
	well.add_child(shape)
	well.position = Vector3(0.0, 0.6, 0.0)
	add_child(well)
	well.interacted.connect(_on_well)


func _build_light(there: Array[DreamRoster.Entry]) -> void:
	var clear: PackedVector2Array = PackedVector2Array()
	for e: DreamRoster.Entry in there:
		clear.append(e.at)
	lights = DreamTownLight.new()
	lights.build(town, clear, _candle_holders(there) + shade.extra_holders(), shade.candle_share(), shade.bare_spots())
	add_child(lights)
	for h: DreamTownBuild.House in town.houses:
		if h.panes != null:
			lights.panes[h.id] = _mesh(get_node("Houses") as Node3D, String(h.id) + "_panes", h.panes,
					NO_MIRROR_LAYER if h.far_from_well > 70.0 and h.id != &"poi_inn" else RENDER_LAYER)
	set_loud_house(loud.house if loud != null else &"")


## The windows under the water, as the water glows with them.
func _show_glows() -> void:
	var glows: DreamTownLight.Glows = lights.glows(GLOWS_MAX, DEPTH_M)
	water_material.set_shader_parameter(&"glow_count", glows.at.size())
	water_material.set_shader_parameter(&"glow_loud", glows.loud_count)
	water_material.set_shader_parameter(&"glow_at", glows.at)


## The village hung upside down, and over the church the church itself, its tower reaching down for the tower below.
func _build_sky() -> void:
	var church: DreamTownBuild.House = town.house(&"poi_church")
	var tip: Vector3 = Vector3(0.0, -INF, 0.0)
	for surface: int in range(church.mesh.get_surface_count()):       # get_faces would build a search tree as well
		var verts: PackedVector3Array = church.mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]
		for v: Vector3 in verts:
			if v.y > tip.y:
				tip = v
	var flip: Transform3D = Transform3D(Basis(Vector3.RIGHT, PI), Vector3(tip.x, tip.y + TOWER_GAP_M, tip.z)) \
			* Transform3D(Basis.IDENTITY, -tip)
	for part: Mesh in [church.mesh, church.panes]:
		if part == null:
			continue
		var mi: MeshInstance3D = _mesh(self, "HangingChurch" if part == church.mesh else "HangingChurchPanes",
				part, VILLAGE_LAYER)
		mi.transform = flip
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if part == church.panes:
			mi.set_instance_shader_parameter(&"night_level", 0.6)
	var village: DreamVillage = DreamVillage.new()
	# low enough to be seen through the haze: the upper church goes up into the underside
	village.ground_y = tip.y * 2.0 + TOWER_GAP_M - church.at.y - SKY_SUNK_M
	village.size_range = Vector2(2.0, 2.9)
	village.sag = 6.0
	village.count = 54
	village.reach_m = Vector2(16.0, 150.0)
	village.ground_tone = SKY_GROUND
	village.lit_fraction = 0.6
	village.clear_at = Vector2(church.at.x, church.at.z)
	village.clear_m = 36.0
	shade.clear_sky(village)
	add_child(village)
	village.build()
	shade.populate(self, village.ground_y)


## Builds the village's meshes once, place by place, and compiles its shaders off screen, while the game is loading.
## `progress` (share 0..1) is told how far it is.
static func prewarm(host: Node, progress: Callable = Callable()) -> void:
	if host == null or not host.is_inside_tree() or _prewarmed:
		return
	_prewarmed = true
	if not await DreamTownBuild.build_spread(host, progress):
		_prewarmed = false
		return
	for path: String in [DreamSleeper.SHADER, DreamWater.SHADER, DreamLook.SKY_SHADER, DreamPost.SHADER,
			DreamCandles.FLAME_SHADER, DreamCandles.HALO_SHADER, DreamCandles.WAX_SHADER, DreamCandle.WAX_SHADER,
			DreamCandle.FLAME_SHADER, DreamCandle.SMOKE_SHADER, DreamSleeper.SEATED_LIBRARY, DreamCandle.HOLDER_PATH,
			DreamShadowTuning.PATH, DreamTownShadow.CROSS_SHADER]:
		if ResourceLoader.exists(path):
			_held.append(load(path))
	var port: SubViewport = SubViewport.new()
	port.own_world_3d = true
	port.size = Vector2i(96, 64)
	GraphicsQuality.match_view(port, host.get_tree().root)
	port.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	host.add_child(port)
	var place: DreamTown = (load(SCENE_PATH) as PackedScene).instantiate() as DreamTown
	place.prewarming = true
	port.add_child(place)
	for s: DreamSleeper in place.sleepers + ([place.mestema] as Array[DreamSleeper]):
		_held.append(load(s.body_path))
	var cam: Camera3D = Camera3D.new()
	cam.far = 500.0
	cam.environment = place.dream_environment
	port.add_child(cam)
	cam.global_position = place.global_position + Vector3(0.0, 1.7, 6.0)
	cam.current = true
	place.reflection.source = cam
	place.reflection.water_y = place.global_position.y
	var post_warm: DreamPost = DreamPost.new()
	port.add_child(post_warm)
	# the player's candle in front of the eye, with the smoke and the ember it shows only when it dies
	var candle: DreamCandle = DreamCandle.new()
	cam.add_child(candle)
	candle.setup(null, load(VisitTuning.PATH) as VisitTuning)
	candle.position = Vector3(0.0, -0.1, -0.5)
	candle.show_smoke()
	var tree: SceneTree = host.get_tree()
	for i: int in range(4):
		await tree.process_frame
	port.queue_free()


# --- console commands (DebugCommands calls these) -----------------------------------------------------

static func active(tree: SceneTree) -> DreamTown:
	return tree.get_first_node_in_group(GROUP) as DreamTown


## `dream_town [shadow]`: enters the dream village for testing, as it is at that Shadow if one is given; leaves, back
## where the player stood, when the well is touched.
static func debug_enter(tree: SceneTree, shadow: int = -1) -> String:
	if active(tree) != null or DreamWorld.active(tree) != null:
		return "error: a dream is already running"
	var p: Player = tree.get_first_node_in_group(GroupNames.PLAYER) as Player
	if p == null:
		return "error: no player"
	var from: Vector3 = p.global_position
	var yaw: float = p.rotation.y
	var place: DreamTown = (load(SCENE_PATH) as PackedScene).instantiate() as DreamTown
	place.shadow_override = shadow
	p.get_parent().add_child(place)
	place.enter(p)
	place.finished.connect(func() -> void:
		place.leave()
		p.global_position = from
		p.set_look(yaw, 0.0)
		place.queue_free(), CONNECT_ONE_SHOT)
	return "dream_town: entered (dream_town_skip leaves)"


static func debug_skip(tree: SceneTree) -> String:
	var place: DreamTown = active(tree)
	if place == null:
		return "error: no dream village is running"
	place._on_well(null)
	return "dream_town: skipped"
