class_name CombatArena
extends Node3D
## Root of scenes/arenas/combat_arena.tscn: a night yard to prove melee in (M2-03). Run it alone with
##   python tools/gd.py play --background res://scenes/arenas/combat_arena.tscn
## (add `--quit-after-s=20` after the scene to leave by itself). It holds the clock at night, puts the player on the
## spawn with the five slice melee weapons on keys 1 to 5 and bow, crossbow and throwing knives on 6 to 8 (and the wheel), and lets the lantern do the lighting.

const PLAYER_SCENE: String = "res://scenes/player/player.tscn"
const WEAPON_IDS: Array[StringName] = [&"wpn_knife", &"wpn_pitchfork", &"wpn_club", &"wpn_handaxe", &"wpn_sword",
		&"wpn_bow", &"wpn_crossbow", &"wpn_throwing_knife"]
## Ammunition the arena hands out (the ranged weapons are on keys 6 to 8): item id -> count.
const AMMO: Dictionary[StringName, int] = {&"itm_arrow": 12, &"itm_bolt": 8, &"itm_throwing_knife": 6}
const HOLD: StringName = &"combat_arena"

@export var spawn_player: bool = true
@export var hour: float = 23.0
@export var start_weapon: int = 4
@export var give_ammo: bool = true

var player: Player
var _quit_left: float = -1.0


func _ready() -> void:
	Clock.set_hour(hour)
	Clock.hold(HOLD, true)
	for raw: String in OS.get_cmdline_user_args():
		if raw.begins_with("--quit-after-s="):
			_quit_left = raw.trim_prefix("--quit-after-s=").to_float()
	if spawn_player:
		player = spawn()


func spawn() -> Player:
	var p: Player = (load(PLAYER_SCENE) as PackedScene).instantiate() as Player
	add_child(p)
	p.global_position = ($PlayerSpawn as Marker3D).global_position
	p.input.capture_mouse(true)
	p.combat.set_loadout(loadout(), start_weapon)
	if give_ammo:
		for item: StringName in AMMO:
			var have: int = Game.state.player.items[item] if Game.state.player.items.has(item) else 0
			if have < AMMO[item]:
				Game.add_item(item, AMMO[item] - have)
	return p


static func loadout() -> Array[WeaponDef]:
	var list: Array[WeaponDef] = []
	for id: StringName in WEAPON_IDS:
		list.append(Content.weapon(id))
	return list


func _exit_tree() -> void:
	Clock.hold(HOLD, false)


func _process(delta: float) -> void:
	if _quit_left < 0.0:
		return
	_quit_left -= delta
	if _quit_left <= 0.0:
		get_tree().quit()
