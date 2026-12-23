extends CaptureRunner
## P3-V: what the player sees of a blow against what hits: a still villager dead ahead, every move and direction. At the tick of contact the
## tip of the drawn weapon (through the first-person projection) and the tip of the hit path (through the world camera) are compared on screen,
## in per cent of its height, and the drawn weapon is tested for lying over the body (the hit zones) then and one tick either side.
## `python tools/gd.py capture hit_vs_drawn --out <dir> [--shots=<move>:<direction>,...] [--weapons=knife,...]`

const DT: float = 1.0 / 60.0
const HEALTH: float = 9999.0
const AIM_DROP_M: float = 0.45
const WEAPONS: Dictionary[String, int] = {"knife": 0, "pitchfork": 1, "club": 2, "handaxe": 3, "sword": 4}
const AXES: Dictionary[String, Vector2] = {"forward": Vector2(0.0, 0.0), "right": Vector2(1.0, 0.0), "left": Vector2(-1.0, 0.0), "back": Vector2(0.0, -1.0)}

var _arena: CombatArena
var _player: Player
var _label: Label


func _ready() -> void:
	size = Vector2i(1280, 720)
	super._ready()


func _build_scene() -> void:
	apply_hour(12.0)
	_arena = (load("res://scenes/arenas/combat_arena.tscn") as PackedScene).instantiate() as CombatArena
	world_root.add_child(_arena)
	var env: Node = _arena.get_node_or_null("Environment")
	if env != null:
		_arena.remove_child(env)
		env.free()
	_player = _arena.player
	_player.set_physics_process(false)
	_player.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_player.camera.make_current()
	var layer: CanvasLayer = CanvasLayer.new()
	viewport.add_child(layer)
	_label = Label.new()
	_label.position = Vector2(16, 12)
	_label.add_theme_font_size_override(&"font_size", 30)
	_label.add_theme_color_override(&"font_outline_color", Color.BLACK)
	_label.add_theme_constant_override(&"outline_size", 8)
	layer.add_child(_label)
	for i: int in range(3):
		await get_tree().physics_frame
	_player.combat.rig.interpolate_bones = false


func _step(n: int) -> void:
	for i: int in range(n):
		_player.feed(PlayerCommand.new())
		_player._physics_process(DT)


## The screen pixel of a world point of the first-person weapon (shaders/inc/viewmodel.gdshaderinc).
func _drawn_px(world: Vector3) -> Vector2:
	var cam: Camera3D = _player.camera
	var vm: Vector4 = _player.combat.rig.viewmodel_params
	var v: Vector3 = cam.get_camera_transform().affine_inverse() * world
	if vm.x > 0.0:
		var f: float = maxf(tan(deg_to_rad(cam.fov) * 0.5) / tan(deg_to_rad(vm.x) * 0.5), 1.0)
		v = Vector3(v.x * f * vm.w, v.y * f * vm.w, v.z - vm.y * (f - 1.0))
	if v.z > -cam.near:
		return Vector2(-1.0e6, -1.0e6)        # behind the near plane: not on the screen
	return cam.unproject_position(cam.get_camera_transform() * v)


func _on_screen(px: Vector2) -> bool:
	return px.x >= 0.0 and px.y >= 0.0 and px.x < size.x and px.y < size.y


func _over_body(px: Vector2) -> bool:
	var cam: Camera3D = _player.camera
	var from: Vector3 = cam.project_ray_origin(px)
	var q: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(from, from + cam.project_ray_normal(px) * 6.0, Layers.HURTBOX)
	q.collide_with_areas = true
	q.collide_with_bodies = false
	q.hit_from_inside = true
	return not _player.get_world_3d().direct_space_state.intersect_ray(q).is_empty()


func _weapon_over_body() -> bool:
	var rig: FpRig = _player.combat.rig
	var frame: Transform3D = rig.weapon_frame()
	for p: Vector3 in rig._surface:
		var px: Vector2 = _drawn_px(frame * p)
		if _on_screen(px) and _over_body(px):
			return true
	return false


## One blow from `dist` metres. With `stop` it ends on the tick of contact (for the picture). Returns the ticks and the index of contact.
func _blow(index: int, axis: Vector2, dist: float, stop: bool) -> Dictionary:
	var v: CombatActor = EnemySpawner.spawn(_arena, &"en_villager", Vector3(0.0, 0.05, -3.0), false, Vector3.ZERO)
	v.set_physics_process(false)
	v.health = HEALTH
	for i: int in range(3):
		await get_tree().physics_frame
	var at: Vector3 = v.global_position
	_player.global_position = Vector3(at.x, 0.05, at.z + dist)
	_player.velocity = Vector3.ZERO
	_player.set_look(0.0, -atan2(_player.camera.global_position.y - (v.chest().y - AIM_DROP_M), maxf(dist, 0.5)))
	_player.combat.cancel()
	_step(45)
	_player.global_position = Vector3(at.x, 0.05, at.z + dist)
	_player.velocity = Vector3.ZERO
	_player.stamina.value = _player.tuning.stamina_max
	_player.stamina.winded_left = 0.0
	_player.request_state(PlayerFsm.Id.ATTACK)
	_player.combat._start_move(index, axis)
	var ticks: Array[Dictionary] = []
	var contact: int = -1
	var guard: int = 0
	while _player.combat.is_busy() and guard < 300:
		_step(1)
		guard += 1
		var rig: FpRig = _player.combat.rig
		var hit_world: Vector3 = rig.hit_frame() * rig._tip
		var hit_px: Vector2 = Vector2(-1.0e6, -1.0e6) if _player.camera.is_position_behind(hit_world) else _player.camera.unproject_position(hit_world)
		ticks.append({"drawn": _drawn_px(rig.weapon_frame() * rig._tip), "hit": hit_px, "over": _weapon_over_body()})
		if contact < 0 and v.health < HEALTH:
			contact = ticks.size() - 1
			if stop:
				break
	return {"ticks": ticks, "contact": contact, "body": v}


func _free_body(v: CombatActor) -> void:
	v.global_position += Vector3(0.0, -50.0, 0.0)
	v.queue_free()
	_rest()
	for i: int in range(2):
		await get_tree().physics_frame


## The blow is run out (or dropped, after a picture): a weapon cannot be changed in the middle of one.
func _rest() -> void:
	_player.combat.cancel()
	_player.request_state(PlayerFsm.Id.FREE)
	_step(20)


func _marker(img: Image, at: Vector2, colour: Color) -> void:
	var p: Vector2i = Vector2i(clampi(int(at.x), 6, img.get_width() - 7), clampi(int(at.y), 6, img.get_height() - 7))
	img.fill_rect(Rect2i(p - Vector2i(6, 6), Vector2i(13, 13)), Color.BLACK)
	img.fill_rect(Rect2i(p - Vector2i(4, 4), Vector2i(9, 9)), colour)


func _run_shots() -> void:
	var shots_wanted: PackedStringArray = arg("shots", "").split(",", false)
	var pictures: Dictionary[String, Image] = {}
	for name: String in arg("weapons", "knife,pitchfork,club,handaxe,sword").split(","):
		_player.combat.equip_slot(WEAPONS[name])
		_step(75)
		assert(_player.combat.weapon.id == StringName("wpn_" + name))
		var reach: float = _player.combat.strike_reach()
		var moves: Array[StringName] = _player.combat.weapon.move_ids
		for index: int in range(moves.size()):
			for direction: String in AXES:
				var id: String = "%s:%s" % [String(moves[index]).trim_prefix("mv_"), direction]
				var done: bool = false
				for dist: float in [(0.75 + reach) * 0.5, 0.75, reach]:
					var run: Dictionary = await _blow(index, AXES[direction], dist, false)
					var c: int = run["contact"]
					var ticks: Array = run["ticks"]
					var body: CombatActor = run["body"]
					await _free_body(body)
					if c < 0:
						continue
					var now: Dictionary = ticks[c]
					var drawn: Vector2 = now["drawn"]
					var hit: Vector2 = now["hit"]
					var over: String = ""
					for k: int in range(c - 1, c + 2):
						over += "-" if k < 0 or k >= ticks.size() else ("y" if ticks[k]["over"] else "n")
					var gap: String = "gap %5.1f %%" % (drawn.distance_to(hit) / size.y * 100.0)
					if not _on_screen(hit) or not _on_screen(drawn):
						gap = "off screen:%s%s" % ["" if _on_screen(drawn) else " drawn", "" if _on_screen(hit) else " hit"]
					print("[HVD] %-22s %-22s weapon over body before/at/after %s  at %.2f m" % [id, gap, over, dist])
					done = true
					if shots_wanted.has(id):
						var shot: Dictionary = await _blow(index, AXES[direction], dist, true)
						var sc: int = shot["contact"]
						var st: Array = shot["ticks"]
						_label.text = "%s  contact   %s" % [id, gap]
						var img: Image = await capture_image(id.replace(":", "_"), 3, false)
						var at_hit: Vector2 = st[sc]["hit"]
						var at_drawn: Vector2 = st[sc]["drawn"]
						_marker(img, at_hit, Color.MAGENTA)
						_marker(img, at_drawn, Color.CYAN)
						pictures[id] = img
						var seen: CombatActor = shot["body"]
						await _free_body(seen)
					break
				if not done:
					print("[HVD] %-22s no contact dead ahead" % id)
	if not shots_wanted.is_empty():
		var rows: int = (shots_wanted.size() + 1) / 2
		var sheet: Image = Image.create_empty(1280, 360 * rows, false, Image.FORMAT_RGB8)
		for i: int in range(shots_wanted.size()):
			if not pictures.has(shots_wanted[i]):
				continue
			var small: Image = pictures[shots_wanted[i]]
			small.convert(Image.FORMAT_RGB8)
			small.resize(640, 360, Image.INTERPOLATE_LANCZOS)
			sheet.blit_rect(small, Rect2i(0, 0, 640, 360), Vector2i((i % 2) * 640, (i / 2) * 360))
		sheet.save_png(out_dir.path_join("contact_sheet.png"))
		print("[CAPTURE] sheet ", out_dir.path_join("contact_sheet.png"))
