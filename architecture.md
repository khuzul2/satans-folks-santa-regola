# Architecture: Satan's Folks: Santa Regola

How the game is built: tools, rules, contracts, data and tests. Design values come from [game-design.md](game-design.md), assets and look from [art-direction.md](art-direction.md), tasks from [implementation-plan.md](implementation-plan.md).

**If documents disagree:** game-design.md decides behaviour, this file decides code, art-direction.md decides assets. Report the conflict; do not pick silently.

---

## 1. Facts verified on this machine (2026-12-17)

These were tested, not assumed. They explain several rules below.

| Finding | Consequence |
|---|---|
| Godot `4.7.stable.official.5b4e0cb0f`, Blender `5.3.0`, Python 3.14, ffmpeg 9, git-lfs 3.7.1 are installed | Versions are pinned to these |
| **`godot` on the path is a wrapper script** that prefers a copy on Google Drive. Stopping the wrapper after a timeout leaves the real Godot running (tested) | Start `%USERPROFILE%\bin\godot47\Godot_v4.7-stable_win64_console.exe` directly, or the path in `GODOT_BIN`, and kill the whole process tree |
| Blender 5.1 and 5.3 are both installed, neither is on the path | Use `C:\Program Files\Blender Foundation\Blender 5.3\blender.exe`, or `BLENDER_BIN` |
| Blender's glTF export flips V in every UV channel: 0.2 arrives as 0.8 | The forge writes `1 − value` into `UV2.y` (§6.4) |
| `core.autocrlf` is on for the whole machine; `git worktree add` in a repository without a commit gives an empty folder | `.gitattributes` forces LF; the first commit comes before any worktree |
| **A run whose script fails can still exit with code 0.** With `--quit-after`, a script error gave exit 0 | Never trust the exit code alone. Use `tools/gd.py` (§12.1), which also scans the log for `SCRIPT ERROR` and `Parse Error` |
| Without `--quit-after`, a failed script leaves Godot running forever | Every run has both a timeout and `--quit-after` |
| A new `class_name` is unknown until `godot --headless --path . --import` has run. The cache in `.godot/` is not in git | Run import after every checkout, merge, new worktree or new class |
| Autoload names do not resolve in `--script` runs; they do in scene runs | Tests and tools that touch autoloads run as **scenes** |
| `trait` is a reserved word in GDScript | The code says `mark` (`SatanicMark`, `mark_gained`). Design text keeps "trait" |
| With strict typing, `x := 3`, `for k in list` and `variant as Type` are errors | §3 |
| Godot's importer strips `_Loop` from clip names and makes those clips loop: `Walk_Loop` becomes `Walk` | Use the imported names |
| Bodies, hair and animation libraries share one 65-bone skeleton; clips play without retargeting, hands within 2–4 cm and feet within 8 cm | §6.5 |
| One mesh, with a segment id in UV2 and an instance uniform, can hide a limb or show only that limb | §6.4 |
| `HeightMapShape3D` with `NAN` heights leaves real holes under Jolt | Crypts and cave sit under the terrain (§8.2) |
| Forward+ screenshots work unattended from the command line on this GPU, not with `--headless` | §12.3 |

## 2. Toolchain

| Part | Choice |
|---|---|
| Engine | Godot 4.7 stable, Forward+, Vulkan, Jolt Physics, AgX tonemapper |
| Language | Strictly typed GDScript. Rust (gdext) only after profiling proves a CPU bottleneck and the human agrees |
| 3D processing | Blender 5.3, headless, deterministic Python scripts in `tools/forge/` |
| Interactive 3D | Blender MCP and Tripo3D, both optional (§13.2). No task may depend on them without a fallback |
| Other tools | Python 3.14 with numpy and Pillow; ffmpeg |
| Third-party Godot addons | None. Anything needed is written here, so every agent can read it |
| Version control | `https://github.com/khuzul2/satans-folks-santa-regola` (public), branch `main`. Git LFS for `.glb .png .jpg .exr .ogg .wav .blend .res .scn`. `* text=auto eol=lf`, `core.longpaths` on |

## 3. GDScript rules

In `project.godot`, `[debug]`: `gdscript/warnings/` set to **2 (error)** for `untyped_declaration`, `inferred_declaration`, `unsafe_method_access`, `unsafe_property_access`, `unsafe_cast`, `unsafe_call_argument`. These are the union of the GDD's two lists plus the last one.

```gdscript
var speed: float = 3.2                                  # never :=
for item: ItemDef in items:                             # loop variables are typed
var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]   # typed assignment, not "as"
var body: Node3D = scene.instantiate() as Node3D        # "as" is fine on objects
var level: int = roundi(value)                          # no int(variant)
```

- Every script that is referenced by another has a `class_name`. File name is the snake_case of it.
- Pure rules live in `RefCounted` classes under `src/rules/` and never touch nodes, time, input or global state. They take values and return values, which makes them testable in milliseconds.
- No `get_node("../..")`, no string-built paths, no `call("name")`. Use `@export` references, groups from `GroupNames`, and signals.
- No magic numbers for balance in code. They live in `content/rules/*.tres`.
- Random numbers come only from `Rng.stream(name)` (§5). Never `randf()`.
- Player-facing text goes through `tr()` with keys. Text lives in `content_src/text/<role>.csv` (columns `key,en`), one file per role, with keys like `ITM_GARLIC_NAME`.
- No parameter or variable is called `sin`, `sign` or another built-in function name: that is a warning. Say `sin_id`.

## 4. Repository layout and ownership

```
project.godot  default_bus_layout.tres  tasks.csv
game-design.md  art-direction.md  architecture.md  implementation-plan.md
src/
  autoload/       the ten autoloads of §5. Audio and Saves are thin: they call src/audio/ and src/meta/
  contracts/      enums, data classes, state classes, Resource scripts
  rules/          pure logic, one file per system: shadow_rules.gd, wound_track.gd…
  player/  combat/
  ai/  fauna/
  world/          chunks, streaming, weather, doors, locks, interactables
  render/         WorldEnvironmentController, LampRegistry, PerfProbe
  social/         dialogue, truths, errands
  craft/          alchemy, rituals, harvesting, economy, evidence
  meta/           saving, legacy, Fate Roll, endings, slice
  ui/             indicators, journal, menus
  audio/
content/          .tres data, one folder per type (§10)
content_src/      sources compiled into content/ and assets/:
                  characters/ materials/ models/ world/ dialogue/ ui/ text/ assets/manifest/
scenes/
  main.tscn  actors/  player/  props/  arenas/  ui/  world/chunks/  world/poi/
shaders/
assets/
  library/        untouched copies from the asset library, original names
  forged/         outputs of tools/forge
  audio/  ui/
inbox/            files the human downloaded, not in git, hidden from Godot by a .gdignore
tools/
  gd.py           the only way to run Godot (§12.1)
  forge/  import/  audio/  capture/  validate/  world/
tests/
  framework/  unit/<role>/  integration/<role>/  sim/  perf/  golden/
```

**Who may change what** is defined in one place only: the table in implementation-plan.md §2. Everyone may read everything. A point of interest is its own scene, so each scene has exactly one owner at a time. **Chunk scenes are generated and never edited by hand** (§8.1).

Godot writes `.uid` files next to scripts: commit them. Commit `.import` files. Never commit `.godot/`, `builds/`, `captures/`, `inbox/`.

## 5. Autoloads and contracts

Ten autoloads, loaded in this order. Nothing else may be global.

| # | Autoload | Responsibility |
|---|---|---|
| 1 | `Log` | Structured log lines `[SYSTEM] event key=value`, parsed by tests |
| 2 | `Settings` | Video (with display mode: Windowed, Windowed full screen or Full screen; gamma, contrast, motion blur and the film texture: preset and Custom sliders), audio (master, music and effects volume: the `Master`, `Music` and `Sfx` buses; `Drone` sends to `Music`, `Ambience`, `World`, `Voice`, `UI`, `Bells` and `Combat` send to `Sfx`, and combat ducks only those child buses), input, accessibility; `user://settings.cfg` |
| 3 | `Bus` | Signals only, no state |
| 4 | `Rng` | `stream(name: StringName) -> RandomNumberGenerator`, seeded from `hash([valley_seed, run_number, name])`. Stream states are saved, so a restart does not repeat the same luck |
| 5 | `Content` | Loads and indexes all `content/` resources by id; fails loudly on duplicates or missing ids |
| 6 | `Game` | Holds the single `GameState` (§9); the only object that is saved |
| 7 | `Clock` | In-game time, phases, bells, holding the clock in the Dream and on the last night |
| 8 | `Soul` | Shadow, Sin, Standing, marks and temptation: applies `src/rules/` to `Game.state`. (The *Fate Roll* is something else: it lives in `src/meta/`) |
| 9 | `Saves` | Auto-save, load, legacy handover |
| 10 | `Audio` | Buses, ambience layers, one-shots, barks |

**Rule of flow:** a system changes state only by calling a method on the owner of that state. The owner updates `Game.state`, then emits on `Bus`. Listeners react; they never change the sender's state.

**Services** (`WitnessService`, `PerceptionService`, `AttackCoordinator`, `WorldStreamer`, `MicletDirector`…) are not autoloads. They are nodes under `main.tscn`, and each has `static func current() -> <its class>`, which returns null in tests that do not need it.

### 5.1 Signals (`src/autoload/bus.gd`)

```gdscript
signal phase_changed(phase: Enums.Phase)
signal bell_rang(bell: Enums.Bell)
signal day_started(day: int)
signal deed_committed(deed: Deed)
signal shadow_changed(old_level: int, new_level: int)
signal sin_ceded(sin_id: Enums.Sin, value: int, forced: bool)
signal brink_reached(sin_id: Enums.Sin)
signal temptation_started(sin_id: Enums.Sin, band_width: float)
signal temptation_ended(sin_id: Enums.Sin, passed: bool)
signal cede_offered(sin_id: Enums.Sin, at_brink: bool)
signal cede_withdrawn()
signal mark_gained(mark_id: StringName, stage: int)
signal standing_changed(standing: float, status: int)
signal player_wounded(points: int, tier: Enums.WoundTier)
signal bandage_progress(ratio: float)
signal stamina_changed(ratio: float, winded: bool)
signal parry_landed(position: Vector3)
signal suspicion_changed(level: float, direction: Vector3)   # the highest observer
signal focus_changed(prompt_key: StringName)                 # empty = nothing in reach
signal weather_changed(weather: Enums.Weather)
signal actor_damaged(actor_id: StringName, hit: HitResult)
signal actor_died(actor_id: StringName, killer_id: StringName, witnesses: int)
signal noise_made(position: Vector3, radius: float, source_id: StringName)
signal evidence_found(evidence: Evidence, finder_id: StringName)
signal truth_found(truth_id: StringName)
signal truth_spoken(truth_id: StringName, elder_id: StringName)
signal item_changed(item_id: StringName, count: int)
signal ritual_finished(ritual_id: StringName, success: bool)
signal dialogue_started(npc_id: StringName)
signal dialogue_ended(npc_id: StringName)
signal ending_begun(ending: Enums.Ending)
signal run_ended(cause: Enums.RunEnd)
```

### 5.2 Public methods other systems may call

```gdscript
# Soul
func commit_deed(id: StringName, position: Vector3, witnesses: int, subject_id: StringName = &"") -> void
func can_cede(sin_id: Enums.Sin, context: CedeContext) -> Enums.CedeRefusal      # NONE = yes
func cede(sin_id: Enums.Sin, context: CedeContext, forced: bool = false) -> CedeResult
func sin_value(sin_id: Enums.Sin) -> int
func total_sin() -> int
func shadow() -> int
func status() -> int
func marks() -> Dictionary[StringName, int]
func grant_mark(mark_id: StringName) -> void
func grant_random_mark() -> void
func begin_temptation(sin_id: Enums.Sin, context: CedeContext) -> bool   # false = cooldown or forbidden
func resolve_temptation(passed: bool) -> void
func find_truth(truth_id: StringName) -> void
func speak_truth(truth_id: StringName, elder_id: StringName) -> void
func begin_ending(ending: Enums.Ending) -> bool
func modifier(stat: StringName) -> float      # product of all marks, sins, Status and Cede effects
# Clock
func now_hours() -> float                     # 0.0 to 24.0
func absolute_hours() -> float                # day * 24 + hours since 05:00
func day() -> int                             # rolls over at 05:00
func phase() -> Enums.Phase
func set_dialogue(active: bool) -> void       # in-game hours at 25%, nothing else
func hold(reason: StringName, active: bool) -> void   # Dream, last night
func set_hour(hour: float) -> void            # captures, tests and the Dream only
# Game
func has_item(id: StringName, count: int = 1) -> bool
func add_item(id: StringName, count: int) -> void
func take_item(id: StringName, count: int) -> bool
func change_pennies(delta: int) -> bool       # false = too poor, nothing changed
func set_wounds(points: int, bleed_out_left_s: float) -> void
func set_blood(amount: float) -> void
func add_evidence(evidence: Evidence) -> void
func npc(id: StringName) -> NpcState
func kill_npc(id: StringName, killer_id: StringName, witnesses: int) -> void
func flag(id: StringName) -> bool
func set_flag(id: StringName, value: bool = true) -> void
func end_run(cause: Enums.RunEnd) -> void
# Audio
func play_at(cue_id: StringName, position: Vector3) -> void
func bark(actor_id: StringName, bark_id: StringName) -> void
```

- **Time:** only `set_dialogue` changes how fast in-game hours pass. Game code never changes `Engine.time_scale`, because at 10× one physics step is 0.167 s long and fights break (tested). Only simulation tests may.
- **Kills are booked in one place.** Whoever lands the blow calls `Game.kill_npc`. `Soul` listens to `actor_died` and commits the one murder deed that fits. Combat commits only `deed_execution_ire`.
- **`Soul.modifier(stat)`** is how traits, Cede effects and Status reach other systems. The owner of a system multiplies its own value with it. Stats: `&"melee_damage" &"stagger_taken" &"stamina_regen" &"sprint_speed" &"footstep_noise" &"bleed_rate" &"bandage_time" &"lockpick_time" &"detection" &"price" &"stamina_cost"`. An unknown stat is an error, not 1.0.
- **Actor ids** are instance ids: the person's ID (`npc_baker`, `amb_07`) or profile and number (`en_wolf#17`).

### 5.3 Enums (`src/contracts/enums.gd`, `class_name Enums`)

Order is fixed: the integer values end up in saves and in shader parameters. Add new values at the end only.

```gdscript
enum Phase { DAWN, DAY, DUSK, NIGHT }
enum Bell { PRIME, MASS, SEXT, VESPERS, COMPLINE, MIDNIGHT }
enum Weather { CLEAR, FOG, RAIN, STORM, DRIZZLE }
enum Sin { IRE, LUST, AVARICE, PRIDE }
enum WoundTier { UNHURT, GLANCING, MINOR, MAJOR, GRIEVOUS, DEAD }
enum AgeGroup { ADULT, CHILD, NOT_HUMAN }
enum Faction { VILLAGE, CHURCH, INQUISITION, WILD, MICLET, PLAGUE, DEMON, HOLLOW, CULT }
enum BodyPart { HEAD, TORSO, ARM_L, ARM_R, LEG_L, LEG_R, SHIELD }
enum MoveKind { LIGHT, HEAVY, RIPOSTE, SHOVE, BASH, SHOT, THROW, EXECUTION }
enum HitOutcome { HIT, BLOCKED, PARRIED, EVADED }
enum Reaction { NONE, FLINCH, STAGGER, KNOCKDOWN, DISARM, GUARD_BREAK, DEATH }
enum Alert { CALM, INVESTIGATE, ALERTED }          # suspicion 0, 40, 100
enum EvidenceKind { BODY, BLOOD, PRINT, MISSING_GOODS }
enum DeedRepeat { ONCE, PER_SUBJECT, PER_SUBJECT_AND_DAY, PER_DAY, PER_HOUR, ALWAYS }
enum WitnessKind { SIGHT, SOUND }
enum Surface { MUD, GRASS, STONE, WOOD, WATER, SNOW }
enum CedeSituation { COMBAT, DIALOGUE, EXPLORE, DREAM }
enum CedeRefusal { NONE, NO_USE, ON_COOLDOWN, WARDED, RENOUNCED, TARGET_FORBIDDEN }
enum Ending { PRINCE, USURPER, PURGE, RENUNCIATION }
enum RunEnd { DEATH, SURRENDER, CAPTURE, ENDING }

# Damage tags are bit flags: HitInfo.tags and *.resist_tags
const TAG_SLASH: int = 1
const TAG_BLUNT: int = 2
const TAG_PIERCE: int = 4
const TAG_SILVER: int = 8
const TAG_FIRE: int = 16
```

### 5.4 Data classes (`src/contracts/`, all `RefCounted` with typed fields)

```gdscript
class_name HitInfo            # what an attack is, before the defender answers
var attacker_id: StringName
var attacker_faction: Enums.Faction
var move_id: StringName
var kind: Enums.MoveKind
var damage: float             # weapon damage x MoveDef.damage_scale x multipliers
var armour_pierce: float      # 0 to 1
var stagger: float            # 0 to 100
var severity: int             # 1 to 3, used only against the player
var tags: int                 # Enums.TAG_* bits
var part: Enums.BodyPart
var point: Vector3
var direction: Vector3
var is_ire: bool
var from_behind: bool

class_name DefenderState      # a value copy; CombatRules never sees a node
var is_player: bool           # true: wound_points count, health does not
var wound_points: int
var stamina: float
var age_group: Enums.AgeGroup
var health: float
var health_max: float
var armour: float             # 0 to 1
var poise: float              # 0 to 100; at 0 the actor staggers
var part_damage: Dictionary[Enums.BodyPart, float]   # summed per limb
var blocking: bool
var block_age_s: float        # seconds since block was pressed, for parries
var parry_window_s: float     # 0.18, or 0.22 with the arming sword
var guard: float              # 0 = no shield or shield knocked aside
var invulnerable: bool        # dodge frames
var resist_tags: int
var weak_tags: int

class_name HitResult
var outcome: Enums.HitOutcome
var reaction: Enums.Reaction
var stagger_s: float
var damage_dealt: float
var severity: int             # after blocking; 0 = no wound
var points_max: int           # the wound points this blow may take the target to at most (a wave's cap); -1 = no limit
var stamina_cost: float       # paid by a blocking defender
var guard_damage: float
var part: Enums.BodyPart
var part_disabled: bool
var wants_sever: bool         # CombatRules asks; DismemberGuard decides
var killed: bool

class_name CedeContext        # why the prompt is on screen
var situation: Enums.CedeSituation
var position: Vector3
var ward_blocked: bool        # inside the Inquisitor's ward
var target_id: StringName     # npc, door or container; empty in combat
var choice_id: StringName     # dialogue choice that is being forced

class_name CedeResult
var ok: bool
var refusal: Enums.CedeRefusal
var new_value: int
var at_brink: bool
var surrendered: bool
var effect_id: StringName     # for example &"ire_surge"
var duration_s: float

class_name Deed
var id: StringName
var subject_id: StringName
var position: Vector3
var day: int
var hour: float
var witnesses: int
var shadow_points: int        # filled in by Soul
var standing_delta: float     # filled in by Soul

class_name Evidence
var id: int
var kind: Enums.EvidenceKind
var position: Vector3
var place_id: StringName
var subject_id: StringName    # victim or owner
var created_at: float         # absolute in-game hours: day * 24 + hour
var points_to_player: float   # 0 to 1; from 0.5 it counts as seen
var exterior: bool            # rain removes it
var expires_at: float         # 0 = never
var found: bool

class_name PlaceSlot          # where a schedule puts somebody
var from_place: StringName
var to_place: StringName      # same as from_place when not walking
var progress: float           # 0 to 1 along the path
var activity: StringName
```

The state classes (`GameState` and its parts) are contracts too: §9.

### 5.5 Input, layers, groups (`src/contracts/`)

| Input action | Keyboard and mouse | Gamepad |
|---|---|---|
| `move_*`, `look_*` | WASD, mouse | Left and right stick |
| `attack` (hold = heavy charged, release strikes), `block` (tap = parry, aim with ranged weapons) | Left, right button | RT, LT |
| `shove`, `dodge`, `jump_mantle` | F, Alt, Space | RS click, B, A |
| `sprint`, `crouch` | Shift, Ctrl | LS click, RB |
| `interact`, `cede` | E, Q | X, Y |
| `bandage`, `drop_light`, `quick_next`, `quick_1` … `quick_4` | H, G, wheel, 1–4 | D-pad |
| `journal`, `pause` | J, Esc | Back, Start |
| `character` | I | (pause menu) |

| Physics layer | Name | Holds |
|---:|---|---|
| 1 | `world` | Terrain, buildings |
| 2 | `body` | Movement capsules of player, NPCs, animals |
| 3 | `hurtbox` | Hit-zone capsules on bones |
| 4 | `interact` | Interactables |
| 5 | `debris` | Ragdolls, limbs, dropped things |
| 6 | `door` | Doors, which block sight and movement |
| 7 | `water` | Water volumes |
| 8 | (`ExactPile.LAYER`) | Corpses and pieces, for the pile alone |
| 9–24 | (`ActorRagdoll`) | The parts of one ragdoll, for each other alone |
| 25 | `sight` | The low boughs of the firs, which block sight and nothing else |

Visual (render) layers. A lamp's `light_cull_mask` leaves a layer out; everything not listed is on layer 1.

| Render layer (bit) | Constant | Holds |
|---:|---|---|
| 1 (0) | | The world |
| 2 (1) | `OwnBody.LAYER` | The player's own body as the player sees it (no head, no arms, no shadow); only cameras that are the player's eye may draw it |
| 3 (2) | `OwnBody.SHADE_LAYER` | The player's whole body, shadows only; a held flame leaves it out of `shadow_caster_mask` when `lantern_casts_body` is off |
| 4 (3) | `RainCover.LIVING_LAYER` | Meshes with a skin or blend shapes (people, animals, the earth and the dead of a grave), in place of layer 1: the height field that keeps rain off under a roof leaves them out |
| 14 (13) | `RoomFlames.LOFT_LAYER` | The inn's loft |
| 15 (14) | `RoomFlames.CORRIDOR_LAYER` | The inn's upstairs corridor |
| 8 (7) | `RoomFlames.DOOR_LAYER` | The rented room's door: the corridor's and the room's lamps light it, the hearth does not, and `DayWindow`'s weak fill lights it alone by day |
| 6 (5) | `HouseRoom.RENDER_LAYER` | What stands in a village house: weapons that hang there (`in_room` in `weapon_spots.json`) and its "Room" mesh (inner wall faces and furniture, split off by `bake_buildings.gd`, drawn up to 18 m from the walls): the shadowless light of the room (`HouseRoom`, no lamp for stealth) lights it alone |
| 7 (6) | `RoomFlames.ROOM_LAYER` | The inn's rented room: its shell faces, props and dressing; the hearth lamp leaves it out, and by day the window's spot (`DayWindow`) lights it alone |
| 9 (8) | `RoomFlames.CEILING_LAYER` | The ceiling over the inn's fire |
| 10 (9) | `RoomFlames.FIREPLACE_LAYER` | The inn's fireplace, coals and logs |
| 12 (11) | `FpArms.LAYER_MASK`, `InnDressing.OUTSIDE_LAYER` | First-person arms and the held lantern; the inn from outside |
| 13 (12) | `FpRig.WEAPON_LAYER` | First-person weapon |
| 16 (15) | `DreamTown.NO_MIRROR_LAYER` | What the dream village's mirror water leaves out: the square's stalls, the far houses and the far sleepers |
| 17 (16) | `PlayerLantern.PANE_LAYER` | The held lantern's horn panes; in the dream village, where no lantern is, `DreamTown.FAR_LAYER`: far sleepers, so that lamps still light them |
| 18 (17) | `DreamWorld.VILLAGE_LAYER` | The village over the Dream; the Dream's moon leaves it out |
| 19 (18) | `DreamWorld.WATER_LAYER` | The Dream's water |
| 20 (19) | `DreamWorld.RENDER_LAYER` | The rest of the Dream; other lamps leave it out |

Groups (`GroupNames`): `player`, `actor`, `hostile`, `lamp`, `interactable`, `noise_alarm`, `consecrated`.

`src/contracts/` and this section are **frozen when M0-01 to M0-06 are merged**. After that, changes go through the integrator: additions are cheap, changes to existing signatures need a search for every caller in the same commit.

## 6. Combat

### 6.1 Damage pipeline

```
WeaponSweep or Projectile  →  HitInfo  →  CombatRules.resolve()  →  HitResult  →  target.apply_hit()
```

- **Sweeps, not area overlaps.** Each physics tick casts a swept shape from the weapon's previous to its current position, so fast swings cannot pass through. Physics runs at 60 Hz with interpolation on ◆.
- Fields of `HitInfo`, `DefenderState` and `HitResult`: §5.4. Shared numbers (limb thresholds, poise, stagger): game-design.md §8.2.
- `CombatRules.resolve(hit: HitInfo, defender: DefenderState, rules: CombatTuning) -> HitResult` is pure. It decides block, parry, armour, body part effect, stagger, sever and death.
- NPCs have health. The **player has no health**, only wound points (game-design.md §8.3). `WoundTrack` is pure: it computes tiers, bleed-out time and the bandage from values that live in `PlayerState`.
- Hit zones are capsules on bones: head, torso, arms, legs, shield.
- **Attack tokens:** `AttackCoordinator` gives out at most 2 melee and 1 ranged token at a time, plus a separate pool of 4 melee tokens for ambush fodder (game-design.md §8.8).

### 6.2 Weapon moves are data

```gdscript
class_name MoveDef extends Resource
@export var id: StringName
@export var stamina: float
@export var windup_s: float            # input to active
@export var active_s: float
@export var recover_s: float
@export var kind: Enums.MoveKind       # LIGHT or HEAVY picks the weapon's damage value
@export var damage_scale: float        # normally 1.0
@export var severity: int
@export var stagger: float
@export var grip_path: Curve3D         # weapon grip relative to camera, metres
@export var grip_rotation: Array[Quaternion]   # one per path point
@export var timing: Curve              # normalised time to path position
@export var camera_kick: Vector3
@export var hit_stop_s: float
@export var next_moves: Array[StringName]
# all optional (P3-V)
@export var direction_pivot: Vector3         # the point the directed variants turn about; zero: the start of the path
@export var hit_path: Curve3D                # what the sweep follows, when it is not grip_path; null: grip_path is swept
@export var hit_rotation: Array[Quaternion]
@export var hit_timing: Curve
```

**Drawn path and hit path (P3-V).** What the player sees and what hits are two things.

- The HIT path is `hit_path`, `hit_rotation`, `hit_timing` (falling back to the grip ones), carried past the arm's reach clamp by `CombatFeel.hit_shift_m` where a move has an entry (the knife). The sweep, reach and damage follow only it, and `tests/integration/combat/test_hit_path_main.gd` holds 720 blows to recorded values.
- The DRAWN path of a melee move is the authored track in `assets/forged/fp_arms/fp_arms_swings.json` (`SwingTrack`, one per move and direction: weapon frame, elbow pole and shoulder offset over the move's time), read once with the player. A move without a track is drawn on `grip_path`. A blend into a track moves the arm (wrist place, elbow, shoulder, wrist angles) and the weapon follows the hand (`FpRig.blend_arm`).
- The two are checked against each other: a blow that lands is seen over the body (`tools/validate/contact_check.gd`). `tools/validate/track_lint.tscn` and `contact_check.tscn` judge a swings file before it goes in.
- `WeaponDef.idle_pose` is the drawn carried pose; `hit_idle` is where the hit path rests between swings (empty: `idle_pose`); `hit_wrist` is where the arm's reach is measured for the hit path (grip frame; zero: the drawn hand's); `hit_box` is the box a blow strikes with and an enemy's telegraph is measured by (the model's own space; empty: the box of its meshes), so that a new model changes no fight.
- The ranged weapons' arms (crossbow raise, shot and crank, bow raise, knife throw) are authored tracks too (`RangedArms`, `assets/forged/fp_arms/fp_arms_ranged.json`), drawn only: a shot leaves from the written frame (`FpRig.shot_point`), drawn back from walls as the carried weapon is, and never starts beyond something solid.
- `WeaponDef.grip` (per hand: pose, slide, roll, shifts, axis; see `GripSpec`) places the hands on weapons without an authored carried arm (`fp_arms_carried.json`).

- First person: the grip follows the path; two-bone IK places the hands; procedural sway, bob and recoil are added last. `tools/capture/filmstrip.tscn` renders 12 frames of any move, so an agent can tune by looking.
- NPCs play library clips. `windup_s` and `active_s` are matched to each clip by an event table in the NPC weapon resource.
- The crossbow crank is a move with four stages that can be interrupted and resumed.

### 6.3 Player

`CharacterBody3D`, capsule 1.8 m (crouched 1.1 m), step height 0.35 m, coyote time 120 ms, mantle up to 1.2 m. One state machine, one file per state (`src/player/states/`), one transition table (`PlayerFsm.TABLE`). Input is read in exactly one place, `PlayerInput`, which also does buffering; tests drive the player by feeding it commands.

| State | What it is |
|---|---|
| `FREE` | Walk, sprint, crouch, jump, mantle |
| `ATTACK` | A melee move in progress |
| `BLOCK` | Guard up while the key is held |
| `SHOVE` | Shove or kick with the off hand |
| `DODGE` | A quick step |
| `AIM` | Bow, crossbow or throwing knife |
| `STAGGER` | Poise broken |
| `DOWN` | Knocked down, getting up, or dead |
| `BANDAGE` | Binding a wound |
| `INTERACT` | Both hands using a potion chosen on the character page |
| `DIALOGUE` | In a conversation |
| `RITUAL` | At a rite: digging, scratching, laying, naming the house, chanting |
| `EXECUTE` | An execution during Ire |
| `CONFESS` | In the confessional box |
| `READ` | The journal open in both hands |
| `BREW` | At the alchemy bench; mouse and stick work the pestle and do not turn the head |

Weapon keys do nothing in `INTERACT`, `DIALOGUE`, `RITUAL`, `CONFESS`, `READ` and `BREW`.

### 6.4 Dismemberment

Verified in a prototype. Each character is one mesh with one surface:

- `UV2.x = (segment + 0.5) / 16`, segments 0–12 as listed in art-direction.md §5.3.
- These are the values **inside Godot**. Blender's exporter flips V, so the forge writes `1 − value` there.
- `UV2.y` from 0.0 to 0.9 is the wear and blood mask. `UV2.y = 1.0 + (partner + 0.5) / 16` marks a **stump cap** that belongs to this segment and faces segment `partner`.
- Instance uniforms: `severed_mask: int`, `keep_only: int`. In `vertex()`: a vertex of a hidden segment collapses to the origin. A cap collapses unless its partner is hidden.
- Severing sets the bits of the cut segment and all its children, then spawns `SeveredLimb`: a pooled `RigidBody3D` with the same mesh, the pose baked at the moment of the cut, and `keep_only` set to those bits. At most 24 limbs; the oldest fade out.
- `DismemberGuard` alone decides what may be cut off, only from an `ADULT` or a hostile `NOT_HUMAN`: `can_sever(actor: ActorDef, hit: HitInfo) -> bool` when `hit.is_ire` is set, `can_sever_trial(...)` when an edged melee blow of the player kills and exact cuts are on (below). A torso is parted only in Ire. Children are never cut, whatever happens. It is the only one allowed to set `severed_mask`, and a test checks that.

**Exact cuts** (`src/combat/exact/`, switch `ExactCuts.enabled`, numbers in `ExactCuts` and `ExactWoundClass`): the player's blows on the adult human enemies in `ExactCuts.actor_ids` leave a wound where the drawn weapon met the drawn skin.

- `PlayerCombat` records the blade as it is seen (`_note_drawn_blade`) and hands it over with the contact (`_exact_blow`). `WeaponSweep.Contact.aimed` is true only when the counted contact was moved from what the weapon met first to the head looked at; the wound then lies at `Contact.point`.
- `ExactBody`, a child node made on the first hit, finds the places on the posed mesh and gives the body `exact_skin.gdshader`. That shader is a copy of `master_skin.gdshader` plus the wounds: **a change to one goes into the other.** It must not write `DEPTH` (that doubled the frame time).
- Wounds are kept in the rest pose (`CUSTOM0`), so they move with the skin. At most six per body; the oldest goes.
- Slicing a mesh, a club's wound and its dent run on `WorkerThreadPool` with plain data only: no node, no `RenderingServer`. A dent that takes longer than `dent_late_s` is not shown; a broken limb always is.
- A broken limb is handed to the fall through the actor's meta `ExactBody.BROKEN_META`.

**Swinging cloth** (`src/ai/cloth_sway.gd`, numbers in `content/rules/cloth_sway.tres`): cloaks, shawls, veils, braids and long gowns of film-quality bodies carry four shapes, `sway_back`, `sway_fore`, `sway_left` and `sway_right` (skeleton space: +Z ahead, +X left), in the detailed and the light mesh alike. `ClothSway`, a child of the actor made only for such a body, drives them as a damped pendulum from how a point behind the chest moves and from the world's wind (none inside an `InsideVolume`); looks only.

### 6.5 Animation

- `assets/library` holds the two files `mannequin-animations` once (not the `-root-motion` versions). `tools/import/anim_library.gd` saves them as one shared `AnimationLibrary` resource with a marker track for footsteps and hit windows.
- Every humanoid uses an `AnimationTree` with the same graph: locomotion blend, upper-body layer, full-body one-shots, additive hit reactions.
- **Hit reactions are additive and directional:** a flinch is an additive upper-body layer plus a spring lean of spine and pelvis away from `HitInfo.direction`, scaled by weight and body part, so an attack in progress keeps playing under it. Full-body clips (stagger, knockdown) only for poise breaks.
- **Crossfades per transition**, not one fixed time: into the additive flinch ≈ 0.05 s, into a full-body stagger or knock-down (poise break) ≈ 0.25 s, into idle, walk, run and the stances (block, cower, kneel) ≈ 0.30 s, the rest 0.15 s; numbers in `motion_rules.tres` (AN-5 measured the longer two against the no-pop test; they change the look only, the brain keeps the timing). One-shots start at a random phase offset and ±8 % speed in crowds.
- Foot IK runs within 15 m only. Hand IK runs when a two-handed weapon or lantern is held.
- **Death into a ragdoll** (`ActorRagdoll`, numbers in `content/rules/ragdoll.tres`, class `RagdollTuning`). The killing blow is seen first: the animation and an exaggerated hit reaction run on for 0.05 to 0.12 s (per kind of blow), then the physical bodies take over from the pose that is seen, each with the speed its bone had over the last two ticks (the level part at `walk_share` of it). A body killed in the air goes on falling meanwhile and keeps its fall speed. No blend of two poses.
  - Joints are made on the `PhysicsServer3D` from the **rest** pose (`PhysicalBone3D`'s own take the pose at death as zero). Godot with Jolt leaves 6DOF linear axes free unless locked, and turns a body in [-upper, -lower] about a frame axis. Knees are hinges; elbows, shoulders, hips, spine and neck are limited 6DOF joints.
  - Parts that are not neighbours collide with each other (one physics layer per ragdoll, layers 9 to 24, so two corpses do not push each other).
  - One fall per kind of blow and body part (`RagdollFall`: club head, body and leg, cut, thrust, missile, none): push along the line from attacker to victim (turned by the swing's side), turning, knees, muscle strength. Seeded variation from the Rng stream `ai_ragdoll`.
  - No leaning back over planted knees: spine and hips extend only a few degrees, and a fall can drive hips and knees into their bend for a moment (both legs or only the one on the side he goes down on), pull the hips back, and push a sunken body over a second time. Arms (and, where set, legs) get extra gravity for the first 0.3 s so that they sink at once and do not stay raised.
  - Bodies with a skirt to the ankles (`RagdollTuning.long_skirt_models`) keep their legs nearly straight and are always pushed over: cloth weighted to the legs cannot sag, and folded legs carried it up into a dome over the body.
  - Muscles (joint motors) give way in under a second; damping rises from 1.6 s and a body that barely moves is put to sleep at 5 s; neither happens while the body is still falling. A part that the animation left behind a wall does not touch the world until it is back.
- **Recorded walks and runs** (14 human-shaped bodies): `tools/forge/mocap/convert.py` retargets takes of 100STYLE and the CMU database by the recipes in `content_src/characters/mocap/recorded_moves.json`, blends in the body's keyframed posture, evens the pelvis' pace (walks within 20% of their speed) and plants the feet; `tools/import/enemy_clip_libraries.gd` merges the result into `<set>_clips.res`. Each clip is baked so that at playback rate 1 the body moves at the archetype's `walk_speed` or `run_speed` (armature scale included): change a speed and the clips must be baked again. `tests/unit/forge/test_recorded_moves.gd` holds the planted foot, the walking pelvis' pace and the loop seam. The keyframed clips stay in the libraries. A recipe with `waits` is baked but not in use. A body may also have `strafe_l`, `strafe_r` (to its own left, +X, and right) and `walk_back`: the same loops, facing +Z and travelling sideways or backwards at the recipe's own `speed`, which no archetype speed sets; the converter refuses a take with no loop going that way.
- **Fighting bodies** (`PoseInertia`, numbers in `content/rules/fight_motion.tres`) work on the pose the AnimationTree has just written (`mixer_applied`), only while a body is in a fight (`CombatActor._in_fight`); a calm body costs nothing. A change of clip switches at once and the difference to the pose that was seen, with its speed, goes to nothing on the path of least jerk (`settle_per_fade`, `settle_per_hit` times the crossfade it replaces). On top: the free left arm and the head trail as springs (`ArchetypeDef.loose_arm_l`), the trunk sways and breathes, the fingers close over a moment. Bodies without fight clips of their own (`ActorAnimator.flows` false: no `stagger_l`) and beasts keep the crossfades. Where the stance holds the weapon in both hands (villager, watchman), `SecondHand` runs last: the left arm is bent so that the palm stays where the clip has it on the shaft, seen from the right hand; the steps and the run hold as the stance does, and a shaft out of the arm's reach is let go (its numbers are constants of the class).
- **Blows** (`tools/forge/enemy_blows.py`, `<set>_blows.json`): hands, weapon and feet are keyed, the limbs follow by inverse kinematics, and hips, chest, head and free arm come from recorded fighters (`tools/forge/mocap/takes.py`; the recordings stay outside the repository, `CREDITS.md`). `Calmed` entries are blows of the bought or older keyframed clips without their knocks, under new names. Recorded loops are calmed by `tools/forge/mocap/settle.py`. After any change: `blow_dump.tscn`, `enemy_blows.py`, `enemy_clip_libraries.tscn`.
- **Arms outside the body** (`tools/import/arm_clearance.gd`, called last by `enemy_clip_libraries.tscn`): the clips were made for slim bodies, so for every body an archetype names in `model_candidates` the front of its trunk is measured and arms that run into it are moved out onto the cloth. Hands keep their turn in the world (the edge still leads), two hands on one shaft move as one, and clips that start or end in the stance still do. After a new or wider body: `enemy_clip_libraries.tscn -- --arms [--set=<set>]`. `test_arm_clearance.gd` fails when the middle line of a forearm lies 5 cm or more in the cloth.
- **Motion checks** (art-direction.md §5.6) run in `python tools/gd.py check`: `tools/validate/content_check.gd` lints every `MoveDef` and `AttackDef` (windup limits, timing curve shape, tip arc, peak tip speed in the active window, chain continuity, start cue); `tests/integration/player/test_motion_no_pops.gd` samples every player and NPC transition at 60 Hz; `test_motion_camera_budget.gd` checks camera rotation limits and settings scaling; `test_motion_crowd_desync.gd` checks phase offsets.

## 7. AI and simulation

**Brain:** one hierarchical state machine per archetype (`src/ai/brains/`) with a small utility score to choose between states. No third-party behaviour trees.

**Manners, ring and difficulty:** an `ArchetypeDef` lists `FightManner` resources; `FightRing` (a node made on demand, in the group `fight_ring`) deals one to each body of a new fight from a shuffled bag (stream `ai_manner`) and gives the waiting bodies their places round the player. Brains read `actor.manner` for pace and for the special moves (feint, punish, rush, step away, waver); a manner never changes health or damage. `Difficulty.now()` returns the `DifficultyDef` of `Settings.difficulty` (tests set `Difficulty.forced`); brains, `AttackCoordinator` (tokens, gap between blows), enemy health and hit rules and the player's stamina cost read it. Nothing else branches on the level.

**Perception:** `PerceptionService` evaluates observers in slices: every observer within 50 m at 10 Hz, farther at 2 Hz. It calls the pure `DetectionRules.gain()` (game-design.md §7). Player light level comes from `LightProbeSampler`: distance and occlusion to registered lamps plus sun or moon, sampled at 10 Hz. Never read back the rendered image.

**Simulation levels**

| Level | When | What runs |
|---|---|---|
| Full | < 40 m or in combat, at most 24 actors; only what cannot wait (a blow, a fight, a door, a bench, the last steps to a spot) may pass it, by at most 6 (30) for a few seconds. Holds after a blow or a noise, new bodies and the aim give way at 24 | Physics body, animation tree, perception, barks |
| Reduced | < 120 m | Moves along the navigation path, simple animation at 15 Hz |
| Light | < 120 m, calm, not one of the nearest 24 (66 souls, 2026-12-25) | Slides along its stored route without a physics step, poses at 5 to 15 Hz by distance, senses a few times a second; full again before anybody touches, hits or meets it |
| Abstract | Farther away | Only a position on the schedule, updated once per in-game minute; no node exists |

Promotion and demotion must be invisible: they happen outside view or beyond fog range.

**Schedules:** `ScheduleDef` lists `(from_hour, activity, place_id)`. `ScheduleRules.where(npc: ActorDef, hour: float, flags: Dictionary[StringName, bool]) -> PlaceSlot` is pure, so any NPC's position can be computed for any time without simulating, also while walking: the slot says from where, to where and how far. Travel starts early enough to arrive on time. The places are `PlaceDef` resources (§10), so people without a node still have coordinates.

**Navigation:** one `NavigationRegion3D` per chunk, baked offline by `tools/world/bake_nav.tscn` and committed as `.res`. Doors are navigation links with a lock state. Animals use the same mesh with larger agent radii.

**Miclet** is driven by `MicletDirector`, not by a normal brain: it picks one behaviour per night from Shadow, wards, weather and the player's blood trail, and owns spawn and vanish rules (never in view, never within 20 m unseen without a sound cue first).

**Built so far (MOOD-14, the first slice of M3-16):** Shadow 1 and 2 only. `MicletDirector` is a child of the streamed world (`GameMain`), looks for a place from a 4 Hz timer and runs each physics tick only while a wolf stands. The wolf is `GreyWolf` (`src/fauna/`): a mesh and clips (`cr_mist_beast`, forged by `tools/forge/forge_mist_beast.py`) whose scene, clip and bone names, scale and eye place are values of `MicletTuning`, with no `CombatActor`, collision or group, so nothing counts it; `MistBank` (`src/fauna/`) is the only other thing a sighting adds, and frees itself. Rules are pure in `MicletRules`, numbers in `content/rules/miclet_tuning.tres`, world queries in `MicletGround` (trunks, rocks and ground by rays; pines, saplings and bushes, which have no colliders, from the vegetation data). Nights and places are seeded from valley seed, run, day and slot with its own generators, so no saved random stream is touched. Nothing is built at run time on the main thread: the mist and print textures are painted offline (`tools/forge/paint_haunt.gd`), the one wolf body is made with the director and stood again each time, and `MicletDirector.prewarm` draws them once during loading. The look for a place is spread over physics ticks and stops each tick after `search_budget_ms`; the list of places off the ways is made a piece per tick (`tools/capture/wolf_cost.tscn` measures both). It takes the game's `OpeningDirector` and remembers the finished opening in `MicletState.opening_over`.

**Ambushes** are driven by `NightDirector`, a service like `MicletDirector` (game-design.md §8.8).

**Built so far (M3-27, M3-28, M3-30, M3-31):** a child of the streamed world (`GameMain`) that looks from a 4 Hz timer. At the first moment of a night's window it rolls count and slots (stream `night`) into `NightState`; slot opening, waiting, lapsing and the choice of type go through the pure `AmbushRules` and `content/rules/night.tres`, from an `AmbushContext` the director fills (blood, noise, Cede or rite, light, Status, total sin, places of sin, evidence). Each wave is a `WaveDirector` under an `Ambushes` node, on `ValleyGround` (never in view, in bright lamp light as `LightProbeSampler` measures it (`lamp_lit_min`), or on consecrated ground), with its planning, its bursts, the shaft's spot and the stranded rescue spread over physics ticks. A wave that finds no gate ends before its tell and the slot tries again after `no_ground_retry_s`. The director dissolves it at safety, far enemies, dawn or death, and dismisses it when nothing is left; nothing of a running wave is saved. A slot is spent from its tell on (also over a save and load); the type's first meeting and the Mob's cause are spent only when a body comes. The dead of an ambush take no grave plot and do not stay dead into later runs; the Mob's own call no further Mob and no muster. The Mob is called by its cause, at most one a night, each cause resting on its own. Penitents, thralls and Brigands killed before a witness book `deed_violence`; a Cede of Avarice buys the Brigands off, of Pride cows them. Bodies are read ahead one kind at a time by `AmbushWarmup`. Console: `ambush TYPE`, `night`, `wolves`. Not built: the exposed-trait cause has nothing that books it, the shared threat clock with `MicletDirector` is only a blocker while a wolf stands, the cultist and pact ways out of the Mob; waves indoors and on consecrated ground from Shadow 6 (game-design.md 8.8; `_safe()` always forbids them); the 60 s distance from a Miclet ambush (`miclet_gap_s` is read nowhere).

**Wolf packs (NIGHT-W):** `WolfPacks`, made beside the director. Two packs; far from the player a pack is a point wandering between way points, near him it howls and then gets bodies, one step of work a tick and only out of view. Rules are pure in `WolfPackRules`, numbers in its tuning resource; what is saved is `NightState.packs`, which the director keeps bound across loads. A hunting pack blocks an ambush.

**Witnesses:** `WitnessService.count(position: Vector3, kind: Enums.WitnessKind) -> int` is the only source of the `witnesses` number passed to `commit_deed`.

**Evidence:** bodies, blood, prints and missing goods are `Evidence` records with place, time and culprit certainty. NPCs find them by perception. Rain removes exterior blood. The player's blood trail is evidence too: one `BLOOD` record every 2 m, at most 200, the oldest go first. Wolves, patrols and Miclet all follow that same list.

## 8. World

### 8.1 Chunks

The map is 16 × 16 chunks of 64 m: `scenes/world/chunks/c_{ix}_{iz}.tscn`, where `ix = floor((x + 512) / 64)` and `iz = floor((z + 512) / 64)`. A chunk holds its terrain mesh, collision, navigation, vegetation, and instances of POI scenes.

**Village houses are build output too.** `tools/world/author_village.tscn` (specs, `VillageHouses`) writes `content_src/buildings/*.tscn`, `tools/world/bake_buildings.tscn` merges each into `scenes/world/buildings/`. `VillageHouses.THATCHED` lists the thatched houses and how each roof is turned; a thatched roof brings one convex collider, above head height, and generated levels of detail. Names of lamps and pieces carry a running number that tests and rules know: a piece added to a house is placed with `VillageBuilder.extra` on, a piece taken away is replaced by `skip()`. The outsides of the fifteen thatched houses, the baker's, the smithy, the rectory, the priest's house, the church's nave and the market cross are forged (`tools/forge/houses`): a `content_src/houses/<id>.shell` holds single stones, uneven plaster, beams, shutters and board doors with three levels of detail. Where one exists the bake lays it over the kit's house and `HouseShell` (`tools/world/house_shell.gd`) says which kit pieces give way; rooms, panes, lamps and all collision stay the kit's. The church's great door is part of its mesh and its candle wicks share the doors' iron, so it stays at 16 surfaces. `VillageProps` (`src/world/dressing/village_props.gd`) puts forged barrels, crates, sacks, wood, stalls and carts (`tools/forge/props`) in the place of the kits' at the bake and in `DressingField`; where they stand and what they stop stays as authored. The age values of the shared materials are written by `tools/forge/build_kit_materials.py` and `build_inn_materials.py`; a material the inn shares sets `age_box_at`, which only an object within 5 cm of the inn's own place matches.

**Chunk scenes are build output.** `build_terrain.tscn` writes them from data, so nothing placed by hand can get lost: places from `content_src/world/places/<poi>.json` (position, yaw, scene), vegetation from `content_src/world/vegetation.json` and a seed. The recipe's `swap` turns one tree species into another inside a rectangle after the scatter: place, turning and count stay, and the rectangle lies on the 32 m grid of the coarse cells, so no MultiMesh is added. Its `vary_m` then gives near neighbours of one model turnings and sizes that differ (`VegetationScatter._vary`); a species' `lean_deg` leans each tree by its place (`VegetationField.lean_at`), picture card and collider with it, so the data file keeps its six numbers per plant. The recipe's `move` puts one named thing at another place after the scatter and changes nothing else; an entry that does not name exactly one thing is an error. The trunk collider of a forged tree fits the bark between 0.5 and 2.2 m, off centre where the trunk bends. The navigation mesh knows the ground, not trunks or rocks: bodies slide and step round them (`test_tall_wood.gd` leads their bodies through the wood with its own path follower). `NavigationAgent3D` measures `path_desired_distance` in space, so a body can circle under a corner of the mesh that lies 0.5 m above the real ground. Forged trees go through the same levels and atlas as the library ones (`build_trees.py --only=<prefix>` leaves the other cells of the atlas as they are), but bring their own levels, because Decimate tears alpha-cut bough cards; `mat_billboard_tall` keeps the day's green off their trunks, and `shaders/needles.gdshader` keeps the cover of their needles in the mip levels and a little light on the underside of the crowns. Meshes, shapes and navigation are saved as binary `.res`.

Vegetation uses one `MultiMeshInstance3D` per 16 m cell, species and detail level, switched by `visibility_range`, because a MultiMesh has a single detail level for all its instances.

`WorldStreamer` keeps chunks within 192 m loaded through `ResourceLoader.load_threaded_request` (nearest first, at most `TerrainConsts.reads_at_once()` at a time where there is a display: each read keeps one of the engine's pool threads, and a mesh being read waits for shaders that only those threads compile, so a pool full of readers stands still for good at the first start of a build), adds at most 2 ms of nodes per frame, and unloads beyond 256 m. The 12 village chunks (`ix` 6–9, `iz` 7–9) always stay loaded. POI interiors load with their chunk.

### 8.2 Terrain

No terrain addon: they are native libraries nobody here can fix. Instead:

1. `content_src/world/height_base.py` writes a 1025 × 1025 float heightmap from layered functions (valley bowl, ridges, streams) and from stamps that flatten POIs and roads at the coordinates in game-design.md §3.
2. `splat.py` writes ground weights (mud, forest floor, rock, cobble) from slope, height, roads and POIs.
3. `tools/world/build_terrain.tscn` builds chunk meshes (1 m grid, LOD1 2 m, LOD2 4 m, with skirts) and `HeightMapShape3D` shapes.
4. `content_src/world/holes.json` lists rectangles whose heights become `NAN` in collision and are cut from the mesh, for the crypt stairs, cave mouth and cellars.

The world is thus generated from code plus data. Hand placement happens only inside POI scenes.

### 8.3 Light, time and weather

`WorldEnvironmentController` (`src/render/`) is the only writer of the environment, sun, moon and the global shader parameters. It blends `LightKey` resources for each phase, adds a Shadow grade and a weather layer.

The `Clock` draws each spell from the seeded `weather` stream as one draw of 100: its remainder by 4 is the even draw over clear, fog, rain and storm that came first, and `Clock.weather_table()` says what each of those places has become under the five shares (`ClockTuning.share_*`, working values 25/30/10/8/27; 25/25/25/25/0 gives the first rotation back), so washing rain falls less on average than before drizzle, and the same seed always gives the same weather. A single seed may still be washed at another time than before: dawn fog and the spells after it shift. The mud of the square and the lanes and the water standing in it are worked out in `shaders/inc/puddle.gdshaderinc`, which the ground (`master_world`) and the rain rings (`rain_splash_draw`) share, so a ring lands on water. Streaks are drawn by `rain_streak.gdshader`, never thinner than `rain_min_px` on screen; with `quality_high` off they are cut to `rain_low_quality_share`. `WeatherSystem` keeps two levels: **wetness** (`g_wetness`, how wet surfaces look: rain and storm raise it to 1, drizzle to `drizzle_wetness`) and **washing water** (raised by rain and storm only; blood reads it). `is_raining()` means washing rain: drizzle is not.

Bounced light in rooms (`RoomBounce`, `src/render/room_bounce.gd`): `tools/forge/rooms` works out once, with Blender's Cycles, what hearth, lamps and sky throw back from a room's walls, for a grid of points in six directions (`content/light/bounce_*.tres`). `shaders/inc/room_bounce.gdshaderinc` adds it to everything inside the room's box, people too, and lets it follow the living flames and the hour. It replaces no lamp and costs no shadow. `content/light/room_bounce.tres` sets its strength for all rooms.

Sky light in the village (`SkyShare`, `src/render/sky_share.gd`, hung in by `PlaceLoader`): `tools/forge/sky` casts rays from a grid of points over the village and keeps how much of the sky each one sees in six directions (`content/light/sky_share.tres`). `shaders/inc/sky_share.gdshaderinc` weakens the flat light of the sky by it in every material that includes it, people, grass and straw too. Above 16 m, outside the box and indoors it does nothing; lamps, sun and moon are left alone.

Rendering: volumetric fog (grid 160 × 160 × 64, temporal), SSAO, SSIL on high settings, shadow atlas 4096, FSR 2 (the player's Graphics level, Low, High or Cinematic, sets its scale, SSIL, shadow and fog quality, the number of shadow lamps, the tree level distances and the close-moment focus: `GraphicsQuality`, `content/light/graphics_tuning.tres`; the focus is `FocusBlur`, far depth of field on the player's camera only while a quiet moment lasts, decided by `FocusRules`, numbers in `content/light/focus_blur.tres`; off-screen prewarms copy the root view through `match_view`; the motion blur is `MotionBlur`, off on Low and with the setting **Motion blur** off: a `CompositorEffect` (`MotionBlurVelocity`) on the current camera copies the velocity buffer and view depth at half size and finds the longest velocity round each tile, and a canvas pass on layer 2, under gamma and contrast (3), the film texture (4) and the interface (10), smears along it; numbers in `content/light/motion_blur.tres`; screen-space reflections are off on Low, 48 steps on High and Cinematic (`ssr_steps`; fades and depth tolerance in `LightTuning.ssr_*`), and the global `g_puddle_mirror` tells `master_world` to mirror in its puddles only while they are on and no override is shown), **no baked lightmaps** because the sun moves, SDFGI off by default. Inside a building the colours have rules of their own (`InsideColours`): each building carries an `InsideVolume`, the camera's depth in it, eased in time, blends the outdoor grade tables into the indoor ones; no rule reads it. Interiors use a reflection probe each and hand-placed low fill lights. The inn's rented room is lit by day by its window (`DayWindow`): a shadowless spot on the room's layer, a shaft, dust, and a weak grey `DoorFill` on the door's layer alone. The tables are 40 entries a side, the fully indoor ones 64 (MOOD-18: dim warm colours sat between a red and a grey entry of the 40 table); all are baked into `content/light/mood_tables.res` (about 13 MB), the 64 steps packed one by one so that only the step in use is unpacked.

`LampRegistry` allows 4 shadow-casting lamps, 8 on Cinematic (`GraphicsTuning.lamp_shadows`): the burning ones nearest the camera (a faint point or a lamp that is off takes none; the meta `shadow_rank` below 1 moves a lamp ahead, as the inn's hearth), with 0.5 s cross-fades.

### 8.4 Interaction

`Interactable` is a component: prompt key, hold time, conditions, `interacted(actor)`. Doors, containers, basins, corpses, ingredients and NPCs all use it. The player ray is 2.2 m long.

## 9. State and saving

`GameState` is the single source of truth. It is made of plain typed `RefCounted` classes with `to_dict()` and `static from_dict()`.

```
GameState
  version: int
  valley: ValleyState    seed, run_number, deaths, dead_npcs {id: day}, persistent_deeds, scars, hollow, ended_by
  run: RunState          sins, last_ceded, marks {id: stage}, standing_hundredths, shadow_points, shadow_start,
                         deed_counts {"deed_id:subject_id": n}, deed_last {same key: absolute hours}, cap_totals {group: points}, murder_ire_day,
                         truths_found, truths_spoken, formula_halves, flags, village_fear, scapegoated,
                         temptation_ready_at, temptations_today, effects [{id, ends_at}], ending,
                         places_seen {poi: day}, day_notes [{day, kind, id}], truth_elder {truth: npc}
  player: PlayerState    position, yaw, wound_points, bleed_out_left_s, infected, bandage_charge,
                         stamina, items, equipped, coatings, pennies, blood, rent_paid_until
  time: TimeState        day, hour, weather, weather_until, held_by
  npcs: Dictionary[StringName, NpcState]    disposition, obsessed_stage, alive, died_day, suspicion, knows, inventory
  miclet: MicletState    present, woken, dead, truce_until, murder_due, driven_off_until, garlic_left, first_seen_run, night_key, night_count, opening_over
  church: ChurchState    letter_written, letter_stolen, arrival_day, pairs_alive, inquisitor_dead
  world: WorldState      doors, containers, evidence, dropped_lights, stuck_projectiles, seal_chains_left
  dialogue: DialogueState  npc_id, node_id (empty when not talking; written after the node's effects, never for a dream talk)
  rng: Dictionary[StringName, int]          state of every random stream
```

- **Content is `.tres`; saves are JSON.** Godot resource files can carry scripts, so a `.tres` save from a stranger could run code.
- File: `user://valleys/<slot>.json`. Write to `.tmp`, flush, rename the old file to `.bak`, rename `.tmp` into place. **Load order: the main file, then a complete `.tmp`, then `.bak`.** If the game dies between the two renames, the `.tmp` holds the newest state; going straight to `.bak` would undo a death. One writer thread with a queue, never two.
- **When:** every 60 s, at each bell, after each deed, Cede, wound tier change, death and sale, and on quit. Serialise on the main thread (at most 2 ms), write on a worker thread.
- On death the Legacy result is computed and saved **before** the death screen appears. Closing the game cannot undo a death.
- `version` grows with each change; `src/meta/migrations/` holds one pure function per step, and a golden save per version is kept in `tests/golden/saves/`.

**Talking (M3-01, studio/talk/plan.md; what every mechanic of dialogue does, built and planned: studio/talk/reference.md).** `TalkService` (a child of `GameMain`, outside the streamed world) opens and closes a `Talk` (`src/social/`): `Clock.set_dialogue`, the player's `DIALOGUE` state, the villager's routine (`VillagerBrain.talking`) and `Bus.dialogue_started/ended` are taken and given back there. `TalkSpot` is the Interactable on a villager's body. After a load the service reopens `GameState.dialogue` at its node without applying the node's effects again, or clears it after `TalkTuning.resume_wait_s`. No save format change.

**Staged moments** (`content/rules/staging.tres`, `StagingRules`). While the player is in `DIALOGUE`, `TalkFraming` eases the field of view to `talk_fov_factor` of `Settings.fov` and back, and sets a faint shadowless key light off to one side of the speaker's face in the dark (not in the lamp group). The camera's fov has one base, `Player.base_fov()`: aiming scales it, the pause menu writes it. A dead player's view (`DeathFraming`, from `StateDown`) sinks to the floor, rolls and turns to whoever struck the killing blow, inside the time `RunCurtain` already leaves; with Head bob off it neither rolls further nor turns. The hands open: the weapon sinks out of the view (`FpRig.slump`) and a lit lantern or torch falls beside the head and burns on (`OffHand.let_fall`), unknown to the save. A knock-down is unchanged.

**Silence, leaving, last words, memory (studio/talk/plan.md, "Dialogue that matters, step 1").** A line with answers in a waking talk ends in two standing rows (`TalkLine.standing`, `TALK_SILENCE`, `TALK_LEAVE`); after a silence (`TalkLine.paused`, `TalkTuning.silence_s`) the talk goes to `DialogueNode.silence_id`, or the person has had enough: `NpcState.shut_until` (absolute hours, -1 = open) until the next bell. `LastWords` (a child of `GameMain`) says one of `DialogueDef.last` on `Bus.line_said` when somebody with a talk dies near the player with the head whole. `RunState.said` keeps the newest 300 answers; nothing reads it yet. Both new save fields are left out while empty, so old saves load.

**The sin's wording and Satan as company (studio/talk/plan.md, step 2).** `DialogueRules.speaking_sin` picks the sin that words one answer (`DialogueChoice.by_sin`). `SatanVoice` (a child of `GameMain`) owns his budget (`RunState.voice_*`), says what comes through a mouth (`VoiceDef`, three `Bus.line_said`) and runs `VoiceSign`: red pupils (`VoiceEyes`) and `FlameMotion.draw_to`, which every writer of a flame reads. `DialogueState.voice_key` lets a resumed line show the same sentence.

**Rumours and the name (studio/talk/plan.md, step 5).** `Rumours` (a child of `GameMain`) brings deeds, bells and days to `RunState.rumours`, `known_as` and `rumour_told_day`; its statics serve a talk without a scene, `SmallTalk` (a rumour in place of a line, the name in a greeting, no greeting from a victim who knows), `Shop` (the victim's prices) and the character page. `RumourRules` (pure) decides growth, tracing, what is heard and the name. Words: `content_src/rumours.json`, compiled with the talks to `content/dialogue/rumours.tres` (`RumoursDef`) and `content_src/text/rumours.csv`; numbers in `content/rules/rumours.tres`. The new save fields are left out while empty.

**Full talks and Truths (step 3).** Ten people have talks. `CondTruth.any` with `among` (the builder writes the Truths the talk speaks) opens the row that leads to a `hear` fork, whose lines carry `speak_truth`. A Truth's `second_source_id` may be a place of `pois.json`.

**The journal (M3-17, game-design.md 14).** `Journal` (`src/social/`, the last such child of `GameMain`) looks a few times a second and hears `actor_died`, `truth_spoken` and `day_started`; it writes `RunState.places_seen`, `day_notes` and `truth_elder` (left out while empty), never in the yard or a dream. `JournalRules` (pure) decides what the pages hold; `Journal.pages()` and `Journal.places()` give it to the UI in words, `Journal.changed` says that something new was written. Words and conditions: `content_src/journal.json`, built by `tools/validate/build_journal.tscn` into `content/journal/journal.tres` (`JournalDef`) and `content_src/text/journal.csv`; numbers in `content/rules/journal.tres`. A key person's death that the player cannot know of is written once their body is seen, or the next day. Until then no page, lead or notice reads as if it had happened (`Journal._facts()`).

**Small talk (step 5).** `SmallTalk` (a child of `GameMain`) speaks for who has no talk of their own, on a press or in greeting a passer-by: `SmallTalkRules` (pure) picks a `SmallTalkLine` of `SmallTalkDef` (`content/dialogue/small_talk.tres`), `Bus.line_said` shows it, `VillagerBrain.heed_left_s` stands the speaker still. Numbers in `content/rules/small_talk.tres`; nothing is saved.

**Trade and theft (M3-10, M3-18).** A node with `trade` is a counter: `Talk` shows the rows that `Shop` (`src/social/`) offers today (`PriceRules`), keeps what was too dear for the `poor` node, where an Avarice choice with `trade` buys it at the forced price, and holds the player while the herbalist heals (paid when done, so leaving early costs nothing). `Theft` books what is taken from an owner: seen, `deed_theft` at once; unseen, the record waits in `RunState.thefts` for the next discovery bell, and `TheftWatch` (made by `WeaponSpots`, with `CounterGoods`) notes who sees the player near the place. Things with an owner are in the group `valuable` with the meta `owner`. New save fields: `run.shop_sold`, `run.shop_sold_day`, `run.thefts` (empty in an old save).

**The price of sin (M3-24, studio/talk/plan.md).** `Soul` owns the Cede and the check; `PlayerTemptation` steers the needle (`NeedleRules`, `content/rules/needle.tres`, stream `temptation`) and `PlayerAvarice` holds the Avarice prompt outside talks. In `GameMain`: `Fallout` says the bell's lines (`Soul.fallout_due`, flag `robbed_<npc>`; words from `DialogueDef.fallout`; `Bus.line_said` -> `SpeechLine`), `FalloutObsession` follows and stands at the door (`VillagerBrain.errand`), `FalloutProvocations` begins checks. Things in the group `&"valuable"` glow (`ValuableGlints`) and provoke. Numbers in `content/rules/fallout.tres`. No new save field: run flags `obsessed_day:<id>`, `obsessed_night:<id>`.

**The dream village (P3-151, game-design.md 12.5).** `DreamVisit` (`src/meta/`, a child of `GameMain`) owns the bed for the dead (`DreamBed` on the inn's `SleepSpot`) and the visit: it holds `Clock` with the reason `visit`, stops the streamed world's children (all but the environment) and the lights on the ground with `PROCESS_MODE_DISABLED`, sets `Player.dreaming` (walk, look and interact only; wounds, blood and Ire do not tick), hands the left hand to a `DreamCandle` (`OffHand.hold_candle`), and tells `SaveSession.visiting` so that a file written meanwhile holds the bedside. The used night is the RunState flag `visit_night` (day + 1); no save format change. Numbers: `content/rules/dream_visit.tres` (`VisitTuning`). The place keeps this contract: `class_name DreamTown extends Node3D`, `SCENE_PATH`, `enter(player)`, `leave()`, `signal finished`, `fade_out_candle(share)` (1..0 of the visit left, every tick), `static prewarm(host)`.

**The town is baked (P3-151).** Its houses, windows, shapes and ground are read from `scenes/world/poi/dream_town_bake.res` (`DreamTownBake`, loaded in a thread during the loading screen), and the sleepers' lid colours from `dream_lids.tres`; `tools/world/bake_dream_town.tscn` (last step of `bake_village.sh`) writes both, `DreamTownBuild` builds as before when there is no bake, and `test_dream_town_bake` fails when either is out of date: bake again after buildings, terrain, `pois.json` or a villager's body change.

**Who sleeps there (P3-153).** `DreamRoster` reads `content_src/village/dream_sleepers.json` (who, work, place) and counts each person's lines in `content_src/text/dream_town.csv` (`DREAM_<says>_1`, `_2` …): lines are changed there alone. Bodies and dyes come from `VillageDirector.wear_of`, who has the watch at the held hour from `on_watch` (they are missing), the dead from `Game` (they stand awake). Mestema's talk is `dlg_dream_mestema`, opened and closed by `DreamMestemaTalk`; `DreamTown.enter` clears the run flag `mestema_answered`, and a sleeper heard to the last line sets `dream_heard_<npc id>`. The loud house: the json's `loud` list, `DreamRoster.loud_of` (order from the valley's seed, walked by `Clock.day()`, nothing saved); a drowned one glows in the water shader (`glow_loud`) under a lamp. `DreamSleeper` is one person, `DreamSleeperPose` / `DreamSleeperWork` their slow work, `DreamSleeperTools` its things. `DreamCrowd` keeps them cheap: beyond the distances in `content/rules/dream_crowd.tres` their pose moves a few times a second and they leave the mirror; clip and pose are always advanced together by hand.

**Under Satan's Shadow (game-design.md 12.5).** `DreamTownShadow` reads `Soul.shadow()` once in `DreamTown._ready` (`shadow_override`, the console's `dream_town [shadow]`, replaces it) and tells the light (share of free candles), the sleepers (`notice_m`, `eyes_open`, `bare_handed`, `follows`, `opening`), the sky (`DreamVillage.lane_*` kept free of houses) and builds `DreamSkyWolf` (the grey wolf's model, legs set in code so that planted paws hold), the chalk crosses (one MultiMesh, laid on the door's own mesh) and Vigilio. While prewarming all of them are built and the sleepers stay as at 1. Numbers: `content/rules/dream_shadow.tres` (`DreamShadowTuning`).

## 10. Content data

All ids are `snake_case` with a type prefix and never change once merged.

| Type (`src/contracts/`) | Folder | Prefix | Main fields |
|---|---|---|---|
| `ItemDef` | `content/items/` | `itm_ ing_ alc_` | name key, stack, price, mesh, trades, worn slot (`head hands feet`) |
| `WeaponDef` | `content/weapons/` | `wpn_ shd_` | hands, reach, light and heavy damage, armour piercing, moves, mesh. No scale: forged meshes are already in metres |
| `MoveDef` | `content/moves/` | `mv_` | §6.2 |
| `RecipeDef` | `content/recipes/` | `rec_` | inputs, steps, output, yield |
| `RitualDef` | `content/rituals/` | `rit_` | order, minimum Shadow, chant time, effect, botch, formula halves |
| `MarkDef` | `content/marks/` | `mrk_` | sin, stages with their modifiers, exposure distance, light needed, worn slot that hides it |
| `DeedDef` | `content/deeds/` | `deed_` | points unseen, points seen, cap group and cap, standing, `repeat: Enums.DeedRepeat` |
| `PlaceDef` | `content/places/` | `poi_ plc_` | chunk, position, facing, owner, trespass hours. Exported from the scenes by a tool |
| `ActorDef` | `content/actors/` | `npc_ en_ amb_` | `age_group`, `age_years` (0 unknown), `infant`, `can_lust`, faction, scene, brain, `combat_profile` (an `en_` id), health, armour, loot, schedule, voice |
| `ScheduleDef` | `content/schedules/` | `sch_` | entries |
| `ShopDef`, `ShopOffer` | `content/shops/` | `shop_` | speaker, refusing Status, rows (item, weapon or service; count, price, forced price, stock, restock days). Built from `content_src/shops.json`, never edited |
| `DialogueDef` | `content/dialogue/` | `dlg_` | npc, start, `name_key`, `dream`, nodes (a node without text is a fork), choices (`cede_sin`, `whisper_key`), conditions, effects, bark ids. Built from JSON, never edited |
| `TruthDef` | `content/truths/` | `tru_` | witness, second source, journal text |
| `BarkSet`, `AudioCue` | `content/audio/` | `brk_ cue_` | files, volume, distance, weight, subtitle |
| `LightKey` | `content/light/` | `lit_` | colours, energies, fog |
| `*Tuning` | `content/rules/` | – | `talk.tres`, `theft.tres`, `combat.tres`, `sin.tres`, `shadow.tres`, `shadow_rules_slice.tres`, `standing.tres`, `detection.tres`, `clock.tres`, `economy.tres`, `small_talk.tres` |

Rules:

- `.tres` files are written by hand as text, without `uid=` entries. Reference scripts by path. Typed arrays look like `Array[ExtResource("2")]([SubResource("a")])` (tested).
- **Dialogue** is authored as JSON in `content_src/dialogue/<npc>.json`, words included (format: studio/talk/plan.md), and compiled by `tools/validate/build_dialogue.tscn` to `content/dialogue/dlg_*.tres` and `content_src/text/dialogue.csv`, because graphs are painful in `.tres`. All are committed. The same builder turns `content_src/small_talk.json` into `content/dialogue/small_talk.tres` and `content_src/text/small_talk.csv`, `voice.json` and `rumours.json` likewise. A test fails if they differ.
- **Conditions and effects** are small typed resources (`CondFlag`, `CondItem`, `CondStatus`, `CondShadow`, `CondTruth`, `CondPennies`, `CondBlood`, `CondHours`, `CondNpcDead`, `CondObsessed`, `CondDeed`, `CondWeather`, `CondByHand`; `EffFlag`, `EffGiveItem`, `EffStanding`, `EffDeed`, `EffPennies`, `EffFindTruth`, `EffSpeakTruth`), never expressions in strings. `DialogueRules` (pure) reads them against a `TalkFacts` copy.
- `tools/validate/content.tscn` checks: unique ids, existing references, reachable dialogue nodes, an exit from every node, every dialogue fork with an unconditional last branch, in a dream every node with choices one free of conditions and sin (a waking talk has "Leave..."), at most four plain choices and one forced one, nothing done in a dream talk, every Truth with two sources, every ritual ingredient obtainable, every `can_lust` actor an adult, no child with a loot or ingredient role, all text keys present in `content_src/text/`, every deed of game-design.md §6 and §10 defined once.

## 11. Shaders

- `shaders/inc/woodcut.gdshaderinc`: hatching, crevice ink, distance fade.
- `master_world.gdshader` (with a four-layer splat mode for terrain) and `master_skin.gdshader`: §3 of art-direction.md. Opaque only. `scenes/world/terrain_master.tres` is the terrain's alone: ground that is no terrain (the earth over the crypt stair hole) wears `crypt_earth.tres`, a copy the church author and `make_world_material.gd` write from it, and what the game sets on the ground at run time goes to every material in `GroundMaterials.all()` (P3-97, `test_ground_materials`). The terrain is drawn after the other opaque things (`render_priority` 1), and nothing else may wear its material.
- `inc/house_age.gdshaderinc`: age of the village houses, switched on per material (`age_amount`). `bake_buildings.gd` writes into UV2 of every house vertex which opening is near and how far it is; a mesh without UV2 never ages. On thatch it goes by the texture row, which the `.glb` turns round: v runs down the slope (1 at the eave, about -3 at the ridge, cut ends 4 to 5, loose wisps 8 to 9). Places listed in its `WORN` get `mat_plaster_worn`, `mat_timber_worn` and `mat_planks_worn` in place of the plain ones (one for one, no extra surface); `age_worn` adds the daytime wear (`age_worn_plaster()`); gable pieces carry their own mark, `AGE_GABLE` with the metres above their foot, so that streaks start under the cross beam. The marks of these houses carry a minus sign in x: like the inn they age by day only and `house_age()` leaves them untouched from 20:30 to 4:48, so their night is the one from before (`tools/world/house_night_guard.py` compares the pictures, 3 % per area). The inn, built by its own script, uses the box `age_box` around its rooms instead: outside it ages, inside nothing changes. Its roof goes through `tools/world/worn_tiles.gd` (`WornTiles.worn()`), which moves the lower edge of the kit's tile sheet column by column and adds six loose tiles; the sheet above the eave stays closed. `house_age()` gives back how much of the surface colour the day sky lights in the shade (0 at night); `master_world` adds that to `EMISSION`. `gloss` tells it how much of the light's mirror a dirty lane keeps.
- `water.gdshader`, `flame.gdshader`, `blood_decal.gdshader`, `billboard_tree.gdshader`.
- `craft_*.gdshader` (CR-4, `tools/forge/craft`): the brewing bench and the first rite. What code changes there (`fineness`, `glow`, `fill`, `simmer`, `drawn`) are shader values on a `material_override` local to each scene; the ring is a box laid on the depth picture, so it lies on any ground. `CorpseCandle.prewarm()` draws the rite's flame, blue flame and smoke once.
- `src/fauna/grey_wolf_body.gdshader` (MOOD-14): the grey wolf of the haunting. One unlit near-black that no lamp, moon or fog models, forming and going by discarding film-sized grain that changes 24 times a second; neither master shader can do either without giving every other surface the branch, and a see-through material shows the far legs through the flank.
- Textures are assigned by import, never at run time. Flat-coloured library models get their material by name through `content_src/materials/remap.json` (for example, in `quaternius-modular-ruins`: `Main` → ruin stone, `Wood` → timber, `Metal` → iron).
- At game start a warm-up scene draws every material once behind the title screen to avoid shader hitches. What is drawn ahead has to be held afterwards (a static var): Godot frees a shader nobody holds together with everything compiled for it, and the next use compiles it again.

## 12. Tests and proof

### 12.1 Running Godot: `tools/gd.py`

The only permitted way to start Godot. It starts the real executable (§1), adds `--path`, a `--quit-after` limit and a wall-clock timeout after which it kills the **whole process tree**, captures the log, and **fails if the exit code is not 0, or the log contains `SCRIPT ERROR`, `Parse Error`, `Compile Error`, `Failed to load`, or no `[TEST] done` line was printed** when running tests. Harmless shutdown lines about leaked RIDs are on an allow-list.

```powershell
python tools/gd.py import
```
```powershell
python tools/gd.py test unit
```
```powershell
python tools/gd.py test integration --filter combat
```
```powershell
python tools/gd.py capture look_dev --out captures/tg1
```
```powershell
python tools/gd.py check
```

| Command | Does |
|---|---|
| `import`, `test`, `capture`, `check` | As above |
| `tool <scene>` | Runs a builder scene: terrain, navigation, dialogue, animation library |
| `play [scene] [--build]` | Opens a window for a human, without a time limit |
| `forge <script> <recipe>` | Runs a Blender or Python forge script, at most 3 Blender processes at once |
| `lock <name>`, `unlock <name>` | Holds a shared tool, for example `blender_mcp` |

**Locks** (one windowed capture, three Blender slots, one Blender MCP) are files in `%LOCALAPPDATA%\satans-folks\locks`, because every worktree must see the same ones. They hold process ID and start time, and a lock whose process is gone is taken over.

`check` is the gate for every merge: import, parse all scripts, content validation, unit and integration tests, asset validation. Target time: under 3 minutes.

### 12.2 Test kinds

| Kind | Where | Runs as | Purpose |
|---|---|---|---|
| Unit | `tests/unit/` | One headless scene, own small runner | Pure rules. Every number table in game-design.md has one |
| Integration | `tests/integration/` | Headless scenes with a fixed seed | Systems together: a parry, a theft, a bandage, a save and reload |
| Simulation | `tests/sim/` | Headless at up to 60× speed | Scripted players (below) |
| Golden | `tests/golden/` | Windowed capture | Saves and reference images |
| Budget | `tests/perf/` | Windowed, fixed camera path | Frame time and counts from art-direction.md §9 |

A test class extends `TestCase`; its methods start with `test_`. The runner prints `[TEST] pass|fail name ms` and finally `[TEST] done total=N failed=M`, then quits with code 0 or 1.

**Scripted players** in `tests/sim/` work on rules and schedules without rendering:

| Bot | Must show |
|---|---|
| `bot_quiet` | Speaks six or seven Truths, no murder, no ritual, no Cede. Reaches Shadow 5 and can start ending 4 |
| `bot_butcher` | Murder and rituals, speaks no Truth. Reaches Shadow 5, also when nobody ever sees it |
| `bot_tempted` | Accepts 2 Cedes per cycle, spread evenly over the four sins. Surrenders, on average, between cycles 6 and 14 ◆ |
| `bot_legacy` | Dies in five different states. In every following run Shadow 5 is still reachable |
| `bot_endings` | Each of the four endings can be begun and finished |

### 12.3 Looking at the game

Captures need a window and the real GPU: `--headless` renders nothing. `tools/capture/` has scenes for look development, a turntable for characters, filmstrips for moves, a tour of 20 fixed cameras, and a 24-hour time-lapse. Each writes PNGs and a `report.json` with GPU time, draw calls and triangles.

Only one windowed capture may run at a time on this machine, because timings and the GPU are shared: `tools/gd.py` takes the lock for it (§12.1).

An agent that changes anything visible must open the resulting images and describe what is wrong before saying what is right.

### 12.4 Debug tools

A console (key `F1`, debug builds only): `shadow 4`, `time 23.5`, `give wpn_crossbow`, `sin ire 5`, `spawn en_wolf 3`, `tp poi_manor`, `weather rain`, `kill`, `seed 7`. The same commands work from the command line: `-- --cmd="shadow 4; time 22"`.

## 13. Asset pipeline

The picture shows the main route. The other three (art-direction.md §4) join it at `assets/forged/` and obey the same checks.

```
asset library (private repo, sparse clone)
   │  tools/import/fetch_assets.py     reads content_src/assets/manifest/*.json, copies exact files
   ▼
assets/library/…                       original names, never edited
   │  tools/forge/*.py                 Blender or Python, driven by JSON recipes
   ▼
assets/forged/…                        game-ready
   │  Godot import                     presets set by tools/import/
   ▼
content/*.tres                         refer to forged files only
```

- `content_src/assets/manifest/<role>.json`, one file per role so that nobody waits for another, has one entry per asset or name pattern: library path, commit, purpose, scale, material remap. **An asset not in a manifest may not be in the repository.** Licences come along into `assets/library/licenses/`, and a credits screen is generated from them.
- **Everything new is of film quality from its first version** (human, 2026-12-29; what that means for each kind of thing, and which tool gives it: art-direction.md §1.1). A library mesh may mark a place and be solid there; what is seen comes from `assets/forged/`. A stand-in is allowed only in `scenes/arenas/` and tests, never in the world the player walks.
- Forge scripts are deterministic: same input, same bytes. Each writes a small `.json` report with triangles, bones, bounds and warnings. `tools/validate/assets.py` compares it with the budgets.
- Textures are stored as lossless `.webp` where that saves enough: `python tools/import/lossless_webp.py --apply` after a forge run. No file over 10 MB.
- Run Blender as `blender --background --factory-startup --python <script> -- <args>`. Scripts live in this repository, never next to downloaded files.
- Library clone location: `C:\dev\_assets_for_games`, or `ASSET_LIBRARY` if set.

**Units:** metres, +Y up, characters face +Z in their files as the library does; the actor scene turns them to Godot's −Z. Origin on the ground between the feet, at the hinge for doors, at the grip for weapons.

### 13.1 One manifest, four sources

Every entry in a manifest has a `source`:

| `source` | Extra fields |
|---|---|
| `library` | Path, commit |
| `made` | Script and recipe, or the `.blend` in `content_src/models/` |
| `web_cc0` (CC0 or public domain) | Page address, author, licence wording, date read, SHA-256 of the file |
| `web_cc_by` (CC BY 4.0 or 3.0; never NC, ND or SA) | Page address, author, licence wording, credit line, date read, purpose; the asset is in the library as a CC BY pack |
| `ofl_font` | Page address, path of its `OFL.txt` |
| `mocap` (clips baked from recorded motion) | Script, recipe, files, and every recording's page, author, licence and credit line: CC BY 4.0 or 3.0, or the CMU Motion Capture Database (the one exception, art-direction.md §4.5) |
| `tripo_paid` | Source picture and where it came from, settings, route (`studio_mcp` or `api`), task ID, date, cost in credits, `.blend` after rework |

`tools/validate/assets.py` fails on a missing field, on any other source, and on a licence text that is not CC0 or public domain (or CC BY for `web_cc_by`; CC BY 4.0 or 3.0, or the CMU database for `mocap`). The credits screen is built from these files, and so is the asset part of the store's question about AI-made content (M7-07).

`content_src/models/` holds `.blend` files and contains a `.gdignore`, so that Godot does not try to import them.

### 13.2 Blender MCP and Tripo3D

**Set up on 2026-12-18**, in Claude Code's *local* scope: they exist only for sessions opened in the main checkout `C:\dev\satans-folks-santa-regola`, not in worktrees (see below). New tools appear only in sessions started after the setup. Accounts, sign-in and payment are the human's part. Agents never type, print or commit a key.

| | Blender MCP | Tripo3D CLI (developer platform, unfunded) |
|---|---|---|
| Installed | `mcp-for-blender` 2.6.7 through `uvx`, on a uv-managed Python 3.11. Add-on 2.9 in Blender 5.3 only (`%APPDATA%\Blender Foundation\Blender\5.3\scripts\addons\blender_mcp.py`), enabled and saved in the preferences | `tripo-cli` 0.11.6, installed globally with npm |
| Registered as | `uvx --python 3.11 mcp-for-blender`, environment `UV_PYTHON_PREFERENCE=only-managed`, `DISABLE_TELEMETRY=true`, `PYTHONIOENCODING=utf-8` | `cmd /c tripo mcp --toolset full --quiet --no-open`, environment `TRIPO_ANALYTICS_ENABLED=0`. `cmd /c` is needed on Windows. From Git Bash, set `MSYS_NO_PATHCONV=1` first, or `/c` becomes a path |
| Tested | Blender 5.3 open: the add-on starts its server by itself on `127.0.0.1:9876` and nowhere else. Reading the scene and running code worked, directly and through the MCP server. Retested 2026-12-18: scene read, cube made and deleted through the MCP tools | The server starts and lists 26 tools, among them `tripo_image_to_3d`, `tripo_multiview_to_3d`, `tripo_rig_check`, `tripo_rig`, `tripo_decimate`, `tripo_smart_uv`, `tripo_download`. Signed in (region `ov`) on 2026-12-18 and `dry_run` works, but the developer-platform wallet holds **0 credits**: see the Studio route below |
| Needs | An **open Blender window** | Internet and paid credit |
| At once | One agent per Blender window; a second window needs its own port | Account limit; at most 2 jobs ◆ |
| Rules | Remote access and telemetry stay off. The add-on's own web sources (Poly Haven, Sketchfab, Poly Pizza, paid generators, cloud rendering) are off by default and stay off: their licences differ | Every generation call first with `dry_run`, which gives the list price. Local pictures go up with `tripo_upload_image`. Download with `tripo_download` at once: results are deleted after 7 days. After a timeout, wait on the same task ID; starting again pays twice |

**Tripo route: Studio MCP.** Decided 2026-12-18. Tripo bills its developer platform (what `tripo-cli` and the `tripo` server above spend) separately from Tripo Studio, the web app. The human's credits are on Studio, so generation goes through Tripo's own Studio MCP server. The `tripo` CLI server stays registered but unfunded: use it only if the human funds the developer wallet.

| | Tripo Studio MCP |
|---|---|
| Registered as | `tripo-studio`, local scope, HTTP: `https://msapi.tripo3d.ai/mcp`. Sign-in is OAuth in the browser (`claude mcp login tripo-studio`, run by the human in an interactive terminal); no key on disk for agents to handle |
| Sign-in lasts | 30 days, renewed by use. After 30 idle days the human signs in again. The human can revoke it under *Authorized apps* in the Tripo account |
| Tools | `tripo_text_to_model`, `tripo_image_to_model`, `tripo_multiview_to_model` (HD or Smart Mesh), `tripo_smart_low_poly_model`, `tripo_segment_model`, `tripo_complete_model`, `tripo_uv_unwrap`, `tripo_texture_model`, `tripo_generate_pbr`, `tripo_rig_model`, `tripo_text_to_motion`, `tripo_retarget_model`, `tripo_generate_multiview_images`, `tripo_export_model`, `tripo_import_model`, and read-only `tripo_list_*` / `tripo_get_*` for assets, tasks and exports |
| Cost | Studio credits, at the web app's price per task. **Each step is a separate job billed on its own** (generate, then texture, then rig, then export…). Example from Tripo's help page *How Do Credits Work with Tripo Studio MCP?* (https://www.tripo3d.ai/help/mcp/how-do-credits-work-with-tripo-studio-mcp, read 2026-12-18): an Ultra model with texture is 40 credits, as Single Image to Model 15 + Refine model 15 + Texture Generation 10. Studio's free trials and free retries do not apply: a retry is a new job at full price. No `dry_run`. Usage History on the Studio Membership page lists each step as its own line |
| Rules | One step at a time, and look at the result before paying for the next. Use the cheapest route that serves: Smart Mesh for anything that will be reworked, HD only for final detail. If a call stalls, look up the task (`tripo_get_model_task`, `tripo_list_active_model_tasks`) and never submit again blind: that pays twice. Results do **not** appear in the Studio web library and download links expire within minutes: export and download at once into `content_src/`, then fill the `tripo_paid` provenance with the task ID and the credits each step cost |
| Tested | 2026-12-18: the human signed in; `claude mcp get tripo-studio` shows Connected. Read-only test passed the same day: the server lists 36 tools and `tripo_list_model_assets` returns the account's models. No tool reads the credit balance: check it on the Studio website (Membership page) |

**Worktrees.** Agents in worktrees do not see any of these servers. That is deliberate until `gd.py lock` exists: only one agent may drive the Blender window. Then M0-16 decides whether to share them with a project-scope `.mcp.json` in the repository, which holds no secrets.

- The Blender MCP runs any Python it is given. Save first, work on a copy, and open no `.blend` from the web with scripts enabled.
- `tools/gd.py lock blender_mcp` takes the lock, like the other locks in §12.1.
- Both tools are young. If one fails M0-16, its route closes and the plan goes on.
- Undo: `claude mcp remove blender -s local`, `claude mcp remove tripo -s local`, `claude mcp remove tripo-studio -s local` (and revoke it under *Authorized apps* in the Tripo account), `npm uninstall -g tripo-cli`, and disable the add-on in Blender.

### 13.3 What a new thing has to be connected to

The improvements live in the engine side as well, so a new model alone does not have them all. Before a task counts as done:

| New | Connect it |
|---|---|
| Person or enemy | `hookup.py <id>` (actor scene, manifest, light body, `ExactCuts.gear_tris`); face, look and voice (`Gaze`, `TalkVoice`); `SkirtBend` and `cloth_sway` shapes; `FeetOnGround`; read ahead by `AmbushWarmup` if it can appear in a fight; `tests/unit/forge/test_film_bodies.gd` |
| Animal | Its kit's `hookup.py`; far animals think and pose less often; its shader held by the prewarm if it can appear suddenly |
| Thing | A row in `VillageProps.STANDS_IN` or its own scene; buildings that hold it baked again (`tools/world/bake_buildings.gd`), and the dream village if it stands outdoors (`tools/world/bake_dream_town.tscn`) |
| Anything solid outdoors | `tools/world/bake_village.sh`, or people walk into it |
| Room or new furniture in it | Its bounced light baked again (`tools/forge/rooms/README.md`) |
| Building, stall or another large thing outdoors placed, moved or changed | The village's sky light baked again (`tools/forge/sky/README.md`, about 3 minutes) |
| Roof, wall or house changed | Its smoke if it has a hearth; the ravens' perches (`tools/world/bake_perches.tscn`); its ivy (`tools/world/bake_ivy.tscn`) |
| Shader or effect | Low, High and Cinematic looked at; prewarmed, so that its first use does not stop the picture |

## 14. Performance

- `PerfProbe` logs GPU and CPU time, draw calls, triangles and active actors each second in debug builds.
- CPU budget per frame: AI 3 ms, physics 2.5 ms, animation 2 ms, game rules 0.5 ms, streaming 2 ms, everything else 2 ms.
- Pool projectiles, decals, limbs, particles and audio players. No allocation in per-frame code paths on the hot list in `tests/perf/`.

## 15. Decisions and rejected alternatives

| Decision | Instead of | Because |
|---|---|---|
| Film quality from the first version for everything new (human, 2026-12-29; art-direction.md §1.1) | Simple models first, better ones later | People, houses, animals and plants were all built twice; the tools that made the second version now exist |
| Own heightmap chunks | Terrain3D or similar | Native addon; version risk; agents cannot fix it |
| Procedural weapon paths with IK | Hand-keyed first-person clips | Agents tune numbers well and hand-keyed animation badly |
| One mesh with a segment mask | 13 separate meshes per character | 1 draw call instead of 13; clothes are cut with the body |
| JSON saves | `.tres` saves | Safety and versioning |
| Own test runner | GUT or gdUnit4 | Strict typing, no addons, under 200 lines |
| Abstract schedules | Simulating 60 actors always | CPU, and it makes NPC positions testable |
| Dialogue in JSON, compiled | Dialogue plugin | Reviewable diffs, validation |
| Rules in pure classes | Logic in nodes | Thousands of cases per second in tests |
