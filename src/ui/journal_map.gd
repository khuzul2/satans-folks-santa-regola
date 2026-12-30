class_name JournalMap
extends Control
## The hand-drawn map of the valley in the player's journal (game-design.md 14, art-direction.md 12; M3-17). It shows only what the player
## has seen (`seen`: places and named stones), what he has been told of (`told`: a thin guess in broken lines), and Pontirol where he last saw
## it (`pontirol`: number of the place, -1 = never). The land between comes with the places: hills, wood, water and the way there. No
## position of the player and no goal is ever marked on it.
##
## Give it two pages (`pages` BOTH) or one, in any size: it keeps the page's shape and stands in the middle of the rest. It draws ink only; the
## parchment is whoever holds it. Fade it with the alpha of `modulate`, never with its colours: the shaders read those.
## `ink_in(id)` draws one new place in front of the reader's eyes; what is asked for meanwhile waits its turn.
## Everything it draws is made by tools/forge/journal/map/build.py; the words are the game's (`tr`) and never part of a picture.

signal inked(id: StringName)                    ## a place that `ink_in` was asked for stands on the page, dry

enum Pages { BOTH, LEFT, RIGHT }

const DATA_PATH: String = "res://assets/forged/journal/map.json"
const INK_PATH: String = "res://assets/forged/journal/map_land_ink.png"
const REVEAL_PATH: String = "res://assets/forged/journal/map_land_reveal.png"
const PLACES_PATH: String = "res://assets/forged/journal/map_places.png"
const LAND_SHADER: String = "res://shaders/journal_map_land.gdshader"
const MARKS_SHADER: String = "res://shaders/journal_map_marks.gdshader"
const HAND_SHADER: String = "res://shaders/journal_hand.gdshader"
const FONT_PATH: String = "res://assets/ui/fonts/ebgaramond/EBGaramond-Italic[wght].ttf"
const PONTIROL: StringName = &"stone_pontirol"
const REGIONS: int = 128                        # as in the shader
const INK_S: float = 1.5
const DRAWN: float = 1.3                        # 1 + DRY of journal_ink.gdshaderinc: drawn and dry
const WAY_SPAN: Vector2 = Vector2(0.0, 0.42)    # shares of INK_S: first the way there, then the place, the land round it and the name
const PLACE_SPAN: Vector2 = Vector2(0.18, 0.80)
const LAND_SPAN: Vector2 = Vector2(0.36, 1.0)
const NAME_SPAN: Vector2 = Vector2(0.55, 0.92)
const GUESS_GOES: Vector2 = Vector2(0.0, 0.40)
const NAME_INK: Color = Color(0.133, 0.094, 0.071, 0.94)
const TOLD_NAME: float = 0.50                   # how strong the name of a place is that he only knows from hearsay
const LINE_STEP: float = 0.98                   # of the size of the letters
const TILT_DEG: float = 1.3
const LETTER_DEG: float = 2.4                   # how much a single letter leans out of its line
const DRIES: float = 0.026                      # what one letter takes of the ink in the quill
const QUILL_WEIGHT: int = 560                   # of the letters (400 = as printed): a quill cut for a pocket book writes broad


class Drawing extends RefCounted:
	var src: Rect2                              ## pixels of the atlas
	var off: Vector2                            ## cm from the foot to the left upper corner


class Spot extends RefCounted:
	var key: String                             ## the id, for Pontirol with the number of the place behind it
	var id: StringName
	var number: int = -1                        ## Pontirol's place
	var world: Vector2                          ## x and z in metres
	var foot: Vector2                           ## cm on the double page
	var seen: Drawing
	var told: Drawing                           ## null: nobody tells of it
	var name_key: String
	var name_text: String                       ## as journal.json has it, for as long as the key has no translation
	var name_at: Vector2
	var name_align: String                      ## l, r or c: `name_at` is the beginning, the end or the middle of the line
	var name_wrap: float
	var name_cm: float
	var tilt: float


class Region extends RefCounted:
	var any_of: Array[StringName] = []
	var all_of: Array[StringName] = []
	var way: bool = false

	func is_shown(places: Dictionary[StringName, bool]) -> bool:
		for id: StringName in any_of:
			if places.has(id):
				return true
		if all_of.is_empty():
			return false
		for id: StringName in all_of:
			if not places.has(id):
				return false
		return true


static var _spots: Array[Spot] = []
static var _regions: Array[Region] = []         # region n of the picture is _regions[n - 1]
static var _page: Vector2 = Vector2.ONE         # one page in cm
static var _ppc: float = 1.0

@export var pages: Pages = Pages.BOTH:
	set(value):
		pages = value
		refresh()

var seen: Array[StringName] = []:
	set(value):
		seen = value.duplicate()
		refresh()
var told: Array[StringName] = []:
	set(value):
		told = value.duplicate()
		refresh()
var pontirol: int = -1:
	set(value):
		pontirol = value
		refresh()

var _land: Control
var _marks: Control
var _names: Control
var _land_ink: ShaderMaterial
var _font: FontVariation
var _atlas: Texture2D
var _inking: StringName = &""
var _ink_time: float = 0.0
var _fresh: PackedInt32Array = PackedInt32Array()     # regions that come with the place being drawn
var _waiting: Array[StringName] = []


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true
	set_process(false)


func _ready() -> void:
	_load_data()
	_font = FontVariation.new()
	_font.base_font = load(FONT_PATH)
	_font.variation_opentype = {"wght": QUILL_WEIGHT}
	_atlas = load(PLACES_PATH)
	_land_ink = _ink_material(LAND_SHADER)
	_land_ink.set_shader_parameter(&"ink_map", load(INK_PATH))
	_land_ink.set_shader_parameter(&"reveal_map", load(REVEAL_PATH))
	_land = _layer(_land_ink, _draw_land)
	_marks = _layer(_ink_material(MARKS_SHADER), _draw_marks)
	_names = _layer(_ink_material(HAND_SHADER), _draw_names)
	refresh()


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED or what == NOTIFICATION_TRANSLATION_CHANGED:
		refresh()


func _process(delta: float) -> void:
	_ink_time += delta / INK_S
	if _ink_time >= 1.0:
		_finish()
	refresh()


## Everything the map can show: 19 places, five stones, Pontirol four times.
static func spots() -> Array[Spot]:
	_load_data()
	return _spots


static func regions() -> Array[Region]:
	_load_data()
	return _regions


## Size of what is shown, in cm: a caller that keeps this shape leaves no margin.
func shape_cm() -> Vector2:
	_load_data()
	return Vector2(_page.x * (2.0 if pages == Pages.BOTH else 1.0), _page.y)


## Which regions of the land are drawn once these places have been seen: 0 or 1 for each region of `regions()`.
static func shown_with(places: Array[StringName]) -> PackedInt32Array:
	_load_data()
	var known: Dictionary[StringName, bool] = {}
	for id: StringName in places:
		known[id] = true
	var out: PackedInt32Array = PackedInt32Array()
	for region: Region in _regions:
		out.append(1 if region.is_shown(known) else 0)
	return out


## Draws `id` in within INK_S seconds: the way there, the place, the land round it, its name. A place that is not in `seen` yet is added;
## for Pontirol set `pontirol` first.
func ink_in(id: StringName) -> void:
	if _inking != &"":
		if id != _inking and not _waiting.has(id):
			_waiting.append(id)
			refresh()
		return
	var before: Array[StringName] = seen.duplicate()
	before.erase(id)
	if id != PONTIROL and not seen.has(id):
		seen.append(id)
	var was: PackedInt32Array = shown_with(before)
	var now: PackedInt32Array = shown_with(seen)
	_fresh.clear()
	for i: int in range(now.size()):
		if now[i] > was[i]:
			_fresh.append(i)
	_inking = id
	_ink_time = 0.0
	set_process(true)
	refresh()


func is_inking() -> bool:
	return _inking != &""


## Ends all drawing at once, for a book that is shut in the middle of it.
func finish_inking() -> void:
	while _inking != &"":
		_finish()
	refresh()


## Takes the present state to the page. The setters call it; call it yourself after changing `seen` or `told` in place.
func refresh() -> void:
	if _land == null:
		return
	_land_ink.set_shader_parameter(&"shown", _progress())
	_land.queue_redraw()
	_marks.queue_redraw()
	_names.queue_redraw()


func _finish() -> void:
	var done: StringName = _inking
	_inking = &""
	_ink_time = 0.0
	_fresh.clear()
	set_process(false)
	inked.emit(done)
	if _inking == &"" and not _waiting.is_empty():
		var next: StringName = _waiting.pop_front()
		ink_in(next)


## Per region how far it is drawn, from 0 to DRAWN; entry 0 is the bare paper.
func _progress() -> PackedFloat32Array:
	var out: PackedFloat32Array = PackedFloat32Array()
	out.resize(REGIONS)
	var known: Array[StringName] = seen.duplicate()
	for id: StringName in _waiting:
		known.erase(id)
	var on: PackedInt32Array = shown_with(known)
	for i: int in range(on.size()):
		out[i + 1] = DRAWN * float(on[i])
	for i: int in _fresh:
		if out[i + 1] > 0.0:
			out[i + 1] = DRAWN * _share(WAY_SPAN if _regions[i].way else LAND_SPAN)
	return out


func _share(span: Vector2) -> float:
	return clampf((_ink_time - span.x) / (span.y - span.x), 0.0, 1.0)


## What to draw of a spot: x how far it is drawn as seen, y how strong its guess is (both 0..1).
func _state(spot: Spot) -> Vector2:
	var is_seen: bool = pontirol == spot.number if spot.id == PONTIROL else seen.has(spot.id)
	if _waiting.has(spot.id):
		is_seen = false
	var guess: float = 1.0 if spot.told != null and told.has(spot.id) else 0.0
	if not is_seen:
		return Vector2(0.0, guess)
	if spot.id == _inking:
		return Vector2(_share(PLACE_SPAN), guess * (1.0 - _share(GUESS_GOES)))
	return Vector2(1.0, 0.0)


## x and y: where the left upper corner of the double page lies in this control, z: pixels per cm.
func _frame() -> Vector3:
	var shape: Vector2 = shape_cm()
	var k: float = minf(size.x / shape.x, size.y / shape.y)
	var corner: Vector2 = (size - shape * k) * 0.5
	if pages == Pages.RIGHT:
		corner.x -= _page.x * k
	return Vector3(corner.x, corner.y, k)


func _draw_land() -> void:
	var shape: Vector2 = shape_cm()
	var k: float = _frame().z
	var from: float = 0.5 if pages == Pages.RIGHT else 0.0
	var to: float = 0.5 if pages == Pages.LEFT else 1.0
	_land_ink.set_shader_parameter(&"part", Vector4(from, 0.0, to, 1.0))
	_land.draw_texture_rect(_atlas, Rect2((size - shape * k) * 0.5, shape * k), false)


func _draw_marks() -> void:
	var frame: Vector3 = _frame()
	for spot: Spot in _spots:
		var state: Vector2 = _state(spot)
		if state.y > 0.0:
			_mark(spot, spot.told, frame, 1.0, state.y)
		if state.x > 0.0:
			_mark(spot, spot.seen, frame, state.x, 1.0)


func _mark(spot: Spot, drawing: Drawing, frame: Vector3, drawn: float, strong: float) -> void:
	var at: Vector2 = Vector2(frame.x, frame.y) + (spot.foot + drawing.off) * frame.z
	_marks.draw_texture_rect_region(_atlas, Rect2(at, drawing.src.size * frame.z / _ppc), drawing.src, Color(drawn, strong, 0.0, 1.0))


func _draw_names() -> void:
	var frame: Vector3 = _frame()
	for spot: Spot in _spots:
		var state: Vector2 = _state(spot)
		if maxf(state.x, state.y) <= 0.0:
			continue
		var share: float = 1.0
		var strong: float = 1.0 if state.x > 0.0 else TOLD_NAME
		if spot.id == _inking and state.x > 0.0:
			if spot.told != null and told.has(spot.id):
				strong = lerpf(TOLD_NAME, 1.0, _share(NAME_SPAN))      # it is written already: he only goes over it
			else:
				share = _share(NAME_SPAN)
		elif spot.id == _inking:
			share = 0.0 if state.y <= 0.0 else 1.0
			strong = TOLD_NAME
		_name(spot, frame, share, strong)


func _name(spot: Spot, frame: Vector3, share: float, strong: float) -> void:
	var fs: int = maxi(roundi(spot.name_cm * frame.z), 1)
	var words: String = name_of(spot)
	var letters: int = ceili(float(words.length()) * share)
	var whim: int = hash(spot.key)
	var full: float = 1.0                                              # what the quill still holds
	var y: float = 0.0
	for line: String in _lines(words, spot.name_wrap * frame.z, fs):
		var x: float = 0.0
		if spot.name_align == "r":
			x = -_wide(line, fs)
		elif spot.name_align == "c":
			x = -_wide(line, fs) * 0.5
		var at: Transform2D = Transform2D(deg_to_rad(spot.tilt), Vector2(frame.x, frame.y) + (spot.foot + spot.name_at) * frame.z)
		for i: int in line.length():
			if letters <= 0:
				break
			letters -= 1
			whim += 1
			var glyph: String = line[i]
			if glyph == " " and full < 0.90:
				full = 1.0
			var ink: Color = NAME_INK
			ink.a *= strong * full
			full = maxf(full - DRIES, 0.70)
			var lie: Vector2 = Vector2(x, y + (_whim(whim, 1) * 0.022 + _whim(floori(float(whim) / 5.0), 2) * 0.022) * float(fs))
			_names.draw_set_transform_matrix(at * Transform2D(deg_to_rad(_whim(whim, 3) * LETTER_DEG), Vector2.ONE * (1.0 + _whim(whim, 4) * 0.035), 0.0, lie))
			_names.draw_char(_font, Vector2.ZERO, glyph, fs, ink)
			x += _font.get_char_size(line.unicode_at(i), fs).x + _whim(whim, 5) * 0.018 * float(fs)
		letters -= 1
		y += float(fs) * LINE_STEP
	_names.draw_set_transform(Vector2.ZERO)


## How wide a line stands on the page, written letter by letter.
func _wide(line: String, fs: int) -> float:
	var out: float = 0.0
	for i: int in line.length():
		out += _font.get_char_size(line.unicode_at(i), fs).x
	return out


## -1 to 1, always the same for the same letter of the same name: an unsteady hand, but not one that moves while he reads.
static func _whim(letter: int, of_what: int) -> float:
	return float(hash(Vector2i(letter, of_what)) & 0xFFFF) / 32767.5 - 1.0


## The place's name as it is written beside it.
func name_of(spot: Spot) -> String:
	var words: String = tr(spot.name_key)
	return spot.name_text if words == spot.name_key else words


func _lines(words: String, wide: float, fs: int) -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	var line: String = ""
	for word: String in words.split(" ", false):
		var longer: String = word if line.is_empty() else line + " " + word
		if not line.is_empty() and _wide(longer, fs) > wide:
			out.append(line)
			line = word
		else:
			line = longer
	out.append(line)
	return out


func _layer(ink: ShaderMaterial, drawing: Callable) -> Control:
	var layer: Control = Control.new()
	layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.material = ink
	add_child(layer, false, Node.INTERNAL_MODE_FRONT)
	layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.draw.connect(drawing)
	return layer


static func _ink_material(path: String) -> ShaderMaterial:
	var out: ShaderMaterial = ShaderMaterial.new()
	out.shader = load(path)
	return out


static func _load_data() -> void:
	if not _spots.is_empty():
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(DATA_PATH))
	if not parsed is Dictionary:
		push_error("[MAP] %s can't be read" % DATA_PATH)
		return
	var data: Dictionary = parsed
	_page = _vec2(JsonUtil.get_array(data, "page_cm"))
	_ppc = JsonUtil.get_float(data, "ppc", 1.0)
	var places: Dictionary = JsonUtil.get_dict(data, "spots")
	for key: String in places:
		_spots.append(_spot(key, JsonUtil.get_dict(places, key)))
	for entry: Variant in JsonUtil.get_array(data, "regions"):
		var rule: Dictionary = entry
		var region: Region = Region.new()
		region.any_of = JsonUtil.names_from_array(JsonUtil.get_array(rule, "any"))
		region.all_of = JsonUtil.names_from_array(JsonUtil.get_array(rule, "all"))
		region.way = JsonUtil.get_bool(rule, "way")
		_regions.append(region)


static func _spot(key: String, entry: Dictionary) -> Spot:
	var out: Spot = Spot.new()
	out.key = key
	out.id = JsonUtil.get_sname(entry, "id")
	if out.id == PONTIROL:
		out.number = key.get_slice("_", key.get_slice_count("_") - 1).to_int()
	out.world = _vec2(JsonUtil.get_array(entry, "world"))
	out.foot = _vec2(JsonUtil.get_array(entry, "foot"))
	out.seen = _drawing(JsonUtil.get_dict(entry, "seen"))
	if entry.has("told"):
		out.told = _drawing(JsonUtil.get_dict(entry, "told"))
	var words: Dictionary = JsonUtil.get_dict(entry, "name")
	out.name_key = JsonUtil.get_string(words, "key")
	out.name_text = JsonUtil.get_string(words, "text")
	out.name_at = _vec2(JsonUtil.get_array(words, "at"))
	out.name_align = JsonUtil.get_string(words, "align", "l")
	out.name_wrap = JsonUtil.get_float(words, "wrap", 3.0)
	out.name_cm = JsonUtil.get_float(words, "cm", 0.5)
	out.tilt = lerpf(-TILT_DEG, TILT_DEG, WoodcutDraw.wobble(key.hash() % 9973, 17))
	return out


static func _drawing(entry: Dictionary) -> Drawing:
	var out: Drawing = Drawing.new()
	var box: Array = JsonUtil.get_array(entry, "src")
	out.src = Rect2(JsonUtil.to_float(box[0]), JsonUtil.to_float(box[1]), JsonUtil.to_float(box[2]), JsonUtil.to_float(box[3]))
	out.off = _vec2(JsonUtil.get_array(entry, "off"))
	return out


static func _vec2(pair: Array) -> Vector2:
	return Vector2(JsonUtil.to_float(pair[0]), JsonUtil.to_float(pair[1]))
