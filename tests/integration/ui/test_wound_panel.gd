extends TestCase
## VIS-5: the wound plate reads: text of 24 px or more at 1080p, everything inside the plate without overlaps for every tier, no red
## and no orange in it, and the Cede prompt the only red plate.

const HUD: String = "res://scenes/ui/hud.tscn"
const SCREENS: Array[Vector2] = [Vector2(1920.0, 1080.0), Vector2(1280.0, 720.0)]
const MIN_TEXT_PX: float = 24.0                  # art-direction.md 12, at 1080p
const POINTS: Array[int] = [0, 1, 2, 3, 4, 5, 6, 7, 8]

var _tree: SceneTree
var _hud: CanvasLayer
var _wound: WoundIndicator


func before_each() -> void:
	_tree = Engine.get_main_loop() as SceneTree
	Game.new_game(1)
	Game.state.player.wound_points = 0
	Game.state.player.bleed_out_left_s = 0.0
	_hud = (load(HUD) as PackedScene).instantiate() as CanvasLayer
	_tree.root.add_child(_hud)
	_wound = _hud.get_node("WoundIndicator") as WoundIndicator
	await _frames(2)


func after_each() -> void:
	if _hud != null:
		_hud.queue_free()
		_hud = null
	await _frames(2)


func _frames(n: int) -> void:
	for i: int in range(n):
		await _tree.process_frame


## The plate as the player would have it at `points`, with `bandages`, and `line` under the bar ("" keeps the plate's own).
func _set_wound(points: int, bandages: int, line: String) -> void:
	Game.state.player.wound_points = points
	Game.state.player.bandage_charge = bandages
	Game.state.player.bleed_out_left_s = 45.0 if Game.tier_of(points) == Enums.WoundTier.GRIEVOUS else 0.0
	Bus.player_wounded.emit(points, Game.tier_of(points))
	await _frames(12)                                # the plate polls the player ten times a second
	_wound._poll()
	if line != "":
		_wound.hint = line


## Every line the bandage row can say, the longest durations included (a mark can stretch the hold to a fraction).
func _lines() -> Array[String]:
	return ["", tr(&"BANDAGE_NONE"), tr(&"BANDAGE_TONIGHT"), tr(&"WOUND_BIND") % ["H", "5.2"],
			tr(&"WOUND_BIND_GRIEVOUS") % ["Space", "13"]]


func test_text_is_large_enough_and_fits_the_plate_for_every_tier() -> void:
	for points: int in POINTS:
		for line: String in _lines():
			await _set_wound(points, 3 if line == "" else 0, line)
			for screen: Vector2 in SCREENS:
				_check_layout(screen, "%d points, '%s', %d px high" % [points, line, int(screen.y)])


func _check_layout(screen: Vector2, what: String) -> void:
	var panel: WoundIndicator.PanelLayout = _wound.panel_layout(screen)
	var scale: float = screen.y / 1080.0
	var bar: Rect2 = panel.bar.grow_individual(0.0, WoundIndicator.BAR_STAND * scale, 0.0, 0.0)
	assert_true(Rect2(Vector2.ZERO, screen).encloses(panel.plate), "the plate is on screen: " + what)
	assert_true(panel.plate.encloses(panel.roll), "the roll is in the plate: " + what)
	assert_true(panel.plate.encloses(bar), "the bar is in the plate: " + what)
	assert_false(panel.roll.intersects(bar), "the roll clears the bar: " + what)
	var font: Font = _wound.get_theme_default_font()
	for i: int in range(panel.rows.size()):
		var row: WoundIndicator.TextRow = panel.rows[i]
		assert_true(float(row.font_size) >= MIN_TEXT_PX * scale, "%d px text: %s" % [row.font_size, what])
		assert_true(panel.plate.encloses(row.rect), "'%s' is in the plate: %s" % [row.text, what])
		var wrapped: Vector2 = font.get_multiline_string_size(row.text, HORIZONTAL_ALIGNMENT_LEFT, row.rect.size.x + 1.0, row.font_size)
		assert_true(wrapped.x <= row.rect.size.x + 1.0 and wrapped.y <= row.rect.size.y + 1.0, "'%s' is not clipped: %s" % [row.text, what])
		assert_false(row.rect.intersects(bar), "'%s' clears the bar: %s" % [row.text, what])
		assert_false(row.rect.intersects(panel.roll), "'%s' clears the roll: %s" % [row.text, what])
		for j: int in range(i + 1, panel.rows.size()):
			assert_false(row.rect.intersects(panel.rows[j].rect), "'%s' clears '%s': %s" % [row.text, panel.rows[j].text, what])


## Red or orange: a saturated colour whose hue is between magenta-red and amber.
func _is_red(c: Color) -> bool:
	return c.s > 0.35 and c.v > 0.15 and (c.h < 0.11 or c.h > 0.9)


## Every colour in a constant, however deep in arrays and dictionaries.
func _colours_in(value: Variant) -> Array[Color]:
	var out: Array[Color] = []
	if value is Color:
		out.append(value)
	elif value is Array:
		var items: Array = value
		for item: Variant in items:
			out.append_array(_colours_in(item))
	elif value is Dictionary:
		var d: Dictionary = value
		for k: Variant in d:
			out.append_array(_colours_in(k))
			out.append_array(_colours_in(d[k]))
	elif value is PackedColorArray:
		var packed: PackedColorArray = value
		for c: Color in packed:
			out.append(c)
	return out


func test_no_red_or_orange_in_the_plate() -> void:
	var colours: Dictionary = (WoundIndicator as Script).get_script_constant_map()
	colours.merge((WoodcutDraw as Script).get_script_constant_map())
	var seen: int = 0
	for key: String in colours:
		if key != "VIGNETTE_COLOUR":                                       # the screen edges are not the plate
			for c: Color in _colours_in(colours[key]):                       # arrays and dictionaries too
				assert_false(_is_red(c), "%s holds no red" % key)
				seen += 1
	assert_true(seen >= 5, "the plate's colours are all named constants")
	for line: String in FileAccess.get_file_as_string("res://src/ui/wound_indicator.gd").split("\n"):
		if line.contains("Color(") and not line.begins_with("const "):
			assert_true(line.contains("Color(VIGNETTE_COLOUR"), "no colour made up outside the constants: " + line.strip_edges())
	for points: int in POINTS:
		await _set_wound(points, 3, "")
		for pulse: float in [0.0, 0.5, 1.0]:                             # the flare of a lost tier too
			_wound.pulse = pulse
			for row: WoundIndicator.TextRow in _wound.panel_layout(SCREENS[0]).rows:
				assert_false(_is_red(row.colour), "'%s' is not red (%d points, pulse %.1f)" % [row.text, points, pulse])


func test_tiers_differ_without_colour() -> void:
	for i: int in range(1, WoundIndicator.SEG_HATCH.size()):
		assert_true(WoundIndicator.SEG_HATCH[i] > WoundIndicator.SEG_HATCH[i - 1], "a worse tier is hatched more densely")


func test_cede_is_the_only_red_plate() -> void:
	var cede: CedePrompt = _hud.get_node("CedePrompt") as CedePrompt
	var box: StyleBoxFlat = cede.plate.get_theme_stylebox(&"panel") as StyleBoxFlat
	assert_true(_is_red(box.bg_color), "a red plate")
	assert_almost(box.bg_color.a, 1.0, 0.001, "solid")
	for plate: HoldPlate in [(_hud.get_node("BandagePrompt") as BandagePrompt).plate, (_hud.get_node("IreVignette") as IreVignette).plate]:
		var other: StyleBoxFlat = plate.get_theme_stylebox(&"panel") as StyleBoxFlat
		assert_false(_is_red(other.bg_color) or _is_red(other.border_color), "no other red plate")


func test_the_bandage_line_takes_key_and_seconds_from_the_game() -> void:
	var combat: CombatTuning = load(WoundIndicator.COMBAT_TUNING) as CombatTuning
	var wounds: WoundTuning = load(WoundIndicator.WOUND_TUNING) as WoundTuning
	var key: String = InteractPrompt.key_for(InputActions.BANDAGE)
	await _set_wound(4, 2, "")
	assert_eq(_wound.bind_line, tr(&"WOUND_BIND") % [key, WoundIndicator.seconds_text(wounds.bandage_light_s)])
	await _set_wound(8, 2, "")
	assert_eq(_wound.bind_line, tr(&"WOUND_BIND_GRIEVOUS") % [key, WoundIndicator.seconds_text(combat.bandage_s)])
	assert_eq(Game.tier_of(WoundTrack.bandage_result_points(combat)), Enums.WoundTier.MAJOR, "the line's promise: Major")
	assert_eq(WoundIndicator.seconds_text(5.2), "5.2")
	assert_eq(WoundIndicator.seconds_text(13.0), "13")


func test_the_plate_redraws_only_when_something_shown_changes() -> void:
	await _set_wound(8, 3, "")
	await _frames(150)                                # the flare and the telling are over
	Game.state.player.bleed_out_left_s = 30.9
	await _frames(20)
	var draws: Array[int] = [0, 0]                    # the plate (bar), its face (border, words, roll)
	_wound.draw.connect(func() -> void: draws[0] += 1)
	var face: Control = _wound.get_child(0) as Control
	face.draw.connect(func() -> void: draws[1] += 1)
	for i: int in range(30):
		Game.state.player.bleed_out_left_s = 30.9 - 0.02 * i          # the same whole second shown
		await _tree.process_frame
	assert_eq(draws[0], 0, "nothing shown changed, nothing redrawn")
	assert_eq(draws[1], 0)
	assert_almost(_wound.bleed_fraction, (30.9 - 0.02 * 29) / 45.0, 0.001, "the fraction still follows")
	_wound.fx_alpha = 0.5
	await _frames(2)
	assert_eq(draws[0], 0, "the telling alone draws nothing")
	Game.state.player.bleed_out_left_s = 29.5
	await _frames(2)
	assert_eq(draws[0], 1, "a new second: one redraw")
	assert_eq(draws[1], 1, "and the words with it")
	Bus.bandage_progress.emit(0.01)
	await _frames(2)
	Bus.bandage_progress.emit(0.02)
	await _frames(2)
	assert_eq(draws[0], 3, "the bar follows the bandaging")
	assert_eq(draws[1], 1, "the words and the border do not")


func test_cede_plate_is_centred_for_both_texts_at_both_sizes() -> void:
	for screen: Vector2 in SCREENS:
		var view: SubViewport = SubViewport.new()
		view.size = Vector2i(screen)
		_tree.root.add_child(view)
		var hud: CanvasLayer = (load(HUD) as PackedScene).instantiate() as CanvasLayer
		view.add_child(hud)
		await _frames(2)
		var cede: CedePrompt = hud.get_node("CedePrompt") as CedePrompt
		for brink: bool in [false, true, false]:
			Bus.cede_offered.emit(Enums.Sin.IRE, brink)
			await _frames(3)
			var r: Rect2 = cede.plate.get_global_rect()
			assert_almost(r.get_center().x, screen.x * 0.5, 1.0, "centred, brink %s, %d px: %s" % [brink, int(screen.y), str(r)])
		Bus.cede_withdrawn.emit()
		view.queue_free()
		await _frames(2)


func test_hold_plates_are_centred_at_both_sizes() -> void:
	for screen: Vector2 in SCREENS:
		var view: SubViewport = SubViewport.new()
		view.size = Vector2i(screen)
		_tree.root.add_child(view)
		var hud: CanvasLayer = (load(HUD) as PackedScene).instantiate() as CanvasLayer
		view.add_child(hud)
		await _frames(2)
		var bind: HoldPlate = (hud.get_node("BandagePrompt") as BandagePrompt).plate
		var ire: HoldPlate = (hud.get_node("IreVignette") as IreVignette).plate
		Bus.bandage_progress.emit(0.5)
		ire.visible = true
		for plate: HoldPlate in [bind, ire]:
			for line: String in ["", "a much longer line than the plate had before", "short"]:
				if line != "":
					plate.set_line(line)
				await _frames(3)
				var r: Rect2 = plate.get_global_rect()
				assert_almost(r.get_center().x, screen.x * 0.5, 1.0, "centred, '%s', %d px: %s" % [plate.label.text, int(screen.y), str(r)])
		Bus.bandage_progress.emit(0.0)
		view.queue_free()
		await _frames(2)
