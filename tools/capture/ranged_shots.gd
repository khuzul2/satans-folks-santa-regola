extends CaptureRunner
## M2-06 proof in the combat arena at night, through the real Player, rig and IK:
##   strips (first person above, a side view below) of the bow draw and release, the four crossbow crank stages and the
##   shot, the knife throw; stills of arrows, bolts and knives stuck in the posts and the ground; a retrieval.
## `python tools/gd.py capture ranged_shots --out <dir> [--scene=bow|crossbow|knife|night|retrieve|all]`

const DT: float = 1.0 / 60.0
const ATTACK: Array[StringName] = [InputActions.ATTACK]
const BLOCK: Array[StringName] = [InputActions.BLOCK]
const NONE: Array[StringName] = []

var _arena: CombatArena
var _player: Player
var _side: Camera3D
var _step_index: int = 0


func _ready() -> void:
	size = Vector2i(960, 540)
	super._ready()


func _build_scene() -> void:
	hour = arg("hour", "23").to_float()
	apply_hour(hour)
	_arena = (load("res://scenes/arenas/combat_arena.tscn") as PackedScene).instantiate() as CombatArena
	_arena.hour = hour
	world_root.add_child(_arena)
	var env: Node = _arena.get_node_or_null("Environment")
	if env != null:
		_arena.remove_child(env)
		env.free()
	_player = _arena.player
	_player.set_physics_process(false)
	var itr: Node = _player.get_node_or_null("PlayerInteractor")
	if itr != null:
		itr.set_physics_process(false)         # ticked by hand after the player, like the engine order
	_player.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_player.camera.make_current()
	_player.camera.near = 0.03
	_player.global_position = Vector3(0.0, 0.05, 2.0)
	_player.set_look(0.0, deg_to_rad(-4.0))
	_player.feed(PlayerCommand.new())
	_side = Camera3D.new()
	_side.name = "SideCamera"
	_side.fov = 50.0
	_side.near = 0.03
	world_root.add_child(_side)
	for i: int in range(3):
		await get_tree().physics_frame
	_step(40)


func _step(n: int, cmd: PlayerCommand = null) -> void:
	for i: int in range(n):
		_player.feed(cmd if cmd != null else PlayerCommand.new())
		_player._physics_process(DT)
		_tick_interactor()
		_step_index += 1


func _tick_interactor() -> void:
	var itr: PlayerInteractor = _player.get_node_or_null("PlayerInteractor") as PlayerInteractor
	if itr != null:
		itr._physics_process(DT)


func _settle(frames: int) -> void:
	for i: int in range(frames):
		await get_tree().physics_frame


func _equip(slot: int) -> void:
	_player.combat.equip_slot(slot)
	_step(50)


# --- strips -----------------------------------------------------------------------------------------------------

## `cmd_of(i)`: the command of step i. Frames are shot at the steps `at`.
func _strip(strip_name: String, cmd_of: Callable, at: Array[int], views: Array[String]) -> void:
	var tile_w: int = arg("tile", "480").to_int()
	var tile_h: int = int(roundf(float(tile_w) * float(size.y) / float(size.x)))
	var strip: Image = Image.create(tile_w * at.size(), tile_h * views.size(), false, Image.FORMAT_RGBA8)
	var done: int = 0
	for k: int in range(at.size()):
		while done < at[k]:
			var cmd: PlayerCommand = cmd_of.call(done)
			_player.feed(cmd)
			_player._physics_process(DT)
			_tick_interactor()
			done += 1
		for v: int in range(views.size()):
			var img: Image = await _shoot(views[v], "%s_%02d" % [strip_name, k])
			img.convert(Image.FORMAT_RGBA8)
			img.resize(tile_w, tile_h, Image.INTERPOLATE_LANCZOS)
			strip.blit_rect(img, Rect2i(0, 0, tile_w, tile_h), Vector2i(k * tile_w, v * tile_h))
	var path: String = out_dir.path_join(strip_name + ".png")
	if strip.save_png(path) != OK:
		fail("could not save " + path)
	else:
		outputs.append(strip_name + ".png")


func _shoot(view: String, shot_name: String) -> Image:
	var pcam: Camera3D = _player.camera
	if view == "side":
		var basis: Basis = pcam.global_transform.basis
		_side.global_position = pcam.global_position + basis * Vector3(1.0, -0.12, -0.2)
		_side.look_at(pcam.global_position + basis * Vector3(-0.05, -0.22, -0.55), Vector3.UP)
		_side.make_current()
	else:
		pcam.make_current()
	var img: Image = await capture_image(shot_name, 2, false)
	pcam.make_current()
	return img


func _save(shot_name: String, view: String = "fp") -> void:
	var img: Image = await _shoot(view, shot_name)
	if img.save_png(out_dir.path_join(shot_name + ".png")) != OK:
		fail("could not save " + shot_name)
	else:
		outputs.append(shot_name + ".png")


# --- scenarios ----------------------------------------------------------------------------------------------------

func _bow_strip() -> void:
	_equip(5)
	var t: RangedTuning = Projectile.tuning()
	var release: int = roundi((t.bow_nock_s + t.bow_draw_s + 0.35) / DT)
	var cmd_of: Callable = func(i: int) -> PlayerCommand:
		if i == 0:
			return PlayerCommand.make(Vector2.ZERO, ATTACK, ATTACK)
		return PlayerCommand.make(Vector2.ZERO, ATTACK if i < release else NONE)
	var at: Array[int] = [0, 10, 20, 34, 48, 62, 76, 90, release - 2, release + 6, release + 18, release + 40]
	await _strip("m2l_bow_draw_release", cmd_of, at, ["fp", "side"])
	print("[SHOTS] bow shots=%d last_damage=%.1f speed=%.1f" % [_player.ranged.shots_fired, _player.ranged.last_damage, _player.ranged.last_speed])


func _crossbow_strip() -> void:
	_equip(6)
	var t: RangedTuning = Projectile.tuning()
	var wound: int = roundi(t.crank_s / DT) + 4
	var fire_at: int = wound + 40
	var cmd_of: Callable = func(i: int) -> PlayerCommand:
		if i == 0:
			return PlayerCommand.make(Vector2.ZERO, ATTACK, ATTACK)
		if i >= fire_at - 25:
			if i == fire_at:
				return PlayerCommand.make(Vector2.ZERO, [InputActions.ATTACK, InputActions.BLOCK] as Array[StringName],
						[InputActions.ATTACK, InputActions.BLOCK] as Array[StringName])
			return PlayerCommand.make(Vector2.ZERO, BLOCK)
		return PlayerCommand.new()
	var at: Array[int] = [8, 30, 60, 90, 120, 150, wound - 4, wound + 10, fire_at - 6, fire_at + 3, fire_at + 14, fire_at + 40]
	await _strip("m2l_crossbow_crank_and_shot", cmd_of, at, ["fp", "side"])
	print("[SHOTS] crossbow loaded=%s shots=%d" % [str(_player.ranged.loaded), _player.ranged.shots_fired])


func _knife_strip() -> void:
	_equip(7)
	var cmd_of: Callable = func(i: int) -> PlayerCommand:
		if i == 0:
			return PlayerCommand.make(Vector2.ZERO, ATTACK, ATTACK)
		return PlayerCommand.new()
	var at: Array[int] = [0, 3, 6, 9, 11, 13, 16, 20, 26, 32, 40, 52]
	await _strip("m2l_knife_throw", cmd_of, at, ["fp", "side"])
	print("[SHOTS] knife throws=%d" % _player.ranged.shots_fired)


## One shot of the real weapon at what the crosshair is on: look first, then draw or throw, then let the projectile fly.
func _volley_bow(yaw_deg: float, pitch_deg: float) -> void:
	_player.set_look(deg_to_rad(yaw_deg), deg_to_rad(pitch_deg))
	_step(2, PlayerCommand.make(Vector2.ZERO, ATTACK, ATTACK))
	_step(100, PlayerCommand.make(Vector2.ZERO, ATTACK))
	_step(2)
	await _settle(50)
	_step(60)
	var lp: Projectile = _player.ranged.last_projectile
	print("[SHOTS] bow volley shots=%d proj_state=%d pos=%s vel=%s age=%.2f" % [_player.ranged.shots_fired, lp.state if lp != null else -1,
			str(lp.global_position) if lp != null else "-", str(lp.velocity) if lp != null else "-", lp.age_s if lp != null else 0.0])


func _volley_knife(yaw_deg: float, pitch_deg: float) -> void:
	_player.set_look(deg_to_rad(yaw_deg), deg_to_rad(pitch_deg))
	_step(1, PlayerCommand.make(Vector2.ZERO, ATTACK, ATTACK))
	_step(30)
	await _settle(40)
	_step(40)


func _volley_crossbow(yaw_deg: float, pitch_deg: float) -> void:
	_player.set_look(deg_to_rad(yaw_deg), deg_to_rad(pitch_deg))
	_step(1, PlayerCommand.make(Vector2.ZERO, ATTACK, ATTACK))
	_step(roundi(Projectile.tuning().crank_s / DT) + 6)
	_step(1, PlayerCommand.make(Vector2.ZERO, [InputActions.ATTACK, InputActions.BLOCK] as Array[StringName],
			[InputActions.ATTACK, InputActions.BLOCK] as Array[StringName]))
	_step(10)
	await _settle(50)
	_step(60)


func _yaw_to(post_name: String) -> float:
	var post: Node3D = _arena.get_node("Posts/" + post_name) as Node3D
	var d: Vector3 = post.global_position - _player.global_position
	return rad_to_deg(atan2(-d.x, -d.z))


func _night_still() -> void:
	var lamp: OmniLight3D = OmniLight3D.new()
	lamp.light_color = Color(1.0, 0.72, 0.4)
	lamp.light_energy = 2.2
	lamp.omni_range = 16.0
	world_root.add_child(lamp)
	lamp.global_position = Vector3(0.0, 3.0, -2.0)
	_player.global_position = Vector3(0.0, 0.05, 4.0)
	_step(5)
	_equip(5)
	var yaws: Array[String] = ["Post2", "Post3", "Post4"]
	for name: String in yaws:
		await _volley_bow(_yaw_to(name), 0.5)
	_equip(7)
	for name: String in ["Post1", "Post5"]:
		await _volley_knife(_yaw_to(name), 1.0)
	_equip(6)
	await _volley_crossbow(_yaw_to("Post3") + 1.2, -1.0)
	# one into the ground in front of the posts, one into the back wall
	_equip(5)
	await _volley_bow(8.0, -9.0)
	_player.set_look(0.0, deg_to_rad(-3.0))
	_step(3)
	var pool: ProjectilePool = ProjectilePool.find_pool(null)
	print("[SHOTS] stuck=%d records=%d" % [pool.stuck_count() if pool != null else 0, Game.state.world.stuck_projectiles.size()])
	await _save("m2l_night_wide_fp")
	# third person at the posts
	var post: Node3D = _arena.get_node("Posts/Post3") as Node3D
	_side.global_position = post.global_position + Vector3(3.2, 1.7, 5.0)
	_side.look_at(post.global_position + Vector3(0.0, 1.2, 0.0), Vector3.UP)
	_side.fov = 60.0
	_side.make_current()
	var img: Image = await capture_image("m2l_night_posts", 2, false)
	img.save_png(out_dir.path_join("m2l_night_posts.png"))
	outputs.append("m2l_night_posts.png")
	_side.global_position = post.global_position + Vector3(0.9, 1.5, 2.1)
	_side.look_at(post.global_position + Vector3(0.0, 1.35, 0.0), Vector3.UP)
	_side.fov = 55.0
	img = await capture_image("m2l_night_post_close", 2, false)
	img.save_png(out_dir.path_join("m2l_night_post_close.png"))
	outputs.append("m2l_night_post_close.png")
	_side.global_position = Vector3(2.0, 1.2, -2.0)
	_side.look_at(Vector3(0.4, 0.0, -7.0), Vector3.UP)
	_side.fov = 70.0
	img = await capture_image("m2l_night_ground", 2, false)
	img.save_png(out_dir.path_join("m2l_night_ground.png"))
	outputs.append("m2l_night_ground.png")
	_player.camera.make_current()


func _retrieval() -> void:
	# A stuck arrow in a post; pull it out through the real interactor.
	_player.global_position = Vector3(0.0, 0.05, 4.0)
	_step(5)
	_equip(5)
	await _volley_bow(_yaw_to("Post3"), 0.5)
	var pool: ProjectilePool = ProjectilePool.find_pool(null)
	var arrow: Projectile = pool.stuck_list().back() if pool != null and pool.stuck_count() > 0 else null
	if arrow == null:
		fail("the arrow did not stick")
		return
	print("[SHOTS] retrieval arrow at %s" % str(arrow.global_position))
	var shaft: Vector3 = arrow.global_position + arrow.global_basis.z * 0.2
	var side: Vector3 = Vector3(shaft.x, 0.05, shaft.z) + Vector3(0.0, 0.0, 1.0) * 1.0
	_player.global_position = side
	_step(3)
	var to: Vector3 = shaft - _player.camera.global_position
	_player.set_look(atan2(-to.x, -to.z), asin(to.y / to.length()))
	_player.combat.equip_slot(0)
	_step(30)
	_step(3)
	await _settle(3)
	var itr: PlayerInteractor = _player.get_node("PlayerInteractor") as PlayerInteractor
	var f: Interactable = itr.focused()
	print("[SHOTS] retrieval focus=%s prompt=%s arrows_before=%d" % [str(f), String(f.prompt_key) if f != null else "-", _have(&"itm_arrow")])
	await _save("m2l_retrieve_1_before")
	var before: int = _have(&"itm_arrow")
	Projectile.tuning().break_chance = 0.0
	var use: Array[StringName] = [InputActions.INTERACT]
	_step(1, PlayerCommand.make(Vector2.ZERO, use, use))
	_step(roundi(ceilf(arrow.spec.pull_hold_s / DT)) + 3, PlayerCommand.make(Vector2.ZERO, use))
	_step(3)
	await _settle(2)
	print("[SHOTS] retrieval arrows %d -> %d (arrow state %d)" % [before, _have(&"itm_arrow"), arrow.state])
	await _save("m2l_retrieve_2_after")


## P2-A: the crank (progress bar, pose), the aim dot and the ammunition count on the HUD, and a close-range stab of each ranged weapon
## at a post (first person above, side view below).
func _p2a() -> void:
	var hud: Node = (load("res://scenes/ui/hud.tscn") as PackedScene).instantiate()
	world_root.add_child(hud)
	var t: RangedTuning = Projectile.tuning()
	_player.global_position = Vector3(0.0, 0.05, 4.0)
	_step(5)
	_equip(6)
	_step(80)
	var crank_cmd: Callable = func(i: int) -> PlayerCommand:
		if i == 0:
			return PlayerCommand.make(Vector2.ZERO, ATTACK, ATTACK)
		return PlayerCommand.new()
	await _strip("p2a_crank_progress", crank_cmd, [20, 60, 100, 140, 170], ["fp", "side"])
	var rh: RangedHud = hud.get_node("RangedHud") as RangedHud
	print("[SHOTS] crank phase=%d progress=%.2f loaded=%s hud_crank=%s" % [_player.ranged.phase, _player.ranged.crank_progress(), str(_player.ranged.loaded), str(rh.is_crank_showing())])
	_step(40)
	for entry: Array in [["bow", 5], ["crossbow", 6], ["knife", 7]]:
		var label: String = entry[0]
		var slot_of: int = entry[1]
		_equip(slot_of)
		if label == "crossbow" and not _player.ranged.loaded:
			_step(1, PlayerCommand.make(Vector2.ZERO, ATTACK, ATTACK))
			_step(roundi(t.crank_s / DT) + 6)
		_step(40, PlayerCommand.make(Vector2.ZERO, BLOCK))
		await _save("p2a_aim_dot_" + label)
		_step(80)
		await _save("p2a_ammo_hip_" + label)
	var post: Node3D = _arena.get_node("Posts/Post3") as Node3D
	for entry: Array in [["bow", 5], ["crossbow", 6], ["knife", 7]]:
		var label: String = entry[0]
		var slot_of: int = entry[1]
		_player.global_position = post.global_position + Vector3(0.0, 0.05, 1.25)
		_player.set_look(0.0, deg_to_rad(-6.0))
		_equip(slot_of)
		_step(30)
		var stab_cmd: Callable = func(i: int) -> PlayerCommand:
			if i == 0:
				return PlayerCommand.make(Vector2.ZERO, ATTACK, ATTACK)
			return PlayerCommand.new()
		await _strip("p2a_stab_" + label, stab_cmd, [0, 4, 8, 12, 15, 18, 24, 34], ["fp", "side"])
		print("[SHOTS] stab %s stabs=%d hit=%s damage=%.1f shots=%d" % [label, _player.ranged.stabs, str(_player.ranged.last_stab_hit), _player.ranged.last_stab_damage, _player.ranged.shots_fired])
		_step(60)


func _p2a_crank_only() -> void:
	var hud: Node = (load("res://scenes/ui/hud.tscn") as PackedScene).instantiate()
	world_root.add_child(hud)
	_player.global_position = Vector3(0.0, 0.05, 4.0)
	_step(5)
	_equip(6)
	_step(80)
	var crank_cmd: Callable = func(i: int) -> PlayerCommand:
		if i == 0:
			return PlayerCommand.make(Vector2.ZERO, ATTACK, ATTACK)
		return PlayerCommand.new()
	var rg: FpRig = _player.combat.rig
	print("[SHOTS] model_pos=%s scale=%s grip_main=%s grip_off=%s bounds=%s off_local=%s" % [str(rg.model.position), str(rg.model.scale), str(rg.grip_main.position), str(rg.grip_off.position), str(rg._mesh_bounds(rg.model)), str(rg.off_grip_local())])
	var frames: Array[int] = []
	for piece: String in arg("at", "50,95").split(","):
		frames.append(piece.to_int())
	await _strip(arg("name", "p2a_crank_try"), crank_cmd, frames, ["fp", "side"])
	for sd: StringName in [&"l", &"r"]:
		var arm: FpArms.ArmSide = rg.arms.sides[sd]
		print("[SHOTS] crank arm=%s grip_gap=%.3f clamped=%s palm=%s local=%s" % [sd, arm.grip_gap, str(arm.clamped), str(rg.arms.palm_world(sd)), str(rg.anchor.global_transform.affine_inverse() * rg.arms.palm_world(sd))])


## P2-J: six frames across the 3 s crank at normal play framing (one press), each saved whole and a 3x2 sheet of them.
## `--scene=crankfilm --size=1920x1080 --out=<dir> [--prefix=name]`
func _crank_film() -> void:
	var hud: Node = (load("res://scenes/ui/hud.tscn") as PackedScene).instantiate()
	world_root.add_child(hud)
	_player.global_position = Vector3(0.0, 0.05, 4.0)
	_step(5)
	_equip(6)
	_step(80)
	var prefix: String = arg("prefix", "crank")
	var total: int = roundi(Projectile.tuning().crank_s / DT)
	var done: int = 0
	var tiles: Array[Image] = []
	for k: int in range(6):
		var want: int = int(float(total) * (float(k) + 0.5) / 6.0)
		while done < want:
			_player.feed(PlayerCommand.make(Vector2.ZERO, ATTACK, ATTACK) if done == 0 else PlayerCommand.new())
			_player._physics_process(DT)
			_tick_interactor()
			done += 1
		var img: Image = await _shoot("fp", "%s_%d" % [prefix, k])
		img.save_png(out_dir.path_join("%s_%d.png" % [prefix, k]))
		img.convert(Image.FORMAT_RGBA8)
		tiles.append(img)
	var tw: int = size.x / 3
	var th: int = tw * size.y / size.x
	var sheet: Image = Image.create(tw * 3, th * 2, false, Image.FORMAT_RGBA8)
	for k: int in range(tiles.size()):
		var tile: Image = tiles[k].duplicate()
		tile.resize(tw, th, Image.INTERPOLATE_LANCZOS)
		sheet.blit_rect(tile, Rect2i(0, 0, tw, th), Vector2i((k % 3) * tw, (k / 3) * th))
	sheet.save_png(out_dir.path_join(prefix + "_film.png"))
	outputs.append(prefix + "_film.png")
	_step(total - done + 20)
	await _save(prefix + "_carried")
	_step(40, PlayerCommand.make(Vector2.ZERO, BLOCK))
	await _save(prefix + "_aim")


## P2-J: the string hand of the bow at rest, mid draw and full draw: the whole view and a close view of the left hand.
## `--scene=bowhand --size=1920x1080 --out=<dir> --prefix=name`
func _bow_hand() -> void:
	_equip(5)
	var prefix: String = arg("prefix", "bowhand")
	var t: RangedTuning = Projectile.tuning()
	var full: int = roundi((t.bow_nock_s + t.bow_draw_s) / DT)
	var at: Array[int] = [2, full / 2, full + 8]
	var done: int = 0
	var k: int = 0
	for target: int in at:
		while done < target:
			_player.feed(PlayerCommand.make(Vector2.ZERO, ATTACK, ATTACK) if done == 0 else PlayerCommand.make(Vector2.ZERO, ATTACK))
			_player._physics_process(DT)
			_tick_interactor()
			done += 1
		await _save("%s_%d_fp" % [prefix, k])
		var rig: FpRig = _player.combat.rig
		var palm: Vector3 = rig.arms.palm_world(&"l")
		var basis: Basis = _player.camera.global_transform.basis
		var views: Array[Vector3] = [Vector3(0.12, 0.10, 0.22), Vector3(0.28, 0.02, -0.12)]
		for v: int in range(views.size()):
			_side.global_position = palm + basis * views[v]
			_side.look_at(palm, Vector3.UP)
			_side.make_current()
			var hand_name: String = "%s_%d_%s" % [prefix, k, "hand" if v == 0 else "hand2"]
			var img: Image = await capture_image(hand_name, 2, false)
			img.save_png(out_dir.path_join(hand_name + ".png"))
			outputs.append(hand_name + ".png")
		_player.camera.make_current()
		k += 1


func _have(id: StringName) -> int:
	var items: Dictionary[StringName, int] = Game.state.player.items
	return items[id] if items.has(id) else 0


func _run_shots() -> void:
	var which: String = arg("scene", "all")
	if which == "all" or which == "bow":
		await _bow_strip()
	if which == "all" or which == "crossbow":
		await _crossbow_strip()
	if which == "all" or which == "knife":
		await _knife_strip()
	if which == "all" or which == "night":
		await _night_still()
	if which == "all" or which == "retrieve":
		await _retrieval()
	if which == "all" or which == "p2a":
		await _p2a()
	if which == "bowhand":
		await _bow_hand()
	if which == "crankfilm":
		await _crank_film()
	if which == "crank":
		await _p2a_crank_only()
