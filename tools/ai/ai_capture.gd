class_name AiCapture
extends CaptureRunner
## Proof of the enemies (M2-07, M2-08). Night in the combat arena; each archetype is filmed from the side in idle, windup,
## attack, stagger and death, then a top-down shot of six enemies shows who engages (red ring = holds a melee token).
## Args: --hour=23 --size=1280x720 --only=wolf,watchman  --top=1 (default 1)
## Run: python tools/gd.py play --background res://tools/ai/ai_capture.tscn -- --out=<abs dir>

const ARENA: String = "res://scenes/arenas/combat_arena.tscn"

var _arena: CombatArena
var _player: Player
var _tree: SceneTree
var _lamp: OmniLight3D
var _marks: Node3D


func _ready() -> void:
	hour = 23.0
	size = Vector2i(1280, 720)
	super._ready()


func _build_scene() -> void:
	_tree = get_tree()
	Game.new_game(7)
	_arena = (load(ARENA) as PackedScene).instantiate() as CombatArena
	_arena.spawn_player = false
	var baked: Node = _arena.get_node_or_null("Environment")
	if baked != null and use_env:
		_arena.remove_child(baked)
		baked.free()
	world_root.add_child(_arena)
	_player = _arena.spawn()
	_player.global_position = Vector3(0.0, 0.05, 0.0)
	_player.set_look(0.0, 0.0)
	_player.feed(PlayerCommand.new())
	_player.set_lantern_lit(false)
	_player.visible = false
	camera.make_current()
	_lamp = OmniLight3D.new()
	_lamp.light_color = Color(1.0, 0.72, 0.42)
	_lamp.light_energy = 3.5
	_lamp.omni_range = 9.0
	world_root.add_child(_lamp)
	_marks = Node3D.new()
	world_root.add_child(_marks)
	BloodFx.ensure(world_root)


func _frames(n: int) -> void:
	for i: int in range(n):
		await _tree.physics_frame


func _clear() -> void:
	for n: Node in _tree.get_nodes_in_group(&"combat_actor"):
		n.queue_free()
	for n: Node in _tree.get_nodes_in_group(&"pickup"):
		n.queue_free()
	await _frames(3)


func _side(a: CombatActor, name_suffix: String, dist: float = 3.6, height: float = 1.2) -> void:
	var mid: Vector3 = (a.global_position + _player.global_position) * 0.5
	var look: Vector3 = Vector3(mid.x, height * 0.8 if a.archetype.brain != ArchetypeDef.BrainKind.WOLF else 0.5, mid.z)
	camera.global_position = Vector3(mid.x - dist, height if a.archetype.brain != ArchetypeDef.BrainKind.WOLF else 0.9, mid.z + 0.8)
	camera.look_at(look, Vector3.UP)
	_lamp.global_position = camera.global_position + Vector3(0.6, 0.8, 0.6)
	print("[AI] shot ", name_suffix, " actor=", a.global_position, " player=", _player.global_position, " cam=", camera.global_position, " state=", a.brain.state_name())
	await save_shot(name_suffix)


func _wait_state(a: CombatActor, s: Brain.S, max_frames: int) -> bool:
	for i: int in range(max_frames):
		if a.brain.state == s:
			return true
		await _frames(1)
	return false


func _kill_blow(a: CombatActor, kind: Enums.MoveKind = Enums.MoveKind.EXECUTION) -> void:
	var info: HitInfo = HitInfo.new()
	info.attacker_id = &"player"
	info.kind = kind
	info.damage = 500.0
	info.stagger = 100.0
	info.point = a.global_position + Vector3(0.0, 1.2, 0.0)
	info.direction = Vector3(0.0, 0.0, 1.0)
	info.tags = Enums.TAG_SLASH
	EnemyHit.land(info, a, _player, a.rules)


func _hit(a: CombatActor, damage: float, stagger: float, part: Enums.BodyPart) -> void:
	var info: HitInfo = HitInfo.new()
	info.attacker_id = &"player"
	info.kind = Enums.MoveKind.HEAVY
	info.damage = damage
	info.stagger = stagger
	info.part = part
	info.point = a.global_position + Vector3(0.0, 1.2, 0.0)
	info.direction = Vector3(0.0, 0.0, 1.0)
	info.tags = Enums.TAG_BLUNT
	EnemyHit.land(info, a, _player, a.rules)


func _run_shots() -> void:
	var only: String = arg("only", "")
	for id: StringName in [&"en_dummy", &"en_villager", &"en_watchman", &"en_wolf"]:
		if only != "" and not String(id).trim_prefix("en_") in only.split(","):
			continue
		await _film(id)
	if arg("top", "1") != "0":
		await _top_down()


func _film(id: StringName) -> void:
	var tag: String = String(id).trim_prefix("en_")
	Game.state.player.wound_points = 0
	await _clear()
	var gap: float = 3.0 if id == &"en_wolf" else (2.0 if id == &"en_villager" else 1.6)
	var a: CombatActor = EnemySpawner.spawn(_arena, id, Vector3(0.0, 0.05, -gap), false, _player.global_position)
	await _frames(30)
	await _side(a, "%s_1_idle" % tag)
	if id != &"en_dummy":
		a.aggro()
		_player.global_position = Vector3(0.0, 0.05, 0.0)
		await _wait_state(a, Brain.S.APPROACH, 60)
		# Hold the arena for one blow: nobody else attacks, so the frames are the actor's alone.
		var got: bool = await _wait_state(a, Brain.S.WINDUP, 360)
		if got:
			await _frames(int(a.brain.plan.windup * 60.0 * 0.8))
			await _side(a, "%s_2_windup" % tag)
			await _wait_state(a, Brain.S.ACTIVE, 90)
			await _frames(2)
			await _side(a, "%s_3_attack" % tag)
		else:
			fail("%s never wound up" % tag)
	else:
		await _frames(5)
		_player.set_lantern_lit(false)
	# Stagger: a heavy blow with poise to spare.
	a.poise = 5.0
	_hit(a, 8.0, 60.0, Enums.BodyPart.TORSO)
	await _frames(14)
	await _side(a, "%s_4_stagger" % tag)
	if id == &"en_watchman" or id == &"en_villager":
		await _frames(80)
		a.part_damage.clear()
		_hit(a, 5.0, 10.0, Enums.BodyPart.ARM_R)
		_hit(a, 40.0, 10.0, Enums.BodyPart.ARM_R)
		await _frames(30)
		await _side(a, "%s_5_disarm" % tag)
		await _frames(60)
	if id == &"en_wolf" or id == &"en_dummy":
		await _frames(60)
	_kill_blow(a)
	await _frames(20)
	await _side(a, "%s_6_death_a" % tag)
	await _frames(90)
	await _side(a, "%s_7_death_b" % tag)


func _top_down() -> void:
	await _clear()
	Game.state.player.wound_points = 0
	_player.global_position = Vector3(0.0, 0.05, 0.0)
	var made: Array[CombatActor] = []
	var plan: Array[StringName] = [&"en_wolf", &"en_wolf", &"en_wolf", &"en_watchman", &"en_villager", &"en_watchman"]
	for i: int in range(plan.size()):
		var ang: float = TAU * float(i) / 6.0 + 0.3
		var a: CombatActor = EnemySpawner.spawn(_arena, plan[i], Vector3(cos(ang), 0.05, sin(ang)) * 7.5, true, _player.global_position)
		made.append(a)
	camera.global_position = Vector3(0.0, 24.0, 0.01)
	camera.rotation = Vector3(-PI * 0.5, 0.0, 0.0)
	camera.fov = 45.0
	_lamp.global_position = Vector3(0.0, 9.0, 0.0)
	_lamp.omni_range = 30.0
	_lamp.light_energy = 8.0
	var coord: AttackCoordinator = AttackCoordinator.of(_player)
	var shot_n: int = 0
	for f: int in range(900):
		await _frames(1)
		if f % 100 == 99 and shot_n < 4:
			_mark_tokens(made, coord)
			shot_n += 1
			await save_shot("top_%d" % shot_n)
	extra_report["peak_melee"] = coord.peak_melee
	print("[AI] top-down peak melee tokens=%d" % coord.peak_melee)


func _mark_tokens(made: Array[CombatActor], coord: AttackCoordinator) -> void:
	for n: Node in _marks.get_children():
		n.queue_free()
	for a: CombatActor in made:
		if not is_instance_valid(a) or not a.is_alive():
			continue
		var ring: MeshInstance3D = MeshInstance3D.new()
		var torus: TorusMesh = TorusMesh.new()
		torus.inner_radius = 0.7
		torus.outer_radius = 0.9
		ring.mesh = torus
		var held: bool = coord.holds(a)
		ring.material_override = CaptureDemo.mat("#E01010" if held else "#3070D0", 0.5)
		ring.position = a.global_position + Vector3(0.0, 2.3, 0.0)
		_marks.add_child(ring)
