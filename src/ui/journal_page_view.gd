class_name JournalPageView
extends Control
## The ink of one written page of the journal (JournalSheet.Page), alone on nothing, for the picture the held book lays on its
## paper. What has not been read yet is written in fresher, darker ink.

const INK: Color = Color(0.085, 0.042, 0.022, 1.0)
const FRESH: Color = Color(0.035, 0.015, 0.01, 1.0)
const HAND_SHADER: String = "res://shaders/journal_hand.gdshader"
const INK_FLOOR: float = 0.82                    # the palest a letter gets: a page is read, a name on the map is only seen
const MARK_TINT: Color = Color(1.0, 1.0, 1.0, 0.92)

var page: JournalSheet.Page
var sheet: JournalSheet
var left: bool = true
var fresh: Dictionary[int, bool] = {}


func _init(p_sheet: JournalSheet = null, p_page: JournalSheet.Page = null, p_left: bool = true, p_fresh: Dictionary[int, bool] = {}) -> void:
	sheet = p_sheet
	page = p_page
	left = p_left
	fresh = p_fresh
	size = Vector2(HeldBook.INK_SIZE)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var words: Control = Control.new()           # the words are written in the hand's ink, the little pictures are drawn as they are
	words.size = size
	words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var hand: ShaderMaterial = ShaderMaterial.new()
	hand.shader = load(HAND_SHADER)
	words.material = hand
	words.draw.connect(_draw_words.bind(words))
	add_child(words)


func _draw() -> void:
	if page == null:
		return
	var from: Vector2 = JournalSheet.origin(left)
	for item: Dictionary in page.items:
		if not item.has("mark"):
			continue
		var mark: StringName = item["mark"]
		var texture: Texture2D = sheet.texture(mark)
		var x: float = item["x"]
		var y: float = item["y"]
		var mark_size: Vector2 = item["size"]
		var sig: int = item.get("sig", 0)
		var new: bool = fresh.has(sig)
		draw_texture_rect(texture, Rect2(from + Vector2(x, y), mark_size), false, Color.WHITE if new else MARK_TINT)


func _draw_words(on: Control) -> void:
	if page == null:
		return
	var from: Vector2 = JournalSheet.origin(left)
	for item: Dictionary in page.items:
		if item.has("mark"):
			continue
		var x: float = item["x"]
		var y: float = item["y"]
		var sig: int = item.get("sig", 0)
		var new: bool = fresh.has(sig)
		var text: String = item["text"]
		var fs: int = item["fs"]
		var font: Font = sheet.title if item["font"] == &"title" else sheet.body
		var writing: QuillHand = QuillHand.new(hash(text) % 100003)
		writing.floor_full = 0.95 if new else INK_FLOOR
		var base: Transform2D = Transform2D(0.0, from + Vector2(x, y + font.get_ascent(fs) * 0.92))
		writing.write(on, font, text, base, 0.0, 0.0, fs, FRESH if new else INK)
	on.draw_set_transform(Vector2.ZERO)
