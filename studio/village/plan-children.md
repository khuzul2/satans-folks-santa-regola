# The children (round two)

The human, 2026-12-26: children come on top of the 66; "realistic-ish so there should be a few infants, some 3-6yo, some 7-12yos and some 12-16 adolescents, and they should live with their families and also go about and do their things by day e.g. the older children should tend to animals or roam around having fun, the younger should be around their parents". Numbers proposed by the coordinator, answered with a thumbs up: 3 infants, 5 of 3 to 6, 6 of 7 to 12, 4 of 13 to 16. **66 grown people + 18 children = 84.** The eight marked `child_later` stay grown; the mark goes when the children come.

The bodies wait for the film-quality villager (graphics plan) and for the human's yes to pictures. Nothing here is built yet.

## Families
| House | Grown | Children (age) | Under the roof |
|---|---|---|---|
| house_1, fields | 3 | 14, 8 | 5 |
| house_2, fields and hens | 5 | 11 | 6 |
| house_3, washing | 4 | 5, infant | 6 |
| house_5, wood | 5 | 4, infant | 7 |
| house_6, carting | 4 | 7, 3 | 6 |
| house_7, woodcutter | 3 | 6 | 4 |
| house_8, fields and hens | 4 | 13, 9 | 6 |
| square_row_1, smith's hands | 5 | 10, 4 | 7 |
| square_row_3, the carter's kin | 4 | 8 (Sven's son), infant | 6 |
| square_row_4, tanners | 4 | 15 | 5 |
| baker | 3 | 16 | 4 |

- `room_for` of these homes rises with them. Beds do not limit it: children share a bed or a pallet, infants have a cradle, and people asleep at home have no body in the game today. Each of these houses gets a cradle, pallet or small stool where there is floor.
- Schedules are dealt out by the valley's seed inside groups, so "parent" is worked out per valley from who lives in the house, not written to an `amb_` id. Children keep their house and age in every valley.

## Their days
- **Infants:** no walker and no brain. In the cradle, or in the arms of a parent on short ways (Mass, the bench by the door). A cry now and then from the house.
- **3 to 6:** within about 6 m of a parent, or playing at their own door while one is at home. At Mass by the hand. Never alone past the square, indoors half an hour before Vespers.
- **7 to 12:** in the morning one chore each (water, kindling, hens, crows off the field). From mid-afternoon two groups of three run about: round the market cross, after hens and dogs, to stare at the forge. They stop, scatter and join up again. Home at the Vespers bell.
- **13 to 16:** the 13 and the 14 take the goats and sheep out to the edge of the fields after Mass and bring them in before Vespers. The 15 works hides with the tanners, the 16 carries flour and bread. After work they idle together by the well until about 19:30.
- As the Shadow rises there is less play out of doors ◆: from 3 on nobody under 13 is out without a grown person.
- **Violence:** they never fight, never call the watch and are never of the Mob, whatever their age. They run to the nearest parent or their door and tell what they saw; from 7 on they count as witnesses, smaller ones only frighten a parent. If the parents of a house are all dead, the nearest household of kin takes them in.

## Rules that must hold
- Everyone from infant to 16 has `age_group = CHILD`. There is no in-between group.
- **No Lust, temptation, seduction or Obsession, ever.** Content validation already refuses `can_lust` on anybody who is not ADULT, and children as loot or ingredients. Every new talk, temptation or cede option asks for `ADULT` in code too, with a test per rule over all 18.
- No dismemberment, executions or blood close-ups on them (GD 12.3, in code already).
- **Setting "Children can be harmed", off by default.** Off: no blow, shot, fire, mob, ambush, animal or ritual hurts them; they flee and get away. On: GD 6 and 10 apply (`deed_murder_child`). A store version can lock it off. Infants cannot be harmed in either position ◆.

## For whoever adds the children (built with rules, setting and tests)
- **On each child's `ActorDef`:** `age_group = CHILD`, `age_years` (1 to 16; validation refuses under 17 without CHILD and the other way round) and, for infants, `infant = true`. An age left at 0 counts as under 7. No `weapon_id`, no `en_watchman` profile, no loot (validated). `can_lust` stays false.
- **Parents:** fill `VillageKin.nearest_parent(child_id, from) -> StringName` (`src/ai/village/village_kin.gd`; `&""` for none). A frightened child then stays by that parent while the parent is out of doors, else runs home.
- **What protects:** `Settings.protects(def)` over `ChildRules.protected`; `CombatActor.is_protected()`. The hit zones of a protected body answer nobody (`HitZone.receiver`), and `Game.kill_npc` refuses it, so a new way of harming that goes through either needs no check of its own.
- **Witnesses:** `ChildRules.counts_as_witness`; `WitnessService.witnesses` leaves the under-sevens out, `noticers` keeps them.
- **Lust, temptation, Obsession:** anything that picks a person asks `CedeRules.lust_target_allowed(def)`.
- **Not done:** infants need no walker and no brain (the director still makes one for anybody with a schedule), and the director's `ACTS` and lanterns are for grown people.

## Animals
Only dogs and hens have models. Tending needs **a goat and a sheep** (from M5-09, brought forward): 4 goats and 6 sheep as in GD 3, led as one flock with one brain, not ten. Pigs, geese and cats are not needed for this.

## Cost
- Processor: 15 of the 18 walk about. Measured on main with 81 instead of 66 in the village, cloud cores: 14.0 to 15.9 ms a tick at 09:30, 15.0 to 17.8 at 18:06, so 14 to 19 % more. The limits stay (24 full, 96 bodies). The flock is not in that number.
- Picture: not measurable before there are bodies. Today 66 people cost what 24 did; the detailed bodies will decide.
- Bodies: 2 each for 3 to 6, 7 to 12 and 13 to 16 (one skeleton, own proportions), an infant in a cloth, a cradle. Walks and runs per height from the recorded clips, plus skip, sit and play on the ground, and a held child.

## Order
1. Rules, setting and tests; families and days with a plain stand-in body, kept off main.
2. Goat, sheep, flock and herding.
3. Child bodies, after the film villager; pictures to the human.
4. Whole day watched, review, frame rate on a graphics card, main.
