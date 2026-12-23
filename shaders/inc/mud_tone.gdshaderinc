// MOOD-6: the tone of churned mud, shared by the ground (master_world) and the unloaded far ground (far_terrain), so no
// step shows where the loaded chunks end.

uniform float mire_even : hint_range(0.0, 1.0) = 0.5;             // by day the mud is drawn toward one even tone: no black and pale patches
uniform float mire_tone = 0.048;                                   // that tone, linear albedo
uniform float mire_tone_rain = 0.8;                                // lifted in rain: the darker light and the wetness crushed it
uniform float mire_floor = 0.022;                                 // and no mud is darker than this
uniform float mire_day_tone : hint_range(0.5, 2.0) = 1.28;          // damp mud by day, lifted so its clods, ruts and ridges read between the pools
uniform float road_night_gain : hint_range(0.5, 1.5) = 1.15;     // the full width of a track on a dry night: no brighter than the approved nights
uniform float road_night_rain_gain : hint_range(0.5, 2.0) = 1.15;   // rainy lanes at night as bright as they were
uniform float mire_roughness : hint_range(0.05, 1.0) = 0.5;
uniform float mire_night_rain_gain : hint_range(0.5, 4.0) = 0.78;  // rainy nights stay as bright as before the mud
