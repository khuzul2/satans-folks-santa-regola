extends Node
## Autoload Content (architecture.md 5, 10). Loads every .tres under res://content/,
## indexed by `id`. Fails loudly (Log.error + push_error) on duplicate or missing ids.

const ROOT: String = "res://content"

var errors: Array[String] = []          # every failure so far, for tests and the validator
var revision: int = 0                   # goes up with every load: for tables built once per load
var _defs: Dictionary[StringName, Resource] = {}


func _ready() -> void:
	load_dir(ROOT)


## Clears the index and loads every .tres below `path`. Returns the number of definitions.
func load_dir(path: String, clear: bool = true) -> int:
	if clear:
		_defs.clear()
		errors.clear()
	var files: Array[String] = []
	_collect(path, files)
	files.sort()
	for f: String in files:
		_index_file(f)
	revision += 1
	Log.info(&"content", &"loaded", {"dir": path, "count": _defs.size()})
	return _defs.size()


func has_def(id: StringName) -> bool:
	return _defs.has(id)


func get_def(id: StringName) -> Resource:
	if not _defs.has(id):
		_fail("missing_id", {"id": id})
		return null
	return _defs[id]


func count() -> int:
	return _defs.size()


func ids() -> Array[StringName]:
	var out: Array[StringName] = []
	out.assign(_defs.keys())
	return out


## Every definition whose script is `script` or inherits from it.
func all_of(script: Script) -> Array[Resource]:
	var out: Array[Resource] = []
	var keys: Array[StringName] = ids()
	# A StringName sorts by its address in memory, which any new file or class may change: sort by the letters.
	keys.sort_custom(func(a: StringName, b: StringName) -> bool: return String(a) < String(b))
	for k: StringName in keys:
		var res: Resource = _defs[k]
		if _is_script(res, script):
			out.append(res)
	return out


func item(id: StringName) -> ItemDef:
	return get_def(id) as ItemDef


func weapon(id: StringName) -> WeaponDef:
	return get_def(id) as WeaponDef


func deed(id: StringName) -> DeedDef:
	return get_def(id) as DeedDef


func actor(id: StringName) -> ActorDef:
	return get_def(id) as ActorDef


func place(id: StringName) -> PlaceDef:
	return get_def(id) as PlaceDef


func mark_def(id: StringName) -> MarkDef:
	return get_def(id) as MarkDef


func truth(id: StringName) -> TruthDef:
	return get_def(id) as TruthDef


func dialogue(id: StringName) -> DialogueDef:
	return get_def(id) as DialogueDef


func ritual(id: StringName) -> RitualDef:
	return get_def(id) as RitualDef


func recipe(id: StringName) -> RecipeDef:
	return get_def(id) as RecipeDef


func schedule(id: StringName) -> ScheduleDef:
	return get_def(id) as ScheduleDef


func _is_script(res: Resource, script: Script) -> bool:
	var sv: Variant = res.get_script()
	var s: Script = null
	if sv is Script:
		s = sv
	while s != null:
		if s == script:
			return true
		s = s.get_base_script()
	return false


func _collect(dir_path: String, out: Array[String]) -> void:
	var dir: DirAccess = DirAccess.open(dir_path)
	if dir == null:
		return
	for sub: String in dir.get_directories():
		_collect(dir_path.path_join(sub), out)
	for f: String in dir.get_files():
		var name: String = f.trim_suffix(".remap")
		if name.ends_with(".tres"):
			out.append(dir_path.path_join(name))


func _index_file(path: String) -> void:
	var res: Resource = load(path)
	if res == null:
		_fail("load_failed", {"path": path})
		return
	var raw: Variant = res.get("id")
	if raw == null:
		return   # tuning resources and other id-less files are not indexed
	var id: StringName = StringName(str(raw))
	if id == &"":
		_fail("empty_id", {"path": path})
		return
	if _defs.has(id):
		_fail("duplicate_id", {"id": id, "path": path, "first": _defs[id].resource_path})
		return
	_defs[id] = res


func _fail(event: StringName, fields: Dictionary) -> void:
	Log.error(&"content", event, fields)
	errors.append(Log.last_line)
	push_error(Log.last_line)
