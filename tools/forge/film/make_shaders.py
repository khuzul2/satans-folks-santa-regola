"""Writes shaders/film_skin.gdshader and film_exact_skin.gdshader from master_skin and exact_skin (trial: film-quality villager).

Run: python3 tools/forge/film/make_shaders.py. The two differ from their sources only in hair cards (alpha scissor on
albedo_tex.a), both faces drawn (open hems and hair), the dyes, the metres per UV of the 4096 atlas and the day's lift of dead skin.
"""
from pathlib import Path

ROOT = Path(__file__).resolve().parents[3]
NOTE = """// %s: trial of the film-quality villager, written by tools/forge/film/make_shaders.py from %s: do not edit.
// What differs: hair cards (alpha scissor on albedo_tex.a), both faces drawn, metres per UV of the 4096 atlas.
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
	ALPHA_SCISSOR_THRESHOLD = 0.42;"""),
    ("uniform bool use_vertex_tint = false;",
     """uniform vec3 cloth_a : source_color = vec3(1.0);   // dye of the cloth marked in COLOR.r (tools/forge/people: recipe "tint"), white = as painted
uniform vec3 cloth_b : source_color = vec3(1.0);   // the same for COLOR.g
uniform bool use_vertex_tint = false;"""),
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
