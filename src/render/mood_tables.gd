class_name MoodTables
extends Resource
## The baked colour tables of MoodGrade: day, the steps between, night. Made by tools/capture/bake_mood_tables.tscn from
## content/light/mood_tuning.tres. Bake again after a change of the grade's numbers or of MoodGrade.grade();
## tests/unit/render/test_mood_grade.gd fails while the file is stale.

const PATH: String = "res://content/light/mood_tables.res"

@export var fingerprint: String = ""                 # of the grade's numbers at bake time
@export var size: int = 0
@export var count: int = 0                           # tables, day first
@export var packed: PackedByteArray = PackedByteArray()   # all tables after each other, ZSTD

var _raw: PackedByteArray = PackedByteArray()


## The grade's numbers of `t` (every export of its "Grade" group) as one string.
static func fingerprint_of(t: MoodTuning) -> String:
	var parts: PackedStringArray = PackedStringArray()
	var in_grade: bool = false
	for p: Dictionary in t.get_property_list():
		var usage: int = p["usage"]
		var key: String = p["name"]
		if usage & PROPERTY_USAGE_GROUP:
			in_grade = key == "Grade"
		elif in_grade and usage & PROPERTY_USAGE_SCRIPT_VARIABLE:
			parts.append("%s=%s" % [key, var_to_str(t.get(key))])
	return ";".join(parts)


## The baked tables if they were made from these numbers, else null.
static func matching(t: MoodTuning) -> MoodTables:
	if not ResourceLoader.exists(PATH):
		return null
	var baked: MoodTables = load(PATH) as MoodTables
	if baked == null or baked.fingerprint != fingerprint_of(t):
		return null
	return baked


static func bake(t: MoodTuning) -> MoodTables:
	var out: MoodTables = MoodTables.new()
	var ends: Array[PackedInt32Array] = MoodGrade.build_tables(t)
	var steps: int = maxi(t.night_steps, 1)
	var all: PackedByteArray = PackedByteArray()
	for k: int in range(steps + 1):
		var table: PackedInt32Array = ends[0]
		if k >= steps:
			table = ends[1]
		elif k > 0:
			table = MoodGrade.blend_table(ends[0], ends[1], k * 256 / steps)
		all.append_array(table.to_byte_array())
	out.fingerprint = fingerprint_of(t)
	out.size = t.table_size
	out.count = steps + 1
	out.packed = all.compress(FileAccess.COMPRESSION_ZSTD)
	return out


## Table `k` (0 day, count - 1 night), RGBA8 texels as in MoodGrade.build_tables.
func table(k: int) -> PackedInt32Array:
	var bytes: int = size * size * size * 4
	if _raw.is_empty():
		_raw = packed.decompress(bytes * count, FileAccess.COMPRESSION_ZSTD)
	return _raw.slice(k * bytes, (k + 1) * bytes).to_int32_array()
