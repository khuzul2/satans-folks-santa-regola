class_name MusicLibrary
extends RefCounted
## The track table (content/audio/music_table.json) and the streams. The files are the composer's own and
## private: they are in assets/audio/music/ on the build machine only, so a missing file is normal and silent.
## Streams load on a thread when first wanted and are let go after a while without use.

const TABLE_PATH: String = "res://content/audio/music_table.json"
const DIR: String = "res://assets/audio/music/"

## Tests: `func(id: StringName) -> AudioStream` (null = the file is missing) replaces the disk.
var source: Callable = Callable()

var _tracks: Dictionary[StringName, Dictionary] = {}
var _streams: Dictionary[StringName, AudioStream] = {}
var _loading: Dictionary[StringName, String] = {}
var _idle_s: Dictionary[StringName, float] = {}
var _sample_rate: float = 48000.0


func _init(table_path: String = TABLE_PATH) -> void:
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(table_path))
	if not data is Dictionary:
		push_error("MusicLibrary: cannot read %s" % table_path)
		return
	var root: Dictionary = data
	_sample_rate = JsonUtil.get_float(root, "sample_rate", 48000.0)
	for v: Variant in JsonUtil.get_array(root, "tracks"):
		var row: Dictionary = v
		_tracks[JsonUtil.get_sname(row, "id")] = row


func ids() -> Array[StringName]:
	var out: Array[StringName] = []
	out.assign(_tracks.keys())
	out.sort_custom(func(a: StringName, b: StringName) -> bool: return String(a) < String(b))      # by name: StringName's own order is where it happens to lie in memory
	return out


func row(id: StringName) -> Dictionary:
	return _tracks[id] if _tracks.has(id) else {}


## True when the file is there to be played.
func has(id: StringName) -> bool:
	if not _tracks.has(id):
		return false
	if source.is_valid():
		return source.call(id) != null
	return ResourceLoader.exists(path(id))


func path(id: StringName) -> String:
	return DIR + JsonUtil.get_string(row(id), "file")


func missing() -> Array[StringName]:
	var out: Array[StringName] = []
	for id: StringName in ids():
		if not has(id):
			out.append(id)
	return out


func loops(id: StringName) -> bool:
	return JsonUtil.get_bool(row(id), "loop")


func positional(id: StringName) -> bool:
	return JsonUtil.get_bool(row(id), "positional")


func gain_db(id: StringName) -> float:
	return JsonUtil.get_float(row(id), "gain_db")


func bus(id: StringName) -> StringName:
	return StringName(JsonUtil.get_string(row(id), "bus", "Music"))


func seconds(id: StringName) -> float:
	return JsonUtil.get_float(row(id), "seconds")


func loop_start_s(id: StringName) -> float:
	return JsonUtil.get_float(row(id), "loop_start_sample") / _sample_rate


## Where a sin piece turns to its collapse, -1 for tracks without one.
func collapse_s(id: StringName) -> float:
	if not row(id).has("collapse_from_sample"):
		return -1.0
	return JsonUtil.get_float(row(id), "collapse_from_sample") / _sample_rate


## Asks for the stream (nothing happens for a missing file).
func request(id: StringName) -> void:
	if _streams.has(id) or _loading.has(id) or not has(id):
		return
	_idle_s[id] = 0.0
	if source.is_valid():
		var s: AudioStream = source.call(id)
		_store(id, s)
		return
	if ResourceLoader.load_threaded_request(path(id)) == OK:
		_loading[id] = path(id)


## The stream once it is loaded, null before that (and for a missing file). Never blocks.
func stream(id: StringName) -> AudioStream:
	if _streams.has(id):
		_idle_s[id] = 0.0
		return _streams[id]
	request(id)
	if _loading.has(id):
		var status: ResourceLoader.ThreadLoadStatus = ResourceLoader.load_threaded_get_status(_loading[id])
		if status == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			return null
		var res: AudioStream = null
		if status == ResourceLoader.THREAD_LOAD_LOADED:
			res = ResourceLoader.load_threaded_get(_loading[id]) as AudioStream
		_loading.erase(id)
		if res != null:
			_store(id, res)
	return _streams[id] if _streams.has(id) else null


func is_loaded(id: StringName) -> bool:
	return _streams.has(id)


## Lets go of streams unused for `after_s` seconds; `keep` are in use.
func release_unused(delta: float, after_s: float, keep: Array[StringName]) -> void:
	for id: StringName in _streams.keys():
		if keep.has(id):
			_idle_s[id] = 0.0
			continue
		_idle_s[id] += delta
		if _idle_s[id] >= after_s:
			_streams.erase(id)
			_idle_s.erase(id)


## Waits for loads still under way (on the way out of the tree).
func drain() -> void:
	for id: StringName in _loading:
		ResourceLoader.load_threaded_get(_loading[id])
	_loading.clear()


func _store(id: StringName, s: AudioStream) -> void:
	var ogg: AudioStreamOggVorbis = s as AudioStreamOggVorbis
	if ogg != null:
		ogg.loop = loops(id)
		ogg.loop_offset = loop_start_s(id)
	_streams[id] = s
