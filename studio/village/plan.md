# The living village (milestone 1 after the look and combat work), with saving

Go-ahead by the human, 2026-12-25: build the living village, and saving alongside it. Not in it: night ambushes on the roads, dialogue and shops, the Baron.
Tasks: P3-103, M3-05, M3-06, M3-09, M3-13, and the part of M3-18 that needs no shops. Behaviour is decided by game-design.md §2, 3, 6, 7, 8.6, 10, 12.2.

## What the human should see

1. By day people work, fetch water, talk in pairs, eat at noon, stand at the market in the morning. Nobody stands idle in a crowd.
2. At Vespers (18:00) they walk home, open their doors, go in and shut them. At night only the watch is out, with lanterns, and the inn's common room until 22:00.
3. They notice: a drawn weapon at night, blood, a break-in, a blow. They stare, follow with their heads, shout, run, or call the watch.
4. A killing at night has consequences by day: whoever saw it says so; an unseen body is found on somebody's way in the morning; people gather, the dead one's work stays undone, there is the burial (exists), Standing falls, doors are locked by day at Status -1 and the watch follows you, at -2 they attack after dusk.
5. The game goes on where it was left, dead people stay dead, and closing the game never undoes a death.

## Rules for all parts

- Another thread is about to bring a rebuilt village to `main` (bell tower, churchyard, square). **Nothing may hold hand-measured world coordinates of buildings.** Places are given relative to a POI or a door and exported by a tool; navigation and routes are baked by a tool from the scenes as they are. After that merge we run the tools again and are done.
- Other threads change `combat_actor.gd`, `actor_animator.gd`, clips and archetypes. The hooks we need in `combat_actor.gd` are in: `fixed_id`, `civil`, `brain_maker`, `WitnessService.count_kill`. Do not change those files further; ask the director. Walk clips come from the archetype (`walk`, `run`), so the recorded walks arrive by themselves.
- Bodies: the five villager bodies (`YardFights.VILLAGER_BODIES`) and `en_watchman` stand in for everyone. New faces are M3-07, later, with pictures to the human first.
- New code goes into new files. No autoload is added. Services: `VillageDirector`, `WitnessService`, nodes made by `GameMain` with the valley and freed with it.
- Frame budget: at most 24 full actors (architecture.md 7), at most one body made per frame, no long work in a physics tick. Nothing pops in view.

## The parts

### A. Ground that knows houses (P3-103, WORLD) — branch `task/P3-103-nav-solids`
`tools/world/bake_nav` also feeds the solids: every collider on layer `world` of the placed POIs, the dressing, rocks and trunks (anything a body collides with, up to 1.8 m above the ground; lintels and eaves higher than that do not count). Doors are not solids; a doorway stays shut in the mesh and is crossed by a `NavigationLink3D` only by those who may (part B walks people through doors itself). No walkable islands on roofs, tables or in closed houses unless joined to the ground outside.
Then `tools/world/export_places`: reads `content_src/world/village_places.json` (id, poi, offset or door, facing, activity spots, `room_for`, owner, trespass hours) and the door nodes in the placed scenes, and writes `content/places/*.tres` (`PlaceDef`, with `outside`, `door_id`, `indoors`), snapped to the baked ground.
Then `tools/world/bake_routes`: for each pair of places that some schedule joins, the path over the baked ground, into one `content/world/village_routes.res` (`VillageRoutes`: points and length per pair). One command runs the three in order.

### B. People and their day (M3-06, M3-09, AI) — branch `task/M3-06-schedules`
- Data: `content/actors/amb_01`..`amb_18` (14 adult villagers, 4 watchmen) and `npc_innkeeper, npc_baker, npc_blacksmith, npc_herbalist, npc_housekeeper, npc_priest`, each with `combat_profile`, home, `schedule_id`; `content/schedules/`. A small generator from one JSON is welcome. The four children wait for their models. No proper names.
- `ScheduleRules`: travel times and progress from `VillageRoutes` when given (new optional argument), so the pure rule says exactly where somebody is on the way. Keep today's callers and tests.
- `VillageDirector` (`src/ai/village/`): keeps the roster; who is far away or indoors has no body; bodies are made and freed out of sight or behind a shut door; at Vespers and at dawn doors open and shut for them. Levels as in architecture.md 7.
- `VillagerBrain extends HumanoidBrain`: routine while calm (walk the route with `go_to`, take the spot, face, play the activity), and gives way to reactions (part C). Never a fight pose while calm; no pitchfork in hand unless the work asks for it. Locked doors open for those who live there.
- Activities from the clips there are (Idle_Talking, Idle_FoldArms, Farm_Harvest, Farm_PlantSeed, Farm_Watering, Fixing_Kneeling, Kneel_Pray, Interact, Idle_Lantern…; list in `assets/forged/characters/humanoid_animations.json`). Starts are staggered; two people never move in step.
- **Done when:** at 20 random times every person is where the pure rule says (2 m, live bodies while the player watches included); a day at 60x shows nobody stuck, nobody through a wall, everyone home after Vespers.

### C. Being seen, and what follows (M3-05, M3-18, AI) — branch `task/M3-05-notice`
- `LightProbeSampler` (architecture.md 7) behind `Perception.light_sampler`; guilt and zeal from `DetectionRules` for people who are not hostile (`Perception.guilt_source`), today's behaviour for enemies unchanged.
- `WitnessService.count`: living people with a clear line within sight or hearing, asleep people only by sound.
- `VillageMood` (`src/ai/village/`): what a person does with suspicion (GD 7: 40 look and come nearer, 100 by role: flee and shout, call the watch, attack or arrest), and with what they know. Pure part in `src/rules/village_rules.gd`, numbers in `content/rules/village.tres`.
- Deeds that nobody books yet: `deed_violence`, `deed_trespass`, `deed_seen_bloody`, `deed_body_found`. Bodies are `Evidence` (BODY), found by sight on somebody's way, at the latest at Prime. Village fear rises. Watchmen with the fine of 4 pennies need dialogue: until then they follow, order by gesture and fight if you resist (GD 7, 8.6).
- Status by day (GD 6): -1 doors locked by day and a watchman follows; -2 attacked on sight after dusk. Nobody talks yet, so no barks with invented lines: gestures and the sounds there are.
- **Done when:** a test per row; and one that kills somebody at 23:00 unseen, plays on to noon and finds: body found, deed booked, fear up, the dead one's work undone, burial due.

### D. Saving (M3-13, SYSTEMS) — branch `task/M3-13-saving`
As architecture.md 9 and game-design.md 11 say: one file per valley, written by itself, `.tmp`, `.bak`, load order, versions with migrations, one writer thread. Starting the game goes on with the last valley; the pause menu offers a new valley, with a question first. Tests, captures, bots and the yard never touch the player's saves (saving is switched on by `GameMain` only, and a path can be given). What a save holds must come back: place and view, clock and weather, wounds, deeds, doors, dead people, bodies as evidence, the opening's stage.
- **Done when:** killing the process 50 times at random loses at most 60 s, never a file, never undoes a death.

**Order:** A, C and D start now. B starts now on today's ground and takes A's places and routes when they are merged. The director joins them on `claude/project-thread-r2ikpt`, has them reviewed, films a day, and tells the coordinator before anything goes to `main`.

## Working in a cloud container
`tools/gd.py` runs only on Windows. Here: `G=/opt/godot/Godot_v4.7-stable_linux.x86_64`.
- Import: `$G --headless --import --path .` (after new classes or assets; look at the log, not the exit code).
- Tests: `$G --headless --audio-driver Dummy --fixed-fps 60 --path . res://tests/framework/run_tests.tscn -- --suite=unit|integration --files=res://tests/...` ; the log must have `[TEST] done` and no `SCRIPT ERROR` or `Parse Error`.
- All scripts parse: `$G --headless --path . res://tools/validate/parse_all.tscn`; content: `res://tools/validate/content.tscn`; tools: `$G --headless --path . res://tools/world/bake_nav.tscn`.
- Pictures: `VK_ICD_FILENAMES=/usr/share/vulkan/icd.d/lvp_icd.json xvfb-run -a $G --rendering-driver vulkan --audio-driver Dummy --path . <scene>`, about a second a frame.
- Four cores are shared by four developers: one Godot process at a time each, always with `timeout`. Run your own and the neighbouring test files; the director runs everything.
