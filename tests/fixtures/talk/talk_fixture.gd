class_name TalkFixture
extends RefCounted
## The made-up conversations of the talk tests: built from tests/fixtures/talk/*.json by the real builder into the user's
## folder and added to Content. A made-up waking talk stands in for its speaker's real one. `unload` puts Content back.

const SOURCE: String = "res://tests/fixtures/talk"
const OUT: String = "user://talk_fixture"


static func load_all() -> Array[String]:
	var build: DialogueBuild = DialogueBuild.new()
	if not build.build_dir(SOURCE):
		return build.errors
	DirAccess.make_dir_recursive_absolute(OUT)
	for f: String in build.files:
		FileAccess.open(OUT.path_join(f), FileAccess.WRITE).store_string(build.files[f])
	Content.load_dir(OUT, false)
	_put_aside_the_real_ones()
	return []


static func _put_aside_the_real_ones() -> void:
	var taken: Array[StringName] = []
	for res: Resource in Content.all_of(DialogueDef):
		var made_up: DialogueDef = res as DialogueDef
		if String(made_up.id).begins_with("dlg_test") and not made_up.dream:
			taken.append(made_up.npc_id)
	for res: Resource in Content.all_of(DialogueDef):
		var real: DialogueDef = res as DialogueDef
		if not String(real.id).begins_with("dlg_test") and not real.dream and taken.has(real.npc_id):
			Content._defs.erase(real.id)


static func unload() -> void:
	Content.load_dir(Content.ROOT)


static func def(id: StringName) -> DialogueDef:
	return Content.get_def(id) as DialogueDef
