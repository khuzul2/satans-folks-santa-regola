extends CaptureRunner
## A fight as it is played, filmed from the player's eyes or from above: how the enemies stand round the player and what they strike with (game-design.md 8.6).
## `python tools/gd.py capture fight_film --out <dir> --size=640x360 --fixed-fps=60 --who=en_brigand,en_brigand,en_brigand,en_brigand --secs=14 --view=eye|top|side [--level=1] [--every=4]`

const DT: float = 1.0 / 60.0
const ATTACK: Array[StringName] = [InputActions.ATTACK]
const NONE: Array[StringName] = []
const REACH_M: float = 1.7
const BLOW_EVERY: int = 110          # ticks between the player's own blows

var _arena: CombatArena
var _p: Player
var _foes: Array[CombatActor] = []
var _seen: Dictionary[String, int] = {}


var _look: Vector3 = Vector3.ZERO


func _build_scene() -> void:
	Game.new_game(7)
	Settings.difficulty = arg("level", "1").to_int()
	_arena = (load("res://scenes/arenas/combat_arena.tscn") as PackedScene).instantiate() as CombatArena
	_arena.spawn_player = false
	var baked: Node = _arena.get_node_or_null("Environment")
	if baked != null and use_env:
		_arena.remove_child(baked)
		baked.free()
	world_root.add_child(_arena)
	hour = arg("hour", "12").to_float()
	Clock.hold(CombatArena.HOLD, false)
	Clock.set_hour(hour)
	apply_hour(hour)
	_p = _arena.spawn()
	_p.set_physics_process(false)
	_p.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_p.global_position = (_arena.get_node("PlayerSpawn") as Marker3D).global_position + Vector3(0.0, 0.05, 6.0)
	_p.combat.equip_slot(4)
	_p.camera.make_current()
	BloodFx.ensure(world_root)


func _run_shots() -> void:
	var here: Vector3 = _p.global_position
	var who: PackedStringArray = arg("who", "en_brigand,en_brigand,en_brigand,en_brigand").split(",")
	for i: int in range(who.size()):
		var at: Vector3 = here + Vector3(0.0, 0.0, -6.0).rotated(Vector3.UP, deg_to_rad(-50.0 + 100.0 * float(i) / maxf(float(who.size() - 1), 1.0)))
		_foes.append(EnemySpawner.spawn(_arena, StringName(who[i]), at, true, here))
	var top: bool = arg("view", "eye") == "top"
	var side: bool = arg("view", "eye") == "side"
	if top or side:
		camera.make_current()
	var every: int = arg("every", "4").to_int()
	var frame: int = 0
	for tick: int in range(roundi(arg("secs", "14").to_float() * 60.0)):
		var foe: CombatActor = _nearest()
		var cmd: PlayerCommand = PlayerCommand.new()
		if foe != null:
			var to: Vector3 = foe.global_position - _p.global_position
			var yaw: float = lerp_angle(_p.rotation.y, atan2(-to.x, -to.z), 0.06)
			_p.set_look(yaw, -0.08)
			if tick % BLOW_EVERY == 0 and Vector2(to.x, to.z).length() < REACH_M:
				cmd = PlayerCommand.make(Vector2.ZERO, ATTACK, ATTACK)
		if tick % 30 == 0:
			_p.wounds._set_points(0)
			_p.stamina.value = _p.tuning.stamina_max
		_p.feed(cmd)
		_p._physics_process(DT)
		await get_tree().physics_frame
		for a: CombatActor in _foes:
			if is_instance_valid(a) and a.is_alive() and a.brain.state == Brain.S.WINDUP and a.brain.attack != null and a.brain.state_time < DT * 1.5:
				var key: String = "%s/%s" % [a.archetype.id, a.brain.attack.id]
				_seen[key] = _seen.get(key, 0) + 1
		if top:
			point_camera(_p.global_position + Vector3(0.0, 9.0, 3.5), _p.global_position, 55.0)
		if side and foe != null:
			_look = _look.lerp(foe.global_position, 0.05) if _look != Vector3.ZERO else foe.global_position
			var way: Vector3 = (_look - _p.global_position) * Vector3(1.0, 0.0, 1.0)
			point_camera(_look + way.normalized().rotated(Vector3.UP, deg_to_rad(110.0)) * 3.4 + Vector3(0.0, 1.5, 0.0), _look + Vector3(0.0, 0.95, 0.0), 50.0)
		RenderingServer.render_loop_enabled = tick % every == 0
		if tick % every == 0:
			await RenderingServer.frame_post_draw
			viewport.get_texture().get_image().save_jpg(out_dir.path_join("f_%04d.jpg" % frame), 0.9)
			frame += 1
	print("[CAPTURE] fight_film frames=%d blows=%s" % [frame, str(_seen)])


func _nearest() -> CombatActor:
	var best: CombatActor = null
	for a: CombatActor in _foes:
		if is_instance_valid(a) and a.is_alive() and (best == null or a.global_position.distance_to(_p.global_position) < best.global_position.distance_to(_p.global_position)):
			best = a
	return best
