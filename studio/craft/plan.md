# Potions and the first ritual (M3-11, M3-12, the formulas of M3-17)

game-design.md 9 and 16 hold the rules. This file says how they are built and which open points were settled. All picks are open to change ◆.

## 1. What the player does

**The four potions of the slice** ◆: silver-wax paste, hemlock oil, poultice, calming tincture. Everything for them grows or is sold in the village; pitch, tallow and rye are not there yet (M5-15).

| Recipe | In | Out | Learned |
|---|---|---|---|
| `rec_silver_wax` | 1 `itm_filings`, 1 `ing_beeswax` | 2 `alc_silver_wax` | The stained leaf that lies on the bench of the rented room |
| `rec_poultice` | 1 `ing_yarrow`, 1 `ing_honey` | 1 `alc_poultice` | The same leaf |
| `rec_hemlock` | 2 `ing_hemlock` | 1 `alc_hemlock` | The herbalist sells the page, 2 pennies |
| `rec_tincture` | 1 `ing_dew_herb`, 1 `alc_wine` | 1 `alc_tincture` | The herbalist sells the page, 2 pennies |

The herbalist sells beeswax 2, honey 1 and yarrow 1. Yarrow also grows wild; hemlock grows at the wet edge of her garden and in the damp ground at the village's rim; dew herbs stand in her garden and can be cut only from 05:00 to 07:00. What is cut inside her garden while she or another witness sees it is theft. A cut plant is back after 2 days.

A half yield is rounded down, never under one of the thing. Where that would make a missed step free (yield 1), the thing is **weak** instead: half the hits, half the time (`alc_x` is counted in `PlayerState.weak`). One missed step or three: the same half.

**Brewing.** Use the bench in the rented room, or the one at the herbalist's: a short list of the formulas known, with what is lacking; choosing one starts it. Real time, nothing pauses; the three steps with the hands' own ways between them take 20 to 40 s; a blow or a step back ends it, and what was in the mortar is lost only once the grinding is done.

| Step | What the hands do | What the player does | Missed when |
|---|---|---|---|
| Grind | Pestle in the mortar | Move the mouse or the right stick in circles, or press use in the pestle's beat, until it is fine (about 9 s) | Not fine after 14 s |
| Heat | The pan over the coals | Hold use to blow on the coals, let go to let them sink; keep it just at the simmer (about 10 s, the sound and the steam tell it) | Boiled over, or cold, for more than 2.5 s in all |
| Pour | Pan to vial or pot | Hold use to tip, let go at the scratched line | Let go outside the band of the line, or spilled |

The three have `hold or toggle` and the single-press setting of the temptation needle: then each step is one press at the right moment.

**Using them** (character page, "Use", then 2 s with both hands; not while fighting for the poultice): paste and hemlock go on the weapon in hand (a bow or crossbow: 5 shots), a new coating replaces the old; the poultice stops the blood trail and the drips of a Minor or Major wound until the next wound; the tincture makes the band 20 points wider for 5 real minutes.

Hemlock on a living enemy: the first poisoned hit slows (as a hurt leg does), the third puts it down for 4 s, once each; nothing on the dead, on shades, demons or straw. A silver-coated blade adds `TAG_SILVER`.

**R1, the Candle of Small Hours.** The player wakes from the Dream with the corpse-tallow candle and the page.

1. The mandrake stands at the crossroads. From 20:00 to 04:00 (slice): hold to dig (5 s, noise 12 m), then hold to pull (2 s, it screams: noise 45 m). By day there is only a withered top. After a rite that used it, it is back the next evening.
2. The circle: in the middle of the crossing the ruts keep a bare ring. With candle and root on you, in those hours, hold use (9 s) and the hand scratches it into the mud with a stick, walking round inside it. It stays till dawn.
3. Lay the things down in the order of the page (**mandrake, then candle**) by looking at them and pressing use: the page says the order in words. The wrong one first is a botch only when the chant begins; until then it can be picked up again.
4. Choose whose house shall sleep: the homes the player has seen, in a short list.
5. Hold use to chant, 30 s (or press on and off with the hold-or-toggle setting). Letting go before `chant_grace_s` (4 s) only stops it: no botch, no trait, and it can be begun again. The first gust names the block key on a line. Three disturbances, the same for everybody, at seeded moments:
   - **Wind** (twice): the flame lies down. Press block within 1.4 s to cup it with the other hand. Missed once it gutters, missed twice it is out: a botch.
   - **Someone behind you**: a step, a whisper. Turning more than 75 degrees from the candle for longer than 1 s breaks the circle. The whisper is a lie.
   Letting go of use pauses the chant; after 2.5 s in all it is broken. Any blow that lands is a botch.
6. Done: the flame burns blue and small; the deed is booked; the household sleeps until dawn: whoever of it is at home while the candle burns stays in the house whatever their day says (kept in `RunState.flags`), wakes to nothing, sees, hears and is mustered by nothing, and its door's lock is a simple one for the night. Who is out goes on with their day and sleeps once it has brought them home.

**A botch** costs no ingredient in the slice, gives a random trait (`Soul.grant_random_mark`) and from Shadow 3 a lesser demon (the ambush system's `en_demon`, one, unbound).

**What follows:** `Bus.ritual_finished`, `RunState.last_rite`, the grey wolf is asked to stand at the tree line, dogs in 80 m howl.

## 2. Contracts

- `RecipeDef`, `RitualDef` as they are; `RitualDef.lay_order` is new. `ItemDef.use_kind` (`&"coat"`, `&"dress"`, `&"drink"`) and `ItemDef.use_amount` are new.
- `RunState.recipes`, `last_rite`, `sleeping_house`, `sleeping_until`, `picked`; `PlayerState.coating_kind`, `weak`, `dressed`. All are written only when there is something in them.
- `Enums.TAG_HEMLOCK`; `PlayerFsm.Id.BREW`.
- `CraftRules` (pure, `src/rules/craft_rules.gd`), `Craft` (statics on the run, `src/craft/craft.gd`): `known()`, `learn(id)`, `lacking(recipe) -> Dictionary`, `take_inputs(recipe) -> bool`, `finish(recipe, missed: int) -> int`, `use(item_id) -> bool`, `can_use(item_id) -> StringName` (a refusal's text key or empty).
- `Rites` (statics, `src/craft/rites.gd`): `knows(id)`, `begin_refusal(id)`, `complete(id, house, at)`, `botch(id, at)`, `is_house_asleep(place_id) -> bool`.
- Numbers: `content/rules/craft.tres` (`CraftTuning`), `content/rules/rites.tres` (`RiteTuning`).

## 3. Who builds what

| Task | Role | Work |
|---|---|---|
| CR-1 | SYSTEMS | Rules, items, recipes, using them, coatings in a fight, the herbalist's goods, plants to cut, the journal's formulas |
| CR-2 | SYSTEMS | The bench: list, three steps, state, sounds |
| CR-3 | SYSTEMS | Gifts at waking, mandrake, circle, chant, botch, the sleeping house |
| CR-4 | FORGE | Things on the bench and in the hands, the pulled mandrake, the scratched circle, plants, hand poses, woodcut pictures |
| CR-5 | review | Code, look, one played evening |

## 4. The things, by name (CR-4 makes them, CR-1 to CR-3 use them)

Scenes in `scenes/props/craft/`, origin at the foot, +Y up, metres, front to +Z. Named child nodes are moved by code.

| Scene | What | Named nodes |
|---|---|---|
| `mortar.tscn` | Stone mortar, wooden pestle | `Pestle` (origin at its foot, in the bowl), `Grist` (what is ground; its shader takes `fineness` 0..1 and `tint`) |
| `coals_dish.tscn` | Iron dish of coals on three feet | `Coals` (shader `glow` 0..1), `PanSeat` |
| `brew_pan.tscn` | Small copper pan with a long handle | `Handle` (grip frame), `Liquid` (shader `fill`, `simmer` 0..1, `tint`), `Lip` |
| `vial.tscn` | Greenish glass vial with a scratched line, cork beside it | `Liquid` (shader `fill`, `tint`), `Mouth`, `Cork` |
| `paste_pot.tscn` | Small clay pot for paste, linen lid | `Fill` (shader `fill`, `tint`), `Mouth` |
| `recipe_leaf.tscn` | Stained leaf of paper on the bench | |
| `plant_hemlock.tscn`, `plant_yarrow.tscn`, `plant_dew_herb.tscn` | A stand of each, about 0.4 to 1.1 m | `Whole`, `Cut` (what is left after cutting) |
| `mandrake_root.tscn` | The pulled root, a small crooked man with earth on it, 0.28 m | `Grip` |
| `corpse_candle.tscn` | The corpse-tallow candle that stands on the circle, yellow grey, 0.2 m | `Wick` |
| `rite_circle.tscn` | Ring of 1.5 m radius scratched into mud with two inner marks 0.36 m from its middle | `Ring` (shader `drawn` 0..1), `Seat1`, `Seat2` |
| `wax_cake.tscn`, `honeycomb.tscn`, `ring_stick.tscn`, `candle_spill.tscn` | What the hands bring: beeswax, honey in its comb, the stick that scratches the ring, the burning spill that lights the candle | `Grip`, `Tip` (stick, spill) |

Hand poses in the first-person pose table: `pestle`, `pan_handle`, `vial_hold`, `pinch`, `cup_flame`, `dig`, `pull`, `mortar_hold`. Pictures in `assets/ui/icons/`: `ing_beeswax`, `ing_honey`, `ing_yarrow`, `ing_hemlock`, `ing_dew_herb`, `ing_mandrake`, `ing_candle`, `alc_silver_wax`, `alc_hemlock`, `alc_poultice`, `alc_tincture`.
Hemlock, honey and the like are the names on the page; nothing in the texts is a real instruction for making a poison.
