# Game Design: Satan's Folks: Santa Regola

What the game is and how every system behaves. Sibling docs: [art-direction.md](art-direction.md) (look, sound, assets), [architecture.md](architecture.md) (code, data, tests), [implementation-plan.md](implementation-plan.md) (build order).

**Source:** the locked GDD, the human's Google Doc, read in full on 2026-12-17. Its link is left out on purpose: this repository is public.

**How to read this file**

- Plain text restates the GDD. It is locked: do not change it without the human's approval. Decisions the human made later are marked with their date and are just as locked.
- **◆** marks something the GDD leaves open and this document decides, so that it can be built. Numbers marked ◆ are starting values. They live in `.tres` files and may be tuned; the rule around them may not change silently.
- If a number or rule is not in the GDD and has no ◆, that is a marking error: treat it as ◆.
- §17 lists every place where the GDD contradicts itself, and the ruling used here.
- §18 lists the questions only the human can answer. Each has a default, so none of them blocks work.
- §19 records the human's decisions of 2026-12-18 that bring in the tabletop campaign's lore. They are locked; their numbers carry ◆ like any other.
- §20 records the human's decisions of 2026-12-19 on night ambushes (§8.8). Locked the same way.
- §21 records the human's decisions of 2026-12-23 on music. Locked the same way.
- §22 records the human's decisions of 2026-12-26 that bring in the lore of the Val Rendena. Locked the same way.

---

## 1. The game in one page

In the autumn after the Council of Trento closed, you arrive at night in **Santa Regola**, an isolated alpine village, and rent a room at the Moresc Inn. Satan visits your dream and offers you **Cede to Sin**: power on demand, always available, always paid for later. By day you keep up a facade, talk, snoop, steal and brew. By night you survive. Thirty years ago the village voted to seal its living plague victims in a cave to stop Baron Miclet's ritual, and it has hidden the truth since. Your actions, never a timer, raise **Satan's Shadow** from 1 to 6, and at 6 you choose how it ends.

| | |
|---|---|
| Genre | First-person dark medieval folk-horror immersive sim with survival combat |
| Length | 8–10 hours, about 24–30 day/night cycles ◆ |
| World | One continuous 1 km × 1 km valley, no loading between day and night |
| Cycle | 20 real minutes, continuous |
| Failure | Permadeath, auto-save only, then the Legacy / Fate Roll carries scars into the next run |
| Platform ◆ | Windows PC, keyboard and mouse or gamepad |

**Pillars** ◆. When two goals conflict, the higher one wins.

1. **Temptation is the engine.** Ceding must feel great now and hurt later. If a player never wants to Cede, the build is broken. If Ceding has no regret, it is also broken.
2. **The facade is play.** Every night leaves evidence that the day must hide.
3. **Snappy, brutal, readable combat** in the line of *Dark Messiah*, *Vermintide* and *Condemned*. Never clunky.
4. **The player sets the pace of damnation.** A quiet investigator and a butcher must both reach an ending.
5. **Folk horror over fantasy.** Mud, tallow, bells and silence. Horror is rare and specific.

## 2. Time

One cycle is 1,200 real seconds. The clock maps in-game hours to real time piecewise ◆:

| Phase | In-game hours | Real seconds | One in-game hour lasts |
|---|---|---:|---:|
| Dawn | 05:00–07:00 | 60 | 30.0 s |
| Day | 07:00–18:00 | 600 | 54.5 s |
| Dusk | 18:00–20:00 | 90 | 45.0 s |
| Night | 20:00–05:00 | 450 | 50.0 s |

- **The season is autumn** (human, 2026-12-26): the run opens on the evening of 3 October 1564 ◆, day 1 is 4 October, and day 30 is **All Souls**, 2 November. Mud, fog, stubble, the first frost on the ground at dawn ◆. The journal dates its pages. The date is colour only: nothing is due on a day except the Regola on a character's fourth day (§6), a run that lasts longer goes on into November, and hours, weather and temperatures keep their rules. Every run opens on 3 October: an heir (§11) comes up the road in a later autumn ◆, to the valley as §11 left it, and for them the Council closed "some years ago".
- **All Souls** ◆: from 31 October there are candles on the graves and in the windows of houses with a bed for the dead (§12.4). On 2 November the bell tolls the dead by day, after Mass, and never between Vespers and dawn, when a tolling bell means the Revived (§8.8). These candles are glow only: stealth, wave spawning and shades ignore them. No enemy, wave or number changes.
- **Bells** ◆: Prime 07:00, Mass 08:00, Sext 12:00, Vespers 18:00 (the dusk bell; villagers go home), Compline 20:00 (night rules begin), Midnight 00:00 (one stroke).
- **A new day** ◆ begins at 05:00, not at midnight. Everything "per day", "per night" or "per cycle" resets then.
- The clock stops only in the pause menu ◆. During dialogue, in-game hours pass at 25% speed ◆, but nothing else slows down. Journal, alchemy, bandaging and looting run in full real time.
- **All durations in this document are world seconds** ◆, unless they say "hours". Dialogue does not stretch them.
- **Sleeping is not a game mechanic** (human, 2026-12-17). Nothing speeds up, skips or waits out time: every night lasts its full 450 s and has to be lived through. The one sleep in the game is the scripted one that opens the Dream on the first evening (§16). Beds are furniture, save the bed for the dead at the inn by night (§12.5), which holds the clock and passes no time.
- **The inn room is a refuge, not a hiding place** ◆. It is for healing, brewing, washing and storing things. From Shadow 3, spending more than 120 s of one night in it risks one break-in: 15% at Shadow 3, 30% at 4, 50% at 5, plus 25% with a *Major* wound.
- **Weather** ◆: overcast (no clear sky), fog, drizzle, rain and storm, each spell lasting 4–10 real minutes, chosen by a seeded generator, day and night alike: overcast 25%, fog 30%, drizzle 27%, rain 10%, storm 8% (working values, not yet confirmed). Rain and storm wash exterior blood and scent trails away, put out lights lying in the open and cut the range of torches and lanterns to 70%. A light drizzle wets the ground and washes nothing: blood, trails and lights are as on an overcast day.

## 3. World

The valley is 1024 × 1024 m. The origin (0, 0) is the well in the village square. **+X is east, +Z is south** (Godot: −Z is north). Positions below are `(x, z)` in metres ◆; the GDD fixes the compass directions, this table fixes the numbers.

| ID | Place | Centre | Contents and purpose |
|---|---|---|---|
| `poi_square` | Village square and well | (0, 0) | Social hub by day, choke-point combat by night |
| `poi_church` | Church | (0, −38) | Daily Mass, relics, consecrated ground, final stand |
| `poi_church_crypt` | Church crypt | under the church | Tier 3 weapon, chrism store, ritual bones |
| `poi_priest_house` | Priest's house | (−34, −42) | Private letters, church key |
| `poi_housekeeper` | Housekeeper's home | (−54, −18) | Key to the Rectory, gossip |
| `poi_rectory` | Rectory and library | (36, −44) | Parish registers, half of every ritual formula |
| `poi_inn` | The **Moresc Inn** (human, 2026-12-26), near the village entrance | (18, 92) | Safe room: healing, bench, mirror, basin, storage |
| `poi_gate` | Village entrance | (0, 118) | South road arrives here |
| `poi_baker` | Bakery | (−28, 20) | Food, village mood |
| `poi_smith` | Forge | (46, 22) | Steel, bolts, filings, chain ledger |
| `poi_herbalist` | Herbalist's house and garden | (−72, 50) | True healing, herbs, brewing |
| `poi_house_1`…`_8` | Villager houses | (−60,−60) (64,−12) (70,52) (−12,56) (−48,84) (52,78) (−88,6) (90,18) | Homes, loot, Tier 1 gear, quiet cultists |
| `poi_crossroads` ◆ | Crossroads south of the gate | (0, 196) | Midnight harvest, first ritual |
| `poi_manor` | Baron Miclet's manor and library | (296, 288) | Prohibited books, other half of every formula. From Shadow 4 the Inquisitor lodges here (§8.6). Its cellar holds the collapsed tunnel to the altar (human, 2026-12-18) |
| `poi_barracks` | Guards' barracks of the Lord of the Valley | (236, 330) | Tier 3 salvage. Seat of the captain, Gandolfo (§12.2), and of the Lord's pact (§10) |
| `poi_miclet_crypt` | Forgotten Miclet family crypt | (372, 352) | The Baron's coffin and unfinished circle. Its door is hidden behind brambles that must be cut or burnt |
| `poi_miclet_altar` | The altar beneath the crypt | under the crypt | The Baron's pact stone, carved by Mestema. Reached through the crypt floor where T6 is read; a collapsed tunnel, cleared from either side by 10 s of blows (noise 25 m) ◆, joins it to the manor cellar. Endings 2 and 3 begin here (§13) (human, 2026-12-18) |
| `poi_hunter` | Hunter's hut | (292, −268) | Bow, crossbow, traps, bait |
| `poi_plague_cave` | Plague Cave, the Missing Place | (28, −432) | Sealed horror |
| `poi_madman` | Mestema's hut (the madman) | (−332, −306) | Witness, grimoire decoding. Charts, bones, a broken altar stone |
| `poi_burned_house` ◆ | A burned plague house | a free plot inside the village, chosen by WORLD | Blackened ruin of a house burned in the plague thirty years ago; the elders tell its story differently (human, 2026-12-18) |
| `poi_graveyard` ◆ | The old graveyard | (−20, −150) | Burial ground of the plague dead and the unshriven, put in the earth without rites, 110 m north of the church on the path toward the cave and outside the consecrated circle. The Revived rise here (§8.8) (human, 2026-12-19) |
| `poi_arrival` ◆ | South road, player arrival | (0, 470) | Opening walk |
| `poi_waterfall` ◆ | The **Nardis Waterfall** | west wall, about (−330, −150), exact place by WORLD | A long white fall, heard before it is seen: a low roar in the western woods and a pale line from the village's west edge. Scenery and landmark; villagers name it when they give directions (human, 2026-12-26) |
| `poi_named_stones` ◆ | The named stones | five by the main ways, exact places by WORLD | Boulders with outlines nobody mistakes, see below (human, 2026-12-26) |
| `poi_dream` ◆ | The Dream World | 300 m below the village | Opening and the final command (§13); reached only by a fade |

- **Beyond the valley** (human, 2026-12-18; names 2026-12-26): the Lord of the Valley, who is the **Count of Lodron**; **Trento**, the court of its prince-bishop, **Cristoforo Madruzzo**; and the two rival villages, **Marzaniga** and **Pertinego**, exist only offscreen, through letters, the carter Sven, gossip and errands. A third village, **Bragonego**, has been empty since the plague of 1348: nobody goes there, and people lower their voices at the name. No journey leaves the valley.
- **The named stones** (human, 2026-12-26) ◆: Zampa da Gal (the Cock's Foot), Schena da Mul (the Mule's Back), Calcarot, Manarot and Pontirol. People give directions by them ("left at the Mule's Back"), and the journal's map draws them. They say each is a devil turned to stone. **Pontirol is not always where it was:** at each Compline ◆ it may take another of its four places, chosen by the valley's seed, never while the player could see it leave, arrive or be gone, and never during a tell, an ambush or a fight. All four places lie off every path and stored route and are cut out of the walkable ground for good. The map keeps the last place the player saw. It is scenery: it never attacks, never blocks a path or a door, makes no sound, and neither the journal nor any system comments on it.
- **The snow line** (human, 2026-12-26) ◆: snow lies on the high slopes and has a fixed height for each level of Satan's Shadow, lower each time. After a rise it comes down to its new height over the next two nights, never in view, and stops; at Shadow 6 it is there at once, and a new run starts at the height of its own level. It stays on the valley walls and never reaches a path, a place or the village, so it changes nothing in movement, tracks or sound. At Shadow 6 it stands just above the treetops of the valley floor.
- **Edges** ◆: steep forested slopes and cliffs on all sides. On the south road, fog thickens until the player walks out of it facing back. The road opens only for the Usurper ending.
- **Movement** ◆: walk 3.2 m/s, sprint 5.4 m/s, crouch 1.6 m/s. The inn to the Plague Cave is about 100 s at a sprint, so any place is reachable within a day.
- **The village** ◆, wherever a rule says "inside" or "outside" it, is the circle of 125 m around the well.
- **Consecrated ground** ◆: a 30 m radius around the church, the church itself, the crypt below it and the rectory. Effects in §6.
- **Interiors** are real places in the same world. Doors open; nothing loads.
- **Locks** ◆: a key opens at once. Without one, hold to pick for 6 s (simple) or 12 s (strong: crypt, rectory library, manor library), noise 4 m. Letting go or being hit starts over. No tool is needed.
- **The seal of the Plague Cave** ◆ hangs on three chains. Each breaks after 10 s of blows with a handaxe, club or war hammer, noise 25 m. The third one unseals the cave.

**Population.** **66 souls live in Santa Regola** (human, 2026-12-25; before: 22 ambient villagers, GDD range 15–30): 11 of the 13 key cast (§12; Miclet and the Inquisitor are not of the village) and 55 ambient villagers ◆, of whom 4 are quiet cultists and 8 are watchmen. On top of them come **18 children** (human, 2026-12-26; not built yet, `studio/village/plan-children.md`): 3 infants, 5 of 3 to 6 years, 6 of 7 to 12 (one is Sven's son) and 4 of 13 to 16. They live as families in the houses that stand. Livestock: 3 dogs, 3 cats, 4 goats, 6 sheep, 3 pigs, 10 hens and 3 small, nearly black cows with pale muzzles (human, 2026-12-26) ◆. Wild: deer, squirrels, birds, 2 packs of 3–4 wolves, 2 bears ◆.

## 4. Cede to Sin

Four sins, each a counter from **0 to 6**. The player starts at 0 in all of them. The other three capital sins may appear in fiction but have no mechanics.

| Sin | When | What it does ◆ | What it costs ◆ |
|---|---|---|---|
| **Ire** | Combat | 12 s: melee damage ×2, full dismemberment and executions, heavy swings break shields, no stagger. The stamina bar fills, the wound cap is lifted and every stamina cost is a quarter (human, 2026-12-26) | Tunnel vision during it. Afterwards stamina is 0 for 4 s and regenerates at half rate for 20 s. You leave a blood trail for 60 s that wolves, Miclet and patrols follow |
| **Lust** | Dialogue with a consenting-age adult flagged for it | Forces one confession, key or favour the NPC would refuse | That NPC becomes *Obsessed*: the first time they gossip (Standing −0.25), the second time they follow you by day, the third time they come to your door at night |
| **Avarice** | Day and night | 20 s: locks open at once, valuables glow within 12 m, backstabs ×3 with any weapon. In dialogue: a trade at half price | The victim discovers it at the next Prime, Sext or Vespers bell: Standing −0.5 and a theft accusation if anyone saw you near |
| **Pride** | Dialogue and combat | Dialogue: one intimidation succeeds whatever your Status. Combat: 15 s immune to fear and stagger | For 120 s, church people and the Inquisition notice you anywhere, twice as fast (§7). Whoever you humbled complains at the next bell: Standing −0.25 |

**Rules**

- A prompt appears only when Ceding would do something. Input: hold 0.4 s ◆.
- Each Cede adds **+1** to that sin, permanently. No system ever lowers a sin.
- At **6** you are on **the Brink**: the prompt turns red and the world whispers. **Ceding to that sin again is Surrender**: the character is lost (permadeath) and returns as a Legacy Hollow (§11).
- **Killing people also stains you** ◆: murdering a villager adds +1 *Ire*, at most once per cycle; murdering a child adds +2 at once. A deed can bring *Ire* to 6 but never past it: only ceding can make you Surrender.
- The tempting Cede in the opening dream is free and does not count ◆.

**What rising sin does** ◆

| Level of one sin | Effect |
|---|---|
| 2 | Temptation checks for this sin become possible from Shadow 3 |
| 3 | Its Satanic Trait appears, stage 1 |
| 5 | The trait deepens to stage 2 |
| 6 | The Brink |

**Temptation Resistance Checks** (Shadow ≥ 3 and that sin ≥ 2). A provocation starts one ◆: *Ire*, taking a Major wound or being insulted; *Lust*, standing within 2 m of someone Obsessed with you; *Avarice*, unguarded valuables within 2 m; *Pride*, being refused or kneeling at Mass.

- For 3 s a needle drifts and you hold it inside a band. Band width = 60% − 8% × (sin − 2) − 5% × (Shadow − 3), so 60% at best and 18% at worst. You fail after 0.6 s in total outside the band.
- Failure is an involuntary Cede with its +1 and its full effect on whoever or whatever provoked it. At the Brink, failure is Surrender.
- At most one check per 240 s and three per cycle. Never during dialogue, bandaging or a ritual: a check provoked there waits until it ends. None at Shadow 6.

## 5. Satanic Traits

The player arrives clean. Traits are only ever consequences: a sin threshold, a botched ritual (§9) or scapegoating (§6). They are permanent.

| Trait | Sin ◆ | Stage 1 ◆ | Stage 2 ◆ | How it shows |
|---|---|---|---|---|
| **Black Veins** | Ire | Bleeding wounds tick 25% slower | Melee damage +10%, bandaging takes 13 s | Hands and neck, seen within 4 m in light |
| **Cloven Hooves** | Lust | Sprint +8%, footsteps on stone 50% louder | Kick knocks down, boots no longer hide them | Prints in mud; gait, seen within 10 m |
| **Sootfinger** | Avarice | Lockpicking 30% faster, everything touched keeps a black print | Prints become evidence within 1 cycle | Hands; prints found by patrols |
| **Eyes of a Goat** | Pride | Night vision without a light | Night vision improves, eyes reflect light | Eyes reflect any light within 6 m |

A trait is **exposed** when an observer is inside its distance, has line of sight and the player is lit (light level ≥ 0.35, §7). Gloves hide hands, boots hide hooves and a hood hides eyes, but a hood indoors raises suspicion (§7) ◆. You start with boots; gloves and hood can be bought (§15).

"A random trait you lack" ◆: if you already have all four, the one still at stage 1 deepens instead; if none is, nothing happens.

## 6. Status, facade and the church

**Status** runs from −2 to +2 and starts at 0. Underneath it is a hidden `standing` value from −2.0 to +2.0 ◆; Status is `standing` rounded to the nearest whole number, with halves rounding toward zero. Code stores it as whole hundredths (−200 to 200), because repeated −0.1 steps round wrongly as decimals.

| Status | Village behaviour ◆ |
|---|---|
| +2 | Doors opened, prices −25%, villagers lie to the Inquisition for you |
| +1 | Friendly topics, prices −10%, warnings before patrols |
| 0 | Polite distance |
| −1 | Prices +25%, doors locked by day, watchmen follow you |
| −2 | Refused trade outside the inn, attacked on sight after dusk |

Deeds that change only Standing. They count when someone sees them, or when evidence is found that points to you. Deeds that also raise the Shadow are in §10. **Each event is booked once, as the most specific deed that fits** ◆.

| Deed ID ◆ | Deed | Standing | Limit |
|---|---|---:|---|
| `deed_errand` | Help with a villager's errand (§15) | +0.25 | Once per villager and day |
| `deed_mass` | Attend a whole Mass without an exposed trait | +0.15 | Once per day |
| `deed_seen_bloody` | Seen bloody by day | −0.25 | Once per in-game hour |
| `deed_trespass` | Trespass | −0.25 | Once per place and day |
| `deed_theft` | Theft | −0.5 | Once per owner and day |
| `deed_trait_exposed` | Trait exposed | −0.5 | Once per trait and day |
| `deed_violence` | Violence against a villager or livestock that survives, or killing livestock | −0.5 | Once per victim and day |
| `deed_gossip` | An Obsessed or humbled person talks | −0.25 | Once per person and day |
| `deed_interrogated` | Released after an interrogation (§7) | −0.25 | Once per day |
| `deed_body_found` | Body found, killer unknown. Village fear rises | −0.1 | Once per body |
| `deed_plague_burned` ◆ | Seen burning a house marked by the plague (below) | +0.25 | Once per house |

- **Blood** stays on skin, clothes and steel until washed at the inn basin or the well, or by rain or storm (60 s ◆), never by drizzle.
- **Scapegoat** ◆: the first time Status reaches −2 through *villagers*, they do not kill you. They drag you to the pillory on the square for 60 s. The village jeers and throws mud, and you can only look around. Standing resets to −1.0 and you gain one random trait you lack. This happens once per run and is not the Inquisition's capture. It never happens after the murder of a child: then the village hunts you to the death. (The GDD names "Scapegoat punishments" without defining them: Q3.)
- **Framing** ◆ (human, 2026-12-18: anyone can be framed). Plant something damning (a bloody rag, stolen goods, ritual leftovers) in another person's home or chest: hold 3 s, unseen. The next three times evidence would point to you, it points to them instead, and the Standing loss of each of those deeds is refunded. On the third, the village drags them to the pillory and the Inquisition (or, before Shadow 4, the watch) takes them away for good, like Fate Roll scar 2. A frame is found out if anyone sees the planting: then it counts as `deed_theft` and the frame is void. Children and the player's own Obsessed cannot be framed. `deed_framed` is in §10. The hunter is the natural target: he lives outside, sets traps and comes home bloody, so a frame on him needs only two pieces of evidence ◆.
- **The stranger's four days** (human, 2026-12-26) ◆. By the village's old law no stranger stays longer than four days without the consent of the **Regola**, the assembly of its families.
  - On the character's fourth day the bell calls it to the square at Sext. The innkeeper says so the evening before; if the innkeeper is dead or was not met, any villager does. It lasts about two minutes, and the player may stand there, listen from a distance or stay away.
  - Three to five villagers speak, for and against, and only from what has really happened: deeds seen, errands done, Masses heard, gossip. Then hands go up. Status 0 or better is consent; below 0 is refusal.
  - **Consent:** people call the player "the guest". **Refusal:** they say "the stranger" and tell them why. Only words change. Room, rent, prices, Status and the Shadow stay as their own rules set them, and nobody is driven out.
  - The player may answer one speaker. It is ordinary dialogue, and Pride or Lust may be ceded in it as anywhere.
  - Once per run. It is not held after a murder that was seen in this run, while the watch musters, while the player is in the pillory, during a fight, or at Shadow 4 or more; then people only say that the Regola did not need to meet. The slice (§16) is over before it.
- **Arson of a plague house** ◆: burning a house marked by the plague (§10) with fire oil, seen, earns Standing +0.25 (`deed_plague_burned`), once per house, even with people inside. Anyone inside counts as murder for the Shadow, seen or not.
- **Consecrated ground**: with high sin or an exposed trait, everyone there is suspicious of you. The numbers are in §7: wary looks from total sin 6, open hostility from 12 ◆. From 12, holy ground also halves stamina regeneration ◆. So holy ground becomes a stealth area, and other ways in must exist ◆: the crypt stair from the churchyard, the rectory cellar hatch and the bell-tower ladder.
- **The priest** senses a total sin of 6 or more within 6 m ◆ and remembers it. What he does with it is in §10.

## 7. Stealth and detection

Each observer holds a suspicion value from 0 to 100 for the player ◆. At 40 they investigate. At 100 they act according to role: flee, shout, attack or arrest.

- **Light level** of the player is 0–1, sampled from sun or moon, nearby lamps and the player's own light. Carrying a lit lantern or torch sets it to at least 0.8.
- **Sight:** 110° cone. Range by day 25 m. By night 8 m + 17 m × light level, or **45 m if you carry a lit lantern or torch**: light broadcasts your position.
- **Gain per second** = 60 × (1 − distance ÷ range) × light × stance × guilt × zeal, never below 0 and never above 200.
  - *Light* counts as at least 0.15, and at least 0.5 within 2 m, so darkness helps but never makes you invisible. Beasts smell you: within 18 m they treat light as 1.
  - *Stance:* standing 1.0, crouched 0.5, sprinting 1.5.

| *Guilt* (the highest that applies) | Value |
|---|---:|
| The observer is hostile or a beast; you are hunted; trespassing; carrying a drawn weapon at night; bloody; a trait is exposed; outdoors during curfew | 1.0 |
| Total sin ≥ 12, on consecrated ground or in front of church people or the Inquisition | 1.0 |
| You ceded Pride in the last 120 s, in front of church people or the Inquisition | 0.5 |
| Total sin 6–11, on consecrated ground or in front of church people or the Inquisition | 0.25 |
| Wearing a hood indoors | 0.25 |
| None of these | 0 |

  - Guilt below 1.0 can raise suspicion to 60 at most: people stare, follow and remember, but do not act.
  - *Zeal* is 1, except for church people and the Inquisition anywhere, and for everyone on consecrated ground. For them, from total sin 6 or with an exposed trait, it is 1 + 0.05 × total sin + 0.25 × traits, and their cone widens by 5° per point of total sin above 5, up to 170°. For 120 s after ceding Pride it is doubled, at any level of sin.
  - Worshippers who kneel at Mass see nothing and only hear. Otherwise no sinner could ever steal the chrism (§9.2).
- **Hearing:** crouch 2 m, walk 6 m, sprint 14 m, combat 25 m, crossbow crank 18 m, scream 40 m. Walls halve it. A heard noise lifts suspicion to at least 40, aimed at the place it came from. Footsteps do that only if your guilt is above 0.
- **Animals give alarm** ◆: at night dogs and hens react to you within 8 m, which is a noise of 25 m.
- **Decay:** −10 per second without stimulus. An alerted Inquisition patrol never falls below 25 for the rest of the night.

**Being caught** ◆. A *watchman* demands a fine of 4 pennies; pay and leave, or fight. An *Inquisition patrol* interrogates you once: with an exposed trait, unwashed blood or found evidence it becomes a fight to capture you (§11). Otherwise you are released and people talk (`deed_interrogated`).

## 8. Combat

### 8.1 Feel

A light attack connects within 250 ms of input ◆. Every hit has a hit-stop, a camera impulse, a sound and a visible reaction. Input buffers for 150 ms. Any recovery can be cancelled into a block or dodge.

### 8.2 Player actions ◆

| Action | Stamina (max 100) | Notes |
|---|---:|---|
| Light attack | 8–14 | Three-hit chain; direction follows movement keys |
| Heavy attack | 20–30 | The held weapon is drawn back from the press and, held past 0.18 s, charges, full at 0.5 s from the press; it strikes only at the release, however long it is held (human, 2026-12-24). Damage and stagger go from the light blow's to the heavy's with the charge; only a full charge breaks shields, knocks down, cleaves, lunges and counts as a heavy blow (§8.8). Stamina is paid once and does not come back while held; block or dodge drops the charge; reach up |
| Block | 0 to hold | Cuts a hit's severity by 1 and drains stamina instead |
| Parry | 5 | Block pressed ≤ 180 ms before impact: attacker staggered 1.2 s, riposte ×1.5 |
| Shove or kick | 12 | Knocks back; into a wall it stuns, at an edge or stair it knocks down |
| Dodge | 15 | 2.5 m, 200 ms of immunity |
| Aim | 0 | Bow draw drains 6 per second after 1 s |
| Sprint | 0 | Cannot start while winded |

Stamina regenerates 22 per second after 0.8 s. At 0 you are winded for 1.5 s.

Ceding to *Ire* fills the bar and ends being winded; for its 12 s every cost is a quarter and wounds do not cap the bar (human, 2026-12-26).

**Targeted strikes** depend on the body part hit: *head* stuns or kills, *arm* disarms after enough damage, *leg* slows and then knocks down, *shield* breaks under heavy weapons. Outside *Ire*, a strike severs a limb or the head only when it kills, and only with the arming sword or the hand axe. During *Ire*, strikes sever at the threshold below, and only then can a body be cut in two.

**Shared numbers** ◆, so that every system computes a hit the same way:

| Quantity | Value |
|---|---|
| Damage to an NPC | Weapon's light or heavy value × the move's `damage_scale` (normally 1.0) × Ire 2.0, riposte 1.5 or backstab × (1 − armour × (1 − AP)) |
| Backstab | From behind, on a target that is not alerted: knife ×2.0, other melee ×1.5, during Avarice ×3.0 |
| Head hit | Damage ×2 and a 1.2 s stun |
| Arm, leg | Damage is also summed per limb: 30 on an arm disarms; 30 on a leg slows, 60 knocks down |
| Severing | On a killing cut of the arming sword or hand axe; else only during Ire: limb total ≥ 40, or ≥ 20 with the falchion |
| Stagger | Light 25, heavy 60, shove 40, bolt 100; ×1.5 for club and hammer. Poise is 100 (bear, Miclet, Inquisitor 250) and refills at 30 per second. At 0 the target staggers for 1.2 s |
| A natural or NPC attack on another NPC | Severity × 18 damage |
| The player blocks | Costs severity × 12 stamina, or severity × 20 guard with a shield |
| Fire | 12 damage per second, ×3 on plague abominations |
| Bleeding (knife) | 3 damage per second for 5 s; a new cut restarts it |
| "In combat" | Hit or targeted by an enemy within the last 8 s |

### 8.3 Wounds

There is no health bar and no healing potion. The player has wound points from 0 to 9 ◆:

| Points | Tier | Effect |
|---|---|---|
| 0 | Unhurt | |
| 1–2 | Glancing | Fades by 1 point per 40 s outside combat |
| 3–4 | Minor | Stamina regeneration −10%; leaves blood drops |
| 5–6 | Major | Maximum stamina −25%, speed −10%, steady bleeding trail |
| 7–8 | **Grievous** | Speed −50%, no sprint, **you die in 45 s** unless bandaged |
| 9 | Dead | |

- Incoming hits add their severity: 1 (claw, club), 2 (blade, bite while prone), 3 (bolt, heavy, Miclet). A hit that starts below Grievous cannot take you past 8, so Grievous is always a moment and never a surprise death.
- **Emergency Bandage:** binds any wound. A lighter one takes 4 s and cures one point. A Grievous one takes 10 s and sets wound points to 6 (Major). Walking allowed at 1 m/s ◆. A hit or letting go loses the progress, not the bandage.
- **Limit:** up to three bandages, and a new game starts with three. True healing brings them back to three.
- **True healing:** only at the inn room (◆ 30 s, free, down to 2 points) or from the herbalist (◆ 15 s, 6 pennies, to Unhurt). The inn room needs hot water: the innkeeper leaves one kettle there every evening, enough for one treatment per night.

### 8.4 Off-hand tension

The left hand holds one thing: **lantern or torch**, **ward** (holy relic) or **shield**. Two-handed weapons need both hands, so the light is dropped and keeps burning on the ground until it is picked up, drowned or trampled. Fire oil spreads from a dropped torch.

### 8.5 Arsenal

Weapons never degrade or break, and steel needs no upkeep (C16). There is no gunpowder anywhere, not even as a sound. Values ◆: damage is against NPC health (§8.6), AP is the share of armour ignored. Light / heavy is the base value; each move in the weapon's move set scales it (`content/combat/mp_*.tres`). Ranged weapons held at point-blank range stab instead (arrow 5, bolt 6, throwing knife 8).

| ID | Weapon | Tier, hands | Light / heavy | Reach | AP | Signature | Found |
|---|---|---|---|---:|---:|---|---|
| `wpn_knife` | Rusty knife or cleaver | 1, 1H | 9 / 20 | 0.9 | 0 | Bleed; backstab ×2 | Inn |
| `wpn_pitchfork` | Iron pitchfork | 1, 2H | 14 / 28 | 2.2 | 0.1 | Knock back, pins | Houses |
| `wpn_club` | Spiked club | 1, 1H | 13 / 36 | 1.1 | 0.2 | Heavy stagger | Houses |
| `wpn_handaxe` | Handaxe | 1, 1H | 22 / 38 | 1.0 | 0.1 | Limbs ×1.5; breaks shutters and shields | Houses |
| `wpn_bow` | Hunting bow | 2, 2H | 6–48 by draw | – | 0.1 | Quiet | Hunter |
| `wpn_crossbow` | Heavy crossbow | 2, 2H | 90 | – | 0.8 | Staggers beasts; loud 4 s crank | Hunter, smith |
| `wpn_throwing_knife` | Throwing knife ×6 | 2, 1H | 22 | – | 0 | Silent interrupt | Smith |
| `wpn_sword` | Arming sword | 3, 1H | 24 / 42 | 1.3 | 0.2 | Parry window +40 ms | Barracks |
| `wpn_falchion` | Falchion | 3, 1H | 30 / 50 | 1.2 | 0.1 | Severs at half the threshold | Church crypt |
| `wpn_hammer` | War hammer or mace | 3, 1H | 24 / 52 | 1.1 | 0.7 | Crushes shields and mail | Smith, Status ≥ +1 |
| `wpn_longsword` | Longsword | 3, 2H | 36 / 64 | 1.6 | 0.3 | Cleaves two targets | Barracks |
| `wpn_halberd` | Halberd | 3, 2H | 34 / 72 | 2.4 | 0.5 | Sweep and hook | Barracks |
| `shd_buckler` | Wooden buckler | 1 | – | – | – | Parry-bash | Houses |
| `shd_heater` | Heater shield | 3 | – | – | – | Blocks bolts | Barracks |

**Finding weapons** (human, 2026-12-26): every weapon is found in the world and picked up, and only then can it be drawn; a new character starts with none. The player knows from the key which weapon comes: 1 knife, 2 pitchfork, 3 club, 4 handaxe, 5 sword, 6 bow, 7 crossbow, 8 throwing knives; the same key, or the wheel from bare hands, draws it, and its key again puts it away, so that nobody needs to walk about armed after dusk. Also to be taken: a weapon struck from somebody's hand, and the weapon of somebody who has died. A weapon from another's house is theft (`deed_theft`) when somebody sees it. Where they are today (`content_src/world/weapon_spots.json`) ◆: the knife on the bench of the rented room; the pitchfork in the hay outside `poi_house_6`; the handaxe in a crate outside `poi_house_4`; crossbow (5 bolts) and throwing knives (6) in the open forge; and, inside the houses, the club in `poi_house_7`, the buckler in `poi_house_2`, the bow (10 arrows) in `poi_house_8` and the sword in the rectory. Bow and sword go to the hunter's hut and the barracks once those are built.

**Weapon feel** (P3-N; the damage values above are unchanged): the knife is the quickest (0.2 s a blow, near-zero hit-stop, small tight cuts), the sword flows (diagonal cuts and a thrust, a 3-frame stop), the handaxe chops short and overhand and bites (a 5-frame stop, the blade dragged free, a slow recovery), the club sweeps wide and slams (a long recovery, the heaviest camera shake), the pitchfork jabs in a two-handed rhythm: every hit staggers, the tines stick for a moment and push the target back a little, so that the next jab still reaches; held, it is drawn back beside the shoulder and driven forward on release. Arcs, tempo and stops live in `tools/player/build_combat_content.gd`.

**Shields** ◆ have a guard value (buckler 60, heater 120) that regenerates out of combat. At 0 the shield is knocked aside for 8 s. Enemy shields shatter instead. Arrows, bolts and knives stick where they hit and can be pulled out again (70% survive).

### 8.6 Enemies

Health, armour, severity and all other numbers in this table are ◆. Armour is the share of damage removed before AP.

**One body, one ID** ◆: named people keep their `npc_` or `amb_` ID everywhere, also when you fight them. An `en_` ID is a *combat profile* that an actor uses: `npc_miclet` uses `en_miclet`, a watchman `amb_07` uses `en_watchman`. Only nameless creatures are spawned straight from a profile and get a number: `en_wolf#17`.

**Wolf packs** ◆. Two packs of 3–4 timber wolves are out from 20:00 to 05:00 from Shadow 1, never on a night before the opening is over, along forest edges and roads and nothing nearer than 140 m to the well. A pack howls before it can be within 40 m. It follows the player's blood; a chase ends 130 m from the well or when he is indoors.

| ID | Enemy | From Shadow | Health | Armour | Severity | Behaviour and counter |
|---|---|---:|---:|---:|---:|---|
| `en_wolf` | Timber wolf | 1 | 35 | 0 | 1 | Forest edges and roads, dusk to dawn. Packs of 3–4, flank and lunge, +50% aggression on blood. Torches hold them at 5 m for 6 s |
| `en_bear` | Brown bear | 1 | 260 | 0.2 | 3 | N and NW woods, territorial. Needs bolts, traps or Ire |
| `en_blighted` | Possessed dog, goat or wolf | 3 | 60 | 0 | 2 | Silent, ignores fire, follows your scent and blood, howls to lead patrols to you |
| `en_villager` | Panicked villager | Status < 0 | 40 | 0 | 1 | Flees at 50% health or when an ally dies |
| `en_watchman` | Watchman | 1 | 60 | 0.1 | 1 | Hostile only at Status < 0 or when they catch you red-handed. Lantern and bell; calls others |
| `en_man_at_arms` | Inquisition man-at-arms | 4 | 120 | 0.5 | 2 | Lantern pairs, one shield and one crossbow. Can be shaken off through cellars and back doors. A dead pair is replaced after 2 nights |
| `en_inquisitor` | The Inquisitor, Vigilio | arrives 4, hunts 5 | 420 | 0.6 | 3 | Lodges at the Miclet manor and is obsessed with the Baron: from Shadow 5, on 1 night in 3 ◆ he hunts the Baron instead of you, and if they meet they fight. His ward blocks Cede within 8 m and drains 1 stamina per second for every 4 points of total sin, until broken by 3 heavy hits or a smoke vial. If he dies, a successor comes when Shadow 6 begins, or when a later run reaches Shadow 4 |
| `en_hollow` | Legacy Hollow | any, after a death | 140 | gear | 2 | Uses the dead character's weapon and traits |
| `en_miclet` | Baron Miclet | 2 | 600 | 0.3 | 3 | §8.7 |
| `en_plague` | Plague abomination | cave unsealed | 110 | 0 | 2 | Slow, relentless. Contact adds 1 wound point and infects you: +1 point every 120 s, never past 6, until true healing. Fire ×3 |
| `en_demon` | Lesser demon | botch, or 5 | 160 | 0.2 | 2 | Erratic blinks, sulphur trail. Hurt fully only by silver |

**Who may strike** ◆. Only a few may strike at once; the rest circle and threaten. The numbers depend on the difficulty (§8.9): 2 melee and 1 ranged on every level; ambush fodder has its own pool of 4 (Hard 6, §8.8). The one who struck last yields its turn, and two blows never land closer together than the level's gap.

**The watch musters** ◆ (P3-140, 2026-12-26; `muster_*` in `content/rules/village.tres`). When the player has killed 3 people of the village within 2 in-game hours, each seen or known to a watchman, the church bell rings and every living watchman and the captain come; those off duty or asleep are woken and leave by their door, so they arrive later. Nobody who is away from the village comes, and nobody is spawned. They run to where the player was last seen or known to be and know only that place: who gets out of sight and stays away is searched for (30 s) and left. At most as many fight at once as the difficulty says (§8.9: 2, 3, 5); the others wait 6.5 m off on their own side, leaving the other half of the way round open, and one steps in when a place falls free. A waiting one who is struck fights back and another gives way. If nobody saw any of the killings (the watch only knows of bodies), they come and search but set upon nobody unprovoked. The same dead raise no second muster, a further death does. The state is not saved. `muster_deaths = 0` switches it off. Attack tokens are unchanged.

**Surround** ◆. The bodies that wait share a ring round the player: their places fill the free arcs between the bodies that strike, come in or step out, so that no wide side stays open. They change places only when that closes the ring, go round the player's back rather than across his eyes, and each weaves about its place at a pace of its own; with four or more about every third waits on a wider second ring. They keep their faces to the player and step sideways or backward, with the recorded clips for it and never faster than those carry them.

**In a fight** ◆. Within 7 m of the player an armed man (brigands, zealot, watchman, villager) stands and walks in a fighting stance of his own (clip `guard`; steps `advance`, `strafe_*`, `walk_back`). It begins a blow up to half a metre out of reach and steps into it, and more often than its manner alone says it steps back out afterwards. A staggering blow throws the body to the side the blow pushes to (`stagger_l`, `stagger_r`) and drives it back up to 0.35 m, never farther than the player's weapon reaches plus 0.25 m. Penitents, cross-bearers, sisters and the monsters have no stance: they keep a bearing of their own and only reel when struck. A man with nothing in his hand drops the stance. A parried blow pushes the raised weapon down before it comes up again, so that the player sees it land.

**Manners** ◆. Each body of a fight is dealt one way of fighting from a shuffled bag of its kind (`content/actors/manners/`). A manner changes pace and choice, never health or damage; the chances of its tricks are scaled by the difficulty.

| Manner | What it does | Dealt to |
|---|---|---|
| Bruiser | Favours the heavy blow (weight ×3), stands closer, attacks sooner (cooldown ×0.75), stays open longer (×1.35) | villagers, brigands, penitents, cross-bearer |
| Stalker | Waits behind the player (145° off the facing), circles faster, one blow and back out of reach | brigands, watchmen, penitents, sisters |
| Duellist | Waits farther out, strikes while the player recovers from a swing (90%), chains more, seldom starts | brigands, watchmen, zealot |
| Rusher | Waits 2 m farther out, runs in from 4 to 7 m and strikes at the end of the run, open long after (×1.6) | villagers, brigands, penitents |
| Feinter | Breaks a windup off and strikes for real from the side (60%), or holds it up to 0.35 s longer (40%) | villagers, brigands, watchmen, sisters |
| Waverer | Strikes while the player looks elsewhere, steps back when stared at | villagers |
| Horde | The fodder's own: some hang back 4 s, come from behind, come in pairs, or run in early or late | straw men, struck, revived, thralls |

The elite Struck and Revived, shades, demons and wolves have no manner.

**Ambush enemies** ◆ (§8.8). Fodder: `en_straw_man` 30, `en_penitent` 35, `en_revived` 40, `en_struck` 30, `en_shade` 25, `en_thrall` 35 health, armour 0, severity 1. Elites: `en_cross_bearer` 120 health, armour 0.1, severity 2; `en_sister` 90, armour 0, severity 2; `en_brigand` 60, armour 0.1, severity 1, flees at 50% like `en_villager`.

### 8.7 Baron Miclet

| Shadow | Behaviour |
|---|---|
| 1 | Not present as the Baron. At most once per run, a lone grey wolf with a man's eyes is seen near the manor or the south-east woods (human, 2026-12-18) |
| 2 | Watches from fog and tree line as that grey wolf, never approaches. Seen 1–2 times per night, at 35 m or more ◆ |
| 3 | Stalks, then one brutal hit-and-run ambush per night ◆, then vanishes |
| 4–5 | Actively hunts the player every night outside the village; inside it from Shadow 5 ◆ |
| 6 | Wards no longer hold him |

- **The Ancient Father** (human, 2026-12-26): nobody in the village says "the wolf" for this one. They say **the Ancient Father**, politely, and lower their voices. Older people mean the old lord by it and younger ones may not know that. The Regola pays for every wolf killed: that is the price of a pelt in §15, no extra money. An old notice for the grey one hangs at the gate, from sightings that nobody quite believed, and nobody has claimed it.
- **The hunt in the sky** (human, 2026-12-26) ◆: on some nights from Shadow 2 (about one in four, seeded, never during a tell, an ambush, a fight, a talk, a sighting of the grey wolf or the Dream) far-off hounds pass overhead, against the wind, for 15–25 s. People close their shutters and do not look up: that is the Ancient Father hunting. It is a sound with its subtitle and nothing else: no animals, no wave, no horn (the horn is the Brigands'). It ends for the valley once Miclet is killed for good.
- **Never fully lit** (owner, MOOD-14): the Baron himself is never shown fully lit before he fights. Until then he is a shape against the mist, a part, a sign.
- **The grey wolf at Shadow 1–2** ◆ (MOOD-14, the part that is built):
  - Only at night (20:00–04:00) in clear or rainy weather, in the south-east woods and along the track to the manor, never near the village core, indoors, during a night ambush or any other fight, in a talk or in the Dream. Never during the opening: the earliest is the first night after the opening sequence is finished. At most once per run at Shadow 1, on a seeded night (about one night in three can be it, so it is not simply the first night out); at Shadow 2 each night allows one or two. It counts only when the player has looked at it. Which nights, hours and places are seeded from the run.
  - It waits, all night if need be, for a player who is out on those ways with a clear line roughly ahead: under the trees there is none. Then one howl comes from far off past the place (if nobody looks at it, at most one more howl that night for the same sighting), a low bank of pale mist gathers there, and the wolf forms in it 42–45 m off; nothing pops into view.
  - It is a wolf that looks wrong (owner, MOOD-14: "Still your lone grey wolf on four legs, but hunched, with a ragged mane and forelegs far too long. You doubt what you saw."): gaunt, humped, the head carried low, torn ears laid sideways, long claws on forelegs far too long, thin hind legs, a stump of a tail; about 2.3 m to the top of the mane. A dark shape side on against the mist. After a moment it turns its head: for less than a second two tiny eyes catch the light, faint, pale and without colour, and are dark again. It makes no other sound.
  - It stands its whole look for a player who stands still. It goes when approached: when the player is within 37.5 m, or has walked 4 m toward it, raises a lantern, fires a shot, or has watched it for 7–11 s. It turns away over about a second, head first, then shoulders, then hips, its feet stepping, and sinks into the mist (an ambush or a fight breaking out sends it off the same way, faster), and the bank thins after it. A player who keeps coming has it gone into the mist by 36 m, in a fifth of a second. It is never closer than 35 m, has no body to hit, leaves no corpse, and counts for nothing (no combat, wave, deed or witness). It leaves prints that are not paws, a long hand with claw marks and a small three-clawed hind foot: dark hollows with a thin broken light on one side, some too large and too far apart.
- **Ground** ◆: at Shadow 2–3 he keeps to the south-eastern woods and the village edge on that side. Later the whole valley.
- **Wards:** carrying garlic (passive) or holding a relic in the off-hand keeps him at stalking behaviour at Shadow 3–5. A relic also costs the bearer: from total sin 6 it burns, draining 2 stamina per second ◆.
- **Killing him:** ordinary damage never takes him below 30% health ◆: there he breaks off, sinks into the earth and returns the next night at full health. **Only silver or fire kills him for good**, anywhere. His pact stays on the altar beneath his crypt either way (§3).
- **Bargaining** ◆: at Shadow ≥ 3, offer blood in his crypt (2 wound points). He stops hunting you, reveals Truth T6 and demands one murder within 3 cycles. Pay, and the truce lasts until Shadow 6; fail, and it ends. He can always be attacked in his crypt, where he sleeps by day. That also ends it.
- **Waking him fully** ◆: at Shadow ≥ 3, pour beast heart-blood into his coffin. He has 900 health, no longer sleeps by day, and hunts everyone in the valley at night: you, villagers and the Inquisition alike. Nothing puts him back to sleep.

### 8.8 Night ambushes (human, 2026-12-19)

Nights bring **ambushes**: packs that come out of the dark and the mist for a short, frantic fight in the line of *Vermintide*. Each wave type has a **tell**, a sign seen or heard before it strikes, and a **perk** that changes how it is fought. None of them are animals: beasts and the grey wolf belong to Miclet's own haunting (§8.7), which comes on top of the ambushes and is not counted with them.

**How many** ◆. At the Vespers bell the `NightDirector` rolls the night's count from the row of the current Shadow. The window runs from Vespers (18:00) to 05:00, about 540 real seconds. The percentages are starting values, to be tuned after the human plays them.

| Shadow | 0 | 1 | 2 | 3 | 4 | Average |
|---|---:|---:|---:|---:|---:|---:|
| 1 | 55% | 35% | 10% | 0% | 0% | 0.6 |
| 2 | 35% | 40% | 20% | 5% | 0% | 1.0 |
| 3 | 15% | 30% | 35% | 15% | 5% | 1.7 |
| 4 | 5% | 15% | 30% | 35% | 15% | 2.4 |
| 5 | 0% | 10% | 20% | 35% | 35% | 3.0 |
| 6 | The Reckoning: waves keep coming until it is resolved | | | | | |

**When** ◆

- During a rite's hush (§9.3) no new ambush begins, a running tell waits and wolves not yet biting stand off; who already fights goes on.
- The window is cut into as many equal slices as the night's count; each ambush starts at a seeded moment in its slice. If the player is indoors or on safe ground when a slot opens, it waits for them and lapses at the end of its slice.
- The wave type is chosen when the slot opens, from the player's region (below) and the types open at the current Shadow. The same type never comes twice in a row in one night.
- At least 60 s between the end of one ambush and the tell of the next, and 60 s clear of a Miclet ambush or an Inquisition fight. While the player is at *Major* wounds or bandaging, the next slot holds, except at Shadow 6.
- **The Mob is not rolled.** Its cause calls it (below). It takes the next slot or adds one, but a night never holds more than 4.
- Weights by state, which change the type and never the count: blood on the player, the Struck and the Revived ×1.5; noise heard beyond 18 m in the last 30 s, the Struck ×1.5; a Cede or ritual in the last 120 s, Red Eyes in the Night and the Penitents ×2; a lit light, the Brigands ×1.3, the Straw Men and Red Eyes in the Night ×0.7.

**Where** ◆

- Never in the inn, in any interior, or on consecrated ground, until Shadow 6. A wave spawns 25–40 m away, out of sight and outside every lamp's light. "In a lamp's light" ◆ (a choice open to change) is judged by the lamp light that really falls on the spot, with the threshold `lamp_lit_min` in `content/rules/night.tres`. The Revived come from the graveyard and the Mob from the square instead.
- The valley is split into regions (village core, village edge and fields, graveyard, south road and crossroads, south-east woods and manor, north woods and cave path, north-west woods and Mestema's hut, east and the hunter's hut). Each gives a weight per wave type in `ambush_tuning.tres`.

**The tell** ◆ lasts 20–60 s in three steps: faint, clear, close. The first meeting with a wave type always gets the full 60 s and a smaller wave. During the tell the player can prepare, strike first and choose the ground, or reach safety: then the wave dissolves and its slot is spent. Every sound in a tell has a visual twin and a subtitle (§14).

**The reveal** (human, 2026-12-23) ◆. The first time in a run that the player meets a wave type, and again the first time its leader appears if he was not the one shown, the tell waits before the thick mist closes: the dark closes in round the player for about 3 s (and lifts again after, as the mist closes), a shaft of cold moonlight comes up 8.5–10.5 m ahead and one of the wave stands in it, half turned away, for 2–4 s. It is the leader when the wave has one, else one of the fodder, and always one of the planned number. The player keeps control and may strike first; a blow on it or coming within 6 m ends the reveal at once. Then the mist closes and the wave comes. With no clear, unlit spot in sight there is no reveal that time, and the type stays unmet. Red Eyes in the Night never has it.

| ID | Wave | Enemies ◆ | Tell | Where | From Shadow | Perk |
|---|---|---|---|---|---:|---|
| `wave_straw` | The Straw Men | 10–13 `en_straw_man`, in three bursts | Crows burst from a field and flee; then straw men stand where there were none | Fields, the herbalist's garden, the woods by Mestema's hut | 2 | They move only while unseen and freeze in the player's view. One held still for a moment that is let go (the player looks away) within 8 m springs at the player, and the blow it sprang for stings for 2 wound points (P3-Q). A held flame at under a metre sets one alight: it burns down in about 2.6 s and runs at the holder meanwhile (P3-N), and the field takes fire. A severed piece keeps crawling |
| `wave_penitents` | The Penitents | 6–10 `en_penitent`, 1 `en_cross_bearer` | Whips and a chanted Miserere, and between its verses calls to beat harder and more willingly; a line of candles in the trees. They flail themselves, then notice the player and turn on them, screaming "Sinner!", "Repent!" | Roads to the church, the crossroads, village lanes | 3 | Below half health they hit harder and faster. More of them and wider notice with higher total sin and after a Cede. A raised relic makes the weak ones kneel 5 s; kill the cross-bearer and all kneel 10 s |
| `wave_mob` | The Mob | 8–12 villagers (`en_villager`), 1 zealot | The church bell rung out of hours; the player's name shouted; torches gathering in the square | Inside the village | 1 | Caused, not rolled: Status below 0, an exposed trait, or evidence found against the player. Every kill is murder. The zealot urges from behind; his fall shakes the mob but does not end it (rules below). Indoors, they search for 60 s. An awakened quiet cultist can hide the player; with the Lord's pact the watch disperses them |
| `wave_revived` | The Revived | 6–10 `en_revived` | The church bell tolls on its own; spades and breaking earth | Rise in the graveyard and walk toward the player | 2 | Rise again unless beheaded, burned, salted (salt is sold by the baker) or killed by a strong melee blow to the head (a heavy blow, a riposte, or one whose own damage, before Ire and the head multiplier, is 27 or more; in Ire or not; an edged one takes the head off). Sink into the earth at dawn. One that reaches its family's house stops at the door, because a bed is kept for it inside (§12.4), and that house's mood darkens the next day |
| `wave_struck` | The Struck | 8–14 `en_struck`; after the cave is unsealed, 1–2 `en_plague` lead | Moaning in the mist; low fog rolls in; lost names muttered | North woods, the cave path, hollows; from Shadow 4 also the burned house and marked houses | 3 | Near blind: they hunt by sound, and a crouched, still player is passed by. A crossbow crank or a bell draws them all. Two that grab hold the player until a shove. Fire ×3 and spreads from one to the next. Infection (as `en_plague`) only on a grab. Reading a name from the T1 page aloud makes the nearest one stop and weep for 10 s |
| `wave_red_eyes` | Red Eyes in the Night | 6–10 `en_shade`, 1 `en_demon` | Pairs of red eyes at 20–40 m, more every few seconds; a lantern flame gutters blue; sulphur haze | At 3, where the player performed a ritual or a murder; at 5, anywhere unlit | 3 | Never enter a lamp's light or 4 m around a held flame; they strike from the dark side. A light turned on a pair makes it blink elsewhere. Size grows with total sin (2% more fodder a point, at most 1.4 times ◆, the same for the Penitents). A Cede during the wave freezes them for 3 s |
| `wave_sisters` | The Three Sisters | 3 `en_sister`, 4–6 `en_thrall` | Three lights in a triangle around the player; a lullaby in three voices | The crossroads, the crypt door, the herbalist's shed: where the three-hooked sign is | 4 | The sisters can be killed only in the order they appeared; a blow out of order does nothing and the lullaby rises. Thralls fight until the last sister dies, then fall as if asleep. Nothing about the cult is explained (§12) |
| `wave_brigands` | The Brigands | 4–6 `en_brigand` | Torches moving between trees; a hunting horn; a felled tree across the road | The south road, the crossroads, roads between places | 1 | Men of Marzaniga, the rival village (§3), who say Santa Regola drove 28 of their cows and a bull into the ravine and the stream ran red. Avarice buys them off, Pride cows them, and they flee at half strength |

- **The Mob's rules** ◆ (human, 2026-12-25: one killed zealot must not end it).
  - The zealot keeps the others between himself and the player, about 5.5 m off, and fights only when the player is within 2.5 m or half the villagers are down or have run.
  - When he falls the villagers waver for 2.5 s and begin no blow. Then a quarter of those still standing run, the hurt first (none on Hard), and the rest come on angrier (cooldown ×0.7).
  - A villager flees when badly hurt (30% health), with no more than 2 hurt runners at once.
  - The mob breaks only after its last burst has come, when 40% or fewer of all its villagers still fight (Hard 20%); 10 points lower while the zealot lives.
  - A villager of the Mob has at most 28 health: the crowd is dangerous by its number.
- **Dissolving** ◆. Safety in the tell dissolves at once; in the fight, 10 s of safety, or 20 s with every enemy farther than 45 m. The bodies go back into the mist. At 05:00 what is left dissolves.
- **The Mob rests** ◆: one a night at most, and after one the same cause calls no other for 2 nights; a new cause may.
- **The Mob and the watch** ◆ (a choice open to change): no muster (§8.6) starts while an ambush runs, and the deaths of the Mob's own do not count towards it; nor do they call a further Mob or get a grave of their own, like all the nameless dead of an ambush.
- **The Struck** (human, 2026-12-19) are the plague sick who were already in the woods, or crawled out through a fissure, when the cave was sealed. Thirty years on they live in the northern mist and moan the names struck from the register (T1). They are not the abominations, which are what changed inside the cave.
- **Red Eyes in the Night** appear before Shadow 5 only where the player sinned, so §10's "lesser demons roam" at 5 still holds.
- **Not murder** (human, 2026-12-19): the Struck, the Revived, the Straw Men, shades, Penitents (pilgrims from outside the valley), the Sisters' thralls, and Brigands. Killing a Penitent, thrall or Brigand in front of a villager still costs Standing as violence seen (§6). The Mob is villagers: every kill is murder.
- **Rewards** ◆: straw-man bone charms, grave dirt from the Revived, demon ichor and shade ash for alchemy, the Struck's tokens that carry names toward T1 and T4, the Brigands' purses. No Shadow points for anything but the Mob.

**Hordes in combat** ◆ (human, 2026-12-19: start here, adjust after playtests)

- Two tiers. *Fodder* (`en_straw_man`, `en_penitent`, `en_revived`, `en_struck`, `en_shade`, `en_thrall`) has 25–40 health, severity 1 and slow, readable wind-ups, and dies to one light chain. *Elites* keep the numbers of their table row.
- Fodder takes its melee tokens from a **separate pool of 4** (Hard 6); elites and humans keep the melee and ranged tokens of §8.6. Fodder strikes mostly from the flanks and behind.
- Light chains hit up to 2 fodder in their arc, the longsword 3. A shove knocks fodder down in a line.
- **Standoff** (P3-Q): no enemy stands nearer than the touch of the capsules, and while it swings no part of its mesh comes within 0.45 m of the player's camera (it is carried back out along the line between them); the arm of a Revived never fills the screen. Its blow still lands from where it is held.
- At most 16 wave actors at once. A wave is tuned so that a medium player ends it with 3–5 wound points and a skilled one with 0–2, never past *Grievous* from one wave (Medium; Hard may reach it, §8.9).

### 8.9 Difficulty (human, 2026-12-25)

In the Settings, under Gameplay; Medium is the default. It can be changed at any time. The owner's definitions:

- **Easy:** "today's difficulty but with double the stamina, you can just enjoy brawls without thinking much".
- **Medium:** "a tad harder enemies, with today's stamina bar".
- **Hard:** "way harder but still feasible, in this mode avoiding combat and being super tactical is very important".

| ◆ (`content/rules/difficulty_*.tres`) | Easy | Medium | Hard |
|---|---:|---:|---:|
| Stamina cost | ×0.5 | ×1 | ×1 |
| Enemy cooldown between blows | ×1 | ×0.8 | ×0.7 |
| Enemy windup | ×1 | ×1 | ×0.88 (never under the readable floor) |
| Melee, fodder, ranged tokens | 2, 4, 1 | 2, 4, 1 | 2, 6, 1 |
| Watch mustered: how many fight at once (§8.6) | 2 | 3 | 5 |
| Smallest gap between two blows | 0.45 s | 0.3 s | 0.12 s |
| Enemy block chance | ×1 | ×1.15 | ×1.4 |
| Chance of a chained blow | +0 | +0.1 | +0.3 |
| Enemy health (not fodder) | ×1 | ×1 | ×1.2 |
| Severity of a heavy blow | +0 | +0 | +1 |
| Time after a fodder wound in which the next fodder blow cannot wound | ×1 | ×1 | ×0.6 |
| Wound points from which a wave blow no longer wounds | 6 | 6 | 8 |
| Boldness of manners (§8.6) | 0.35 | 0.7 | 1.0 |
| Mob: share that runs at the zealot's fall | 25% | 25% | 0% |
| Mob: share still fighting at which it breaks | 40% | 40% | 20% |

Easy has today's numbers for the enemies; the surround, the manners and the Mob's rules apply on every level.

## 9. Alchemy and rituals

### 9.1 Alchemy ◆

Brew at the inn bench or the herbalist's workshop. Three physical steps (grind, heat, pour) take 20–40 s in real time. A missed step gives half the yield, never nothing. Where half would be nothing (a yield of one) the thing is **weak** instead: half the hits, half the time, and a weak poultice reaches only a lesser wound. Weak ones are used and put by last and come out of the chest last. One carries at most an item's stack: what would not fit is refused before the brew begins.

| ID | Product | Ingredients and source | Effect |
|---|---|---|---|
| `alc_silver_wax` | Silver-wax and iron-filing paste ×2 | Silver filings, iron filings (smith); beeswax (herbalist) | Coats a blade for 20 hits or 5 bolts. Silver damage |
| `alc_fire_oil` | Fire oil ×2 | Pitch (barracks or hunter), tallow (baker) | Thrown or poured. Burns 8 s |
| `alc_pitch_torch` | Pitch torch ×3 | Pitch, rags | Off-hand light, deters wolves, 5 min |
| `alc_hemlock` | Hemlock oil | Hemlock (garden at dawn, river bank) | 10 hits: slow, then paralysis |
| `alc_ergot` | Ergot dust vial ×2 | Blighted rye (baker's store) | 4 m cloud, humans hallucinate, panic and fight each other for 8 s |
| `alc_blind_smoke` | Blind-smoke pitch ×2 | Pitch, wet moss (N woods) | 5 m cloud blocks sight for 10 s |
| `alc_poultice` | Poultice | Yarrow, honey | Stops the blood trail of Minor and Major wounds. Heals nothing and does not stop you dying of a Grievous one |
| `alc_tincture` | Calming tincture | Dew herbs, wine (inn) | Drink before a temptation check: the band is 20 points wider for 5 min |
| `itm_garlic` | Garlic braid | Herbalist, 5 pennies, one in stock every 2 cycles | Passive ward for one night. Withers after it has turned Miclet away 3 times |
| `itm_relic` | Holy relic | Church or rectory: theft, or a gift at Status +2 | Held ward |
| `itm_bear_trap` | Bear trap, snare | Hunter | Holds humans 6 s, beasts 4 s, Miclet 2 s |

**The slice has four potions** ◆: silver-wax paste, hemlock oil, poultice and calming tincture. The table above is the whole game's; pitch, tallow and rye are not there yet. Recipes of the slice:

| Recipe | Takes | Gives | Learned |
|---|---|---|---|
| Silver-wax paste | Filings, beeswax | 2 | The stained leaf on the bench of the rented room |
| Poultice | Yarrow, honey | 1 | The same leaf |
| Hemlock oil | 2 hemlock | 1 | The herbalist sells the page, 2 pennies |
| Calming tincture | Dew herbs, wine | 1 | The herbalist sells the page, 2 pennies |

A potion is used from the character page (§14): both hands for 2 s.

### 9.2 Harvesting ◆

Each ritual ingredient is a small set piece, never a pickup on the ground:

| ID | Ingredient | How |
|---|---|---|
| `ing_chrism` | Chrism oil | Steal it during Mass (08:00–09:00) while the congregation kneels: three 6 s windows |
| `ing_mandrake` | Mandrake | Crossroads, 23:40–00:20 only. Digging is loud, pulling it is louder |
| `ing_bone_dust` | Bone dust | Church crypt or Miclet's crypt. A noise meter decides who wakes |
| `ing_heart_blood` | Beast heart-blood | Bait with meat, kill wolf or bear without fire |
| `ing_filings` | Silver and iron filings | Buy them, or sweep them up in time with the smith's hammer |
| `ing_dew_herb` | Dew herbs | Herbalist's garden, at dawn only |
| `ing_candle` | Corpse-tallow candle | Barracks cellar |

"All seven" in R7 means exactly these seven.

The hours above are the whole game's. In the slice the mandrake can be dug from 20:00 to 04:00 (§16), one root a night: not while one is carried or lies in your chest, and after a rite has used it not before the next evening. The corpse-tallow candle is given on waking (§16).

### 9.3 Rituals ◆

The GDD asks for rituals pieced together from the Rectory library and Miclet's library but names none. These seven are the proposal. Each formula has two halves; the journal completes it only when both are read, except R1, which the Rectory holds whole. Miclet's half is in corrupt Latin: it stays unreadable until the madman's riddle about it is solved, or until you read the glossary in his hut.

| ID | Ritual | Min. Shadow | Ingredients | Effect |
|---|---|---:|---|---|
| R1 | Candle of Small Hours | 1 | Mandrake, candle | Everyone in one chosen house sleeps until dawn |
| R2 | The Crow's Errand | 2 | Bone dust, dew herb | Patrols and Miclet appear on the journal map for one night |
| R3 | Blight the Loaf | 2 | Chrism, mandrake | Watchmen are too sick to patrol for one night |
| R4 | Mire-Binding | 3 | Heart-blood, filings | A 6 m circle roots anything entering it for 5 s |
| R5 | The Borrowed Face | 4 | Chrism, bone dust, candle | Traits cannot be exposed for one day |
| R6 | Call the Lesser | 5 | Heart-blood, mandrake, bone dust | A bound demon fights for you for one night |
| R7 | The Baron's Unfinished Mass | 5 | All seven ingredients | Opens ending 1 |

Performing one: lay the components on the circle in the written order, then hold the chant for 20–40 s while disturbances test you. **Botch** (wrong order, broken circle, or hit while chanting): the ingredients are lost, you gain a random trait you lack, and from Shadow 3 a lesser demon appears unbound. R7 is the exception: a hit only pauses it, nothing can botch it, and its ingredients are used up on completion.

**The hush** (director, 2027-01-01) ◆: from the first digging of the mandrake (or the first scratching of the ring) until the rite is done or botched, 240 s at most and once a night, no new ambush begins, a running tell waits, and wolves not yet biting circle and howl 35–60 m off.

**The slice's rules** ◆ differ: only R1; a botch costs neither ingredient (the trait and the demon stay), and letting go in the first 4 s of the chant only stops it. The chant is held (or pressed on and off, with that setting). R1's house: whoever of the household is at home while the candle burns sleeps until dawn, whatever their day says; whoever is out goes on and sleeps once home.

## 10. Satan's Shadow

The Shadow starts at 1 and never falls ◆. **No timer raises it.** Underneath is a point total ◆ with thresholds: **2 at 10, 3 at 25, 4 at 45, 5 at 63.** Shadow **6** is never reached by points. It begins when the player commits to an ending (§13), which is possible only at 5.

| Deed ID ◆ | Deed | Points | Limit | Standing if seen |
|---|---|---:|---|---:|
| `deed_truth` | Speak a Truth aloud (§12.1) | 8 | 7 truths = 56 | – |
| `deed_ritual_first` | First ritual | 10 | Once | −1.0 |
| `deed_ritual_new` | Each other distinct ritual | 6 | Once each | −1.0 |
| `deed_ritual_repeat` | Repeated ritual | 2 | 3 times in total | −1.0 |
| `deed_crypt_opened` | Open the Forgotten Crypt | 15 | Once | – |
| `deed_book_taken` | Take the prohibited book | 8 | Once | – |
| `deed_relic_taken` | Steal or defile a relic (a gift does not count) | 6 | Once | −0.5 |
| `deed_miclet_bargain` | Bargain with Miclet | 10 | Once | – |
| `deed_miclet_woken` | Wake Miclet fully | 15 | Once | – |
| `deed_cave_unsealed` | Unseal the Plague Cave | 25 | Once | −1.0 |
| `deed_cultist_awakened` | Awaken a quiet cultist | 4 | 4 cultists | – |
| `deed_murder` | Murder, unseen / seen | 2 / 5 | 30 in total | −1.0 |
| `deed_murder_key` | Murder of key cast | 8 | Each | −1.0 |
| `deed_murder_child` | Murder of a child | 12 | Each | To −2.0 at once |
| `deed_execution_ire` | Ire execution, seen. Added on top of the murder | 4 | 20 in total | – |
| `deed_offering` | Animal killed as an offering outside a ritual | 1 | 5 in total | −0.5 |
| `deed_priest_ousted` | Oust the priest without killing him (below) | 8 | Once | −1.0 if seen setting it up |
| `deed_framed` | A framed person is taken away (§6) | 6 | Once per victim | – |
| `deed_lord_pact` | Seal the pact with the Lord of the Valley (below) | 6 | Once | – |

**What counts as murder** ◆: killing any villager, also a watchman who attacked you first, and anyone who dies in a burning plague house. Killing the Inquisition's soldiers, the Inquisitor, Miclet, the Hollow, beasts and monsters is not murder. Key cast means the eleven roles in §12.2 other than Miclet and the Inquisitor.

**Ousting the priest** ◆ (human, 2026-12-18). With the herbalist's help, or Timonio's, there are three ways: read the Baron's letters (T5) aloud at Mass; swap the priest's letter to Trento for one that names him to the prince-bishop (Sven carries it); or slip him the herbalist's draught so that he raves at the altar. He leaves the valley the next dawn. Timonio takes his place as curate after 2 cycles, knowing the church's keys but none of the priest's secrets; T7 then comes only from the cave mouth.

**The Lord's pact** ◆ (human, 2026-12-18). At Status +1 or better, the captain Gandolfo offers the Lord's protection for one favour: oust the priest, or kill a named rival. With the pact, the Inquisition sends one pair of men-at-arms fewer, and watchmen do not fine you after curfew. It breaks for good when Status falls below 0. If Gandolfo is dead, his sergeant offers it at Status +2 only.

**Why this works for every playstyle.** A restrained investigator must open the crypt for one of the Truths (15) and needs six of the seven (48): that makes 63 and Shadow 5 without a ritual, a Cede or a murder, with one Truth to spare. A butcher who performs R1–R5 (34) and reaches the murder cap (30) has 64 points without speaking a single Truth, even if nobody ever sees him. The headless balance test in architecture.md §12 must prove both.

**What each level changes**

| Shadow | World |
|---|---|
| 1 | Wolves and bears. Normal village |
| 2 | Miclet watches. Dogs bark at nothing. R2, R3 |
| 3 | Miclet ambushes. Blighted animals. Temptation checks. Villagers lock doors at dusk |
| 4 | The Inquisitor arrives with 3 pairs of men-at-arms ◆ and lodges at the manor. Curfew after Compline ◆. Miclet hunts. **The plague creeps back** (below) |
| 5 | The Inquisitor hunts you in person. Lesser demons roam. Endings unlock |
| 6 | The Reckoning: one last night. Wards fail. No dawn until it is resolved ◆ |

**Who calls the Inquisition** ◆: the priest. At Shadow 3 he writes to the prince-bishop in Trento, who sends Vigilio, his Inquisitor (human, 2026-12-26), and Sven the carter takes it south at the next Sext. At Shadow 4 they arrive. If the letter was stolen or swapped, or the priest is dead or ousted, they come one cycle later, with 4 pairs instead of 3.

**The plague creeps back** ◆ (human, 2026-12-18). From Shadow 4 the cave leaks. At each dawn one seeded house in the village is marked with a chalk cross. Its people cough, then keep to the house, then die after 3 cycles unless the herbalist treats them (6 pennies a person, which the player may pay). A marked house may be burned (§6). The player does not catch this plague: contact infection stays with the abominations (§8.6).

**Acts:** Act I is Shadow 1–2, Act II is 3–4, Act III is 5–6.

## 11. Permadeath and Legacy

- One save slot per valley, written continuously. No manual saving or loading. Three valleys may exist side by side ◆.
- The run ends by death, by Surrender, or by **capture** when the Inquisition brings you to Grievous and reaches you.
- **Fate Roll:** roll a d6 on a visible bone die ◆. The result scars the valley permanently. A duplicate result takes the next free row.

| d6 ◆ | Scar |
|---|---|
| 1 | *The village bars its doors.* The next run only starts at Status −1 |
| 2 | *A pyre in the square.* One ambient villager was burned in your place. One quiet cultist fewer |
| 3 | *The Inquisition keeps a man here.* One pair of men-at-arms from Shadow 3 |
| 4 | *Bad ground.* Blighted animals from Shadow 2 |
| 5 | *Your things were found.* The inn holds one weapon of yours, and the innkeeper knows why: he starts every day at suspicion 40 |
| 6 | *Nobody answers after dark.* Doors are locked at dusk from Shadow 1, and one Truth's witness is gone |

**What persists** ◆: dead NPCs stay dead; an open cave or crypt stays open; a killed or woken Miclet stays so; a taken book or relic stays gone. Player sins, traits and items do not carry over, so the new cultist must find and speak the Truths again, and they count again.

**The heir** ◆ (human, 2026-12-18). The next character is the dead one's child, come up the south road to learn how their parent died; the Legacy Hollow is that parent. The heir carries one letter from the parent, which marks one Truth the parent had *found* as found again. It is not spoken: saying it aloud still earns its points. Nothing else about knowledge carries over.

**Shadow at the start of the next run** ◆ = the larger of (a) the points of persistent deeds (crypt 15, cave 25, book 8, relic 6, Miclet woken 15) and (b) half the previous total, rounded down. The result is capped at 44 (Shadow 3), whatever the parts add up to. This keeps Shadow 5 reachable in every later run: an already open crypt still counts, so six Truths (48) still lead to 63.

**The Legacy Hollow** ◆**:** the last character, with their weapon, shield and traits, roams at night. A character who Surrendered returns stronger: ×1.5 health and their sin's surge. Killing the Hollow returns the gear.

**No dead ends** ◆: a dead key NPC is replaced after 2 cycles by an unnamed stand-in who trades but knows no secrets. A dead or ousted priest is replaced by Timonio, if he lives (§10). Every Truth has a second source that is not a person, is read or heard in place, and can never be carried off or destroyed. If no elder lives, Truths are spoken to the mirror in the inn room. The fifth death in one valley empties it: the next game starts a fresh valley.

Reaching any ending closes the valley and records it in the main menu ◆.

## 12. Story

**The secret.** Thirty years ago Baron Miclet, maddened by prohibited books, tried to turn a plague into a blood offering to complete a pact for eternal life. To stop him, the **Regola**, the assembly of the village's families, was called to the square by the bell and voted (human, 2026-12-26). The elders, the blacksmith and the priest carried the vote out: they sealed the still-living sick inside the northern cave behind forged chains and timber. The broken pact left Miclet a blood-starved vampire-werewolf asleep in the earth of his crypt. What was in the cave changed, and lives.

**The name** (human, 2026-12-26). *Regola* is the assembly, and also the rule it makes. *Santa* came after the vote: a rule holier than any other, never to be broken and never spoken of. When older people are pressed they say "the Regola decided" and stop talking.

**Campaign lore** (human, 2026-12-18). The madman is **Mestema**, the forest sorcerer: he sold the Baron his books, carved the pact stone under the crypt and drew the circle, then fled into the woods when the cave was sealed. His madness is guilt and knowledge. Mestema is the name the valley uses; his true name is the last line of his riddles and is never spoken. The herbalist is the village's witch in the villagers' mouths; the priest made her dose the sick and has preached against her since, so she will help against him first. The Inquisitor has hunted the thing in the manor in other valleys and is already breaking; his lines and his findable journal lose order as the Shadow rises. A three-hooked mark, the sign of the **Cult of the Three Witches**, appears at the crossroads, on the crypt door and in the herbalist's shed; Mestema fears it; the game never explains it.

**The world outside** (human, 2026-12-26). It is 1564 ◆. Accuracy comes second to the story: tools, clothes and weapons stay as medieval as they are, and the valley is a place where time runs late.

- **The Council.** The Council of Trento has just closed (December 1563). Villagers say its fathers gathered every devil and witch of the land and cast them out, and that they were sent up here, where the worst turned to stone. They say it is why strange things happen now. No voice in the game confirms or denies it.
- **Two loyalties.** So the people mistrust the Church and still kneel in it. They go to Mass and keep a bed for the dead, bless themselves and greet the stones, fear Trento and half miss the old lord. Most villagers carry both, and which one speaks depends on who is listening, on the hour and on the Shadow.
- **Trento and the prince-bishop.** Cristoforo Madruzzo, prince-bishop of Trento, signs the Inquisitor's warrant. He is a name, a seal and a tone of voice, and never appears.
- **The Lodron.** The Miclets held the valley for generations. After the Baron's fall thirty years ago the counts of Lodron took it by force and rule it brutally: new tolls, hostages, a hanged man left on the road, the barracks above the old manor. The Lord of the Valley of this document is the Count of Lodron. He has never slept in the Miclet manor, and his soldiers do not go in after dark. Old people say the Miclets were worse, or that they were better, and look round first.
- **Vigilio, the Inquisitor.** He bears the name of the bishop the valley killed (§12.4). The village notices before he does, and says that this valley has already killed one Vigilio. The name is his alone: a successor (§8.6) is "the Inquisitor", and people count again ◆.

**Opening.** Arrive at night on the south road, rent the room, sleep. In the Dream World, a flooded, inverted church, Satan seduces rather than commands, shows the valley's hidden sin and offers Cede to Sin. You wake at dawn on day 1, free to refuse everything.

**What the Dream tells** (human, 2026-12-26: more lore, less riddling, and a way out). Satan greets you and names the way out. Seven places along the nave each speak a few plain sentences when used: a pew (the bishop the village killed, the church built over him), a made bed (the plague and the beds for the dead), an empty coffin (Baron Miclet's bargain, and the Lodron after him), the parish book (the Regola's vote to shut the living sick in the cave, and the name Santa Regola), a chained door (the cave), the font (the Council, the stranger's four days, the facade) and the altar (the offer and its price) ◆. The vote is told openly; the seven Truths (§12.1) are only raised as questions. **The altar wakes you:** the first use speaks the offer, the second ends the Dream, at any time and whatever was heard. Standing still brings a hint after 40 s and the end after 150 s ◆.

### 12.1 The seven Truths ◆

The investigation spine. A Truth is first **found**, then **spoken** to an elder (priest, blacksmith, herbalist or innkeeper). Speaking it raises the Shadow, changes that elder and unlocks journal entries.

| ID | Truth | Witness | Second source |
|---|---|---|---|
| T1 | The Struck Names: a page cut from the parish register. On its back is the minute of the vote, with the names of those who raised their hands (human, 2026-12-26) | Housekeeper | Register stub in the rectory library, which still shows that a vote was held and a few of the hands |
| T2 | The Chain: who forged the seal | Blacksmith | Order ledger in the forge loft |
| T3 | The Dose: the sick were sedated, not dead | Herbalist | Dosing book in the garden shed |
| T4 | The Count: how many went in | Madman | Tally scratched on his hut walls |
| T5 | The Baron's Letters: the priest knew of the pact | Hunter, who kept one | Desk in Miclet's library |
| T6 | The Unfinished Circle: one offering was missing | Miclet, by bargain | Crypt floor |
| T7 | The Voices: something still answers | Priest, by confession | Listen at the cave mouth at night for 20 s, sealed or open: the voices hum the Valley Tune (§21) |

### 12.2 Cast

**Names, faces and biographies are intentionally open** for the tabletop campaign. Build everything against the role ID. Never invent a proper name in data; use the role as display name until the human supplies one. The fixed names are Baron Miclet and, from the campaign (human, 2026-12-18), Mestema, Timonio, Brucius and Sven, (human, 2026-12-26) Vigilio, the Inquisitor, and (human, 2026-12-27) the names of the villagers in the table. The game shows them as "Lucinda, the Housekeeper". Timonio, Brucius and Sven are NPCs key to the story, not the player: the player stays an unnamed outsider (C15). Their roles in the table are ◆.

| ID | Role | By day ◆ | What they give | Pressure points |
|---|---|---|---|---|
| `npc_priest` | **Antonius**, priest | Mass 08:00; rectory; confession 16:00 | Rectory access, T7. Keeps the thirty-year ledger; senses high sin; calls the Inquisition (§10) | Pride, T5 |
| `npc_housekeeper` | **Lucinda**, housekeeper | Mass 08:00; market on the square 09:00–10:30; rectory until 13:00; home | Keys, T1 | Lust |
| `npc_innkeeper` | **Brucius**, innkeeper (human, 2026-12-27; before: the captain) | Inn, all day | Room, hot water, rumours | Avarice; notices blood |
| `npc_herbalist` | **Fringilla**, herbalist, "the witch" | Garden at dawn; shop | Healing, herbs, garlic, T3, the draught for the priest. Tended Miclet's estate thirty years ago | Guilt over T3; hatred of the priest |
| `npc_blacksmith` | **Odorico**, blacksmith | Forge 08:00–17:00 | Steel, bolts, filings, T2 | Avarice, T2 |
| `npc_baker` | **Adelperio**, baker | Bakery from 05:00 | Food, tallow, village mood | Gossip |
| `npc_hunter` | **Romedio**, hunter | Hut; village at noon | Bow, crossbow, traps, T5 letter. Watches the northern path to the cave | Fear of the cave |
| `npc_madman` | **Mestema**, the madman | Hut | T4; decodes Miclet's Latin; knows the altar | Riddles change with Shadow; fear of the three-hooked sign |
| `npc_miclet` | Baron Miclet | Asleep in the earth | Bargain, T6 | – |
| `npc_inquisitor` | **Vigilio**, Inquisitor, sent by the prince-bishop of Trento | From Shadow 4: manor by night, square by day | Interrogations; his journal; the warrant with Madruzzo's seal | Evidence, exposed traits, his obsession with the Baron |
| `npc_sacristan` | **Timonio**, sacristan ◆ | Rings the bells; church and rectory; bell tower | Church keys, the priest's habits; ally in ousting him; curate if the priest goes | Pride, Avarice |
| `npc_captain` | **Gandolfo**, captain of the Count of Lodron's garrison ◆ | Barracks; square at Sext; rounds with the watch at dusk | The Lord's pact; the watch looks away; muscle for a plot | Ire, Avarice |
| `npc_carter` | **Sven**, carter ◆ | Inn yard from 05:00; leaves south at Sext, back the next dawn ◆ | Letters in and out (the priest's, Trento's, the Lodron's), news of Trento, Marzaniga and Pertinego | Avarice; his son |

The inn's common room closes at 22:00 and the village sleeps until 05:00 ◆, except watchmen (2 on duty), the baker from 04:30 and anyone Obsessed.

**Quiet cultists** ◆: 4 of the 55 ambient villagers, chosen by seed, each with one vice. Find the vice, then awaken them with the matching sin ≥ 2. An awakened cultist opens their house, hides you once, or fights beside you for one night.

**Ambient villagers:** short everyday lines that react to time, weather, Shadow, Status and recent events. All are interactable and killable. Their talk and errands name Marzaniga and Pertinego, the Lodron, Trento and its prince-bishop, the Council and the named stones (§3, §12).

**Writing budget** ◆: about 42,000 words in total. Key cast 13 × 2,200; ambient 22 × 250; documents, journal, letters and Dream 8,000. The lore of §12.4 and the Regola of §6 are written inside these numbers, not on top. Style: short sentences, concrete nouns, no modern idiom, no mock-archaic "thee" and "thou".

### 12.3 Content limits

These are hard rules for code, data, art and writing:

- **Children** can be killed, as the GDD requires, and the world treats it as the worst thing you can do. They are excluded by code from *Lust*, from any sexualised content, from dismemberment, executions and blood close-ups, and from use as ritual ingredients ◆. Whether they can be harmed at all is the player's setting "Children can be harmed", **off by default** (human, 2026-12-25; saved with the gameplay settings, and a store version can lock it off with the project setting `sfsr/content/children_protected_locked`): while it is off they flee and nothing hurts them. A child is anybody up to 16 years: `age_group = CHILD`.
- ***Lust*** applies only to NPCs with `age_group = ADULT` and `can_lust = true`. It is words, looks and consequences: no nudity and no sexual acts on screen ◆.
- Horror serves the story. The church and its faithful are people, not caricatures.

### 12.4 The valley's own lore (human, 2026-12-26)

Taken from the real Val Rendena and bent to the story. None of it is a mechanic: no deed, no reward, no number, unless a line says so. Details are ◆.

| What | In the game |
|---|---|
| **The bed for the dead** | Houses that lost someone to the plague, in the cave or in the old graveyard, keep one bed made, with a bowl of water beside it. Nobody sleeps in it. Asked about it, they say only whose it is. The Revived stop at that door (§8.8) |
| **Bread that never rises** | The baker's loaves are flat, whatever he does, and he has a tired answer ready. More than a thousand years ago Bishop Vigilio broke an idol here, and the village killed him with stones, clogs and stale loaves; its bread has not risen since. The church stands on the spot, and in its crypt lies a carved stone much older than the church. So the cave was the second time. In the Dream, Satan says: "They built on the last one, too." |
| **The Dance of Death** | A long painting on the church's outside wall: skeletons lead away one figure for each of the 13 key cast, and beside them a devil holds up a book of the seven sins. When one of the 13 dies, an arrow stands in that figure at the next dawn. A figure of a child is in the row and never gets one. A travelling painter is said to have made it a few years after the vote; nobody says who paid him, and nobody admits to the arrows. Arrows stay for the next run (§11) |
| **The devil and the stolen yarn** | A fireside tale at the Moresc Inn: a woman steals yarn, a stranger kindly helps her dye it by night, then boils her in the pot. The devil teaches you the sin, never how to hide it. Told in full once, and alluded to after the first ceded *Avarice* |
| **The woman with the spindle** | In the old graveyard, the skeleton of a grown woman kneels with a spindle through the hem of its skirt. She came at midnight on a dare, pinned her own dress to the ground and died of fright. Timonio's tale gives the reason; the place alone must be enough |
| **The feud with Marzaniga** | 28 cows and a bull in the ravine, and the stream red for a day. Each side tells it the other way round |
| **Bragonego** | The village that no longer answers, dead since 1348. Old people use it as a warning: "Bragonego did not vote" |
| **St Anthony at the bakery** | A small painted saint above the blighted rye. Its burning sickness is called his fire |
| **Witches at the crossing** | Rumour only: they wait where field paths cross on the night of Epiphany. It points at the three-hooked sign and explains nothing |
| **The smith and the preacher** | Vigilio's journal recalls a heretic preacher and the blacksmith who followed him. When he speaks of it, the village's smith goes quiet |
| **Barns** | The richer houses and barns stand on larch posts set on granite blocks, with a hayloft over the stall and a hatch between the two: a second way in for a quiet thief. The thatch of the poor houses stays |
| **Hints, not lectures** | The Council, Trento, Madruzzo and the Lodron come up in passing: a seal, a toll, a curse, a banner, a half-finished sentence. No villager explains the politics to the player in one speech |

### 12.5 The dream village (human, 2026-12-26)

The owner's words: "the clock is held, but the player holds a candle instead than a lantern, and the candle consumes and can be seen shortening as it burns until it's over - when it's over the player wakes up as per plan". The way in is the bed for the dead at the inn (human, 2026-12-26). The place itself is task P3-150.

- **The bed.** The one bed of the player's rented room at the Moresc Inn. From Compline (20:00 ◆) to 05:00 ◆ it is made up as a bed for the dead: white linen, a bowl of water on a stool, and it offers itself ("Lie down in the bed for the dead"). By day it is furniture. It is never needed for progress.
- **Once a night** ◆; the count starts again at 05:00.
- **It refuses**, with one line, before the opening is over, in a fight or ambush (or in Ire), with a wound that drips (tier with a blood trail, ◆; bandage it first), and at Shadow 6 ◆ ("Nobody sleeps tonight.").
- **The visit.** The clock is held and nothing of the night happens. No weapon can be drawn, no lantern or other light of the player's, no bandage, no Cede; walking, looking and touching remain. Nothing can hurt. Health, wounds, stamina, bleeding and other timers are as they were on waking, and the player is beside the bed at the same minute. A save or quit inside resumes beside the bed with the night's visit used.
- **The candle** replaces the lantern in the left hand: tallow in a small holder, 16 cm ◆ down to a 1 cm ◆ stub, its length the time left, its flame and light (about 6 m ◆) on the wick, wax running down and gathering in the holder. The flame leans back with a walk and bends in a run. The visit lasts 300 s ◆. In the last 20 s ◆ it gutters; then it goes out with a thread of smoke, there is a second of darkness ◆, and the player wakes.
- **The sleepers** ◆. All 65 grown people of the village stand in the water with shut eyes, each at the slow, silent work of their day, a candle in the hand, in the clothes they wear by day. Used, they say a line or two: leads and unease, never proof. Who has the watch at that hour is missing. Who is dead stands awake among them: eyes open, no candle, no word, and the head follows the player. Children are not there; only small lights burn in the windows.
- **Mestema** ◆ sits awake on the rim of the well and talks (only here he goes by his name): the first time his story, then once a visit one question of the player's choosing, nine in all, and now and then an errand for the waking day that he asks after. Saying nothing to him once makes him say something about it, with the same questions still there; twice, and he falls silent for the rest of the visit. No question is ever lost by it. Killed by day, he stands beside his seat like the other dead. A sleeper heard to the last line is remembered, and some things can be asked by day only then.
- **The loud house** ◆. Each night one of ten houses burns brightest and its owner has more to tell than usual; they take turns, in an order of the valley's own. The dead leave the round, and whoever has the watch is passed over. The drowned inn burns under the water.
- **The village under Satan's Shadow** ◆, taken once as the visit begins. Shadow 1 and 2: as above. From 3, fewer candles (the free candles and the lamps along the lines: 60% at 3, 45% at 4, 30% at 5, thinned evenly, so the way stays readable; the candles in hands stay), every sleeper within 14 m turns the head after the player, eyes still shut, and a huge grey wolf walks upside down on the village overhead, without a sound. From 4, chalk crosses glow faintly on about every third door above the water, and **Vigilio** dreams too: by the church, his back to it, a candle in his hands, praying the wrong way round; once he is dead he is not there (until he has a body of his own, the priest's, dyed near black). At 5 the sleepers' eyes are open, their work has stopped, and all of them face the cave; their heads no longer follow. Used, they say one of four common lines first. The dead are as before, and their heads still follow. Mestema looks as before and only greets differently. At 6 the bed refuses; the console's `dream_town 6` shows the village as at 5.

## 13. Endings

All four unlock at Shadow 5.

**Satan's final command** ◆. At the first Compline after the Shadow reaches 5, as soon as you are out of combat, the ground under you turns to black water and a waking vision takes you back into the Dream for about a minute. The clock holds. Satan shows you the cave and commands: open it and finish the Baron's mass. The four endings are the four answers to that, and the journal names the place where each begins. Then you stand where you stood.

Beginning one sets Shadow 6. This is possible only between 20:00 and 04:00 ◆. The clock then stops at 04:30 and dawn waits until the night is decided. There are no temptation checks at Shadow 6.

| # | Ending | How it begins | How it is won |
|---|---|---|---|
| 1 | **The Prince's Victory** | Cave unsealed; begin R7 at the cave mouth at night | Finish the mass while the Inquisition attacks; hits pause the chant but never end it. Epilogue by highest sin (tie: the most recently ceded; no sin at all: Pride) ◆ |
| 2 | **The Usurper** | At the altar beneath Miclet's crypt, choose *Take the pact* | **If he still lives he rises there, and no ward holds him.** Kill him with silver or fire in the crypt, take the pact, then leave by the burning south road, carrying his curse |
| 3 | **The Butcher's Purge** | At the altar beneath Miclet's crypt, choose *Burn the pact*: Satan's command refused | The same fight if he still lives. Then burn out the cave with 3 fire-oil charges (break the seal first if it still stands), and kill the Inquisitor or last 450 s after the third charge ◆ |
| 4 | **The Renunciation** | Kneel at the church altar and renounce | **The three-way war.** Survive 450 s in the church with Cede disabled, while three sides attack you and each other: the Inquisition through the west door, demons and the cultists you awakened from the crypt, and Miclet, if he lives, through the windows. Every sin point costs 3% maximum stamina and every trait 5% speed ◆ |

- In ending 4, dying clean is also a victory, *Redemption at Great Cost*, but only with total sin ≤ 4, no trait ever gained, and after holding out for at least 240 s ◆. Otherwise it is a normal death with a Hollow.
- **The Mitre** (human, 2026-12-18): an extra epilogue of ending 1. If you win it with the priest ousted, Status +1 or better and the Lord's pact unbroken, Timonio reads a letter from Trento, under Madruzzo's seal, at Mass naming you shepherd of Santa Regola.
- Beginning an ending is always a clearly worded, two-step choice ◆. Failing the final night is permadeath like any other.

## 14. Interface

- **Diegetic:** journal (notes, formulas, hand-drawn map), alchemy bench, ritual circle, mirror (shows your traits), basin (shows your blood).
- **Potions** are used from the character page: what you carry has **Use**, or says why it cannot.
- **The journal** (M3-17) is a book held in both hands and read in the world: nothing pauses or dims. **J** (pad: Back) opens it where it was left and shuts it; **M** opens it at the map, turns to the map, or shuts it on the map. Leaves turn with the mouse wheel, the left and right arrows, Q and E, or the shoulder buttons. While reading the player stands or walks at 1.4 m/s and cannot sprint, dodge or strike; attack or block shuts the book and does nothing else; a blow, a fall or a talk drops it at once. It does not open in the yard, a dream, before the first morning, in a talk or the confessional box. A lit lantern or torch hangs at the shoulder and lights the page; afterwards the hands hold what they held.
  - In order: the first page and the next lead (always the first spread; the year, 1564, stands only here), the Truths, two stories of each person, notes, the formulas (the recipes known and R1 once it is yours), the people (a cross at the dead), the map on a spread of its own, the days from the latest back. What has not been read yet is in darker, fresher ink.
  - The map shows the places seen, thin guesses of places told of, the named stones once the player has stood near them and Pontirol where last seen; new places are drawn in while the reader watches. No position or quest marker.
  - When something new is written a small woodcut quill shows for 2 s, at most once in 10 s, never in a fight.
- **Damnation is always readable** ◆. The mirror shows each sin as 0–6 cuts on your reflection. The journal's first page shows the Shadow as one to six black suns, your Status in one sentence, and the deeds that raised the Shadow. Every rise is announced by one bell stroke and a woodcut sun.
- **Woodcut micro-indicators** fade in only when relevant: wound tier when hurt, stamina when below 100%, parry spark, Cede prompt, suspicion eye when someone is noticing you. Nothing is on screen while walking unhurt.
- **Character page** (I, the pause menu, or holding the gamepad's pause button; human, 2026-12-26): how much blood is on you and how to be rid of it, and which weapons you have, with their keys; choosing one draws it or puts it away. What is not found yet is only counted.
- **What you carry** (on the character page): the purse and every thing, each with a woodcut drawing, its count and one line of what it is for. The only actions are those the rules have: wear, take off and use. No weight, grid or values.
- **Your chest** (the inn room): the chest there takes things as well as giving them, pennies and weapons too, one or all at a time. What is worn or in the hand is taken off by putting it in. One carries at most an item's stack and one of each weapon; the chest has no limit. Its contents are saved with the run and lost with it (§11): the heir finds it empty. Other containers only give.
- **No** minimap, quest markers, damage numbers or health bar. The journal states the next lead in plain words.
- **Difficulty** (in the Gameplay settings): Easy, Medium or Hard (§8.9), with one line under it saying what it does.
- **Display** (in the Settings): Windowed, Windowed full screen or Full screen.
- **Accessibility** ◆: remappable input, hold or toggle for every hold, subtitles with speaker and direction, text size, reduced tunnel vision and shake, resistance check as a single timed press, colour-independent indicators.
- **Gore levels** ◆: Normal, High, Extreme (in the Gameplay settings): looks only, the rules are the same. Normal is the lowest, there is no reduced gore (human, 2026-12-25).

## 15. Economy ◆

Money is pennies. Start with 12. Inn rent is 2 per night with the first 3 nights paid. Prices: herbalist healing 6, garlic 5, beeswax 2, honey 1, yarrow 1, the page of hemlock oil 2, the page of calming tincture 2, gloves 5 (smith), hood 4 (innkeeper), wine 1, 5 bolts 3, 10 arrows 3, throwing knife 4, filings 4, crossbow 30, war hammer 35. Income: errands 3–6, hunted pelts 2–8, theft, forced bargains. Merchants buy only goods that fit their trade. **Errands:** every ambient villager and shopkeeper can offer one per day, of three kinds: bring an item, carry a parcel to a place, or find a lost animal. There is no level-up or experience: progression is gear, knowledge, allies and damnation.

## 16. Vertical slice: "The Dream and the First Dawn"

Target: 35–45 minutes ◆, one complete cycle plus the opening, replayable.

**Space:** inn with safe room, square, church exterior, forge and herbalist as access points, the crossroads, and the south-eastern forest edge toward Miclet's woods, out to 250 m from the square.

**Opening clock** ◆: the game starts at 18:30 on day 0. The walk to the inn takes about two minutes, so you arrive around 21:00 in the dark, an hour before the common room closes. The clock holds during the Dream, and you wake at 05:00 on day 1. This is the only time jump in the game.

**Slice-only rules** ◆, all in `shadow_rules_slice.tres`:

- The normal table cannot reach Shadow 2–3 in one day, so the thresholds are **2 at 5** and **3 at 12**. The Shadow cannot rise above 3.
- You wake from the Dream holding the corpse-tallow candle and the written formula of R1, because the Rectory and the barracks are outside the slice. The mandrake can be pulled from 20:00 to 04:00. A botch costs neither of them.
- Ambushes (§8.8) use the same table, but only the Brigands (at the crossroads and the south road) and the Mob can come; at Shadow 3 Red Eyes in the Night show as a tell that never attacks (human, 2026-12-19).
- No blighted animals, no scapegoating, and the Fate Roll uses only scars 1, 2, 5 and 6, because the rest of the content does not exist yet.
- The garlic braid withers after turning Miclet away once. His first hit that lands makes you Grievous at once, so that everyone meets the bandage. He then withdraws.

| # | Beat | Must prove |
|---|---|---|
| 1 | Arrive by night, rent the room, fall asleep (scripted) | Tone, first dialogue |
| 2 | Dream: flooded inverted church, Satan's offer, one free Cede | The temptation is attractive |
| 3 | Dawn at the inn, learn the day | Continuous light, waking village |
| 4 | Talk to innkeeper, blacksmith, herbalist and housekeeper. One daytime Cede (Lust, Avarice or Pride) | Dialogue, Status, fallout the same day |
| 5 | Buy or steal filings, garlic and bolts; brew silver-wax paste. A crossbow hangs behind the forge counter: steal it, or cede Avarice and the smith parts with it for 10 pennies | Alchemy loop, money is tight |
| 6 | Vespers: bell, villagers go home, light drains | The dread of dusk |
| 7 | The crossroads: harvest mandrake, perform R1 (+10 → Shadow 2) | Ritual loop. Miclet appears in the tree line as the grey wolf |
| 8 | Wolves, then two watchmen who catch you bloody or with ritual goods. The second sees what you do in beat 9. Lantern or shield or crossbow | Combat and the off-hand decision |
| 9 | Ire prompt in a losing fight: execution, dismemberment (seen: +9 → Shadow 3) | The signature moment |
| 10 | Miclet's ambush at Shadow 3. Garlic turns him away once; when he returns, the wound and the 10 s bandage | Ward test, bandage tension |
| 11 | Reach the inn; dawn; wash off the blood; the village reacts to last night | Consequence loop |
| 12 | If you die: Fate Roll, and the next run begins in the changed village | Legacy |

A player who stays quiet keeps Shadow 1 or 2 and never meets Miclet's ambush, though Brigands may still find them on the road. That is allowed: the Shadow rises by deeds, and the slice never raises it by itself.

**Slice pass criteria:** every beat is reachable without debug tools; 60 FPS on the target machine (art-direction.md §9); the human says the combat is fun and the Cede tempting.

## 17. Contradictions in the GDD and their rulings

| # | The GDD says | and also says | Ruling |
|---|---|---|---|
| C1 | Seven capital sins, with Envy, Sloth, Gluttony examples (§1, §2) | A focused core of 4 sins (§4) | Four sins. The later, more specific section wins |
| C2 | "Avarice (or Envy)" | | Avarice |
| C3 | Sin maximum is 6 | Exceeding 6 surrenders | Counter stops at 6; the next Cede is Surrender |
| C4 | The Inquisitor arrives at Shadow ≥ 4 (§6) | He is a Shadow ≥ 5 boss (§7) | Arrives and interrogates at 4, hunts at 5 |
| C5 | Shields have durability | No breakage, no repair chores | Guard value that regenerates (§8.5) |
| C6 | Bandage once per night | Only once before real treatment | The human's ruling of 2026-12-24, which replaces the old one: three bandages for any wound, refilled by treatment |
| C7 | Shadow rises only by player action; quiet play is valid | "Shadow 6 culminates in a choice" | Investigation deeds also raise it. The choice opens Shadow 6 instead of closing it, so Miclet can still rise there with his wards broken (§10, §13) |
| C8 | The slice shows Miclet at Shadow 2–3 | The slice is one day long | Slice-only thresholds (§16) |
| C9 | Characters 1.5k–4k triangles | The library's best bodies have about 14k | Neither: film quality for everything new (human, 2026-12-29), about 60k for a person near the player and 16k at most farther off (art-direction.md §1.1, §5.3) |
| C10 | Content in `.tres`, saves as "`.tres` state deltas" | Saves as versioned JSON or Resource | Content in `.tres`, saves in JSON (architecture.md §9) |
| C11 | Two different lists of typing rules | | The union of both (architecture.md §3) |
| C12 | Death or capture is permadeath | "Scapegoat punishments" that you survive | Scapegoating is done by villagers, once, and is not capture (§6) |
| C13 | A continuous 20-minute cycle without "artificial spins" | A rented safe room, but no word on sleeping | No sleeping and no way to speed up time (human, 2026-12-17). Only the scripted sleep into the Dream remains |
| C14 | Three choices at Shadow 6, one of them a "three-way civil war" (§1) | Four endings (§6) | Four endings. The war is the fight of ending 4 |
| C15 | You are "an ordinary, mud-caked villager" (§1) | You arrive as "an outsider who knows nothing" (§3, §6) | Outsider |
| C16 | The blacksmith offers "steel maintenance" (§3) | No "repair chores" (§7) | No maintenance |
| C17 | Arming sword and falchion bring "dismemberment" (§7) | Standard combat only maims (§5) | Dismemberment only during Ire; the falchion needs half the damage for it |

## 18. Questions for the human

### 18.1 Answered on 2026-12-17

These are as locked as the GDD.

| # | Question | Answer |
|---|---|---|
| Q1 | May the name and setting of the tabletop game be used in this public repository and in a commercial release? | **Yes**, rights confirmed. The story and the endings may be public. The tabletop rule text itself still stays out: no task needs it |
| Q2 | Should children stay killable? | **Yes, with the off switch** (§12.3) |
| Q7 | Where do voices and animal sounds come from? | **CC0 recordings from the web** (art-direction.md §4.5, §11.3) |
| Q8 | May sleeping speed up time? | **No. Sleeping is not a game mechanic** (§2) |
| Q9 | May the two open-licence fonts be added? | **Yes** (art-direction.md §12) |
| – | How does the tabletop campaign enter the game? (2026-12-18) | Its lore, names and schemes, as recorded in §19 |
| – | Where may models and textures come from? | The asset library, Blender by script or MCP, CC0 from the web, or Tripo3D from pictures (art-direction.md §4) |

### 18.2 Open

Work proceeds on the default. Changing one later costs what the last column says.

| # | Question | Default | Cost of changing later |
|---|---|---|---|
| Q3 | What are "Scapegoat punishments", the "Fate Roll" and the "Temptation Resistance Check" in the tabletop rules? | The definitions in §6, §11 and §4 | Medium |
| Q4 | Stories for the key roles; all of them have names since 2026-12-27 (§12.2) | What §12 says of them | Low: data only |
| Q5 | Are the seven rituals in §9.3 and the seven Truths in §12.1 acceptable? | Yes | Medium after Milestone 5 |
| Q6 | Minimum PC | RTX 2060 class at 1080p, 60 FPS | High after Milestone 5 |
| Q10 | How much may Tripo3D cost in total, on a paid account that the human opens? | Nothing: the route stays closed | Low |

## 19. Campaign lore decisions (human, 2026-12-18)

The human reviewed a proposal that maps the tabletop campaign *Satan's Folks* onto this design and approved the following. Each is written into the section named; this list is the index.

| # | Decision | Where |
|---|---|---|
| F1 | The madman is Mestema, the forest sorcerer tied to the Miclets and the altar | §12, §12.2 |
| F2 | The herbalist is the village's witch, the priest's enemy | §12, §12.2 |
| F3 | The Baron is seen as a grey wolf at Shadow 1–2 | §8.7, §16 |
| F4 | The Inquisitor is already breaking; his journal | §12 |
| F5 | The Lord of the Valley and the Bishop's court stand offscreen; the garrison is the Lord's | §3, §12.2 |
| F6 | Two rival neighbouring villages exist in talk and errands | §3, §12.2 |
| F7 | The Cult of the Three Witches is a sign nobody explains | §12 |
| F8 | A burned plague house stands in the village | §3 |
| A1 | Oust the priest without killing him | §10, §12.2 |
| A2 | Frame anyone (the hunter is the easiest) | §6, §10 |
| A3 | The plague creeps back from Shadow 4; arson of plague houses | §6, §10 |
| A4 | The Inquisitor lodges at the manor and hunts the Baron too | §3, §8.6, §12.2 |
| A5 | A pact with the Lord of the Valley through his captain | §10, §12.2 |
| A6 | The heir: the next character is the dead one's child | §11 |
| D1 | Court and villages offscreen only; the world stays one valley | §3 |
| D2 | The Mitre: an epilogue of ending 1, not a fifth ending | §13 |
| D3 | Timonio, Brucius and Sven are key NPCs; the player stays an unnamed outsider | §12.2 |
| D4 | The altar lies beneath the existing crypt, joined to the manor cellar | §3, §8.7, §13 |

## 20. Night ambush decisions (human, 2026-12-19)

| # | Decision | Where |
|---|---|---|
| N1 | Night ambushes: 0–4 per night by a roll weighted by Shadow, on top of Miclet; tells and perks per wave | §8.8 |
| N2 | No animal waves: beasts stay with Miclet | §8.8 |
| N3 | Waves: the Straw Men, the Penitents, the Mob, the Revived, the Struck, Red Eyes in the Night, the Three Sisters, the Brigands | §8.8 |
| N4 | Fodder gets its own pool of 4 melee tokens; adjust after playtests | §8.6, §8.8 |
| N5 | The Struck are a new kind, separate from the abominations | §8.8 |
| N6 | A new place, the old graveyard, outside the consecrated circle and farther from the church | §3 |
| N7 | Red Eyes in the Night from Shadow 3, only where the player sinned; anywhere at 5 | §8.8 |
| N8 | Penitents, thralls and Brigands are not murder | §8.8 |
| N9 | The slice gets the Brigands and the Mob, and the red eyes as a tell only | §16 |
| N10 | The roll table is tuned after playing | §8.8 |

## 21. Music decisions (human, 2026-12-23)

The human composes the music.

| # | Decision | Where |
|---|---|---|
| S1 | The main theme, the **Valley Tune**, is the song the plague victims sang in the cave after the village sealed them in | §12, T7 in §12.1 |
| S2 | The music files are private. They never enter this public repository, only the finished build | art-direction.md §11 |
| S3 | The style is a **dark ambient and dungeon synth hybrid**, generated with Suno v6.1-wild, with room to experiment | art-direction.md §11 |
| S4 | The human's song *Santa Regola I* is the main theme and menu music, so it is the Valley Tune of S1 | §12 |

## 22. Val Rendena lore decisions (human, 2026-12-26)

The human reviewed a study of the real Val Rendena and decided the following. "We don't need to be 100% accurate, we keep what's awesome for the story and lore."

| # | Decision | Where |
|---|---|---|
| R1 | The Regola, the assembly of the families, voted to seal the cave | §1, §12, T1 in §12.1 |
| R2 | A bed made for the dead | §8.8, §12.4 |
| R3 | Stones with names, one of which moves | §3 |
| R4 | Bread that never rises, and the bishop the village killed | §12.4 |
| R5 | The Dance of Death on the church wall, painted as a texture of our own | §12.4 |
| R6 | The stranger's four days | §6 |
| R7 | The grey wolf is called **the Ancient Father** (not "Godfather"), and hunts in the sky | §8.7 |
| R8 | All the smaller touches of the study | §3, §8.7, §8.8, §12.4 |
| R9 | The Nardis Waterfall, named in the game | §3 |
| R10 | Autumn, from early October to All Souls | §2 |
| R11 | The snow line comes down as the Shadow rises | §3 |
| R12 | The inn is the **Moresc Inn** | §3 |
| R13 | Hints of Trento and of its prince-bishop, by his right name, who sent the Inquisitor; the Lodron as the new, brutal rulers after the Miclets | §3, §10, §12 |
| R14 | The Council of Trento has just closed; villagers blame it for what happens; mistrust of the Church and divided loyalties | §12 |
| R15 | The Inquisitor is called **Vigilio** | §8.6, §12, §12.2 |
| R16 | The plague that emptied Bragonego was that of 1348; Marzaniga and Pertinego are the rivals | §3, §12.4 |
| – | Dropped: valley walls in two different kinds of rock | – |
