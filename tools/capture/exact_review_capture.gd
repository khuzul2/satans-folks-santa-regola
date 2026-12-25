extends CaptureRunner
## Review pictures and measurements of kills, crushes and punctures (exact cuts on).
## --part=strips: three deaths, side view and player's eyes at 0..2 s. --part=club | marks: wounds by day.
## --part=fork (headless is enough): 120 natural pitchfork blows, writes fork.json.
## --part=rules (headless): what a killing club blow can sever.
## --part=gore --gore=normal|high|extreme: the same four blows, each just after, in flight and 2 s later.
## godot <project> res://tools/capture/exact_review_capture.tscn -- --part=club --out=<dir> --size=640x360
@warning_ignore_start("unsafe_cast", "unsafe_method_access", "unsafe_call_argument", "unsafe_property_access")

const ARENA: String = "res://scenes/arenas/combat_arena.tscn"
const DT: float = 1.0 / 60.0
const SLOT: Dictionary = {"knife": 0, "fork": 1, "club": 2, "axe": 3, "sword": 4, "tknife": 7, "bow": 5, "crossbow": 6}
const TIMES: Array[float] = [0.0, 0.1, 0.2, 0.35, 0.5, 0.75, 1.0, 2.0]

var _arena: CombatArena
var _p: Player
var _spawn: Vector3
var _hit: Dictionary = {}


func _ready() -> void:
	hour = 12.0
	process_mode = Node.PROCESS_MODE_ALWAYS
	super._ready()


func _build_scene() -> void:
	Game.new_game(7)
	_arena = (load(ARENA) as PackedScene).instantiate() as CombatArena
	_arena.spawn_player = false
	var baked: Node = _arena.get_node_or_null("Environment")
	if baked != null and use_env:
		_arena.remove_child(baked)
		baked.free()
	world_root.process_mode = Node.PROCESS_MODE_PAUSABLE
	world_root.add_child(_arena)
	Clock.hold(CombatArena.HOLD, false)
	apply_hour(12.0)
	_p = _arena.spawn()
	_p.set_physics_process(false)
	_spawn = (_arena.get_node("PlayerSpawn") as Marker3D).global_position + Vector3(0.0, 0.05, 6.0)
	_p.global_position = _spawn
	_p.set_look(0.0, -0.1)
	_p.camera.make_current()
	_p.combat.hit_landed.connect(_on_hit)
	BloodFx.ensure(world_root)
	viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	await _frames(10)
	_step(40)


func _on_hit(info: HitInfo, result: HitResult, _point: Vector3) -> void:
	_hit = {"part": result.part, "killed": result.killed, "move": String(info.move_id), "damage": result.damage_dealt}
	var rig: Variant = _p.combat.rig
	var frame: Transform3D = rig.weapon_frame()
	var tines: PackedVector3Array = BladePlane.tines(rig.model, frame)
	if tines.size() > 1:
		var lo: Vector3 = tines[0]
		var hi: Vector3 = tines[0]
		var far: float = 0.0
		for a: Vector3 in tines:
			for b: Vector3 in tines:
				if a.distance_to(b) > far:
					far = a.distance_to(b)
					lo = a
					hi = b
		var d: Vector3 = _p.camera.global_transform.basis.inverse() * (frame.basis * (hi - lo))
		_hit["tine_count"] = tines.size()
		_hit["tine_span_m"] = (frame.basis * (hi - lo)).length()
		_hit["tine_deg_from_level"] = rad_to_deg(atan2(absf(d.y), absf(d.x)))
		var gaps: Array = []
		for t: Vector3 in tines:
			gaps.append((frame.basis * t).length())
		_hit["tine_offsets_m"] = gaps


func _frames(n: int) -> void:
	for i: int in range(n):
		await get_tree().physics_frame


func _step(n: int, held: Array[StringName] = [], pressed: Array[StringName] = []) -> void:
	var none: Array[StringName] = []
	for i: int in range(n):
		Clock.advance(DT)
		Soul.update_effects()
		_p.feed(PlayerCommand.make(Vector2.ZERO, held, pressed if i == 0 else none))
		_p._physics_process(DT)


func _equip(name_: String) -> void:
	_step(150)
	_p.combat.equip_slot(SLOT[name_])
	_step(90)
	print("[CAPTURE] in hand: ", _p.combat.weapon.id if _p.combat.weapon != null else &"nothing")


func _foe(id: StringName, at: Vector3, variant: int = 0) -> CombatActor:
	var foe: CombatActor = YardFights.spawn_one(_arena, id, at, _spawn, variant)
	await _frames(20)
	foe.set_physics_process(false)
	await _frames(2)
	return foe


func _only(foe: CombatActor, parts: Array[Enums.BodyPart]) -> void:
	for z: HitZone in foe.zones:
		z.collision_layer = z.collision_layer if parts.has(z.part) else 0
	await _frames(2)


func _aim(at: Vector3) -> void:
	var to: Vector3 = at - _p.camera.global_position
	_p.set_look(atan2(-to.x, -to.z), atan2(to.y, Vector2(to.x, to.z).length()))
	_step(2)


func _bone(foe: CombatActor, name_: String) -> Vector3:
	var sk: Skeleton3D = foe.skeleton
	return sk.global_transform * sk.get_bone_global_pose(sk.find_bone(name_)).origin


func _target(foe: CombatActor, where: String) -> Vector3:
	match where:
		"head":
			return _bone(foe, "Head") + Vector3.UP * 0.08
		"chest":
			return _bone(foe, "spine_03") + Vector3.UP * 0.02
		"belly":
			return _bone(foe, "spine_01")
		"arm":
			return _bone(foe, "upperarm_r").lerp(_bone(foe, "lowerarm_r"), 0.5)
		"leg":
			return _bone(foe, "thigh_l").lerp(_bone(foe, "calf_l"), 0.5)
	return _bone(foe, "spine_03")


## One blow with the weapon in hand (melee: light or heavy; ranged: one shot). True when it hit; stops on the tick of the blow.
func _attack(foe: CombatActor, heavy: bool) -> bool:
	var had: int = foe.hits_taken
	_p.stamina.value = 100.0
	var attack: Array[StringName] = [InputActions.ATTACK]
	_step(1, attack, attack)
	if heavy:
		_step(34, attack)
	for i: int in range(150):
		if foe.hits_taken > had:
			break
		_step(1)
		await get_tree().physics_frame
		if foe.hits_taken > had:
			break
	await _land(foe)
	var e: ExactBody = foe.get_node_or_null(ExactBody.NAME) as ExactBody
	if e != null:
		e.flush()
	return foe.hits_taken > had


## A fork's holes are read a few ticks after its blow is counted: play them.
func _land(foe: CombatActor) -> void:
	if _p.combat.weapon == null or _p.combat.weapon.id != &"wpn_pitchfork" or foe.hits_taken == 0:
		return
	for i: int in range(6):
		_step(1)
		await get_tree().physics_frame


func _ranged(foe: CombatActor, name_: String) -> bool:
	var had: int = foe.hits_taken
	var attack: Array[StringName] = [InputActions.ATTACK]
	var block: Array[StringName] = [InputActions.ATTACK]
	if name_.contains("crossbow"):
		_step(240)
		_step(1, attack, attack)
		_step(1)
		_step(240)
		_step(1, attack, attack)
	else:
		_step(1, attack, attack)
		_step(70, block)
	_step(1)
	for i: int in range(90):
		await get_tree().physics_frame
		_step(1)
		if foe.hits_taken > had:
			break
	if foe.hits_taken <= had:
		print("[CAPTURE] ranged miss ", name_)
	var e: ExactBody = foe.get_node_or_null(ExactBody.NAME) as ExactBody
	if e != null:
		e.flush()
	return foe.hits_taken > had


func _grab(path: String) -> void:
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	for i: int in range(3):
		await RenderingServer.frame_post_draw
	viewport.get_texture().get_image().save_png(out_dir.path_join(path + ".png"))
	viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED


## The scene's own picture from a second camera (no lamp, no lift).
func _from(at: Vector3, look: Vector3, fov: float, path: String) -> void:
	camera.make_current()
	point_camera(at, look, fov)
	await _grab(path)
	_p.camera.make_current()


func _run_shots() -> void:
	ExactCuts.enabled = true
	DismemberGuard.gore_level = maxi(["normal", "high", "extreme"].find(arg("gore", "normal")), 0) as DismemberGuard.Gore
	ExactCuts.tuning().wait_ticks_max = 100000
	ExactCuts.tuning().dent_late_s = 1000.0          # a software renderer is slow: the dent still counts
	match arg("part", "club"):
		"strips":
			await _strips()
		"club":
			await _club()
		"fork":
			await _fork()
		"weapons":
			await _weapons()
		"rules":
			await _rules()
		"broken":
			await _broken()
		"kills":
			await _kills()
		"heads":
			await _heads()
		"arms":
			await _arms()
		"gore":
			await _gore_levels()


## The player's arms and weapon out of the picture: what a blow left is looked at.
func _hands(shown: bool) -> void:
	for node: Node in _p.find_children("*", "GeometryInstance3D", true, false):
		(node as GeometryInstance3D).visible = shown


func _gore_levels() -> void:
	_light()
	var cases: Array[Array] = [
		["sword", "en_villager", "chest", Enums.BodyPart.TORSO, false, 1.1, false],
		["club", "en_villager", "head", Enums.BodyPart.HEAD, true, 1.0, true],
		["axe", "en_brigand", "arm", Enums.BodyPart.ARM_R, true, 1.05, true],
		["fork", "en_watchman", "belly", Enums.BodyPart.TORSO, false, 1.85, false]]
	var only: PackedStringArray = arg("blows", "sword,club,axe,fork").split(",")
	for n: int in range(cases.size()):
		var c: Array = cases[n]
		var name_: String = c[0]
		if not only.has(name_):
			continue
		var here: Vector3 = _spawn + Vector3(-2.5, 0.0, 0.0)     # one place and one light for all four
		for old: Node in get_tree().get_nodes_in_group(&"gore_sheet"):
			old.queue_free()
		if BloodFx.instance() != null:
			BloodFx.instance().free()
		BloodFx.ensure(world_root)
		await _frames(2)
		_p.global_position = here
		_p.set_look(0.0, -0.1)
		_equip(name_)
		var away: float = c[5]
		var foe: CombatActor = YardFights.spawn_one(_arena, StringName(str(c[1])), here + Vector3(0.0, 0.0, -away), here, 0)
		foe.add_to_group(&"gore_sheet")
		await _frames(20)
		foe.set_physics_process(false)                  # (he faces where the blow comes from)
		await _frames(2)
		await _only(foe, [c[3]] as Array[Enums.BodyPart])
		var kill: bool = c[6]
		foe.health = 1.0 if kill else 10000.0
		var where: String = c[2]
		_aim(_target(foe, where))
		var look: Vector3 = _target(foe, where)
		var heavy: bool = c[4]
		if name_ == "fork":                             # (both hands on the haft: the lantern is away, so the same light is set)
			var lamp: OmniLight3D = OmniLight3D.new()
			lamp.light_color = Color(1.0, 0.66, 0.36)
			lamp.light_energy = 2.4
			lamp.omni_range = 4.0
			world_root.add_child(lamp)
			lamp.global_position = here + Vector3(-0.3, 1.1, -0.45)
		if not await _attack(foe, heavy):
			print("[CAPTURE] FAIL miss ", name_)
			continue
		_step(1)
		viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS     # (drops in the air only move while drawn)
		await _frames(3)
		await _gore_still(here, look + Vector3(0.0, -0.1, 0.0), name_ + "_1")
		viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		await _frames(11)
		await _gore_still(here, look + Vector3(0.0, -0.3, 0.0), name_ + "_2")
		if name_ == "club":
			await _gore_still(here, foe.skeleton.global_transform * foe.skeleton.get_bone_global_pose(
					foe.skeleton.find_bone("neck_01")).origin, name_ + "_5", 24.0)
		await _frames(120)
		for node: Node in BloodFx.instance().find_children("*", "GPUParticles3D", true, false):
			(node as GPUParticles3D).visible = false                   # (they are long gone by now)
		await _gore_still(here, Vector3(here.x, here.y + 0.25, here.z - away), name_ + "_3")
		var close: Vector3 = look
		var e: ExactBody = foe.get_node_or_null(ExactBody.NAME) as ExactBody
		if not kill and e != null and not e.last_posed.is_empty():
			close = foe.skeleton.global_transform * e.last_posed[floori(float(e.last_posed.size()) / 2.0)]
		if kill:                                      # the ground before the fallen
			close = Vector3(here.x, here.y, here.z - away + 0.35)
		await _gore_still(here, close, name_ + "_4", 24.0 if not kill else 40.0)
		var pieces: FleshPieces = FleshPieces.instance()
		if pieces != null and pieces.alive() > 0:                     # one that lies, close
			var near: Vector3 = Vector3.INF
			var want: Vector3 = Vector3(here.x, here.y, here.z - away + 0.6)
			for node: Node in pieces.get_children():
				var piece: MeshInstance3D = node as MeshInstance3D
				if piece.visible and piece.global_position.distance_squared_to(want) < near.distance_squared_to(want):
					near = piece.global_position
			await _gore_still(here, near, name_ + "_6", 18.0)
		for node: Node in BloodFx.instance().find_children("*", "GPUParticles3D", true, false):
			(node as GPUParticles3D).visible = true
		var hurt: String = ""
		if e != null and e.wounds != null:
			for w: ExactWound in e.wounds.wounds():
				hurt += " kind %d at %s" % [w.kind, w.points]
			hurt += " blots %d" % e.wounds.blots()
		print("[CAPTURE] %s %s pieces=%d decals=%d%s" % [name_, _hit, 0 if pieces == null else pieces.thrown,
				BloodFx.instance().decal_count(), hurt])


## The game held, seen from where the blow was struck, without the weapon.
func _gore_still(here: Vector3, look: Vector3, path: String, fov: float = 62.0) -> void:
	get_tree().paused = true
	_hands(false)
	var from: Vector3 = Vector3(here.x + 0.25, here.y + 1.65, here.z + 0.1)
	await _from(from, look, fov, path)
	_hands(true)
	get_tree().paused = false


func _strips() -> void:
	var n: int = 0
	for c: Array in [["club_head", "club", "head", 0.95], ["sword_chest", "sword", "chest", 1.0], ["fork_belly", "fork", "belly", 1.5]]:
		var label: String = c[0]
		if arg("only") != "" and not arg("only").split(",").has(label):
			n += 1
			continue
		var here: Vector3 = _spawn + Vector3(3.0 * float(n), 0.0, 0.0)
		n += 1
		_p.global_position = here
		_p.set_look(0.0, -0.1)
		_equip(c[1])
		var dist: float = c[3]
		var foe: CombatActor = await _foe(&"en_brigand", here + Vector3(0.0, 0.0, -dist))
		var where: String = c[2]
		if where == "head":
			await _only(foe, [Enums.BodyPart.HEAD])
		else:
			await _only(foe, [Enums.BodyPart.TORSO])
		_aim(_target(foe, where))
		foe.health = 1.0
		var ok: bool = await _attack(foe, false)
		foe.set_physics_process(true)
		print("[CAPTURE] ", label, " ", _hit, " dead ", foe.is_dead())
		if not ok:
			fail("miss " + label)
			continue
		get_tree().paused = true
		var mid: Vector3 = here + Vector3(0.0, 0.85, -dist - 0.15)
		var at: int = 0
		for t: float in TIMES:
			var want: int = roundi(t * 60.0)
			if want > at:
				get_tree().paused = false
				while at < want:
					_step(1)
					await get_tree().physics_frame
					at += 1
				get_tree().paused = true
			var tag: String = "%s_t%03d" % [label, roundi(t * 100.0)]
			await _grab("strip_eyes_" + tag)
			await _from(mid + Vector3(2.5, 0.25, 0.0), mid + Vector3(0.0, -0.1, 0.0), 45.0, "strip_side_" + tag)
			print("[CAPTURE] %s pelvis %.2f head %.2f" % [tag, _pb(foe, "pelvis"), _pb(foe, "Head")])
		get_tree().paused = false
		foe.queue_free()
		await _frames(5)


func _pb(foe: CombatActor, name_: String) -> float:
	if foe.ragdoll != null:
		for pb: PhysicalBone3D in foe.ragdoll.bones:
			if pb.get(&"bone_name") == name_:
				return pb.global_position.y
	return -1.0


func _club() -> void:
	var n: int = 0
	_equip("club")
	var bodies: PackedStringArray = arg("bodies", "en_penitent,en_villager,en_brigand").split(",")
	var places: PackedStringArray = arg("where", "chest,head,arm,leg").split(",")
	_light()
	for body_id: String in bodies:
		var id: StringName = StringName(body_id)
		for where: String in places:
			for heavy: bool in [false, true]:
				var here: Vector3 = _spawn + Vector3(2.5 * float(n % 6), 0.0, -3.0 * float(floori(float(n) / 6.0)))
				n += 1
				_p.global_position = here
				_p.set_look(0.0, -0.1)
				_step(50)
				var foe: CombatActor = await _foe(id, here + Vector3(0.0, 0.0, -1.0))
				var parts: Array[Enums.BodyPart] = [Enums.BodyPart.TORSO]
				if where == "head":
					parts = [Enums.BodyPart.HEAD]
				elif where == "arm":
					parts = [Enums.BodyPart.ARM_L, Enums.BodyPart.ARM_R]
				elif where == "leg":
					parts = [Enums.BodyPart.LEG_L, Enums.BodyPart.LEG_R]
				await _only(foe, parts)
				foe.health = 10000.0
				_aim(_target(foe, where))
				var label: String = "club_%s_%s_%s%s" % [String(id).trim_prefix("en_"), where, "heavy" if heavy else "light", arg("night")]
				if not await _attack(foe, heavy):
					print("[CAPTURE] miss ", label)
					foe.queue_free()
					continue
				get_tree().paused = false
				_step(30)
				await _frames(30)
				var e: ExactBody = foe.get_node_or_null(ExactBody.NAME) as ExactBody
				var w: ExactWound = e.last_wound if e != null else null
				print("[CAPTURE] %s %s wound=%s half_w=%.3f depth=%.2f" % [label, _hit, "none" if w == null else str(w.kind), 0.0 if w == null else w.half_width_m, 0.0 if w == null else w.depth])
				_step(60)
				await _frames(60)
				_back_off(foe)
				_aim(_target(foe, where))
				await _grab(label + "_eyes")
				var look: Vector3 = _target(foe, where)
				if w != null and e != null and not e.last_posed.is_empty():
					look = foe.skeleton.global_transform * e.last_posed[0]
				var toward: Vector3 = (_p.camera.global_position - look).normalized()
				_p.visible = false
				await _from(look + toward * 0.55, look, 30.0, label + "_close")
				var turned: Vector3 = toward.rotated(Vector3.UP, 1.15)
				await _from(look + turned * 0.6, look, 40.0, label + "_side")
				_p.visible = true
				foe.queue_free()
				await _frames(3)


## The segment of the skin nearest a rest-space point of the body mesh.
func _segment_at(src: MeshSlicer.Source, rest: Vector3) -> String:
	var best: float = INF
	var seg: int = -1
	for t: int in range(src.tri_seg.size()):
		for k: int in range(3):
			var i: int = src.indices[t * 3 + k]
			var d: float = ExactBody._rest(src, i).distance_squared_to(rest)
			if d < best:
				best = d
				seg = src.tri_seg[t]
	if seg == DismemberRules.TORSO or seg == DismemberRules.PELVIS:
		return "torso"
	if seg == DismemberRules.HEAD:
		return "head"
	if seg == DismemberRules.LEG_UP_L or seg == DismemberRules.LEG_LO_L or seg == DismemberRules.LEG_UP_R or seg == DismemberRules.LEG_LO_R:
		return "leg"
	return "arm"


func _widths(src: MeshSlicer.Source, foe: CombatActor) -> Dictionary:
	var out: Dictionary = {}
	var sk: Skeleton3D = foe.skeleton
	for n: Array in [["chest", "spine_03"], ["belly", "spine_01"]]:
		var y: float = sk.get_bone_global_rest(sk.find_bone(n[1])).origin.y
		var lo: float = INF
		var hi: float = -INF
		for t: int in range(src.tri_seg.size()):
			if src.tri_seg[t] != DismemberRules.TORSO and src.tri_seg[t] != DismemberRules.PELVIS:
				continue
			for k: int in range(3):
				var i: int = src.indices[t * 3 + k]
				if src.colors[i].a < 0.5:
					continue
				var p: Vector3 = ExactBody._rest(src, i)
				if absf(p.y - y) < 0.04:
					lo = minf(lo, p.x)
					hi = maxf(hi, p.x)
		out[n[0]] = hi - lo
	return out


func _fork() -> void:
	_equip("fork")
	var rows: Array = []
	var widths: Dictionary = {}
	var shot_done: int = 0
	for id: StringName in [&"en_brigand", &"en_villager", &"en_watchman", &"en_penitent", &"en_struck"]:
		for where: String in ["chest", "belly"]:
			for variation: Array in [[1.55, 0.0], [1.3, 0.08], [1.8, -0.08]]:
				for move_i: int in range(4):
					var here: Vector3 = _spawn
					_p.global_position = here
					_p.set_look(0.0, -0.1)
					_step(90)
					var dist: float = variation[0]
					var side: float = variation[1]
					var foe: CombatActor = await _foe(id, here + Vector3(0.0, 0.0, -dist))
					foe.health = 10000.0
					_aim(_target(foe, where) + Vector3(side, 0.0, 0.0))
					var want: String = "mv_pitchfork_heavy" if move_i == 3 else "mv_pitchfork_light_%d" % (move_i + 1)
					_hit = {}
					_p.stamina.value = 100.0
					var attack: Array[StringName] = [InputActions.ATTACK]
					var zones: Array[int] = []
					for z: HitZone in foe.zones:
						zones.append(z.collision_layer)
						if move_i == 1 or move_i == 2:
							z.collision_layer = 0
					await _frames(1)
					_step(1, attack, attack)
					if move_i == 3:
						_step(34, attack)
					var presses: int = 0
					var on: bool = false
					var had: int = foe.hits_taken
					for i: int in range(200):
						var press: Array[StringName] = []
						if i % 6 == 2 and presses < (move_i if move_i < 3 else 0):
							press = attack
							presses += 1
						var held: Array[StringName] = []
						_step(1, held, press)
						if not on and _p.combat.move != null and String(_p.combat.move.id) == want:
							on = true
							for k: int in range(foe.zones.size()):
								foe.zones[k].collision_layer = zones[k]
						_p.stamina.value = 100.0
						await get_tree().physics_frame
						if foe.hits_taken > had:
							break
					var row: Dictionary = {"body": String(id), "aim": where, "dist": dist, "side": side, "move": want, "hit": foe.hits_taken > had, "reached_move": on}
					if foe.hits_taken > had:
						await _land(foe)
					var e: ExactBody = foe.get_node_or_null(ExactBody.NAME) as ExactBody
					if e != null:
						row["tines_touching"] = e.tines_touching
						var src: MeshSlicer.Source = MeshSlicer.read(e._body.mesh as ArrayMesh)
						if not widths.has(id):
							widths[id] = _widths(src, foe)
					if foe.hits_taken > had:
						row.merge(_hit)
						var w: ExactWound = e.last_wound if e != null else null
						row["points"] = 0 if w == null else w.points.size()
						var segs: Array = []
						var spacing: Array = []
						if w != null:
							var src2: MeshSlicer.Source = MeshSlicer.read(e._body.mesh as ArrayMesh)
							var ys: Array = []
							var sk: Skeleton3D = foe.skeleton
							for p: Vector3 in w.points:
								ys.append([snappedf(p.y - sk.get_bone_global_rest(sk.find_bone("Head")).origin.y, 0.01), snappedf(p.x, 0.01)])
							row["y_below_head_bone_and_x"] = ys
							for p: Vector3 in w.points:
								segs.append(_segment_at(src2, p))
							for a: int in range(w.points.size()):
								for b: int in range(a + 1, w.points.size()):
									spacing.append(w.points[a].distance_to(w.points[b]))
							row["half_w"] = w.half_width_m
							row["kind"] = w.kind
						row["segments"] = segs
						row["spacing_m"] = spacing
					rows.append(row)
					print("[CAPTURE] fork ", JSON.stringify(row))
					foe.queue_free()
					await _frames(2)
	var f: FileAccess = FileAccess.open(out_dir.path_join("fork.json"), FileAccess.WRITE)
	f.store_string(JSON.stringify({"rows": rows, "torso_width_m": widths}, " "))
	f.close()


func _weapons() -> void:
	var n: int = 0
	if arg("night") != "":
		apply_hour(23.0)
	for c: Array in [["knife", false, "light", 0.9], ["tknife", false, "throw", 2.2], ["bow", false, "shot", 2.5],
			["crossbow", false, "shot", 2.5], ["axe", false, "light", 1.0], ["sword", false, "light", 1.1], ["sword", false, "thrust", 1.1],
			["fork", false, "light", 1.5], ["fork", true, "heavy", 1.5]]:
		if arg("only") != "" and not arg("only").split(",").has(c[0]):
			n += 1
			continue
		var here: Vector3 = _spawn + Vector3(2.5 * float(n % 5), 0.0, -3.0 * float(floori(float(n) / 5.0)))
		n += 1
		_p.global_position = here
		_p.set_look(0.0, -0.1)
		var weapon: String = c[0]
		var move: String = c[2]
		_equip(weapon)
		var dist: float = c[3]
		var foe: CombatActor = await _foe(StringName(arg("body", "en_villager")), here + Vector3(0.0, 0.0, -dist))
		await _only(foe, [Enums.BodyPart.TORSO])
		foe.health = 10000.0
		_aim(_target(foe, "chest"))
		var label: String = "weapon_%s_%s%s" % [weapon, move, arg("tag")]
		var ok: bool = false
		if weapon in ["tknife", "bow", "crossbow"]:
			ok = await _ranged(foe, label)
		elif move == "thrust":
			var attack: Array[StringName] = [InputActions.ATTACK]
			var zones: Array[int] = []
			for z: HitZone in foe.zones:
				zones.append(z.collision_layer)
				z.collision_layer = 0
			await _frames(1)
			_step(1, attack, attack)
			_step(2, [], attack)
			_step(2, [], attack)
			var had: int = foe.hits_taken
			var on: bool = false
			for i: int in range(200):
				_step(1)
				var m: MoveDef = _p.combat.move
				if not on and m != null and m.motion_tags.has(MotionRules.TAG_THRUST):
					on = true
					print("[CAPTURE] thrust move ", m.id)
					for k: int in range(foe.zones.size()):
						foe.zones[k].collision_layer = zones[k]
				await get_tree().physics_frame
				if foe.hits_taken > had:
					ok = true
					var e0: ExactBody = foe.get_node_or_null(ExactBody.NAME) as ExactBody
					if e0 != null:
						e0.flush()
					break
		else:
			ok = await _attack(foe, c[1])
		if not ok:
			print("[CAPTURE] miss ", label)
			foe.queue_free()
			continue
		if weapon == "fork":
			get_tree().paused = true
			await _grab(label + "_contact")
			get_tree().paused = false
			for i: int in range(4):
				_step(1)
				await get_tree().physics_frame
				get_tree().paused = true
				await _grab("%s_contact%d" % [label, i + 1])
				get_tree().paused = false
		_step(30)
		await _frames(90)
		var e: ExactBody = foe.get_node_or_null(ExactBody.NAME) as ExactBody
		var w: ExactWound = e.last_wound if e != null else null
		var length: float = 0.0
		var span: float = 0.0
		if w != null:
			for i: int in range(1, w.points.size()):
				length += w.points[i].distance_to(w.points[i - 1])
			for a: Vector3 in w.points:
				for b: Vector3 in w.points:
					span = maxf(span, a.distance_to(b))
		print("[CAPTURE] %s %s wound=%s points=%d half_w=%.4f depth=%.2f length=%.3f span=%.3f" % [label, _hit, "none" if w == null else str(w.kind),
				0 if w == null else w.points.size(), 0.0 if w == null else w.half_width_m, 0.0 if w == null else w.depth, length, span])
		_aim(_target(foe, "chest"))
		await _grab(label + "_eyes")
		var look: Vector3 = _target(foe, "chest")
		if w != null and not e.last_posed.is_empty():
			look = foe.skeleton.global_transform * e.last_posed[floori(float(e.last_posed.size()) / 2.0)]
		_p.visible = false
		await _from(look + Vector3(0.0, 0.05, 0.55), look, 40.0, label + "_close")
		_p.visible = true
		foe.queue_free()
		await _frames(3)


## Heavy club blows that break a limb (on a living man) and crush a skull (killing): from the eyes and from the side,
## standing and, for the dead, lying.
func _broken() -> void:
	_equip("club")
	var n: int = 0
	if arg("night") != "":
		apply_hour(23.0)
	for c: Array in [["arm", "en_villager", false], ["leg", "en_villager", false], ["arm", "en_penitent", false],
			["head", "en_villager", true], ["arm", "en_brigand", true], ["leg", "en_brigand", true], ["head", "en_brigand", true]]:
		if arg("only") != "" and not arg("only").split(",").has(c[0]):
			continue
		var here: Vector3 = _spawn + Vector3(3.0 * float(n), 0.0, 0.0)
		n += 1
		_p.global_position = here
		_p.set_look(0.0, -0.1)
		_step(50)
		var where: String = c[0]
		var kill: bool = c[2]
		var foe: CombatActor = await _foe(StringName(c[1]), here + Vector3(0.0, 0.0, -1.0))
		var parts: Array[Enums.BodyPart] = [Enums.BodyPart.HEAD]
		if where == "arm":
			parts = [Enums.BodyPart.ARM_L, Enums.BodyPart.ARM_R]
		elif where == "leg":
			parts = [Enums.BodyPart.LEG_L, Enums.BodyPart.LEG_R]
		await _only(foe, parts)
		foe.health = 1.0 if kill else 10000.0
		for p: Enums.BodyPart in parts:
			foe.part_damage[p] = 100.0
		_aim(_target(foe, where))
		var label: String = "%s_%s_%s%s" % ["kill" if kill else "broken", String(c[1]).trim_prefix("en_"), where, arg("night")]
		var from: Vector3 = here + Vector3(0.0, 1.2, -1.0)
		await _from(from + Vector3(0.15, 0.1, 1.7), from + Vector3(0.0, -0.15, 0.0), 45.0, label + "_0front")
		var views: Array[Vector3] = [Vector3(1.5, 0.1, 0.1), Vector3(0.05, 0.15, 1.6)]
		var aimed: Vector3 = _target(foe, where)
		var near_m: float = 0.55 if where == "head" else 1.3
		await _clay(foe, aimed, views, near_m, label + "_clay_before")
		if not await _attack(foe, true):
			print("[CAPTURE] miss ", label)
			foe.queue_free()
			continue
		var e: ExactBody = foe.get_node_or_null(ExactBody.NAME) as ExactBody
		print("[CAPTURE] %s %s dents=%d broken=%d" % [label, _hit, 0 if e == null else e.dents, 0 if e == null else e.broken.size()])
		var drawn: Dictionary = {}
		if e != null:
			for limb: ExactBrokenLimb in e.broken:
				var at: Vector3 = foe.skeleton.get_bone_global_pose(limb.child).origin
				var turned: Vector3 = limb.moved(foe.skeleton.get_bone_global_pose(limb.bone)) * at
				drawn = {"limb": foe.skeleton.get_bone_name(limb.child), "deg": limb.get_meta(&"angle_deg"), "moved_m": at.distance_to(turned),
						"off": turned - at}
			print("[CAPTURE] %s %s" % [label, drawn])
		await _clay(foe, aimed, views, near_m, label + "_clay_hit")
		if kill and e != null and not e.last_posed.is_empty():
			# the struck place before the body falls: from in front and in profile (a dent shows against the sky)
			var hit_at: Vector3 = foe.skeleton.global_transform * e.last_posed[0]
			_p.visible = false
			await _from(hit_at + Vector3(0.12, 0.08, 0.55), hit_at, 32.0, label + "_1hit_front")
			await _from(hit_at + Vector3(0.6, 0.1, 0.05), hit_at, 32.0, label + "_1hit_profile")
			_p.visible = true
		if kill:
			foe.set_physics_process(true)
		_step(20)
		await _frames(20)
		_p.visible = false
		await _from(from + Vector3(0.15, 0.1, 1.7), from + Vector3(0.0, -0.15, 0.0), 45.0, label + "_1after")
		var head: Vector3 = _target(foe, where)
		await _from(head + Vector3(1.3, 0.1, 0.55), head, 40.0, label + "_2side")
		if kill and foe.ragdoll != null:
			_step(100)
			await _frames(100)
			var lie: Vector3 = here + Vector3(0.0, 0.1, -1.2)
			for pb: PhysicalBone3D in foe.ragdoll.bones:
				if pb.get(&"bone_name") == "spine_01":
					lie = pb.global_position
			await _from(lie + Vector3(0.6, 1.9, 1.2), lie, 50.0, label + "_3fallen")
			for pb: PhysicalBone3D in foe.ragdoll.bones:
				var wanted: String = "Head" if where == "head" else ("calf_l" if where == "leg" else "lowerarm_r")
				if pb.get(&"bone_name") == wanted:
					await _from(pb.global_position + Vector3(0.45, 0.6, 0.35), pb.global_position, 40.0, label + "_4near")
		_p.visible = true
		foe.queue_free()
		await _frames(5)


## The body in plain grey clay from the side and from in front, so that the shape alone shows (a dent, a broken limb).
func _clay(foe: CombatActor, at: Vector3, views: Array[Vector3], dist: float, path: String) -> void:
	var clay: StandardMaterial3D = StandardMaterial3D.new()
	clay.albedo_color = Color(0.6, 0.6, 0.6)
	var worn: Array[MeshInstance3D] = []
	var before: Array[Material] = []
	for n: Node in foe.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = n as MeshInstance3D
		worn.append(mi)
		before.append(mi.material_override)
		mi.material_override = clay
	_p.visible = false
	for i: int in range(views.size()):
		await _from(at + views[i].normalized() * dist, at, 32.0, "%s_%d" % [path, i])
	_p.visible = true
	for i: int in range(worn.size()):
		if is_instance_valid(worn[i]):
			worn[i].material_override = before[i]


## Killing and heavy club blows on every part, in Ire and not, exact cuts on and off: what comes off.
func _rules() -> void:
	_equip("club")
	for exact: bool in [true, false]:
		ExactCuts.enabled = exact
		for ire: bool in [false, true]:
			for part: Array in [["head", [Enums.BodyPart.HEAD]], ["arm", [Enums.BodyPart.ARM_L, Enums.BodyPart.ARM_R]],
					["leg", [Enums.BodyPart.LEG_L, Enums.BodyPart.LEG_R]], ["chest", [Enums.BodyPart.TORSO]]]:
				_p.global_position = _spawn
				_p.set_look(0.0, -0.1)
				if ire:
					_p.wounds._set_points(5)
					_p.wounds.note_combat()
					_step(2)
					var cede: Array[StringName] = [InputActions.CEDE]
					_step(30, cede)
					_step(1)
				_step(50)
				var foe: CombatActor = await _foe(&"en_brigand", _spawn + Vector3(0.0, 0.0, -1.0))
				var parts: Array[Enums.BodyPart] = []
				parts.assign(part[1])
				await _only(foe, parts)
				foe.health = 1.0
				foe.part_damage[parts[0]] = 100.0
				foe.part_damage[parts[parts.size() - 1]] = 100.0
				_aim(_target(foe, part[0]))
				_hit = {}
				var ok: bool = await _attack(foe, true)
				await _frames(30)
				var d: Dismemberment = foe.get_node("Dismemberment") as Dismemberment
				var e: ExactBody = foe.get_node_or_null(ExactBody.NAME) as ExactBody
				print("[CAPTURE] rules exact=%s ire=%s(%s) %s hit=%s killed=%s severed_mask=%x parted=%s" % [exact, ire, Soul.is_in_ire(), part[0], ok,
						_hit.get("killed", "-"), d.severed_mask, e != null and e.last_piece != null])
				foe.queue_free()
				await _frames(3)


## Night with the lantern when --night is given.
func _light() -> void:
	if arg("night") != "":
		apply_hour(23.0)
		_p.set_lantern_lit(true)


## The player steps back to fighting distance (--see, metres) from the foe for the picture through his eyes.
func _back_off(foe: CombatActor) -> void:
	var from: Vector3 = _p.global_position
	var away: Vector3 = from - foe.global_position
	away.y = 0.0
	var at: Vector3 = foe.global_position + away.normalized() * arg("see", "1.7").to_float()
	_p.global_position = Vector3(at.x, from.y, at.z)


## A heavy killing blow to --where on --bodies: through the eyes as it lands, and the corpse as it lies (from the eyes and close).
func _kills() -> void:
	_equip("club")
	_light()
	var n: int = 0
	for body_id: String in arg("bodies", "en_villager,en_penitent,en_brigand,en_watchman").split(","):
		for where: String in arg("where", "head,arm,leg").split(","):
			var here: Vector3 = _spawn + Vector3(3.0 * float(n % 4), 0.0, -4.0 * float(floori(float(n) / 4.0)))
			n += 1
			_p.global_position = here
			_p.set_look(0.0, -0.1)
			_step(50)
			var foe: CombatActor = await _foe(StringName(body_id), here + Vector3(0.0, 0.0, -1.0))
			var parts: Array[Enums.BodyPart] = [Enums.BodyPart.HEAD]
			if where == "arm":
				parts = [Enums.BodyPart.ARM_L, Enums.BodyPart.ARM_R]
			elif where == "leg":
				parts = [Enums.BodyPart.LEG_L, Enums.BodyPart.LEG_R]
			await _only(foe, parts)
			foe.health = 1.0
			for p: Enums.BodyPart in parts:
				foe.part_damage[p] = 100.0
			_aim(_target(foe, where))
			var label: String = "kill_%s_%s%s" % [body_id.trim_prefix("en_"), where, arg("night")]
			if not await _attack(foe, true):
				print("[CAPTURE] miss ", label)
				foe.queue_free()
				continue
			var e: ExactBody = foe.get_node_or_null(ExactBody.NAME) as ExactBody
			print("[CAPTURE] %s %s dents=%d broken=%d" % [label, _hit, 0 if e == null else e.dents, 0 if e == null else e.broken.size()])
			_step(5)
			await _frames(5)
			_back_off(foe)
			_aim(_target(foe, where))
			await _grab(label + "_0eyes")
			var hit: Vector3 = _target(foe, where)
			if where == "head":
				hit = _pb_at(foe, "Head", hit) + Vector3.UP * 0.05
			elif where == "arm":
				hit = _pb_at(foe, "lowerarm_r", hit)
			else:
				hit = _pb_at(foe, "calf_l", hit)
			_p.visible = false
			var front: Vector3 = _p.camera.global_position - hit
			front.y = 0.0
			await _from(hit + front.normalized() * (0.6 if where == "head" else 1.0) + Vector3.UP * 0.08, hit, 32.0, label + "_1close")
			_p.visible = true
			foe.set_physics_process(true)
			_step(220)
			await _frames(220)
			var at: Vector3 = _pb_at(foe, "spine_01", here + Vector3(0.0, 0.1, -1.2))
			var part_at: Vector3 = _pb_at(foe, "Head" if where == "head" else ("calf_l" if where == "leg" else "lowerarm_r"), at)
			var stand: Vector3 = part_at - at
			stand.y = 0.0
			# beside the struck end of the body, a step off, looking down at it
			var side: Vector3 = at + Vector3(0.0, 0.0, 1.0) if stand.length() < 0.05 else at.lerp(part_at, 0.5) + stand.normalized().cross(Vector3.UP) * 1.1
			_p.global_position = Vector3(side.x, here.y, side.z)
			_aim(at.lerp(part_at, 0.6))
			await _grab(label + "_2corpse")
			_p.visible = false
			await _from(part_at + Vector3(0.35, 0.75, 0.45), part_at, 40.0, label + "_3near")
			_p.visible = true
			foe.queue_free()
			await _frames(5)


## A killing club blow to the head on --bodies (id or id:variant): the face as it lands from in front, from both front
## quarters and from the eyes, and in grey clay, so that a torn mesh shows.
func _heads() -> void:
	_equip("club")
	_light()
	var n: int = 0
	for entry: String in arg("bodies", "en_brigand,en_brigand:1,en_villager,en_watchman,en_penitent").split(","):
		var parts_of: PackedStringArray = entry.split(":")
		var variant: int = parts_of[1].to_int() if parts_of.size() > 1 else 0
		var here: Vector3 = _spawn + Vector3(3.0 * float(n % 4), 0.0, -4.0 * float(floori(float(n) / 4.0)))
		n += 1
		_p.global_position = here
		_p.set_look(0.0, -0.1)
		_step(150)                                      # the last swing ends
		var foe: CombatActor = await _foe(StringName(parts_of[0]), here + Vector3(0.0, 0.0, -1.0), variant)
		await _only(foe, [Enums.BodyPart.HEAD] as Array[Enums.BodyPart])
		foe.health = 1.0
		_aim(_target(foe, "head"))
		var label: String = "head_%s_%d" % [parts_of[0].trim_prefix("en_"), variant]
		if not await _attack(foe, true):
			print("[CAPTURE] miss ", label)
			foe.queue_free()
			continue
		var e: ExactBody = foe.get_node_or_null(ExactBody.NAME) as ExactBody
		_step(5)
		await _frames(5)
		print("[CAPTURE] %s %s dents=%d" % [label, _hit, 0 if e == null else e.dents])
		get_tree().paused = true                        # he does not fall while the pictures are taken
		_back_off(foe)
		var head: Vector3 = _bone(foe, "Head") + Vector3.UP * 0.07
		_aim(head)
		await _grab(label + "_0eyes")
		var front: Vector3 = _p.camera.global_position - head
		front.y = 0.0
		front = front.normalized()
		_p.visible = false
		var i: int = 1
		for turn: float in [0.0, 0.7, -0.7]:
			await _from(head + front.rotated(Vector3.UP, turn) * 0.55 + Vector3.UP * 0.05, head, 36.0, "%s_%d" % [label, i])
			i += 1
		var views: Array[Vector3] = [front, front.rotated(Vector3.UP, 0.9)]
		await _clay(foe, head, views, 0.55, label + "_clay")
		_p.visible = true
		get_tree().paused = false
		foe.queue_free()
		await _frames(5)


## A killing club blow to the arm on --bodies: the broken forearm from in front, from both front quarters and from the
## eyes, with the body held still just after the blow.
func _arms() -> void:
	_equip("club")
	_light()
	var n: int = 0
	for entry: String in arg("bodies", "en_brigand,en_villager,en_watchman,en_penitent").split(","):
		var here: Vector3 = _spawn + Vector3(3.0 * float(n % 4), 0.0, -4.0 * float(floori(float(n) / 4.0)))
		n += 1
		_p.global_position = here
		_p.set_look(0.0, -0.1)
		_step(150)
		var foe: CombatActor = await _foe(StringName(entry), here + Vector3(0.0, 0.0, -1.0))
		var parts: Array[Enums.BodyPart] = [Enums.BodyPart.ARM_L, Enums.BodyPart.ARM_R]
		await _only(foe, parts)
		foe.health = 1.0
		for p: Enums.BodyPart in parts:
			foe.part_damage[p] = 100.0
		_aim(_target(foe, "arm"))
		var label: String = "arm_%s" % entry.trim_prefix("en_")
		if not await _attack(foe, true):
			print("[CAPTURE] miss ", label)
			foe.queue_free()
			continue
		var e: ExactBody = foe.get_node_or_null(ExactBody.NAME) as ExactBody
		_step(12)
		await _frames(12)
		print("[CAPTURE] %s dents=%d broken=%d" % [label, 0 if e == null else e.dents, 0 if e == null else e.broken.size()])
		if e == null or e.broken.is_empty():
			foe.queue_free()
			continue
		get_tree().paused = true
		_back_off(foe)
		var limb: ExactBrokenLimb = e.broken[0]
		var sk: Skeleton3D = foe.skeleton
		var at: Vector3 = sk.global_transform * (sk.get_bone_global_pose(limb.bone) * limb.point)
		_aim(at)
		await _grab(label + "_0eyes")
		var front: Vector3 = _p.camera.global_position - at
		front.y = 0.0
		front = front.normalized()
		_p.visible = false
		var i: int = 1
		for turn: float in [0.0, 0.8, -0.8]:
			await _from(at + front.rotated(Vector3.UP, turn) * 0.8 + Vector3.UP * 0.1, at, 40.0, "%s_%d" % [label, i])
			i += 1
		_p.visible = true
		get_tree().paused = false
		foe.queue_free()
		await _frames(5)


func _pb_at(foe: CombatActor, name_: String, otherwise: Vector3) -> Vector3:
	if foe.ragdoll != null:
		for pb: PhysicalBone3D in foe.ragdoll.bones:
			if pb.get(&"bone_name") == name_:
				return pb.global_position
	return otherwise
