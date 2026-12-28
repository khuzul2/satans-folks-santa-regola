extends Node
## M3-02 proof: the picture of a conversation, the HUD alone over a flat dark and a flat light ground, in three states.
##   ... --path . res://tools/capture/dialogue_shots.tscn -- --out=<dir> [--size=1920x1080] [--scale=1.0]
## Made-up neutral words; no world, so it also runs on a software renderer.

const HUD: String = "res://scenes/ui/hud.tscn"
const GROUNDS: Dictionary[String, Color] = {"dark": Color(0.03, 0.035, 0.045), "light": Color(0.74, 0.74, 0.72)}
const LINE: String = "The well has been low since the frost. My mother used to say that the water goes where the dead are thirsty, and I did not believe her until this winter."
const ANSWERS: Array[String] = ["When did it begin?", "Who else draws from that well?", "Your mother was a sensible woman.", "Good day."]
const WHISPER: String = "She knows more than that. Make her say it."
const SETTLE_FRAMES: int = 45


## The service with no rules behind it: the talk on screen is made by hand.
class FakeTalks:
	extends TalkService

	func _ready() -> void:
		pass

	func _physics_process(_delta: float) -> void:
		pass

	func _exit_tree() -> void:
		talk = null
		super()


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	var out: String = "user://dialogue_shots"
	var size: Vector2i = Vector2i(1920, 1080)
	for raw: String in OS.get_cmdline_user_args():
		var parts: PackedStringArray = raw.trim_prefix("--").split("=")
		if parts.size() < 2:
			continue
		if parts[0] == "out":
			out = parts[1]
		elif parts[0] == "scale":
			UiTheme.user_scale = parts[1].to_float()
		elif parts[0] == "size":
			var wh: PackedStringArray = parts[1].split("x")
			size = Vector2i(wh[0].to_int(), wh[1].to_int())
	DirAccess.make_dir_recursive_absolute(out)
	Game.new_game(1)
	var view: SubViewport = SubViewport.new()
	view.size = size
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(view)
	var ground: ColorRect = ColorRect.new()
	ground.size = Vector2(size)
	view.add_child(ground)
	var talks: FakeTalks = FakeTalks.new()
	add_child(talks)
	var hud: CanvasLayer = (load(HUD) as PackedScene).instantiate() as CanvasLayer
	view.add_child(hud)
	for ground_name: String in GROUNDS:
		ground.color = GROUNDS[ground_name]
		for state: String in ["answers", "press", "temptation"]:
			var talk: Talk = Talk.new(DialogueDef.new())
			var said: TalkLine = TalkLine.new()
			said.name_key = &"The woman at the well"
			said.text_key = StringName(LINE)
			if state != "press":
				for a: String in ANSWERS:
					said.choice_keys.append(StringName(a))
			if state == "temptation":
				said.cede_sin = Enums.Sin.PRIDE
				said.whisper_key = StringName(WHISPER)
			talk.line = said
			talk.selected = 1 if state != "press" else 0
			talks.talk = talk
			talks.opened.emit(talk)
			if state == "temptation":
				Bus.cede_offered.emit(Enums.Sin.PRIDE, false)
			for i: int in range(SETTLE_FRAMES):
				await get_tree().process_frame
			await RenderingServer.frame_post_draw
			var file: String = out.path_join("%s_%s.png" % [state, ground_name])
			view.get_texture().get_image().save_png(file)
			print("[CAPTURE] shot %s" % file)
			talk.line = null
			talks.talk = null
			talk.closed.emit(&"end")
			Bus.cede_withdrawn.emit()
	UiTheme.user_scale = 1.0
	print("[CAPTURE] done")
	get_tree().quit()
