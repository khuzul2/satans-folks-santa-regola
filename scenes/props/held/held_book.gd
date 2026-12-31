class_name HeldBook
extends Node3D
## The journal as a book in both hands (M3-17, art-direction.md 5.6 and 12). It knows how to be taken out, held, leafed through and put away, and it takes
## pictures of the writing for its pages; what stands in them is not its business.
##
## The whole performance is authored (tools/forge/journal/moves.py writes assets/forged/fp_arms/fp_arms_journal.json at 60 rows a second): the book's place before
## the eye, how far it is shut, the joints of the leaf in the air, and for each hand its place on the book and its finger joints. This class plays the rows
## between any two frames and aims the arms of FpRig with them, so sleeves, dirt and blood stay the arms' own.
##
## Use: attach(rig) once; the hands must be empty (weapon away, OffHand.put_aside(true)) before open(). Pages are Vector2i(1120, 1600) pictures of the ink alone on
## nothing (a SubViewport with a transparent background); set_page_textures() before open(), set_turn_textures() before turn().

signal opened
signal closed
signal turned(direction: int)

enum State { AWAY, OPENING, OPEN, TURNING, CLOSING }

const SCENE: String = "res://scenes/props/held/journal_book.tscn"
const MOVES: String = "res://assets/forged/fp_arms/fp_arms_journal.json"
const PAGE_ASPECT: float = 0.7                        # width by height of a page: the ink picture has the same
const INK_SIZE: Vector2i = Vector2i(1120, 1600)
## Clear of text, as shares of the page: the fold bends the inner margin away, the thumbs lie on the lower one.
const MARGIN_INNER: float = 0.13
const MARGIN_OUTER: float = 0.09
const MARGIN_TOP: float = 0.08
const MARGIN_BOTTOM: float = 0.15
## While the book is out, arms and book are drawn by a longer lens at the eye itself (shaders/inc/viewmodel.gdshaderinc): the page is as large as one held to read.
const READING_VIEW: Vector4 = Vector4(42.0, 0.0, 0.9, 1.0)
const FADE_S: float = 0.09                            # a move that breaks into another one takes the hands over in this time
const BREATH_S: float = 4.3
const BREATH_RISE_M: float = 0.0017
const BREATH_LEAN_DEG: float = 0.42
const TIE_HZ: float = 2.3
const TIE_DAMPING: float = 0.28
const TIE_MAX_RAD: float = 1.9
## Which way each thong runs as it is modelled (tools/forge/journal/book.py), in its board's frame.
const TIE_REST: Array[Vector3] = [Vector3(-0.1, -0.16, 0.98), Vector3(0.1, -0.16, 0.98)]
const LEAF_BONES: int = 10                            # along each of its two rows

## One row of a move: everything that is posed.
class Pose:
	var at: Vector3 = Vector3.ZERO                     # the book in camera space
	var turn: Quaternion = Quaternion.IDENTITY
	var shut: float = 0.0
	var leaf: PackedFloat32Array = PackedFloat32Array()     # empty: no leaf in the air
	var over: float = 0.0                              # how far that leaf is, 0 right, 1 left
	var hands: Array[HandPose] = [HandPose.new(), HandPose.new()]     # left, right


class HandPose:
	var turn: Quaternion = Quaternion.IDENTITY         # the book's frame as the resting hand sees it (FpArms.ArmSide.socket)
	var at: Vector3 = Vector3.ZERO
	var press: float = 0.0                             # how much of its shade lies on the page
	var fingers: Array[Quaternion] = []


class Move:
	var length: float = 0.0
	var rows: Array[Pose] = []


static var _moves: Dictionary[StringName, Move] = {}
static var _poles: Array[Vector3] = []
static var _swing: float = 0.0
static var _book_scale: float = 1.0

## The lantern cannot be held while both hands hold the book: it hangs from the strap on the left shoulder, out of the picture, and lights page and hands from the
## upper left. Off by default; set_lamp() lights it. Its place, colour and energy are the two lights in the scene.
@onready var lamp: Node3D = $Lamp
@onready var _flame: HeldFlame = $Lamp/Flame
@onready var _page_light: OmniLight3D = $Lamp/Page

var state: State = State.AWAY
var _rig: FpRig
var _skeleton: Skeleton3D
var _shut_shapes: Array[MeshInstance3D] = []
var _shut_ids: PackedInt32Array = PackedInt32Array()
var _bones: Dictionary[StringName, int] = {}
var _leaf_ids: PackedInt32Array = PackedInt32Array()
var _leaf_mesh: MeshInstance3D
var _page: Dictionary[StringName, ShaderMaterial] = {}      # left, right, front, back
var _left: Texture2D
var _right: Texture2D
var _next_left: Texture2D
var _next_right: Texture2D
var _spread: int = 0                                  # which papers lie open: they alternate as the leaves are turned
var _move: Move
var _t: float = 0.0
var _way: int = 1                                      # of the turning leaf
var _shown: Pose                                       # what was drawn last
var _from: Pose                                        # what a move that broke in started from
var _fade: float = 0.0
var _calm: float = 0.0
var _breath: float = 0.0
var _view_before: Vector4 = Vector4.ZERO
var _page_energy: float = 1.0
var _ties: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]          # which way each tie hangs, in its board's frame, and how fast that changes
var _tie_speed: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]


func _ready() -> void:
	_load_moves()
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_skeleton = _find_skeleton(self)
	for b: String in ["board_l", "board_r"]:
		_bones[StringName(b)] = _skeleton.find_bone(b)
	for side: String in ["l", "r"]:
		for k: int in range(3):
			_bones[StringName("tie_%s%d" % [side, k])] = _skeleton.find_bone("tie_%s%d" % [side, k])
	for row: String in ["h", "t"]:
		for k: int in range(LEAF_BONES):
			_leaf_ids.append(_skeleton.find_bone("leaf_%s%d" % [row, k]))
	for node: Node in _skeleton.get_children():
		var mi: MeshInstance3D = node as MeshInstance3D
		if mi != null:
			_dress(mi)
	visible = false
	lamp.visible = false
	_page_energy = _page_light.light_energy
	set_process(false)
	_show_pages()


func _dress(mi: MeshInstance3D) -> void:
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.layers = FpRig.WEAPON_LAYER
	var shape: int = mi.find_blend_shape_by_name(&"shut")
	if shape >= 0:
		_shut_shapes.append(mi)
		_shut_ids.append(shape)
	var mesh: ArrayMesh = mi.mesh as ArrayMesh
	for k: int in range(mesh.get_surface_count()):
		var slot: StringName = StringName(mesh.surface_get_name(k))
		for page: StringName in [&"page_left", &"page_right", &"leaf_front", &"leaf_back"] as Array[StringName]:
			if slot != page:
				continue
			var m: ShaderMaterial = (mesh.surface_get_material(k) as ShaderMaterial).duplicate() as ShaderMaterial
			m.set_shader_parameter(&"right_page", page == &"page_right" or page == &"leaf_front")
			m.set_shader_parameter(&"through", 0.0 if String(page).begins_with("page") else 0.45)
			mi.set_surface_override_material(k, m)
			_page[page] = m
	if mi.name == &"Leaf":
		_leaf_mesh = mi


## Puts the book into the hands of `rig` (once, when the player is built). It then lives under the rig, in the camera's space.
func attach(rig: FpRig) -> void:
	_rig = rig
	if get_parent() == null:
		rig.add_child(self)
	elif get_parent() != rig:
		reparent(rig, false)
	transform = Transform3D.IDENTITY
	process_priority = rig.process_priority + 1             # after the rig's own hands


func is_open() -> bool:
	return state == State.OPEN


## Takes the book out and opens it in the middle. False when it is out already.
func open() -> bool:
	if state != State.AWAY or _rig == null:
		return false
	_view_before = _rig.viewmodel_params
	_set_view(READING_VIEW)
	for s: StringName in FpArms.SIDES:
		var a: FpArms.ArmSide = _rig.arms.sides[s]
		a.has_twist = false
		a.shoulder_offset = Vector3.ZERO
	_shown = null
	_begin(&"open", State.OPENING)
	visible = true
	_leaf_mesh.visible = false
	_show_pages()
	set_process(true)
	_draw(0.0)
	for i: int in range(2):
		_ties[i] = _hang(i)
		_tie_speed[i] = Vector3.ZERO
	return true


## Closes the book and puts it away; `quick`: the player was hit, it drops out of sight. May break into any other move. False when it is away.
func close(quick: bool = false) -> bool:
	if state == State.AWAY or (state == State.CLOSING and not quick):
		return false
	if state == State.TURNING:
		_finish_turn()
	_begin(&"close_quick" if quick else &"close", State.CLOSING)
	return true


## Gone at once, with no move played (death, the yard, a dream): `closed` is emitted.
func drop() -> void:
	if state == State.AWAY:
		return
	if state == State.TURNING:
		_finish_turn()
	_put_away()


## Turns one leaf: 1 forward (from right to left), -1 back. The spread that lies open afterwards is the one of set_turn_textures(). False unless the book lies open.
func turn(direction: int) -> bool:
	if state != State.OPEN or direction == 0:
		return false
	_way = signi(direction)
	_begin(&"turn", State.TURNING)
	_leaf_mesh.visible = true
	_show_pages()
	return true


## The ink on the two pages that lie open. Null is an empty page.
func set_page_textures(left: Texture2D, right: Texture2D) -> void:
	_left = left
	_right = right
	_show_pages()


## The ink on the two pages that will lie open after the next turn(): the turning leaf carries the one that comes into view on it, the other lies under it.
func set_turn_textures(left: Texture2D, right: Texture2D) -> void:
	_next_left = left
	_next_right = right
	_show_pages()


## The hung lantern's light on page, hands and the ground before the player.
func set_lamp(lit: bool) -> void:
	lamp.visible = lit


## The material that carries the ink of a slot: page_left, page_right, leaf_front, leaf_back.
func page_material(slot: StringName) -> ShaderMaterial:
	return _page[slot]


static func move_length(move_name: StringName) -> float:
	_load_moves()
	return _moves[move_name].length


# --- playing -------------------------------------------------------------------------------------------------------------------------

func _begin(move_name: StringName, to: State) -> void:
	_from = _shown
	_fade = FADE_S if _shown != null and state != State.OPEN else 0.0
	_move = _moves[move_name]
	_t = 0.0
	state = to


func _process(delta: float) -> void:
	_t += delta
	_fade = maxf(_fade - delta, 0.0)
	_page_light.light_energy = _page_energy * _flame.motion
	var done: bool = _t >= _move.length
	_draw(delta)
	if not done or state == State.OPEN:
		return
	match state:
		State.OPENING:
			state = State.OPEN
			opened.emit()
		State.TURNING:
			_finish_turn()
		State.CLOSING:
			_put_away()


func _finish_turn() -> void:
	_left = _next_left
	_right = _next_right
	_next_left = null
	_next_right = null
	_spread += _way
	_leaf_mesh.visible = false
	state = State.OPEN
	_show_pages()
	turned.emit(_way)


func _put_away() -> void:
	state = State.AWAY
	visible = false
	set_process(false)
	_shown = null
	for s: StringName in FpArms.SIDES:
		var a: FpArms.ArmSide = _rig.arms.sides[s]
		a.pose = &""                                        # the next pose is taken at once
		a.has_twist = false
		a.has_swivel = false
		a.searched = false
	_rig.arms.set_arm_shown(&"r", _rig.has_weapon())
	_set_view(_view_before)
	closed.emit()


func _set_view(params: Vector4) -> void:
	_rig.viewmodel_params = params
	_rig.mark_viewmodel(_rig.get_parent())


## Poses book, leaf and arms for the time that has come.
func _draw(delta: float) -> void:
	var share: float = clampf(_t / _move.length, 0.0, 1.0)
	if state == State.TURNING and _way < 0:
		share = 1.0 - share
	var p: Pose = _sample(_move, share)
	if _fade > 0.0 and _from != null:
		p = _mixed(_from, p, smoothstep(0.0, 1.0, 1.0 - _fade / FADE_S))
	_shown = p
	var steady: bool = state == State.OPEN or state == State.TURNING
	_calm = move_toward(_calm, 1.0 if steady else 0.0, delta / 0.6)
	_breath = fmod(_breath + delta, BREATH_S * 100.0)
	var at: Vector3 = p.at
	var turn_now: Basis = Basis(p.turn)
	if _calm > 0.0:
		var wave: float = TAU * _breath / BREATH_S
		var w: float = smoothstep(0.0, 1.0, _calm)
		at += Vector3(0.0006 * sin(wave * 0.47), BREATH_RISE_M * sin(wave), 0.0007 * sin(wave - 0.8)) * w
		turn_now = Basis(Vector3.RIGHT, deg_to_rad(BREATH_LEAN_DEG) * sin(wave - 0.7) * w) * Basis(Vector3.BACK, deg_to_rad(0.18) * sin(wave * 0.47 + 1.0) * w) * turn_now
	_skeleton.transform = Transform3D(turn_now.scaled(Vector3.ONE * _book_scale), at)
	_pose_book(p)
	_swing_ties(delta)
	_aim_hands(p, Transform3D(turn_now, at))


func _pose_book(p: Pose) -> void:
	_skeleton.set_bone_pose_rotation(_bones[&"board_l"], Quaternion(Vector3.BACK, -_swing * p.shut))
	_skeleton.set_bone_pose_rotation(_bones[&"board_r"], Quaternion(Vector3.BACK, _swing * p.shut))
	for i: int in range(_shut_shapes.size()):
		_shut_shapes[i].set_blend_shape_value(_shut_ids[i], p.shut)
	if _leaf_mesh.visible and not p.leaf.is_empty():
		for i: int in range(_leaf_ids.size()):
			_skeleton.set_bone_pose_rotation(_leaf_ids[i], Quaternion(Vector3.BACK, p.leaf[i]))
	var air: float = sin(PI * p.over) if _leaf_mesh.visible else 0.0
	var reach: float = cos(PI * p.over)                     # where the leaf's edge stands: 1 over the right page's edge, -1 over the left one's
	_page[&"page_right"].set_shader_parameter(&"over_edge", reach)
	_page[&"page_right"].set_shader_parameter(&"over_shade", 0.5 * smoothstep(-0.7, 0.6, reach) * smoothstep(0.0, 0.25, air))
	_page[&"page_left"].set_shader_parameter(&"over_edge", -reach)
	_page[&"page_left"].set_shader_parameter(&"over_shade", 0.5 * smoothstep(-0.7, 0.6, -reach) * smoothstep(0.0, 0.25, air))
	_page[&"leaf_front"].set_shader_parameter(&"ink_ghost", 0.06 * smoothstep(0.0, 0.3, p.over))
	for i: int in range(2):
		var press: float = p.hands[i].press
		_page[&"page_left" if i == 0 else &"page_right"].set_shader_parameter(&"press", press)
		_page[&"leaf_back" if i == 0 else &"leaf_front"].set_shader_parameter(&"press", press if (p.over > 0.5) == (i == 0) else 0.0)


func _aim_hands(p: Pose, book: Transform3D) -> void:
	_rig.visible = true
	var cam: Transform3D = _rig.global_transform
	for i: int in range(2):
		var s: StringName = FpArms.SIDES[i]
		var h: HandPose = p.hands[i]
		var a: FpArms.ArmSide = _rig.arms.sides[s]
		a.blend = 1.0
		a.deltas = h.fingers
		a.socket = a.rest_hand.affine_inverse() * Transform3D(Basis(h.turn), h.at)
		a.socket.basis = a.socket.basis.orthonormalized()
		_rig.arms.set_arm_shown(s, true)
		_rig.arms.aim_frame(s, cam * book, cam.basis * _poles[i])


## The ties hang from the boards' edges and swing: each follows the pull of the earth in its board's frame, late and a little too far.
func _swing_ties(delta: float) -> void:
	for i: int in range(2):
		var side: String = "l" if i == 0 else "r"
		var to: Vector3 = _hang(i)
		var steps: int = clampi(ceili(delta / 0.008), 1, 12)
		var dt: float = minf(delta, 0.1) / float(steps)
		var w: float = TAU * TIE_HZ
		for k: int in range(steps):
			_tie_speed[i] += ((to - _ties[i]) * w * w - _tie_speed[i] * 2.0 * TIE_DAMPING * w) * dt
			_ties[i] += _tie_speed[i] * dt
		var way: Vector3 = _ties[i].normalized() if _ties[i].length() > 0.05 else to
		var arc: Quaternion = Quaternion(TIE_REST[i].normalized(), way)
		var angle: float = minf(arc.get_angle(), TIE_MAX_RAD)
		var part: Quaternion = Quaternion.IDENTITY if angle < 0.001 else Quaternion(arc.get_axis().normalized(), angle / 3.0)
		for k: int in range(3):
			_skeleton.set_bone_pose_rotation(_bones[StringName("tie_%s%d" % [side, k])], part)


## Which way is down for the tie of board `i`.
func _hang(i: int) -> Vector3:
	var board: Quaternion = _skeleton.get_bone_pose_rotation(_bones[&"board_l" if i == 0 else &"board_r"])
	return board.inverse() * (_skeleton.global_basis.orthonormalized().inverse() * Vector3.DOWN)


## Ink and paper to their four places. A turning leaf takes the page it carries with it; when it lies, the page below takes over the same ink on the same paper.
func _show_pages() -> void:
	if _page.is_empty():
		return
	var now: int = posmod(_spread, 2)
	var after: int = posmod(_spread + _way, 2)
	if state != State.TURNING:
		_ink(&"page_left", _left, null, now)
		_ink(&"page_right", _right, null, now)
	elif _way > 0:
		_ink(&"page_left", _left, null, now)
		_ink(&"leaf_front", _right, _next_left, now)
		_ink(&"leaf_back", _next_left, null, after)
		_ink(&"page_right", _next_right, null, after)
	else:
		_ink(&"page_right", _right, null, now)
		_ink(&"leaf_back", _left, null, now)
		_ink(&"leaf_front", _next_right, _left, after)
		_ink(&"page_left", _next_left, null, after)


func _ink(slot: StringName, tex: Texture2D, behind: Texture2D, paper: int) -> void:
	var m: ShaderMaterial = _page[slot]
	m.set_shader_parameter(&"ink_tex", tex)
	m.set_shader_parameter(&"ink_behind", behind)
	m.set_shader_parameter(&"look", paper)


# --- the rows -------------------------------------------------------------------------------------------------------------------------

static func _sample(m: Move, share: float) -> Pose:
	var f: float = share * float(m.rows.size() - 1)
	var i: int = mini(floori(f), m.rows.size() - 2)
	return _mixed(m.rows[i], m.rows[i + 1], f - float(i))


static func _mixed(a: Pose, b: Pose, w: float) -> Pose:
	var p: Pose = Pose.new()
	p.at = a.at.lerp(b.at, w)
	p.turn = a.turn.slerp(b.turn, w)
	p.shut = lerpf(a.shut, b.shut, w)
	p.over = b.over if a.leaf.is_empty() else lerpf(a.over, b.over, w)
	p.leaf = b.leaf.duplicate()
	if a.leaf.size() == b.leaf.size():
		for i: int in range(p.leaf.size()):
			p.leaf[i] = lerpf(a.leaf[i], b.leaf[i], w)
	for i: int in range(2):
		var h: HandPose = p.hands[i]
		var from: HandPose = a.hands[i]
		var to: HandPose = b.hands[i]
		h.turn = from.turn.slerp(to.turn, w)
		h.at = from.at.lerp(to.at, w)
		h.press = lerpf(from.press, to.press, w)
		for j: int in range(FpPoseTable.JOINTS):
			h.fingers.append(from.fingers[j].slerp(to.fingers[j], w))
	return p


static func _load_moves() -> void:
	if not _moves.is_empty():
		return
	var res: JSON = load(MOVES) as JSON
	if res == null:
		push_error("HeldBook: %s is missing" % MOVES)
		return
	var root: Dictionary = res.data
	_swing = deg_to_rad(_num(root["swing_deg"]))
	_book_scale = _num(root["book_scale"])
	var poles: Dictionary = root["poles"]
	for side: String in ["l", "r"]:
		_poles.append(_vec(_floats(poles[side]), 0).normalized())
	var all: Dictionary = root["moves"]
	for move_name: String in all.keys():
		var one: Dictionary = all[move_name]
		_moves[StringName(move_name)] = _parse(one)


static func _parse(j: Dictionary) -> Move:
	var m: Move = Move.new()
	m.length = _num(j["length"])
	var at: PackedFloat32Array = _floats(j["at"])
	var way: PackedFloat32Array = _floats(j["turn"])
	var shut: PackedFloat32Array = _floats(j["shut"])
	var leaf: PackedFloat32Array = _floats(j.get("leaf", []))
	var over: PackedFloat32Array = _floats(j.get("leaf_way", []))
	for i: int in range(shut.size()):
		var p: Pose = Pose.new()
		p.at = _vec(at, i)
		p.turn = _quat(way, i)
		p.shut = shut[i]
		if not leaf.is_empty():
			p.leaf = leaf.slice(i * LEAF_BONES * 2, (i + 1) * LEAF_BONES * 2)
			p.over = over[i]
		m.rows.append(p)
	for s: int in range(2):
		var hand: Dictionary = j["l" if s == 0 else "r"]
		var turns: PackedFloat32Array = _floats(hand["socket_turn"])
		var places: PackedFloat32Array = _floats(hand["socket_at"])
		var press: PackedFloat32Array = _floats(hand["press"])
		var fingers: PackedFloat32Array = _floats(hand["fingers"])
		for i: int in range(m.rows.size()):
			var h: HandPose = m.rows[i].hands[s]
			h.turn = _quat(turns, i)
			h.at = _vec(places, i)
			h.press = press[i]
			for k: int in range(FpPoseTable.JOINTS):
				h.fingers.append(_quat(fingers, i * FpPoseTable.JOINTS + k))
	return m


static func _num(v: Variant) -> float:
	var f: float = v
	return f


static func _floats(v: Variant) -> PackedFloat32Array:
	var a: Array = v
	var out: PackedFloat32Array = PackedFloat32Array()
	out.resize(a.size())
	for i: int in range(a.size()):
		out[i] = _num(a[i])
	return out


static func _vec(a: PackedFloat32Array, i: int) -> Vector3:
	return Vector3(a[i * 3], a[i * 3 + 1], a[i * 3 + 2])


static func _quat(a: PackedFloat32Array, i: int) -> Quaternion:
	return Quaternion(a[i * 4], a[i * 4 + 1], a[i * 4 + 2], a[i * 4 + 3]).normalized()


static func _find_skeleton(n: Node) -> Skeleton3D:
	var sk: Skeleton3D = n as Skeleton3D
	if sk != null:
		return sk
	for c: Node in n.get_children():
		var found: Skeleton3D = _find_skeleton(c)
		if found != null:
			return found
	return null
