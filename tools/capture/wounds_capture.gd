extends CaptureRunner
## M2-K proof stills in the combat arena at night through the real Player and the real HUD: the view at each wound tier (sway,
## the HUD's wound mark), blood drops on the ground, the bandage, the Grievous countdown, the Cede prompt, Ire, and an execution
## on a stand-in villager (a frame sequence). `python tools/gd.py capture wounds_capture --out C:\dev\sfsr-review\m2k --size=1280x720`

const DT: float = 1.0 / 60.0
const HUD: String = "res://scenes/ui/hud.tscn"
const SETTLE_S: float = 0.9

var _arena: CombatArena
var _player: Player
var _hud: CanvasLayer


func _ready() -> void:
	size = Vector2i(1280, 720)
	super._ready()


func _build_scene() -> void:
	hour = arg("hour", "23").to_float()
	apply_hour(hour)
	Rng.configure(2026, 1)
	_arena = (load("res://scenes/arenas/combat_arena.tscn") as PackedScene).instantiate() as CombatArena
	_arena.hour = hour
	world_root.add_child(_arena)
	Clock.hold(CombatArena.HOLD, false)
	var env: Node = _arena.get_node_or_null("Environment")
	if env != null:
		_arena.remove_child(env)
		env.free()
	BloodFx.ensure(world_root)
	_player = _arena.player
	_player.set_physics_process(false)
	_player.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_player.camera.make_current()
	_player.camera.near = 0.03
	_player.global_position = (_arena.get_node("PlayerSpawn") as Marker3D).global_position + Vector3(0.0, 0.05, 2.0)
	_player.set_look(0.0, deg_to_rad(-4.0))
	_hud = (load(HUD) as PackedScene).instantiate() as CanvasLayer
	viewport.add_child(_hud)
	for i: int in range(3):
		await get_tree().physics_frame
	_player.combat.equip_slot(4)
	_step(50)


func _step(n: int, cmd: PlayerCommand = null) -> void:
	for i: int in range(n):
		Clock.advance(DT)
		Soul.update_effects()
		_player.feed(cmd if cmd != null else PlayerCommand.new())
		_player._physics_process(DT)


func _settle() -> void:
	await get_tree().create_timer(SETTLE_S).timeout


func _shot(shot_name: String) -> void:
	var img: Image = await capture_image(shot_name, 2, false)
	var path: String = out_dir.path_join(shot_name + ".png")
	if img.save_png(path) != OK:
		fail("could not save " + path)
	else:
		outputs.append(shot_name + ".png")


func _hold(action: StringName, first: bool) -> PlayerCommand:
	var held: Array[StringName] = [action]
	if first:
		return PlayerCommand.make(Vector2.ZERO, held, held)
	return PlayerCommand.make(Vector2.ZERO, held)


func _points(p: int) -> void:
	_player.wounds._set_points(p)
	_player.wounds.note_combat()


func _run_shots() -> void:
	# tiers: the same moment of the sway clock for each, so the lean is comparable
	var tiers: Array[int] = [0, 2, 4, 6, 8]
	var names: Array[String] = ["unhurt", "glancing", "minor", "major", "grievous"]
	for i: int in range(tiers.size()):
		_points(tiers[i])
		Game.state.player.bleed_out_left_s = 45.0 if tiers[i] == 8 else 0.0
		_step(95)
		await _settle()
		await _shot("m2k_%02d_tier_%s" % [i + 1, names[i]])
	# drops on the ground at Major: walk a little, then look down
	_points(6)
	for k: int in range(6):
		_step(150, PlayerCommand.make(Vector2(0.0, -1.0 if k % 2 == 0 else 1.0)))
		_player.wounds.note_combat()
	_player.set_look(0.0, deg_to_rad(-62.0))
	_step(20)
	await _settle()
	await _shot("m2k_06_drops_on_the_ground")
	print("[SHOTS] drips=%d decals=%d" % [_player.wounds.drips_made, BloodFx.instance().decal_count()])
	_player.set_look(0.0, deg_to_rad(-4.0))
	# Grievous: bandage, half way and a Grievous countdown
	_points(8)
	Game.state.player.bleed_out_left_s = 45.0
	Game.state.player.bandage_charge = 1
	Game.state.player.bandage_used_tonight = false
	_step(60)
	await _settle()
	await _shot("m2k_07_grievous_countdown_44s")
	_step(60 * 30)
	await _settle()
	await _shot("m2k_08_grievous_countdown_14s")
	print("[SHOTS] bleed_out_left=%.1f" % Game.state.player.bleed_out_left_s)
	_step(1, _hold(InputActions.BANDAGE, true))
	_step(60 * 6, _hold(InputActions.BANDAGE, false))
	await _settle()
	await _shot("m2k_09_bandaging_60pct")
	_step(60 * 5, _hold(InputActions.BANDAGE, false))
	await _settle()
	await _shot("m2k_10_bandaged_major")
	print("[SHOTS] after bandage points=%d" % Game.state.player.wound_points)
	# the Cede prompt in a losing fight, then Ire
	_player.wounds.apply_true_healing(0)
	_points(6)
	_step(30)
	await _settle()
	await _shot("m2k_11_cede_prompt")
	_step(1, PlayerCommand.make(Vector2.ZERO, [] as Array[StringName], [InputActions.CEDE] as Array[StringName]))
	_step(40)
	await _settle()
	await _shot("m2k_12_ire")
	await _execution()


func _execution() -> void:
	var at: Vector3 = _player.global_position + Vector3(0.0, 0.0, -2.0)
	var victim: StandInActor = StandInActor.spawn(world_root, at, false, true)
	victim.rotation.y = 0.0
	victim.staggered = true
	await get_tree().physics_frame
	await get_tree().physics_frame
	_player.wounds.note_combat()
	_step(4)
	print("[SHOTS] candidate=%s ire=%s" % [str(_player.execution.candidate), str(Soul.is_in_ire())])
	await _settle()
	await _shot("m2k_13_execute_prompt")
	_step(1, PlayerCommand.make(Vector2.ZERO, [] as Array[StringName], [PlayerExecution.ACTION] as Array[StringName]))
	var marks: Array[int] = [5, 12, 14, 12, 4, 6, 10, 18]
	for i: int in range(marks.size()):
		_step(marks[i])
		await _settle_short()
		await _shot("m2k_14_exec_%d" % (i + 1))
	print("[SHOTS] executed=%d dead=%s mask=%x" % [_player.execution.count, str(victim.dead), victim.dismemberment.severed_mask])


func _settle_short() -> void:
	await get_tree().process_frame
	await get_tree().process_frame
