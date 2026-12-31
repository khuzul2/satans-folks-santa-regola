class_name QuillHand
extends RefCounted
## Words in the player's hand (JournalMap's names, JournalSheet's pages): every letter leans a little out of its line, and the quill runs
## dry and is dipped again. One QuillHand is one run of writing: `whim` makes it the same every time it is drawn.

const FONT_PATH: String = "res://assets/ui/fonts/ebgaramond/EBGaramond-Italic[wght].ttf"
const LETTER_DEG: float = 2.4                   # how much a single letter leans out of its line
const DRIES: float = 0.026                      # what one letter takes of the ink in the quill

var whim: int = 0
var full: float = 1.0                           # what the quill still holds
var floor_full: float = 0.70                    # the palest it gets before it is dipped again
var letters: int = 1 << 30                      # how many letters may still be written (for a name that is drawn in)


func _init(seed_of: int = 0) -> void:
	whim = seed_of


## The hand's font at the weight a quill would have.
static func font(weight: int) -> FontVariation:
	var out: FontVariation = FontVariation.new()
	out.base_font = load(FONT_PATH)
	out.variation_opentype = {"wght": weight}
	return out


## Writes `line` with its baseline starting at (x, y) of the frame `at`. Returns the x after it.
func write(on: CanvasItem, f: Font, line: String, at: Transform2D, x: float, y: float, fs: int, ink: Color) -> float:
	for i: int in line.length():
		if letters <= 0:
			break
		letters -= 1
		whim += 1
		var glyph: String = line[i]
		if glyph == " " and full < 0.90:
			full = 1.0
		var colour: Color = ink
		colour.a *= full
		full = maxf(full - DRIES, floor_full)
		var lie: Vector2 = Vector2(x, y + (_whim(whim, 1) * 0.022 + _whim(floori(float(whim) / 5.0), 2) * 0.022) * float(fs))
		on.draw_set_transform_matrix(at * Transform2D(deg_to_rad(_whim(whim, 3) * LETTER_DEG), Vector2.ONE * (1.0 + _whim(whim, 4) * 0.035), 0.0, lie))
		on.draw_char(f, Vector2.ZERO, glyph, fs, colour)
		x += f.get_char_size(line.unicode_at(i), fs).x + _whim(whim, 5) * 0.018 * float(fs)
	return x


## How wide a line stands on the page, written letter by letter.
static func wide(f: Font, line: String, fs: int) -> float:
	var out: float = 0.0
	for i: int in line.length():
		out += f.get_char_size(line.unicode_at(i), fs).x
	return out


## `words` broken into lines; `widths[n]` is the room of line n, the last one holds for all that follow. A word that is wider than
## a line is broken where it must be: nothing is ever lost.
static func lines(f: Font, words: String, fs: int, widths: PackedFloat32Array) -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	var line: String = ""
	for word: String in words.split(" ", false):
		var room: float = widths[mini(out.size(), widths.size() - 1)]
		var longer: String = word if line.is_empty() else line + " " + word
		if wide(f, longer, fs) <= room:
			line = longer
			continue
		if not line.is_empty():
			out.append(line)
			room = widths[mini(out.size(), widths.size() - 1)]
		while wide(f, word, fs) > room and word.length() > 1:
			var cut: int = word.length() - 1
			while cut > 1 and wide(f, word.left(cut), fs) > room:
				cut -= 1
			out.append(word.left(cut))
			word = word.substr(cut)
			room = widths[mini(out.size(), widths.size() - 1)]
		line = word
	if not line.is_empty():
		out.append(line)
	return out


## -1 to 1, always the same for the same letter of the same writing: an unsteady hand, but not one that moves while he reads.
static func _whim(letter: int, of_what: int) -> float:
	return float(hash(Vector2i(letter, of_what)) & 0xFFFF) / 32767.5 - 1.0
