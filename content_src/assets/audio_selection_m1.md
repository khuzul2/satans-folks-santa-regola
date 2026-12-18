# Library sounds chosen for M1 (not fetched yet)

Chosen by name, length and index peak level (art-direction.md 11.1). Nobody has listened: they go to the audio taste gate.
Library root `C:\dev\_assets_for_games` (index via `tools/find_assets.py`). Paths are relative to it; `.ogg`/`.mp3` as the index says. Lengths and peaks come from the index.
All need loudness levelling to the targets in art-direction.md 11.2 (ambience -30 LUFS) and conversion to 48 kHz mono .ogg on fetch (mp3 sources are re-encoded).



## Beds and weather
| Need | Path (under `sound_effects/`) | Length, form, peak |
|---|---|---|
| Forest bed (main) | `ambience/auldhame/recorded_sfx-ambience_auldhame_forest-1_ambient.mp3` | 39.7 s, ambient, -34.2 dB |
| Forest bed (second, quiet) | `ambience/auldhame/recorded_sfx-ambience_auldhame_forest-2_ambient.mp3` | 67.2 s, ambient, -39.0 dB |
| Forest loop (short, already a loop) | `ambience/pixelboy-medieval-fantasy/recorded_sfx-ambience_pixelboy-medieval-fantasy_forest-ambience_loop.ogg` | 30.0 s, loop, -32.0 dB |
| Outdoor bed | `ambience/auldhame/recorded_sfx-ambience_auldhame_outdoor-1_ambient.mp3` | 36.0 s, -34.5 dB |
| Outdoor bed (windier) | `ambience/auldhame/recorded_sfx-ambience_auldhame_outdoor-2_ambient.mp3` | 65.9 s, -31.0 dB |
| Trees | `ambience/auldhame/recorded_sfx-ambience_auldhame_tree_ambient.mp3` | 13.0 s, -33.2 dB |
| Night crickets | `ambience/owlishmedia-sound-effects/recorded_sfx-ambience_owlishmedia-sound-effects_night-crickets-ambience-on-rural-property_ambient.ogg` | 82.5 s, -2.8 dB (loud: normalise) |
| Storm / wind (layer and filter) | `ambience/auldhame/recorded_sfx-ambience_auldhame_storm-1_ambient.mp3`, `..._storm-2_ambient.mp3` | 85.5 s and 45.4 s, both 0 dB peak (normalise down) |

## Creatures
| Need | Path (under `sound_effects/creatures/`) | Length, peak |
|---|---|---|
| Crow | `auldhame/recorded_sfx-creature_auldhame_crow_oneshot.mp3` | 9.9 s, -22.3 dB (cut single calls) |
| Raven | `pixelboy-western-fps-2d/recorded_sfx-creature_pixelboy-western-fps-2d_raven-1_oneshot.ogg`, `..._raven-2_oneshot.ogg` | 9.8 s / 2.1 s, -20.1 / -28.6 dB |
| Birds in a tree | `auldhame/recorded_sfx-creature_auldhame_bird-in-tree_oneshot.mp3` | 62.2 s, -20.5 dB (daytime only; slice) |
| Dog | `auldhame/recorded_sfx-creature_auldhame_dog_oneshot.mp3` | 5.8 s, -14.6 dB |

## Doors, gates, locks (under `sound_effects/mechanisms/`)
| Need | Path | Length, peak |
|---|---|---|
| Door, creaky (inn, cottages) | `auldhame/recorded_sfx-mechanism_auldhame_door-creaky_oneshot.mp3` | 2.7 s, -19.7 dB |
| Door, heavy (church, rectory) | `auldhame/recorded_sfx-mechanism_auldhame_door-heavy_oneshot.mp3` | 3.7 s, -6.0 dB |
| Door, plain variants | `auldhame/..._door-1_oneshot.mp3` to `door-7` | (lengths not listed here: read when fetching) |
| Door open / close | `kenney-rpg-audio/recorded_sfx-mechanism_kenney-rpg-audio_door-open-1_oneshot.ogg`, `-open-2`; `..._door-close-1` to `-4` | 0.9-1.4 s open; 0.6-0.7 s close; 0 dB |
| Door, locked (rattle) | `auldhame/recorded_sfx-mechanism_auldhame_door-locked_oneshot.mp3` | 1.2 s, -15.4 dB |
| Gate, cemetery / hall | `auldhame/recorded_sfx-mechanism_auldhame_gate-cemetery_oneshot.mp3`, `..._gate-hall_oneshot.mp3` | 3.8 s / 4.2 s, -9.0 / -7.2 dB |
| Trapdoor (and latch) | `auldhame/recorded_sfx-mechanism_auldhame_trapdoor_oneshot.mp3`, `..._trapdoor-latch_oneshot.mp3` | 11.1 s (slice) / 1.3 s, -4.6 / -2.0 dB |
| Keys | `auldhame/recorded_sfx-mechanism_auldhame_keys_oneshot.mp3` | 1.0 s, -15.4 dB |
| Lock break (picking fail) | `auldhame/recorded_sfx-mechanism_auldhame_lock-break_oneshot.mp3` | 1.4 s, 0 dB |
| Chain unlock | `auldhame/recorded_sfx-mechanism_auldhame_chain-unlock_oneshot.mp3` | 11.0 s, 0 dB (slice) |
| Lock open (small) | `sound_effects/foley/rubberduck-80-rpg-sfx/recorded_sfx-foley_rubberduck-80-rpg-sfx_lock-01_oneshot.ogg` to `lock-03` | not listed; read when fetching |

## Footsteps (under `sound_effects/footsteps/`)
| Surface | Path | Length, peak |
|---|---|---|
| Mud (wet) | `rubberduck-100-sfx-2/recorded_sfx-footstep_rubberduck-100-sfx-2_footstep-wet-01_oneshot.ogg`, `-wet-02`, `-wet-03` | 0.28 / 0.40 / 0.39 s, -15.4 / -14.1 / -12.3 dB |
| Grass | `kenney-impact-sounds/recorded_sfx-footstep_kenney-impact-sounds_footstep-grass-000_oneshot.ogg` to `-004` | 0.59-0.78 s, about -1 dB |
| Stone | `kenney-impact-sounds/..._footstep-concrete-000_oneshot.ogg` to `-004` | 0.11 s, about -1 dB |
| Wood | `kenney-impact-sounds/..._footstep-wood-000_oneshot.ogg` to `-004` (floors, inn); also `rubberduck-100-sfx-2/..._footstep-wood-01` to `-03` | 0.25 s, about -1 dB |
| Snow | `kenney-impact-sounds/..._footstep-snow-000_oneshot.ogg` to `-004` | 0.37 s, about -1 dB |

## Not found in the library (needs synthesis or web CC0)
A wind loop is synthesised (`wind_bed`). The library only has tiny `plinkfx` wind loops (3 s, synthetic): not chosen.
Sparse-checkout folders the fetch tool must add: `sound_effects/ambience/auldhame`, `ambience/owlishmedia-sound-effects`, `ambience/pixelboy-medieval-fantasy`, `creatures/auldhame`, `creatures/pixelboy-western-fps-2d`, `mechanisms/auldhame`, `mechanisms/kenney-rpg-audio`, `foley/rubberduck-80-rpg-sfx`, `footsteps/kenney-impact-sounds`, `footsteps/rubberduck-100-sfx-2`.
