class_name RiteCircle
extends Node3D
## The circle in the middle of the crossing (studio/craft/plan.md 1): scratched in the small hours and gone at dawn; the things
## of the page laid on it and taken up again; the house named; the chant begun. The candle's flame is what the player reads.
## Only the scratched ring is saved: the things stay in the player's pockets until the rite is done.

const GROUP: StringName = &"rite_circle"
## The day the ring was scratched, plus one (RunState.flags): it is gone when the day turns at 05:00.
const DRAWN_FLAG: StringName = &"rite_circle_day"
## The forged things (tools/forge, studio/craft/plan.md 4). Where one is missing nothing is drawn in its place.
const CIRCLE_SCENE: String = "res://scenes/props/craft/rite_circle.tscn"
const THING_SCENES: Dictionary[StringName, String] = {
	&"ing_mandrake": "res://scenes/props/craft/mandrake_root.tscn",
	&"ing_candle": "res://scenes/props/craft/corpse_candle.tscn",
}
const CANDLE: StringName = &"ing_candle"
const FLAME_SHADER: String = "res://shaders/candle_flame.gdshader"

var player: Player
var rite_id: StringName = Rites.SMALL_HOURS
var laid: Array[StringName] = []                 # in the order they were laid
var house: StringName = &""
var choosing: bool = false                       # the list of houses is up
var chanting: bool = false                       # asked of StateRitual
var run: RiteRun
var flame: RiteRun.Flame = RiteRun.Flame.OUT     # as last shown
var heart: Interactable
var seats: Array[Interactable] = []
var menu: RiteMenu

var _tuning: RiteTuning
var _def: RitualDef
var _ring: Node3D
var _things: Dictionary[StringName, Node3D] = {}
var _card: MeshInstance3D
var _card_material: ShaderMaterial
var _light: OmniLight3D
var _voice: AudioStreamPlayer
var _time_s: float = 0.0
var _blue_left_s: float = 0.0
var _scratching: bool = false


static func current() -> RiteCircle:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	return tree.get_first_node_in_group(GROUP) as RiteCircle


func _enter_tree() -> void:
	add_to_group(GROUP)


func _ready() -> void:
	_tuning = Rites.tuning()
	_def = Content.ritual(rite_id)
	if ResourceLoader.exists(CIRCLE_SCENE):
		_ring = (load(CIRCLE_SCENE) as PackedScene).instantiate() as Node3D
		_ring.visible = false
		add_child(_ring)
	heart = _spot("Heart", _tuning.heart_touch_m, Vector3(0.0, _tuning.heart_touch_y_m, 0.0))
	heart.interacted.connect(_on_heart)
	heart.progress.connect(_on_scratch)
	for i: int in range(_def.lay_order.size()):
		var seat: Interactable = _spot("Seat%d" % (i + 1), _tuning.seat_touch_m, seat_at(i) + Vector3(0.0, _tuning.seat_touch_y_m, 0.0))
		seat.interacted.connect(_on_seat.bind(_def.lay_order[i]))
		seats.append(seat)
	menu = RiteMenu.new()
	menu.name = "RiteMenu"
	menu.chosen.connect(_on_house)
	menu.closed.connect(func() -> void: choosing = false)
	add_child(menu)
	if ResourceLoader.exists(_tuning.chant_stream):
		var song: AudioStreamOggVorbis = load(_tuning.chant_stream) as AudioStreamOggVorbis
		song.loop = true
		_voice = AudioStreamPlayer.new()
		_voice.stream = song
		_voice.bus = &"World"
		_voice.volume_db = -60.0
		add_child(_voice)
	refresh()


## Where the thing of place `i` in the lay order lies, from the circle's middle.
func seat_at(i: int) -> Vector3:
	var mark: Node3D = _ring.get_node_or_null("Seat%d" % (i + 1)) as Node3D if _ring != null else null
	if mark != null:
		return mark.position
	var v: Vector2 = _tuning.seat_offsets[i]
	return Vector3(v.x, 0.0, v.y)


## Where the candle stands (the chanter must not turn from it).
func candle_position() -> Vector3:
	return to_global(seat_at(maxi(_def.lay_order.find(CANDLE), 0)))


func is_drawn() -> bool:
	return Game.state.run.flags.get(DRAWN_FLAG, 0) == Clock.day() + 1


func busy() -> bool:
	return chanting or choosing


func draw_ring() -> void:
	Game.state.run.flags[DRAWN_FLAG] = Clock.day() + 1
	Audio.play_at(_tuning.scratch_cue, global_position)
	refresh()


func lay(item: StringName) -> bool:
	if not is_drawn() or busy() or laid.has(item) or not Game.has_item(item):
		return false
	laid.append(item)
	_blue_left_s = 0.0
	_place_thing(item)
	refresh()
	return true


func take_up(item: StringName) -> void:
	if busy() or not laid.has(item):
		return
	laid.erase(item)
	house = &""
	_remove_thing(item)
	refresh()


## The page's order is complete and in the pockets still.
func all_laid() -> bool:
	return laid.size() == _def.lay_order.size() and Rites.carries(rite_id)


func open_houses() -> void:
	if player == null or not all_laid():
		return
	choosing = true
	if not player.request_state(PlayerFsm.Id.RITUAL):
		choosing = false
		return
	menu.open(Rites.known_homes(), player)


## The chant begins: a wrong order is found out now.
func begin_chant() -> bool:
	if player == null or not all_laid() or busy():
		return false
	var refusal: StringName = Rites.begin_refusal(rite_id)
	if refusal != &"":
		say(refusal)
		return false
	if laid != _def.lay_order:
		spoil(RiteRun.CAUSE_ORDER)
		return false
	run = RiteRun.new(_tuning, _def.chant_s, Rng.stream(Rites.RNG_STREAM), Settings.temptation_single_press)
	chanting = true
	flame = RiteRun.Flame.STEADY
	_blue_left_s = 0.0
	if not player.request_state(PlayerFsm.Id.RITUAL):
		chanting = false
		run = null
		return false
	if Audio.music != null:
		Audio.music.ritual_begin()
	if _voice != null:
		_voice.play()
	refresh()
	return true


## One moment of the chant, from StateRitual.
func show_chant(delta: float, singing: bool, event: RiteRun.Event) -> void:
	flame = run.flame()
	if _voice != null:
		var want: float = _tuning.chant_db if singing else -60.0
		_voice.volume_db = move_toward(_voice.volume_db, want, 60.0 * delta / maxf(_tuning.chant_fade_s, 0.01))
		_voice.stream_paused = not singing and _voice.volume_db <= -59.0
	match event:
		RiteRun.Event.WIND:
			Audio.play_at(_tuning.gust_cue, candle_position())
		RiteRun.Event.BEHIND:
			var back: Vector3 = player.global_transform.basis.z
			var at: Vector3 = player.global_position + Vector3(back.x, 0.0, back.z).normalized() * _tuning.behind_m
			Audio.play_at(_tuning.step_cue, at)
			Audio.play_at(_tuning.whisper_cue, at + Vector3.UP * 1.5)


## The chant is over, well or badly.
func finish_chant() -> void:
	if not chanting:
		return
	chanting = false
	var done: RiteRun = run
	run = null
	if _voice != null:
		_voice.stop()
		_voice.volume_db = -60.0
	if done.outcome == RiteRun.Outcome.DONE:
		var chosen: StringName = house
		house = &""
		Rites.complete(rite_id, chosen, global_position)
		for item: StringName in laid.duplicate():
			if item != CANDLE:
				_remove_thing(item)
		laid.clear()
		flame = RiteRun.Flame.BLUE
		_blue_left_s = _tuning.blue_burn_s
		say(&"RITE_SAY_DONE")
		refresh()
	else:
		spoil(done.cause)


func spoil(cause: StringName) -> void:
	house = &""
	flame = RiteRun.Flame.OUT
	Audio.play_at(_tuning.out_cue, candle_position())
	say(StringName("RITE_SAY_BOTCH_" + String(cause).to_upper()))
	Rites.botch(rite_id, global_position)
	refresh()


func say(key: StringName) -> void:
	Bus.line_said.emit(&"", key)


func refresh() -> void:
	var drawn: bool = is_drawn()
	if not drawn and not _scratching:
		for item: StringName in laid.duplicate():
			_remove_thing(item)
		laid.clear()
		house = &""
	for item: StringName in laid.duplicate():          # sold, or given away
		if not Game.has_item(item):
			laid.erase(item)
			_remove_thing(item)
	if _ring != null:
		_ring.visible = drawn or _scratching
		if drawn:
			_set_drawn(1.0)
	heart.hold_time = 0.0
	if busy():
		heart.enabled = false
	elif not drawn:
		heart.enabled = Rites.knows(rite_id) and Rites.carries(rite_id)
		heart.prompt_key = &"PROMPT_RITE_SCRATCH"
		heart.hold_time = _tuning.scratch_s if Rites.begin_refusal(rite_id) == &"" else 0.0
	else:
		heart.enabled = all_laid()
		heart.prompt_key = &"PROMPT_RITE_HOUSE" if house == &"" else &"PROMPT_RITE_CHANT"
	for i: int in range(seats.size()):
		var item: StringName = _def.lay_order[i]
		var there: bool = laid.has(item)
		seats[i].enabled = drawn and not busy() and (there or Game.has_item(item))
		var thing: String = String(item).trim_prefix("ing_").to_upper()
		seats[i].prompt_key = StringName(("PROMPT_RITE_TAKE_" if there else "PROMPT_RITE_LAY_") + thing)


func _physics_process(_delta: float) -> void:
	if not chanting:
		refresh()


func _process(delta: float) -> void:
	_time_s += delta
	if not chanting and flame == RiteRun.Flame.BLUE:
		_blue_left_s -= delta
		if _blue_left_s <= 0.0 or not is_drawn():
			flame = RiteRun.Flame.OUT
			_remove_thing(CANDLE)
	_burn()


func _spot(node_name: String, radius: float, at: Vector3) -> Interactable:
	var spot: Interactable = Interactable.new()
	spot.name = node_name
	spot.enabled = false
	var shape: CollisionShape3D = CollisionShape3D.new()
	var ball: SphereShape3D = SphereShape3D.new()
	ball.radius = radius
	shape.shape = ball
	spot.add_child(shape)
	add_child(spot)
	spot.position = at
	return spot


func _on_heart(_actor: Node) -> void:
	if not is_drawn():
		_scratching = false
		var why: StringName = Rites.begin_refusal(rite_id)
		if why == &"":
			draw_ring()
		else:
			say(why)
	elif house == &"":
		var refusal: StringName = Rites.begin_refusal(rite_id)
		if refusal == &"":
			open_houses()
		else:
			say(refusal)
	else:
		begin_chant()


func _on_scratch(ratio: float) -> void:
	_scratching = ratio > 0.0 and ratio < 1.0 and not is_drawn()
	if _ring != null and _scratching:
		_ring.visible = true
		_set_drawn(ratio)


func _set_drawn(share: float) -> void:
	var mesh: GeometryInstance3D = _ring.get_node_or_null(^"Ring") as GeometryInstance3D
	if mesh == null:
		return
	var material: ShaderMaterial = mesh.material_override as ShaderMaterial
	if material == null:
		var drawn_mesh: MeshInstance3D = mesh as MeshInstance3D
		material = drawn_mesh.get_active_material(0) as ShaderMaterial if drawn_mesh != null else null
	if material != null:
		material.set_shader_parameter(&"drawn", share)


func _on_seat(_actor: Node, item: StringName) -> void:
	if laid.has(item):
		take_up(item)
	else:
		lay(item)


func _on_house(home: StringName) -> void:
	house = home
	choosing = false


func _place_thing(item: StringName) -> void:
	_remove_thing(item)
	if item == CANDLE:
		flame = RiteRun.Flame.STEADY
	var path: String = THING_SCENES.get(item, "")
	if path.is_empty() or not ResourceLoader.exists(path):
		return
	var thing: Node3D = (load(path) as PackedScene).instantiate() as Node3D
	add_child(thing)
	thing.position = seat_at(_def.lay_order.find(item))
	_things[item] = thing
	if item == CANDLE:
		var wick: Node3D = thing.get_node_or_null(^"Wick") as Node3D
		if wick != null:
			_light_wick(wick)


func _remove_thing(item: StringName) -> void:
	if item == CANDLE:
		_card = null
		_light = null
		if not chanting:
			flame = RiteRun.Flame.OUT
	if _things.has(item):
		_things[item].queue_free()
		_things.erase(item)


func _light_wick(wick: Node3D) -> void:
	_card_material = ShaderMaterial.new()
	_card_material.shader = load(FLAME_SHADER) as Shader
	_card_material.set_shader_parameter(&"card_height", _tuning.flame_size.y)
	_card = MeshInstance3D.new()
	var quad: QuadMesh = QuadMesh.new()
	quad.size = _tuning.flame_size
	_card.mesh = quad
	_card.material_override = _card_material
	_card.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_card.position.y = _tuning.flame_size.y * 0.5
	wick.add_child(_card)
	_light = OmniLight3D.new()
	_light.omni_range = _tuning.flame_range_m
	_light.position.y = _tuning.flame_size.y
	_light.shadow_enabled = false
	wick.add_child(_light)


## The flame leans, gutters, drowns, turns blue: the only gauge there is.
func _burn() -> void:
	if _card == null or not is_instance_valid(_card):
		return
	var lit: bool = flame != RiteRun.Flame.OUT
	_card.visible = lit
	_light.visible = lit
	if not lit:
		return
	var flicker: float = 0.08 * sin(_time_s * 11.0) * sin(_time_s * 4.3)
	var lean: Vector2 = Vector2(flicker * 0.5, 0.0)
	var stretch: float = 1.0 + flicker
	var color: Color = _tuning.flame_color
	var strength: float = run.strength() if run != null else 1.0
	match flame:
		RiteRun.Flame.LEANING:
			lean = Vector2(_tuning.flame_lean_gust, 0.0)
			stretch = _tuning.flame_stretch_gust + flicker
		RiteRun.Flame.GUTTERING:
			stretch = _tuning.flame_stretch_gutter + flicker * 4.0
			strength *= 0.7 + flicker * 2.0
		RiteRun.Flame.BLUE:
			stretch = _tuning.flame_stretch_done + flicker
			color = _tuning.flame_blue
	var blue: bool = flame == RiteRun.Flame.BLUE
	_card_material.set_shader_parameter(&"core_color", color.lightened(0.6) if blue else Color(1.0, 0.86, 0.55))
	_card_material.set_shader_parameter(&"amber_color", color if blue else Color(0.85, 0.45, 0.10))
	_card_material.set_shader_parameter(&"edge_color", color.darkened(0.6) if blue else Color(0.40, 0.12, 0.015))
	_card.set_instance_shader_parameter(&"flame_lean", lean)
	_card.set_instance_shader_parameter(&"flame_stretch", stretch * strength)
	_light.light_color = color
	_light.light_energy = _tuning.flame_energy * stretch * strength
