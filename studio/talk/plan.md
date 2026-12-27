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
  Clock is left as it is. Speakers are any Node3D. The owner of the dream opens and closes it.
