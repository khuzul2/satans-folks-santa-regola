class_name TalkFixture
extends RefCounted
## The made-up conversations of the talk tests: built from tests/fixtures/talk/*.json by the real builder into the user's
## folder and added to Content. `unload` puts Content back.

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
	return []


static func unload() -> void:
	Content.load_dir(Content.ROOT)


static func def(id: StringName) -> DialogueDef:
	return Content.get_def(id) as DialogueDef
