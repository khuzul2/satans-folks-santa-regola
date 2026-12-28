class_name DialogueView
extends Control
## The picture of a conversation (M3-01; game-design.md 4 and 14, art-direction.md 12; studio/talk/plan.md): the person's line on a
## dark plate at the bottom centre with their name above it, the numbered answers under it, and, where a sin tempts, Satan's whisper
## above the plate, or above the speaker's head where the plate is so tall that it would lie across the face (the same place and italic hold what he says over a line with no temptation). No letterbox and no portrait: the village stays in sight. The red Cede prompt is docked under the plate (the
## space is always kept, so that the plate does not jump from line to line). Nothing here is red.
## Reads TalkService and the open Talk; owns no state of the conversation. `selected` may change without a signal.

const DESIGN_W: float = 1020.0                 # design px at 1080p; narrower where the wound plate needs the room
const NARROW_SHARE: float = 0.42               # of the screen's width: never narrower than this
const WIDE_SHARES: Array[float] = [0.72, 0.94] # taken when the plate would reach too high at its own width
const CALM_TOP: float = 0.38                   # at its own width the stack stays below this share of the screen: faces stay clear
const HEAD_TOP: float = 0.2                     # and a whisper above the head stays over this share (TalkTuning.face_at)
const OVERHEAD: float = 0.04                   # its top there
const EDGE: float = 0.015                      # nothing closer to the top or bottom edge than this share of the height
const SHRINKS: Array[float] = [1.0, 0.92, 0.84, 0.76, 0.68]      # last resort for very large text on a small screen
const NAME_FS: float = 24.0
const LINE_FS: float = 30.0
const ANSWER_FS: float = 26.0
const WHISPER_FS: float = 34.0
const WHISPER_WEIGHT: int = 600                # the italic's strokes heavy enough to stand on a bright sky
const FONT_MIN: int = 18
const PAD_X: float = 26.0
const PAD_Y: float = 12.0
const GAP: float = 8.0                         # between the parts of the stack
const ROW_GAP: float = 2.0
const STANDING_GAP: float = 10.0               # more room above "Say nothing..." and "Leave..."
const DIMMED: float = 0.35                     # the answers' opacity in a silence
const ROW_PAD: float = 4.0                     # round an answer's words, inside its rule
const MARK_W: float = 30.0                     # the gutter of the chosen answer's gash
const NUMBER_W: float = 30.0
const GO_ON_H: float = 16.0
const RULE_W: float = 2.0
const WHISPER_OUTLINE: float = 5.0
const WHISPER_SHADE: float = 18.0              # a wider, weaker dark round the words: they stand on lit clothes too
const WHISPER_REACH: float = 0.25              # of the font size: how far an italic letter may lean past its measured box
const ITALIC: String = "res://assets/ui/fonts/ebgaramond/EBGaramond-Italic[wght].ttf"
const LONG_LIST: int = 4                       # more answers than this may use the prompt's empty place
const FADE_IN_S: float = 0.2
const NAME_COLOUR: Color = Color(0.71, 0.66, 0.56, 1.0)
const LINE_COLOUR: Color = Color(0.95, 0.91, 0.8, 1.0)
const ANSWER_COLOUR: Color = Color(0.78, 0.74, 0.64, 1.0)
const WRAP: int = TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND | TextServer.BREAK_ADAPTIVE


## Where everything stands for a screen size: drawn by _draw, measured by the tests.
class Layout:
	var plate: Rect2
	var name_box: Rect2
	var line_box: Rect2
	var answers: Array[Rect2] = []             # whole rows, rule and mark included
	var answer_texts: Array[Rect2] = []
	var go_on: Rect2                           # empty when there are answers
	var whisper: Rect2                         # empty without a temptation
	var overhead: bool = false                 # the whisper stands above the head
	var cede_slot: Rect2                       # the room kept for the red prompt
	var name_fs: int = 0
	var line_fs: int = 0
	var answer_fs: int = 0
	var whisper_fs: int = 0
	var unit: float = 1.0                      # screen px per design px


var line: TalkLine = null                      # what is shown; null = nothing
var chosen: int = 0
var box: Layout = null

var _talk: Talk = null
var _service: TalkService = null
var _cede: CedePrompt = null
var _on_line: Callable
var _on_close: Callable
var _key: Array = []
var _plate_box: StyleBoxFlat = null
var _italic: Font = null


func _ready() -> void:
	UiTheme.fill(self)
	visible = false
	modulate.a = 0.0
	_cede = get_parent().get_node_or_null("CedePrompt") as CedePrompt
	_plate_box = StyleBoxFlat.new()
	_plate_box.bg_color = InteractPrompt.PLATE_COLOR
	_plate_box.border_color = InteractPrompt.PLATE_EDGE
	_plate_box.set_border_width_all(1)
	_plate_box.set_corner_radius_all(3)
	var italic: FontVariation = FontVariation.new()
	italic.base_font = load(ITALIC) as Font
	italic.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): WHISPER_WEIGHT}
	_italic = italic


func _exit_tree() -> void:
	_bind_service(null)
	_bind_talk(null)


func is_showing() -> bool:
	return visible and line != null and modulate.a > 0.01


func _process(delta: float) -> void:
	var service: TalkService = TalkService.current()
	if service != _service:
		_bind_service(service)
	var talk: Talk = _service.talk if _service != null else null
	if talk != _talk:                                  # a talk that was there before the picture, or one dropped without a word
		if talk == null:
			_clear()
		_bind_talk(talk)
	if _talk != null and _talk.line != line:
		_show(_talk.line)
	if line == null:
		return
	chosen = clampi(_talk.selected, 0, maxi(line.choice_keys.size() - 1, 0))
	_refresh()
	modulate.a = move_toward(modulate.a, 1.0, delta / FADE_IN_S)


func _bind_service(service: TalkService) -> void:
	if is_instance_valid(_service) and _service.opened.is_connected(_on_opened):
		_service.opened.disconnect(_on_opened)
	_service = service
	if _service != null:
		_service.opened.connect(_on_opened)


func _bind_talk(talk: Talk) -> void:
	if talk == _talk:
		return
	if _talk != null:
		_talk.line_shown.disconnect(_on_line)
		_talk.closed.disconnect(_on_close)
	_talk = talk
	if _talk == null:
		return
	_on_line = _on_line_shown.bind(_talk)
	_on_close = _on_closed.bind(_talk)
	_talk.line_shown.connect(_on_line)
	_talk.closed.connect(_on_close)
	_show(_talk.line)


func _on_opened(talk: Talk) -> void:
	_bind_talk(talk)


func _on_line_shown(new_line: TalkLine, from: Talk) -> void:
	if from == _talk:
		_show(new_line)


func _on_closed(_reason: StringName, from: Talk) -> void:
	if from == _talk:
		_clear()


func _show(new_line: TalkLine) -> void:
	if new_line == null:
		_clear()
		return
	line = new_line
	chosen = clampi(_talk.selected, 0, maxi(line.choice_keys.size() - 1, 0))
	visible = true
	_key = []
	_refresh()


## Everything goes at once, the red prompt with it, unless that one is by now offering something else.
func _clear() -> void:
	if line == null:
		return
	if _cede != null:
		if not _cede.offered or int(_cede.sin_id) == line.cede_sin:
			_cede.drop()
		_cede.undock()
	line = null
	box = null
	_key = []
	visible = false
	modulate.a = 0.0


## Lays out and redraws only when something that shows has changed.
func _refresh() -> void:
	var cede_size: Vector2 = _cede.plate.get_combined_minimum_size() if _cede != null else Vector2.ZERO
	var held: float = _service.service_fraction() if _service != null else 0.0
	var key: Array = [line, line.paused, chosen, held, size, UiTheme.user_scale, cede_size, TranslationServer.get_locale()]
	if key == _key:
		return
	_key = key
	# A long list of goods takes the prompt's place where no sin tempts: otherwise it covers the seller's face.
	var long_list: bool = line.cede_sin < 0 and line.choice_keys.size() > LONG_LIST
	box = layout(size, line, 0.0 if long_list else cede_size.y)
	if _cede != null:
		_cede.dock(box.cede_slot.position.y)
	queue_redraw()


func layout(view: Vector2, shown: TalkLine, cede_h: float) -> Layout:
	var out: Layout = null
	for shrink: float in SHRINKS:
		var unit: float = UiTheme.pixel_scale(view.y) * shrink
		# Clear of the stamina bar where there is room; very large text on a small screen may take its place.
		var floors: Array[float] = [(StaminaIndicator.BOTTOM_GAP + 10.0) * UiTheme.pixel_scale(view.y), view.y * EDGE]
		for bottom: float in floors:
			var side: float = (WoundIndicator.MARGIN_X * 2.0 + WoundIndicator.PLATE_W) * maxf(UiTheme.pixel_scale(view.y), 0.8)
			var own: float = minf(clampf(view.x - side * 2.0, view.x * NARROW_SHARE, DESIGN_W * unit), view.x * WIDE_SHARES[1])
			out = _clear_of_face(view, _build(view, shown, cede_h, unit, own, bottom))
			if _top_of(out) >= view.y * CALM_TOP:
				return out
			for share: float in WIDE_SHARES:
				out = _clear_of_face(view, _build(view, shown, cede_h, unit, maxf(own, minf(view.x * share, DESIGN_W * 1.8 * unit)), bottom))
				if _top_of(out) >= view.y * EDGE:
					return out
	return out


## The higher edge of what stands under the face.
static func _top_of(l: Layout) -> float:
	return l.whisper.position.y if l.whisper.has_area() and not l.overhead else l.plate.position.y


## Over a tall plate the whisper would lie across the face: then it stands above the head, if it has room there.
static func _clear_of_face(view: Vector2, l: Layout) -> Layout:
	if not l.whisper.has_area() or l.whisper.position.y >= view.y * CALM_TOP:
		return l
	var top: float = floorf(view.y * OVERHEAD)
	if top + l.whisper.size.y <= view.y * HEAD_TOP and l.plate.position.y >= view.y * HEAD_TOP:
		l.whisper.position.y = top
		l.overhead = true
	return l


func _build(view: Vector2, shown: TalkLine, cede_h: float, unit: float, width: float, bottom: float) -> Layout:
	var out: Layout = Layout.new()
	out.unit = unit
	out.name_fs = maxi(roundi(NAME_FS * unit), FONT_MIN)
	out.line_fs = maxi(roundi(LINE_FS * unit), FONT_MIN)
	out.answer_fs = maxi(roundi(ANSWER_FS * unit), FONT_MIN)
	out.whisper_fs = maxi(roundi(WHISPER_FS * unit), FONT_MIN)
	var font: Font = get_theme_default_font()
	var w: float = floorf(width)
	var x: float = floorf((view.x - w) * 0.5)
	var pad: Vector2 = Vector2(PAD_X, PAD_Y) * unit
	var inner: float = w - pad.x * 2.0
	var name_h: float = _text_height(font, tr(shown.name_key), inner, out.name_fs)
	var line_h: float = _text_height(font, tr(shown.text_key), inner, out.line_fs)
	var text_w: float = inner - (MARK_W + NUMBER_W + ROW_PAD) * unit
	var rows: Array[float] = []
	var under: float = 0.0
	for i: int in range(shown.choice_keys.size()):
		var row_h: float = _text_height(font, shown.row_text(i), text_w, out.answer_fs) + ROW_PAD * 2.0 * unit
		rows.append(row_h)
		under += row_h + ROW_GAP * unit
	if shown.standing > 0:
		under += STANDING_GAP * unit
	under = under + GAP * unit if not rows.is_empty() else (GO_ON_H + GAP) * unit
	var h: float = ceilf(pad.y * 2.0 + name_h + line_h + under)
	out.cede_slot = Rect2(x, floorf(view.y - bottom - cede_h), w, cede_h)
	out.plate = Rect2(x, floorf(out.cede_slot.position.y - GAP * unit - h), w, h)
	var at: Vector2 = out.plate.position + pad
	out.name_box = Rect2(at, Vector2(inner, name_h))
	at.y += name_h
	out.line_box = Rect2(at, Vector2(inner, line_h))
	at.y += line_h + GAP * unit
	for i: int in range(rows.size()):
		var row_h: float = rows[i]
		if shown.standing > 0 and i == rows.size() - shown.standing:
			at.y += STANDING_GAP * unit
		out.answers.append(Rect2(at, Vector2(inner, row_h)))
		out.answer_texts.append(Rect2(at + Vector2((MARK_W + NUMBER_W) * unit, ROW_PAD * unit), Vector2(text_w, row_h - ROW_PAD * 2.0 * unit)))
		at.y += row_h + ROW_GAP * unit
	if rows.is_empty():
		out.go_on = Rect2(out.plate.get_center().x - GO_ON_H * unit, at.y, GO_ON_H * 2.0 * unit, GO_ON_H * unit)
	if shown.whisper_key != &"":       # beside the red prompt, or Satan's voice over the line with none
		var margin: float = _whisper_margin(out)
		var said_h: float = _text_height(_italic, tr(shown.whisper_key), w - margin * 2.0, out.whisper_fs) + margin
		out.whisper = Rect2(x, floorf(out.plate.position.y - GAP * unit - said_h), w, said_h)
	return out


## The outline and the lean of the italic both reach past the words.
static func _whisper_margin(l: Layout) -> float:
	return WHISPER_OUTLINE * l.unit + WHISPER_REACH * float(l.whisper_fs)


static func _text_height(font: Font, text: String, width: float, font_size: int) -> float:
	return ceilf(font.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, width, font_size, -1, WRAP).y)


func _draw() -> void:
	if line == null or box == null:
		return
	var font: Font = get_theme_default_font()
	var u: float = box.unit
	draw_style_box(_plate_box, box.plate)
	_words(font, box.name_box, tr(line.name_key), box.name_fs, NAME_COLOUR, HORIZONTAL_ALIGNMENT_CENTER)
	_words(font, box.line_box, tr(line.text_key), box.line_fs, LINE_COLOUR, HORIZONTAL_ALIGNMENT_CENTER)
	for i: int in range(box.answers.size()):
		var row: Rect2 = box.answers[i]
		var words: Rect2 = box.answer_texts[i]
		var here: bool = i == chosen and not line.paused
		var colour: Color = WoodcutDraw.BONE if here else ANSWER_COLOUR
		if line.paused:
			colour.a = DIMMED
		var first_mid: float = words.position.y + font.get_height(box.answer_fs) * 0.5
		if here:
			# Told by shape, not by colour: a rule round the answer and a chisel gash pointing at it.
			draw_rect(row, WoodcutDraw.BONE, false, maxf(RULE_W * u, 1.5))
			WoodcutDraw.gash(self, Vector2(row.position.x + 4.0 * u, first_mid), Vector2(row.position.x + (MARK_W - 8.0) * u, first_mid), 8.0 * u,
					WoodcutDraw.BONE)
		_words(font, Rect2(Vector2(row.position.x + MARK_W * u, words.position.y), Vector2(NUMBER_W * u, words.size.y)), "%d" % (i + 1),
				box.answer_fs, colour, HORIZONTAL_ALIGNMENT_LEFT)
		_words(font, words, line.row_text(i), box.answer_fs, colour, HORIZONTAL_ALIGNMENT_LEFT)
	var held: float = _service.service_fraction() if _service != null else 0.0
	if held > 0.0:
		# A thin mark along the foot of the plate: how far the dressing of the wounds has got.
		draw_rect(Rect2(box.plate.position.x, box.plate.end.y - 3.0 * u, box.plate.size.x * held, 3.0 * u), WoodcutDraw.BONE_DIM)
	if box.go_on.has_area():
		var r: Rect2 = box.go_on
		draw_colored_polygon(PackedVector2Array([r.position, Vector2(r.get_center().x, r.position.y + r.size.y * 0.3),
				Vector2(r.end.x, r.position.y), Vector2(r.get_center().x, r.end.y)]), WoodcutDraw.BONE_DIM)
	if box.whisper.has_area() and (not line.paused or line.cede_sin < 0):     # a voice stays as long as its line
		var margin: float = _whisper_margin(box)
		var said: Rect2 = box.whisper.grow_individual(-margin, -margin * 0.5, -margin, -margin * 0.5)
		var at: Vector2 = said.position + Vector2(0.0, _italic.get_ascent(box.whisper_fs))
		var text: String = tr(line.whisper_key)
		draw_multiline_string_outline(_italic, at, text, HORIZONTAL_ALIGNMENT_CENTER, said.size.x, box.whisper_fs, -1,
				roundi(WHISPER_SHADE * u), Color(0.0, 0.0, 0.0, 0.5), WRAP)
		draw_multiline_string_outline(_italic, at, text, HORIZONTAL_ALIGNMENT_CENTER, said.size.x, box.whisper_fs, -1,
				maxi(roundi(WHISPER_OUTLINE * u), 4), Color(0.0, 0.0, 0.0, 0.92), WRAP)
		draw_multiline_string(_italic, at, text, HORIZONTAL_ALIGNMENT_CENTER, said.size.x, box.whisper_fs, -1, WoodcutDraw.BONE, WRAP)


func _words(font: Font, at: Rect2, text: String, font_size: int, colour: Color, align: HorizontalAlignment) -> void:
	draw_multiline_string(font, at.position + Vector2(0.0, font.get_ascent(font_size)), text, align, at.size.x, font_size, -1, colour, WRAP)
