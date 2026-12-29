"""Writes shaders/film_skin.gdshader and film_exact_skin.gdshader from master_skin and exact_skin (trial: film-quality villager).

Run: python3 tools/forge/film/make_shaders.py. The two differ from their sources only in hair cards (alpha scissor on
albedo_tex.a), both faces drawn (open hems and hair), the dyes, the metres per UV of the 4096 atlas, the day's lift of dead skin and
eyes that turn (`gaze`, src/ai/gaze.gd).
"""
from pathlib import Path

ROOT = Path(__file__).resolve().parents[3]
NOTE = """// %s: trial of the film-quality villager, written by tools/forge/film/make_shaders.py from %s: do not edit.
// What differs: hair cards (alpha scissor on albedo_tex.a, strands from inc/hair_strands), both faces drawn, metres per UV of the 4096 atlas.
"""
SWAPS = [
    ("render_mode cull_back, depth_draw_opaque;", "render_mode cull_disabled, depth_draw_opaque;"),
    ("const float FILM_M_PER_UV[13] = { 1.1, 1.15, 2.15, 1.9, 1.0, 0.65, 1.9, 0.87, 0.6, 2.45, 2.65, 2.45, 2.7 };",
     "const float FILM_M_PER_UV[13] = { 3.1, 1.2, 3.1, 3.1, 3.1, 1.6, 3.1, 3.1, 1.6, 3.9, 3.9, 3.9, 3.9 };"),
    ("	vec3 painted = texture(albedo_tex, UV).rgb;",
     """	vec4 texel = texture(albedo_tex, UV);
	vec3 painted = texel.rgb;
	// strands thin out in the smaller mipmaps: a little more of them counts as hair the farther they are
	ALPHA = v_cap > 0.5 ? 1.0 : clamp(texel.a * (1.0 + 0.3 * max(textureQueryLod(albedo_tex, UV).x, 0.0)), 0.0, 1.0);
	ALPHA_SCISSOR_THRESHOLD = 0.42;
	vec3 hair_place = v_cap > 0.5 ? vec3(0.0, 0.0, -1.0) : hair_card(UV);
	float hair_step = length(vec2(dFdx(UV.y), dFdy(UV.y))) / HAIR_ROW;
	float hair_lod = textureQueryLod(albedo_tex, UV).x;
	vec3 hair = vec3(0.0);
	v_hair = vec4(0.0);
	if (hair_cards && hair_place.z >= 0.0 && !IN_SHADOW_PASS) {       // hair and beard: strands worked out here (inc/hair_strands), the paint gives colour and gaps
		hair = hair_at(hair_place, hair_step, textureLod(albedo_tex, UV, max(hair_lod, 2.0)).a);
		ALPHA = hair.x;
		ALPHA_SCISSOR_THRESHOLD = mix(0.42, clamp(hair_grain(FRAGCOORD.xy, TIME), 0.03, 0.97), hair_soft);
		painted = textureLod(albedo_tex, UV, max(hair_lod, 2.5)).rgb * (1.0 + hair_tones * hair.y);
		v_hair = vec4(normalize(TANGENT), 1.0 + hair.y * 0.5);
	}"""),
    ("varying float v_day_figure;", "varying vec4 v_hair;         // along the strands (view space); w: 0 off a hair card, else 1 and half the strand's tone\nvarying float v_day_figure;"),
    ("	NORMAL_MAP = texture(normal_tex, UV).rgb;\n", """	NORMAL_MAP = texture(normal_tex, UV).rgb;
	if (v_hair.w > 0.0) {
		NORMAL_MAP = vec3(0.5, 0.5 + 0.5 * hair.z * hair_relief, 1.0);
	}
"""),
    ("	woodcut_light(NORMAL, LIGHT, VIEW, light_color,", """	if (v_hair.w > 0.0) {
		vec2 shine = hair_light(v_hair.xyz, NORMAL, LIGHT, VIEW, (v_hair.w - 1.0) * 2.0);
		SPECULAR_LIGHT += light_color * ATTENUATION * SPECULAR_AMOUNT * (hair_shine * 0.06 * shine.x + hair_shine_deep * ALBEDO * shine.y);
		light_spec *= 0.15;
	}
	woodcut_light(NORMAL, LIGHT, VIEW, light_color,"""),
    ('#include "res://shaders/inc/viewmodel_projection.gdshaderinc"\n',
     '#include "res://shaders/inc/viewmodel_projection.gdshaderinc"\n#include "res://shaders/inc/hair_strands.gdshaderinc"\n'),
    ("uniform bool use_vertex_tint = false;",
     """uniform vec3 cloth_a : source_color = vec3(1.0);   // dye of the cloth marked in COLOR.r (tools/forge/people: recipe "tint"), white = as painted
uniform vec3 cloth_b : source_color = vec3(1.0);   // the same for COLOR.g
instance uniform vec2 gaze = vec2(0.0);            // radians the eyes are turned: to the person's left, up (after all others: the slots go by order)
const vec2 EYE_AT = vec2(0.935, 0.055);            // both eyes' round place in the atlas (tools/forge/people/strips.py EYE) ...
const float EYE_R = 0.047;                         // ... and its radius, which lies 1.6 radians from the middle of the ball
uniform bool use_vertex_tint = false;"""),
    ("	v_tint = COLOR.rgb;\n", """	v_tint = COLOR.rgb;
	if (dot(gaze, gaze) > 0.0 && distance(UV, EYE_AT) < EYE_R * 1.01) {
		UV += vec2(-gaze.x, gaze.y) * EYE_R / 1.6;    // the paint slides over the ball
	}
"""),
    ("	if (use_vertex_tint) {", "	albedo *= mix(vec3(1.0), cloth_a, v_tint.r) * mix(vec3(1.0), cloth_b, v_tint.g);\n	if (use_vertex_tint) {"),
    ("	vec3 bare = vec3(dot(albedo, GREY_W));\n", """	vec3 bare = vec3(dot(albedo, GREY_W));
	bare = min(bare * day_skin_gain, vec3(1.0));       // the dead: paler than their cloth, too
"""),
]


def main() -> None:
    for source, target in (("master_skin", "film_skin"), ("exact_skin", "film_exact_skin")):
        code = (ROOT / "shaders" / f"{source}.gdshader").read_text(encoding="utf-8")
        for old, new in SWAPS:
            if code.count(old) != 1:
                raise SystemExit(f"{source}: expected once: {old[:60]}")
            code = code.replace(old, new)
        (ROOT / "shaders" / f"{target}.gdshader").write_text(NOTE % (target, source) + code, encoding="utf-8", newline="\n")


main()
