class_name PlayerIre
extends RefCounted
## The player's side of Ire (game-design.md 4, 8.2). Soul owns the Cede, its 12 s window and the modifiers; this class
##  - offers the Cede while a fight is being lost (wound points at ire_offer_from_points or more, in combat): the prompt is
##    Soul.offer_cede -> Bus.cede_offered, the CedePrompt and IreVignette (HUD) do the rest;
##  - makes the Cede when the cede action is pressed (Soul.cede; a Cede at the Brink is Surrender and ends the run);
##  - drops the stagger the Cede finds the player in and fills the stamina bar (no longer winded);
##  - leaves the player spent when the surge ends (stamina to ire_exhausted_stamina; Soul keeps the regeneration at 0 for
##    4 s and half for 20 s);
##  - lays the blood trail (BloodTrail) while the surge and the 60 s trail window run.
## Damage x2 comes from Soul.modifier(&"melee_damage") through PlayerCombat; stagger 0 from Soul.modifier(&"stagger_taken");
## the cheaper stamina from Soul.modifier(&"stamina_cost") in Player.spend_stamina, which also lifts the wound cap.

signal surged()
signal spent()

var player: Player
var wounds: PlayerWounds
var tuning: WoundTuning
var offered: bool = false
var hold_s: float = 0.0                 # how long the Cede key has been held while the prompt is up
var needs_release: bool = false         # the Cede key was down for another sin's prompt: it must come up first
var surges: int = 0
var exhaustions: int = 0
var _trail: BloodTrail
var _last_pos: Vector3 = Vector3.ZERO
var _have_last: bool = false
var _since_drop_m: float = 0.0


func _init(owner_player: Player, w: PlayerWounds, trail: BloodTrail) -> void:
	player = owner_player
	wounds = w
	tuning = w.tuning
	_trail = trail
	Soul.effect_started.connect(_on_effect_started)
	Soul.effect_ended.connect(_on_effect_ended)


func release() -> void:
	if Soul.effect_started.is_connected(_on_effect_started):
		Soul.effect_started.disconnect(_on_effect_started)
	if Soul.effect_ended.is_connected(_on_effect_ended):
		Soul.effect_ended.disconnect(_on_effect_ended)
	if offered:
		Soul.withdraw_cede()
		offered = false


func is_active() -> bool:
	return Soul.is_in_ire()


## The fight is being lost: badly wounded and still fighting.
func is_losing() -> bool:
	return not wounds.dead and wounds.points() >= tuning.ire_offer_from_points \
			and wounds.since_combat_s <= tuning.ire_offer_hold_s


func context() -> CedeContext:
	var ctx: CedeContext = CedeContext.new()
	ctx.situation = Enums.CedeSituation.COMBAT
	ctx.position = player.global_position
	return ctx


## Once per physics frame. `cede_held`: the cede action is down this frame (the Cede is made after a hold, not a tap).
func tick(delta: float, cede_held: bool) -> void:
	_tick_offer(delta, cede_held)
	_tick_trail()


## Takes the offer back (the player is down or dead): the prompt goes and the hold starts over.
func withdraw() -> void:
	hold_s = 0.0
	if offered:
		offered = false
		Soul.withdraw_cede()


## 0 to 1: how much of the hold the key has made.
func hold_fraction() -> float:
	return clampf(hold_s / maxf(tuning.ire_cede_hold_s, 0.01), 0.0, 1.0) if offered else 0.0


func _tick_offer(delta: float, cede_held: bool) -> void:
	if is_losing() and not Soul.is_in_ire():
		offered = Soul.offer_cede(Enums.Sin.IRE, context())
	elif offered:
		offered = false
		Soul.withdraw_cede()
	if not cede_held:
		needs_release = false
	if offered and cede_held and not needs_release:
		hold_s += delta
		if hold_s >= tuning.ire_cede_hold_s:
			hold_s = 0.0
			cede()
	else:
		hold_s = 0.0


## Cedes to Ire now (the prompt is up). Returns Soul's answer.
func cede() -> CedeResult:
	var r: CedeResult = Soul.cede(Enums.Sin.IRE, context())
	if r.ok:
		offered = false
		Soul.withdraw_cede()
	return r


func _on_effect_started(effect_id: StringName) -> void:
	if effect_id != CedeRules.IRE_SURGE:
		return
	surges += 1
	wounds.stagger_left = 0.0
	player.refill_stamina()
	player.cancel_bandage_for_ire()
	if player.state_id == PlayerFsm.Id.STAGGER:
		player.request_state(PlayerFsm.Id.FREE)
	surged.emit()


func _on_effect_ended(effect_id: StringName) -> void:
	if effect_id != CedeRules.IRE_SURGE:
		return
	exhaustions += 1
	player.stamina.value = minf(player.stamina.value, tuning.ire_exhausted_stamina)
	player.stamina.since_spend = 0.0
	if player.stamina.value <= 0.0:
		player.stamina.winded_left = player.tuning.winded_s
	spent.emit()


func _tick_trail() -> void:
	if _trail == null:
		return
	var laying: bool = Soul.is_in_ire() or Soul.is_effect_active(CedeRules.IRE_TRAIL)
	var here: Vector3 = player.global_position
	if not laying:
		_have_last = false
		return
	if not _have_last:
		_have_last = true
		_last_pos = here
		_since_drop_m = tuning.trail_spacing_m          # a drop at once
	_since_drop_m += here.distance_to(_last_pos)
	_last_pos = here
	if _since_drop_m >= tuning.trail_spacing_m:
		_since_drop_m = 0.0
		_trail.add(here, BloodTrail.SOURCE_IRE)
		BloodFx.pool(here, tuning.drip_radius_m * 1.3)
