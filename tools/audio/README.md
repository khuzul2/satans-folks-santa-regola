# Audio synthesis tools

Everything here is made in code (numpy; ffmpeg encodes). Fixed seeds, so every run gives byte-identical files.

```
python tools/audio/build_all.py     # synthesize everything, write the manifest, print SHA-256 of each .ogg  (about 2 min)
python tools/audio/measure.py       # loudness table + captures/audio/spectrograms.png (not committed)
```

Needs Python 3 with `numpy` and `Pillow`, and `ffmpeg` on PATH. Each `synth_*.py` also runs alone.

| Script | Output in `assets/audio/synth/` (file = `<id>.ogg`) |
|---|---|
| `synth_bell.py` | `bell_full` (16 s), `bell_midnight` (14 s, softer single stroke); about -20 LUFS, peak <= -6 dBFS |
| `synth_drone.py` | `drone_layer_1..6` (Shadow stems, stack them: play 1..S for Shadow S), `rumble` (sub-60 Hz); 40 s loops, -30 LUFS |
| `synth_ambience.py` | `wind_bed`, `rain_roof`, `rain_ground`, `fire_loop`, `river`; 40 s loops, -30 LUFS |

Loops are exactly periodic (no crossfade needed): tones sit on a 1/40 s frequency grid and noise is shaped in the FFT domain over the whole loop, so the last sample runs into the first. Set the loop flag on import in Godot. All files are 48 kHz mono Ogg Vorbis (q6) under 1 MB. The manifest is `content_src/assets/manifest/audio.json`.

## Library sounds, cues, TG5 recording (M1-14b)

```
python tools/import/fetch_assets.py --update-hashes   # once: fetches the originals named in audio.json into assets/library/ (not imported by Godot)
python tools/audio/make_library.py   # 48 kHz mono derivatives -> assets/audio/library/, manifest entries naming their library source
python tools/audio/make_cues.py      # content/audio/cue_*.tres (AudioCue, variation lists)
python tools/audio/measure.py        # also checks the library derivatives (beds -30 LUFS integrated; one-shots loudest 400 ms -28.5..-19, true peak <= -6)
python tools/audio/render_tg5.py     # 3-minute TG5 mix -> captures/tg5/ (not committed), uses content/audio/audio_tuning.tres
```
Loop beds need `loop=true` in their `.import` (set for `bed_*` and the synth loops). Bells play through the `Bells` bus (valley echo + reverb).

## Combat sounds (M2-14)

```
python tools/audio/make_combat.py     # 162 files -> assets/audio/combat/<cue>_<n>.ogg, manifest entries, content/audio/COMBAT_CUES.md
python tools/audio/make_ambush.py     # P2-D: 25 files -> assets/audio/ambush/, manifest ambush_audio.json, content/audio/cue_ambush_*.tres (the tells of the four night ambushes; moan -13.5 LUFS, max distance 95 m)
python tools/audio/make_cues.py       # content/audio/cue_*.tres (merges make_combat.cue_table(): bus Combat)
python tools/audio/render_combat.py C:/dev/sfsr-review/m2-14   # 60 s scripted fight, loudness and peaks, spectrogram sheets
```
Sources: recorded CC0 layers from `kenney-impact-sounds` (hits), `kenney-rpg-audio` (knife slices, cloth), `owlishmedia-sound-effects` (breaths),
`pixelboy-western-fps-2d` (short cries) fetched by `tools/import/fetch_assets.py`; everything else is synthesised in `make_combat.py`
(whooshes, bow and crossbow, blood, heartbeat, Ire surge, wolf and villager voices as formant placeholders). The cue list and the playback
API (`Audio.play_cue`, `set_combat`, `combat_ping`, `set_heartbeat`) are in `content/audio/COMBAT_CUES.md`; the logic is in `src/audio/combat_audio.gd`.

## The bench (CR-2)

```
python tools/audio/make_brew.py   # assets/audio/brew/<cue>_<n>.ogg, manifest brew_audio.json, content/audio/cue_brew_*.tres (deterministic)
```
Stone, coals, breath, liquid and glass, all synthesised. The four loops (coals, blow, simmer, pour) need `loop=true` in their `.import`.

## Spoken talks

```
python tools/audio/make_talk_voices.py                            # what is missing, and what no talk says any more
python tools/audio/make_talk_voices.py --record --takes <folder>  # assets/audio/talk/<voice>/<words' md5>.ogg, manifest talk_voices_audio.json
```
ElevenLabs text to speech (not deterministic; costs characters of the plan). Acting: `voices/directions.json`; voices: `voices/cast.json`. -20 LUFS, Satan -23.
Children and youths: add `--model <folder of Qwen3-TTS-12Hz-1.7B-Base>`; that model runs here on the processor, free, about 15 s a line with the machine to itself (`child_voices.py`, voices in `voices/children/`).
How the game finds and plays them: `studio/talk/reference.md`, "Voices".

## Recorded animals and voices (M1-20)

```
python tools/audio/make_voices.py     # assets/audio/voices/<cue>_<n>.ogg, manifest voices_audio.json, content/audio/cue_*.tres (deterministic)
```
67 recordings, each approved by ear (CC0 through FSD50K, and US National Park Service public domain), untouched in
`assets/library/freesound-fsd50k/` and `assets/library/nps-yellowstone/`; credits in `CREDITS.md`. The `CUES` table in the script
is the one place to change a window (source, start, end, pitch), a level or a distance. Use only approved recordings: a new one is
listened to first. It replaced the placeholders of wolf growl and snarl, villager pain, death and flight, the dog bark and the ambush
whisper, and added `villager_pain_f` (used by `arch_thrall`). Without a caller yet: goat, sheep, pig, hen, rooster, cow, horse, wolf
howl, bear, scream, weep, coughs, wheeze, laughs, greeting, "Stop", chant, crowd panic and the loops `bed_mob` and `bed_murmur_*`
(`loop=true` in their `.import`).
