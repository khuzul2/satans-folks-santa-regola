# Implementation Plan: Satan's Folks: Santa Regola

How a swarm of AI agents builds the game, in which order, and how each piece proves it is finished. Behaviour: [game-design.md](game-design.md) (GD). Assets and look: [art-direction.md](art-direction.md) (AD). Code: [architecture.md](architecture.md) (AR).

**2026-12-18, campaign lore:** the human approved the decisions in GD §19 (Mestema, the herbalist witch, the wolf, ousting the priest, framing, the creeping plague, the Inquisitor at the manor, the Lord's pact, the heir, Timonio, Brucius and Sven, the altar, the Mitre epilogue). They are folded into the tasks below: new tasks M3-25, M3-26, M5-21 … M5-24 and M6-11 … M6-13, and wider *Task* or *Done when* text on M3-08, M3-14, M3-15, M3-16, M5-05, M5-06, M5-08, M5-11, M5-12, M6-01, M6-03, M6-06 … M6-10. Nothing changes in M2 or in the order of milestones.

**2026-12-19, night ambushes:** the human approved GD §8.8 and §20. New tasks M2-18, M3-27 … M3-31, M5-25 … M5-30; wider *Task* or *Done when* text on M4-01, M4-04 and M7-01. The order of milestones does not change.

**2026-12-26, Val Rendena lore:** the human approved GD §22 (the Regola's vote, the bed for the dead, the named stones, the bread, the Dance of Death, the stranger's four days, the Ancient Father, the Nardis Waterfall, autumn, the snow line, the Moresc Inn, Trento, Madruzzo and the Lodron, the Council, Vigilio). New tasks LORE-1 … LORE-13 in `tasks.csv`. The looks and sounds of LORE-1 to LORE-5 and LORE-8 can start now (the stones on the map wait for M3-17, the arrows in later runs for M3-14, candles at the beds for LORE-6); the others wait for the dialogue runtime (M3-01) or for a place. IDs from M3 to M6 without a row in `tasks.csv` have their status here. M5-24, M6-01, M6-03 and M6-13 write their texts by GD §12 and §12.4. The order of milestones does not change.

---

## 1. Roadmap

| Milestone | GDD build order | Result | Human gate |
|---|---|---|---|
| **M0** Foundation | – | Project, contracts, test harness, asset tools. Nothing to play | – |
| **M1** Atmosphere and village shell | 1 | Walk through the dream, inn, square and forest edge through a whole day | TG1, TG2, TG5 |
| **M2** Combat and gore | 2 | An arena that is fun with every slice weapon | TG3, TG4 |
| **M3** Social, sin and AI loop | 3 | The village lives, remembers and tempts | TG5, TG6 |
| **M4** Vertical slice | 4, first half | "The Dream and the First Dawn", 35–45 minutes | **TG7: go or no-go** |
| **M5** The whole valley | 4, second half | All places, creatures, weapons, rituals | TG6 for the other monsters |
| **M6** Story and endings | 4, second half | All Truths, cast, four endings, Legacy | Story review |
| **M7** Finish | – | Balance, performance, accessibility, release build | Release |

M1 and M2 run **in parallel** after M0. M3 starts when the M1 village shell and the M2 damage pipeline exist, except M3-01, M3-03 and M3-13, which need only M0 and should start early because much depends on them. Nothing from M5 on starts before the human passes TG7, because the slice may change the design.

## 2. Roles

One agent holds one role per task. **This table is the only authority on who may change which folder.**

| Role | Owns | Typical work |
|---|---|---|
| **INTEGRATOR** | `project.godot`, `src/contracts/`, `scenes/main.tscn`, `tasks.csv`, git settings, these documents | Assigns tasks, merges, resolves conflicts. Writes no features |
| **CORE** | `src/autoload/`, `src/rules/`, `content/rules/`, `content/deeds/` | Pure rules, state, clock, `Soul` |
| **RENDER** | `shaders/`, `src/render/`, `content/light/`, `tools/capture/` | Materials, light, fog, performance |
| **FORGE** | `tools/forge/`, `tools/import/`, `assets/library/`, `assets/forged/`, `scenes/props/`, `content_src/characters/`, `content_src/models/`, `content_src/materials/` | Characters, creatures, kits, textures, imports |
| **WORLD** | `src/world/`, `scenes/world/`, `content_src/world/`, `content/places/`, `tools/world/` | Terrain, buildings, doors, locks, weather |
| **COMBAT** | `src/player/`, `src/combat/`, `scenes/player/`, `scenes/arenas/`, `content/weapons/`, `content/moves/` | Controller, weapons, wounds |
| **AI** | `src/ai/`, `src/fauna/`, `scenes/actors/`, `content/actors/`, `content/schedules/` | Brains, perception, schedules |
| **SYSTEMS** | `src/craft/`, `src/meta/`, `content/items/`, `content/recipes/`, `content/rituals/`, `content/marks/` | Alchemy, rituals, saving, Legacy, endings |
| **NARRATIVE** | `src/social/`, `content_src/dialogue/`, `content/dialogue/`, `content/truths/` | Dialogue system, errands, writing |
| **UI** | `src/ui/`, `scenes/ui/`, `content_src/ui/`, `assets/ui/` | Indicators, journal, menus |
| **AUDIO** | `src/audio/`, `tools/audio/`, `assets/audio/`, `content/audio/`, `default_bus_layout.tres` | Sounds, synthesis, mix |
| **QA** | `tests/framework/`, `tests/sim/`, `tests/perf/`, `tests/golden/`, `tools/gd.py`, `tools/validate/` | Harness, bots, reviews |

**Shared by rule:** every role writes its own tests in `tests/unit/<role>/` and `tests/integration/<role>/`, its own texts in `content_src/text/<role>.csv`, its own asset requests in `content_src/assets/manifest/<role>.json`, and may add its own `src/rules/<system>_rules.gd`. The autoloads `Audio` and `Saves` stay thin: their logic lives with AUDIO and SYSTEMS.

**Two roles in one task:** the integrator gives it to two agents as `<ID>a` and `<ID>b`. The first role leads and merges last.

**Capacity:** at most 6 writing agents at once, at most 1 windowed capture, at most 3 Blender processes, 1 agent on the Blender MCP. More agents than that cause merge conflicts, not speed.

## 3. How to work

### 3.1 The life of a task

1. **Get assigned.** The integrator gives you a task whose *Needs* are all merged. Agents never pick for themselves, or two take the same one. `tasks.csv` on `main` (ID, status, agent, branch, last update) is the only tracker, and only the integrator writes it.
2. **Branch** `task/<ID>-<slug>` in its own worktree `C:\dev\sfsr-wt\<ID>`; keep the path short, library names are long. Run `python tools/gd.py import` before anything else (AR §1).
3. **Read** only the sections named in the task. Do not load all four documents every time.
4. **Build** within your folders. Need a change elsewhere? Ask the owner or the integrator; do not edit it. Whatever can be seen is built at film quality at once (AD §1.1), never as a simple version to be replaced later.
5. **Prove** it: add or extend tests, run `python tools/gd.py check`, and for anything visible make captures and look at them.
6. **Report** in at most 25 lines: what changed, evidence (test names, image paths, numbers), what is not done, risks.
7. **Review** by a different agent, against the *Done when* column and the documents, not against the author's report.
8. **Merge** by the integrator, one branch at a time, with `check` run again on the merged result.

### 3.2 Definition of done, for every task

- The *Done when* column is met and shown by a test, a capture or a number.
- `python tools/gd.py check` passes on the merged tree.
- No new warnings, no `TODO` without a task ID, no placeholder left unnamed in the report.
- **Whatever is new to see meets AD §1.1** (human, 2026-12-29): film quality, connected to everything AR §13.3 lists, shown in pictures from the game. This also holds where a task below still names a smaller number of triangles.
- Balance values are in `.tres`, ids follow AR §10, new assets are in the manifest.
- The documents still describe the game. If not, the same branch updates them (the integrator approves).

### 3.3 When something is unclear

| Situation | Do |
|---|---|
| A number is missing | Choose one, put it in `.tres`, list it in the report |
| Two documents disagree | Follow AR's priority rule, report it to the integrator |
| An asset is missing or unusable | Go through the four routes of AD §4 in order, then the fallback in AD §6, §7 or §11.2; if none, a grey box named `PLACEHOLDER_<id>` and a new task |
| A contract must change | Stop, write the proposal to the integrator, work on something else |
| A question from GD §18 | Use the default, never wait |
| A taste gate | Deliver the alternatives, stop that line of work, take other tasks |
| The same failure three times | Stop, report what was tried and the smallest failing case. Do not weaken the test |

### 3.4 When an agent disappears

- Commit to the task branch and push at least every 30 minutes and before every long run. The commit message says what works and what is next.
- After 60 minutes without a commit or message, the integrator marks the task free. The next agent continues the **same branch**: read `git log` and the last message, run `check`, then go on.
- The integrator is replaceable too: everything it knows is in `tasks.csv`, git and these documents.

### 3.5 Never

- Claim that something works without running it, or quote exit code 0 as proof (AR §1).
- Change, skip or delete a test to get a merge through.
- Invent asset names, proper names for the cast, or tabletop lore.
- Commit an asset that comes from none of the four routes in AD §4, or whose manifest entry lacks source and licence (AR §13.1).
- Create an account, sign in, enter a key, buy credits or go over the Tripo3D budget. Those are the human's. Without a budget, Tripo3D stays unused.
- Push tabletop rule text, secrets or the human's personal data: **the repository is public.**
- Violate the content limits in GD §12.3.

## 4. M0: Foundation

Goal: after M0, six agents can work without colliding. Keep M0 strictly sequential where the table says so.

| ID | Owner | Task | Needs | Done when |
|---|---|---|---|---|
| M0-01 | INTEGRATOR | `project.godot` (Forward+, Jolt, AgX, typing rules, input map, layers of AR §5.5), bus layout, folders, `tasks.csv`, `.gitignore`, `.gitattributes` with LFS and LF line endings | – | Project opens; a file with `:=` fails to parse; a text file has the same bytes after a fresh clone |
| M0-02 | QA | `tools/gd.py` with every command of AR §12.1, locks, log scan | M0-01 | A scene with a script error is reported as **failed**. A hanging scene is killed and **no Godot process is left**. A lock left by a dead process is taken over |
| M0-03 | INTEGRATOR | `src/contracts/`: everything in AR §5.3–§5.5, the state classes of AR §9, Resource scripts of AR §10. All `Bus` signals. Empty autoload scripts, shader globals and translation files registered in `project.godot` | M0-01 | All compile; one sample `.tres` per type loads; a full `GameState` survives `to_dict` and `from_dict` |
| M0-04 | QA | Test runner, `TestCase`, sample tests, `check` | M0-02 | A failing sample test makes `check` fail |
| M0-05 | CORE | Autoloads of AR §5 with real `Log`, `Rng`, `Content`, `Game`; working stubs for the rest | M0-03, M0-04 | Every method in AR §5.2 can be called in a test |
| M0-06 | CORE | Pure rules: `ClockRules`, `ShadowRules`, `SinRules`, `StandingRules`, `WoundTrack`, `DetectionRules`, `CombatRules`, their tuning files and all `DeedDef`s | M0-03, M0-04 | Every table in GD §2, §4, §6, §7, §8.2, §8.3, §10 has a unit test |
| M0-07 | FORGE | `fetch_assets.py` for library and web sources, the manifests with the fields of AR §13.1, import presets, licence copy. Fetch what M1–M3 need from the allowed packs of AD §4.2, and the two fonts | M0-02 | A fresh clone plus one command gives identical `assets/library/`; a file whose SHA-256 differs is refused |
| M0-08 | FORGE | `paint_textures.py`, the texture sets of AD §4.3 and `tex_hatch` | M0-07 | Before and after sheet; roughness files unchanged byte for byte |
| M0-09 | FORGE | Shared animation library resource with footstep and hit markers | M0-07 | Every clip plays on both bodies; the list of clips is exported to `content_src/assets/clips.md` |
| M0-10 | RENDER | Capture tools: look-dev room, turntable, filmstrip, camera tour, report | M0-02, M0-03 | Each writes PNGs and `report.json` on this machine |
| M0-11 | QA | Content validator and asset validator, with one deliberately broken sample for each rule | M0-03, M0-04, M0-07 | Each broken sample is caught |
| M0-12 | QA | GitHub Actions running `check` without captures ◆ | M0-04 | Green on `main`. If minutes or LFS quota are a problem, local `check` is enough: say so |
| M0-13 | FORGE | Kit conversion: village, ruins, props and nature kits with shared textures (no copies inside each file), `remap.json`, collision, tree LODs and billboards | M0-07, M0-08 | A test street uses at most 30 materials; every module snaps; each tree has 3 levels and a billboard |
| M0-14 | FORGE | Held items of AD §8 in metres, with `grip_main` and `grip_off` markers; garlic, relic, bandage, staff; forged props of AD §7; first-person arms cut from the library body | M0-07, M0-08 | Contact sheet with a 1 m ruler; sizes match AD §8 within 3% |
| M0-15 | QA | Debug console, `--cmd`, `PerfProbe` | M0-05 | Every command of AR §12.4 runs from the command line |
| M0-16 | FORGE | Blender MCP, the Tripo CLI server and Tripo Studio MCP are installed and registered (AR §13.2, 2026-12-18). Tripo generation goes through Studio MCP, on the human's Studio credits; the CLI server stays unfunded. Left: once the human has named a budget in Studio credits, make one relic and one hen with each tool, through the whole pipeline, one billed step at a time; decide on sharing them with worktrees | M0-08, M0-14 | Per tool: works or is closed, with time and cost per finished asset in the report. Nothing waits for this task |

**Order:** 01 → (02, 03) → (04, 07) → (05, 08, 10) → the rest in parallel.
**Exit:** 01–06 are merged: the contracts are frozen and gameplay work may start. `check` takes under 3 minutes. 07–15 may still be running; each later task names the ones it needs.

## 5. M1: Atmosphere and village shell

| ID | Owner | Task | Needs | Done when |
|---|---|---|---|---|
| M1-01 | RENDER | `master_world` shader: PBR, triplanar, hatching, crevice ink, wetness, grime | M0-08, M0-10 | Look-dev captures at 3 woodcut strengths, dry and wet |
| M1-02 | RENDER | `WorldEnvironmentController`, `LightKey`s for 4 phases and 4 weathers, fog, Shadow grades 1–3, `LampRegistry` | M0-05, M1-13 | 24-hour time-lapse without jumps; night values of AD §2.2 measured; never more than 6 shadow lamps |
| M1-03 | – | **TG1 Look:** present M1-01 and M1-02 on one house, pine, mud and lantern | M1-01, M1-02, M0-13, M0-14 | The human has chosen |
| M1-04 | FORGE | `forge_humanoid.py` steps 1–5 and 7–10 with garments hose, tunic, skirt, apron, hood, boots, gloves, cassock, headscarf | M0-08, M0-09, M1-18 | 6 villagers within 4,000 triangles; every defect listed in AD §5.1 is gone |
| M1-05 | – | **TG2 People** | M1-04 | The human has chosen proportions and faces |
| M1-06 | FORGE | Segments, stump caps, UV2 encoding (AR §6.4) | M1-04, M1-18 | All 13 segments can be hidden and shown alone; capture from 4 sides |
| M1-07 | WORLD | Heightmap, splat, chunk builder, holes, for 48 chunks: `ix` 6–11 × `iz` 6–12, plus the arrival road `ix` 7–8 × `iz` 13–15. Placeholder material until M1-19 | M0-05, M0-08 | Walkable from the arrival point to the well; a ball falls through every hole and nowhere else; fog turns the player back at the edge |
| M1-08 | WORLD | `Interactable`, doors, locks and keys, containers as scenes | M1-09, M2-01 | A bot walks from the arrival point to the inn room and opens every door; picking takes 6 s and 12 s |
| M1-09 | WORLD | Inn with safe room, common room, loft | M1-07, M0-13 | Every room reachable; snapped to the 2 m grid; no gaps in the capture tour |
| M1-10 | WORLD | Square, well, church exterior with tower, forge, herbalist's house, 4 houses as shells | M1-07, M1-02, M0-13, M0-14 | Landmark rule of AD §7 holds at 60 m in fog |
| M1-11 | WORLD | South-eastern forest edge, vegetation as MultiMesh with LOD and billboards | M1-07, M1-19, M0-13 | Forest camera within budget |
| M1-12 | WORLD | Dream World: inverted flooded church, walkable, 3 stations for the dialogue | M1-02, M1-09, M1-19 | Runs from falling asleep to waking, with placeholder text; can also be entered for one minute and left again (final command) |
| M1-13 | CORE | `Clock` with phases, bells and holding; `ScheduleRules` | M0-06 | Cycle lasts 1,200 s ± 1; nothing but dialogue changes its speed |
| M1-14 | AUDIO | Bell, drone and ambience synthesis; ambience layers; bus layout; steps by surface | M0-05, M0-07, M0-09 | 3-minute recording for **TG5**; loudness values of AD §11.2 measured |
| M1-15 | WORLD | Weather: rain, storm, fog, wetness, puddles | M1-02, M1-19 | Rain event in the time-lapse; wetness rises and dries |
| M1-16 | WORLD | Chunk streaming with loading budget; `bake_nav` | M1-07 | Sprint through 400 m with no frame above 25 ms; a path exists from the arrival point to every door |
| M1-17 | QA | Performance tour of the slice area | M1-09 … M1-16 | AD §9 limits hold, or the report names the cause |
| M1-18 | RENDER | `master_skin` shader: segments, caps, wear mask, blood (AR §6.4) | M0-10 | A test mesh hides and shows each of 13 segments |
| M1-19 | RENDER | `water`, `flame`, `billboard_tree` and the splat mode of `master_world` | M1-01 | Look-dev captures |
| M1-20 | AUDIO | Voices and animals of AD §11.3: fetch what agents may fetch, give the human the list of the rest, then trim, clean and level what arrives in `inbox/audio/` | M0-07 | Each file has its page, author and licence wording in the manifest; spectrogram sheet for TG5. The task closes with what is there: missing sounds keep their placeholder |

**Parallel lines:** RENDER 18, 01 → 19, 02 → 03; FORGE 04–06; WORLD 07 → 09 → 08, 10–12, 15, 16; AUDIO 14; CORE 13 first.
**Exit:** a person walks from the arrival through the dream to the inn, and around the village for a full cycle. TG1, TG2 and TG5 are passed.

## 6. M2: Combat and gore

Runs beside M1 in `scenes/arenas/combat_arena.tscn`, a grey-box yard with a wall, stairs, an edge, mud and darkness. Uses library bodies until M1-04 delivers. **Every weapon, movement and wound value is multiplied by `Soul.modifier`** (AR §5.2) from the start.

| ID | Owner | Task | Needs | Done when |
|---|---|---|---|---|
| M2-01 | COMBAT | Player controller and state machine (AR §6.3), input buffer, stamina | M0-05 | Bot runs every transition; input to motion under 2 frames |
| M2-02 | COMBAT | First-person rig: arms, grip markers, two-bone IK, sway | M0-09, M0-14 | Filmstrips without stretched arms |
| M2-03 | COMBAT | `MoveDef` player, weapon sweeps, hit-stop, camera kick | M2-01, M2-02 | Hit within 250 ms; no pass-through at 30 FPS |
| M2-04 | COMBAT | Knife, pitchfork, club, handaxe, arming sword: light chain and heavy | M2-03 | Filmstrips; damage per table in GD §8.5 |
| M2-05 | COMBAT | Block, parry, riposte, shove, dodge, shields | M2-03 | Parry window 180 ms ± 1 frame in a test |
| M2-06 | COMBAT | Bow, crossbow with four-stage crank, throwing knives, retrievable projectiles | M2-03, M2-07, M2-17 | Bolts stick to bones and can be pulled out; crank resumes |
| M2-07 | AI | Combat dummy, then `en_villager`, `en_watchman` and `en_wolf` with attack tokens | M0-06, M2-03, M2-16 | 3 wolves flank; never more than 2 melee attackers |
| M2-08 | COMBAT | Hit zones, stagger, knock-down, disarm, shield break, ragdoll death | M2-04, M2-07 | One integration test per state |
| M2-09 | COMBAT | Wounds, bleeding, Emergency Bandage, bleed-out | M2-01 | Every row of GD §8.3 tested, including the three-bandage limit |
| M2-10 | COMBAT | Off-hand: lantern, torch, ward, shield; dropping and picking up light; fire spread | M2-01, M1-02, M1-19 | Two-handed weapon drops the burning light; it can be picked up |
| M2-11 | RENDER | Blood: particles, decals, drying, washing off by rain, `blood_amount` on skin, clothes, weapons | M0-10, M1-18 | Budget of AD §9 holds with 200 decals; rain clears the yard but not the inside |
| M2-12 | COMBAT | Cede to Ire: surge, executions (3), dismemberment, `DismemberGuard`, aftermath | M1-06, M2-08, M2-11, M3-03 | Severs only under Ire and only adults; 24-limb limit |
| M2-13 | UI | Woodcut indicators: wound, stamina, parry, Cede prompt; the two fonts as a theme | M0-05, M3-03 | Nothing visible while unhurt and idle |
| M2-14 | AUDIO | Combat sound set with variation, occlusion and the mix under combat | M2-04 | No sound repeats twice in a row; peak values hold |
| M2-15 | – | **TG3 Combat** and **TG4 Gore** as a playable build | M2-01 … M2-14 | The human says it is fun. If not, iterate here and nowhere else |
| M2-16 | FORGE | Wolf, dog, hen, crow (AD §6) | M0-08, M1-18 | Filmstrip of each clip |
| M2-18 | COMBAT, AI | Horde prototype in the arena: the fodder token pool of 4 (GD §8.8), grey-box fodder, a humanoid elite; a debug key spawns a wave. Part of the TG3 pack, so the human judges the frenzy | M2-07, M2-10 | A bot fights 50 seeded waves without errors; never more than 2 elite and 4 fodder melee attackers at once |
| M2-17 | FORGE | `pose_clips.py` and the missing clips of AD §5.4: bow, crossbow, pole thrust, kneeling, cowering, sweeping, hammering, pillory | M0-09 | Filmstrip of each clip on both bodies |

**Exit:** TG3 and TG4 passed. A bot fights 100 seeded duels without errors.

## 7. M3: Social, sin and AI loop

| ID | Owner | Task | Needs | Done when |
|---|---|---|---|---|
| M3-01 | NARRATIVE | Dialogue runtime, compiler, conditions, effects, bark hooks, 25% clock | M0-11, M3-13 | Validator finds unreachable nodes; save and reload in mid-conversation works |
| M3-02 | UI | Dialogue view, subtitles, Cede prompt in dialogue | M3-01 | Works with mouse, keyboard and gamepad |
| M3-03 | CORE | `Soul` complete: Cede, Brink, Surrender, marks, temptation logic, deeds, all modifiers. **May start right after M0-06** | M0-06 | `bot_tempted` runs; counters, timers and modifiers of GD §4 and §5 tested. Their effects in play are M3-24 |
| M3-04 | UI | Temptation check, Brink effect, tunnel vision, accessibility alternatives | M3-03 | Band width formula visible in a test; timed-press option works |
| M3-05 | AI | Perception, light sampling, noise, suspicion, witnesses | M1-02, M2-07 | GD §7 formula measured in a test yard; lantern visible at 40 m |
| M3-06 | AI | Schedules, simulation levels, navigation, doors | M1-08, M1-09, M1-10, M1-13, M1-16 | Any NPC is where the pure rule says, at 20 random times |
| M3-07 | FORGE | 4 key characters, 8 ambient recipes in variants, 2 watchmen, 2 children, the Legacy Hollow | M1-05, M1-06 | Within budget; recognisable at 20 m in fog |
| M3-08 | NARRATIVE | Writing for the slice: Satan, innkeeper, blacksmith, herbalist ("the witch", the priest's enemy), housekeeper, ambient lines that name the rival villages and the burned house, R1 page | M3-01 | Every sin path in GD §16 has fallout the same day |
| M3-09 | AI | Ambient villagers: daily life, reactions, panic, barks; dogs, hens, crows | M3-06, M3-07, M2-16, M2-17 | A village day recorded as time-lapse shows no idle crowd |
| M3-10 | SYSTEMS | Inventory, worn slots (hood, gloves, boots), containers, economy, shops, evidence, blood washing | M0-05, M3-05 | Theft is found at the next bell of GD §4 |
| M3-11 | SYSTEMS | Alchemy bench with three steps, 4 recipes for the slice | M3-10 | 20–40 s per brew; a missed step gives half |
| M3-12 | SYSTEMS | Ritual circle, R1, mandrake harvest, botch | M3-10, M3-03 | Order matters; being hit causes a botch |
| M3-13 | SYSTEMS | Saving, loading, crash safety, versions. **May start right after M0-05** | M0-05 | Killing the process 50 times at random loses at most 60 s, never a file, and never undoes a death |
| M3-14 | SYSTEMS | Permadeath, Fate Roll, scars, Legacy Hollow, next run as the heir (GD §11) | M3-13, M3-03, M3-21 | `bot_legacy` passes; the next run is framed as the dead one's child |
| M3-15 | FORGE | Baron Miclet: 3 alternatives, then the chosen one; his grey-wolf form with a man's eyes (GD §8.7) | M1-06 | **TG6** passed; film quality (AD §1.1); the wolf reads as wrong at 35 m in fog |
| M3-16 | AI | `MicletDirector` for Shadow 1–5 (the wolf sighting at 1, watching as the wolf at 2), wards, sink into the earth, silver and fire. Done in MOOD-14: the director, the wolf sighting at Shadow 1 and 2 (seeded, saved, leaves when approached, not an enemy), its tests; still open: Shadow 3 to 5, wards, earth sinking, silver and fire; the haunting is blocked in a talk (`Bus.dialogue_started`/`dialogue_ended`), but no dialogue system emits them yet: check it when one does | M3-15, M3-05, M2-10 | One test per row of GD §8.7 |
| M3-17 | UI | Journal, map, mirror, basin, inventory | M3-10 | Next lead is always readable in one sentence |
| M3-18 | SYSTEMS | Status effects on prices, doors, greetings; scapegoating | M3-03, M3-06 | All rows of GD §6 tested |
| M3-19 | AUDIO | Barks, Shadow drone layers 1–3, Miclet cues, Dream sound | M3-01, M1-14, M1-20 | **TG5** second part |
| M3-20 | FORGE | Forged first-person arms with sleeves and gloves; the 4 traits at 2 stages on arms, body and eyes | M1-06, M0-14 | Contact sheet, each trait visible at its distance in GD §5 |
| M3-21 | AI | `en_hollow` brain, using the weapon and traits of the dead character | M2-07, M3-07 | Fights with every slice weapon |
| M3-22 | NARRATIVE | Errands of 3 kinds, market morning. The church stays closed in the slice | M3-01, M3-06 | Standing can rise to +1 in the slice without a crime |
| M3-23 | SYSTEMS | The inn room: kettle and healing, storage, break-ins; herbalist healing | M2-09, M3-06 | Both healings as in GD §8.3; break-in chances of GD §2 hold over 1,000 seeded nights; no input anywhere skips time |
| M3-25 | WORLD | The burned plague house in the village; the three-hooked sign of the Three Witches at the crossroads (GD §3, §12) | M1-08, M1-11 | Capture tour; the ruin reads as old fire, not new; the sign is found, never pointed at |
| M3-26 | CORE | Deeds of GD §19: `deed_priest_ousted`, `deed_framed`, `deed_lord_pact`, `deed_plague_burned`; plague murder counted as murder | M3-03 | Unit test per deed; the §10 balance test still proves both playstyles |
| M3-27 | CORE | `AmbushRules` (pure) and `ambush_tuning.tres`: the nightly roll, slots, Shadow gates, gaps, region weights, weights by state (GD §8.8) | M3-03, M1-13 | Over 10,000 seeded nights the counts match the table within 2 points; never more than 4; gaps always hold |
| M3-28 | AI | `NightDirector`: quiet, tell, ambush, relax; spawning in darkness; reaching safety dissolves a wave; save and load | M3-27, M3-05, M3-13 | A test per state change; over 1,000 seeded spawns none is in view, in a lamp's light or on consecrated ground |
| M3-29 | AUDIO, RENDER | Tell kit: crows fleeing, the bell rung out of hours or tolling alone, whips and chant with "Sinner!" barks, moaning, red eyes, the three-voice lullaby, a hunting horn; a subtitle and a visual twin for each | M1-14, M1-15, M2-16, M3-19 | Each tell readable with sound off; **TG5** for the sounds |
| M3-30 | AI | The Mob: zealot leader, kills booked as murder, breaking when he falls, a 60 s search, the cultist and pact ways out | M3-28, M3-09, M3-18 | A test per rule; a mob never forms without its cause |
| M3-31 | AI | The Brigands: bribe with Avarice, cow with Pride, flee at half strength | M3-28, M3-24, M2-07 | A test for each way out of the fight |
| M3-24 | SYSTEMS | Cede effects of Lust, Avarice and Pride in the world and in dialogue; proof that every trait modifier arrives | M3-01, M3-03, M3-10 | One integration test per cell of the tables in GD §4 and §5; gaps go to the folder owner |

**Order:** 01, 03, 05, 06, 13 first. They unblock everything else.
**Exit:** one full cycle in the slice area where a crime at night has visible consequences by day.

## 8. M4: Vertical slice

| ID | Owner | Task | Needs | Done when |
|---|---|---|---|---|
| M4-01 | SYSTEMS | `SliceDirector` and `shadow_rules_slice.tres`; the 12 beats of GD §16; slice ambushes: the Brigands, the Mob, red eyes as a tell only | M1, M2, M3 | A scripted bot passes all beats in one run |
| M4-02 | WORLD | Final dressing of the slice area, light pass, sight lines | M1-03, M1-17 | Camera tour reviewed image by image |
| M4-03 | NARRATIVE | Dream: final text, pacing, the free Cede | M1-12, M3-08 | 4–6 minutes |
| M4-04 | COMBAT | Balance of the slice night, ambushes included | M4-01 | Bot of medium skill survives 40–60% of 200 seeded nights ◆ |
| M4-05 | UI | Title screen, pause, settings, accessibility, controls | M3-17 | Every option in GD §14 works and persists |
| M4-06 | RENDER | Performance | M4-02 | AD §9 over the whole slice; no frame above 33 ms |
| M4-07 | QA | Windows export, crash log, 10 complete runs by agents on different seeds | M4-01 | No blocker, no soft lock |
| M4-08 | – | **TG7: the human plays the slice** | all above | Go, change, or stop |

**After TG7** the integrator updates all four documents with what the slice taught, before any M5 task starts.

## 9. M5: The whole valley

| ID | Owner | Task | Needs | Done when |
|---|---|---|---|---|
| M5-01 | WORLD | All 256 chunks, roads, streams, cliffs, edges | M4 | Bot visits every place of GD §3 on foot; no way out of the map |
| M5-02 | WORLD | Church interior with daily Mass, crypt, churchyard, 3 stealth routes | M5-01 | Each route works without being seen |
| M5-03 | WORLD | Rectory and library, priest's house, housekeeper's home | M5-01 | Formula halves and registers placed |
| M5-04 | WORLD | Bakery, remaining houses with interiors and loot | M5-01 | Tier 1 gear reachable on day 1 |
| M5-05 | WORLD | Manor, library, barracks; the Inquisitor's rooms in the manor; the cellar end of the altar tunnel; the Lord's banners at the barracks | M5-01 | Tier 3 weapons; formula halves; T5; R1 can put the manor to sleep |
| M5-06 | WORLD | Forgotten Crypt and the altar beneath it (`poi_miclet_altar`), the collapsed tunnel to the manor cellar (GD §3) | M5-01, M5-05 | Opening it is a deed; coffin; T6 circle; the altar reached from the crypt floor and, once cleared, from the manor |
| M5-07 | WORLD | Plague Cave as a place, the seal with three chains, sealed and open | M5-01, M5-19 | T7 audible at the mouth in both states; seal breaks as in GD §3; burnable |
| M5-08 | WORLD | Hunter's hut, Mestema's hut (charts, bones, a broken altar stone), crossroads | M5-01 | Supplies and T4 in place |
| M5-09 | FORGE | Bear, goat, cat, sheep, pig, cow, deer, stag, squirrel, small birds, blighted variants | M1-06, M2-16, M4-08 | Each animation checked in a filmstrip |
| M5-10 | AI | Wildlife ecology: blood attraction, weather, flight, bear territory | M5-09, M5-01 | Simulated week keeps numbers within ±30% |
| M5-11 | FORGE | Inquisitor, men-at-arms, 3 abominations, demon; Timonio, Brucius (the innkeeper) and Sven (with his son among the children), Sven's cart | M1-06, M4-08 | **TG6** second part; the three campaign NPCs recognisable at 20 m in fog |
| M5-12 | AI | The priest's letter, carried by Sven, arrival, patrols, curfew, interrogation, capture; Inquisitor as NPC lodged at the manor and as boss with ward; from Shadow 5 his nights hunting the Baron, and their fight | M5-11, M5-03, M5-05, M5-20 | One test per Inquisition row of GD §7, §8.6 and §10 |
| M5-13 | AI | Abominations, demons, blighted animals | M5-11, M5-09 | Same |
| M5-14 | COMBAT | Falchion, hammer, longsword, halberd, heater shield; 1 execution each | M4 | Filmstrips and damage tests |
| M5-15 | SYSTEMS | Remaining recipes, traps, garlic, relics | M3-11, M4-08 | All of GD §9.1 |
| M5-16 | SYSTEMS | R2–R6, two-half formulas, all harvest activities | M3-12, M5-02 … 08 | All of GD §9.2 and §9.3 except R7 |
| M5-17 | RENDER, AUDIO | Shadow 4–6 grades, drone layers 4–6, valley acoustics of the bell | M1-02, M3-19, M4-08 | Time-lapse at each level |
| M5-18 | QA | Balance bot `bot_butcher` over the whole valley, seen and unseen | M5-16 | Reaches Shadow 5 both ways |
| M5-19 | FORGE | `forge_cave.py`: tunnels, mouth, hanging chains that break | M4-08 | Capture tour; collision without gaps |
| M5-20 | AI | Miclet in his crypt: sleep by day, bargain, waking him fully, the fight to the end | M5-06, M3-16 | One test per bullet of GD §8.7 |

| M5-21 | SYSTEMS | Framing: planting, evidence redirected three times (two for the hunter), the pillory and the taking away, found-out frames (GD §6) | M3-10, M3-18, M5-12 | One test per rule; a framed hunter loses T5 but the manor desk still gives it |
| M5-22 | AI, SYSTEMS | The creeping plague from Shadow 4: chalk crosses, coughing, keeping indoors, death after 3 cycles, herbalist treatment; burning a marked house (GD §6, §10) | M5-04, M5-15, M3-26 | A simulated week at Shadow 4 marks 7 houses; arson standing and murder counted as specified |
| M5-23 | AI | Schedules and brains of Timonio (bells, church, rectory), Gandolfo the captain (barracks, rounds with the watch) and Sven (inn yard, leaves at Sext, back at dawn, offscreen in between) | M5-11, M3-06 | Each is where the pure rule says, at 20 random times; Sven's absence holds letters as GD §10 says |
| M5-25 | FORGE | Ambush enemies: Straw Men, penitents and the cross-bearer, the Revived, the Struck, shades, the Three Sisters and their thralls, brigands (GD §8.8) | M1-06, M4-08 | **TG6** for each; each reads as wrong at 20 m in fog |
| M5-26 | WORLD | The old graveyard (`poi_graveyard`) and the ambush region map of the whole valley | M5-01, M5-02 | Every point of the map belongs to one region; the graveyard lies outside consecrated ground |
| M5-27 | AI | The Straw Men and the Revived | M5-25, M5-26 | Straw Men never move in view; the Revived rise again unless beheaded, burned, salted or killed by a strong melee blow to the head, and sink at dawn |
| M5-28 | AI | The Penitents | M5-25, M5-15 | Pain makes them stronger below half health; a relic kneels the weak ones; the cross-bearer's death kneels all |
| M5-29 | AI | The Struck, and their leak into the village from Shadow 4 | M5-25, M5-07, M5-22 | Crouched and still, a player is passed by 10 Struck 9 times in 10; fire spreads between them |
| M5-30 | AI | Red Eyes in the Night and the Three Sisters | M5-13, M5-25 | No shade enters a lamp's light; the sisters die only in order |
| M5-24 | NARRATIVE | Letters and news from offscreen: Trento and its prince-bishop Madruzzo, the Count of Lodron, Marzaniga and Pertinego; errands that name them (GD §3) | M3-22 | At least one piece of outside news reaches the village every 2 cycles |

Places are separate scenes, so M5-02 to M5-08 can run in parallel.

## 10. M6: Story and endings

| ID | Owner | Task | Needs | Done when |
|---|---|---|---|---|
| M6-01 | NARRATIVE | Full dialogue for the 13 key roles, per Act and Status, with the campaign lore of GD §12 (Mestema, the witch, the breaking Inquisitor, Timonio, Brucius, Sven) | M5 | 2,200 words each ± 20%; validator clean |
| M6-02 | NARRATIVE | Seven Truths: finding, speaking, reactions, journal; balance bot `bot_quiet` | M6-01 | Every Truth solvable with its witness dead; `bot_quiet` reaches Shadow 5 with any six Truths |
| M6-03 | NARRATIVE | 22 ambient villagers, 4 quiet cultists, children; talk of the rival villages, the plague crosses and the three-hooked sign | M6-01 | No line repeats within one cycle |
| M6-04 | AI | Obsession, cultist allies, stand-ins for dead NPCs | M6-01 | One test each |
| M6-05 | SYSTEMS | `EndingDirector`: the final command in the Dream, Shadow 6, the held night, with stub objectives | M5 | All four endings can be begun, won and lost with stubs |
| M6-06 | SYSTEMS, WORLD | Ending 1 with R7; ending 2 at the altar with the burning road | M6-05 | Played through by an agent |
| M6-07 | SYSTEMS, AI | Ending 3 at the altar; ending 4 as a three-way war with Cede disabled and the clean death | M6-05, M6-06 | Played through by an agent; `bot_endings` passes for all four |
| M6-08 | NARRATIVE, UI | Epilogues: 4 for ending 1 plus the Mitre, 1 each for 2 and 3, 2 for ending 4; valley record in the menu | M6-06, M6-07, M6-11, M6-12 | 9 epilogues reachable |
| M6-09 | SYSTEMS | Legacy over the whole valley, 5 deaths, fresh valley; the heir's letter marks one found Truth | M6-05, M6-02 | `bot_legacy` with all scars; the letter never marks a Truth as spoken |
| M6-11 | NARRATIVE, SYSTEMS | Ousting the priest: the three routes (T5 at Mass, the swapped letter, the draught), Timonio as curate (GD §10) | M6-01, M6-02, M5-23 | Each route played through by an agent; the Inquisition comes a cycle late with 4 pairs |
| M6-12 | NARRATIVE, SYSTEMS | The Lord's pact with Gandolfo, its favour, its effects and its breaking (GD §10) | M6-01, M5-12, M5-23 | One test per rule; the sergeant offers it if Gandolfo is dead |
| M6-13 | NARRATIVE | Documents of the lore: the Inquisitor's journal, Mestema's riddles and his never-spoken name, the burned house's stories, three hints of the Three Witches that never resolve | M6-01 | Each findable; the journal states no answer to the Three Witches |
| M6-10 | – | **Story review** with the human: names, tone, endings | M6-08, M6-13 | Q4 answered or role names confirmed for the 7 still unnamed |

## 11. M7: Finish

| ID | Owner | Task | Needs | Done when |
|---|---|---|---|---|
| M7-01 | QA | Balance: 1,000 simulated runs per bot; length of a run; ambush survival at every Shadow | M6 | 24–30 cycles on average for a first ending; a medium bot survives 70–85% of ambushes |
| M7-02 | RENDER | Performance in the whole valley, shader warm-up | M6 | AD §9 everywhere; real RTX 2060 measurement if the human can provide one |
| M7-03 | UI | Accessibility audit, gamepad, text scaling, translation keys | M6 | Complete game playable with a gamepad and without sound |
| M7-04 | AUDIO | Final mix; replace placeholder voices and animals with better CC0 recordings | M6 | Last TG5 |
| M7-05 | QA | Soak: 4 hours of play without growing memory | M7-02 | Under 5% growth after the first hour |
| M7-06 | QA | Bug bash: 10 agents, 10 playstyles | M7-01 | No blocker open |
| M7-07 | INTEGRATOR | Credits from licences, build, version, store content description including GD §12.3; a draft for the store's question about AI-made content, covering agent-written dialogue and texts, agent-made models, textures and sounds, and Tripo3D models | M7-06 | The human releases it. No agent publishes |

## 12. Risks

| Risk | Sign | Answer |
|---|---|---|
| Combat is correct but not fun | TG3 fails twice | Cut weapons to knife, pitchfork and crossbow; fix feel first |
| New people look cheaper than today's | The review question of AD §13 is answered with no | Back to `tools/forge/people`: fewer, better recipes. Then garments made by hand with the Blender MCP. Last resort: the human buys or commissions a set |
| Monsters look silly | TG6 fails | Show less: fog, silhouette, sound. Miclet works best half-seen |
| The woodcut look breaks on motion | Shimmering lines in video | Hatching anchored to surfaces, stronger distance fade |
| Agents drift apart | Conflicts in contracts | Freeze after M0; integrator only |
| Scope | M5 takes off | Cut order: squirrels, cats, R2 and R3, quiet-cultist variety, halberd, ending 2's road sequence. **Each of these is in the locked GDD, so each cut needs the human's yes first. Never cut:** Cede, day consequences, Legacy, any of the four endings |
| Audio without ears | TG5 fails | More CC0 candidates per sound, chosen by the human at the gate |
| Web finds with a false licence | Uploader does not own the sound | Rules of AD §4.5; every file traceable in the manifest, so it can be pulled |
| Tripo3D costs or disappoints | Budget gone, meshes need hours of repair | Two bad tries in a row: back to routes 1–3 |
| AI-made content must be declared | Store forms, for example on Steam | M7-07 drafts the answer from the manifests and the text files; the human checks the store's current rules and signs |
| Asset library changes | Files moved | Manifest pins commit `b632f9e` |
| Public repository | Lore or licence leak | §3.5; Q1 |

## 13. Coverage: every GDD feature has a home

| GDD feature | Design | Tasks |
|---|---|---|
| Pool of Vice, ceding | GD §4 | M0-06, M2-12, M3-03, M3-04, M3-24 |
| Satan's Shadow | GD §10 | M0-06, M3-03, M5-17, M5-18, M6-02 |
| Status and facade | GD §6 | M0-06, M3-05, M3-18, M3-22 |
| Satanic Traits | GD §5 | M3-03, M3-05, M3-20, M3-24 |
| Four endings | GD §13 | M6-05 … M6-08 (final command: M6-05) |
| 20-minute cycle | GD §2 | M1-02, M1-13, M3-23 |
| 1 km² valley and all places | GD §3 | M1-07 … M1-12, M5-01 … M5-08 |
| Inn as safe room and entry | GD §2, §3 | M1-09, M3-23, M4-01 |
| Consecrated stealth | GD §6, §7 | M3-05, M5-02 |
| Melee, parry, targeted strikes | GD §8 | M2-03 … M2-08, M5-14 |
| Bow, crossbow, knives, retrieval | GD §8.5 | M2-06 |
| Wounds and bandage | GD §8.3 | M2-09 |
| Off-hand tension | GD §8.4 | M2-10 |
| Dismemberment | GD §8.2, AR §6.4 | M1-06, M2-12 |
| Alchemy, coatings | GD §9.1 | M3-11, M5-15 |
| Rituals and harvesting | GD §9.2, §9.3 | M3-12, M5-16, M6-06 |
| Baron Miclet | GD §8.7 | M3-15, M3-16, M5-20 |
| Wolves, bears, blighted fauna | GD §8.6, AD §6 | M2-07, M2-16, M5-09, M5-10, M5-13 |
| Inquisition | GD §8.6, §10 | M5-11, M5-12 |
| Plague Cave | GD §3, §12 | M5-07, M5-13, M5-19 |
| Lesser demons | GD §8.6 | M5-11, M5-13, M5-16 |
| Living village, children, livestock | GD §3, §12 | M2-16, M3-07, M3-09, M5-09, M6-03 |
| Quiet cultists | GD §12.2 | M6-03, M6-04 |
| Dialogue with bark hooks | AR §10 | M3-01, M3-08, M6-01 |
| Permadeath, Legacy, Hollow | GD §11 | M3-13, M3-14, M3-21, M6-09 |
| Dream opening | GD §12, §16 | M1-12, M4-03 |
| PBR-woodcut look, fog, wet mud | AD §1–§3 | M0-08, M1-01, M1-02, M1-15, M1-18, M1-19 |
| Diegetic UI, micro-indicators | GD §14 | M2-13, M3-17, M4-05 |
| Soundscape, Shadow drones, bell | AD §11 | M1-14, M1-20, M3-19, M5-17 |
| Typed GDScript, `.tres`, JSON saves | AR §3, §9, §10 | M0-01, M0-03, M3-13 |
| Campaign lore, names, offscreen powers | GD §12, §19 | M3-08, M5-24, M6-01, M6-03, M6-13 |
| Grey wolf, altar, burned house, the sign | GD §3, §8.7 | M3-15, M3-16, M3-25, M5-06 |
| Ousting the priest, the Lord's pact | GD §10 | M3-26, M6-11, M6-12 |
| Framing | GD §6 | M3-26, M5-21 |
| Creeping plague and arson | GD §6, §10 | M3-26, M5-22 |
| Inquisitor at the manor | GD §8.6 | M5-05, M5-12 |
| Timonio, Brucius, Sven | GD §12.2 | M5-11, M5-23, M6-01 |
| The heir, the Mitre epilogue | GD §11, §13 | M3-14, M6-08, M6-09 |
| Val Rendena lore | GD §3, §6, §12.4, §22 | LORE-1 … LORE-13, M5-24, M6-01, M6-03, M6-13 |
| Night ambushes | GD §8.8, §20 | M2-18, M3-27 … M3-31, M4-01, M4-04, M5-25 … M5-30, M7-01 |

Implementation note (P3-151): the dream village is baked (`tools/world/bake_dream_town.tscn`, run by `bake_village.sh`; architecture.md, the dream village), so the loading only reads it.

## 14. First day

0. The integrator commits the four documents to `main` and pushes. Before that commit, no worktree can contain them.
1. The integrator reads all four documents, then does M0-01 alone, directly on `main`.
2. QA does M0-02 while the integrator does M0-03.
3. After both merge: FORGE on M0-07, QA on M0-04, then CORE on M0-05 and M0-06.
4. On day one the integrator puts the open questions of GD §18 to the human. Work goes on with the defaults.
5. Nobody writes gameplay code before `python tools/gd.py check` can fail for the right reasons.
