class_name NightLightsCurve
extends Resource
## The one dusk/dawn curve of every building light (content/world/night_lights.tres). Lights come on one by
## one between `dusk_from` and `dusk_to`: each building draws its own start inside that window from a hash of
## its node path (`key01`), then ramps for `ramp_hours`. At dawn they go out the same way between `dawn_from`
## and `dawn_to`. Read only through NightLights.

@export var dusk_from: float = 19.0
@export var dusk_to: float = 20.5
@export var dawn_from: float = 5.0
@export var dawn_to: float = 6.8
@export var ramp_hours: float = 0.45
## The dawn glow of the panes: in over the first pair, out over the second (the pale fog washes a plain pane out).
@export var dawn_glow_in: Vector2 = Vector2(4.6, 5.4)
@export var dawn_glow_out: Vector2 = Vector2(7.0, 7.6)


## 0 by day, 1 at night, for a building whose stagger draw is `key01` (0..1).
func level(hour: float, key01: float) -> float:
	var h: float = fposmod(hour, 24.0)
	if h >= 12.0:
		var start: float = lerpf(dusk_from, dusk_to - ramp_hours, key01)
		return smoothstep(start, start + ramp_hours, h)
	var off: float = lerpf(dawn_from, dawn_to - ramp_hours, key01)
	return 1.0 - smoothstep(off, off + ramp_hours, h)


## 0-1: how much of the dawn glow the lit panes have at `hour`.
func dawn(hour: float) -> float:
	var h: float = fposmod(hour, 24.0)
	return smoothstep(dawn_glow_in.x, dawn_glow_in.y, h) * (1.0 - smoothstep(dawn_glow_out.x, dawn_glow_out.y, h))


## Deterministic 0..1 draw from a node path (or any string).
static func key_from(text: String) -> float:
	return float(text.hash() & 0xFFFF) / 65535.0
