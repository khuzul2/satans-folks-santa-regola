# Talking to people (M3-01, M3-02): plan and contract

Rules: game-design.md 2 (25% clock), 4 (Cede), 12.3; architecture.md 5, 9, 10. The writing is approved separately by the human.

## Authoring

`content_src/dialogue/<npc>.json` is the only file a writer edits, words included. `tools/validate/build_dialogue.tscn`
writes `content/dialogue/dlg_<npc>.tres` and `content_src/text/dialogue.csv` (all files together). A test fails when the
built files differ from the JSON.

```json
{
  "id": "dlg_innkeeper", "npc": "npc_innkeeper", "start": "in",
  "nodes": [
    {"id": "in", "fork": [
      {"to": "again", "if": [{"flag": "met_innkeeper"}]},
      {"to": "first"}]},
    {"id": "first", "say": "You were up in the night.", "do": [{"flag": "met_innkeeper"}], "choices": [
      {"say": "Whose bed is that?", "to": "refuses", "if": [{"flag": "dream_met_mestema"}]},
      {"say": "Good day."}]},
    {"id": "refuses", "say": "A guest's.", "choices": [
      {"cede": "pride", "whisper": "Make him.", "say": "Look at me when you lie.", "to": "breaks"},
      {"say": "As you like.", "to": "first"}]},
    {"id": "breaks", "say": "My brother's.", "to": "breaks_2"},
    {"id": "breaks_2", "say": "I made the bed that evening."}
  ]
}
```

- `name` at the top (optional): the text key of the speaker's name in this talk (`DialogueDef.name_key`), else the actor's.
  Mestema is "Mestema" in the dream and "Madman" by day.
- A node with `say` is a line of the person. Without `choices` it goes on to `to`, or ends the talk.
- A node with `fork` says nothing: the first branch whose conditions hold is taken; the last branch has none (checked). In the
  `.tres` a fork is a node with an empty `text_key`, its branches are choices with an empty `text_key`.
- A choice without `to` ends the talk. Choices whose conditions fail are not shown. A node with choices always has one without
  conditions and without `cede` (checked), so nobody is stuck. At most four plain choices can be on screen (checked).
- `cede` marks the choice that a sin forces: it is never in the list. It is the red prompt (hold Q), with `whisper` as Satan's
  line. At most one per node. `DialogueChoice` gets `whisper_key: StringName`.
- Text keys are made by the builder from the talk's id: `DLG_<ID>_<NODE>`, `..._C<n>`, `..._W<n>`. Never two files with one key.
- `dream: true` at the top: a talk in the dream village (below).

- Nobody under 17 tempts or is tempted with, whatever the sin (`CedeRules.talk_target_allowed`, checked by the validator and
  again when the line is shown). Children get talks of their own or none; they never fall back to grown people's lines.

Conditions (`if`, all must hold; `"not": true` negates): `flag`(+`min`), `item`(+`count`), `status`:[min,max], `shadow`:[min,max],
`truth`(+`spoken`), and new ones: `pennies` (at least), `blood` (at least, 0 to 1), `hours`:[from,to] (may cross midnight),
`npc_dead`, `obsessed` (stage at least, of the speaker), `deed` (id, committed at least once in this run).
Effects (`do`, on a node or a choice): `flag`(+`value`), `item`(+`count`), `standing`, `deed`(+`subject`), and new ones: `pennies`,
`find_truth`, `speak_truth` (to the speaker).

## Code

| File | What |
|---|---|
| `src/contracts/cond_*.gd`, `eff_*.gd` | the new typed resources, exports only |
| `src/social/talk_facts.gd` `TalkFacts` | a value copy of what conditions may ask; `static func gather(npc_id) -> TalkFacts` reads Game, Soul and Clock |
| `src/rules/dialogue_rules.gd` `DialogueRules` | pure: `holds(cond, facts)`, `all_hold(conds, facts)`, `resolve(def, node_id, facts) -> DialogueNode` (follows forks, stops a loop), `visible_choices(node, facts) -> Array[DialogueChoice]` (no cede), `cede_choice(node, facts) -> DialogueChoice` or null |
| `src/social/talk.gd` `Talk` (RefCounted) | one conversation without a scene: the interface below |
| `src/social/talk_service.gd` `TalkService` (Node) | opens and closes talks in the game; `static func current() -> TalkService` |
| `src/social/talk_spot.gd` `TalkSpot` | the Interactable on a villager's body |
| `src/social/talk_tuning.gd`, `content/rules/talk.tres` | numbers: reach to end a talk 3.5 m, cede hold 0.4 s, turn of the head 0.5 s, walking 1.6 m/s |
| `src/ui/dialogue_view.gd` `DialogueView` | the picture, in `scenes/ui/hud.tscn` |

```gdscript
class_name Talk extends RefCounted
signal line_shown(line: TalkLine)          # a new line of the person, with its choices
signal closed(reason: StringName)          # &"end", &"left", &"harm", &"surrender", &"forced"
var line: TalkLine                         # what is on screen now; null when closed
var selected: int                          # the highlighted choice
func begin(at_node: StringName = &"") -> void   # &"" = start; a node id = resume: its effects are not applied again
func select(step: int) -> void             # wheel: wraps round
func confirm() -> void                     # takes the highlighted choice, or goes on when there are none
func choose(index: int) -> void
func cede() -> CedeResult                  # the hold is complete
func close(reason: StringName) -> void     # from outside, at any moment, twice is harmless
func is_open() -> bool

class_name TalkLine extends RefCounted
var npc_id: StringName
var name_key: StringName
var text_key: StringName
var choice_keys: Array[StringName]         # empty = press to go on
var cede_sin: int = -1                     # -1 = no temptation here
var whisper_key: StringName

class_name TalkService extends Node
signal opened(talk: Talk)
signal ended(npc_id: StringName, reason: StringName)
var talk: Talk                             # null when nobody talks
func can_open(npc_id: StringName) -> bool
func open(dialogue_id: StringName, speaker: Node3D) -> Talk     # null = refused
func close(reason: StringName = &"forced") -> void
func cede_fraction() -> float              # 0 to 1, for the prompt's bar
```

## Rules of the service

- Lives under `GameMain`, never under the streamed world, so that it runs while the world stands still.
- Open: `Bus.dialogue_started`, `Clock.set_dialogue(true)`, player state `DIALOGUE`, a drawn weapon is put away (refuse if it
  cannot), the player's look eases to the speaker's face once, then is free. Close, for whatever reason, undoes all of it in one
  place and emits `Bus.dialogue_ended`.
- The player may walk slowly; further than the reach from the speaker ends it (`left`). It also ends when the player is wounded, the
  speaker is hurt, dies, flees or is provoked, somebody attacks (`harm`), the run ends, the yard opens or the valley is freed (`forced`).
- Input only through `PlayerCommand` in the DIALOGUE state: wheel or pad up/down selects, E / X / attack confirms, 1 to 4 choose, holding
  the cede key for the hold time cedes. No weapon switch, bandage, light change or attack leaks through; the press that opens a
  talk does not also confirm its first line.
- The temptation goes through `Soul.offer_cede` (situation DIALOGUE, target the speaker, choice_id) and `Soul.cede`, so that the prompt is the
  known red plate. The choice is there only when `Soul.can_cede` says NONE. Lust needs an adult with `can_lust` (Soul checks). One
  time windows (`lust_force`, `pride_intimidation`, `avarice_surge`) that this very choice uses up are consumed with it.
- The speaker, a `CombatActor` with a `VillagerBrain`: `routine_paused`, turns to the player, stands; `resume_routine()` afterwards unless provoked.
  The village's own order (doors, seats, bells) must take them up again; somebody asleep, walking through a door, fleeing or alarmed cannot be talked to.
- Saving: `Game.state.dialogue` holds npc_id and node_id while a talk is open; it is written after the node's effects. On load the service
  waits until the speaker has a body near the player and resumes there; if that has not happened after a few seconds it clears the state.
- Dream talk (`dream: true`): no Cede, no deed, Standing or truth effects (the builder refuses them), `Game.state.dialogue` stays empty, the
  Clock is left as it is. Speakers are any Node3D; the look finds the `Head` bone of a speaker with a `skeleton`. The owner of
  the dream opens and closes it (`DreamMestemaTalk`: `dlg_dream_mestema`).

# Trade, theft and the price of sin (M3-10, M3-18, M3-24): contract

Rules: game-design.md 4, 6, 15. Prices and names of goods: GD 15. Two builders work at the same time; the split is at the end.

## Trade inside a talk

A node may be a counter: `{"id": "goods", "say": "Look, then.", "trade": "shop_blacksmith", "poor": "too_dear", "to": "again"}`.

- The line shows the shop's offers (name, count, price as today's price) in place of answers, and a last row that leaves to `to`
  (the text key is common to all shops). Up to eight rows, wheel, pad and 1 to 8 as in a talk. Buying keeps the counter open.
- An offer costing more than the player has leads to the node `poor`, which is an ordinary node. The talk remembers the offer.
- In `poor`, `{"cede": "avarice", "trade": true, ...}` buys the remembered offer at the forced price. It is offered only when the player
  can pay that price. Forced price = `EconomyTuning.avarice_trade_price_factor` (half), or the offer's own `forced_price` (crossbow 10).
  The surge window that this trade uses up is consumed; the cost (theft found at the next discovery bell) is already in `Soul`.
- The pending offer is not saved: after a load in `poor` the talk goes on without the temptation.
- `ShopDef` (`content/shops/shop_*.tres`, built from `content_src/shops.json`): id, npc_id, refuses_at_status (default -2; the inn never), offers.
  `ShopOffer`: item id or weapon id or service, count, price, forced_price (0 = by factor), stock (0 = without end), restock_cycles.
- `PriceRules` (pure): list price x Status factor (GD 6), rounded to whole pennies, at least 1. Factors live in `content/rules/economy.tres`,
  which does not exist yet: create it with all values of GD 15 and let `Game.new_game` read it.
- Stock sold is part of the save (`NpcState` or the run state, with a default for old saves).
- Healing by the herbalist is a service: 6 pennies, 15 s of real time during which the talk holds the player, then Unhurt; leaving early gives back the money.
- Worn goods (hood, gloves) go straight on (`PlayerState.equipped`). Weapons go through `Arsenal.take`.

## Theft

- A thing with an owner (weapon spots marked `theft`, goods on a counter) gets `owner` in its data and the group `&"valuable"`.
- Seen taking it: `deed_theft` at once, as today. Unseen: nothing now; at the next discovery bell (`SoulTuning.discovery_bells`) the owner misses it.
  If somebody saw the player near the place around that time, the deed is committed then with those witnesses; otherwise only the flag
  `robbed_<npc id without npc_>` is set, for lines. An owner who is dead misses nothing. Pending thefts are saved.
- Goods on counters use models that the repo already has. No new models: goods without a model are sold but do not lie there.

## The price of sin in play

- Needle: `Soul` already runs the check (`temptation_*`); it needs its picture, its input and the setting "single timed press".
- Avarice outside talks, 20 s: locks open at once, everything in the group `&"valuable"` within 12 m glows. A Cede prompt for it appears only
  when it would do something: at a locked door or lock, or within 3 m of something valuable (within 12 m it would show in half the village).
- The provocations of GD 4 that are not there yet (Lust near an Obsessed person, Avarice at unguarded valuables, Pride when refused or kneeling).
- Obsessed: gossip once, follows by day at stage 2, comes to the player's door at night at stage 3. Words, looks and standing about only.
  Nobody under 17, ever: `CedeRules.lust_target_allowed`.
- The humbled and the robbed are heard: a line at the next bell for whoever stands near (text comes with the talk files as `fallout`).
- Status: prices (above), and -2 no trade outside the inn. Doors locked by day at -1 and greetings come with step 5.

## Split

- Builder A: "Trade inside a talk" and "Theft"; owns `src/social/talk*.gd`, `dialogue_view.gd`, `weapon_spots.gd`, the builder and checks of content, `game.gd`.
- Builder B: "The price of sin in play"; owns the needle, `src/social/fallout*.gd`, `soul.gd`, settings, locks, villagers' following. Only reads what A owns.
- Architecture.md is changed by each only in the lines about their own classes. Text: A `shop.csv`, B `temptation.csv`.

# Small talk, greetings and worn things (step 5): contract

Rules: game-design.md 6, 12.2, 12.3. `content_src/small_talk.json` is the only file a writer edits; its `_comment` says what the fields mean.

- **Build.** The dialogue builder also writes `content/dialogue/small_talk.tres` (`SmallTalkDef`: typed lines `SmallTalkLine` with who, greet, first,
  conditions, text key) and `content_src/text/small_talk.csv`. Keys `ST_<n>` stand for the words, not for the place in the file: a hash of who and words,
  so that adding a line does not rename the others. Refused: unknown `who`, empty words, two equal lines for the same people, a class that
  has no line without conditions (talk only), effects of any kind. The up-to-date test covers these files too.
- **Condition `weather`** (`CondWeather`, list of names from `Enums.Weather`), for talk files as well; `TalkFacts` gets the weather.
- **`SmallTalkRules`** (pure): `classes_of(def, stage, sex) -> Array[StringName]`, `pick(lines, classes, facts, greet, recent, roll) -> SmallTalkLine`.
  Lines with `first` whose conditions hold go before all others. Among the rest a line with conditions weighs three times one without. Lines said
  lately (the last 12 in the valley, the last one of this person) are left out while there are others. Children only ever get the lines of their own class; nobody under
  17 gets a grown person's line, nobody grown a child's. Infants say nothing.
- **Being spoken to.** Everybody ready to be spoken to (`TalkService.speaker_ready`) who has no talk of their own shows the same prompt. Pressing: they stop
  for a moment, turn the head or body to the player, and say one line through `Bus.line_said`. No talk opens, the clock and the player stay as they are.
  Again after 4 s at the earliest; a new line of the same person takes the place of their old one instead of queueing.
- **Greetings.** Somebody within 3 m, awake, calm, who sees the player and whom the player walks past, says a greeting: each person at most once
  per 6 game hours, the village at most one per 25 s, never in a fight, in a talk, at Mass, indoors in church, or while something else is being said.
- `SpeechLine` never builds up a queue of small talk: at most one waiting greeting or line; fallout lines keep their queue.
- `TalkService.dialogue_for` looks up a table built once per content load, not all definitions each time.
- **Worn things.** The character page gets rows for what is worn (hood, gloves): press to take off, press to put on. Taken off it lies in `PlayerState.items`; the shop
  puts bought things straight on as before. Old saves load. The mark that a thing hides shows when it is off, and a hood indoors no longer draws looks once it is off.
- Doors by day at Status -1 already exist (`VillageWatch`): only a test that they do, if there is none.
- Numbers in `content/rules/small_talk.tres`. Files: `src/social/small_talk.gd` (Node under GameMain), `src/rules/small_talk_rules.gd`, `src/contracts/small_talk_*.gd`.

# Dialogue that matters, step 1 (silence, leaving, last words, memory): contract

Order of the whole round and what the human picked: `studio/talk/reference.md`. A writer still edits only `content_src/dialogue/<npc>.json`.

## "Say nothing..." and "Leave..."

- Every line that has answers ends its list with two standing rows, always in this order: "Say nothing..." and "Leave...". Not at
  counters, not while being healed, not on lines that only go on. Keys `TALK_SILENCE`, `TALK_LEAVE`
  in a text file of their own. They are no `DialogueChoice`: `TalkLine` marks them (`standing: int`, how many rows at the end), so that `choose`,
  the wheel, the number keys and the view treat them as rows. A fresh line never has them highlighted when there is any other answer.
- The view sets them apart by a slightly larger gap above them, nothing else. No hint of what silence will do.
- "Leave..." closes the talk at once (`left`), with no words and no cost.
- "Say nothing...": first a pause, `TalkTuning.silence_s` (1.6 s), the same whatever comes. The line stays, the answers are dimmed, no input counts, no temptation
  is offered. Then: the node's `silence` (a node id: it is gone to like any other, forks and effects included), or, when it has none, the person has
  had enough: the talk's `enough` line is shown as a last line (press to go on), then the talk ends with reason `enough`.
- Having had enough, they do not talk to the player until the next bell (`NpcState.shut_until`, absolute in-game hours, -1 = open, saved, old saves load). The prompt
  stays; pressing it says the talk's `shut` words through `Bus.line_said`, 4 s apart at the earliest. Shops and healing are part of the talk and shut with it.
- JSON: top level `"enough": "words"`, `"shut": "words"` (both needed in a waking talk), node `"silence": "node id"`, and node
  `"answers_of": "node id"` = the same answers as that node (same text keys, conditions, effects), instead of `choices`; its own `silence` still counts.
- Checks: a waking talk needs no plain answer without conditions any more where a line has at least one answer (the standing rows are the way out). In a dream
  every line with answers has a `silence`, because nobody is shut out there. At most four plain answers as before. `silence` targets exist and count as reachable. The way-out check knows the standing rows.
- Save in the middle of the pause: the talk resumes on the same line, nothing has happened.

## Last words

- JSON top level `"last": [{"say": "...", "if": [...]}, ..., {"say": "..."}]`: the first whose conditions hold; the last has none (checked). Keys `DLG_<ID>_LAST_<n>`.
  `DialogueDef.last: Array[DialogueChoice]` (text and conditions only). Never in a dream talk.
- Said when the person dies with a body in the world, the player within `TalkTuning.last_words_m` (8 m) and conscious, and the head still on and whole (an exact cut or smash
  of the head leaves nobody to speak). Once per person. 0.6 s after the death. Whoever killed them. No words for deaths nobody is near.
- New condition `by_hand` (`CondByHand`, `"if": [{"by_hand": true}]`): the player killed them. `TalkFacts.by_hand`, false outside last words.
- They go out on `Bus.line_said`. `SpeechLine` shows last words and `shut` words whatever the subtitles setting says (there is no voice) and at once, like small talk.

## What was said

- `RunState.said: Array[Dictionary]`, one entry per answer given in a waking talk (plain, forced by a sin, silence; not counters, not leaving):
  `{"npc", "node", "key", "left": [keys of the other plain answers that were on screen], "at": absolute hours}`. The newest 300 stay. Saved; old saves load.
- Nothing reads it yet. The Regola and Vigilio's table will. `Talk` writes it before the answer's effects are applied.

Files: `src/social/talk.gd`, `talk_line.gd`, `talk_service.gd`, `talk_spot.gd`, `talk_tuning.gd`, new `src/social/last_words.gd` (Node under GameMain), contracts, `dialogue_view.gd`,
`speech_line.gd`, `tools/validate/dialogue_build.gd`, `content_check.gd`.

# Dialogue that matters, step 2 (the sin words an answer; Satan as company): contract

What was picked and why: `reference.md`, 12 and 13. Words are written by somebody else; the builder and its tests must not depend on them.

## The sin words an answer

- JSON on a plain answer: `"as": {"pride": "words", "ire": ..., "lust": ..., "avarice": ...}` (any of the four) and, if wanted, `"as_to": {"pride": "node id", ...}` for where that wording leads instead of `to`
  (only for sins that `as` has). Effects of the answer stay the same. `DialogueChoice.by_sin: Dictionary[int, StringName]` (text keys, `..._C<n>_PRIDE`), `by_sin_next: Dictionary[int, StringName]`.
- The sin is the run's highest one, from level 3 (`TalkTuning.own_mouth_level`); a tie goes to the one ceded last. None below that. `TalkFacts` gets the sins and `last_ceded`; `DialogueRules.speaking_sin(facts)` is pure.
- At most one answer per line is worded so: the first visible one that has words for this sin. The decent answers around it stay. It looks like any other answer: no mark, no colour.
- Lust's wording only where `CedeRules.talk_target_allowed` and the speaker `can_lust`; else the answer stays as it is. Never in a dream (builder refuses it).
- `RunState.said` records the key that was on screen.

## Satan's budget

- At most 3 times a day in all (`VoiceTuning.per_day`), at most one of them in the ear. No two within 60 s of real time. `RunState.voice_day`, `voice_count`, `voice_ear` (bool), `voice_said: Array[StringName]` (each sentence once per run); saved,
  left out while empty. The red prompt's whisper is not part of it and goes first.
- `src/social/satan_voice.gd` `SatanVoice` (Node under GameMain) owns the budget and the sign; the rules are pure in `src/rules/voice_rules.gd`. Numbers in `content/rules/voice.tres`.

## In the ear and from memory

- JSON on a node with words, in a waking talk: `"voice": [{"kind": "ear"|"memory", "say": "...", "if": [...]}]`. When the line is shown, without a temptation on it, the first entry whose conditions hold, that was not said yet and that the budget allows
  is shown where the whisper stands, in the same italic, as long as that line is on screen. It asks for nothing and holds nothing up. Keys `..._V<n>`. A resumed or re-shown line shows the same one again without paying twice.
- `TalkLine.whisper_key` with `cede_sin` -1 is this voice. The view shows it without the red prompt.
- New condition `said`: `{"said": "<talk file>/<node>/<answer>"}`; answer = its number from 1 in the JSON, `cede`, or `silence`. The builder turns it into `CondSaid` (npc_id, node_id, text key, empty = any) and refuses what does not exist. It holds when
  `RunState.said` has it (any wording of that answer by a sin counts). `{"unsaid": "..."}` holds when that answer was on screen and passed over at least once and never given. Both work in every `if`, small talk included.

## Through a mouth

- `content_src/voice.json`: `{"lines": [{"who": [classes as in small talk], "if": [...], "before": "...", "say": "...", "after": "..."}]}` -> `content/dialogue/voice.tres`, `content_src/text/voice.csv`, by the same builder, with the same class rules
  (children only their own, nobody grown a child's). Refused: `cede`, effects, a missing part.
- From Shadow 4 (`VoiceTuning.mouth_shadow`), when somebody is spoken to for small talk and the budget allows, with a chance of 1 in 4 (Rng stream), one of these takes the small talk's place. Never a greeting, a talk, a fight or the dream.
- Three subtitles one after the other under the speaker's name: before 1.6 s, his sentence 2.8 s, after 2.2 s, no gap; they stand whatever the subtitles setting is, and nothing cuts in between them except last words. Pressing again within 30 s gives
  `before` and `after` alone: they do not know it happened.
- **The sign, during his sentence only:** (1) the speaker's pupils give back a dull red light: up in 0.1 s, held, gone after 0.5 s in all; two small points on the eyes, on the real eye positions of the body at hand (film bodies, children, old bodies alike), hidden when the
  face looks away, no light cast, no bloom flare; dull, like an animal's eyes before a lantern. (2) every candle, lamp flame and the player's own flame within 8 m of the speaker leans towards the speaker, for as long as the sentence stands, easing in and out over 0.4 s, whatever the
  draught does. The speaker's name stays and no sound changes.
- In a waking talk's voice (ear, memory) there is no sign: nobody else hears it.
- Children through whom he speaks are never offered anything, never tempt, and nothing here is of Lust. The person is not harmed and nothing of theirs changes.

Files: talk*.gd, dialogue_rules.gd, dialogue_build.gd, content_check.gd, dialogue_view.gd, speech_line.gd, small_talk.gd, new satan_voice.gd, voice_rules.gd, voice_sign (eyes), `living_flames.gd` and the held flame for the lean.

## Step 3: full talks for six more people, and speaking a Truth

The words are written: `content_src/dialogue/{priest,sacristan,baker,hunter,captain,carter}.json`, new nodes in the four older talks, one line of the madman's in `small_talk.json`. Words are the
coordinator's; code does not change them (report a line that breaks a check instead).

1. **`{"truth": "any"}`**: true while at least one Truth is found and not yet spoken in this run. With `"not"` as usual; `"spoken"` beside `any` is an error. `CondTruth.truth_id == &"any"` or a field
   of its own, whichever is plainer; content check included. The row "There is something you should hear." uses it; the node `hear` is a fork to the first unspoken Truth, and its lines carry `speak_truth`.
   A Truth without a line in a person's `hear` must not lead to a wrong line: the last branch of each `hear` has no condition today and so needs one Truth of the four to be the only one left. When the build
   sees a `speak_truth` fork whose last branch has no condition, it is accepted as long as `any` counts only the Truths that this person's talk can speak. So: `any` = found, unspoken, **and spoken somewhere in
   this talk** (the build writes the list of ids into the condition).
   In talks that speak none (Lucinda, `say_it`) `any` counts all found, unspoken Truths.
2. **`tru_letters`** (GD 12.1, T5): `content/truths/tru_letters.tres`, witness `npc_hunter`, second source the Baron's desk (an id that exists, or the manor's place id), journal text in `core.csv`:
   "The hunter found a letter from the Baron to the priest. The priest answered it. He knew what was being done, and he said the Mass on Sunday."
3. The six people get their talk like the four: E opens it, small talk no longer answers for them, their greetings stay. Who sleeps, works out of the village (Sven's trip south) or is on watch behaves as the
   four do. Their first-lines about blood and Standing -2 in `small_talk.json` that a talk now replaces may stay unused; say which are.
4. `aftermath`/`fallout` works for them as for the four. Last words too.
5. Tests: a walk through every line of all ten talks (no dead end, no wrong Truth), speaking each of the four Truths to each of the four elders books `deed_truth` once, the row disappears when nothing is left
   to say, the flags `heard_of_silver`, `heard_of_the_altar`, `heard_to_speak` can be had both ways (first person alive, first person dead).

## Step 5: rumours and the name

One system for all three kinds. Words: `content_src/rumours.json` and new nodes in `baker`, `blacksmith`, `innkeeper`, `herbalist`, `sacristan`. Numbers in `content/rules/rumours.tres`.

**State** (`RunState`, left out of the save while empty): `rumours`: id -> {`stage` 0 to 2, `at` (absolute hours of the last move), `told_by_player`, `heard` (last stage the player heard, -1 = none), `traced`};
`known_as` (rumour id or empty); `rumour_told_day` (the day the player last told one).

**Start.** A `Bus.deed_committed` with at least one witness and a deed in a rumour's `from` starts it at stage 0. Already running: `at` is renewed, the stage stays. `{"rumour": id}` as an effect starts it as
told by the player and writes `rumour_told_day`. Deeds without witnesses start nothing; for `deed_truth` the elder is the witness.

**Moving on.** At each bell but Midnight every rumour that has stood for at least 2 hours goes up one stage, to 2 at most. At stage 2 it runs for 48 more hours, then it is gone (a name stays, below).
`{"end_rumour": id}` ends it at once. A bell jumped over by setting the clock moves nothing.

**Heard.** In small talk (not in greetings), when a rumour runs and the person is `folk` (or `youth`), one press in two gives the line of a running rumour's stage in place of the usual line: first one whose
present stage the player has not heard, else any at random (stream `rumour`). `first` lines, `shut`, Satan's voice and nobody-to-talk rules come before it. Nobody tells a rumour about the player to
their face twice at the same stage. Children and infants tell none; the watch tells none. A rumour about a dead person is over.

**The name.** At `Bus.day_started` the running rumour about the player with the greatest `weight` x (stage + 1), stage 2 only, becomes `known_as`; a tie keeps the name there is. A name stays until another takes
it. While there is one, `folk` greet with one of its `greets` two times in three, whatever their Standing line would be; the usual greetings remain for the rest. The name is a text key
(`RUM_..._NAME`), shown on the character page under the player's heading as "The village calls you: %s", for later use by the watch and the Regola.

**Traced.** 6 hours after a rumour told by the player reaches stage 2 it is `traced`, if the baker lives. Then the victim's talk opens with `traced` once (flag `answered_for_...`). When the player passes the victim
before that, they get no greeting.

**What it does to the victim** while the rumour runs at stage 1 or 2: a shopkeeper's prices are 20 % lower (`rumour_price` 0.8; nobody buys, so they give way). The sacristan sells nothing; for him nothing.

**New in the talk format:** conditions `{"rumour": id}` (running), with `"traced": true`; `{"known_as": id}`; `{"may_tell_rumour": true}` (none told today). Effects `{"rumour": id}`, `{"end_rumour": id}`.
Not in dream talks. The build checks that ids exist, that every rumour has three `tells`, that one about the player has `name`, `greets`, `from` and `weight`, and one about a person has `ask`, `baker`, `about`.

**Tests:** start with and without witness, the bells, end, dead victim, name with a tie, budget of one told a day, traced and answered, save and load, prices, the walk through all lines of the ten talks (new
worlds: `traced`, `news`), the text on the character page.
