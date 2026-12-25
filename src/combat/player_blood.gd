class_name PlayerBlood
extends RefCounted
## The blood on the player (game-design.md 6, "Blood"): a melee blow of theirs that draws blood adds it, up to 1; the well, the inn's
## basin and rain or storm out of doors take it off; never drizzle. It lives in Game.state.player.blood (saved) and shows on the arms.
## How much is in content/rules/village.tres; how long the rain takes in content/rules/standing.tres.

const STANDING_PATH: String = "res://content/rules/standing.tres"
const MOST: float = 1.0

var player: Player
var tuning: VillageTuning
var _rain_s: float = 0.0
var _shown: float = -1.0
var _rig: FpRig = null


func _init(owner_player: Player) -> void:
	player = owner_player
	tuning = load(VillageTuning.PATH) as VillageTuning
	_rain_s = (load(STANDING_PATH) as StandingTuning).blood_wash_rain_s


## How a weapon's blow draws it (as PlayerCombat throws its blood).
static func kind_of(tags: int) -> BloodFx.Kind:
	if (tags & Enums.TAG_BLUNT) != 0:
		return BloodFx.Kind.BLUNT
	if (tags & Enums.TAG_PIERCE) != 0 and (tags & Enums.TAG_SLASH) == 0:
		return BloodFx.Kind.PIERCE
	return BloodFx.Kind.SLASH


## What one blow adds. `kind` as BloodFx throws it: a cut most, a stab less, a club little; a killing blow more.
func gain(kind: BloodFx.Kind, killed: bool) -> float:
	var out: float = tuning.blood_cut
	if kind == BloodFx.Kind.BLUNT:
		out = tuning.blood_blunt
	elif kind == BloodFx.Kind.PIERCE:
		out = tuning.blood_pierce
	return out * (tuning.blood_kill_mult if killed else 1.0)


## A melee blow of the player's drew blood from `target`. Children (game-design.md 12.3) and bodies without blood give none.
func struck(target: Node, kind: BloodFx.Kind, killed: bool) -> void:
	if target.has_method(&"is_child") and target.call(&"is_child") == true:
		return
	var actor: CombatActor = target as CombatActor
	if actor != null and tuning.bloodless.has(String(actor.actor_def.id)):
		return
	Game.set_blood(minf(Game.state.player.blood + gain(kind, killed), MOST))


## Clean: the player, the weapon and whatever the rig holds.
func wash() -> void:
	Game.set_blood(0.0)
	if player.combat != null and player.combat.rig != null:
		BloodFx.wash(player.combat.rig)
	_show()


func tick(delta: float) -> void:
	var blood: float = Game.state.player.blood
	if blood > 0.0 and _in_washing_rain():
		var left: float = maxf(minf(blood, MOST) - delta / maxf(_rain_s, 0.001), 0.0)
		if left <= 0.0:
			wash()
		else:
			Game.set_blood(left)
	_show()


func _in_washing_rain() -> bool:
	var weather: WeatherSystem = player.get_tree().get_first_node_in_group(WeatherSystem.GROUP) as WeatherSystem
	return weather != null and weather.is_raining() and not weather.is_indoors() and not IndoorZone.player_is_indoors()


## The arms carry it (the skin shader's blood_amount). The blade has its own blood (BloodFx) and is wiped clean by `wash`.
func _show() -> void:
	var rig: FpRig = player.combat.rig if player.combat != null else null
	if rig == null or rig.arms == null:
		return
	var blood: float = clampf(Game.state.player.blood, 0.0, MOST)
	if rig == _rig and is_equal_approx(blood, _shown):
		return
	_rig = rig
	_shown = blood
	rig.arms.show_blood(blood * tuning.blood_arms_max, tuning.blood_arms_dry)
