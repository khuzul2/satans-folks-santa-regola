class_name RiteCircle
extends Node3D
## The circle in the middle of the crossing (studio/craft/plan.md 1): scratched in the small hours and gone at dawn; the things
## of the page laid on it and taken up again; the house named; the chant begun. The candle's flame is what the player reads (CorpseCandle);
## the hands that do it all are RiteWork's. Only the scratched ring is saved: the things stay in the player's pockets until the rite is done.

const GROUP: StringName = &"rite_circle"
## The day the ring was scratched, plus one (RunState.flags): it is gone when the day turns at 05:00.
const DRAWN_FLAG: StringName = &"rite_circle_day"
## Which way the scratched ring lies, whole degrees: its marks were made from the side the player came from.
const YAW_FLAG: StringName = &"rite_circle_yaw"
## The forged things (tools/forge, studio/craft/plan.md 4). Where one is missing nothing is drawn in its place.
const CIRCLE_SCENE: String = "res://scenes/props/craft/rite_circle.tscn"
const THING_SCENES: Dictionary[StringName, String] = {
	&"ing_mandrake": "res://scenes/props/craft/mandrake_root.tscn",
	&"ing_candle": "res://scenes/props/craft/corpse_candle.tscn",
}
const CANDLE: StringName = &"ing_candle"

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
var _voice: AudioStreamPlayer
var _blue_left_s: float = 0.0
var _scratching: bool = false
var _share: float = -1.0                         # of the ring that is scratched, as last shown
var _gust: Vector3 = Vector3.ZERO                # where the wind goes, world
var _singing: bool = true
var _by_hand: bool = false                       # what is laid now comes there in the hand, which lights the candle
var _line: BrewLine
var _wait_s: float = 0.0                         # until the next look, with the player far off
var _shelter_said: bool = false
var _pad: bool = false                           # the last thing pressed was on a pad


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
	heart.started.connect(_on_scratch_begun)
	heart.progress.connect(_on_scratch)
	heart.cancelled.connect(_on_scratch_left)
	for i: int in range(_def.lay_order.size()):
		var seat: Interactable = _spot("Seat%d" % (i + 1), _tuning.seat_touch_m, seat_at(i) + Vector3(0.0, _tuning.seat_touch_y_m, 0.0))
		seat.interacted.connect(_on_seat.bind(_def.lay_order[i]))
		seats.append(seat)
	menu = RiteMenu.new()
	menu.name = "RiteMenu"
	menu.chosen.connect(_on_house)
	menu.closed.connect(func() -> void: choosing = false)
	add_child(menu)
	_line = BrewLine.new()
	_line.name = "RiteLine"
	add_child(_line)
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
	Game.state.run.flags[YAW_FLAG] = roundi(rad_to_deg(wrapf(rotation.y, -PI, PI)))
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
	_shelter_said = false
	flame = RiteRun.Flame.STEADY
	_blue_left_s = 0.0
	var candle: CorpseCandle = _candle()
	var work: RiteWork = RiteWork.begin(player, self, RiteWork.Kind.CHANT, candle_position())
	if work == null:
		chanting = false
		run = null
		return false
	work.chant_at(global_transform, _seat_x(), candle)
	_singing = true
	if Audio.music != null:
		Audio.music.ritual_begin()
	if _voice != null:
		_voice.play()
	refresh()
	return true


## One moment of the chant, from StateRitual.
func show_chant(delta: float, singing: bool, event: RiteRun.Event) -> void:
	flame = run.flame()
	_singing = singing
	if _voice != null:
		var want: float = _tuning.chant_db if singing else -60.0
		_voice.volume_db = move_toward(_voice.volume_db, want, 60.0 * delta / maxf(_tuning.chant_fade_s, 0.01))
		_voice.stream_paused = not singing and _voice.volume_db <= -59.0
	match event:
		RiteRun.Event.WIND:
			Audio.play_at(_tuning.gust_cue, candle_position())
			_gust = player.global_basis * Vector3(0.95, 0.0, -0.30)          # from his left, where the free hand is
			if not _shelter_said:
				_shelter_said = true
				_line.say(tr(&"RITE_SHELTER") % KeyNames.of(InputActions.BLOCK, _pad), _tuning.shelter_line_s)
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
	_gust = Vector3.ZERO
	if _voice != null:
		_voice.stop()
		_voice.volume_db = -60.0
	_line.hush()
	if done.outcome == RiteRun.Outcome.STOPPED:
		flame = RiteRun.Flame.STEADY
		if Audio.music != null:
			Audio.music.ritual_hush()
		refresh()
	elif done.outcome == RiteRun.Outcome.DONE:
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
	if drawn and not _scratching:
		var yaw_deg: int = Game.state.run.flags.get(YAW_FLAG, 0)
		rotation.y = deg_to_rad(float(yaw_deg))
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
	var full: bool = busy() or RiteWork.hands_full()
	((heart.get_child(0) as CollisionShape3D).shape as SphereShape3D).radius = _tuning.heart_touch_drawn_m if drawn else _tuning.heart_touch_m
	if full:
		heart.enabled = false
	elif not drawn:
		heart.enabled = Rites.knows(rite_id) and Rites.carries(rite_id)
		heart.prompt_key = &"PROMPT_RITE_SCRATCH"
		heart.hold_time = _tuning.scratch_s if Rites.begin_refusal(rite_id) == &"" else 0.0
	else:
		heart.enabled = all_laid()
		var chant: StringName = &"PROMPT_RITE_CHANT_TOGGLE" if Settings.hold_toggle else &"PROMPT_RITE_CHANT"
		heart.prompt_key = &"PROMPT_RITE_HOUSE" if house == &"" else chant
	for i: int in range(seats.size()):
		var item: StringName = _def.lay_order[i]
		var there: bool = laid.has(item)
		seats[i].enabled = drawn and not full and (there or Game.has_item(item))
		var thing: String = String(item).trim_prefix("ing_").to_upper()
		seats[i].prompt_key = StringName(("PROMPT_RITE_TAKE_" if there else "PROMPT_RITE_LAY_") + thing)


func _physics_process(delta: float) -> void:
	_wait_s -= delta
	if not chanting and (_wait_s <= 0.0 or Rites.player_near(self)):
		_wait_s = _tuning.refresh_far_s
		refresh()


func _input(event: InputEvent) -> void:
	if event is InputEventJoypadButton or (event is InputEventJoypadMotion and absf((event as InputEventJoypadMotion).axis_value) > 0.5):
		_pad = true
	elif event is InputEventKey or event is InputEventMouseButton:
		_pad = false


func _process(delta: float) -> void:
	if not chanting and flame == RiteRun.Flame.BLUE:
		_blue_left_s -= delta
		if _blue_left_s <= 0.0 or not is_drawn():
			flame = RiteRun.Flame.OUT
			_remove_thing(CANDLE)
	_show_flame()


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
		_on_scratch_left()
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


## The hold on the bare ground has begun: he steps into the middle with the stick. The ring begins before him and its marks lie before his feet.
func _on_scratch_begun(actor: Node) -> void:
	var who: Player = actor as Player
	if is_drawn() or who == null or Rites.begin_refusal(rite_id) != &"":
		return
	Rites.begin_hush()
	var work: RiteWork = RiteWork.begin(who, self, RiteWork.Kind.SCRATCH, global_position)
	if work == null:
		return
	var way: Vector3 = global_position - who.global_position
	rotation.y = atan2(way.x, way.z) if Vector2(way.x, way.z).length() > 0.2 else who.rotation.y + PI
	work.scratch_from(global_transform, _seat_x())


func _on_scratch(ratio: float) -> void:
	_scratching = ratio > 0.0 and ratio < 1.0 and not is_drawn()
	if _ring == null or not _scratching:
		return
	_ring.visible = true
	_set_drawn(_drawn_at(ratio))
	var work: RiteWork = RiteWork.current()
	if work != null and work.kind == RiteWork.Kind.SCRATCH:
		if _share > 0.0 and fposmod(ratio * _tuning.scratch_s, _tuning.scratch_sound_every_s) < get_physics_process_delta_time():
			Audio.play_at(_tuning.scratch_cue, work.tip())
		work.drawn = _share
		# what he holds on to is wherever he looks: his eyes go round with the stick
		heart.global_position = player.camera.global_position - player.camera.global_basis.z * _tuning.scratch_heart_m


func _on_scratch_left() -> void:
	_scratching = false
	heart.position = Vector3(0.0, _tuning.heart_touch_y_m, 0.0)
	var work: RiteWork = RiteWork.current()
	if work != null and work.kind == RiteWork.Kind.SCRATCH:
		work.over = true


## The hand steps in, goes round, lifts the stick, makes one mark and the other: so much of the drawing is there at `ratio` of the hold.
func _drawn_at(ratio: float) -> float:
	var way: PackedVector2Array = _tuning.scratch_way
	for i: int in range(1, way.size()):
		if ratio <= way[i].x:
			return lerpf(way[i - 1].y, way[i].y, inverse_lerp(way[i - 1].x, way[i].x, ratio))
	return 1.0


func _seat_x() -> float:
	return absf(seat_at(maxi(_def.lay_order.find(CANDLE), 0)).x)


func _set_drawn(share: float) -> void:
	if share == _share:
		return
	_share = share
	var mesh: GeometryInstance3D = _ring.get_node_or_null(^"Ring") as GeometryInstance3D
	if mesh == null:
		return
	var material: ShaderMaterial = mesh.material_override as ShaderMaterial
	if material == null:
		var drawn_mesh: MeshInstance3D = mesh as MeshInstance3D
		material = drawn_mesh.get_active_material(0) as ShaderMaterial if drawn_mesh != null else null
	if material != null:
		material.set_shader_parameter(&"drawn", share)


## The hand lays the thing down, or takes it up again; what it is worth is so at once.
func _on_seat(_actor: Node, item: StringName) -> void:
	var there: bool = laid.has(item)
	var at: Vector3 = to_global(seat_at(_def.lay_order.find(item)))
	if there:
		var thing: Node3D = _things.get(item)
		var work: RiteWork = RiteWork.begin(player, self, RiteWork.Kind.TAKE_UP, at)
		if work != null and thing != null:
			_things.erase(item)                      # the hand's now
			work.take_away(thing)
		take_up(item)
		return
	_by_hand = true
	var is_laid: bool = lay(item)
	_by_hand = false
	if is_laid and _things.has(item):
		var work: RiteWork = RiteWork.begin(player, self, RiteWork.Kind.LAY, at)
		if work == null:
			if item == CANDLE:
				_candle().light_up(true)
		else:
			work.lay(_things[item], _things[item].global_transform)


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
	thing.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF         # it moves with the hand, frame by frame
	add_child(thing)
	thing.position = seat_at(_def.lay_order.find(item))
	_things[item] = thing
	var candle: CorpseCandle = thing as CorpseCandle
	if candle != null:
		candle.light_energy = _tuning.candle_energy
		candle.light_range_m = _tuning.candle_range_m
		candle.light_lift_m = _tuning.candle_lift_m
		if not _by_hand:
			candle.light_up(true)
	else:
		thing.rotation.y = deg_to_rad(_tuning.root_yaw_deg)


func _remove_thing(item: StringName) -> void:
	if item == CANDLE and not chanting:
		flame = RiteRun.Flame.OUT
	if _things.has(item):
		_things[item].queue_free()
		_things.erase(item)


## The candle that lies in the ring, or null.
func _candle() -> CorpseCandle:
	var thing: Node3D = _things.get(CANDLE)
	return thing as CorpseCandle


## The flame leans, gutters, drowns, turns blue: the only gauge there is.
func _show_flame() -> void:
	var candle: CorpseCandle = _candle()
	if candle == null:
		return
	if flame == RiteRun.Flame.OUT:
		candle.snuff()
		return
	candle.wind = Vector3.ZERO
	candle.gutter = 0.0
	candle.blue = 1.0 if flame == RiteRun.Flame.BLUE else 0.0
	if run == null:
		return
	match flame:
		RiteRun.Flame.LEANING:
			candle.wind = _gust * _tuning.gust_lean
		RiteRun.Flame.GUTTERING:
			candle.gutter = _tuning.gutter_missed
	if flame != RiteRun.Flame.LEANING and RiteWork.current() != null and RiteWork.current().is_cupping():
		candle.wind = _gust * _tuning.cupped_lean
	candle.gutter = clampf(candle.gutter + (1.0 - run.strength()) + (0.0 if _singing else _tuning.gutter_silent), 0.0, 1.0)
