class_name BurialPictures
extends CaptureRunner
## The burial props and clips as the game lights them by day, on a piece of ground with real holes in it. Without a graphics card a picture takes
## seconds: only what is kept is drawn.
##   godot --path . res://tools/forge/burial_pictures.tscn -- --out=<dir> --size=640x480 --shot=pits,common,props [--hour=10] [--rise=0.05,0.03]
## pits: a man's grave at each of --states=depth:fill:dead,...   common: the common grave at each of --states=depth:dead:earth[:covered],...
## props: wrapped dead, bier with four, spades.   --views=yaw:height:distance:fov:aim_height:aim_x:aim_z,...  (yaw 0 from the foot, 90 from the heap's side)
## --shade=1: in the shadow of something big, as the common grave is in the church's
## clips: --clips=Dig,... at --times=0,0.5,... on --id=en_villager_film,..., seen as `views` say; --pit=depth:fill puts them where GravePit.stand has them
## pairs: --acts=Lift,Carry,Lower,Swing at --times on --id=<head's>:<feet's>,...; --raised=0.5: the dead lies so high (a bier)
## film: --parts=dig,pit,carry,lower,swing, 20 pictures a second (film_<part>_0000.jpg); --from=, --till= seconds of the part
## Files: <shot>_<state>_<view>.png.

const PIT: PackedScene = preload("res://scenes/props/burial/grave_pit.tscn")
const COMMON: PackedScene = preload("res://scenes/props/burial/common_grave.tscn")
const DEAD: PackedScene = preload("res://scenes/props/burial/wrapped_dead.tscn")
const BIER: PackedScene = preload("res://scenes/props/burial/hand_bier.tscn")
const SPADE: PackedScene = preload("res://scenes/props/burial/spade_held.tscn")
const WIDE_M: float = 14.0
const FILM_HZ: float = 20.0
const ALL: Array[String] = ["Dig", "Dig_R", "Dig_In_Pit", "Dig_In_Pit_R", "Dig_Lean", "Pit_Climb_Out", "Pit_Step_Down", "Pit_Step_Down_R", "Fill_In", "Fill_In_R", "Lift_Head", "Lift_Feet", "Carry_Head", "Carry_Feet", "Lower_Head", "Lower_Feet",
	"Swing_Head", "Swing_Feet"]

var _ground: MeshInstance3D
var _rise: Vector2
var _subject: Node3D
var _climbs: Transform3D = Transform3D(Basis.IDENTITY, Vector3.INF)      # from where
var _pit_m: float = 0.0                                   # how deep the pit is that he steps into
var _look: Transform3D = Transform3D.IDENTITY             # the views turn about this


func _build_scene() -> void:
	_draw(false)
	get_tree().physics_interpolation = false
	Clock.hold(&"pictures", false)
	Clock.set_hour(hour)
	apply_hour(hour)
	var rise: PackedStringArray = arg("rise", "0,0").split(",")
	_rise = Vector2(rise[0].to_float(), rise[1].to_float())
	var kind: ArchetypeDef = load("res://content/actors/arch_villager.tres") as ArchetypeDef
	kind.models.clear()                                 # in memory only: the body of the scene is worn...
	kind.model_candidates.clear()
	for clip: String in ALL:
		kind.clips[StringName("burial_" + clip)] = StringName(clip)
	(Content.actor(&"en_villager") as ActorDef).weapon_id = &""      # ...with nothing in its hand
	_ground = MeshInstance3D.new()
	world_root.add_child(_ground)
	camera.make_current()
	if arg("shade", "0") == "1":                         # as in the church's shadow
		var roof: MeshInstance3D = MeshInstance3D.new()
		roof.mesh = BoxMesh.new()
		(roof.mesh as BoxMesh).size = Vector3(26.0, 0.5, 26.0)
		roof.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		roof.position = sun.global_basis.z * 14.0
		world_root.add_child(roof)
	if arg("lamp", "0").to_float() > 0.0:                # to look at a thing, not to show it
		var lamp: OmniLight3D = OmniLight3D.new()
		lamp.light_energy = arg("lamp").to_float()
		lamp.omni_range = 12.0
		lamp.light_specular = 0.0
		lamp.position = Vector3(0.6, 0.8, 0.0)
		camera.add_child(lamp)


func _run_shots() -> void:
	for shot: String in arg("shot", "pits").split(","):
		match shot:
			"pits":
				await _pits()
			"common":
				await _common()
			"props":
				await _props()
			"clips":
				await _clips()
			"pairs":
				await _pairs()
			"film":
				for part: String in arg("parts", "dig,pit,carry,swing").split(","):
					await _film(part)


# ------------------------------------------------------------------------------------------------------------ the graves
func _pits() -> void:
	for state: String in arg("states", "0.1:0:0,0.4:0:0,0.7:0:0,1:0:1,1:0.5:1,1:1:1").split(","):
		var s: PackedStringArray = state.split(":")
		var pit: GravePit = PIT.instantiate() as GravePit
		world_root.add_child(pit)
		pit.depth = s[0].to_float()
		pit.fill = s[1].to_float()
		pit.dead = s[2].to_int()
		pit.fit_ground(func(at: Vector2) -> float: return _height(at.x, at.y))
		_open_ground([pit.cut_rect()])
		await _views("pit_%s" % state.replace(":", "_"))
		pit.free()


func _common() -> void:
	for state: String in arg("states", "1:0:0,1:3:0,1:12:0,1:40:0").split(","):
		var s: PackedStringArray = state.split(":")
		var pit: CommonGrave = COMMON.instantiate() as CommonGrave
		world_root.add_child(pit)
		pit.depth = s[0].to_float()
		pit.covered = s[3].to_int() if s.size() > 3 else 0
		pit.dead = s[1].to_int()
		pit.earth = s[2].to_float()
		pit.fit_ground(func(at: Vector2) -> float: return _height(at.x, at.y))
		_open_ground([pit.cut_rect()])
		await _views("common_%s" % state.replace(":", "_"))
		pit.free()


func _props() -> void:
	_open_ground([])
	_subject = Node3D.new()
	world_root.add_child(_subject)
	for i: int in range(3):
		var one: WrappedDead = DEAD.instantiate() as WrappedDead
		_subject.add_child(one)
		one.variant = i
		one.position = Vector3(-1.9 + 0.75 * float(i), WrappedDead.RESTS_M, 0.0)
	var bier: HandBier = BIER.instantiate() as HandBier
	_subject.add_child(bier)
	bier.position.x = 1.2
	for i: int in range(arg("on_bier", "4").to_int()):
		var one: WrappedDead = DEAD.instantiate() as WrappedDead
		bier.add_child(one)
		one.variant = i % 3
		one.transform = bier.place_of(i)
	for i: int in range(2):
		var spade: SpadeHeld = SPADE.instantiate() as SpadeHeld
		spade.rest = SpadeHeld.Rest.LYING if i == 0 else SpadeHeld.Rest.STUCK
		_subject.add_child(spade)
		spade.position = Vector3(2.3, 0.0, 0.3 - 0.9 * float(i))
	await _views("props")
	_subject.free()


# ------------------------------------------------------------------------------------------------------------ the villagers
## A villager who does nothing of his own accord: `play` and `_run` move him.
func _man(id: String, at: Transform3D) -> CombatActor:
	var who: CombatActor = (load("res://scenes/actors/%s.tscn" % id) as PackedScene).instantiate() as CombatActor
	who.brain_maker = func() -> Brain: return VillagerBrain.new()
	who.civil = true
	world_root.add_child(who)
	who.set_physics_process(false)
	who.global_transform = at
	return who


func _run(men: Array[CombatActor], seconds: float) -> void:
	for i: int in range(roundi(seconds * 60.0)):
		for who: CombatActor in men:
			who.animator.tick(1.0 / 60.0)
		await get_tree().process_frame
		for who: CombatActor in men:                     # by the pose that is shown now
			if _climbs.is_finite() and BurialTracks.all().has(who.animator.current, "root"):
				who.global_transform = _climbs * BurialTracks.moved(who.animator.current, BurialTracks.time_of(who.animator), _pit_m)


func _clips() -> void:
	var state: PackedStringArray = arg("pit", "0:0").split(":")
	for id: String in arg("id", "en_villager_film").split(","):
		for clip: String in arg("clips", "Dig").split(","):
			var pit: GravePit = PIT.instantiate() as GravePit
			world_root.add_child(pit)
			pit.depth = state[0].to_float()
			pit.fill = state[1].to_float()
			_open_ground([pit.cut_rect()])
			var who: CombatActor = _man(id, _place(pit, clip))
			_climbs = who.global_transform
			_pit_m = GravePit.metres(pit.depth) if clip.begins_with("Pit_Step_Down") else 0.0
			who.animator.play(StringName(clip))
			var spade: SpadeHeld = SPADE.instantiate() as SpadeHeld
			spade.pit_m = _pit_m
			who.add_child(spade)
			var men: Array[CombatActor] = [who]
			_look = who.global_transform if arg("follow", "1") == "1" else Transform3D.IDENTITY
			var now: float = 0.0
			await _run(men, 0.1)
			now = who.animator.playhead()
			for time: String in arg("times", "0.1,0.5,0.95,1.45,1.95,2.42,2.7").split(","):
				var ahead: float = time.to_float() - now
				await _run(men, maxf(ahead, 0.0))
				now = who.animator.playhead()
				Engine.time_scale = 0.0
				await _views("%s_%s_%s" % [id, clip, time])
				Engine.time_scale = 1.0
			_look = Transform3D.IDENTITY
			who.free()
			pit.free()


## Where he stands for it: `at`=x:z:yaw, else GravePit.stand, or the middle of the meadow when there is no pit.
func _place(pit: GravePit, clip: String) -> Transform3D:
	if arg("at", "") == "":
		return pit.stand(StringName(clip)) if arg("pit", "0:0") != "0:0" else Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO)
	var at: PackedStringArray = arg("at").split(":")
	var y: float = pit.floor_y() if arg("inside", "0") == "1" else 0.0
	return Transform3D(Basis(Vector3.UP, deg_to_rad(at[2].to_float())), Vector3(at[0].to_float(), y, at[1].to_float()))


func _pairs() -> void:
	for ids: String in arg("id", "en_villager_film:en_villager_film").split(","):
		for act: String in arg("acts", "Lift,Carry,Lower,Swing").split(","):
			var grave: BurialEarth = null
			if act == "Lower":
				grave = PIT.instantiate() as GravePit
			elif act == "Swing":
				grave = COMMON.instantiate() as CommonGrave
				(grave as CommonGrave).dead = 7
				grave.transform = (grave as CommonGrave).swing_from(7).affine_inverse()
			var hole: Rect2 = Rect2()
			if grave != null:
				world_root.add_child(grave)
				grave.depth = 1.0
				hole = _turned(grave.transform, grave.cut_rect())
			_open_ground([hole])
			var men: Array[CombatActor] = []
			for end: int in range(2):
				men.append(_man(ids.split(":")[end], BurialPair.place(StringName(act), end as BurialPair.End, Transform3D.IDENTITY)))
			var dead: WrappedDead = DEAD.instantiate() as WrappedDead
			world_root.add_child(dead)
			dead.position.y = WrappedDead.RESTS_M + arg("raised", "0").to_float()
			var pair: BurialPair = BurialPair.new()
			world_root.add_child(pair)
			for end: int in range(2):
				men[end].animator.play(BurialPair.clip_of(StringName(act), end as BurialPair.End))
			pair.take(men[0], men[1], dead)
			await _run(men, 0.1)
			var now: float = men[0].animator.playhead()
			for time: String in arg("times", "0.1,0.6,1.2,1.7,2.3").split(","):
				var to: float = time.to_float()
				var mark: float = men[0].animator.marker_time(men[0].animator.current, &"release" if act == "Swing" else &"down")
				if mark > 0.0 and now < mark and to >= mark:
					await _run(men, mark - now + 0.02)
					now = men[0].animator.playhead()
					pair.let_go()
					if act == "Swing":
						dead.throw(grave.transform * (grave as CommonGrave).landing(7))
				await _run(men, maxf(to - now, 0.0))
				now = men[0].animator.playhead()
				Engine.time_scale = 0.0
				await _views("%s_%s_%s" % [ids.replace(":", "_"), act, time])
				Engine.time_scale = 1.0
			for thing: Node in [pair, dead, men[0], men[1]]:
				thing.free()
			if grave != null:
				grave.free()


## A part of the film: who does what where, and from where it is seen (camera, aim, fov).
func _film(part: String) -> void:
	var grave: BurialEarth = (COMMON if part == "swing" else PIT).instantiate() as BurialEarth
	var pit: GravePit = grave as GravePit
	world_root.add_child(grave)
	var men: Array[CombatActor] = []
	var pair: BurialPair = null
	var dead: WrappedDead = null
	var till: float = 3.4
	var shot: PackedVector3Array = [Vector3(-3.1, 1.7, 1.9), Vector3(0.1, 0.65, 0.0), Vector3(48.0, 0.0, 0.0)]
	var act: StringName = &""
	match part:
		"dig":
			grave.depth = 0.30
			men = [_digger("en_villager_film", pit, &"Dig", 0.0), _digger("en_folk_lad", pit, &"Dig_R", 1.7)]
		"pit":
			grave.depth = 0.64
			till = 3.6
			shot = [Vector3(-2.3, 2.2, -2.1), Vector3(0.15, 0.25, 0.1), Vector3(52.0, 0.0, 0.0)]
			men = [_digger("en_folk_smith", pit, &"Dig_In_Pit", 0.2), _digger("en_folk_oldm", pit, &"Dig_Lean", 1.0)]
			men[1].global_transform = Transform3D(Basis(Vector3.UP, 0.0), Vector3(-0.2, 0.0, 1.85))
		"carry":
			grave.depth = 1.0
			till = 3.3
			act = &"Carry"
			shot = [Vector3(-3.6, 1.45, 0.7), Vector3(0.0, 0.8, 0.0), Vector3(46.0, 0.0, 0.0)]
		"lower":
			grave.depth = 1.0
			till = 11.6
			act = &"Lower"
			shot = [Vector3(-3.3, 2.0, 1.6), Vector3(-0.3, 0.45, 0.0), Vector3(48.0, 0.0, 0.0)]
		"swing":
			grave.depth = 1.0
			(grave as CommonGrave).dead = 7
			till = 5.4
			act = &"Swing"
			shot = [Vector3(4.1, 2.6, 1.9), Vector3(0.6, 0.12, 0.0), Vector3(54.0, 0.0, 0.0)]
			grave.transform = (grave as CommonGrave).swing_from(7).affine_inverse()
	if act == &"Carry":
		grave.position = Vector3(2.6, 0.0, 0.6)
	_open_ground([_turned(grave.transform, grave.cut_rect())])
	if act != &"":
		var ids: Array[String] = ["en_villager_film", "en_folk_smith"]
		if act == &"Swing":
			ids.reverse()
		for end: int in range(2):
			men.append(_man(ids[end], BurialPair.place(act, end as BurialPair.End, Transform3D.IDENTITY)))
			men[end].animator.play(BurialPair.clip_of(act, end as BurialPair.End))
		dead = DEAD.instantiate() as WrappedDead
		world_root.add_child(dead)
		dead.position.y = WrappedDead.RESTS_M
		pair = BurialPair.new()
		world_root.add_child(pair)
		pair.take(men[0], men[1], dead)
	var from: float = arg("from", "0").to_float()
	till = minf(till, arg("till", "99").to_float())
	var mark: float = maxf(men[0].animator.marker_time(men[0].animator.current, &"release"), men[0].animator.marker_time(men[0].animator.current, &"down"))
	var let_go: bool = false
	point_camera(shot[0], shot[1], shot[2].x)
	for i: int in range(ceili(till * FILM_HZ)):
		var t: float = float(i) / FILM_HZ
		if act == &"Carry":                              # from the left to the right, past the open grave
			var frame: Transform3D = Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, -1.5 + t * BurialPair.CARRY_MPS))
			for end: int in range(2):
				men[end].global_transform = BurialPair.place(act, end as BurialPair.End, frame)
		if act != &"" and mark > 0.0 and not let_go and men[0].animator.playhead() >= mark:
			let_go = true
			pair.let_go()
			if act == &"Swing":
				dead.throw(grave.transform * (grave as CommonGrave).landing(7))
			else:
				(grave as GravePit).dead = 1
				dead.visible = false
		if t >= from:
			Engine.time_scale = 0.0
			await _keep("film_%s_%04d.jpg" % [part, i])
			Engine.time_scale = 1.0
		await _run(men, 1.0 / FILM_HZ)
	for thing: Node in men:
		thing.free()
	for thing: Node in [pair, dead, grave] as Array[Node]:
		if thing != null:
			thing.free()


func _digger(id: String, pit: GravePit, clip: StringName, at_s: float) -> CombatActor:
	var who: CombatActor = _man(id, pit.stand(clip))
	who.animator.start_s[clip] = at_s
	who.animator.play(clip)
	who.add_child(SPADE.instantiate())
	return who


## A rectangle on the ground, moved and turned by a quarter.
static func _turned(by: Transform3D, r: Rect2) -> Rect2:
	var a: Vector3 = by * Vector3(r.position.x, 0.0, r.position.y)
	var b: Vector3 = by * Vector3(r.end.x, 0.0, r.end.y)
	return Rect2(a.x, a.z, b.x - a.x, b.z - a.z).abs()


# ------------------------------------------------------------------------------------------------------------ ground, light, camera
func _height(x: float, z: float) -> float:
	return _rise.x * x + _rise.y * z + arg("bumps", "0").to_float() * sin(x * 2.1 + 1.0) * sin(z * 1.7)


## A meadow with holes: every line of its grid runs along a hole's edge or beside it.
func _open_ground(holes: Array[Rect2]) -> void:
	var xs: Array[float] = []
	var zs: Array[float] = []
	for i: int in range(57):
		xs.append((float(i) / 56.0 - 0.5) * WIDE_M)
		zs.append(xs[i])
	for hole: Rect2 in holes:
		if hole.has_area():
			xs.append_array([hole.position.x, hole.end.x])
			zs.append_array([hole.position.y, hole.end.y])
	xs.sort()
	zs.sort()
	var made: SurfaceTool = SurfaceTool.new()
	made.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i: int in range(xs.size() - 1):
		for j: int in range(zs.size() - 1):
			var middle: Vector2 = Vector2(xs[i] + xs[i + 1], zs[j] + zs[j + 1]) * 0.5
			var open: bool = false
			for hole: Rect2 in holes:
				open = open or hole.has_point(middle)
			if open:
				continue
			for k: int in [0, 1, 2, 1, 3, 2]:
				var x: float = xs[i + (k & 1)]
				var z: float = zs[j + (k >> 1)]
				made.add_vertex(Vector3(x, _height(x, z), z))
	made.index()
	made.generate_normals()
	_ground.mesh = made.commit()
	var mat: ShaderMaterial = (load("res://assets/forged/materials/mat_grave_soil.tres") as ShaderMaterial).duplicate() as ShaderMaterial
	for map: String in ["albedo.webp", "normal.webp", "roughness.png", "ao.png"]:
		mat.set_shader_parameter(StringName(map.get_basename() + "_tex"), load("res://assets/forged/textures/tex_forest_floor/" + map))
	mat.set_shader_parameter(&"tint", Color(1.1, 1.15, 0.95))
	_ground.material_override = mat


func _views(base: String) -> void:
	var n: int = 0
	for view: String in arg("views", "35:1.6:3.4:50:-0.3:0").split(","):
		var v: PackedFloat64Array = PackedFloat64Array()
		for q: String in view.split(":"):
			v.append(q.to_float())
		var yaw: float = deg_to_rad(v[0])
		var aim: Vector3 = Vector3(v[5] if v.size() > 5 else 0.0, v[4] if v.size() > 4 else 0.0, v[6] if v.size() > 6 else 0.0)
		var out: float = -1.0 if _look != Transform3D.IDENTITY else 1.0
		point_camera(_look * Vector3(out * sin(yaw) * v[2] + aim.x, v[1], out * cos(yaw) * v[2] + aim.z), _look * aim, v[3] if v.size() > 3 else 50.0)
		await _keep("%s_%d.png" % [base, n])
		n += 1


func _draw(on: bool) -> void:
	RenderingServer.render_loop_enabled = on
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS if on else SubViewport.UPDATE_DISABLED


func _keep(file: String) -> void:
	_draw(true)
	for i: int in range(arg("settle", "3").to_int()):
		await RenderingServer.frame_post_draw
	var image: Image = viewport.get_texture().get_image()
	if file.ends_with(".jpg"):
		image.save_jpg(out_dir.path_join(file), 0.92)
	else:
		image.save_png(out_dir.path_join(file))
	outputs.append(file)
	_draw(false)
