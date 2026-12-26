extends TestCase
## night_capture --nofilm: the film pass stays off, also after its own frame.

const CAPTURE: String = "res://tools/capture/night_capture.gd"

var _was: int = 0


func before_each() -> void:
	_was = Settings.film_grain


func after_each() -> void:
	Settings.film_grain = _was


func test_film_off_keeps_the_film_pass_hidden() -> void:
	Settings.film_grain = Settings.FILM_STRONG
	var pass_layer: FilmPass = FilmPass.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(pass_layer)
	assert_true(pass_layer.visible, "drawn with the grain on")
	var script: GDScript = load(CAPTURE) as GDScript
	script.call(&"film_off")
	pass_layer.advance(0.1, false)
	assert_false(pass_layer.visible)
	pass_layer.get_parent().remove_child(pass_layer)
	pass_layer.free()
