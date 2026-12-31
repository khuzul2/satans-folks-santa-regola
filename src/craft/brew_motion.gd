class_name BrewMotion
extends RefCounted
## The hands and the things of the bench in motion (studio/craft/plan.md section 4), after Brew's step and clock: what goes into the mortar, the pestle with the
## circles of the player, the mortar emptied into the pan, the breath on the coals, the pouring, the cork. Every thing and both hands go by a Glide: a
## new key is a new way, so that nothing jumps, whatever ends a step. It is told every frame (`tick`); all places are the bench's frame.

const R: StringName = &"r"
const L: StringName = &"l"
const EMPTIES_S: float = 1.45                    # the eye is on the mortar over the pan so long
const STREAM_FROM: float = 0.55                  # the pan is tipped so far when it begins to run
## How long the ways before and after each step's work were made here; they are played in the time CraftTuning gives them.
const INTRO_MADE_S: Dictionary[StringName, float] = {&"grind": 2.45, &"heat": 2.4, &"pour": 1.6}
const OUTRO_MADE_S: Dictionary[StringName, float] = {&"grind": 1.3, &"heat": 0.4, &"pour": 2.6}

var things: BrewThings
var view: BrewViewTuning
var hands: CraftHands
var bench: Node3D
var recipe: RecipeDef
var cue: Callable = Callable()                    # func(id: StringName, at: Vector3)
var eye_shift: Vector3 = Vector3.ZERO             # of the eye and of what it looks at: it follows the work a little
var look_shift: Vector3 = Vector3.ZERO
var reaching: float = 0.0                         # 0..1: the shoulders go over the board after a hand that reaches far
var pushing: float = 0.0                          # -1..1: the weight that goes into the pestle (the shoulders give with it)

var _colour: Color
var _vessel: Node3D
var _closer: Node3D                              # its cork or lid
var _is_pot: bool = false
var _ways: Dictionary[Node3D, Glide] = {}
var _brought: Dictionary[StringName, Node3D] = {}        # hand -> what it brings to the mortar
var _dropped: Dictionary[StringName, bool] = {}
var _index: int = -1
var _stage: int = -1
var _c: float = 0.0                              # seconds in this stage, as it was made
var _rate: float = 1.0                           # ...and how much faster than that it is played
var _time: float = 0.0
var _told: Dictionary[StringName, bool] = {}
var _turn: float = 0.0                           # the pestle's way round, eased towards the circles asked for
var _turn_want: float = 0.0
var _speed: float = 0.0                          # how fast it goes round, 0..1
var _tipped: float = 0.0
var _filled: float = 0.0
var _bed: float = 0.0                            # how much lies in the mortar
var _breath: float = 0.0
var _eye_way: Vector3 = Vector3.ZERO             # eased twice: the head has weight
var _swirl: float = 0.0
var _mortar_back: bool = false


func setup(p_bench: Node3D, p_things: BrewThings, p_hands: CraftHands, p_recipe: RecipeDef) -> void:
	bench = p_bench
	things = p_things
	view = p_things.view
	hands = p_hands
	recipe = p_recipe
	_colour = view.tints.get(recipe.output_id, Color(0.35, 0.3, 0.18))
	_vessel = things.vessel(recipe.output_id)
	_is_pot = view.pot_outputs.has(recipe.output_id)
	_closer = BrewThings.part(_vessel, "Lid" if _is_pot else "Cork")
	things.tint(_colour)
	for thing: Node3D in [things.mortar, things.pestle, things.pan, _vessel, _closer]:
		if thing != null:
			var way: Glide = Glide.new()
			way.place(things.in_bench(thing))
			_ways[thing] = way
	var inputs: Array[StringName] = recipe.inputs.keys()
	if not inputs.is_empty():
		_brought[R] = _ingredient(inputs[0])
		_brought[L] = _ingredient(inputs[1] if inputs.size() > 1 else inputs[0])


func _ingredient(id: StringName) -> Node3D:
	var path: String = view.brought.get(id, "")
	if path.is_empty() or not ResourceLoader.exists(path):
		return null
	var node: Node3D = (load(path) as PackedScene).instantiate() as Node3D
	node.scale = Vector3.ONE * view.brought_scale.get(id, 1.0)
	node.visible = false
	things.add_child(node)
	var cut: Node3D = BrewThings.part(node, "Cut")
	if cut != null:
		cut.visible = false
	node.set_meta(&"size", node.scale.x)
	return node


## Whether hand `side` brings something it pours (a flask), not something it drops.
func _pours(side: StringName) -> bool:
	var node: Node3D = _brought.get(side)
	return node != null and BrewThings.part(node, "Liquid") != null


## The hands come from below the picture.
func enter() -> void:
	hands.place(R, _out_of_sight(R))
	hands.place(L, _out_of_sight(L))


func _out_of_sight(side: StringName) -> Transform3D:
	var out: float = 1.0 if side == R else -1.0
	return bench.global_transform * CraftHands.frame(view.shoulders_at + Vector3(0.20 * out, -0.36, -0.16), Vector3(-0.5 * out, 0.2, -1.0), Vector3(out, 0.6, 0.0))


func tick(delta: float, brew: Brew, stir: float) -> void:
	if brew.index != _index or brew.stage != _stage:
		_index = brew.index
		_stage = brew.stage
		_c = 0.0
		_told.clear()
		_rate = _rate_of(brew)
	_c += delta * _rate
	_time += delta
	_turn_want += stir
	var was: float = _turn
	_turn = lerpf(_turn, _turn_want, 1.0 - exp(-view.pestle_follow * delta))
	_speed = lerpf(_speed, clampf(absf(_turn - was) / maxf(delta, 0.001) / view.pestle_full_speed, 0.0, 1.0), 1.0 - exp(-5.0 * delta))
	pushing = lerpf(pushing, 0.0, 1.0 - exp(-6.0 * delta))
	var step: StringName = brew.step_id()
	match step:
		Brew.GRIND:
			match brew.stage:
				Brew.Stage.INTRO:
					_gather(delta)
				Brew.Stage.WORK:
					_pound(delta, brew)
				Brew.Stage.OUTRO:
					_lay_pestle(delta)
		Brew.HEAT:
			match brew.stage:
				Brew.Stage.INTRO:
					_empty_mortar(delta)
				Brew.Stage.WORK:
					_heat(delta)
				Brew.Stage.OUTRO:
					_reach_vessel(delta)
		Brew.POUR:
			match brew.stage:
				Brew.Stage.INTRO:
					_bring(delta)
				Brew.Stage.WORK:
					_pour(delta, brew)
				Brew.Stage.OUTRO:
					_close(delta)
	_leave_be()
	_looks(delta, brew, step)
	_eye(delta, brew, step)


static func _rate_of(brew: Brew) -> float:
	var step: StringName = brew.step_id()
	match brew.stage:
		Brew.Stage.INTRO:
			return INTRO_MADE_S.get(step, 1.0) / maxf(brew.tuning.intro_of(step), 0.1)
		Brew.Stage.OUTRO:
			return OUTRO_MADE_S.get(step, 1.0) / maxf(brew.tuning.outro_of(step), 0.1)
	return 1.0


## A small turn about a level axis across `way`, as large as `much` radians.
static func _lean_to(way: Vector3, much: float) -> Basis:
	return Basis.IDENTITY if way.length() < 0.00001 or much < 0.00001 else Basis(Vector3(way.z, 0.0, -way.x).normalized(), much)


# --- one way for each thing and hand ------------------------------------------------------------------------------------------------------

## `thing` goes to `want` (bench frame) by the way named `key`.
func _move(delta: float, thing: Node3D, key: StringName, want: Transform3D, seconds: float, lift: float = 0.0) -> Transform3D:
	if thing == null:
		return want
	var at: Transform3D = _ways[thing].follow(delta, key, want, seconds / _rate, Vector3.UP * lift)
	if thing == things.pestle or thing == _closer:
		things.put_part(thing, at)
	else:
		thing.transform = at
	return at


## A pestle or a cork on the board stays there when the thing it belongs to is lifted.
func _leave_be() -> void:
	for own: Node3D in [things.pestle, _closer]:
		if own != null:
			things.put_part(own, _at(own))


func _at(thing: Node3D) -> Transform3D:
	return _ways[thing].at if _ways.has(thing) else Transform3D.IDENTITY


## Hand `side` holds `grip` (bench frame) or goes to it.
func _hand(delta: float, side: StringName, key: StringName, grip: Transform3D, pose: StringName, seconds: float, lift: float = 0.03, elbow: Vector3 = Vector3.ZERO) -> void:
	var pole: Vector3 = elbow if elbow != Vector3.ZERO else view.pole_right
	if side == L:
		pole.x = -pole.x
	hands.take(delta, side, key, bench.global_transform * grip, pose, seconds / _rate, lift, pole, view.pinch_loose_deg if pose == &"pinch" else CraftHands.HOLD_SLACK_DEG)


func _once(what: StringName) -> bool:
	if _told.has(what):
		return false
	_told[what] = true
	return true


func _sound(id: StringName, at: Vector3) -> void:
	if cue.is_valid():
		cue.call(id, at)


## A hand that has nothing to do lies on the board, breathing with the body.
func _rest(delta: float, side: StringName, seconds: float = 0.5) -> void:
	var out: float = 1.0 if side == R else -1.0
	var at: Vector3 = view.idle_hand_at if side == R else view.rest_hand_at
	at += Vector3(0.0, 0.0012 * sin(_time * 1.6 + out), 0.0)
	_hand(delta, side, &"rest", CraftHands.frame(at, Vector3(-0.75 * out, 0.12, -0.65), Vector3(0.15 * out, 1.0, 0.15)), &"relaxed", seconds)


# --- the holds -------------------------------------------------------------------------------------------------------------------------

func _pestle_grip() -> Transform3D:
	var pestle: Transform3D = _at(things.pestle)
	var mark: Node3D = BrewThings.part(things.pestle, "Grip")
	var up: Vector3 = pestle.basis.y
	# the fist sits on it as it does on one that stands: it turns with it
	var lean: Basis = Basis(Quaternion(Vector3.UP, up.normalized())) if up.dot(Vector3.UP) > -0.99 else Basis.IDENTITY
	return CraftHands.frame(pestle * (mark.position if mark != null else Vector3(0.0, 0.118, 0.0)), up, lean * view.pestle_back)


## The other hand steadies the mortar, `side` R its right wall.
func _mortar_grip(side: StringName, yaw_deg: float = 0.0) -> Transform3D:
	var out: float = 1.0 if side == R else -1.0
	var own: Transform3D = Transform3D(Basis(Vector3(0.0, 0.0, -out), Vector3.UP, Vector3(out, 0.0, 0.0)), Vector3(0.0738 * out, 0.08, 0.0))
	return _at(things.mortar) * Transform3D(Basis(Vector3.UP, deg_to_rad(yaw_deg) * -out), Vector3.ZERO) * own


func _pan_grip() -> Transform3D:
	var mark: Node3D = BrewThings.part(things.pan, "Handle")
	return _at(things.pan) * (mark.transform if mark != null else Transform3D.IDENTITY)


func _vessel_grip(side: StringName = L) -> Transform3D:
	var out: float = 1.0 if side == R else -1.0
	if _is_pot:
		return _at(_vessel) * Transform3D(Basis(Vector3(0.0, 0.0, -out), Vector3.UP, Vector3(out, 0.0, 0.0)), Vector3(view.pot_radius * out, 0.030, 0.0))
	return _at(_vessel) * CraftHands.frame(view.vial_grip_at, Vector3.UP, Vector3(out, 0.0, 0.35))


func _vessel_pose() -> StringName:
	return &"mortar_hold" if _is_pot else &"vial_hold"


func _pinch(at: Vector3, side: StringName) -> Transform3D:
	var out: float = 1.0 if side == R else -1.0
	return CraftHands.frame(at, Vector3(-0.2 * out, 1.0, -0.1), Vector3(0.8 * out, 0.5, 0.6))


# --- grinding --------------------------------------------------------------------------------------------------------------------------

func _bowl() -> Vector3:
	return _at(things.mortar).origin + Vector3(0.0, 0.043, 0.0)


## The herb in one hand, the wax or the honey in the other: over the bowl, into it, and the hands take mortar and pestle.
func _gather(delta: float) -> void:
	_move(delta, things.mortar, &"work", Transform3D(Basis.IDENTITY, view.mortar_at), 0.6)
	_move(delta, things.pan, &"seat", _seated(), 0.5)
	var leaning: Transform3D = _at(things.mortar) * things.rest_of(things.pestle)
	_drop_in(delta, R, 0.0)
	_drop_in(delta, L, 0.38)
	if _c > 1.18:
		_hand(delta, R, &"pestle", _pestle_grip(), &"pestle", 0.5, 0.02)
	if _c > 1.72:
		_move(delta, things.pestle, &"stand", _standing(_bowl(), Vector3.ZERO, 0.0), 0.5, 0.006)
	else:
		_move(delta, things.pestle, &"lean", leaning, 0.4)
	if _c > (2.0 if _pours(L) else 1.62):
		_hand(delta, L, &"mortar", _mortar_grip(L, view.mortar_hold_yaw_deg), &"mortar_hold", 0.5, 0.02)


## Hand `side` brings its thing over the bowl from `from` seconds on and lets it go.
func _drop_in(delta: float, side: StringName, from: float) -> void:
	var out: float = 1.0 if side == R else -1.0
	var thing: Node3D = _brought.get(side)
	var bowl: Vector3 = _bowl()
	var c: float = _c - from
	if c < 0.0 or (side == R and _c > 1.18):
		_fall(delta, side, c)
		return
	if _pours(side):
		_pour_in(delta, side, c, bowl, thing)
		return
	if c < 0.78:
		_hand(delta, side, &"over", _pinch(bowl + Vector3(0.030 * out, 0.165, 0.005), side), &"pinch", 0.74, 0.05)
	elif c < 1.02:
		_hand(delta, side, &"in", _pinch(bowl + Vector3(0.016 * out, 0.095, 0.0), side), &"pinch", 0.24, 0.0)
	elif _c < 1.62:
		# the fingers rub what sticks to them off over the bowl
		var rub: Vector3 = Vector3(0.0035 * sin(_c * 34.0), 0.0025 * sin(_c * 29.0), 0.0)
		_hand(delta, side, &"rub", _pinch(bowl + Vector3(0.024 * out, 0.112, 0.004) + rub, side), &"pinch", 0.16, 0.0)
	_fall(delta, side, c)


## What was brought: in the fingers, then into the bowl, where it is crumbled.
func _fall(_delta: float, side: StringName, c: float) -> void:
	var thing: Node3D = _brought.get(side)
	if _pours(side):
		return
	if thing != null:
		var size: float = thing.get_meta(&"size")
		var grip: Transform3D = bench.global_transform.affine_inverse() * hands.grip_of(side)
		if c < 1.0:
			thing.visible = c > 0.05
			# by the end of its stalk, head down
			thing.transform = grip * Transform3D(Basis(Vector3.RIGHT, PI).scaled(Vector3.ONE * size), Vector3(0.0, 0.012, 0.0))
			thing.set_meta(&"left", thing.transform)
		elif thing.visible:
			var way: float = clampf((c - 1.0) / 0.20, 0.0, 1.0)
			var left: Transform3D = thing.get_meta(&"left", thing.transform)
			var down: Vector3 = left.origin.lerp(_bowl() + Vector3(0.0, 0.045, 0.0), way * way)
			thing.transform = Transform3D(left.basis * lerpf(1.0, 0.25, way), down)
			if way >= 1.0:
				thing.visible = false
	if c > 0.95:
		_dropped[side] = true
		if thing != null and _once(StringName("in_" + String(side))):
			_sound(&"cue_brew_grind", _bowl())


## Wine out of a flask.
func _pour_in(delta: float, side: StringName, c: float, bowl: Vector3, flask: Node3D) -> void:
	var out: float = 1.0 if side == R else -1.0
	var tip: float = smoothstep(0.62, 0.95, c) * (1.0 - smoothstep(1.30, 1.52, c))
	var mouth: Vector3 = bowl + Vector3(0.012 * out, 0.115 + 0.03 * (1.0 - tip), 0.004)
	var turned: Basis = Basis(Vector3.BACK, deg_to_rad(108.0 * tip) * out)
	var stand: Transform3D = Transform3D(turned, mouth - turned * Vector3(0.0, 0.096, 0.0))
	var grip: Transform3D = stand * CraftHands.frame(view.vial_grip_at, Vector3.UP, Vector3(out, 0.0, 0.35))
	if c < 1.56:
		_hand(delta, side, &"over", grip, &"vial_hold", 0.6, 0.03)
	else:
		_hand(delta, side, &"away", bench.global_transform.affine_inverse() * _out_of_sight(side), &"vial_hold", 0.42, 0.0)
	flask.visible = c > 0.05 and _c < 2.02
	var own: Transform3D = bench.global_transform.affine_inverse() * hands.grip_of(side) * CraftHands.frame(view.vial_grip_at, Vector3.UP, Vector3(out, 0.0, 0.35)).affine_inverse()
	flask.transform = own
	var cork: Node3D = BrewThings.part(flask, "Cork")
	if cork != null:
		cork.visible = false
	things.set_param(flask, "Liquid", &"fill", lerpf(0.55, 0.12, smoothstep(0.8, 1.35, c)))
	things.set_param(flask, "Liquid", &"tint", view.wine_tint)
	var runs: bool = c > 0.86 and c < 1.36
	things.pour(delta, runs, own * Vector3(0.0, 0.0962, 0.0), bowl)
	if runs:
		things.stream.dress(view.wine_tint, view.stream_value, 0.0)
		things.stream.width = 0.0022
		_dropped[side] = true


## The pestle standing on `foot`, its top swung out by `top` metres, its head turned with the circles.
func _standing(foot: Vector3, top: Vector3, up: float) -> Transform3D:
	var axis: Vector3 = (Vector3(0.0, 0.118, 0.0) + top + view.pestle_stand_lean * 0.118).normalized()
	return Transform3D(Basis(Quaternion(Vector3.UP, axis)), foot + Vector3(0.0, up, 0.0))


## Under the weight of the shoulder: round with the player's circles while he makes them, down with each beat while he does not, both into each other.
func _pound(delta: float, brew: Brew) -> void:
	var phase: float = fposmod(brew.stroke_clock / brew.tuning.grind_beat_s, 1.0)
	var ease_in: float = smoothstep(0.0, 0.35, _c)
	var circling: float = smoothstep(0.08, 0.45, _speed)
	# up over most of the beat, then down under its own weight, and a moment still in the herb
	var lift: float = 0.0
	if phase > 0.12 and phase < 0.70:
		lift = 0.5 - 0.5 * cos(PI * (phase - 0.12) / 0.58)
	elif phase >= 0.70:
		lift = 1.0 - pow((phase - 0.70) / 0.30, 2.2)
	var raised: float = lift * view.pestle_lift_m * (1.0 - 0.88 * circling)
	var coarse: float = 1.0 - brew.fine
	var way: Vector3 = Vector3(cos(_turn), 0.0, sin(_turn))
	var behind: Vector3 = Vector3(cos(_turn - 0.55), 0.0, sin(_turn - 0.55))
	var wide: float = view.pestle_circle_m * circling * (0.90 + 0.10 * sin(_turn * 0.37))
	# it catches on what is still whole
	var grit: float = coarse * circling * 0.0016 * (sin(_turn * 5.3) * sin(_turn * 2.1 + 1.0))
	var foot: Vector3 = _bowl() + way * (wide + grit)
	foot.y += (wide * wide) * view.bowl_rise + raised + 0.004 * coarse
	var top: Vector3 = behind * view.pestle_swing_m * circling + Vector3(0.006 * lift, 0.0, 0.010 * lift) * (1.0 - circling)
	var pestle: Transform3D = _standing(foot, top * ease_in, 0.0)
	pestle.basis = Basis(Vector3.UP, 0.10 * sin(_turn)) * pestle.basis
	_move(delta, things.pestle, &"pound", pestle, 0.22)
	# the mortar gives under it: a degree, a millimetre, and the hand that steadies it goes with it
	var press: float = 1.0 - lift
	var hit: float = exp(-fposmod(phase, 1.0) * 14.0) * (1.0 - circling)
	var rock: Vector3 = way * (0.011 * circling)
	var give: Basis = _lean_to(rock, rock.length()) * Basis(Vector3.UP, 0.02 * sin(_turn - 0.8) * circling)
	_move(delta, things.mortar, &"work", Transform3D(give, view.mortar_at + way * 0.0012 * circling + Vector3(0.0, 0.0, 0.0008 * hit)), 0.3)
	pushing = lerpf(pushing, (press * 2.0 - 1.0) * (1.0 - 0.6 * circling) + 0.5 * circling * sin(_turn), 1.0 - exp(-12.0 * delta))
	_hand(delta, R, &"pestle", _pestle_grip(), &"pestle", 0.3)
	_hand(delta, L, &"mortar", _mortar_grip(L, view.mortar_hold_yaw_deg), &"mortar_hold", 0.4)


## Ground: the pestle comes out, is knocked on the rim and laid down; the hand goes to the pan.
func _lay_pestle(delta: float) -> void:
	_move(delta, things.mortar, &"work", Transform3D(Basis.IDENTITY, view.mortar_at), 0.3)
	var rim: Vector3 = view.mortar_at + Vector3(0.050, 0.121, 0.020)
	if _c < 0.28:
		_move(delta, things.pestle, &"out", _standing(view.mortar_at + Vector3(0.032, 0.142, 0.012), Vector3(0.012, 0.0, 0.01), 0.0), 0.28)
	elif _c < 0.46:
		_move(delta, things.pestle, &"tap", _standing(rim, Vector3(0.022, 0.0, 0.01), 0.0), 0.10)
		if _c > 0.36 and _once(&"tap"):
			_sound(&"cue_brew_knock", rim)
	else:
		_move(delta, things.pestle, &"lay", view.pestle_lie(), 0.42, 0.02)
	if _c < 0.86:
		_hand(delta, R, &"pestle", _pestle_grip(), &"pestle", 0.3)
	else:
		_hand(delta, R, &"pan", _pan_grip(), &"pan_handle", 0.5, 0.03)
	_hand(delta, L, &"mortar", _mortar_grip(L, view.mortar_hold_yaw_deg), &"mortar_hold", 0.4)


# --- the coals -------------------------------------------------------------------------------------------------------------------------

## The left hand lifts the mortar and tips what is in it into the pan, which the right one holds, shakes the last out, and sets it back out of the way.
func _empty_mortar(delta: float) -> void:
	var tip: float = smoothstep(0.38, 0.90, _c) * (1.0 - smoothstep(1.30, 1.66, _c))
	var shake: float = smoothstep(0.92, 1.0, _c) * (1.0 - smoothstep(1.22, 1.30, _c)) * sin((_c - 0.92) * TAU * 5.5)
	var hold: Vector3 = Vector3(0.0, 0.08, 0.0)
	var turned: Basis = Basis(Vector3.UP, deg_to_rad(view.empty_yaw_deg)) * Basis(Vector3.BACK, -deg_to_rad(view.empty_tip_deg) * tip)
	var over: Transform3D = Transform3D(turned, _pan_middle() + view.empty_at + Vector3(0.0, 0.006 * shake, 0.0) - turned * hold)
	if _c < 1.56:
		_move(delta, things.mortar, &"over", over, 0.54, 0.02)
	else:
		_move(delta, things.mortar, &"back", Transform3D(Basis.IDENTITY, view.mortar_back_at), 0.52, 0.04)
		_mortar_back = true
	reaching = smoothstep(0.0, 0.5, _c) * (1.0 - smoothstep(1.75, 2.35, _c))
	if _c < 2.08:
		_hand(delta, L, &"mortar", _mortar_grip(L, view.mortar_hold_yaw_deg), &"mortar_hold", 0.3)
	else:
		_rest(delta, L, 0.5)
	_hand(delta, R, &"pan", _pan_grip(), &"pan_handle", 0.5, 0.03)
	var gone: float = smoothstep(0.66, 1.22, _c)
	things.grist(1.0 - gone)
	things.crumbs(_c > 0.68 and _c < 1.24, _at(things.mortar) * Vector3(0.058, 0.108, 0.0), _ground_colour())
	if _c > 0.7 and _once(&"meal"):
		_sound(&"cue_brew_grind_fine", _pan_middle())
	_move(delta, things.pan, &"seat", _seated(), 0.4)


## The pan on the coals, its handle where the wrist likes it.
func _seated() -> Transform3D:
	return Transform3D(Basis(Vector3.UP, deg_to_rad(view.seat_yaw_deg)), things.seat())


func _pan_middle() -> Vector3:
	return things.seat() + Vector3(0.0, 0.03, 0.0)


func _ground_colour() -> Color:
	var grey: float = _colour.get_luminance()
	return Color(grey, grey, grey).lerp(_colour, 0.6).darkened(0.5)


## The hand keeps the pan moving on the coals; the other lies on the board. The breath is the eye's (`_eye`) and the coals' (BrewThings).
func _heat(delta: float) -> void:
	var stirred: float = view.pan_swirl_m * (0.55 + 0.45 * sin(_time * 0.9)) * smoothstep(0.0, 1.0, _c)
	_swirl += delta * 3.6
	var way: Vector3 = Vector3(cos(_swirl), 0.0, sin(_swirl)) * stirred
	_move(delta, things.pan, &"seat", Transform3D(_lean_to(way, way.length() * 3.0) * _seated().basis, things.seat() + way), 0.4)
	_hand(delta, R, &"pan", _pan_grip(), &"pan_handle", 0.4)
	_rest(delta, L)


func _reach_vessel(delta: float) -> void:
	_move(delta, things.pan, &"seat", _seated(), 0.3)
	_hand(delta, R, &"pan", _pan_grip(), &"pan_handle", 0.4)
	_hand(delta, L, &"vessel", _vessel_grip(), _vessel_pose(), 0.48, 0.04)


# --- pouring ---------------------------------------------------------------------------------------------------------------------------

func _pour_place() -> Transform3D:
	return Transform3D(Basis.IDENTITY, view.pour_at + Vector3(0.0, 0.0 if _is_pot else view.pour_vial_up, 0.0))


func _mouth() -> Vector3:
	var mark: Node3D = BrewThings.part(_vessel, "Mouth")
	return _at(_vessel) * (mark.position if mark != null else Vector3(0.0, 0.096, 0.0))


## The pan over the vessel, tipped by `tip` radians about its own lip.
func _pan_over(tip: float) -> Transform3D:
	var mark: Node3D = BrewThings.part(things.pan, "Lip")
	var lip: Vector3 = mark.position if mark != null else Vector3(-0.073, 0.045, 0.0)
	var turned: Basis = Basis(Vector3.UP, deg_to_rad(view.pour_yaw_deg)) * Basis(Vector3.BACK, tip)
	return Transform3D(turned, _mouth() + view.lip_over_mouth - turned * lip)


## The left hand slides the vessel to the middle of the board, the right lifts the pan off the coals and brings it over.
func _bring(delta: float) -> void:
	_move(delta, _vessel, &"fetch", _pour_place(), 0.62, 0.03)
	_hand(delta, L, &"vessel", _vessel_grip(), _vessel_pose(), 0.3)
	if _c < 0.28:
		_move(delta, things.pan, &"seat", _seated(), 0.3)
	elif _c < 0.74:
		_move(delta, things.pan, &"lift", Transform3D(Basis(Vector3.BACK, 0.04) * _seated().basis, things.seat() + Vector3(0.0, 0.075, 0.02)), 0.5)
	else:
		_move(delta, things.pan, &"over", _pan_over(deg_to_rad(view.pour_ready_deg)), 0.78, 0.02)
	_hand(delta, R, &"pan", _pan_grip(), &"pan_handle", 0.4)


func _pour(delta: float, brew: Brew) -> void:
	_tipped = lerpf(_tipped, 1.0 if brew.pouring else 0.0, 1.0 - exp(-delta * (7.0 if brew.pouring else 10.0)))
	var full: float = lerpf(view.pour_from_deg, view.pour_tip_deg, clampf(brew.fill / maxf(brew.tuning.pour_line, 0.01), 0.0, 1.2))
	var hover: Vector3 = Vector3(0.0008 * sin(_time * 2.3), 0.0010 * sin(_time * 1.7), 0.0)
	var over: Transform3D = _pan_over(deg_to_rad(lerpf(view.pour_ready_deg, full, _tipped)))
	over.origin += hover
	_move(delta, _vessel, &"fetch", _pour_place(), 0.6)
	_move(delta, things.pan, &"over", over, 0.6)
	_hand(delta, L, &"vessel", _vessel_grip(), _vessel_pose(), 0.3)
	_hand(delta, R, &"pan", _pan_grip(), &"pan_handle", 0.4)


## The pan back on the coals; the cork from the board into the mouth, or the lid tied over the pot; and what was made goes to the pocket.
func _close(delta: float) -> void:
	_tipped = lerpf(_tipped, 0.0, 1.0 - exp(-delta * 9.0))
	if _c < 0.34:
		_move(delta, things.pan, &"over", _pan_over(deg_to_rad(lerpf(view.pour_ready_deg * 0.5, view.pour_tip_deg, _tipped))), 0.6)
	else:
		_move(delta, things.pan, &"seat_again", _seated(), 0.62, 0.05)
	var pocket: bool = _c > 2.12
	if pocket:
		_move(delta, _vessel, &"pocket", Transform3D(Basis(Vector3.RIGHT, 0.25), view.pocket_at), 0.6, 0.05)
	else:
		_move(delta, _vessel, &"fetch", _pour_place(), 0.6)
	_hand(delta, L, &"vessel", _vessel_grip(), _vessel_pose(), 0.3)
	var closed: Transform3D = _at(_vessel) * (_closed_at())
	var closer: Transform3D = _at(_closer)
	reaching = smoothstep(0.86, 1.30, _c) * (1.0 - smoothstep(1.44, 1.90, _c))
	if _c > 1.90:
		closer = _move(delta, _closer, &"press", closed, 0.13)
		if _c > 1.99 and _once(&"cork"):
			_sound(&"cue_brew_cork", _mouth())
			things.close(_vessel, true)
	elif _c > 1.42:
		closer = _move(delta, _closer, &"lift", Transform3D(closed.basis, closed.origin + Vector3(0.0, 0.026, 0.0)), 0.46, 0.04)
	if _c < 0.98:
		_hand(delta, R, &"pan", _pan_grip(), &"pan_handle", 0.4)
	elif _c < 2.10:
		_hand(delta, R, &"closer", _pinch(closer * view.lid_pinch_at if _is_pot else closer * Vector3(0.0, 0.004, 0.0), R), &"pinch", 0.44, 0.05, view.pole_close)
	elif _is_pot:
		_hand(delta, R, &"vessel", _vessel_grip(R), _vessel_pose(), 0.25, 0.02, view.pole_close)
	else:
		_hand(delta, R, &"leave", bench.global_transform.affine_inverse() * _out_of_sight(R), &"relaxed", 0.55, 0.0)


## The cork or the lid when it is on, the vessel's frame.
func _closed_at() -> Transform3D:
	var mark: Node3D = BrewThings.part(_vessel, "Mouth")
	var mouth: Vector3 = mark.position if mark != null else Vector3(0.0, 0.096, 0.0)
	return Transform3D(Basis.IDENTITY, mouth + (view.lid_on_at if _is_pot else view.cork_in_at))


# --- what is seen of it -----------------------------------------------------------------------------------------------------------------

func _looks(delta: float, brew: Brew, step: StringName) -> void:
	if step == Brew.GRIND:
		var much: float = 0.0
		for side: StringName in _dropped:
			much += 1.0 / float(maxi(_brought.size(), 1))
		_bed = move_toward(_bed, much if brew.stage == Brew.Stage.INTRO else 1.0, delta / 0.30)
		things.grist(_bed)
	things.set_param(things.mortar, "Grist", &"fineness", brew.fine)
	var into: float = 0.0
	if step == Brew.POUR or (step == Brew.HEAT and brew.stage != Brew.Stage.INTRO):
		into = 1.0
	elif step == Brew.HEAT:
		into = smoothstep(0.80, 2.2, _c)
	things.set_param(things.pan, "Liquid", &"tint", view.pan_base_tint.lerp(_colour, into))
	things.set_param(things.pan, "Liquid", &"fill", view.pan_base_fill * (1.0 - 0.75 * brew.fill))
	var from: float = view.simmer_from
	var hot: float = 0.0
	if step == Brew.HEAT or step == Brew.POUR:
		hot = clampf((brew.heat - from) / maxf(brew.tuning.heat_boil - from, 0.01), 0.0, 1.0)
		if step == Brew.POUR:
			hot *= 0.45 if brew.stage != Brew.Stage.OUTRO else 0.25
	things.set_param(things.pan, "Liquid", &"simmer", hot if step == Brew.HEAT else hot * 0.4)
	things.steam(hot, _at(things.pan) * Vector3(0.0, 0.035, 0.0))
	things.coals_glow(delta, brew.glow, brew.blowing and step == Brew.HEAT and brew.stage == Brew.Stage.WORK)
	if step == Brew.POUR:
		_filled = lerpf(_filled, brew.fill, 1.0 - exp(-delta * 9.0))
		var part_name: String = "Fill" if _is_pot else "Liquid"
		things.set_param(_vessel, part_name, &"fill", _filled)
		var mark: Node3D = BrewThings.part(things.pan, "Lip")
		var lip: Vector3 = _at(things.pan) * ((mark.position if mark != null else Vector3(-0.073, 0.045, 0.0)) + view.lip_runs_at)
		var level: Vector3 = _at(_vessel).origin + Vector3(0.0, 0.006 + _filled * (0.040 if _is_pot else 0.075), 0.0)
		var runs: bool = brew.pouring and _tipped > STREAM_FROM
		things.pour(delta, runs, lip, Vector3(_mouth().x, level.y, _mouth().z))
		if things.stream != null:
			things.stream.dress(_colour, view.stream_value, 0.55 if _is_pot else 0.0)
			things.stream.width = view.stream_m * (1.5 if _is_pot else 1.0)


## The eye goes with the work a little, nods with the weight, and bends to the coals to blow.
func _eye(delta: float, brew: Brew, step: StringName) -> void:
	var look: Vector3 = Vector3.ZERO
	var at: Vector3 = Vector3.ZERO
	match step:
		Brew.GRIND:
			look = view.look_grind
			at = view.eye_grind
		Brew.HEAT:
			var empties: bool = brew.stage == Brew.Stage.INTRO and _c < EMPTIES_S
			look = view.look_empty if empties else view.look_heat
			at = view.eye_empty if empties else view.eye_heat
		Brew.POUR:
			look = view.look_pour
			at = view.eye_pour
	var blows: bool = brew.blowing and step == Brew.HEAT and brew.stage == Brew.Stage.WORK
	# in, held, and out in one long breath as long as the key is down
	_breath = move_toward(_breath, 1.0 if blows else 0.0, delta / (view.breath_in_s if blows else view.breath_out_s))
	at += view.blow_lean * smoothstep(0.0, 1.0, _breath)
	at += Vector3(0.0, 0.0016 * sin(_time * 1.5), 0.0012 * sin(_time * 1.1)) + Vector3(0.0, -0.0035, -0.0030) * pushing
	var ease_to: float = 1.0 - exp(-delta * view.eye_follow)
	look_shift = look_shift.lerp(look, ease_to)
	_eye_way = _eye_way.lerp(at, 1.0 - exp(-delta * 5.0))
	eye_shift = eye_shift.lerp(_eye_way, 1.0 - exp(-delta * 7.0))


# --- leaving ----------------------------------------------------------------------------------------------------------------------------

## The hands let go and are gone; what hung in the air is set down where it was nearest. One frame of it; what lies about stays so until nobody looks.
func leave(delta: float, seconds: float) -> void:
	_time += delta
	_rate = 1.0
	for side: StringName in [R, L]:
		_hand(delta, side, &"gone", bench.global_transform.affine_inverse() * _out_of_sight(side), &"relaxed", seconds, 0.0)
		if _brought.get(side) != null:
			_brought[side].visible = false
	_move(delta, things.pan, &"seat_left", _seated(), seconds * 1.2)
	_move(delta, things.mortar, &"left", Transform3D(Basis.IDENTITY, view.mortar_back_at if _mortar_back else view.mortar_at), seconds * 1.2)
	if things.pestle != null and _ways[things.pestle].key != &"lay":
		_move(delta, things.pestle, &"lean_left", _at(things.mortar) * things.rest_of(things.pestle), seconds * 1.2)
	if _vessel != null and _vessel.visible:
		_move(delta, _vessel, &"left", Transform3D(Basis.IDENTITY, things.vessel_at(recipe.output_id)), seconds * 1.2)
	_leave_be()
	if things.stream != null:
		things.pour(delta, false, Vector3.ZERO, Vector3.ZERO)
	things.crumbs(false, Vector3.ZERO, _colour)
	things.steam(0.0, _at(things.pan) * Vector3(0.0, 0.035, 0.0))
	things.coals_glow(delta, 0.0, false)


## What was made is in the pocket.
func pocket() -> void:
	things.take_away(_vessel)


func drop() -> void:
	for side: StringName in _brought:
		if is_instance_valid(_brought[side]):
			_brought[side].queue_free()
	_brought.clear()
