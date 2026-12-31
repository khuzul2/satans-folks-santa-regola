# Night ambushes and wolf packs in the valley (M3-27, M3-28, M3-30, M3-31, NIGHT-W)

What the yard already has (`WaveDirector`, eight wave types, tells, reveal, controllers) comes into the valley's nights, driven by a
`NightDirector`. Rules: game-design.md 8.8 and 20 (N1-N10), 8.6 (wolf row), 3 (population: 2 packs of 3-4). Architecture: architecture.md 7.
Everything seen is of film quality from its first version (art-direction.md 1.1); no new models are needed, the forged ones exist.

## Readings chosen (◆ = ours, tunable)
- The main game runs the normal table (`shadow.tres`), not the slice's, so all eight types may come, each from its own Shadow. N9 (only
  Brigands and Mob, red eyes as a tell) belongs to the slice: `NightTuning.only_types` (empty = all) can narrow it later.
- Night ambushes begin with the first night after the opening is over (`Game.state.miclet.opening_over` or `OpeningDirector.Stage.DONE`).
- An ambush's slot is spent from the moment its tell begins, however it ends (safety, dawn, no ground at the burst), also over a save and
  load. Only a wave that found no gate before any tell is tried again. The first meeting and the Mob's cause are spent only when a body comes
  (the Mob's night is spent with the tell). Nothing of a running wave is saved.
- Regions cover the whole valley (512 m half size); places that are not built yet (graveyard, north and north-west woods, hunter) still have
  their region, so they work when the ground is there. The part of the graveyard region that is built is the way north of the church.
- Safe = indoors (`IndoorZone.player_is_indoors()` or the WeatherSystem's `is_indoors()`), consecrated ground (30 m round the church at
  (0, -38), and the rectory), a held clock, a talk, the Dream.
- Reaching safety in the tell dissolves the wave. In the fight, 10 s ◆ of safety, or 20 s ◆ with every enemy farther than 45 m, dissolves it
  too: the bodies go back into the mist, and are freed only out of sight. At 05:00 what is left dissolves (the Revived sink).
- The Mob: a cause calls it (Status below 0; an exposed trait; a body or a murder that points to the player). One a night at most; after one,
  the same cause calls no other for 2 nights ◆, a new cause may. It needs the player inside the village (125 m round the well).
  Indoors it searches 60 s before it goes. Not built, because their systems are not: the quiet cultist who hides the player, the Lord's pact.
- Not murder: Brigands and their leader, Penitents, Revived, Struck, Straw Men, shades, thralls, Sisters. The `en_elite_*` defs have faction 1
  (CHURCH), which books murder: wrong. Every kill of the Mob is murder, the zealot too (`en_zealot` has faction 5: wrong). A Penitent, thrall
  or Brigand killed before a villager's eyes costs Standing as violence seen.

## Wolf packs ◆
Two packs of 3-4 timber wolves, out from 20:00 to 05:00 from Shadow 1, outside the village (nothing nearer than 140 m to the well), along the
forest edges and roads of the built valley. Never on a night before the opening is over. Far from the player a pack is only a point that wanders
between seeded way points; within 95 m, out of view, it gets bodies (one a tick). It howls first: no pack may be within 40 m unheard. They
notice by their own perception, follow the player's blood trail (`WolfBrain` does), and fight as in the yard (the balance of `en_wolf_timber`
does not change). A chase ends at 130 m from the well, or when the player is indoors: they turn and trot off and are freed out of sight. A dead
wolf stays dead; a pack is full again after 3 nights. While an ambush is in its tell or fight, no pack comes near and none gets bodies; while
a pack is hunting, no ambush opens. The grey wolf (Miclet) is not seen while a pack has bodies, and no pack gets bodies while he stands.

## Contracts

```gdscript
# src/rules/ambush_rules.gd (A), pure, no scene access
class_name AmbushRules
static func night_key(run: int, day: int) -> int
static func roll_count(shadow: int, rng: RandomNumberGenerator, t: NightTuning) -> int                 # table of 8.8; Shadow 6 = max
static func window_s(clock: ClockTuning, t: NightTuning) -> Vector2                                   # real seconds since 05:00, 18:00 to 05:00
static func slots(count: int, rng: RandomNumberGenerator, window: Vector2) -> PackedVector3Array        # start of slice, moment, end of slice
static func region_at(xz: Vector2, t: NightTuning) -> StringName
static func open_types(shadow: int, ctx: AmbushContext, t: NightTuning) -> Dictionary[StringName, float]  # id -> weight > 0
static func pick_type(shadow: int, ctx: AmbushContext, rng: RandomNumberGenerator, t: NightTuning) -> StringName   # &"" = none
static func mob_cause(ctx: AmbushContext, night: NightState, t: NightTuning) -> StringName               # &"" = none, else the cause's key
static func is_consecrated(xz: Vector2, t: NightTuning) -> bool
static func in_village(xz: Vector2, t: NightTuning) -> bool
# AmbushContext (RefCounted, plain fields): xz, region, last_type, bloody, loud_s_ago, cede_s_ago, lit, status, total_sin,
#   sinned_here (murder or ritual within t.sin_place_m of the player), trait_exposed, evidence_key (StringName), cave_unsealed
# src/contracts/night_state.gd (A): NightState in GameState.night, to_dict/from_dict, old saves load with an empty one:
#   key, count, slots (Array[float], real s), next (index), last_type, last_end_s, mob_key, mob_night, met (Array[StringName]),
#   packs: Array[Dictionary] (wolves alive, refill night, place)
# src/rules/night_tuning.gd + content/rules/night.tres (A): PATH, every number of ambushes; region rects/circles and weights; wolves in
# src/rules/wolf_pack_rules.gd, src/rules/wolf_pack_tuning.gd + content/rules/wolf_packs.tres (C)

# src/ai/ambush_ground.gd (B): what a WaveDirector asks about where it is
class_name AmbushGround extends RefCounted
func holds(p: Vector3) -> bool                                 # inside the place, on ground a wave may use (valley: not consecrated, not indoors)
func clamp_to(p: Vector3) -> Vector3
func ground_at(space: PhysicsDirectSpaceState3D, p: Vector3) -> Vector3      # INF = no good ground
func far_point(u: float, centre: Vector3, rng: RandomNumberGenerator) -> Vector3
func open_to(space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3) -> bool
func lit(p: Vector3) -> bool
class YardGround (today's behaviour, to the same random draws: every existing test stays green unchanged), class ValleyGround
# WaveDirector: `var ground: AmbushGround` (YardGround unless a setup callable sets it), `var origin: Vector3 = INF` (the Revived's and the
#   Mob's side: gates lie on its bearing), `tell_length_s` (the tell played in this many real seconds; -1 = as today), `size_scale` (share of
#   the fodder, first meeting), `dissolve(reason: StringName)`, `signal dissolved(reason)`, `is_over()` (done or dissolved, nothing left).
# Everything in src/ai/tells, ambush_reveal.gd and shade_brain.gd asks `director.ground`, never yard numbers.

# src/ai/wolf_packs.gd (C): class_name WolfPacks extends Node; static make(world, player, opening); static current(tree);
#   is_hunting() -> bool; has_bodies() -> bool; send_away(reason)
# src/ai/night_director.gd (E): class_name NightDirector extends Node; static make(world, player, opening); static current(tree);
#   start_now(type) for the console; blocker() -> StringName
```

## Parts
- **A** rules, state, tuning (CORE). `test_ambush_rules`: 10,000 seeded nights within 2 points of the table; never more than 4; gaps.
- **B** the wave on real ground (AI): valley ground, dissolve, tell length, size. 1,000 seeded spawns in the built valley: none in a lamp's light,
  on consecrated ground, in a house, in a trunk or rock, or without a way to the player.
- **C** wolf packs (AI).
- **D** the tells at film quality (RENDER): today's torches are glowing balls, crows flat boxes, graves spheres, straw men sticks. In the valley
  they are the game's own forged things: real torches and flames (`LivingFlames`), ravens or crows with their flight, broken earth, real straw men.
- **E** `NightDirector`, the Mob, the Brigands' ways out, deeds, console commands, `GameMain`, docs (after A to D).
- Then an independent review, a played night by a bot, film, GitHub's full check.
