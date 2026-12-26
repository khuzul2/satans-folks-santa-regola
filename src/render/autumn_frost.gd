class_name AutumnFrost
extends Object
## LORE-5 (game-design.md 2): how much frost lies, pure. White frost settles in the last hours of a dry night and is gone by
## Prime. WorldEnvironmentController writes it as the global shader parameter g_frost (shaders/inc/autumn.gdshaderinc).


## 0 to 1. `wetness` is the ground's (WorldEnvironmentController), `rain` the share of rain, drizzle or storm now (0 to 1).
static func amount(hour: float, wetness: float, rain: float, t: AutumnTuning) -> float:
	var h: float = fposmod(hour, 24.0)
	if h <= t.frost_from_hour or h >= t.frost_gone_hour:
		return 0.0
	var by_hour: float = smoothstep(t.frost_from_hour, t.frost_full_hour, h) * (1.0 - smoothstep(t.frost_melt_hour, t.frost_gone_hour, h))
	return by_hour * (1.0 - smoothstep(t.frost_wet_from, t.frost_wet_to, wetness)) * (1.0 - clampf(rain, 0.0, 1.0))
