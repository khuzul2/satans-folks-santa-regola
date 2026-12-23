class_name AmbushRevealCapture
extends CaptureRunner
## LOOK-8 proof: "The reveal" on one shade (AmbushReveal.trial_setup), from the player's eyes.
##   python tools/gd.py capture ambush_reveal_capture --out <dir> --size=1280x720 [--lantern=1] [--seed=81] [--shots=before,in,hold,long,out,fight]
## before: the darkness down, the shaft not yet lit; in: fading in; hold: full; long: the same through a long lens (fov 20); out: fading out;
## fight: the shade let go, coming. --type=<id> takes the reveal of a shipped ambush (struck, brigands, revived, straw, penitents, mob,
## sisters) as a fresh run meets it, inside its tell, and stops after `long` (or `lift`, asked for by name: the veil half lifted). --set=name:value,.. overrides AmbushTuning numbers for this run (tuning the look, not saved).
## Between shots nothing is drawn (the simulation runs alone); the world is paused while a shot's frames accumulate.

const ARENA: String = "res://scenes/arenas/combat_arena.tscn"
const TIMEOUT_FRAMES: int = 60 * 40
const SETTLE_FRAMES: int = 30
const LONG_FOV: float = 20.0

var _arena: CombatArena
var _p: Player
var _dir: WaveDirector
var _tag: String = "dark"


func _ready() -> void:
	hour = 23.0
	process_mode = Node.PROCESS_MODE_ALWAYS
	super._ready()


func _build_scene() -> void:
	world_root.process_mode = Node.PROCESS_MODE_PAUSABLE
	RenderingServer.render_loop_enabled = false
	var seed_value: int = arg("seed", "81").to_int()
	Game.new_game(seed_value)
	Rng.configure(seed_value, 1)
	_arena = (load(ARENA) as PackedScene).instantiate() as CombatArena
	_arena.hour = hour
	_arena.spawn_player = false
	var baked: Node = _arena.get_node_or_null("Environment")
	if baked != null and use_env:
		_arena.remove_child(baked)
		baked.free()
	world_root.add_child(_arena)
	Settings.subtitles = false
	_p = _arena.spawn()
	_p.global_position = (_arena.get_node("PlayerSpawn") as Marker3D).global_position + Vector3(0.0, 0.05, 0.0)
	_p.set_look(arg("yaw", "0.0").to_float(), 0.02)
	var lit: bool = arg("lantern", "0") == "1"
	YardFights.arm_off_hand(_p, OffHand.Kind.LANTERN)
	_p.set_lantern_lit(lit)
	_tag = "lit" if lit else "dark"
	if arg("type", "") != "":
		_tag += "_" + arg("type", "")
	_p.camera.make_current()
	_override()
	await _frames(20)


func _override() -> void:
	var t: AmbushTuning = AmbushTuning.load_default()
	for pair: String in arg("set", "").split(",", false):
		var kv: PackedStringArray = pair.split(":")
		t.set(kv[0], kv[1].to_float())


func _frames(n: int) -> void:
	for i: int in range(n):
		await get_tree().physics_frame


func _until(cond: Callable) -> bool:
	for i: int in range(TIMEOUT_FRAMES):
		if cond.call():
			return true
		await get_tree().physics_frame
	fail("timeout waiting")
	return false


## The world stands still while the volumetric fog's frames add up.
func _grab(name_: String) -> void:
	if not (arg("shots", "before,in,hold,long,out,fight").split(",") as Array).has(name_.get_slice("_", 1)):
		return
	get_tree().paused = true
	RenderingServer.render_loop_enabled = true
	for i: int in range(arg("settle", str(SETTLE_FRAMES)).to_int()):
		await RenderingServer.frame_post_draw
	var image: Image = viewport.get_texture().get_image()
	var file: String = "%s_%s.png" % [_tag, name_]
	image.save_png(out_dir.path_join(file))
	outputs.append(file)
	print("[CAPTURE] shot ", file, " level=", _dir.reveal.level if _dir.reveal != null else 0.0)
	RenderingServer.render_loop_enabled = false
	get_tree().paused = false


func _run_shots() -> void:
	light.force_state(Enums.Weather.CLEAR, shadow_grade)
	var type_id: StringName = StringName(arg("type", ""))
	_dir = WaveDirector.start(_arena, _p, 1.0, WaveDirector.TYPE_RED_EYES, AmbushReveal.trial_setup) if type_id == &"" \
			else WaveDirector.start(_arena, _p, 1.0, type_id)
	if not await _until(func() -> bool: return _dir.reveal != null):
		return
	var r: AmbushReveal = _dir.reveal
	var figure: CombatActor = r.figure
	var to: Vector3 = figure.global_position - _p.global_position
	var yaw: float = atan2(-to.x, -to.z) + deg_to_rad(arg("off", "8").to_float())      # the figure a little off the middle
	_p.set_look(yaw, 0.04)
	await _frames(2)
	print("[CAPTURE] figure dist=", snappedf(to.length(), 0.1), " pos=", figure.global_position, " light=", r.light.global_position, " hold=", snappedf(r.hold_s, 0.1))
	await _grab("1_before")
	await _until(func() -> bool: return r.level >= 0.4)
	await _grab("2_in")
	await _until(func() -> bool: return r.level >= 0.999)
	await _frames(20)
	await _grab("3_hold")
	var fov: float = _p.camera.fov
	_p.set_look(atan2(-to.x, -to.z), atan2(1.3 - 1.65, Vector2(to.x, to.z).length()))
	await _frames(2)
	_p.camera.fov = LONG_FOV
	await _grab("4_long")
	_p.camera.fov = fov
	_p.set_look(yaw, 0.04)
	if type_id != &"":
		if arg("shots", "").contains("lift"):
			await _until(func() -> bool: return _dir.reveal == null and _dir.darkness != null and _dir.darkness.amount <= 0.5)
			await _grab("5_lift")
		return
	await _until(func() -> bool: return is_instance_valid(r) and r.level < 0.55)
	await _grab("5_out")
	await _until(func() -> bool: return not figure.staged)
	await _until(func() -> bool: return figure.global_position.distance_to(_p.global_position) <= arg("near", "5.0").to_float())
	var near: Vector3 = figure.global_position - _p.global_position
	_p.set_look(atan2(-near.x, -near.z), -0.03)
	await _frames(3)
	print("[CAPTURE] fight: dist=", snappedf(near.length(), 0.1), " eyes=", figure.eyes_lit(), " screen=", _p.camera.unproject_position(figure.chest()),
			" behind=", _p.camera.is_position_behind(figure.chest()), " state=", figure.brain.state_name())
	await _grab("6_fight")


func _write_report() -> void:
	pass
