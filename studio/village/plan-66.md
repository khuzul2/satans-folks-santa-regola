# Sixty-six souls (round one)

The human, 2026-12-25: "Getting to 66 people would be an homage to the game rules and allow a way more varied gameplay", then "Yes, 66 in two rounds". Round one: 66 grown people at work with today's bodies, cheap enough for the frame. Round two (not here): 10 to 12 more bodies and the children, pictures to the human first. `plan.md` beside this file still holds for everything it says; read it first (rules for all parts, Linux commands).

Who: the 11 key people of the village (game-design.md 12.2 without Miclet and the Inquisitor; 6 exist, new are `npc_sacristan, npc_captain, npc_carter, npc_hunter, npc_madman`) and 55 ambient (18 exist): 47 villagers, 8 watchmen. The eight who will be children are marked in `people.json` (`"child_later": true`) and live in families.

## Measured on c74aa3de, headless, four slow cores, square at 09:30
0 bodies 4.6 ms a tick, 24 bodies 14.5, 63 bodies 29.3 (0.4 ms a body); the director 1.2 / 2.9 / 4.8. Triangles of the picture +14 %, draw calls +10 %. On an RTX 4070 laptop at 1440p the 24 cost nothing in the mean and 4 ms in the slowest frames.

## A. Cheap bodies (branch `task/V66-A-light`)
Owns `src/ai/village/village_director.gd`, new files beside it, and a small hook in `src/ai/combat_actor.gd`.
- A light level for calm people who are not among the nearest 24: the same node, its physics tick asleep; the director moves it along its stored route and sets it on the ground, the pose at 5 to 15 Hz by distance, senses (what it sees and hears of the player and of deeds) a few times a second in turns. Out of the camera's view still less. No visible change of step, pose or height on the way between levels, no foot sliding you can see at 20 m.
- Full again in the same tick for: a hit, a push, a loud noise or a deed near, a reaction, a door to go through, a fight, the player near.
- Nobody loses their eyes: a light person witnesses a murder at the same distances as a full one.
- **Done when** 66 people out of doors cost no more a tick than 24 do today, mean and worst (the crowd probe below, kept as `tools/playtest/crowd.tscn` with a budget test), and the slowest single tick is no longer than today's.

## B. The people (branch `task/V66-B-people`)
Owns `content_src/village/people.json`, `tools/village/`, `content_src/world/village_places.json`, `content/actors|schedules|places`, `content/world/village_routes.res`.
- Households: every house by its room (59 beds today; add the inn's upper rooms and the forge's and rectory's missing ones where there is room), related people under one roof, nobody sleeps in the well.
- Work by trade, at things that already stand in the village: water, fields, hides, wood, washing, carting, sweeping, stalls, bakery and forge hands, church, garden, gate. New places only relative to a POI or a door. No crowd idles: at any hour of the day no more than a quarter of those out of doors only talk.
- The day has waves: early risers, Mass at 08:00 (as many as the churchyard takes), market, noon at home and at the inn, work, Vespers, inn. 8 watchmen: 2 by day at the gate and in the square, at most 4 at night, never fewer than 2.
- The captain, the carter and the hunter come through the village at the hours of game-design.md 12.2; the hunter and the madman live outside and need no body there yet.
- Nobody next to somebody with the same body where it can be helped.
- **Done when** tools/playtest/village_day (all 66, body limit 66) shows no crossing, no two in one, no stall over 3 s, everybody home by 22:45 but the watch, no door open at night.

## C. What more eyes change (after A and B)
Witness counts and what people pass on, how many gather, flee and mourn, Shadow and Standing for a massacre (game-design.md 6 and 9: the caps stay unless they break; say so if they do), the mob drawn from the living, saves (size and time), the quiet cultists. Then review, day, film, frame rate on the PC.
