# The studio

How the agents that build *Satan's Folks: Santa Regola* are organised. The four design documents at the repository root stay the authority on **what** to build; this folder says **who** builds it and **how work moves**.

## Roster

| Agent | Model | Plan roles (implementation-plan.md §2) | Writes code? |
|---|---|---|---|
| **Director** (the main session) | Opus | INTEGRATOR | Contracts, `project.godot`, `tasks.csv`, merges |
| `studio-dev-tools` | Sonnet | QA tooling: `tools/gd.py`, test framework, validators, debug console | Yes |
| `studio-dev-core` | Sonnet | CORE | Yes |
| `studio-dev-render` | Sonnet | RENDER | Yes |
| `studio-dev-world` | Sonnet | WORLD | Yes |
| `studio-dev-gameplay` | Sonnet | COMBAT, AI | Yes |
| `studio-dev-systems` | Sonnet | SYSTEMS, NARRATIVE, UI | Yes |
| `studio-asset-creator` | Opus | FORGE | Yes: forge scripts, imports, Blender, Tripo |
| `studio-audio` | Sonnet | AUDIO | Yes |
| `studio-art-director` | Opus | Reviews every visible result against art-direction.md; prepares the taste-gate packs for the human | No |
| `studio-asset-qa` | Opus | Checks every asset: manifest, licence, size, triangles, materials, contact sheets | No (may write validator findings) |
| `studio-code-reviewer` | Opus | Reviews each branch against its *Done when*, architecture.md and the GDScript rules | No |
| `studio-tester` | Opus | Plays the build, runs bots and captures, tries to break things, files bugs | Tests only |

Definitions live in `.claude/agents/`. The model column is binding (human rule, 2026-12-22): 3D modelling, coordination and independent audit or review are Opus; coding is Sonnet. Always the newest version of each; the local agent files pin the exact versions. Modelling, rigging and animation run at extra-high effort (human, 2026-12-26).

## The bar

**Whatever is built from now on has all the graphics improvements directly; any new model is of that high quality (human, 2026-12-29).** What that means for a person, an animal, a thing, a building, a room, a plant or an effect, and which tool already gives it, is in art-direction.md §1.1. What it has to be connected to is in architecture.md §13.3. The director names both sections in every brief for something that can be seen, and no reviewer passes a new thing that looks older than what stands beside it.

## How work moves

1. The director picks the next tasks from `tasks.csv` whose *Needs* are merged, and briefs one writer per task (at most 6 at once, implementation-plan.md §2).
2. The writer works in its own git worktree on a branch `task/<ID>-<slug>`, runs `python tools/gd.py import` first, stays inside its folders, proves the result (tests, captures, numbers), commits on its branch and reports in at most 25 lines. Writers never push and never touch `main`.
3. A reviewer who did not write it checks it: `studio-code-reviewer` for code, `studio-art-director` for anything visible, `studio-asset-qa` for assets. Review is against the task's *Done when* and the documents, not against the author's report.
4. The director merges the branch into `main`, runs `python tools/gd.py check` on the merged tree, updates `tasks.csv`, scans the diff for personal data and secrets (the repository is public), and pushes.
5. After each push the director runs `python tools/disk_care.py clean`, reads the list, then runs it with `--apply` (human rule, 2026-12-30: keep the disk clean). It removes agent worktrees that are merged and idle for two days, build backups older than the newest two, and runaway command logs. Branches stay, and files git does not track are moved to `sfsr-kept` beside the repository. It keeps anything it is unsure about and says why. Do the same after making a Windows build.
6. At each milestone exit, `studio-tester` plays the build and reports. Bugs become tasks.

Standing rule from the human: commit and push straight to `main`, no pull requests. Task branches are local and short-lived.

## Done: Playable Milestone 1 (PM1), "First Night Walk"

M0 and the walkable part of M1 (implementation-plan.md §4–§5), plus the player controller of M2-01:

- Start on the south road at 18:30 on day 0, walk to the inn in the dark, sleep into the Dream (placeholder text), wake at 05:00 on day 1.
- Walk the village through a full 20-minute cycle: square and well, church with tower, forge, herbalist, houses, inn interior, south-eastern forest edge. Light, fog, weather and bells change continuously.
- Doors open; locks pick; first-person walk, sprint, crouch, jump; debug console.
- `python tools/gd.py check` passes; captures and a performance report exist.
- The packs for **TG1 Look** and **TG5 Sound** are ready for the human; **TG2 People** if the humanoid forge lands in time.

Not in PM1: combat beyond the controller, NPC brains, dialogue, Cede, saving. Those are M2 and M3.

**Status (2026-12-18): PM1 reached.** The Opus exit playtest (PM1-T2, `tools/playtest/pm1_walk`) passed: the full loop from the south road at 18:30 through the inn, the Dream and dawn to a full village cycle plays with no blocker or major bug; all bells ring on the hour; frame p95 under 8 ms in every segment. Open minor items: overworld ambience audible in the Dream, rain inside the closed church tower room, a frosty sheen on the dry road at dawn, one 37–45 ms frame when the Dream is instanced, tight 1 m doorways, the lantern base glowing hot, woodcut hatching too faint at walking distance (TG1 decision), M0-16 Tripo pipeline test deferred (no credits spent). Next: the human's TG1 and TG5 verdicts, then M2.

**Status (2026-12-19): TG1 look pass, rounds 1–5, merged.** From the human's nine TG1 notes: atmosphere kept; repetitive textures, the crossroads monument, the clean inn, the Dream (look A, drowned mirror, by default), the flat terrain, sparse trees and bare hills, and basic grass rated fixed by the art director (captures/director/tg1e). "Scene too empty" stays partial until people and animals arrive (M2/M3). Walking camera bob fixed (about two steps a second). Final playtest (pt6) passed with GPU p95 2.2–7.3 ms. Open follow-ups: indoor plaster, timber and stone still darken a little when it rains outside (porosity on shared kit materials), wet gravel still a little silver by day, a dark rectangle on the east verge near z=280, CPU hitches of 60–170 ms on the forest road and at the herbalist lock, doors-run draws 2,605 in a night storm (budget 2,500), render primitives over 2 M with shadows, the Dream entry spike and ambience leak, the nav edge warning, 1 m doorways, no head-bob setting yet, the TG1 hatching decision, and the human's Dream A/B pick. Waiting on the human's TG1 re-review and TG5.

## Current target: Playable Milestone 2 (PM2), "First Blood"

The human passed PM1 on 2026-12-19 ("gameplay test of the first milestone: PASS") and asked to continue autonomously to the next milestone. PM2 is M2 of implementation-plan.md §6, played in `scenes/arenas/combat_arena.tscn` (grey-box yard: wall, stairs, an edge, mud, darkness), plus the dependencies M2 names:

- Five slice melee weapons (knife, pitchfork, club, handaxe, arming sword) with light chain and heavy; block, parry, riposte, shove, dodge, buckler; bow, crossbow with the four-stage crank, throwing knives; projectiles that stick and can be pulled out.
- Enemies: combat dummy, `en_villager`, `en_watchman`, `en_wolf` (packs flank; at most 2 melee and 1 ranged attacker), on library bodies (quaternius) until the humanoid forge lands.
- Hit zones, stagger, knock-down, disarm, shield break, ragdoll death; wounds 0–9, bleeding, Emergency Bandage, bleed-out; off-hand lantern, torch, shield, dropped burning light.
- Blood: particles, decals, drying, rain wash, blood on skin, clothes and weapons. Cede to Ire: surge, three executions, dismemberment through `DismemberGuard` (adults only, 24-limb limit). Woodcut indicators. Combat sound set and mix.
- Dependencies pulled in: M1-18 `master_skin`, M1-06 segments (on the library body first), M3-03 `Soul` complete.
- Exit proof: a bot fights 100 seeded duels without errors; an Opus playtest; a Windows build; the TG3 Combat and TG4 Gore packs ready for the human.

Not in PM2: NPC schedules and village life, dialogue, saving (M3). Look A (drowned mirror) stays the Dream default until the human picks.

## Where models come from

The raw material comes from these places; the result always meets the bar above. In this order: the asset library; a forge script; free models from the web, CC0 or, when clearly better, CC BY with a credit line (art-direction.md §4.5). For models, search Sketchfab with the library's `tools/sketchfab.py`. Downloads use the human's `SKETCHFAB_API_TOKEN`; without it, the asset creator or director asks the human to download the model and gives the link. Every new model is added to the asset library repo first, renamed by its naming rule, then copied into the game. Tripo comes last (below).

## Tripo3D budget

The human's Studio account holds about 5,200 credits and no tool reads the balance. **PM1 cap: 300 credits**, spent only on M0-16 (one relic and one hen through the whole pipeline). PM2 uses no Tripo credits: the wolf and dog come from the CC0 library (quaternius-animated-animals); any billed step needs the human's explicit yes first. Every billed step is approved by the director before the call, one step at a time, and booked in `studio/tripo-ledger.csv` with task ID and credits. Two bad results in a row close the route for that asset (implementation-plan.md §12).

## Locks and shared tools

- One windowed Godot capture at a time, three Blender processes, one agent on the Blender MCP: `python tools/gd.py lock <name>`.
- The Blender MCP and Tripo Studio MCP exist only in the main checkout's session, so the director runs those steps or briefs a non-worktree agent for them.
