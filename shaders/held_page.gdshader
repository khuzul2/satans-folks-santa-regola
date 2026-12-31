// held_page: a written page of the journal in the player's hands (HeldBook). Rag paper from tools/forge/journal/paper.py with the ink of a picture laid into it:
// the picture's alpha is how much ink there is, its colour the ink's. Ink only takes light away from the paper, so stains, chain lines, cockles, shade and the
// scene's lamps show through every stroke; nothing glows and nothing shines.
shader_type spatial;
render_mode cull_back, depth_draw_opaque;

// The slots of master_world, which the book's cover wears (see viewmodel_cord.gdshader).
instance uniform float blood_amount : hint_range(0.0, 1.0) = 0.0;
instance uniform float blood_dry : hint_range(0.0, 1.0) = 0.0;
#include "res://shaders/inc/viewmodel.gdshaderinc"
#include "res://shaders/inc/viewmodel_projection.gdshaderinc"

// Four papers in one sheet: left hand pages on the left, right hand pages on the right, two of each.
uniform sampler2D paper_albedo : source_color, hint_default_white, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D paper_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D paper_surface : hint_default_white, filter_linear_mipmap_anisotropic, repeat_disable;      // roughness, light let through, thirst for ink
uniform bool right_page = false;
uniform int look = 0;                                                    // which of the two papers
uniform vec3 paper_mean = vec3(0.47, 0.37, 0.24);                    // linear: what the ink's colour is told against
uniform float paper_gain : hint_range(0.0, 2.0) = 1.0;

// The writing, seen as it is read: u from left to right, v from the head down. A SubViewport's own colours (sRGB, multiplied by their alpha).
uniform sampler2D ink_tex : hint_default_transparent, filter_linear, repeat_disable;
uniform sampler2D ink_behind : hint_default_transparent, filter_linear, repeat_disable;      // what is written on the other side of this leaf
uniform bool ink_premultiplied = true;
uniform float ink_density : hint_range(0.0, 2.0) = 1.45;
uniform float ink_bleed : hint_range(0.0, 1.0) = 0.16;              // the brown edge oak gall ink gets with the years
uniform float ink_ghost : hint_range(0.0, 0.5) = 0.06;              // how much of the other side comes through

uniform float normal_scale : hint_range(0.0, 2.0) = 1.0;
uniform float specular : hint_range(0.0, 1.0) = 0.12;
uniform float through : hint_range(0.0, 1.0) = 0.0;                  // light that comes through the leaf from behind: only a leaf in the air
uniform sampler2D press_tex : hint_default_white, filter_linear, repeat_disable;       // the shade of the hands that hold the book (held things cast no shadows)
uniform float press : hint_range(0.0, 1.0) = 0.0;                    // how much of that hand is there: r is the left hand on a left page, g the right on a right
uniform float over_edge = 0.0;                                         // a leaf in the air above this page: how far from the fold its edge stands (shares of the page) ...
uniform float over_shade : hint_range(0.0, 1.0) = 0.0;               // ... and how dark it is under it

void vertex() {
	if (vm_params.x > 0.0) {
		PROJECTION_MATRIX = viewmodel_projection(PROJECTION_MATRIX, MODELVIEW_MATRIX, VERTEX, vm_params);
	}
}

vec4 ink_at(sampler2D tex, vec2 uv) {
	vec4 c = texture(tex, uv);
	return ink_premultiplied ? c : vec4(c.rgb * c.a, c.a);
}

// A viewport's picture has no mipmaps: four taps inside the pixel keep thin strokes whole when the page is small or slanted.
vec4 ink_fine(sampler2D tex, vec2 uv, vec2 dx, vec2 dy) {
	return 0.25 * (ink_at(tex, uv + 0.125 * dx + 0.375 * dy) + ink_at(tex, uv - 0.125 * dx - 0.375 * dy)
			+ ink_at(tex, uv + 0.375 * dx - 0.125 * dy) + ink_at(tex, uv - 0.375 * dx + 0.125 * dy));
}

void fragment() {
	vec2 sheet = vec2(UV.x * 0.5 + (right_page ? 0.5 : 0.0), UV.y * 0.5 + float(look) * 0.5);
	vec3 paper = texture(paper_albedo, sheet).rgb * paper_gain;
	vec3 surface = texture(paper_surface, sheet).rgb;
	vec2 dx = dFdx(UV);
	vec2 dy = dFdy(UV);
	vec4 ink = ink_fine(ink_tex, UV, dx, dy);
	float wide = 0.0;                                                     // the ink round about
	for (int i = 0; i < 4; i++) {
		vec2 way = vec2(i < 2 ? 1.0 : -1.0, (i & 1) == 0 ? 1.0 : -1.0) * vec2(0.0032, 0.0022);
		wide += 0.25 * texture(ink_tex, UV + way).a;
	}
	float ghost = texture(ink_behind, vec2(1.0 - UV.x, UV.y)).a;
	vec3 hue = ink.a > 0.001 ? ink.rgb / ink.a : vec3(0.0);
	hue = mix(hue / 12.92, pow((hue + 0.055) / 1.055, vec3(2.4)), step(0.04045, hue));
	float drunk = clamp(ink.a * mix(0.80, 1.16, surface.b) * ink_density, 0.0, 1.0);
	vec3 lets = clamp(hue / paper_mean, vec3(0.0), vec3(1.15));
	vec3 col = paper * mix(vec3(1.0), vec3(0.80, 0.66, 0.46), clamp(wide - ink.a * 0.5, 0.0, 1.0) * ink_bleed);
	col *= 1.0 - ghost * ink_ghost * vec3(0.8, 1.0, 1.2);
	col *= mix(vec3(1.0), lets, drunk);

	vec2 held = texture(press_tex, UV).rg;
	float shade = mix(1.0, right_page ? held.g : held.r, press);
	float from_fold = right_page ? UV.x : 1.0 - UV.x;
	shade *= 1.0 - over_shade * (1.0 - smoothstep(over_edge - 0.35, over_edge + 0.12, from_fold));
	float ao = COLOR.r * shade;

	// A leaf in the air is lit from both sides: where it faces the ground it still has the sky behind it.
	NORMAL = normalize(NORMAL + 1.6 * through * (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	ALBEDO = col * mix(0.62, 1.0, shade);
	NORMAL_MAP = texture(paper_normal, sheet).rgb;
	NORMAL_MAP_DEPTH = normal_scale;
	ROUGHNESS = clamp(surface.r - 0.08 * drunk, 0.5, 1.0);
	SPECULAR = specular;
	AO = ao;
	AO_LIGHT_AFFECT = 0.65;
	BACKLIGHT = paper * mix(vec3(1.0), lets, drunk * 0.8) * surface.g * through;
}
