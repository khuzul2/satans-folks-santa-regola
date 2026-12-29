// hair_strands: hair and beard cards of the film people drawn as strands (tools/forge/people/strips.py paints the cards into one strip
// of the atlas). A painted strand is thinner than a pixel from a step away, and what the smaller mipmaps leave of it reads as cut paper.
// Here the strands are worked out per pixel, always about two pixels wide: near, single hairs, farther off, locks. The paint still gives
// the colour, the gaps and the length of each card.

group_uniforms hair;
uniform bool hair_cards = true;                                  // off for beasts: their sheets hold other things in the strip's place
uniform float hair_most = 72.0;                                  // strands over the width of a card, at the closest
uniform float hair_least = 5.0;
uniform float hair_px = 1.7;                                     // pixels a strand is wide
uniform float hair_tones : hint_range(0.0, 1.0) = 0.4;          // light and dark strands beside each other
uniform float hair_soft : hint_range(0.0, 1.0) = 0.85;           // edges dissolve grain by grain; the picture's own smoothing melts them
uniform float hair_shine : hint_range(0.0, 2.0) = 0.09;           // the band of light across the strands ...
uniform float hair_shine_deep : hint_range(0.0, 2.0) = 0.22;      // ... and the broad one in the hair's own colour
uniform float hair_relief : hint_range(0.0, 1.0) = 0.6;
group_uniforms;

const float HAIR_TOP = 0.105;                // strips.py S0, as Godot counts
const float HAIR_ROW = 0.0244;               // ... ROW
const vec2 HAIR_COLS = vec2(0.427, 0.1425);  // width of a hair and of a beard card, with its gap

// Place on a card: along the strand, across it, the card's own number; z below 0 where there is none.
vec3 hair_card(vec2 uv) {
	float row = (HAIR_TOP - uv.y) / HAIR_ROW;
	if (row <= 0.02 || row >= 3.98 || uv.x > 0.857) {
		return vec3(0.0, 0.0, -1.0);
	}
	float wide = row < 1.0 ? HAIR_COLS.y : HAIR_COLS.x;
	float col = (uv.x - 0.002) / wide;
	return vec3(clamp(fract(col) * wide / (wide - 0.004), 0.0, 1.0), fract(row), floor(row) * 7.0 + floor(col));
}

float hair_hash(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

// `count` strands over the card at `at` (along, across): coverage, tone -1..1, side -1..1 on the strand.
vec3 hair_layer(vec2 at, float card, float count, float dense) {
	float x = at.y * count;
	float id = floor(x);
	float side = (x - id) * 2.0 - 1.0;
	float a = hair_hash(vec2(id + 3.0, card * 13.0 + count));
	float b = hair_hash(vec2(id + 71.0, card * 5.0 + count * 3.0));
	float ends = mix(0.62, 1.08, sqrt(a));
	float roots = hair_hash(vec2(id + 17.0, card * 3.0 + count)) * 0.05;      // not all from one line: a card's blunt start shows on the crown
	float thick = (1.0 - smoothstep(ends - 0.34, ends, at.x)) * smoothstep(roots, roots + 0.03, at.x);
	float there = smoothstep(b * 0.5 - 0.1, b * 0.5 + 0.1, dense);
	float cover = clamp((thick - abs(side) * 0.6) * 2.5, 0.0, 1.0) * there;
	return vec3(cover, hair_hash(vec2(id * 1.7 + 11.0, card + count * 0.37)) * 2.0 - 1.0, side);
}

// The hair at `at` (hair_card), `step_v` the share of a card's width under one pixel, `painted` the paint's own coverage there.
vec3 hair_at(vec3 at, float step_v, float painted) {
	// the strands wave together and gather towards their ends
	float wave = nz_value(vec2(at.x * 2.6 + at.z * 9.1, at.y * 3.0)) - 0.5;
	float fine = nz_value(vec2(at.x * 7.0 + at.z * 3.7, at.y * 9.0)) - 0.5;
	at.y += (wave * 0.16 + fine * 0.05) * smoothstep(0.0, 0.5, at.x);
	float want = log2(clamp(1.0 / max(hair_px * step_v, 0.0001), hair_least, hair_most));
	float whole = floor(want);
	vec3 few = hair_layer(at.xy, at.z, exp2(whole), painted);
	vec3 many = hair_layer(at.xy, at.z, exp2(whole + 1.0), painted);
	return mix(few, many, want - whole);
}

// 0..1, another value for every pixel and every drawn frame.
float hair_grain(vec2 pixel, float time) {
	float turn = floor(mod(time * 60.0, 8.0));
	return fract(52.9829189 * fract(dot(pixel + 5.588238 * turn, vec2(0.06711056, 0.00583715))));
}

// The light that runs along the strands (Kajiya and Kay): x the sharp band, y the broad one.
vec2 hair_light(vec3 along, vec3 n, vec3 l, vec3 v, float tone) {
	vec3 h = normalize(l + v);
	float sharp = dot(normalize(along + n * (0.10 + tone * 0.10)), h);
	float broad = dot(normalize(along - n * (0.12 - tone * 0.14)), h);
	return vec2(pow(max(1.0 - sharp * sharp, 0.0), 60.0), pow(max(1.0 - broad * broad, 0.0), 9.0)) * smoothstep(-0.25, 0.35, dot(n, l));
}
