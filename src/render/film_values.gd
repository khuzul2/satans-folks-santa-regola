class_name FilmValues
extends RefCounted
## What FilmPass draws, in the shader's own units: a preset of MoodTuning or the player's Custom sliders (VIS-28).

var grain_amp: float = 0.0
var grain_px: float = 0.0          # at 1080 lines
var corner: float = 0.0            # share darkened in a corner
var soft_px: float = 0.0           # at 720 lines
var glow: float = 0.0


## False when nothing would change the picture: the pass is then not drawn. The glow alone does not keep it: it has no
## slider, and with the grain, corners and edges at 0 the player has turned the film texture off.
func drawn() -> bool:
	return grain_amp > 0.0 or corner > 0.0 or soft_px > 0.0
