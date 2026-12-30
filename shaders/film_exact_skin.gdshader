// film_exact_skin: trial of the film-quality villager, written by tools/forge/film/make_shaders.py from exact_skin: do not edit.
// What differs: hair cards (alpha scissor on albedo_tex.a, strands from inc/hair_strands), both faces drawn, metres per UV of the 4096 atlas.
// exact_skin (trial exact cuts): master_skin plus exact wounds (shaders/inc/exact_wound.gdshaderinc). A copy of master_skin:
// whatever differs sits between "//[exact]" and "//[/exact]", with each master line it replaces as "//[master] ...".
// tests/unit/combat/test_exact_wounds.gd strips those blocks and fails when the rest is not master_skin's code, so a change
// to master_skin has to be made here too.
// Extra mesh contract: CUSTOM0 = rest position (RGB float; MeshSlicer.with_rest), because VERTEX arrives already skinned.
// The wound uniforms are on a per-body copy of the material (ExactWounds), not instance uniforms (the budget is full).
shader_type spatial;
// No DEPTH write and no back faces here: both cost the whole fill of every body (depth test too late to reject anything).
// The dark inside of a body that has been cut open is shaders/exact_inside, a next_pass that only sliced meshes get.
render_mode cull_disabled, depth_draw_opaque;

#include "res://shaders/inc/room_bounce.gdshaderinc"
//[exact]
#include "res://shaders/inc/noise.gdshaderinc"
//[/exact]
#include "res://shaders/inc/woodcut.gdshaderinc"
#include "res://shaders/inc/blood.gdshaderinc"
#include "res://shaders/inc/viewmodel.gdshaderinc"
#include "res://shaders/inc/viewmodel_projection.gdshaderinc"
#include "res://shaders/inc/hair_strands.gdshaderinc"
#include "res://shaders/inc/exact_wound.gdshaderinc"

global uniform float g_wetness;
global uniform float g_time_of_day;

instance uniform int severed_mask = 0;
instance uniform int keep_only = 0;
instance uniform vec4 wound_a = vec4(0.0);
instance uniform vec4 wound_b = vec4(0.0);
instance uniform vec4 wound_c = vec4(0.0);
instance uniform vec4 wound_d = vec4(0.0);
instance uniform vec4 wound_age = vec4(0.0);
instance uniform vec4 settle_plane = vec4(0.0, 1.0, 0.0, 0.0);   // the ground: unit normal, dot(normal, a point of it)
instance uniform vec4 settle_hip = vec4(0.0);                    // the hips; w: how far it has settled, 0..1
instance uniform vec4 settle_leg = vec4(0.0);                    // unit, hips to feet along the ground; w: untouched below this height
instance uniform vec4 settle_shape = vec4(0.24, -0.1, 0.2, 0.2); // cap height; ramp from, to (m past the hips); widening
#include "res://shaders/inc/skirt_settle.gdshaderinc"

group_uniforms base;
uniform sampler2D albedo_tex : source_color, hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D roughness_tex : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D ao_tex : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 tint : source_color = vec4(1.0);
uniform float saturation : hint_range(0.0, 1.5) = 0.6;
uniform float value_gain : hint_range(0.0, 3.0) = 1.0;
uniform float roughness : hint_range(0.0, 1.0) = 0.85;   // multiplies roughness_tex
uniform float metallic : hint_range(0.0, 1.0) = 0.0;     // mail and plate: 1.0 on a material of their own
// Iron in the body's own map (tools/forge/iron_map.py): roughness_tex.g, 1 on worn metal, less on rust. 0: the map is read as grey.
uniform float iron_amount : hint_range(0.0, 1.0) = 0.0;
uniform float iron_metallic : hint_range(0.0, 1.0) = 0.6;       // never whole: dull forged plate, dirt in its pores
uniform float iron_specular : hint_range(0.0, 1.0) = 0.5;
uniform float iron_tone : hint_range(0.0, 1.0) = 0.65;           // of its painted grey, so the sky on it does not make a plate paler than wool
uniform float iron_wear_roughness : hint_range(0.0, 1.0) = 0.72;   // worn cloth goes dull, a rubbed plate only a little
// Embers in a burnt hide: roughness_tex.b, 1 where fire sits in a crack. 0: the blue channel is never used.
uniform float ember_amount : hint_range(0.0, 4.0) = 0.0;
uniform float ember_energy = 3.0;       // times the painted colour
uniform float specular : hint_range(0.0, 1.0) = 0.4;
uniform float normal_scale : hint_range(0.0, 2.0) = 1.0;
uniform float ao_strength : hint_range(0.0, 1.0) = 1.0;
uniform vec3 cloth_a : source_color = vec3(1.0);   // dye of the cloth marked in COLOR.r (tools/forge/people: recipe "tint"), white = as painted
uniform vec3 cloth_b : source_color = vec3(1.0);   // the same for COLOR.g
instance uniform vec4 gaze = vec4(0.0);            // radians the eyes are turned: to the person's left, up; zw: 1 for a light iris, of the eyes and of the one marked in COLOR.b (after all others: the slots go by order)
const vec2 EYE_AT = vec2(0.935, 0.055);            // both eyes' round place in the atlas (tools/forge/people/strips.py EYE) ...
const float EYE_R = 0.047;                         // ... and its radius, which lies 1.6 radians from the middle of the ball
uniform bool use_vertex_tint = false;   // multiply by COLOR.rgb (bodies forged with COLOR_0 can skip the albedo bake)
group_uniforms;

group_uniforms skin;
uniform float sss_strength : hint_range(0.0, 1.0) = 0.22;   // warm light wrapped round the terminator
uniform float sss_wrap : hint_range(0.05, 1.0) = 0.45;
uniform vec3 sss_color : source_color = vec3(0.62, 0.20, 0.12);
uniform float porosity : hint_range(0.0, 1.0) = 0.6;        // rain darkens cloth and skin by g_wetness x porosity
// rain also lays a water film on the surface: it keeps a wet figure apart from the wet wall behind it at night (not on a stain)
uniform float wet_albedo : hint_range(0.0, 1.0) = 0.7;          // albedo factor of a soaked surface
uniform float wet_albedo_day : hint_range(0.0, 1.0) = 0.2;      // ... by day: soaked wool is dark
uniform float wet_film_day : hint_range(0.0, 1.0) = 0.15;       // share of the film left by day: whole, it turned people into pale stone
uniform float wet_film_specular : hint_range(0.0, 1.0) = 1.0;   // the moon on the film; above real water (about 0.25), for readability
uniform float wet_film_lamp : hint_range(0.0, 1.0) = 0.4;       // share of the film's shine under lamps close up: full shine reads as brass there
uniform float wet_film_porosity : hint_range(0.01, 1.0) = 0.75; // porosity that takes the full film; less porous takes less, eyes (0) none
uniform float wet_film_break : hint_range(0.0, 1.0) = 0.35;      // share of the film lost in the dry patches close up, so highlights break up
uniform float wet_film_near = 2.0;   // metres: up to here the two above apply in full
uniform float wet_film_far = 5.0;    // metres: from here the film is whole under every light, to keep wet figures readable
uniform float wet_film_roughness : hint_range(0.0, 1.0) = 0.65;  // roughness factor under the film: broad, so cloth does not look polished
uniform float wear_amount : hint_range(0.0, 1.0) = 0.5;     // UV2.y: dirt and scuffing where the forge painted wear
uniform vec3 wear_color : source_color = vec3(0.035, 0.028, 0.022);
// By day the black-and-white grade left faces darker than the ground behind them: bare skin (head and hands, by the hue of
// the painted albedo; not the forearms, whose segments are mostly sleeve) is lifted while the day lasts. And by day a lamp
// casts a paler light on a whole figure (never the player's own arms): in colour on some parts only it left grey faces on
// orange cloth and bands across sleeves, and in colour everywhere orange patches that read as blood. Nothing changes at
// night (MOOD-1; in the colour table the timber and mud of the same hue would rise too).
uniform float skin_day_gain : hint_range(1.0, 4.0) = 1.7;          // linear albedo factor
uniform float skin_day_lamp_grey : hint_range(0.0, 1.0) = 0.8;     // share of a lamp's colour that a figure loses by day
// by day a stain keeps its bright tones for the grade; under a lamp at full share it read as flat red paint
uniform float blood_day_lamp : hint_range(0.0, 1.0) = 0.3;
uniform vec3 stump_color : source_color = vec3(0.17, 0.018, 0.02);  // raw flesh of a cut
uniform vec3 stump_bone : source_color = vec3(0.62, 0.55, 0.42);
group_uniforms;

// People by day, after the owner's reference (VIS-29): grey felted wool a step or two lighter with a weave that reads,
// a faint warmth in the skin of the living, a trace of brown in leather. Where is what comes from <id>_mask.png
// (tools/forge/cloth_mask.py). It has its own day fade (people_day_factor), exactly 0 from 19:00 on, so the approved
// night is not touched; nothing on the player's arms, and no mask read at all on a material without the two switches. Of the chromas only the ratios of their linear channels count: the grade's own grey of the
// painted colour is kept (GREY_W, content/light/mood_tuning.tres), so no tone moves with the hue. The chromas are far
// stronger than what is meant to be seen because the grade takes most of a colour away again.
group_uniforms people_day;
uniform sampler2D mask_tex : hint_default_black, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float day_cloth : hint_range(0.0, 1.0) = 0.0;          // 1: the cloth of this body is treated
uniform float day_warmth : hint_range(-1.0, 1.0) = 0.0;        // 1: a living person; -1: cold grey skin (the dead); 0: as painted
uniform vec3 day_skin_chroma : source_color = vec3(1.0, 0.75, 0.59);
uniform vec3 day_leather_chroma : source_color = vec3(1.0, 0.78, 0.56);
uniform float day_leather_gain : hint_range(1.0, 8.0) = 6.0;   // belts and bags were near black, where the grade keeps no colour
uniform float day_leather_top : hint_range(0.02, 0.4) = 0.055;  // the grey they are lifted towards and never pass: under the wool
uniform float day_hand_warmth : hint_range(0.0, 1.0) = 0.75;   // of the face's warmth on the hands
uniform vec3 day_brass_chroma : source_color = vec3(1.0, 0.89, 0.61);
uniform float day_cloth_gain : hint_range(0.0, 3.0) = 1.0;     // over the tone steps of the mask
uniform float day_nap_rim : hint_range(0.0, 3.0) = 0.8;        // soft light on the nap where the cloth turns away
uniform float day_skin_gain : hint_range(1.0, 3.0) = 1.0;       // the living: skin is the brightest thing of a person
uniform float day_skin_top : hint_range(0.1, 1.0) = 0.62;       // lifted skin stays under this (about 0.55 on screen at noon)
uniform float day_blotch : hint_range(0.0, 1.0) = 0.7;          // share of the large blotches taken out of the wool
uniform bool own_arms = false;                                   // the player's arms: held things, and still a person by day
group_uniforms;

// Skin up close, the living only (day_warmth above 0; head and hands): pores and oily patches on bare skin, and wet eyes (the
// head's part without any class in the mask). skin_sheen scales all of it; 0 leaves the surface as it was.
group_uniforms sheen;
uniform float skin_sheen : hint_range(0.0, 1.0) = 1.0;
uniform vec2 sheen_fade_m = vec2(4.0, 7.0);                        // metres: whole up to the first, gone from the second
uniform float pore_per_m = 420.0;
uniform float pore_contrast : hint_range(0.0, 1.0) = 0.5;         // albedo from the darkest pore to the lightest
uniform float oil_per_m = 28.0;                                    // patches of oil on brow, nose and cheeks
uniform float skin_rough : hint_range(0.0, 1.0) = 0.7;            // roughness of dry skin ...
uniform float skin_oil_gloss : hint_range(0.0, 1.0) = 0.15;        // ... less this where oil lies
uniform float skin_pore_rough : hint_range(0.0, 1.0) = 0.25;       // ... and broken up by the pores
uniform vec2 skin_rough_range = vec2(0.45, 0.9);
uniform float skin_spec : hint_range(0.0, 1.0) = 0.3;
uniform vec2 grime_per_m = vec2(20.0, 170.0);                      // soot and dirt on bare skin: soft smears of about 5 cm, broken up by specks ...
uniform float skin_grime : hint_range(0.0, 1.0) = 0.55;            // ... that take this much of its light, most in the creases
uniform vec2 skin_grime_from = vec2(0.3, 0.85);
uniform float skin_grime_rough : hint_range(0.0, 1.0) = 0.85;
uniform float eye_rough : hint_range(0.0, 1.0) = 0.12;
uniform float eye_spec : hint_range(0.0, 1.0) = 0.6;
uniform float eye_iris : hint_range(0.0, 1.0) = 0.22;              // painted for the day sky, eyes were pale as skin under a lamp
uniform vec3 eye_pale : source_color = vec3(0.34, 0.46, 0.60);     // the iris of those with light eyes (gaze.zw)
uniform float eye_white : hint_range(0.0, 1.0) = 0.75;
uniform float eye_pupil : hint_range(0.0, 0.4) = 0.16;             // radians: wide, as in the dark
uniform vec3 eye_glint = vec3(1.7, 900.0, 0.8);                    // strength, sharpness, how far it is drawn to the middle of the eye
uniform vec3 by_fire = vec3(0.36, 0.48, 0.12);                     // share of the lamps' light and of its bounce that hair takes, that eyes take; grey in it
uniform float eye_albedo : hint_range(0.0, 1.0) = 0.7;             // albedo factor: a wet eye is darker than its paint
group_uniforms;

// metres of surface per unit of UV, by segment, on the forged bodies: scales the rain patches to one size on torso and limbs
const float FILM_M_PER_UV[13] = { 3.1, 1.2, 3.1, 3.1, 3.1, 1.6, 3.1, 3.1, 1.6, 3.9, 3.9, 3.9, 3.9 };
const float FILM_PATCHES_PER_M = 14.0;

// share of master_skin's round blood splats that stays round an exact wound: at full size they read as paint over it
//[exact]
uniform float ew_splat_keep : hint_range(0.0, 1.0) = 0.45;

varying vec3 v_rest;
//[/exact]
varying float v_wear;
//[exact]
varying float v_gear;       // 1 on rigid gear (COLOR.a, MeshSlicer.with_rest): no flesh wound, no blood run
//[/exact]
varying float v_cap;
varying vec3 v_tint;
varying vec3 v_obj_pos;
varying vec3 v_obj_n;
varying vec3 v_world_n;
varying float v_specular;   // this fragment's SPECULAR: light() cannot read it
varying float v_film;       // how much rain film lies on this fragment
varying float v_blood_lamp;   // by day, on a stain: the share of a lamp's light it takes, with the weave in it
varying float v_film_lamp;  // the lamps' share of it
varying float v_skin_day;  // 0-1: bare skin by day
varying vec4 v_hair;         // along the strands (view space); w: 0 off a hair card, else 1 and half the strand's tone
varying float v_eye;         // 0-1: an eyeball
varying float v_day_figure;  // 0-1: by day, not the player's own: lamps cast a paler light

bool seg_hidden(int seg, int sev, int keep) {
	bool gone = ((sev >> seg) & 1) == 1;
	if (keep != 0 && ((keep >> seg) & 1) == 0) {
		gone = true;
	}
	return gone;
}

void vertex() {
	int sev = severed_mask;
	int keep = keep_only;
	int seg = clamp(int(floor(UV2.x * 16.0)), 0, 15);
	bool cap = UV2.y > 0.95;
	bool hide = seg_hidden(seg, sev, keep);
	if (cap && !hide) {
		int partner = clamp(int(floor((UV2.y - 1.0) * 16.0)), 0, 15);
		hide = !seg_hidden(partner, sev, keep);   // a cap shows only where its partner is gone
	}
	if (hide) {
		VERTEX = vec3(0.0);
	}
	v_cap = cap ? 1.0 : 0.0;
	v_tint = COLOR.rgb;
	if (dot(gaze.xy, gaze.xy) > 0.0 && distance(UV, EYE_AT) < EYE_R * 1.01) {
		UV += vec2(-gaze.x, gaze.y) * EYE_R / 1.6;    // the paint slides over the ball
	}
	//[exact]
	v_gear = 1.0 - step(0.5, COLOR.a);
	//[/exact]
	v_wear = cap ? 0.0 : clamp(UV2.y / 0.9, 0.0, 1.0);
	//[exact]
	v_rest = CUSTOM0.xyz;
	//[/exact]
	v_obj_pos = VERTEX;
	v_obj_n = NORMAL;
	if (settle_hip.w > 0.0 && !hide) {
		skirt_settle(MODEL_MATRIX, seg, VERTEX, NORMAL, TANGENT, BINORMAL);   // a dead woman's skirt sags (P3-71)
	}
	v_world_n = normalize(mat3(MODEL_MATRIX) * NORMAL);
	if (vm_params.x > 0.0) {
		PROJECTION_MATRIX = viewmodel_projection(PROJECTION_MATRIX, MODELVIEW_MATRIX, VERTEX, vm_params);
	}
}

float luma3(vec3 c) {
	return dot(c, vec3(0.2126, 0.7152, 0.0722));
}

const float MASK_GAIN_MAX = 6.0;                          // cloth_mask.py GAIN_MAX
const vec3 GREY_W = vec3(0.04, 0.56, 0.40);               // MoodTuning.grey_weights
const float BLOTCH_MID_M = 0.016;                         // the blotches taken out lie between this and four times this
const float BLOTCH_NEAR_M = 3.0;                          // from here the correction fades out
const float BLOTCH_FAR_M = 4.5;                           // and is gone: the pixels are as large as the blotches

// `c` in the hue of `chroma`, its grade-grey unchanged.
vec3 hued(vec3 c, vec3 chroma) {
	return chroma * (dot(c, GREY_W) / max(dot(chroma, GREY_W), 0.0001));
}

// 0-1: paint that is meant to stay red (lashes, sores, raw flesh).
float red_paint(vec3 c) {
	float hi = max(c.r, max(c.g, c.b));
	float span = hi - min(c.r, min(c.g, c.b));
	return step(hi, c.r) * smoothstep(0.62, 0.75, span / max(hi, 0.0001)) * step(c.g, c.b * 1.6 + 0.004);
}

// The painted albedo of a person as the day shows it (VIS-29). `day` 0-1, `turn` 1 - |N.V|, `part` the segment.
void people_day(vec4 cls, float day, float turn, int part, float calm, inout vec3 albedo, inout float rough, inout float spec) {
	// a body greyed through `tint` (the borrowed villager skins of the fodder that stands in for the Struck) is cold
	float warmth = all(greaterThan(tint.rgb, vec3(0.99))) ? day_warmth : -abs(day_warmth);
	float living = step(0.001, warmth);
	float keep = 1.0 - red_paint(albedo);
	// hands wear no cloth: a grey fleck of the paint there counts as skin on the living
	bool hand = part == 5 || part == 8;
	float cloth = hand ? 0.0 : smoothstep(0.02, 0.12, cls.r) * day_cloth * day * keep;
	if (cloth > 0.0) {
		vec3 felt = vec3(dot(albedo, GREY_W)) * max(cls.r * MASK_GAIN_MAX, 0.7) * day_cloth_gain * (cls.a * 2.0)
				* (1.0 + day_nap_rim * turn * turn * turn);
		felt *= calm;
		albedo = mix(albedo, felt, cloth);
		rough = mix(rough, max(rough, 0.95), cloth);
		spec *= 1.0 - 0.5 * cloth;
	}
	float flecks = (hand && warmth > 0.0) ? step(0.02, cls.r) : 0.0;
	float skin = smoothstep(0.25, 0.75, max(cls.g, flecks)) * day * keep * abs(warmth);
	skin *= (warmth > 0.0 && hand) ? day_hand_warmth : 1.0;
	// pale skin times a warm chroma passes 1 in red: held there
	vec3 bare = vec3(dot(albedo, GREY_W));
	bare = min(bare * day_skin_gain, vec3(1.0));       // the dead: paler than their cloth, too
	if (warmth > 0.0) {
		// lifted, then eased under day_skin_top (soft, so dirt and shadows stay); never below what the chroma alone gives
		vec3 lifted = hued(albedo, day_skin_chroma) * day_skin_gain;
		float x = max(max(lifted.r, max(lifted.g, lifted.b)), 0.0001);
		float eased = x / pow(1.0 + pow(x / day_skin_top, 4.0), 0.25);
		bare = min(lifted * (max(eased, min(x / day_skin_gain, 1.0)) / x), vec3(1.0));
	}
	albedo = mix(albedo, bare, skin);
	// no fittings on the lower arms and hands: a yellow fleck there is paint, not brass
	bool arm = hand || part == 4 || part == 7;
	float brass = arm ? 0.0 : smoothstep(0.25, 0.45, cls.b) * (1.0 - smoothstep(0.55, 0.75, cls.b));
	float leather = smoothstep(0.55, 0.85, cls.b);
	// the living only: the dead and the straw man keep their straps as painted
	float dull = max(dot(albedo, GREY_W), 0.0001);
	float up = dull * day_leather_gain;
	float tone = max(up / sqrt(1.0 + pow(up / day_leather_top, 2.0)), dull);
	albedo = mix(albedo, hued(albedo, day_leather_chroma) * (tone / dull), leather * living * day_cloth * day * keep);
	albedo = mix(albedo, hued(albedo, day_brass_chroma), brass * living * day);
}

// 0-1: does this painted (linear) albedo look like skin: warm, hue 12-38 degrees, saturation 0.2-0.6 as displayed.
float skin_like(vec3 linear_color) {
	vec3 c = pow(max(linear_color, vec3(0.0)), vec3(1.0 / 2.2));
	float hi = max(c.r, max(c.g, c.b));
	float span = hi - min(c.r, min(c.g, c.b));
	if (hi <= 0.0 || c.r < c.g || c.g < c.b) {
		return 0.0;
	}
	float hue = 60.0 * (c.g - c.b) / max(span, 0.0001);
	float sat = span / hi;
	return smoothstep(8.0, 14.0, hue) * (1.0 - smoothstep(36.0, 42.0, hue))
			* smoothstep(0.17, 0.23, sat) * (1.0 - smoothstep(0.58, 0.64, sat));
}

// The people's day: whole until late afternoon, gone at 19:00 when the night begins (the old skin lift keeps its own).
float people_day_factor(float hour) {
	return smoothstep(5.2, 7.5, hour) * (1.0 - smoothstep(17.5, 19.0, hour));
}

void fragment() {
	float dist = length(VERTEX);
	float fade = woodcut_fade(dist);
	vec3 P = v_obj_pos;
	vec3 dPx = dFdx(P);
	vec3 dPy = dFdy(P);
	vec3 w3 = woodcut_weights(normalize(v_obj_n), 4.0);

	vec4 texel = texture(albedo_tex, UV);
	vec3 painted = texel.rgb;
	// strands thin out in the smaller mipmaps: a little more of them counts as hair the farther they are
	ALPHA = v_cap > 0.5 ? 1.0 : clamp(texel.a * (1.0 + 0.3 * max(textureQueryLod(albedo_tex, UV).x, 0.0)), 0.0, 1.0);
	ALPHA_SCISSOR_THRESHOLD = 0.42;
	vec3 hair_place = v_cap > 0.5 ? vec3(0.0, 0.0, -1.0) : hair_card(UV);
	float hair_step = length(vec2(dFdx(UV.y), dFdy(UV.y))) / HAIR_ROW;
	float hair_lod = textureQueryLod(albedo_tex, UV).x;
	vec3 hair = vec3(0.0);
	v_hair = vec4(0.0);
	v_eye = 0.0;
	if (hair_cards && hair_place.z >= 0.0 && !IN_SHADOW_PASS) {       // hair and beard: strands worked out here (inc/hair_strands), the paint gives colour and gaps
		hair = hair_at(hair_place, hair_step, textureLod(albedo_tex, UV, max(hair_lod, 2.0)).a);
		ALPHA = hair.x;
		ALPHA_SCISSOR_THRESHOLD = mix(0.42, clamp(hair_grain(FRAGCOORD.xy, TIME), 0.03, 0.97), hair_soft);
		painted = textureLod(albedo_tex, UV, max(hair_lod, 2.5)).rgb * (1.0 + hair_tones * hair.y);
		v_hair = vec4(normalize(TANGENT), 1.0 + hair.y * 0.5);
	}
	vec3 albedo = painted * tint.rgb;
	albedo *= mix(vec3(1.0), cloth_a, v_tint.r) * mix(vec3(1.0), cloth_b, v_tint.g);
	if (use_vertex_tint) {
		albedo *= v_tint;
	}
	float l = luma3(albedo);
	albedo = mix(vec3(l), albedo, saturation) * value_gain;
	vec3 surface = texture(roughness_tex, UV).rgb;
	float rough = clamp(surface.r * roughness, 0.04, 1.0);
	float iron = surface.g * iron_amount;
	float ao_v = texture(ao_tex, UV).r;
	float spec = mix(specular, iron_specular, iron);
	float metal = max(metallic, iron_metallic * iron);
	albedo *= mix(1.0, iron_tone, iron);

	// wear: dirt and scuffing in the zones the forge painted (knees, elbows, hems, soles)
	float wear = v_wear * wear_amount;
	albedo = mix(albedo, wear_color * (0.7 + 0.6 * nz_value(P.xy * 31.0 + P.z * 17.0)), wear * 0.55);
	rough = mix(rough, mix(0.95, iron_wear_roughness, iron), wear);
	metal *= 1.0 - wear;

	// bare skin by day (segments: 1 head, 5 and 8 hands); never the player's own
	int part = int(UV2.x * 16.0);
	float bare = float(part == 1 || part == 5 || part == 8) * float(vm_params.x <= 0.0 && v_cap < 0.5);
	float day_k = smoothstep(5.2, 7.5, g_time_of_day) * (1.0 - smoothstep(18.0, 20.0, g_time_of_day));
	v_skin_day = bare * day_k * skin_like(painted);
	albedo *= mix(1.0, skin_day_gain, v_skin_day);
	v_day_figure = day_k * float(vm_params.x <= 0.0);
	float day_blood = 0.0;       // 0-1: blood here takes its day colours (people's cloth, never skin)
	float weave = 1.0;
	// uniforms only in the condition: animals, demons, shades, the player's arms and every body at night read no mask
	if ((vm_params.x <= 0.0 || own_arms) && (day_cloth > 0.0 || day_warmth != 0.0) && people_day_factor(g_time_of_day) > 0.0) {
		float day = people_day_factor(g_time_of_day) * float(v_cap < 0.5);
		vec4 cls = texture(mask_tex, UV);
		// cloth and leather only: not skin, not the hands, not an eyeball (the head's part without any class)
		float other = float(part == 5 || part == 8 || (part == 1 && max(cls.r, cls.b) < 0.02));
		day_blood = day * (1.0 - smoothstep(0.25, 0.75, cls.g)) * (1.0 - other);
		// the paint's blotches between about 2 and 6 cm, partly evened out; the finer weave and the broad folds stay.
		// Read at levels fixed in metres of the body, and only well inside one garment, or the neighbours would bleed in
		float calm = 1.0;
		float close = 1.0 - smoothstep(BLOTCH_NEAR_M, BLOTCH_FAR_M, dist);
		if (close > 0.0 && cls.r > 0.0) {
			float texels_per_m = float(textureSize(albedo_tex, 0).x) / FILM_M_PER_UV[clamp(part, 0, 12)];
			float lod = max(log2(BLOTCH_MID_M * texels_per_m), 0.0);
			float mid = dot(textureLod(albedo_tex, UV, lod).rgb, GREY_W);
			float wide = dot(textureLod(albedo_tex, UV, lod + 2.0).rgb, GREY_W);
			// the mask is half the albedo's size: one level lower is the same patch of body
			float inside = 1.0 - smoothstep(0.04, 0.12, abs(textureLod(mask_tex, UV, lod + 1.0).r - cls.r));
			calm = pow(clamp(wide / max(mid, 0.0001), 0.7, 1.4), day_blotch * close * inside);
			weave = mix(1.0, clamp(dot(painted, GREY_W) / max(mid, 0.0001), 0.75, 1.25), close);
		}
		// no nap rim on a fold that faces the sky: seen edge-on it showed as a pale sliver on the shoulder
		float sky = smoothstep(0.5, 0.85, (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).y);
		people_day(cls, day, (1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0)) * (1.0 - sky), part, calm, albedo, rough, spec);
	}

	// stump cap: raw flesh with a pale bone disc in the middle of the cut
	if (v_cap > 0.5) {
		float mott = nz_fbm2(P.xz * 27.0 + P.y * 19.0);
		vec3 flesh = stump_color * (0.55 + 0.9 * mott);
		float cx = nz_fbm2(P.xy * 40.0 + P.z * 23.0);
		albedo = mix(flesh, stump_bone * 0.5 * (0.7 + 0.5 * cx), smoothstep(0.62, 0.7, nz_fbm2(P.zy * 17.0 + P.x * 13.0)) * 0.55);
		rough = 0.35;
		metal = 0.0;
	}

	// blood: raw cuts are always bloody; skin and cloth hold it at the wound splats and the runs below them
	float blood_cov = 0.0;
	if (v_cap > 0.5) {
		float cap_spec_k = 1.0;
		blood_cov = blood_apply(P, 0.5, max(blood_amount, 0.45), blood_dry, 1.0, 0.0, albedo, rough, cap_spec_k);
		spec *= cap_spec_k;
		// a raw stump takes the soft sheen of the blood on cloth: glossier, it glinted white, brighter than a lamp-lit wall
		rough = max(rough, blood_soak_roughness_wet);
		spec = min(spec, blood_soak_specular_wet);
	} else if (blood_amount > 0.003) {
		//[exact]
		//[master] blood_cov = blood_apply_splats(P, blood_amount, blood_dry, wound_a, wound_b, wound_c, wound_d, wound_age,
		//[master] day_blood, weave,
		//[master] vec3(UV * FILM_M_PER_UV[clamp(part, 0, 12)], 1.0 - smoothstep(BLOTCH_NEAR_M, BLOTCH_FAR_M, dist)), albedo, rough, spec);
		float keep = wound_count > 0 ? ew_splat_keep : 1.0;
		blood_cov = blood_apply_splats(P, blood_amount * mix(1.0, 0.6, float(wound_count > 0)), blood_dry, vec4(wound_a.xyz, wound_a.w * keep),
				vec4(wound_b.xyz, wound_b.w * keep), vec4(wound_c.xyz, wound_c.w * keep), vec4(wound_d.xyz, wound_d.w * keep), wound_age,
				day_blood, weave,
				vec3(UV * FILM_M_PER_UV[clamp(part, 0, 12)], 1.0 - smoothstep(BLOTCH_NEAR_M, BLOTCH_FAR_M, dist)), albedo, rough, spec);
		//[/exact]
	}

	metal *= 1.0 - blood_cov;

	// rain: darker, glossier
	float wet = clamp(g_wetness * porosity, 0.0, 1.0);
	float red_here = blood_cov * day_blood;      // darkened by rain or ink, the stain would fall out of the red window
	albedo *= mix(1.0, mix(wet_albedo, wet_albedo_day, v_day_figure), wet * (1.0 - red_here));
	v_blood_lamp = 1.0;
	if (red_here > 0.0) {
		// threads about 5 mm, gone with distance: the lit stain keeps the cloth's grain and no flat face
		float grain = (nz_value(UV * FILM_M_PER_UV[clamp(part, 0, 12)] * 200.0) - 0.5) * (1.0 - smoothstep(BLOTCH_NEAR_M, BLOTCH_FAR_M, dist));
		v_blood_lamp = mix(1.0, blood_day_lamp * weave * weave * (1.0 + grain * 1.6), red_here);
	}
	// no film on a stain, nor on the player's own hands (viewmodel): rain must never make those brighter
	float film = clamp(g_wetness, 0.0, 1.0) * (1.0 - blood_cov) * float(vm_params.x <= 0.0);
	film *= clamp(porosity / wet_film_porosity, 0.0, 1.0);
	film *= mix(1.0, wet_film_day, v_day_figure);
	float near = 1.0 - smoothstep(wet_film_near, wet_film_far, dist);
	if (film * near > 0.0) {
		// from the UV, not from P: VERTEX arrives skinned, so patches taken from it would slide over a moving figure
		vec2 at = UV * FILM_M_PER_UV[clamp(int(UV2.x * 16.0), 0, 12)] * FILM_PATCHES_PER_M;
		film *= 1.0 - near * wet_film_break * (1.0 - smoothstep(0.25, 0.75, nz_fbm2(at + 7.1)));
	}
	rough *= mix(1.0 - 0.3 * wet, wet_film_roughness, film);

	// exact wounds, in rest space. The frame that carries rest-space directions into view space comes from the screen
	// derivatives of both positions, so it follows the skinning.
	//[exact]
	//[master] float ink = ink_crevice * (1.0 - smoothstep(0.2, 0.75, ao_v)) * fade * (1.0 - red_here);
	EwOut ew = EwOut(albedo, rough, spec, 0.0, 0.0, 0.0, vec3(0.0));
	vec3 dv1 = vec3(0.0);
	vec3 dv2 = vec3(0.0);
	vec3 dr1 = vec3(0.0);
	vec3 dr2 = vec3(0.0);
	bool ew_here = false;
	if (wound_count > 0 || ew_blot_count > 0) {   // a uniform branch, so the screen derivatives stay well defined
		dv1 = dFdx(VERTEX);
		dv2 = dFdy(VERTEX);
		dr1 = dFdx(v_rest);
		dr2 = dFdy(v_rest);
		ew_here = v_cap < 0.5 && blood_mask_scale > 0.001 && ew_near(v_rest);   // gear takes only what its wound allows
	}
	if (ew_here) {
		float g11 = dot(dv1, dv1);
		float g12 = dot(dv1, dv2);
		float g22 = dot(dv2, dv2);
		float det = g11 * g22 - g12 * g12;
		vec4 view_t = vec4(0.0, 0.0, 0.0, 1.0);
		if (det > 1e-20) {
			float b1v = dot(VIEW, dv1);
			float b2v = dot(VIEW, dv2);
			vec3 t_rest = dr1 * ((g22 * b1v - g12 * b2v) / det) + dr2 * ((g11 * b2v - g12 * b1v) / det);
			view_t = vec4(t_rest, abs(dot(VIEW, NORMAL)));   // the smooth normal: the facet's would step at its edges
		}
		float aa = max(length(dr1), length(dr2)) * 0.75;
		// a person's own class mask says where the skin is (the painted hue took brown wool for skin); others by hue
		float bare_k = day_cloth > 0.0 || day_warmth != 0.0 ? smoothstep(0.25, 0.75, textureLod(mask_tex, UV, 1.0).g) : skin_like(painted);
		ew_apply(v_rest, aa, view_t, v_gear > 0.5, bare_k, ew);
		albedo = ew.albedo;
		rough = ew.rough;
		spec = ew.spec;
		film *= 1.0 - ew.cover;
		metal *= 1.0 - ew.cover;
		ao_v = mix(ao_v, 1.0, ew.cover);
		// a club's red by day: at a lamp's full share it was a flat patch of paint
		float ew_red = ew.blunt * smoothstep(2.0, 6.0, albedo.r / max(albedo.g, 0.0005)) * v_day_figure;
		v_blood_lamp = mix(v_blood_lamp, blood_day_lamp, ew_red);
	}

	// crevice ink: AO map, up close only (woodcut)
	float ink = ink_crevice * (1.0 - smoothstep(0.2, 0.75, ao_v)) * fade * (1.0 - ew.cover) * (1.0 - red_here);
	//[/exact]
	albedo = mix(albedo, ink_color, clamp(ink * 1.6, 0.0, 1.0));

	//[exact]
	if (ew.cover > 0.0 && dot(ew.grad, ew.grad) > 1e-6) {
		// surface gradient (Mikkelsen) of the wound's height profile
		vec3 r1 = cross(dv2, NORMAL);
		vec3 r2 = cross(NORMAL, dv1);
		float det_n = dot(dv1, r1);
		vec3 sg = sign(det_n) * (dot(ew.grad, dr1) * r1 + dot(ew.grad, dr2) * r2);
		NORMAL = normalize(abs(det_n) * NORMAL - sg);
	}
	//[/exact]
	// skin sheen and wet eyes: the living, up close; the dead, monsters, caps and the player's arms keep their surface
	float face_near = float(vm_params.x <= 0.0 && v_cap < 0.5 && day_warmth > 0.0 && (part == 1 || part == 5 || part == 8))
			* (1.0 - smoothstep(sheen_fade_m.x, sheen_fade_m.y, dist)) * skin_sheen;
	//[exact]
	face_near *= 1.0 - ew.cover;    // a wound keeps its own surface
	//[/exact]
	if (face_near > 0.0) {
		vec4 kind = texture(mask_tex, UV);
		float flesh = smoothstep(0.4, 0.8, kind.g) * face_near * (1.0 - blood_cov);
		vec2 m = UV * FILM_M_PER_UV[clamp(part, 0, 12)];
		float pores = nz_fbm2(m * pore_per_m);
		float oil = nz_fbm2(m * oil_per_m + 3.7);
		albedo *= mix(1.0, 1.0 + pore_contrast * (pores - 0.5), flesh);
		rough = mix(rough, clamp(skin_rough - skin_oil_gloss * oil + skin_pore_rough * (pores - 0.5), skin_rough_range.x, skin_rough_range.y), flesh);
		float smear = mix(nz_fbm2(m * grime_per_m.x + 11.3), nz_fbm2(m * grime_per_m.y + 5.1), 0.45);
		float dirt = smoothstep(skin_grime_from.x, skin_grime_from.y, smear + 0.6 * (1.0 - ao_v)) * flesh;
		albedo *= 1.0 - skin_grime * dirt;
		rough = mix(rough, skin_grime_rough, dirt);
		spec = mix(spec, skin_spec, flesh);
		float eye = float(part == 1) * (1.0 - smoothstep(0.02, 0.1, max(kind.r, max(kind.g, kind.b)))) * face_near * (1.0 - smoothstep(0.05, 0.2, iron));      // a helmet is no eye
		rough = mix(rough, eye_rough, eye);
		spec = mix(spec, eye_spec, eye);
		albedo *= mix(1.0, eye_albedo, eye);
		vec2 ball = (UV - EYE_AT) / EYE_R * 1.6;                           // radians from the middle of the pupil
		float r = length(ball);
		if (eye > 0.0 && r < 1.65) {     // an eye that sees, for the milky ones lie elsewhere: a wide pupil, a dark ring, the shadow of the upper lid
			float ring = smoothstep(0.28, 0.41, r) * (1.0 - smoothstep(0.41, 0.50, r));
			float iris = 1.0 - smoothstep(0.40, 0.46, r);
			float tone = mix(eye_white * mix(1.0, 0.6, smoothstep(0.5, 0.95, r)), eye_iris, iris);
			float light_iris = v_tint.b > 0.5 ? gaze.w : gaze.z;      // no varying of its own: Vulkan has 32, and wounded bodies use them all
			vec3 pale = eye_pale * clamp(0.45 + 2.2 * luma3(albedo), 0.5, 1.1);      // the painted strands in it
			albedo = mix(albedo, pale / eye_iris, eye * light_iris * iris);
			tone *= (1.0 - 0.55 * ring) * (1.0 - 0.97 * (1.0 - smoothstep(eye_pupil, eye_pupil + 0.045, r)));
			albedo *= mix(1.0, tone * mix(1.0, 0.45, smoothstep(0.05, -0.5, ball.y)), eye);
			v_eye = eye;
		}
	}

	NORMAL_MAP = texture(normal_tex, UV).rgb;
	if (v_hair.w > 0.0) {
		NORMAL_MAP = vec3(0.5, 0.5 + 0.5 * hair.z * hair_relief, 1.0);
	}
	//[exact]
	//[master] NORMAL_MAP_DEPTH = normal_scale;
	NORMAL_MAP_DEPTH = normal_scale * (1.0 - ew.open);
	//[/exact]
	ALBEDO = albedo;
	ROUGHNESS = rough;
	METALLIC = metal;
	SPECULAR = spec;
	v_specular = spec;
	v_film = film;
	v_film_lamp = mix(1.0, wet_film_lamp, near);
	AO = mix(1.0, ao_v, ao_strength);
	AO_LIGHT_AFFECT = 0.6;

	// embers: they breathe slowly and not as one; none on a stump cap, blood on top dims them
	if (ember_amount > 0.0) {
		float ember_phase = dot(v_obj_pos, vec3(3.1, 4.7, 2.3));
		float ember_breath = 1.0 + 0.15 * sin(TIME * 1.7 + ember_phase) + 0.1 * sin(TIME * 0.67 + ember_phase * 1.9);   // 0.75 to 1.25
		//[exact]
		//[master] float ember_bare = float(v_cap < 0.5) * (1.0 - 0.7 * blood_cov);
		float ember_bare = float(v_cap < 0.5) * (1.0 - 0.7 * max(blood_cov, ew.cover)) * (1.0 - ew.open);
		//[/exact]
		EMISSION += painted * (surface.b * ember_amount * ember_breath * ember_energy * ember_bare);
	}

	{       // the room's bounced light in place of a part of the flat ambient light; the lamps' own light stays as it was
		vec2 nm = NORMAL_MAP.xy * 2.0 - 1.0;
		vec3 bent = normalize((TANGENT * nm.x + BINORMAL * nm.y) * NORMAL_MAP_DEPTH + NORMAL * sqrt(max(1.0 - dot(nm, nm), 0.09)));
		vec4 room = room_bounce((INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz, mat3(INV_VIEW_MATRIX) * bent);
		if (v_hair.w + v_eye > 0.0) {
			room.rgb = mix(room.rgb, vec3(luma3(room.rgb)), by_fire.z * min(v_hair.w, 1.0)) * (v_hair.w > 0.0 ? by_fire.x : mix(1.0, by_fire.y, v_eye));
		}
		if (room != vec4(0.0, 0.0, 0.0, 1.0)) {
			EMISSION += ALBEDO * (1.0 - METALLIC) * ao_v * room.rgb;
			AO_LIGHT_AFFECT = AO_LIGHT_AFFECT * (1.0 - AO) / max(1.0 - AO * room.w, 0.0001);
			AO *= room.w;
		}
	}

	v_hatch = vec4(0.0);
	if (hatch_strength > 0.001 && fade > 0.01) {
		//[exact]
		//[master] v_hatch = woodcut_sample(P, dPx, dPy, w3) * fade;
		v_hatch = woodcut_sample(P, dPx, dPy, w3) * fade * (1.0 - ew.cover);
		//[/exact]
	}
}

void light() {
	// SPECULAR_AMOUNT is the LIGHT's factor, not the material's SPECULAR (1.0 for sun, moon and lamps at their default
	// light_specular). Passed alone it gave every surface f0 0.08 under every light, whatever its material said.
	// the rain film shines under direct lights only (in SPECULAR it would mirror the day sky and turn figures grey)
	float film_share = v_film * (LIGHT_IS_DIRECTIONAL ? 1.0 : v_film_lamp);
	float light_spec = mix(v_specular, max(v_specular, wet_film_specular), film_share);
	vec3 light_color = LIGHT_COLOR;
	if (!LIGHT_IS_DIRECTIONAL) {
		light_color = mix(light_color, vec3(luma3(light_color)), v_day_figure * skin_day_lamp_grey) * v_blood_lamp;
	}
	if (v_hair.w > 0.0) {
		if (!LIGHT_IS_DIRECTIONAL) {       // firelight dies among the strands: lit as skin is, hair glows orange
			light_color = mix(light_color, vec3(luma3(light_color)), by_fire.z) * by_fire.x;
		}
		vec2 shine = hair_light(v_hair.xyz, NORMAL, LIGHT, VIEW, (v_hair.w - 1.0) * 2.0);
		SPECULAR_LIGHT += light_color * ATTENUATION * SPECULAR_AMOUNT * (hair_shine * 0.06 * shine.x + hair_shine_deep * ALBEDO * shine.y);
		light_spec *= 0.15;
	}
	if (v_eye > 0.0) {         // the light mirrored in a wet eye, drawn towards the middle, or the lids would hide most of it
		vec3 near_light = normalize(LIGHT + VIEW * eye_glint.z);
		float there = pow(max(dot(NORMAL, normalize(near_light + VIEW)), 0.0), eye_glint.y);
		SPECULAR_LIGHT += light_color * ATTENUATION * SPECULAR_AMOUNT * v_eye * eye_glint.x * there * smoothstep(-0.2, 0.3, dot(NORMAL, LIGHT));
	}
	if (!LIGHT_IS_DIRECTIONAL) {
		light_color *= mix(1.0, by_fire.y, v_eye);
	}
	woodcut_light(NORMAL, LIGHT, VIEW, light_color, ATTENUATION, ALBEDO, ROUGHNESS, METALLIC, light_spec * SPECULAR_AMOUNT,
			LIGHT_IS_DIRECTIONAL, v_hatch, DIFFUSE_LIGHT, SPECULAR_LIGHT);
	// skin: wrap the light round the terminator, tinted by blood under the skin (not on metal)
	float ndl = dot(NORMAL, LIGHT);
	float wrap = max((ndl + sss_wrap) / (1.0 + sss_wrap), 0.0) - max(ndl, 0.0);
	DIFFUSE_LIGHT += light_color * ATTENUATION * wrap * sss_color * sss_strength * (1.0 - METALLIC) / PI;
}
