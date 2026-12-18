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
