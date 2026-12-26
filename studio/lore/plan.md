# Val Rendena lore, first parts: LORE-1 to LORE-5 and LORE-8

The design is game-design.md §2, §3, §8.7, §12.4 and art-direction.md §7 (rows marked 2026-12-26). This page only splits the work and fixes the names that two parts share. Visible parts go to the human as pictures before `main`.

## Shared names

| Name | What | Owner |
|---|---|---|
| `ValleyCalendar` (`src/rules/valley_calendar.gd`, pure) | `run_day(day, start_day)`, `month_day(run_day) -> Vector2i` (month, day; run day 0 = 3 October, 1 = 4 October, 28 = 31 October, 30 = 2 November), `is_candle_time(...)`, `is_all_souls(...)` | LORE-5 |
| run flag `run_start_day` | `Clock.day()` on which this run began; missing = 0. `NextRun.make` writes it, because `time.day` runs on across runs and every run opens on 3 October | LORE-5 |
| run flag `snow_line_cm` | the height the snow line has reached, world y in centimetres; missing = the height of the present Shadow level | LORE-4 |
| run flag `pontirol_place` | 0 to 3; missing = drawn from the valley's seed | LORE-1 |
| run flags `sky_hunt_*` | the night it last rolled and whether it has passed | LORE-8 |
| valley `dead_npcs` | already kept across runs: the arrows of LORE-2 are read from it, no new state | LORE-2 |
| shader globals | `g_frost` (0 to 1, LORE-5) | as named |
| material uniforms `snow_on`, `snow_sector[16]` | the snow line's height (world y) for 16 wedges round the valley, fed by `SnowLine` to the backdrop, ridge-tree and Nardis rock materials. It replaces `g_snow_line`: Godot has no global array | LORE-4 |

Each part is a node of its own, made in `GameMain` with one line next to the other directors, and does nothing in the yard, in the Dream or after the run's end. Numbers live in `content/rules/` or `content/light/` tuning resources.

## Rules for all parts

- The approved looks stay: the slight green of the plants, the nights' brightness, grey land, no red but blood. Day pictures of the village without the new thing must not change.
- The new stones and the painting are placed by scene, never through the terrain bake. `bake_village.sh` runs once, at the end, by the coordinator of this work.
- The stream of an existing `Rng` name is never drawn from: a new system takes a new stream, so that old seeds keep their weather and waves.
- A place counts as "in view" when it is inside the camera's frustum, grown by a margin, and nearer than the fog hides; walls are not trusted to hide anything.
