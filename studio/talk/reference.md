# Dialogue: the full reference

How talking works in the game and what each mechanic does exactly. Read this before any work on dialogue, and keep it true: whoever changes a mechanic changes its
entry here in the same commit. The contracts the code was built from are in `plan.md` beside this file; the game's rules are in game-design.md (GD).

**State:** each entry says **built** or **planned**. Planned entries hold what the human picked on 2026-12-27; numbers in them are proposals until built.

| # | Mechanic | State | Step |
|---|---|---|---|
| 1 | Talks: lines, answers, forks | built | |
| 2 | Conditions and effects | built | |
| 3 | "Say nothing..." and "Leave..." | built | 1 |
| 4 | Temptation in a talk (Cede) | built | |
| 5 | Counters, trade, healing | built | |
| 6 | Aftermath: humbled, robbed, Obsessed | built | |
| 7 | Small talk and greetings | built | |
| 8 | Talks of the dream | built | |
| 9 | Last words | built | 1 |
| 10 | What must survive a death | built, but for the books of the dead | 1, 3 |
| 11 | What was said (memory) | built, read by nothing yet | 1 |
| 12 | Your own mouth: the sin words an answer | built | 2 |
| 13 | Satan as company | built | 2 |
| 14 | Full talks for six more people, and speaking a Truth | built | 3 |
| 15 | Lies: two stories that don't fit | built | 4 |
| 16 | Carried words, and things on the counter | built | 4 |
| 17 | Rumours and the village's name for you | built | 5 |
| 18 | The confessional | built | 6 |
| 19 | The Regola | built | 7 |
| 20 | Vigilio's table | planned | 8 |

## Who can be spoken to

- Press the interact key at a person within 3.5 m (`TalkTuning.reach_m`). `TalkSpot` sits on every villager's body.
- **People with a talk of their own** (`TalkService.dialogue_for`): Brucius the innkeeper, Odorico the blacksmith, Lucinda the housekeeper, Fringilla the herbalist, Antonius the priest, Timonio the sacristan, Adelperio the baker, Romedio the hunter,
  Gandolfo the captain, Sven the carter. Pressing opens it.
- **Everybody else** answers with one line of small talk (7). Infants say nothing.
- Nobody talks who is asleep, on the way through a door, fleeing, cowering, provoked, bleeding, hostile, in a fight or alarmed (`speaker_ready`). The player cannot while in a fight, in Ire,
  climbing or dead. A drawn weapon is put away.
- **Shut:** somebody who has had enough (3) only says their `shut` words until the next bell.

## 1. Talks: lines, answers, forks

- A talk is a graph of nodes. A node with words is a line of the person. It has answers, or goes on by a press, or ends the talk. A node without words is a fork: the first branch whose
  conditions hold is taken, unseen.
- At most four plain answers on a line. Answers whose conditions fail are not shown.
- While a talk is open the clock runs at a quarter of its speed (GD 2), the player may walk slowly, and temptation checks wait.
- **Input:** wheel, up and down or the pad choose; interact or attack confirms; the number keys answer directly; holding the Cede key 0.4 s gives in.
- **It ends** with a reason: `end` (the words are over), `left` (the player leaves or walks off further than 3.5 m), `enough` (3), `harm` (somebody is hurt or attacks), `surrender`, `forced` (the
  run ends, the speaker is called away).
- **Saves:** person and line are saved. After a load the talk resumes on the same line, and what the line does is not done twice.
- **Words** are read, and spoken where there is a recording ("Voices", before the planned things). Short sentences, concrete nouns, no modern idiom, no mock-archaic, no long speeches.

## 2. Conditions and effects

Conditions (`if`): all must hold; `"not": true` turns one round.

| Key | Holds when |
|---|---|
| `flag` (+`min`) | a story flag of this run is set (or at least `min`) |
| `item` (+`count`) | the player carries it |
| `pennies` | the player has at least this many |
| `status`: [from, to] | Status, -2 to 2 |
| `shadow`: [from, to] | Shadow, 1 to 6 |
| `truth` (+`spoken`) | a Truth is found (or spoken) |
| `truth`: `any` | at least one found Truth is not yet spoken; counts only those this talk speaks, all of them in a talk that speaks none; no `spoken` beside it |
| `blood` | at least this bloody, 0 to 1 |
| `hours`: [from, to] | the hour of the day; may cross midnight |
| `weather` | one of these |
| `npc_dead` | this person is dead |
| `obsessed` | the speaker is Obsessed at least to this stage |
| `rumour` (+`traced`), `known_as`, `may_tell_rumour` | rumours (17); `known_as`: `any` = the village has a name for the player |
| `seen_deed` | the deed was done in this run before at least one witness |
| `deed` | the deed was done at least once in this run |
| `guilt`: kind | a deed of this kind (blood, hand, taken, night, `any`) was done and not yet told to the priest (18) |
| `stain`: kind | a rumour about the player of this kind (blood, hand, taken, `any`) runs, or for blood an unfound victim lies somewhere (18) |
| `sins`: [from, to] | the four sins added up |
| `brink` | one of the sins is at the Brink |
| `penance` | a Mass is owed (18) |
| `by_hand` | the player killed the speaker (last words only) |
| `said`: "file/node/answer" | this answer was given in this run, in any wording (answer = its number from 1, `cede` or `silence`) |
| `unsaid`: the same | it was on screen, passed over, and never given |

Effects (`do`), on a line or an answer: `flag` (+`value`), `item` (+`count`, negative takes), `pennies`, `standing`, `deed` (+`subject`), `find_truth`, `speak_truth` (to the speaker),
`rumour`, `end_rumour` (17), `confess`, `grace`, `penance`, `unburden`, `by_morning` (18; none of the new ones in a dream). Standing is in whole hundredths.

Two keys at the top of a talk: `name` (a text key shown for a speaker who is nobody in the content) and `box` (18).

Flags that talks use: `met_<role>`; `dream_heard_<npc id>` (heard them in the dream), `robbed_<role>`, `innkeeper_told_of_brother`, `asked_innkeeper_bed`, `heard_of_the_chains`.
`speak_truth` is on the `hear` lines of the four elders (14).

## 3. "Say nothing..." and "Leave..."

- Both stand under the answers of **every** line that has answers, always last and in this order. Not at counters, not while being healed, not on lines that only go on.
- **Leave** ends the talk at once. It costs nothing.
- **Say nothing** is followed by a pause of 1.6 s, always the same, in which nothing can be done. Then one of three things happens, and the game never hints which:
  1. They can't bear it and say more.
  2. They say something about the silence and the same answers stand there again (`answers_of`).
  3. The line has no `silence`: they have had enough. They say their `enough` words, the talk ends, and they are shut until the next bell. Trade and healing are shut with them.
- Silence can be chained: the next line may have a silence of its own.
- **Character:** Brucius has a bad conscience and talks on. Odorico respects silence when there is nothing to ask and shuts when there is. Lucinda remarks on it. Fringilla reads you by it.
- Having had enough counts as a refusal for Pride: a line that tempted with Pride may set off its check afterwards (GD 4).

## 4. Temptation in a talk

- An answer can belong to a sin. It is never in the list: it is the red prompt, with a whisper of Satan's above the plate. At most one per line, only where the person refuses something.
- Holding the Cede key gives the answer, adds +1 to the sin for good, and has its effect. It is offered only when it would do something.
- **Pride** breaks a refusal by intimidation. **Lust** gets one confession, key or favour, and the person becomes Obsessed. **Avarice** forces a sale at half price.
- **Ire** never tempts in a talk (GD 4: it belongs to fights); the build refuses it. It still words answers (12).
- Nobody under 17 tempts or is tempted with, whatever the sin (`CedeRules.talk_target_allowed`), checked in the content and again in play.
- At the Brink the same prompt means Surrender.

## 5. Counters, trade, healing

- A line can be a counter: the shop's goods stand in place of answers, with today's price, and a last row that leaves. Buying keeps it open.
- Price = list price times the factor of Status, whole pennies, at least 1. At Status -2 nobody trades but the inn.
- What is too dear leads to the seller's `poor` line, where Avarice may force it.
- Fringilla's healing costs 6 pennies and holds the player 15 s. Stopping early costs nothing.

## 6. Aftermath

- Whoever was humbled, robbed or used complains aloud at the next bell, if the player is near enough to hear it (`fallout`).
- The Obsessed gossip once, follow by day at stage 2 and come to the inn's door by night at stage 3. Grown people only.

## 7. Small talk and greetings

- One line from who has no talk, 4 s apart. Lines with conditions weigh three times one without; `first` lines go before all others; the last 12 said in the village are left out.
- Greetings: somebody who sees the player walk past within 3 m. Each person once in 6 game hours, the village once in 25 s. Never in a fight, a talk, at Mass or in church. The shut don't greet.
- Children only ever have their own lines, and grown people never get a child's.

## 8. Talks of the dream

- `"dream": true`. No temptation, deed, Standing or Truth, nothing saved. "Say nothing..." and "Leave..." stand under the answers as by day, but nobody can be shut: every line with answers needs a `silence` (`dialogue_dream_silence`). Mestema remarks on the first silence and falls silent for the rest of the visit at the second; no question is lost. What is heard there sets `dream_heard_<npc id>`, which opens answers by day.

## 9. Last words

- Everybody with a talk has a few last sentences (`last`). The first whose conditions hold is said 0.6 s after death, once, whoever killed them.
- Only if the player is within 8 m and conscious, and the head is on and whole. A blunt killing blow to the head leaves no words.
- They show even with subtitles off, because they have no recording yet.
- Rule of writing: they know what stood between the two. The most intimate condition stands first, the one without conditions last.

## 10. What must survive a death

The human's limit: only sentences that are absolutely needed to finish the game are passed on. Everything else dies with the person.

| Sentence | From | If dead | State |
|---|---|---|---|
| The cave's seal hangs on three chains that can be broken | Odorico | Brucius | built (`heard_of_the_chains`) |
| Only silver or fire kills the Baron for good | Odorico | Romedio | built (`heard_of_silver`) |
| An altar lies under the Baron's crypt, and where the way down is | Mestema | Timonio | built (`heard_of_the_altar`); a living Mestema says it in small talk, which sets no flag |
| A Truth does nothing until it is said to an elder | Lucinda | Fringilla | built (`heard_to_speak`) |

If both are dead it should stand in a book or letter in the dead person's house. Not built: the game has nothing to read yet. The seven Truths have second sources of their own (GD 12.1).

## 11. What was said

- `RunState.said`: every answer given in a waking talk, silences and forced answers included, with the plain answers that were on screen and **not** chosen, and when. Newest 300.
- For the Regola (19), Vigilio's table (20) and Satan's memory (13). Text keys are numbered by an answer's place: put new answers at the end of a line's list where possible, or old saves
  quote the wrong sentence. A key without words must be skipped by whoever reads this.

## 12. Your own mouth

Picked: the sin rewrites **one** answer. Not picked: answers taken away, the sin speaking first.

- From level 3 of a sin (`own_mouth_level`) the highest one words an answer; a tie goes to the one ceded last. One answer per line: the first on screen that has words for that sin. It has no mark:
  the player reads it before choosing it. The decent answers around it stay.
- Pride commands, Avarice asks what it costs, Ire threatens, Lust flatters. The game has these four sins only. Lust words answers to all ten of the full talks, as words only (picked): ceding to Lust
  still needs `can_lust`. Nothing of it to anyone under 17.
- People may react: the wording can lead to a line of its own (`as_to`) before the talk goes on. What the answer does stays the same.
- Fringilla remembers whether the player ever said please (`said_please_herbalist`).

## 13. Satan as company

Picked: all three ways, mixed, children included. Three sentences a day at most, one of them in the ear, a minute of real time apart, each once in a run (`content/rules/voice.tres`).

- **In your ear:** something true and private about the person before you. Stands above the plate in his italic while that line is on screen. The look rests a little under the face (`TalkTuning.face_at`), so the face stands above the plate and his sentence; over a very tall plate the sentence goes above the head (`DialogueView._clear_of_face`). Free, asks for nothing.
- **From memory:** the same place; he brings up what the player did elsewhere (`said`).
- **Through a mouth**, from Shadow 4, one press in four on somebody with small talk: a harmless start (1.6 s), his sentence (2.8 s), a harmless end (2.2 s). Pressed again within 30 s, they say only their own two
  halves. Never in a greeting, a full talk, the dream or near a fight.
- **What gives him away**, during his sentence only: the pupils give back a dull red light for half a second, and every candle, lamp and the player's own light within 8 m leans towards the speaker, against the
  draught. Hearths and the forge don't. The speaker's name stays and no sound changes: those two were offered and not picked.
- **Children:** he only knows things through a child. No offer, no temptation, nothing of Lust. Infants never speak.
- Words: `content_src/voice.json`. Say only what is always true, or give it a condition.

## 14. Full talks for six more people, and speaking a Truth

- Antonius, Timonio, Adelperio, Romedio, Gandolfo and Sven talk like the first four (1, 3, 6, 9). Their old lines of small talk are now said in passing, as greetings.
- **Speaking a Truth:** the priest, the smith, the herbalist and the innkeeper offer "There is something you should hear." while a found Truth is unspoken. Each Truth has its own line with each of them and books its deed once.
- The fifth Truth, the Baron's letters (`tru_letters`): Romedio has one; the second source is the manor.
- Lust's wording is heard with all ten; only Lucinda can be ceded to (`can_lust`).

## 15. Lies

Picked: caught by a second story. Not picked: the body or Satan giving a lie away.

Each of the ten tells one lie that matters. Somebody else contradicts it without knowing, which sets a flag `heard_*`; from then on the liar has one more answer waiting. It leads to the same confession as
giving in to a sin, so listening round the village is the second way in, without a sin.

| Who lies | The lie | Who gives it away | Flag |
|---|---|---|---|
| Brucius | the bed is a guest's | Adelperio | `heard_bed_for_nobody` |
| Odorico | he never asks what a chain holds | Adelperio | `heard_three_hammered` |
| Adelperio | foxes | Timonio | `heard_cloth_folded` |
| Lucinda | she can't read | Timonio | `heard_she_reads` |
| Timonio | he only wants to sit down | Lucinda | `heard_robe_warm` |
| Antonius | mice | Lucinda | `heard_page_swept` |
| Fringilla | that question costs too much | Antonius | `heard_of_the_jug` |
| Gandolfo | his men don't go there | Romedio | `heard_of_the_boot` |
| Romedio | there are only stones up there | Sven | `heard_wax_foot` |
| Sven | he doesn't read the letters | Gandolfo | `heard_carter_reads` |

The journal notes both stories of a lie once its flag is set (`content_src/journal.json`, `stories`); the page itself comes with the journal's UI.

## 16. Carried words, and things on the table

Picked: only where it fits, and things as well as words. Not picked: a pocket of three sentences to use anywhere.

- The words are the answers of (15). One of them does harm: who tells Antonius that the page was swept up has told him by whom (`betrayed_housekeeper`), and Lucinda is done with the player.
- "Lay ... on the table..." stands there while the player has the thing (`item`), and who gets it keeps it (`"item"` with `"count": -1`).
- **The Baron's letter** (`itm_baron_letter`, from Romedio once it was read to him): Antonius burns it, Gandolfo pays 12 pennies for it. Either way Romedio's hut is searched and he is done with the player
  (`betrayed_hunter`). The Truth stays found.
- **The folded cloth** (`itm_cloth`, from Adelperio): Fringilla knows whose it was, and keeps it.

## 17. Rumours and the name

Picked: all three, as one system. Words: `content_src/rumours.json` (7 about the player, 4 about a person). Numbers: `content/rules/rumours.tres`.

- **Start.** A deed in a rumour's `from`, seen by at least one witness, starts it at stage 0 (for a spoken Truth the elder is the witness). Done again, it stays at its stage and stands anew.
- **Telling.** The baker offers "Do you want to hear something?" once a day: one of four things about the smith, the innkeeper, the herbalist or the sacristan, if they live.
- **Growth.** At each bell but Midnight a rumour that has stood 2 game hours goes up a stage, to stage 2. There it runs 48 hours more. A clock that is set rings no bell and moves nothing.
- **Heard.** A press of small talk on a grown villager without a talk, or on a youth, gives a rumour one time in two: first one whose stage the player has not heard. One about the player is not told to
  them twice at the same stage. Children under 13 and the watch tell none. A `first` line and Satan's mouth go before it. A rumour about a dead person is over.
- **The name.** At each dawn the heaviest rumour about the player at stage 2 becomes their name (`weight` x (stage + 1); a tie keeps the name). Grown villagers greet with it two times in three
  (a `first` greeting, "Is that blood?", still goes before it). It stands on the character page and stays until another takes it. The watch and the Regola do not use it yet.
- **Traced.** 6 hours after a told rumour reaches stage 2, if the baker lives, the victim knows. They give no greeting, and their talk opens once with `traced`: take it back (ends it, Standing -0.10),
  shrug (-0.25) or say nothing.
- **The victim** of a rumour at stage 1 or 2 who keeps a shop asks 20 % less. The sacristan sells nothing.
- **Mass** books `deed_mass` (18), so "Little Bishop" can start from a deed; the priest can also start it in the box.

In a talk: conditions `{"rumour": id}` (running), with `"traced": true`; `{"known_as": id}` (about the player); `{"may_tell_rumour": true}`. Effects `{"rumour": id}` (the player tells it),
`{"end_rumour": id}`. A `rumour` effect that names one about the player starts it as if a deed had been seen, not as told by the player. Not in dream talks. In `rumours.json` a rumour about the player has `id`, `about: "player"`, `weight`, `from`, `name`, three `tells` and `greets`; one about a person has `id`, `about`
(npc id), `traced`, `ask`, `baker` and three `tells` (`ask` and `baker` repeat the words of the baker's talk, which is what is shown).

State: `RunState.rumours` (id -> `stage`, `at`, `told_by_player`, `heard`, `traced`), `known_as`, `rumour_told_day`; left out of the save while empty.

## 18. The confessional

Words: `content_src/dialogue/box_priest.json`, `box_unholy.json`, `box_guest.json`. Numbers: `content/rules/confessional.tres`. The box stands in the nave at the right-hand wall, seven metres in from the great door (`PlaceLoader.CONFESSIONAL_AT`). Villagers cannot walk in the nave (the navigation mesh ends at the door), so nobody meets the box on their way.
The scene (`scenes/props/forged/confessional.tscn`)
holds the forged model (`confessional_model.tscn`, made by `tools/forge/forge_confessional.py`: `Body`, `CurtainOpen`, `CurtainShut`, `ShutterOpen`, `ShutterShut`, markers `Seat`, `Speaker`, `Exit`) and a small
candle on the sill, which leans to the Unholy like every flame. Pictures: `tools/capture/confessional_shots.tscn` (`--hour=`, `--who=`, `--out=`).

- **In and out.** "Enter the confessional". Refused in a fight, in Ire, bleeding, in a talk or with a hostile within 4 m. State `CONFESS`: the player stays at `Seat`, may look round, cannot walk; weapon, lantern and torch away (`OffHand.put_aside`), curtain shut,
  unseen by anyone outside. Interact leaves. A hit or a hostile within 4 m throws the player out. A save in the box puts the player before it on loading; the talk is gone and counts as had.
- **Who comes** (`ConfessionalRules.who`): 8:00 to 9:15 nobody. 5:00 to 20:00 the priest, or, if he is dead (or `priest_ousted`, which nothing sets yet), a villager. Night: the Unholy. Each once a day (the
  Unholy once a night, noon to noon). The priest not while fleeing, fighting or bleeding, nor within 12 m of the last seen crime of the kinds below, for 24 hours. The villager only while one of four is unheard.
- **The wait:** priest 12 s, villager 16 s (steps and shutter at the end), Unholy 25 s (no steps, one low breath). Nobody due means nothing happens. The priest's voice comes from behind the lattice; his body
  in the village is not moved.
- **The talk** (`"box": "priest"|"unholy"|"guest"`): no body, no reach test; no `enough`, `shut`, `last`, `cede`, `trade`, `voice`; sins word no answers; a silence without a node ends it and shuts nobody.
  After the Unholy the curtain takes 1.5 s longer. At the Unholy's first line two dull red points stand in two neighbouring gaps of the lattice (marker `Eyes`) and the flames near lean to them.
- **Kinds of deeds:** blood = murder, murder of the key cast or a child; hand = violence; taken = theft, trespass, relic, book; night = rituals, offering, crypt, cave, cultists, bargaining with the Baron or waking him.
- **Priest:** `confess` tells all of one kind so far; `grace` stops temptation checks until the next dawn (a Cede by one's own will stays); `penance` is Masses owed, the greater of old and new.
  **Truth 7** (`tru_voices`): he has to have been heard to read (`heard_he_reads`, from his own silences or the Unholy's), then "Why do you stop...", or push the Baron's letter through the lattice
  (under the seal, so Romedio is not betrayed by it as in 16). He confesses (`priest_confessed`); each of the four elders can then be told (14). The second source is the plague cave.
- **Unholy.** `unburden`: the sin rises at once (blood, hand: Ire; taken: Avarice); at dawn the heaviest rumour of the kind is gone, and the name with it if it was that one. Blood without a rumour: the
  oldest unfound victim is evidence no more (and is not laid out again after a load).
  `by_morning`: *flour*: `flour_burned` for a day (the baker only says so), `rum_flour`, Standing -0.25. *smith*: a theft seen by one, `robbed_blacksmith`, 6 pennies. *man*: a grown man of the village
  without a role, by the stream `confession`, dies as killed by the player. Never the key cast, the watch, a child, or a man who is not young and shares a roof with a child (fathers are not recorded).
  Somebody with a body in the world at that moment is left out; if none is left, nothing happens. Each lie that comes true sets `lie_came_true`.
- **No sin is ever lowered** (GD 4).
- **For the letter to Trento** (not built, M5): read the flag `priest_letter_sooner` and `RunState.confessed`.
- **Mass** (`Mass`): 8:00 to 9:00, within 14 m of the church door or in the nave for 80 % of the hour, there at the end, no trait exposed, nobody hurt by the player. Then `deed_mass`, seen by those there;
  one Mass of penance is paid, the last gives Standing +0.10. No priest, no Mass. Jumps of the clock count as absence.
- State in `RunState`: `confessed`, `penance`, `grace_day`, `unburdens`, `lies`, `box_had`, `box_inside`, `crime`, `mass_day`, `mass_heard_h`, `mass_spoiled`; left out of the save while empty.

## 18b. Voices

- `TalkVoice` (`src/audio/talk_voice.gd`, a child of `GameMain`) says aloud: the answer the player gave, then the person's line from where their head is, then Satan, flat and whispering. It listens to
  `TalkService.opened`, `Talk.answered`, `Talk.line_shown` and `Talk.closed`, and to `Bus.line_said` for everything said outside a talk. A talk never waits for it: the next line cuts it short.
- A line shown again (a counter after a sale) is not said again. When the player ends a talk with an answer, that answer is still finished; harm breaks everything off.
- **A recording is found by its words**: `assets/audio/talk/<voice>/<first 12 of the words' md5>.ogg`, voice = the npc's id, `player_man`, `player_woman`, `satan` or, for who has no name, one of their kind (`folk_m_1`). Keys and node ids may change freely. Changed words are
  silent until they are recorded again, never wrong. Words are taken after `tr()`, so another language would need its own recordings.
- **After changing words of a talk**: `python tools/audio/make_talk_voices.py` lists what is missing and what nobody says any more; `--record --takes <folder>` records it (it needs the ElevenLabs key of the
  cloud environment and costs characters of the plan), checks each recording's words by speech to text and levels it. How a line is to be acted stands in `tools/audio/voices/directions.json`.
- **Who has no name** keeps one voice for good (`TalkVoice.voice_of`): three voices each for grown men, grown women and the watch, two for old women and one for the only old man, dealt in the order of the ids. What a kind may say
  (`folk`, `man`, `woman`, `old`, `watch`) is recorded in every voice of that kind, so one new shared line costs up to nine recordings.
- Voiced: the ten talks, last words, `fallout`, small talk, rumours, Satan through a mouth (in the villager's own voice), the confessional, Mestema's dream and the Regola. Not yet: Vigilio's table.
- A subtitle, a part of Satan's three and a line of the Regola stand at least as long as their recording (`TalkVoice.seconds_of`). Who is killed in the middle of a sentence breaks off; last words are said by the dead.
- **Children and youths** have one voice for boys and one for girls of each age (`small_m_1` 3 to 6, `child_f_1` 7 to 12, `youth_m_1` 13 to 16). ElevenLabs makes no children's voices, so they come from the open model Qwen3-TTS (Apache 2.0),
  which runs on the machine that records: `make_talk_voices.py --record --takes <folder> --model <folder of Qwen3-TTS-12Hz-1.7B-Base>` (`child_voices.py`). Each voice is taken from one recording in `tools/audio/voices/children/`, made from the
  description beside it, so it stays the same in every line; acting directions don't reach it. Youths tell rumours as text only.
- **Lips**: every recording said by a villager has a track of mouths in `content/audio/mouths/<voice>.json` (`src/audio/mouth_track.gd`), named like the recording. After recording new lines run
  `python tools/audio/make_mouths.py --rhubarb <path>` ([Rhubarb Lip Sync](https://github.com/DanielSWolf/rhubarb-lip-sync), MIT); without `--rhubarb` it only says what is missing. A line without a track is said with closed lips. The mouth itself is moved by
  `FaceMoves` with the shapes `say_open`, `say_wide` and `say_round` that `tools/forge/people/face.py` puts into every body with a face; a body that has been cut open keeps its face but no longer speaks.
- **Eyes and head** (`src/ai/gaze.gd`, numbers in `content/rules/gaze.tres`): who talks to the player, is passed by them or fights them looks at them, first with the eyes, then with the head, and away again now and then.
- Settings: "Voices volume" (`voice_volume`, the bus Voice) and "Your voice" (`player_voice`: a man's or a woman's).

## 19. The Regola

Words: `content_src/regola.json`, built into `content/dialogue/regola.tres` (`RegolaDef`), `content_src/text/regola.csv` and a few lines of `small_talk.tres`. Numbers: `content/rules/regola.tres`.

- **When.** At the Sext bell of day 4 of the character (arrival evening = 0; an heir counts from their own), once a run. A clock set past the bell: not held, nothing said.
- **Not held** after a murder seen in this run, while the watch musters or somebody hostile is within 30 m of the well, or at Shadow 4 (the pillory is asked for by the rule, but there is none in the game yet).
  Then small talk says `none` until Vespers.
- **The evening before** (from Vespers) a talk with the innkeeper begins with `eve`, once. If he is dead or was never met, a grown villager says it as small talk.
- **Who comes:** every grown villager and the children who are awake, not dead, away, bleeding, fleeing, fighting, kept home, on watch at a gate, hiding (Obsessed 2) or carrying an infant. Their day gets one more leg to the
  well (`VillageDirector.summon`, `dismiss`), so doors, bodies and light bodies work as on any day. The way is searched on the navigation mesh at the bell (no route is baked), one person a tick; who lives far walks
  briskly. They stand in a half ring of rows round the caller, the speakers in front, faces to whoever speaks. It begins when the caller and 12 stand there, or after 60 s; a caller who is all but there is waited
  for a quarter longer. A caller who has not come is stood in for by the next of `callers` who has, from where they stand.
- **What is said** (`RegolaRules.pick`): statements whose conditions hold and whose speaker came; one each; both sides if both have one; heavier first; three when nothing is above weight 30, else up to five.
  Said lightest first. `man`, `woman`, `old` are one grown villager without a role (stream `regola`). `baker_plain` and `inn_pays` ask only for Status 0 or better, so a fresh run can hear them without having met anybody.
  `folk_errand` waits for `deed_errand`, which nothing commits yet.
- **On screen:** subtitles whatever the setting, 0.06 s a letter, at least 2.5 s, 0.8 s between; now and then a murmur. Beyond 20 m nothing is shown. No greetings and no small talk on the square meanwhile.
- **The one answer.** After a grown speaker's line, for 5 s, "[E] Answer" while within 10 m and looking at them. It opens the usual plate (`RegolaRules.talk_for`, a talk marked `assembly`): `true`, `deny` (the sin
  words this row), "Say nothing...", "Leave...", and the red row (Pride, or Lust where allowed and further gone). A statement without an exchange of its own is said again, with a row of the player's own mouth
  where there is one. One exchange in the whole assembly, however it ends. Standing changes at once. A Cede turns this speaker's hand to "for", and they say so after the vote.
- **Hands** (`RegolaRules.hands`): Status -2 none, -1 about one in seven, 0 a little over half, 1 three in four, 2 nearly all; 0 and better is consent. Those who spoke vote by what they said. The watch and
  the children raise nothing. No clip of the library reads as a raised hand, so the right arm is turned by its bones at runtime (`RaisedArm`, a `SkeletonModifier3D`).
- **After:** `regola_guest` or `regola_stranger` adds the `afterwards` lines to small talk and greetings; `why` is said once to a refused player, by the innkeeper before his talk or by a villager. Who did not
  come near is told `gone` once. Only words change.
- **Broken off** by a hit on the player or somebody who came, a death in the village, a body found within 40 m, a fight or a muster: everybody goes on with their day, no verdict, not held again, `none` that afternoon.
- **Save and load:** `RunState.regola` (the statements, who says them, the caller, the step, whether it was answered or ceded). A load in the middle stands everybody there again and goes on at that step; if that cannot
  be (another day, after Vespers, the caller gone) it is held by the rules alone. A load during the open answer counts it as had.
- **New conditions** (see 2): `seen_deed` (done in this run before a witness, `RunState.seen_deeds`) and `"known_as": "any"`.
- Pictures: `tools/capture/regola_shots.tscn` (`--out=`, `--status=`). Tests: `test_regola.gd` (unit), `test_regola_assembly.gd`, `test_regola_village.gd`.

# Planned

## 20. Vigilio's table

Needs the Inquisitor (M5-12). From Shadow 4, at the manor.

- **Picked:** he sends a summons once. Who does not come loses Standing and is fetched the next day, is asked more and may ask less. After that he is visited at will.
- He asks one question, then the player may ask one, three rounds at most. His questions are the player's own sentences (11). Answers: stand by one, take one back, lay a thing down, silence, leave.
- He ends satisfied (no patrols for a night), in doubt (the room is searched) or convinced (his men are at the door).
- His madness shows more at each visit: the straight paper, the answer to nobody's question, the third chair, and a sentence the player saw and never chose. **Picked:** he is right, and it is never explained.
- **Words:** written, in `content_src/vigilio.json` (nothing reads it yet): 16 questions, 11 of them on answers the player really gave (`quote`, as in 11), 9 questions the player may ask, what each visit shows, the summons, the ends.
- **How it is meant to be built:** the exchange as an `assembly`-like talk made at runtime (as `RegolaRules.talk_for`); `weigh` of all answers adds up over the visits: 2 or less = satisfied, 3 to 5 = in doubt, 6 or more = convinced
  (first guesses). A question is asked once in a run; one whose quote was never said doesn't come up; `plain` ones fill the gaps. `{1}` is the answer as it stood on screen, with a sin's wording if it had one. The unspoken sentence of the fourth visit is
  one of `left` in `RunState.said`, from a talk with one of the ten, never a row that was given later.
- **What is missing for it:** the manor as a place with a room (`poi_manor` is only a point on the map), his body (M5-11), his arrival at Shadow 4 and his men (M5-12).

# For whoever works on it

## Writing a talk

Edit only `content_src/dialogue/<name>.json`, then run `tools/validate/build_dialogue.tscn` and import. Shape:

```json
{"id": "dlg_x", "npc": "npc_x", "start": "in",
  "enough": "said when they have had enough", "shut": "said until the next bell",
  "last": [{"say": "...", "if": [{"flag": "met_x"}]}, {"say": "..."}],
  "fallout": {"pride": "...", "robbed": "..."},
  "nodes": [
    {"id": "in", "fork": [{"to": "again", "if": [{"flag": "met_x"}]}, {"to": "first"}]},
    {"id": "first", "say": "...", "silence": "quiet", "do": [{"flag": "met_x"}], "choices": [
      {"say": "...", "to": "refuses"}]},
    {"id": "quiet", "say": "...", "answers_of": "first"},
    {"id": "refuses", "say": "...", "choices": [
      {"cede": "pride", "whisper": "...", "say": "...", "to": "breaks"}, {"say": "..."}]}]}
```

- Answers may carry `"as": {"pride": "..."}` and `"as_to": {"pride": "node"}` (12); lines may carry `"voice": [{"kind": "ear"|"memory", "say": "...", "if": [...]}]` (13).
- Mestema's errands (dream) wait for `asked_innkeeper_bed`, `asked_herbalist_dose` and `asked_blacksmith_chain`: keep them on those lines.
- Don't write "Good day." as an answer that only ends the talk: "Leave..." does that. Keep a closing answer only when it says something.
- Shops: `content_src/shops.json`. Small talk: `content_src/small_talk.json`. Rumours: `content_src/rumours.json`. Fields of counters: `plan.md`, "Trade inside a talk".

## Where things are

| What | File |
|---|---|
| One conversation, no scene | `src/social/talk.gd`, what is on screen: `talk_line.gd` |
| Opening, closing, input, saving | `src/social/talk_service.gd` |
| Which line, which answers | `src/rules/dialogue_rules.gd` (pure), facts: `src/social/talk_facts.gd` |
| The press on a body | `src/social/talk_spot.gd` |
| Last words | `src/social/last_words.gd` |
| Satan: budget, mouths; the sign; where eyes are | `src/social/satan_voice.gd`, `src/rules/voice_rules.gd`; `voice_sign.gd`, `voice_eyes.gd`; flames: `FlameMotion.draw_to` |
| Lips; eyes and head | `src/audio/mouth_track.gd`, `src/ai/face_moves.gd`; `src/ai/gaze.gd` |
| Small talk | `src/social/small_talk.gd`, `src/rules/small_talk_rules.gd` |
| Aftermath | `src/social/fallout*.gd` |
| The Regola | `src/social/regola.gd`, `src/rules/regola_rules.gd`, `regola_tuning.gd`; the leg: `VillageDirector.summon`; the arm: `src/ai/raised_arm.gd` |
| Rumours and the name | `src/social/rumours.gd`, `src/rules/rumour_rules.gd`; words `content_src/rumours.json` |
| The box; who comes; what comes of it; Mass | `src/world/confessional.gd`; `src/rules/confessional_rules.gd`; `src/social/confession.gd` (`Confessions`), `confessional_tuning.gd`; `mass.gd`; `src/player/states/player_state_confess.gd` |
| The plate; words outside a talk | `src/ui/dialogue_view.gd`; `src/ui/speech_line.gd` |
| Building and checking content | `tools/validate/dialogue_build.gd`, `content_check.gd` |
| Numbers | `content/rules/talk.tres`, `small_talk.tres`, `fallout.tres`, `economy.tres`, `voice.tres`, `rumours.tres`, `confessional.tres`, `regola.tres` |
| Pictures | `tools/capture/talk_shots.tscn` (`--npc= --picks= --last --known-as=`), `voice_sign_shots.tscn` (`--npc=`) |
| Tests | `tests/unit/social`, `tests/integration/social`, `tests/integration/ui/test_dialogue_view.gd` |
