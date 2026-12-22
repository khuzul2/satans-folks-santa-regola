extends TestCase
## M2-13: the woodcut indicators. Nothing shows while unhurt and idle; each signal shows and hides its element.

const HUD: String = "res://scenes/ui/hud.tscn"

var _tree: SceneTree
var _hud: CanvasLayer
var _real_settings: Node = null
var _stand_in: Node = null


func before_each() -> void:
	_tree = Engine.get_main_loop() as SceneTree
	# A fresh run: an earlier test in this worker may have left Soul effects (Ire) or wounds behind.
	Game.new_game(1)
	Game.state.player.wound_points = 0
	Game.state.player.bleed_out_left_s = 0.0
	_hud = (load(HUD) as PackedScene).instantiate() as CanvasLayer
	_tree.root.add_child(_hud)
	await _frames(2)


func after_each() -> void:
	_restore_settings()                   # here, so that a script error in a test cannot leave the autoload renamed
	Soul.effect_ended.emit(CedeRules.IRE_SURGE)
	if _hud != null:
		_hud.queue_free()
		_hud = null
	await _frames(2)


func _frames(n: int) -> void:
	for i: int in range(n):
		await _tree.process_frame


func _all() -> Array[Control]:
	var out: Array[Control] = []
	for n: String in ["WoundIndicator", "StaminaIndicator", "ParryFlash", "CedePrompt", "IreVignette", "InteractPrompt"]:
		out.append(_hud.get_node(n) as Control)
	return out


func test_nothing_visible_unhurt_and_idle() -> void:
	await _frames(30)
	var wound: WoundIndicator = _hud.get_node("WoundIndicator") as WoundIndicator
	assert_false(wound.is_showing())
	assert_false((_hud.get_node("StaminaIndicator") as StaminaIndicator).is_showing())
	assert_false((_hud.get_node("ParryFlash") as ParryFlash).is_showing())
	assert_false((_hud.get_node("CedePrompt") as CedePrompt).is_showing())
	assert_false((_hud.get_node("IreVignette") as IreVignette).is_showing())
	assert_false((_hud.get_node("InteractPrompt") as InteractPrompt).is_showing())
	for c: Control in _all():
		assert_true(c.modulate.a < 0.01 or c is InteractPrompt or c is CedePrompt, "%s is invisible at rest" % c.name)


func test_wound_shows_per_tier_and_hides_when_unhurt() -> void:
	var wound: WoundIndicator = _hud.get_node("WoundIndicator") as WoundIndicator
	for pts: int in [2, 4, 6]:
		Bus.player_wounded.emit(pts, Game.tier_of(pts))
		await _frames(30)
		assert_true(wound.is_showing(), "wound %d shows" % pts)
		assert_eq(wound.tier, Game.tier_of(pts))
	Bus.player_wounded.emit(0, Enums.WoundTier.UNHURT)
	await _frames(80)
	assert_false(wound.is_showing())


func test_life_bar_reads_points_and_the_blood_bar() -> void:
	var wound: WoundIndicator = _hud.get_node("WoundIndicator") as WoundIndicator
	assert_almost(wound.life(), 1.0, 0.001, "unhurt is a full bar")
	Game.state.player.wound_points = 3
	wound.blood = 0.5
	assert_almost(wound.level(), 3.5, 0.001, "points plus the used part of the next bar")
	assert_almost(wound.life(), 1.0 - 3.5 / 9.0, 0.001)
	Game.state.player.wound_points = 9
	wound.blood = 1.0
	assert_almost(wound.life(), 0.0, 0.001, "dead is an empty bar")
	var total: float = 0.0
	for pts: float in WoundIndicator.SEG_POINTS:
		total += pts
	assert_almost(total, WoundIndicator.MAX_POINTS, 0.001, "the five segments span the nine points")
	assert_eq(WoundIndicator.SEGMENTS.size(), 5)


func test_losing_a_tier_flares_and_tells_the_effect() -> void:
	var wound: WoundIndicator = _hud.get_node("WoundIndicator") as WoundIndicator
	Game.state.player.wound_points = 3
	Bus.player_wounded.emit(3, Enums.WoundTier.MINOR)
	assert_almost(wound.pulse, 1.0, 0.001, "a worse tier pulses the plate")
	assert_almost(wound.vignette, 1.0, 0.05, "and washes the screen edges (full unless flashes are reduced)")
	await _frames(40)
	assert_true(wound.fx_alpha > 0.9, "the line about the tier is told")
	assert_eq(wound.fx_text, tr(&"WOUND_FX_MINOR"))
	assert_eq(wound.tier, Enums.WoundTier.MINOR)
	# a better tier: no flare
	wound.pulse = 0.0
	wound.vignette = 0.0
	Game.state.player.wound_points = 1
	Bus.player_wounded.emit(1, Enums.WoundTier.GLANCING)
	assert_almost(wound.pulse, 0.0, 0.001, "healing does not flare")
	assert_almost(wound.vignette, 0.0, 0.001)


func test_the_bandage_line_says_when_and_what() -> void:
	var wound: WoundIndicator = _hud.get_node("WoundIndicator") as WoundIndicator
	Game.state.player.bandage_charge = 2
	Game.state.player.wound_points = 4
	Bus.player_wounded.emit(4, Enums.WoundTier.MINOR)
	await _frames(20)
	assert_true(wound.can_bind, "a wound and a bandage: binding is possible")
	assert_true(wound.bind_line.begins_with("Hold ["), "the line names the key: %s" % wound.bind_line)
	assert_eq(wound.bandages, 2)
	Game.state.player.bandage_charge = 0
	await _frames(20)
	assert_false(wound.can_bind, "no bandage: dim")
	assert_eq(wound.bind_line, tr(&"BANDAGE_NONE"))
	Game.state.player.bandage_charge = 1
	Game.state.player.wound_points = 8
	Game.state.player.bleed_out_left_s = 30.0
	Bus.player_wounded.emit(8, Enums.WoundTier.GRIEVOUS)
	await _frames(20)
	assert_true(wound.bind_line.contains("Major"), "the Grievous bandage says where it leads: %s" % wound.bind_line)
	assert_true(wound.fx_alpha > 0.9, "the Grievous line stays while bleeding out")


func test_grievous_countdown_follows_bleed_out_and_bandage_shows() -> void:
	var wound: WoundIndicator = _hud.get_node("WoundIndicator") as WoundIndicator
	Game.state.player.bleed_out_left_s = 45.0
	Bus.player_wounded.emit(8, Enums.WoundTier.GRIEVOUS)
	await _frames(30)
	assert_almost(wound.bleed_fraction, 1.0, 0.01)
	Game.state.player.bleed_out_left_s = 11.25
	await _frames(3)
	assert_almost(wound.bleed_fraction, 0.25, 0.01)
	Bus.bandage_progress.emit(0.5)
	assert_almost(wound.bandage_ratio, 0.5, 0.001)
	Bus.bandage_progress.emit(1.0)
	assert_almost(wound.bandage_ratio, 0.0, 0.001, "a finished bandage clears the arc")
	Game.state.player.bleed_out_left_s = 0.0
	Bus.player_wounded.emit(5, Enums.WoundTier.MAJOR)
	assert_false(wound.is_processing(), "no per-frame work once not Grievous")


func test_bandage_alone_shows_and_hides() -> void:
	var wound: WoundIndicator = _hud.get_node("WoundIndicator") as WoundIndicator
	Bus.bandage_progress.emit(0.4)
	await _frames(30)
	assert_true(wound.is_showing())
	Bus.bandage_progress.emit(0.0)
	await _frames(80)
	assert_false(wound.is_showing())


func test_stamina_shows_when_spent_winded_flag_and_fades_when_full() -> void:
	var bar: StaminaIndicator = _hud.get_node("StaminaIndicator") as StaminaIndicator
	Bus.stamina_changed.emit(0.6, false)
	await _frames(30)
	assert_true(bar.is_showing())
	assert_false(bar.winded)
	Bus.stamina_changed.emit(0.1, true)
	await _frames(5)
	assert_true(bar.winded)
	assert_true(bar.is_showing())
	Bus.stamina_changed.emit(1.0, false)
	await _frames(80)
	assert_false(bar.is_showing())


func test_parry_flash_is_brief() -> void:
	var flash: ParryFlash = _hud.get_node("ParryFlash") as ParryFlash
	Bus.parry_landed.emit(Vector3.ZERO)
	await _frames(4)
	assert_true(flash.is_showing())
	await _frames(40)
	assert_false(flash.is_showing())


func test_cede_prompt_shows_sin_and_key_and_hides_on_withdraw() -> void:
	var prompt: CedePrompt = _hud.get_node("CedePrompt") as CedePrompt
	Bus.cede_offered.emit(Enums.Sin.LUST, false)
	await _frames(30)
	assert_true(prompt.is_showing())
	assert_true(prompt.label.text.contains("Lust"), prompt.label.text)
	assert_true(prompt.label.text.contains("[" + InteractPrompt.key_for(InputActions.CEDE) + "]"), prompt.label.text)
	assert_false(prompt.label.text.contains("Brink"))
	Bus.cede_offered.emit(Enums.Sin.IRE, true)
	await _frames(2)
	assert_true(prompt.label.text.contains("Brink"), prompt.label.text)
	Bus.cede_withdrawn.emit()
	await _frames(80)
	assert_false(prompt.is_showing())


func test_ire_vignette_follows_soul_effect_signals() -> void:
	var v: IreVignette = _hud.get_node("IreVignette") as IreVignette
	Soul.effect_started.emit(&"ire_trail")
	await _frames(30)
	assert_false(v.is_showing(), "other effects do not draw the vignette")
	Soul.effect_started.emit(CedeRules.IRE_SURGE)
	await _frames(30)
	assert_true(v.is_showing())
	Soul.effect_ended.emit(CedeRules.IRE_SURGE)
	await _frames(120)
	assert_false(v.is_showing())


## VIS-15 (owner, 2026-12-22): the flash for a worse wound is dark and has no hue; Cede is the only red thing on screen.
func test_wound_flash_is_dark_with_no_hue_under_the_interface() -> void:
	var c: Color = WoundIndicator.VIGNETTE_COLOUR
	assert_almost(c.r, c.g, 0.0001, "no hue")
	assert_almost(c.g, c.b, 0.0001, "no hue")
	assert_true(c.r < 0.06, "near black")
	var wound: WoundIndicator = _hud.get_node("WoundIndicator") as WoundIndicator
	var layer: CanvasLayer = wound.flash.get_parent() as CanvasLayer
	assert_true(layer.layer < _hud.layer and layer.layer < WaveDirector.SUBTITLE_LAYER and layer.layer < YardController.HINT_LAYER,
			"no interface is darkened by the flash")
	_hud.visible = false
	assert_false(layer.visible, "the flash hides with the HUD")
	_hud.visible = true
	assert_true(layer.visible)


func test_wound_flash_plays_and_ends() -> void:
	await _flash_plays_and_ends(false)


func test_wound_flash_plays_and_ends_gentler_with_reduce_flash() -> void:
	# Settings is a stub without the key yet: a stand-in with it takes its place for this test.
	_real_settings = _tree.root.get_node("Settings")
	var script: GDScript = GDScript.new()
	script.source_code = "extends Node\nvar reduce_flash: bool = true\n"
	script.reload()
	_stand_in = Node.new()
	_stand_in.set_script(script)
	_real_settings.name = "SettingsAside"
	_stand_in.name = "Settings"
	_tree.root.add_child(_stand_in)
	assert_true(IreVignette.reduced_flash())
	await _flash_plays_and_ends(true)


func _restore_settings() -> void:
	if _stand_in != null:
		_tree.root.remove_child(_stand_in)
		_stand_in.free()
		_stand_in = null
	if _real_settings != null:
		_real_settings.name = "Settings"
		_real_settings = null


## The first wound from unhurt is the one a player most needs to notice: full strength while the plate is still invisible.
func test_first_wound_flashes_at_full_strength_before_the_plate_has_faded_in() -> void:
	var wound: WoundIndicator = _hud.get_node("WoundIndicator") as WoundIndicator
	Game.state.player.wound_points = 1
	Bus.player_wounded.emit(1, Enums.WoundTier.GLANCING)
	# both fades held at their first instant, so that a slow frame cannot move them
	wound._tween.kill()
	wound._pulse_tween.kill()
	await _frames(2)
	assert_almost(wound.modulate.a, 0.0, 0.001, "the plate has not faded in yet")
	assert_almost(wound.drawn_dim, WoundIndicator.DIP, 0.001, "the dim is drawn in full")
	assert_almost(wound.drawn_edge, WoundIndicator.VIGNETTE_STRENGTH, 0.001, "and so are the edges")
	# healed while it runs: nothing is left on screen
	Game.state.player.wound_points = 0
	Bus.player_wounded.emit(0, Enums.WoundTier.UNHURT)
	await _frames(2)
	assert_almost(wound.drawn_dim, 0.0, 0.001)
	assert_almost(wound.drawn_edge, 0.0, 0.001)


## A wound found on a load shows the plate and no flash.
func test_a_wound_found_on_load_does_not_flash() -> void:
	Game.state.player.wound_points = 4
	var hud: CanvasLayer = (load(HUD) as PackedScene).instantiate() as CanvasLayer
	_tree.root.add_child(hud)
	await _frames(3)
	var wound: WoundIndicator = hud.get_node("WoundIndicator") as WoundIndicator
	assert_eq(wound.tier, Enums.WoundTier.MINOR)
	assert_almost(wound.vignette, 0.0, 0.001)
	assert_almost(wound.drawn_dim, 0.0, 0.001)
	assert_almost(wound.drawn_edge, 0.0, 0.001)
	hud.queue_free()


func _flash_plays_and_ends(soft: bool) -> void:
	var wound: WoundIndicator = _hud.get_node("WoundIndicator") as WoundIndicator
	Game.state.player.wound_points = 3
	Bus.player_wounded.emit(3, Enums.WoundTier.MINOR)
	var peak: float = WoundIndicator.SOFT_PEAK if soft else 1.0
	assert_almost(wound.vignette, peak, 0.05, "the flash starts at its peak")
	assert_almost(wound.dip(), WoundIndicator.DIP_SOFT if soft else WoundIndicator.DIP, 0.03, "and the view dips with it")
	await _tree.create_timer(0.9).timeout
	assert_true(wound.vignette > 0.0, "the edge is still there")
	assert_almost(wound.dip(), 0.0, 0.0001, "the dip is short")
	await _tree.create_timer(WoundIndicator.VIGNETTE_S * 1.4 - 0.9 + 0.3).timeout
	assert_almost(wound.vignette, 0.0, 0.001, "the flash ends")
	assert_almost(wound.dip(), 0.0, 0.0001)
