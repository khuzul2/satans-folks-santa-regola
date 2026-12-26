class_name DifficultyDef
extends Resource
## The numbers of one difficulty level (game-design.md 8.9): content/rules/difficulty_easy|medium|hard.tres. Read through
## `Difficulty.now()` every time they are used, so that a change in the menu also reaches a fight under way.

@export var id: StringName
@export var stamina_cost_mult: float = 1.0       # on every stamina the player spends (Player.spend_stamina): half = twice the stamina
@export var cooldown_mult: float = 1.0           # on an enemy's attack_cooldown_s and jitter
@export var windup_mult: float = 1.0             # on an enemy's windup, never below the minimum of MotionRules
@export var melee_tokens: int = 2                # AttackCoordinator: how many may strike at once...
@export var fodder_tokens: int = 4
@export var ranged_tokens: int = 1
@export var muster_at_once: int = 3             # the watch mustered (P3-140): how many of it fight at once; the others wait
@export var blow_gap_s: float = 0.3              # least time between the hit windows of two different enemies
@export var block_mult: float = 1.0              # on block_chance (capped at BLOCK_CAP)
@export var combo_add: float = 0.0               # added to combo_chance
@export var health_mult: float = 1.0             # everything but fodder, at spawn
@export var severity_heavy_add: int = 0          # HEAVY enemy blows wound this much more (never over 3)
@export var pressure_window_mult: float = 1.0    # on AmbushTuning.pressure_window_s
@export var wave_wound_cap: int = 0              # 0 = AmbushTuning.wave_wound_cap
@export var manners_boldness: float = 0.7        # scales the chances of the special moves of the fighting manners
@export var mob_runner_frac: float = 0.25        # the Mob: this share of those standing run when the zealot falls...
@export var mob_break_share: float = 0.3         # ...and it breaks for good when this share or less of all its villagers still fight
