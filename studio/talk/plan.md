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

## Step 6: the confessional, and Mass

A wooden box in the nave: enter, draw the curtain, wait. By day Antonius comes, by night the Unholy, and by day without Antonius a villager who takes the player for the priest. Words:
`content_src/dialogue/box_priest.json`, `box_unholy.json`, `box_guest.json`; `tru_voices` in the four elders' talks; `burnt` in the baker's; `rum_flour`. Numbers in `content/rules/confessional.tres`.

**The box** (`src/world/confessional.gd` `Confessional`, scene `scenes/props/forged/confessional.tscn`): model by a separate job (`confessional.glb`: origin at the middle of the back at floor level, front +Z, the
player's half on the left as seen from the front; parts `Body`, `CurtainOpen`, `CurtainShut`, `ShutterOpen`, `ShutterShut`; markers `Seat` = the player's feet, looking at the lattice along +X, `Speaker` = the
height of a head behind the lattice, `Exit` = where the player stands afterwards). Until the model is there, plain boxes with the same names. It is NOT put into the church in this step: the church is being rebuilt elsewhere.
Its position goes into one constant of a loader hook (as for `BurialDirector` in `PlaceLoader`), switched off until the nave can be entered.

- An `Interactable` in front of it ("Enter the confessional"). Refused in a fight, in Ire, bleeding, or while a talk is open. The player goes into a new state `CONFESS` of `PlayerFsm` (from FREE; to FREE, DIALOGUE, DOWN;
  DIALOGUE may go to CONFESS and back to FREE), stands at `Seat`, may look round, cannot walk. Weapon put away, curtain shut. Interact leaves again.
- Nobody outside sees the player inside; whoever hunts them loses them as behind any wall. A hostile within 4 m, or a hit, throws the player out. Night watch and curfew rules do not change.
- **Who comes** (`ConfessionalRules.who`, pure): Mass hours (8:00 to 9:15): nobody. Day (5:00 to 20:00): the priest if alive and not ousted, else the guest. Night: the Unholy. Each at most once per in-game day
  (night: per night, noon to noon). The priest not while he is fleeing, fighting or bleeding, or within 12 m of the player's last seen crime. The guest only while one of the four is unheard.
- **The wait** in real seconds: priest 12, guest 16, Unholy 25. In the last 4 s steps on stone and the shutter are heard (priest, guest); for the Unholy no steps: 5 s before he speaks one breath, very low. Nobody comes = nothing
  happens, ever, and the game does not say so.
- Then the talk opens with `Speaker` as its speaker. `"box"` at the top of a talk marks it: a Node3D speaks, no body and no reach test, no turning of a villager. `enough`, `shut` and `last` are not for a box talk, `cede`, `trade` and `voice` neither. A
  silence without a node ends the talk without shutting anybody. "Leave..." ends it; after the Unholy the curtain takes 1.5 s longer. A talk that has begun counts as this day's or night's, however it ends. After it the player
  is still in the box and leaves by interact. Sins word no answers here.
- A save inside the box: the player is put at `Exit` on loading, the talk is dropped and counts as had.
- The sign at the Unholy's first line: two dull red points behind the lattice for half a second, and the flames near the box lean to it (`VoiceSign`, made to take a Node3D).

**New conditions:** `{"guilt": kind}` (blood, hand, taken, night or any): a deed of the kind was done and not yet told to the priest. `{"stain": kind}` (blood, hand, taken or any): a rumour about the player of that kind runs, or for blood
an unfound body is evidence. `{"sins": [from, to]}`: the total of the four. `{"brink": true}`. `{"penance": true}`: a Mass is owed. Kinds and their deeds stand in `confessional.tres`: blood = murder, murder_key, murder_child; hand = violence;
taken = theft, trespass, relic_taken, book_taken; night = the rituals, offering, crypt_opened, cave_unsealed, cultist_awakened, miclet_*. A rumour is of the kind of its `from`; `rum_red` is blood; `rum_flour`, `rum_asker` and `rum_bishop` are of none.
**New effects:** `{"confess": kind}` (all of the kind so far is told), `{"grace": true}` (no temptation check starts until the next dawn; a Cede by one's own will stays possible), `{"penance": n}` (Masses owed, the greater of old and new), `{"unburden": kind}`,
`{"by_morning": "flour"|"smith"|"man"}`. `{"rumour": id}` may name one about the player: it starts as if a deed had been seen, not as told by the player.

**Unburden.** At once the sin of the kind rises by one (blood and hand: Ire, taken: Avarice; through `Soul`, as a sin gained without a Cede's effect). At the next dawn the heaviest rumour of the kind is gone, and with it the name if it was that
rumour's. For blood without a rumour, one unfound body is no evidence any more.

**By morning.** At the next dawn, once: *flour*: `flour_burned` until the dawn after (the baker says `burnt`, sells and tells nothing), `rum_flour` starts, Standing -0.25. *smith*: `deed_theft` against him, seen by one, `robbed_blacksmith`, 6 pennies in the
player's purse. *man*: one grown man without a role, chosen by the stream `confession`, who is alive and neither of the watch nor the father of a child in the village, dies as killed by the player and seen by one (`Game.kill_npc`; the
body is not laid out, the burial is the next morning's as always). Each sets `lie_came_true`. Nobody of the key cast can die of it, and never anybody under 17.

**Never lowered:** no sin falls by anything here (GD 4).

**The letter.** `priest_letter_sooner` and what was confessed are only kept: the letter to Trento is not built yet (M5). Whoever builds it reads them (reference 18).

**Mass** (`src/social/mass.gd`): villagers hear it in the yard, 8:00 to 9:00. The player attends by being within 14 m of `plc_church_door` in the yard, or in the nave, for at least 80 % of the time, there at the end, with no trait exposed and nobody hurt by
them. At 9:00 it books `deed_mass`, seen by those who are there. No priest, no Mass. Clock jumps count as absence. A Mass heard takes one off the penance; the last one gives Standing +0.10. Nothing is shown but what the deed shows anyway.

**Tests:** who comes at which hour, and once; each condition and effect; the walk through all lines of the three talks without a dead end; no child and no key cast by `man`; grace over a dawn; unburden with the name; the three mornings;
Mass whole, half, late, and with a jump of the clock; penance; save and load inside the box, in the wait and with a morning still to come; `tru_voices` spoken to each of the four elders.

## Step 7: the Regola

GD 6, "The stranger's four days". On the character's fourth day the bell calls the village to the square at Sext; three to five speak about the player, only from what happened; the player may answer one; hands go up. Words:
`content_src/regola.json` (the coordinator's; report a line that breaks a check, don't change it). Numbers in `content/rules/regola.tres`.

**When.** Day 4 of the character (day of arrival evening = 0, the first morning is day 1; use what `Clock.day()` and the run already have, an heir counts from their own arrival), at Sext. Once per run. **Not held** (`none` is said by
small talk instead that afternoon) after a murder seen in this run, while the watch musters or a fight is on in the village, in the pillory, at Shadow 4 or more, or in the slice. If the clock is set past it, it was not held and no `none` is said.
- The evening before (from Vespers, or whenever they talk after it) the innkeeper says `eve` before anything else, once; if he is dead or was never met, any grown villager does as `first` small talk. If nobody could say it, it is held all the same.

**Who comes.** Every grown villager and the children who are awake, not dead, fleeing, on gate watch, away, bleeding or Obsessed-hiding. For that hour their day has one more leg to the square, so that ways, doors, bodies and the light bodies work as on
any day (`ScheduleRules.Leg`, `VillageDirector`); it is not a teleport. **No new place that needs the routes baked again, and neither `author_village.gd` nor `poi_church` nor the baked routes may be changed** (another thread rebuilds the church and the houses): use a place of the
square that every day already reaches, and set the standing spots at runtime: a half ring round the caller, 2 to 3 rows, faces to whoever speaks, nobody in a wall, a stall or the well. Work stops for it; afterwards everybody goes on with their day.

**How it runs** (`src/social/regola.gd` `Regola`, Node under GameMain; pure rules in `src/rules/regola_rules.gd`):
1. The bell. It begins when the caller and at least 12 stand there, or 60 s of real time after the bell; whoever is late comes in quietly.
2. `open` by the caller (first of `callers` who is alive and there).
3. Three to five statements. `RegolaRules.pick(statements, facts, present)`: those whose conditions hold and whose speaker is there; one per person and class; the heavier first; both sides at least once when both have one, the rest by weight; a class (`man`,
   `woman`, `old`) is cast with one grown villager without a role, by the stream `regola`. The order on the square: the lightest first, the heaviest last. Three when nothing above weight 30 holds, else up to five.
4. After a statement with an `answer`, or any statement of a grown speaker (without `answer`: `line` and answers fall away and only the common ones stand), the prompt "[E] Answer" stands for 5 s while the player is within 10 m of the speaker and looks towards them.
   Taking it opens the exchange: the ordinary talk view with the speaker's name, the `line` (or the statement again), then the rows `true`, `deny`, "Say nothing..." and "Leave...", Pride or Lust offered as a Cede (`cede`; Lust only where `lust_target_allowed`), and the player's own mouth
   (`as`: from level 3 the highest sin words one row, here the `deny` row, or a row of its own when there is no `answer`). One answer in the whole assembly; after it no more prompt. `standing` goes through `Soul.add_standing` in hundredths. A Cede costs what it costs anywhere and turns this
   speaker's hand to "for". Silence says `silence` and counts as nothing. It is kept in `RunState.said` like any answer (npc = the speaker, node = the statement's id).
   Build it as a `DialogueDef` made from the JSON by the builder where that is plain (a talk marked `"assembly"`), not as a second talk system.
5. `hands`, then hands go up: Status 0 or better is consent, below is refusal (GD). The number of hands follows Status (2: nearly all, 1: most, 0: a little over half, -1: a few, -2: none), those who spoke by what they said. A raised arm needs a pose: use a clip that is in the
   library or in the game if there is one that reads as a raised hand; if there is none, raise the arm by bones at runtime (as other poses do) and say so.
6. `consent` or `refusal` by the caller. Flags `regola_guest` or `regola_stranger`. Then the people go back.
- Lines are subtitles over the plate like small talk, shown whatever the subtitles setting says, long enough to read (0.06 s a letter, at least 2.5 s), 0.8 s between them. `during.murmur` now and then from the rows. Nothing else talks over it: greetings and small talk pause on the square.
- **The player** may stand there, listen from afar, or stay away. Beyond 20 m the lines are not shown. Away the whole time: it is held by the rules alone (same pick, no answer), `during.gone` replaces nothing but is said once in greeting afterwards, and the flag is set.
- **Broken off** by a fight, a hit, a murder or a corpse found near: everybody does what they do today; no flag, not held again, `none` that afternoon.
- **After it** `afterwards.guest` or `stranger` join the small talk and greetings of those classes for the rest of the run (as lines with a condition on the flag, weight as other conditioned lines); `why` answers once when a refused player speaks to them. **Only words change**: rooms, prices, Status and the Shadow do
  not, and nobody is driven out.
- In every place that shows the player as "the stranger" or "the guest" by name today, nothing changes in this step.

**New condition** `{"seen_deed": id}`: done in this run with at least one witness. If the run doesn't keep that yet, keep it (`RunState`, left out of the save while empty). `{"known_as": "any"}`: the village has a name for the player. Both work in every `if`.

**Save and load.** Loading in the middle: it is taken up at the statement it was at, or, when that is not plain, counts as held by the rules alone. Old saves load.

**Children** stand there and say nothing during it. None is ever a speaker, nor asked, nor ceded to.

**Tests:** the day and the hour, the reasons for not holding it, the evening before with and without the innkeeper; `pick` (one per person, both sides, order, three to five, nothing said that did not happen: a fresh run brings only `folk_law`, `folk_empty`, `folk_hands` and what a met person says); every statement reachable in some world;
answers with and without `answer`, each sin's wording, the Cede, one answer only, silence; Standing changed by an answer can turn the vote; hands by Status; away; broken off; save and load; only words change; no child speaks; and one run in the real village: people arrive by their own ways, stand clear of each other and go back to work.
