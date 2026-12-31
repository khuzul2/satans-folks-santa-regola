// Iron-gall ink on a page (M3-17): shared by journal_map_land and journal_map_marks. No red: brown where it lies thin, near black where it stood.
// The colours are those of tools/forge/journal/map/quill.py (`tint`), as sRGB values: a canvas shader works in them.

const vec3 INK_THIN = vec3(0.408, 0.275, 0.165);
const vec3 INK_FULL = vec3(0.118, 0.082, 0.063);
const float PEN = 0.035;                     // how long the end of a line stays wet and unfinished, as a share of the drawing
const float DRY = 0.3;                       // iron-gall ink goes on pale and darkens: how long, in the same measure

// `moment` when a stroke is drawn (0..1), `shown` how far the drawing is (0 nothing, 1 + DRY finished and dry): how much of its ink is to be seen.
float ink_there(float moment, float shown) {
	float drawn = smoothstep(0.0, PEN, min(shown, 1.0) * (1.0 + PEN) - moment);
	return drawn * mix(0.55, 1.0, clamp((shown - moment) / DRY, 0.0, 1.0));
}

vec4 ink_on_page(float ink) {
	float a = clamp(ink, 0.0, 1.0);
	return vec4(mix(INK_THIN, INK_FULL, clamp((a - 0.35) / 0.6, 0.0, 1.0)), a);
}
