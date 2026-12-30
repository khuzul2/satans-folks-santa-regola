// Film texture (MOOD-4, FilmPass): one pass over the finished 3D picture, under the interface. Soft edges (four taps that
// spread towards the corners), a wide glow round the bright areas (mips 2 to 6,
// added after the grade: a warm glow added before it came out red at night), dark corners, and grey grain that is
// strongest in the mid greys. grain_frame steps at the film's own rate; every amount of 0 leaves the picture alone.
shader_type canvas_item;
render_mode unshaded;

uniform sampler2D screen_tex : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform sampler2D noise_tex : repeat_enable, filter_linear;
uniform vec3 air = vec3(1.0);                 // the churchyard's and the woods' touch of green by day (MOOD-21)
uniform float grain_amp = 0.0;
uniform float grain_px = 1.5;                 // at 1080 lines
uniform float grain_floor = 0.3;
uniform int grain_frame = 0;
uniform float corner = 0.0;
uniform float corner_start = 0.35;
uniform float soft_px = 0.0;                  // at 720 lines
uniform float glow = 0.0;                                  // share of the halo screened onto the picture
uniform float glow_lo : hint_range(0.0, 1.0) = 0.4;        // blurred firelight dimmer than this gives no halo ...
uniform float glow_hi : hint_range(0.0, 1.0) = 0.9;        // ... and from here up all of itself
uniform float grey_glow : hint_range(0.0, 1.0) = 0.2;      // a grey light's share (moon, day sky): more would veil the day
uniform vec2 grey_glow_from = vec2(0.3, 0.8);              // and the brightness it takes
uniform vec2 fire_warm = vec2(0.15, 0.5);                  // how much blue firelight lacks beside its red
uniform vec2 fire_not_red = vec2(0.35, 0.55);              // and how much green it has beside its red: blood has less
uniform float glow_spread : hint_range(0.25, 2.0) = 0.75;  // the taps' distance, in texels of their mip

// Value noise, -1..1, with one random value per grain cell, read from the tiling texture FilmPass makes: the sampler's
// bilinear filter at smoothstepped coordinates is the interpolation. Each grain picture is another stretch of it.
float grain_noise(vec2 p, int frame) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	vec2 shift = floor(fract(float(frame) * vec2(0.7548777, 0.5698403)) * 256.0);
	float n = textureLod(noise_tex, (i + f + shift + 0.5) / 256.0, 0.0).r;
	return clamp((n - 0.5) * 3.2, -1.0, 1.0);
}

void fragment() {
	vec2 px = SCREEN_PIXEL_SIZE;
	float lines = 1.0 / px.y;
	float r = length(SCREEN_UV * 2.0 - 1.0) * 0.70710678;    // 0 at the centre, 1 in a corner
	float edge = smoothstep(corner_start, 1.0, r);
	vec3 col;
	float soft = soft_px * lines / 720.0 * edge;
	if (soft > 0.2) {
		vec2 o = px * soft * 0.5;
		vec3 around = textureLod(screen_tex, SCREEN_UV + vec2(o.x, o.y), 0.0).rgb
				+ textureLod(screen_tex, SCREEN_UV + vec2(-o.x, o.y), 0.0).rgb
				+ textureLod(screen_tex, SCREEN_UV + vec2(o.x, -o.y), 0.0).rgb
				+ textureLod(screen_tex, SCREEN_UV + vec2(-o.x, -o.y), 0.0).rgb;
		col = around * 0.25;
	} else {
		col = textureLod(screen_tex, SCREEN_UV, 0.0).rgb;
	}
	if (glow > 0.0) {
		vec3 halo = vec3(0.0);
		for (int mip = 2; mip <= 6; mip++) {
			float lod = float(mip);
			vec2 g = px * exp2(lod) * glow_spread;
			vec3 ring = textureLod(screen_tex, SCREEN_UV + vec2(g.x, g.y * 0.5), lod).rgb
					+ textureLod(screen_tex, SCREEN_UV - vec2(g.x, g.y * 0.5), lod).rgb
					+ textureLod(screen_tex, SCREEN_UV + vec2(-g.x * 0.5, g.y), lod).rgb
					+ textureLod(screen_tex, SCREEN_UV - vec2(-g.x * 0.5, g.y), lod).rgb;
			ring *= 0.25;
			float peak = max(ring.r, max(ring.g, ring.b));
			// firelight by its colour: warm, but not the red of blood
			float fire = smoothstep(fire_warm.x, fire_warm.y, (ring.r - ring.b) / max(ring.r, 0.001))
					* smoothstep(fire_not_red.x, fire_not_red.y, ring.g / max(ring.r, 0.001));
			float weight = mix(grey_glow * smoothstep(grey_glow_from.x, grey_glow_from.y, peak), smoothstep(glow_lo, glow_hi, peak), fire);
			halo += ring * weight;
		}
		col += halo * 0.2 * glow * (1.0 - col);    // the mean of the five mips
	}
	col *= air * (1.0 - corner * edge);
	if (grain_amp > 0.0) {
		float cell = max(grain_px * lines / 1080.0, 1.0);
		float l = clamp(dot(col, vec3(0.2126, 0.7152, 0.0722)), 0.0, 1.0);
		float weight = mix(grain_floor, 1.0, 4.0 * l * (1.0 - l));
		col += grain_noise(FRAGCOORD.xy / cell, grain_frame) * grain_amp * weight;
	}
	COLOR = vec4(clamp(col, 0.0, 1.0), 1.0);
}
