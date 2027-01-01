class_name JournalSheet
extends RefCounted
## Sets what stands in the journal (Journal.pages()) into pages of the held book, two to a spread (M3-17). Nothing is cut or lost: a
## block that does not fit goes to the next page, a long one breaks over pages line by line, and no heading stands alone at a foot.
## Spread 0 is the first page and the next lead; the map has a spread of its own; a kind of page starts on a new page.
## All positions are pixels of the ink picture (HeldBook.INK_SIZE) within the margins the held book leaves clear.

const FIRST_PAGES: int = 2                       # the first page and the lead: they must be the first spread
const TITLE_FONT: String = "res://assets/ui/fonts/unifrakturcook/UnifrakturCook-Bold.ttf"
const MARKS_DIR: String = "res://assets/forged/journal/"
const BODY_WEIGHT: int = 570
const BODY_PX: float = 67.0                      # +15 % on the sample writing of the held book's pictures
const HEAD_PX: float = 86.0
const TITLE_PX: float = 118.0
const SMALL_PX: float = 58.0
const LINE_STEP: float = 1.06
const HEAD_ROWS: int = 4                           # a head and the first lines under it, never split
const PARA_GAP: float = 0.34                     # shares of a line
const SUN_PX: float = 136.0
const DIVIDER_PX: float = 620.0
const TRUTH_MARK_PX: float = 190.0
const CROSS_PX: float = 66.0
const CAVE_PX: float = 300.0
## The first page before it runs over: (size of the writing, width of the cave under the title), tried in this order.
const FITS: Array[Vector2] = [Vector2(1.0, CAVE_PX), Vector2(1.0, 200.0), Vector2(0.92, 200.0), Vector2(0.85, 190.0), Vector2(0.85, 0.0),
		Vector2(0.79, 0.0)]
const PX_PER_CM: float = 80.0                    # the marks are drawn at this (tools/forge/journal/map/marks.py)
const TRUTH_MARKS: Dictionary[StringName, StringName] = {&"tru_names": &"folded_page", &"tru_chain": &"chain", &"tru_dose": &"jug",
		&"tru_letters": &"bird_foot", &"tru_voices": &"open_mouth"}

enum Map { NONE, LEFT, RIGHT }


class Row extends RefCounted:
	var items: Array[Dictionary] = []             # "x", "y" from the row's head; "text" + "fs" + "font", or "mark" + "size"
	var height: float = 0.0
	var keep: bool = false                        # stays on the page of the row after it
	var gap: bool = false                         # air: left out at the head of a page
	var sig: int = 0                              # which block it belongs to (0: a heading)


class Page extends RefCounted:
	var kind: StringName
	var map: Map = Map.NONE
	var items: Array[Dictionary] = []             # as a Row's, "y" from the head of the writing
	var sigs: Array[int] = []                     # the blocks that stand (partly) on it
	var height: float = 0.0


var pages: Array[Page] = []
var body: FontVariation
var title: Font
var scale: float = 1.0
var _textures: Dictionary[StringName, Texture2D] = {}    # the little pictures, held while the pages are: a canvas holds none

var _column: Vector2 = Vector2.ZERO
var _source: Array[JournalPage] = []             # what is still to be set, from `_next`
var _year: String = ""
var _next: int = -1                              # -1: the first spread is not set yet
var _map_done: bool = false


func _init(text_scale: float = 1.0) -> void:
	scale = clampf(text_scale, 0.75, 2.0)
	body = QuillHand.font(BODY_WEIGHT)
	title = load(TITLE_FONT)
	_column = column()


## The room for writing on a page, in pixels: the same on a left and a right page.
static func column() -> Vector2:
	var ink: Vector2 = Vector2(HeldBook.INK_SIZE)
	return Vector2(ink.x * (1.0 - HeldBook.MARGIN_INNER - HeldBook.MARGIN_OUTER), ink.y * (1.0 - HeldBook.MARGIN_TOP - HeldBook.MARGIN_BOTTOM))


## Where the writing of a left or right page begins.
static func origin(left: bool) -> Vector2:
	var ink: Vector2 = Vector2(HeldBook.INK_SIZE)
	return Vector2(ink.x * (HeldBook.MARGIN_OUTER if left else HeldBook.MARGIN_INNER), ink.y * HeldBook.MARGIN_TOP)


func spreads() -> int:
	return ceili(float(pages.size()) * 0.5)


## The first spread of a kind, or -1.
func spread_of(kind: StringName) -> int:
	for i: int in range(pages.size()):
		if pages[i].kind == kind:
			return floori(float(i) * 0.5)
	return -1


## Which block a piece of writing is: `ident` (JournalPage block "id": the text key and what is put into it) of the same kind under
## the same head, whatever page it lands on and in whatever language it is written.
static func sig_of(kind: StringName, context: String, ident: String) -> int:
	return maxi(hash("%s|%s|%s" % [kind, context, ident]), 1)


static func _ident(block: Dictionary) -> String:
	return str(block.get("id", block["text"]))


## `year`: the line under the title of the first page; it stands nowhere else.
static func lay_out(source: Array[JournalPage], year: String, text_scale: float = 1.0) -> JournalSheet:
	var sheet: JournalSheet = begin(source, year, text_scale)
	while sheet.step():
		pass
	return sheet


## The same a part at a time: `step()` until it says false. JournalReader spreads it over ticks.
static func begin(source: Array[JournalPage], year: String, text_scale: float = 1.0) -> JournalSheet:
	var sheet: JournalSheet = JournalSheet.new(text_scale)
	sheet._source = source
	sheet._year = year
	return sheet


## Sets the first spread, or one more kind of page. False when the book is whole.
func step() -> bool:
	if _next < 0:
		var by_kind: Dictionary[StringName, JournalPage] = {}
		for page: JournalPage in _source:
			by_kind[page.kind] = page
		_first_spread(by_kind[Journal.FIRST], by_kind[Journal.NEXT], _year)
		_next = 0
		return true
	while _next < _source.size():
		var page: JournalPage = _source[_next]
		_next += 1
		if page.kind == Journal.FIRST or page.kind == Journal.NEXT:
			continue
		if page.kind == Journal.DAYS:
			_add_map()
			_map_done = true
		_flow(page.kind, _rows_of(page), _new_page(page.kind))
		return true
	if not _map_done:
		_add_map()
		_map_done = true
	if pages.size() % 2 == 1:
		_new_page(&"")
	return false


func _add_map() -> void:
	if pages.size() % 2 == 1:
		_new_page(&"")
	_new_page(Journal.PLACES).map = Map.LEFT
	_new_page(Journal.PLACES).map = Map.RIGHT


func _new_page(kind: StringName) -> Page:
	var page: Page = Page.new()
	page.kind = kind
	pages.append(page)
	return page


## The first page and the lead. What does not fit on the first page even written small goes under the lead, never before it, and
## whole: a sentence is not broken off for the lead to stand in the middle of it.
func _first_spread(first: JournalPage, next: JournalPage, year: String) -> void:
	var rows: Array[Row] = []
	for fit: Vector2 in FITS:
		rows = _first_rows(first, year, fit.x, fit.y)
		if _height(rows) <= _column.y:
			break
	var left: Page = _new_page(Journal.FIRST)
	var fits: int = 0
	var height: float = 0.0
	while fits < rows.size() and height + rows[fits].height <= _column.y:
		height += rows[fits].height
		fits += 1
	if fits < rows.size() and rows[fits].sig != 0:
		var start: int = fits
		while start > 0 and rows[start - 1].sig == rows[fits].sig:
			start -= 1
		if start > 0 and rows.slice(0, start).any(func(r: Row) -> bool: return r.sig != 0):      # (a first page with nothing on it is worse)
			fits = start
	for row: Row in rows.slice(0, fits):
		_put(left, row)
	var over: Array[Row] = rows.slice(fits)
	var right: Page = _new_page(Journal.NEXT)
	var lead: Array[Row] = _rows_of(next)
	lead.append_array(over)
	_flow(Journal.NEXT, lead, right)


func _first_rows(page: JournalPage, year: String, step: float, cave: float) -> Array[Row]:
	var s: float = scale * step
	var rows: Array[Row] = []
	_text(rows, _tr(page.title_key), TITLE_PX * s, 0, {"font": &"title", "centre": true, "keep": true})
	_text(rows, year, SMALL_PX * s, 0, {"centre": true, "keep": true})
	if cave > 0.0:
		_mark_row(rows, &"cave", cave)
	_gap(rows, BODY_PX * s * 0.4)
	for block: Dictionary in page.blocks:
		var style: StringName = block["style"]
		var text: String = block["text"]
		var sig: int = sig_of(page.kind, "", _ident(block))
		_text(rows, text, BODY_PX * s, sig, {})
		if style == &"suns":
			var count: int = block["count"]
			_suns_row(rows, count, minf(SUN_PX * s, _column.x / 6.0), sig)
		_gap(rows, BODY_PX * s * PARA_GAP)
	return rows


func _rows_of(page: JournalPage) -> Array[Row]:
	var rows: Array[Row] = []
	var fs: float = BODY_PX * scale
	_text(rows, _tr(page.title_key), HEAD_PX * scale, 0, {"centre": true, "keep": true})
	_gap(rows, fs * 0.25).keep = true
	var context: String = ""                   # whose story, which day: the same words under another head are another block
	var entry: int = 0
	for i: int in range(page.blocks.size()):
		var block: Dictionary = page.blocks[i]
		var style: StringName = block["style"]
		var text: String = block["text"]
		var next: StringName = page.blocks[i + 1]["style"] if i + 1 < page.blocks.size() else &""
		var sig: int = sig_of(page.kind, context, _ident(block))
		if style == &"day" or style == &"name":
			context = _ident(block)
			if entry > 0:
				_gap(rows, fs * 0.2)
				if (page.kind == Journal.STORIES or page.kind == Journal.DAYS):
					_mark_row(rows, &"divider", DIVIDER_PX)
			entry += 1
			_text(rows, text, fs * (1.12 if style == &"name" else 1.0), sig_of(page.kind, "", _ident(block)), {"keep": true, "centre": style == &"day"})
			continue
		match style:
			&"truth":
				_truth_rows(rows, text, block, sig, next == &"aside")
			&"aside":
				_text(rows, text, SMALL_PX * scale, sig, {"indent": fs * 1.2})
				_gap(rows, fs * 0.55)
			&"dead":
				_text(rows, text, fs, sig, {"indent": CROSS_PX * scale * 1.3, "mark": &"cross", "mark_w": CROSS_PX * scale})
				_gap(rows, fs * PARA_GAP)
			_:
				var from: int = rows.size()
				_text(rows, text, fs, sig, {})
				_gap(rows, fs * PARA_GAP)
				if next == &"dead" or next == &"story":     # one person, one story: not broken while a page holds it
					for r: int in range(from, rows.size()):
						rows[r].keep = true
	return rows


## A Truth with its little picture beside the first lines of it.
func _truth_rows(rows: Array[Row], text: String, block: Dictionary, sig: int, keep_end: bool) -> void:
	var fs: int = roundi(BODY_PX * scale)
	var step: float = float(fs) * LINE_STEP
	var mark: StringName = TRUTH_MARKS.get(block.get("truth", &""), &"")
	var width: float = TRUTH_MARK_PX if mark != &"" else 0.0
	var size_px: Vector2 = _mark_size(mark, width) if mark != &"" else Vector2.ZERO
	var beside: int = ceili(size_px.y / step)
	var indent: float = width + (fs * 0.4 if mark != &"" else 0.0)
	var widths: PackedFloat32Array = PackedFloat32Array()
	for i: int in range(beside):
		widths.append(_column.x - indent)
	widths.append(_column.x)
	var lines: PackedStringArray = QuillHand.lines(body, text, fs, widths)
	var count: int = maxi(lines.size(), beside)
	for i: int in range(count):
		var row: Row = Row.new()
		row.height = step
		row.sig = sig
		row.keep = i < count - 1 or keep_end      # a Truth is not broken over two pages while one page holds it
		if i < lines.size():
			row.items.append({"x": indent if i < beside else 0.0, "y": 0.0, "text": lines[i], "fs": fs, "font": &"body", "sig": sig})
		if i == 0 and mark != &"":
			row.items.append({"x": 0.0, "y": step * 0.15, "mark": mark, "size": size_px, "sig": sig})
		rows.append(row)


## A paragraph as rows: its first two lines stay together and so do its last two.
func _text(rows: Array[Row], text: String, size_px: float, sig: int, how: Dictionary) -> void:
	if text.is_empty():
		return
	var fs: int = roundi(size_px)
	var font_name: StringName = how.get("font", &"body")
	var font: Font = title if font_name == &"title" else body
	var indent: float = how.get("indent", 0.0)
	var lines: PackedStringArray = QuillHand.lines(font, text, fs, PackedFloat32Array([_column.x - indent]))
	var step: float = float(fs) * LINE_STEP
	for i: int in range(lines.size()):
		var row: Row = Row.new()
		row.height = step
		row.sig = sig
		var keep: bool = how.get("keep", false)
		row.keep = keep or (i == 0 and lines.size() > 1) or i == lines.size() - 2
		var x: float = indent
		if how.get("centre", false):
			x = maxf((_column.x - QuillHand.wide(font, lines[i], fs)) * 0.5, 0.0)
		row.items.append({"x": x, "y": 0.0, "text": lines[i], "fs": fs, "font": font_name, "sig": sig})
		if i == 0 and how.has("mark"):
			var width: float = how["mark_w"]
			var mark: StringName = how["mark"]
			row.items.append({"x": 0.0, "y": 0.0, "mark": mark, "size": _mark_size(mark, width), "sig": sig})
			row.height = maxf(step, _mark_size(mark, width).y)
		rows.append(row)


func _suns_row(rows: Array[Row], count: int, each: float, sig: int) -> void:
	var row: Row = Row.new()
	row.height = each * 1.04
	row.sig = sig
	var n: int = clampi(count, 1, 6)
	var from: float = (_column.x - each * float(n)) * 0.5
	for i: int in range(n):
		var mark: StringName = StringName("sun_%d" % (i + 1))
		row.items.append({"x": from + each * float(i), "y": 0.0, "mark": mark, "size": Vector2(each, each), "sig": sig})
	if not rows.is_empty():
		rows.back().keep = true
	rows.append(row)


func _mark_row(rows: Array[Row], mark: StringName, width: float) -> void:
	var size_px: Vector2 = _mark_size(mark, width)
	var row: Row = Row.new()
	row.height = size_px.y + 8.0
	row.keep = true
	row.gap = mark == &"divider"                # a divider is air too: not at the head of a page
	row.items.append({"x": (_column.x - size_px.x) * 0.5, "y": 4.0, "mark": mark, "size": size_px})
	rows.append(row)


func _gap(rows: Array[Row], height: float) -> Row:
	var row: Row = Row.new()
	row.height = height
	row.gap = true
	rows.append(row)
	return row


func texture(mark: StringName) -> Texture2D:
	if not _textures.has(mark):
		_textures[mark] = load(MARKS_DIR + "mark_%s.png" % mark)
	return _textures[mark]


func _mark_size(mark: StringName, width: float) -> Vector2:
	var picture: Texture2D = texture(mark)
	return Vector2(width, width * float(picture.get_height()) / float(picture.get_width()))


static func _height(rows: Array[Row]) -> float:
	var out: float = 0.0
	var trailing: float = 0.0
	for row: Row in rows:
		if row.gap and row.items.is_empty():
			trailing += row.height
		else:
			out += trailing + row.height
			trailing = 0.0
	return out


## Rows onto pages from `page` on: rows that are kept together go together as long as a page can hold them.
func _flow(kind: StringName, rows: Array[Row], page: Page) -> void:
	var at: int = 0
	while at < rows.size():
		var end: int = at
		var chain: float = rows[at].height
		while rows[end].keep and end + 1 < rows.size():
			end += 1
			chain += rows[end].height
		var needed: float = chain
		if chain > _column.y:                  # more than a page holds: its head at least takes a few lines with it
			needed = _height(rows.slice(at, mini(at + HEAD_ROWS, end + 1)))
		if not page.items.is_empty() and page.height + needed > _column.y:
			page = _new_page(kind)
		for i: int in range(at, end + 1):
			var row: Row = rows[i]
			if row.gap and page.items.is_empty():
				continue
			if page.height + row.height > _column.y and not page.items.is_empty():
				if row.gap:
					continue
				page = _new_page(kind)
			_put(page, row)
		at = end + 1


func _put(page: Page, row: Row) -> void:
	for item: Dictionary in row.items:
		var placed: Dictionary = item.duplicate()
		var y: float = placed["y"]
		placed["y"] = y + page.height
		page.items.append(placed)
	page.height += row.height
	if row.sig != 0 and not page.sigs.has(row.sig):
		page.sigs.append(row.sig)


static func _tr(key: StringName) -> String:
	return "" if key == &"" else String(TranslationServer.translate(key))
