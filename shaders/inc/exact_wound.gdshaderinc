// Exact wounds (trial): wounds drawn on a skinned body, evaluated in the REST space of the mesh, so they stay on
// the skin however it moves. A wound is a polyline of up to 8 points. ExactWounds (src/combat/exact/exact_wounds.gd) writes
// these uniforms on a per-body material. Three kinds (ExactWound.Kind): a gash (the polyline is one opening), a puncture
// (every point is a small deep hole of its own: one per tine) and a crush (one point: a bruised, torn, dented patch). Needs noise.gdshaderinc and blood.gdshaderinc (soaked-cloth colours).
//
// Opening: a lens tapering at both ends, its walls sloping into dark flesh (depth faked by parallax and normal), a thin pale
// line of fat under the lip, bone at the bottom of the deepest cuts; torn, slightly raised lips; a soaked margin; narrow
// runs from the lower lip along gravity.

const int EW_MAX = 6;
const int EW_PTS = 8;
const int EW_RUNS = 3;
const int EW_GASH = 0;
const int EW_STAB = 1;
const int EW_CRUSH = 2;
const int EW_SEEP = 3;    // the rim of a stump: soak and runs, no opening of its own

uniform int wound_count = 0;
uniform vec4 ew_sphere[6];  // xyz centre, w radius: everything a wound paints lies inside
uniform vec4 ew_info[6];    // x point count, y half width (m), z depth 0..1, w dryness 0..1
uniform vec4 ew_extra[6];   // x age (s), y total length (m), z seed, w kind x 2 + soak scale (0..1: smaller on a face)
uniform vec4 ew_down[6];    // xyz gravity in the plane of the skin (unit, rest space), w its share 0..1
uniform vec4 ew_pts[48];    // xyz point, w arc length from the first point (m)
uniform vec4 ew_nrm[48];    // xyz outward skin normal
uniform vec4 ew_run[18];    // xyz start of a run, w its length now (m); 0 = none
uniform vec4 ew_style[6];   // x force 0..1 (crush), y 1: split skin (crush) or fork tine (stab), z 1: gear takes it, w 0 gash, 1 axe wedge, 2 thrust slit
uniform vec4 ew_axis[6];    // xyz rest direction of the pull of a tine, w how far its hole is drawn out along it (>= 1)
uniform bool ew_reduced = false;   // accessibility "reduced gore": a thin dark line, nothing else

uniform vec3 ew_floor_color : source_color = vec3(0.085, 0.001, 0.010);
uniform vec3 ew_flesh_color : source_color = vec3(0.21, 0.008, 0.028);
uniform vec3 ew_fat_color : source_color = vec3(0.42, 0.31, 0.30);
uniform vec3 ew_bone_color : source_color = vec3(0.46, 0.42, 0.37);
uniform float ew_run_width_m = 0.0042;
uniform float ew_soak_gain = 1.0;   // the soaked margin, wider at a gore level (GoreTuning.soak)
uniform float ew_crush_gain = 1.0;  // the matted crown and the sheet down a caved-in skull (GoreTuning.crush_sheet)
uniform int ew_blot_count = 0;      // spatter a gore level lays on the struck man (ExactWounds.add_blot); 0 at Normal
uniform vec4 ew_blot[6];       // xyz centre, w radius
uniform vec4 ew_blot_run[6];   // xyz the way its runs go (down, rest), w their length
uniform vec4 ew_blot_side[6];  // xyz out of the body there, w share of the radius that is solid

struct EwOut {
	vec3 albedo;
	float rough;
	float spec;
	float cover;    // 0..1: how much of the surface is now wound or blood (masks rain film, hatching)
	float open;     // 0..1: inside an opening (masks the cloth's normal map)
	float blunt;    // 0..1: covered by a club's blow (by day its red takes less of a lamp, as a stain does)
	vec3 grad;      // rest-space gradient of the height profile (m per m), tangent to the skin
};

// Whether any wound can paint this rest position: the test ew_apply makes first, asked before the costly view frame.
bool ew_near(vec3 p) {
	for (int k = 0; k < min(ew_blot_count, 6); k++) {
		vec3 bd = p - ew_blot[k].xyz;
		float far = ew_blot[k].w + ew_blot_run[k].w + 0.04;
		if (dot(bd, bd) <= far * far) {
			return true;
		}
	}
	for (int k = 0; k < min(wound_count, EW_MAX); k++) {
		vec3 sd = p - ew_sphere[k].xyz;
		if (dot(sd, sd) <= ew_sphere[k].w * ew_sphere[k].w) {
			return true;
		}
	}
	return false;
}

// Drops in a jittered grid of `cell` metres: the share of cells that hold one is `much`.
float ew_drops(vec3 p, float cell, float much, float aa) {
	vec3 q = p / cell;
	vec3 at = floor(q);
	float own = nz_value(vec2(at.x * 7.13 + at.z * 3.77, at.y * 5.31 - at.z * 1.91) + 0.5);
	float pick = fract(own * 13.7 + fract(dot(at, vec3(0.1031, 0.1137, 0.0973))) * 7.0);
	if (pick > much) {
		return 0.0;
	}
	vec3 jit = vec3(fract(pick * 37.1), fract(pick * 91.7), fract(pick * 53.3));
	float r = 0.2 + 0.42 * fract(own * 71.3);
	float d = length(fract(q) - (0.3 + 0.4 * jit));
	float soft = aa / cell + 0.04;
	return 1.0 - smoothstep(r - soft, r + soft, d);
}

// Spatter, a soaked patch and runs round each blot.
void ew_spatter(vec3 p, float aa, float dry, inout EwOut o) {
	for (int k = 0; k < min(ew_blot_count, 6); k++) {
		vec3 c = ew_blot[k].xyz;
		float reach = ew_blot[k].w;
		float len = ew_blot_run[k].w;
		vec3 down = ew_blot_run[k].xyz;
		vec3 n = ew_blot_side[k].xyz;
		vec3 d = p - c;
		float al = dot(d, down);
		float gate = smoothstep(-0.14, -0.09, dot(d, n));
		if (gate <= 0.0 || length(d - down * clamp(al, 0.0, len)) > reach + 0.04) {
			continue;
		}
		float seed = fract(c.x * 17.3 + c.y * 9.1 + c.z * 4.7) * 31.0;
		float t = dot(d, normalize(cross(n, down) + vec3(1e-5, 0.0, 0.0)));
		float n1 = nz_fbm2(vec2(t * 31.0 + seed, al * 19.0 + dot(d, n) * 23.0));
		float n2 = nz_fbm2(vec2(t * 90.0 - seed, al * 70.0));
		float far = length(d) / reach;
		// the soaked middle, ragged, sagging downward
		float core = ew_blot_side[k].w * reach;
		float sag = length(d - down * clamp(al, 0.0, core * 0.7));
		float patch_k = 1.0 - smoothstep(0.85, 1.0, sag / core + (n1 - 0.5) * 2.2 + (n2 - 0.5) * 0.7);
		// thrown drops, thick near the middle and thinning out
		float much = clamp(1.05 - far, 0.0, 1.0);
		float drops = max(ew_drops(p, 0.024, much * 0.8, aa), ew_drops(p + vec3(0.37), 0.009, much * 0.9, aa));
		drops = max(drops, ew_drops(p - vec3(0.21), 0.046, much * 0.45, aa));
		// runs: lanes across, each its own length and width, a bead at the end
		float run = 0.0;
		float lane = t / 0.031 + (nz_value(vec2(al * 17.0, seed)) - 0.5) * 1.3 + (nz_value(vec2(t * 19.0, seed + 8.0)) - 0.5) * 1.6;
		float id = floor(lane);
		float h = nz_value(vec2(id * 3.7 + seed, 1.5));
		float h2 = fract(h * 23.9);
		float run_len = len * (0.2 + 0.8 * h2);
		if (al > 0.0 && al < run_len + 0.01 && h > 0.5 && abs(t) < reach * 0.75) {
			float wd = (0.13 + 0.17 * fract(h * 57.0)) * (1.0 - 0.45 * al / run_len);
			float off = abs(fract(lane) - 0.5);
			run = (1.0 - smoothstep(wd - 0.05, wd + 0.05, off)) * (1.0 - smoothstep(run_len - 0.006, run_len, al));
			run = max(run, 1.0 - smoothstep(0.0055, 0.0075, length(vec2((fract(lane) - 0.5) * 0.031, al - run_len))));
		}
		float cov = max(max(patch_k, drops), run) * gate;
		if (cov <= 0.001) {
			continue;
		}
		vec3 col = mix(vec3(0.050, 0.0012, 0.006), vec3(0.150, 0.003, 0.014), smoothstep(0.3, 0.7, n2));
		col = mix(col, col * 0.4, dry);
		o.albedo = mix(o.albedo, col, cov * 0.95);
		o.rough = mix(o.rough, mix(0.45, 0.88, dry), cov);
		o.spec = mix(o.spec, 0.06 * (1.0 - dry), cov);
		o.cover = max(o.cover, cov);
		o.blunt = max(o.blunt, cov);
	}
}

// Paint the wounds over `o`. p: rest position of this fragment; aa: metres per pixel; view_t: the view ray in rest space,
// pointing to the eye, split into its part along the skin (xyz) and along the normal (w).
// bare: 0-1, painted skin under this fragment (a club tears cloth and bruises skin).
void ew_apply(vec3 p, float aa, vec4 view_t, bool on_gear, float bare, inout EwOut o) {
	if (ew_blot_count > 0) {
		ew_spatter(p, aa, wound_count > 0 ? clamp(ew_info[0].w, 0.0, 1.0) : 0.0, o);
	}
	for (int k = 0; k < min(wound_count, EW_MAX); k++) {
		vec3 sd = p - ew_sphere[k].xyz;
		if (dot(sd, sd) > ew_sphere[k].w * ew_sphere[k].w) {
			continue;
		}
		if (on_gear && ew_style[k].z < 0.5) {
			continue;
		}
		int n = int(ew_info[k].x);
		float force = ew_style[k].x;
		bool mark = ew_style[k].y > 0.5;       // crush: split skin; stab: a fork's tine
		int shape = int(ew_style[k].w + 0.5);  // gash: 1 wedge, 2 slit
		float hw = ew_info[k].y;
		float depth = ew_info[k].z;
		float dry = ew_info[k].w;
		float age = ew_extra[k].x;
		float total = max(ew_extra[k].y, 0.001);
		float seed = ew_extra[k].z;
		int kind = int((ew_extra[k].w - 0.001) * 0.5);
		float soak_k = ew_extra[k].w - float(kind) * 2.0;
		// nearest point of the polyline (of the punctures for a stab, the middle of a crush)
		float best = 1e9;
		vec3 c = vec3(0.0);
		vec3 nm = vec3(0.0, 0.0, 1.0);
		vec3 tg = vec3(1.0, 0.0, 0.0);
		float s = 0.0;
		for (int i = 0; i < (kind == EW_GASH ? min(n, EW_PTS) - 1 : 0); i++) {
			int a = k * EW_PTS + i;
			vec3 pa = ew_pts[a].xyz;
			vec3 ab = ew_pts[a + 1].xyz - pa;
			float t = clamp(dot(p - pa, ab) / max(dot(ab, ab), 1e-8), 0.0, 1.0);
			vec3 q = pa + ab * t;
			float d2 = dot(p - q, p - q);
			if (d2 < best) {
				best = d2;
				c = q;
				nm = mix(ew_nrm[a].xyz, ew_nrm[a + 1].xyz, t);
				tg = ab;
				s = mix(ew_pts[a].w, ew_pts[a + 1].w, t);
			}
		}
		for (int i = 0; i < (kind == EW_GASH ? 0 : min(n, kind == EW_CRUSH ? 1 : EW_PTS)); i++) {
			int a = k * EW_PTS + i;
			vec3 q = ew_pts[a].xyz;
			float d2 = dot(p - q, p - q);
			if (d2 < best) {
				best = d2;
				c = q;
				nm = ew_nrm[a].xyz;
				tg = cross(ew_nrm[a].xyz, vec3(0.21, 0.94, 0.27));
				s = float(i);
			}
		}
		nm = normalize(nm);
		tg = normalize(tg - nm * dot(tg, nm) + vec3(1e-5, 0.0, 0.0));
		vec3 across = normalize(cross(nm, tg));
		vec3 d = p - c;
		float off = dot(d, nm);
		vec3 lat = d - nm * off;
		float r = length(lat);
		float side = dot(lat, across) < 0.0 ? -1.0 : 1.0;
		vec3 lat_dir = lat / max(r, 1e-5);
		if (kind == EW_STAB && mark) {
			// a tine's hole, drawn out a little the way the fork was pulled
			vec3 pull = ew_axis[k].xyz - nm * dot(ew_axis[k].xyz, nm);
			if (dot(pull, pull) > 0.01) {
				pull = normalize(pull);
				float along_pull = dot(lat, pull);
				lat -= pull * along_pull * (1.0 - 1.0 / max(ew_axis[k].w, 1.0));
				r = length(lat);
				lat_dir = lat / max(r, 1e-5);
			}
		}
		float t01 = s / total;
		float taper = pow(max(sin(PI * clamp(t01, 0.0, 1.0)), 0.0), 0.6);
		if (shape == 1) {
			// a wedge: widest where the heel of the edge bit, running out to a point along the rest of it
			float tw = clamp(t01, 0.0, 1.0);
			taper = pow(max(min(tw / 0.28, (1.0 - tw) / 0.72), 0.0), 0.7) * 1.25;
		}
		if (kind != EW_GASH) {
			// round: the noise runs along a coordinate that is continuous over the disc, and one edge goes all the way round
			s = s * 0.17 + dot(lat, tg) * 1.3 + dot(lat, across) * 0.7;
			side = 1.0;
			taper = 1.0;
		}
		// each side of the gash has its own slow raggedness; fine tears only nick the edge (they must not ripple the inside)
		float rag = nz_value(vec2(s * 70.0 + seed, side * 7.3 + seed)) - 0.5;
		float rag2 = nz_value(vec2(s * 330.0 + seed, side * 3.1)) - 0.5;
		if (shape > 0) {
			// a chop and a thrust part cleanly: straight walls, no tears
			rag *= 0.15;
			rag2 *= 0.0;
		}
		float w = hw * taper * max(1.0 + rag * 0.7, 0.2);
		if (kind == EW_STAB && mark) {
			// a ragged hole, each tine's its own: torn further one way than another
			vec2 turn = vec2(dot(lat, tg), dot(lat, across)) / max(r, 1e-5);
			float own = seed + s * 17.0;
			w = hw * (0.35 + 1.15 * nz_value(turn * 2.1 + own) + 0.55 * (nz_value(turn * 5.3 - own) - 0.5));
		} else if (kind == EW_STAB) {
			// a torn hole, not a disc: short splits round it, so that it reads as damage at fighting distance
			float ang = atan(dot(lat, tg), dot(lat, across));
			w *= 0.85 + 0.9 * nz_value(vec2(ang * 2.4 + seed, seed * 1.3));
		}
		// a wound belongs to one sheet of skin: not the far side of a limb
		float same = 1.0 - smoothstep(0.025, 0.04, abs(off));

		vec3 soak_wet = blood_soak_color * 0.8;
		vec3 soak_dry = blood_soak_dry_color * 0.8;
		float dd = clamp(dry, 0.0, 1.0);

		if (ew_reduced && kind == EW_CRUSH) {
			// a dull smudge: no split, no punctures, no line
			float smudge = (1.0 - smoothstep(hw * 0.3, hw * 0.8, r)) * same;
			o.albedo *= 1.0 - 0.45 * smudge;
			o.cover = max(o.cover, smudge * 0.5);
			continue;
		}
		if (ew_reduced) {
			float line = (1.0 - smoothstep(0.0012, 0.0012 + aa, r)) * step(0.001, taper) * same;
			o.albedo = mix(o.albedo, vec3(0.012, 0.004, 0.004), line * 0.9);
			o.rough = mix(o.rough, 0.8, line);
			o.cover = max(o.cover, line);
			continue;
		}

		// soaked margin: thin, irregular, spreading a little in the first seconds
		float grow = 0.55 + 0.45 * clamp(age / 8.0, 0.0, 1.0);
		float blot = nz_fbm2(vec2(s * 75.0 + seed, side * r * 90.0 + seed * 3.0));
		float soak_w = (0.007 + 0.022 * depth) * grow * (0.15 + 1.9 * blot * blot) * soak_k * ew_soak_gain * (kind == EW_CRUSH ? 0.0 : 1.0);
		if (kind == EW_STAB) {
			soak_w = (mark ? 0.014 + 0.012 * depth : 0.022 + 0.020 * depth) * grow * (0.6 + 0.8 * blot) * soak_k * ew_soak_gain;   // the cloth round a hole drinks it
			if (mark) {
				// downward and in blots, never an even rim round the hole (that looked like a red-lidded eye)
				float low = dot(lat_dir, ew_down[k].xyz) * ew_down[k].w;
				soak_w *= max(0.1 + 1.5 * max(low, 0.0) + 2.2 * (nz_value(lat_dir.xy * 2.3 + lat_dir.zz * 1.7 + seed) - 0.4), 0.0);
			}
		}
		float soak = (1.0 - smoothstep(soak_w * 0.35, soak_w + aa, r - w)) * same * smoothstep(-0.05, 0.02, taper - 0.05 * blot);
		if (shape == 2) {
			// a thrust shows little skin parted: the blood welled round it, a ragged blot sagging a little, is what is seen
			// from where one fights
			vec3 from_mid = p - ew_pts[k * EW_PTS + 1].xyz + ew_down[k].xyz * ew_down[k].w * -0.007;
			float ragged = nz_fbm2(vec2(dot(from_mid, tg), dot(from_mid, across)) * 110.0 + seed);
			float blot_r = (0.022 + 0.014 * depth) * (0.4 + 0.6 * grow) * (0.35 + 1.3 * ragged);
			soak = (1.0 - smoothstep(blot_r * 0.6, blot_r + aa, length(from_mid))) * same;
		}
		if (soak > 0.001 && kind != EW_CRUSH) {
			vec3 col = mix(soak_wet, soak_dry, dd) * (0.3 + 0.45 * blot) * (kind == EW_STAB ? 1.35 : 1.0);   // (a slit's colour is set below)
			col = min(col, o.albedo * mix(blood_soak_filter_wet, blood_soak_filter_dry, dd) + mix(blood_soak_floor_wet, blood_soak_floor_dry, dd));
			if (shape == 2) {
				col = mix(vec3(0.085, 0.004, 0.008), vec3(0.030, 0.008, 0.006), dd) * (0.55 + 0.9 * blot);
			}
			o.albedo = mix(o.albedo, col, soak * 0.93);
			o.rough = mix(o.rough, mix(0.55, 0.9, dd), soak);
			o.spec = mix(o.spec, mix(blood_soak_specular_wet, blood_soak_specular_dry, dd), soak);
			o.cover = max(o.cover, soak);
		}

		// runs: narrow rivulets from the lower lip along gravity, uneven, with a bead at the tip
		float ran = 0.0;    // how much of this fragment a run covers
		float g_k = ew_down[k].w;
		if (g_k > 0.05) {
			vec3 g = ew_down[k].xyz;
			for (int j = 0; j < EW_RUNS; j++) {
				vec4 rn = ew_run[k * EW_RUNS + j];
				if (rn.w <= 0.002) {
					continue;
				}
				vec3 q = p - rn.xyz;
				float al = dot(q, g);
				if (al < -0.004 || al > rn.w + 0.008) {
					continue;
				}
				float fj = float(j) * 13.7 + seed;
				float wob = (nz_value(vec2(al * 42.0 + fj, fj)) - 0.5) * 0.016 * smoothstep(0.0, 0.035, al)
						+ (nz_value(vec2(al * 150.0, fj + 4.0)) - 0.5) * 0.0035;
				float lt = dot(q, normalize(cross(nm, g))) - wob;
				float nof = abs(dot(q, nm));
				float fr = clamp(al / max(rn.w, 0.001), 0.0, 1.0);
				float wd = ew_run_width_m * (shape == 2 && j == 0 ? 1.8 : 1.0) * (kind == EW_STAB && mark ? 1.7 : (kind == EW_CRUSH ? 1.9 : (j == 0 ? (kind == EW_STAB ? 1.7 : 1.0) : 0.65))) * mix(1.0, 0.4, fr)
						* (0.45 + 1.1 * nz_value(vec2(al * 95.0 + fj, 2.0)));
				float body = 1.0;
				float tip = 0.0;
				if (kind == EW_CRUSH) {
					// the stream ends in a round drop, a little wider than itself (never in a point)
					float drop = ew_run_width_m * (j == 0 ? 1.9 : 1.35);
					body = 1.0 - smoothstep(rn.w - 0.004, rn.w, al);
					tip = 1.0 - smoothstep(drop - aa - 0.0008, drop + aa + 0.0008, length(vec2(lt, (al - rn.w) * 0.72)));
				} else {
					wd += 0.0022 * smoothstep(rn.w - 0.016, rn.w - 0.004, al);
					wd *= smoothstep(rn.w + 0.007, rn.w - 0.003, al);
				}
				float cv = max((1.0 - smoothstep(wd - aa, wd + aa, abs(lt))) * body, tip) * smoothstep(-0.004, 0.002, al)
						* (1.0 - smoothstep(0.03 + al * 0.3, 0.05 + al * 0.3, nof));
				if (cv > 0.001) {
					float core = 1.0 - clamp(abs(lt) / max(wd, 0.0001), 0.0, 1.0);
					vec3 col = mix(mix(soak_wet * 1.7, soak_wet * 0.55, core), mix(soak_dry, soak_dry * 0.7, core), dd);
					cv *= 0.75 + 0.25 * nz_value(vec2(al * 30.0, fj + 9.0));
					ran = max(ran, cv);
					o.albedo = mix(o.albedo, col, cv * 0.96);
					o.rough = mix(o.rough, mix(0.34, 0.85, dd), cv);
					o.spec = mix(o.spec, mix(0.14, 0.04, dd), cv);
					o.cover = max(o.cover, cv);
					// a raised bead
					o.grad += normalize(cross(nm, g)) * (-sign(lt) * clamp(abs(lt) / max(wd, 0.0001), 0.0, 1.0) * 0.55 * cv * (1.0 - dd));
				}
			}
		}
		if (kind == EW_SEEP) {
			continue;
		}
		if (kind == EW_CRUSH && ew_axis[k].w > 2.5) {
			// a blow on gear (a pauldron): beaten in and scraped, blood smeared across it and streaking from its lower edge;
			// never round spots. By distance off the flesh, as gear stands well clear of it
			vec2 uv = vec2(dot(d, tg), dot(d, across));
			vec2 gv = vec2(dot(ew_down[k].xyz, tg), dot(ew_down[k].xyz, across)) * ew_down[k].w;
			vec2 down2 = length(gv) > 0.05 ? normalize(gv) : vec2(0.0, -1.0);
			vec2 hu = vec2(uv.x * down2.y - uv.y * down2.x, dot(uv, down2));
			float held = 1.0 - smoothstep(0.08, 0.11, abs(off));
			float n1 = nz_fbm2(hu * vec2(40.0, 70.0) + seed);
			float streak = nz_value(vec2((hu.x + hu.y * 0.35) * 190.0 + seed, hu.y * 16.0));
			float e = length(hu * vec2(0.8, 1.15)) / hw + (n1 - 0.5) * 1.1;
			float beaten = (1.0 - smoothstep(0.65, 1.05, e)) * held;
			o.albedo *= 1.0 - 0.5 * beaten;
			float scratch = step(0.87, nz_value(vec2((hu.x - hu.y * 0.5) * 520.0, hu.x * 22.0) - seed)) * beaten;
			o.albedo = mix(o.albedo, o.albedo * 2.0 + vec3(0.022), scratch * 0.7);
			o.grad += lat_dir * 1.5 * beaten * clamp(e, 0.0, 1.0);
			float smear = beaten * smoothstep(0.38, 0.56, streak * 0.55 + n1 * 0.45);
			// streaks on below it, uneven lengths, thinning out
			float len = hw * (0.7 + 2.0 * nz_value(vec2(hu.x * 75.0 - seed, 3.0)));
			float fall = smoothstep(0.0, hw * 0.4, hu.y) * (1.0 - smoothstep(len * 0.6, len, hu.y)) * (1.0 - smoothstep(hw * 0.55, hw * 0.95, abs(hu.x)))
					* smoothstep(0.56, 0.68, nz_value(vec2(hu.x * 150.0 + (n1 - 0.5) * 2.0 + seed, hu.y * 9.0))) * held;
			float red = max(smear, fall);
			vec3 col = mix(vec3(0.16, 0.004, 0.016), vec3(0.055, 0.0015, 0.007), smoothstep(0.35, 0.7, n1));
			o.albedo = mix(o.albedo, mix(col, col * 0.45, dd), red * 0.93);
			o.rough = mix(o.rough, mix(0.4, 0.85, dd), red);
			o.spec = mix(o.spec, 0.05 * (1.0 - dd), red);
			o.cover = max(o.cover, max(red, beaten * 0.6));
			o.blunt = max(o.blunt, red);
			continue;
		}
		if (kind == EW_CRUSH && ew_axis[k].w > 1.5) {
			// a skull caved in: the crown matted all round, and a sheet of blood down over one eye and the cheek. By distance
			// alone, not by sheet of skin: a face, hair and a hood curve far round
			vec3 eye = ew_axis[k].xyz;
			float reach = max(length(eye - c), 0.02);
			vec3 to_eye = (eye - c) / reach;
			float n1 = nz_fbm2(p.xy * 48.0 + p.z * 31.0 + seed);
			float n2 = nz_fbm2(p.zx * 55.0 + p.y * 27.0 - seed);
			vec3 pw = p + (vec3(n1, n2, n1 + n2 - 0.5) - 0.5) * 0.020;
			float along = clamp(dot(pw - c, to_eye), 0.0, reach * 1.85);
			float t = along / (reach * 1.85);
			float lt = dot(pw - c, normalize(cross(nm, to_eye)));
			float streak = nz_value(vec2(lt * 230.0 + seed, along * 13.0));
			float width = mix(0.036, 0.017, t) * (0.6 + 0.8 * nz_value(vec2(lt * 80.0, seed))) * ew_crush_gain;
			float sheet = 1.0 - smoothstep(width * 0.8, width + aa, length(pw - c - to_eye * along));
			sheet *= mix(1.0, smoothstep(0.34, 0.52, streak), smoothstep(0.62, 0.9, t));
			// ragged and streaked at its edge, so that it is blood in hair and not a painted cap
			float crown = 1.0 - smoothstep(0.040, 0.078, (length(pw - c) + (streak - 0.5) * 0.030) / ew_crush_gain);
			float wet = max(sheet, crown);
			if (wet > 0.001) {
				float clot = nz_value(vec2(lt * 120.0 - seed, along * 70.0));
				vec3 col = mix(vec3(0.060, 0.0015, 0.007), vec3(0.17, 0.004, 0.017), smoothstep(0.3, 0.75, clot * 0.6 + streak * 0.4));
				col = mix(col, col * 0.4, dd);
				o.albedo = mix(o.albedo, col, wet * 0.95);
				// the eye is lost: a dark clot where it was
				float socket = 1.0 - smoothstep(0.017, 0.027, length(pw - eye));
				o.albedo = mix(o.albedo, vec3(0.020, 0.0008, 0.003), socket);
				o.rough = mix(o.rough, mix(mix(0.62, 0.32, clot), 0.85, dd), wet);
				o.spec = mix(o.spec, 0.05 * clot * (1.0 - dd), wet);
				o.cover = max(o.cover, wet);
				o.blunt = max(o.blunt, wet);
				o.open = max(o.open, socket);
			}
		}
		if (same <= 0.001 || taper <= 0.0) {
			continue;
		}

		// a crush: a swollen bruise or a smashed place, never cut. A tap leaves an uneven bruise with a few broken spots on
		// skin, a dirty dent with a little blood coming through on cloth. A heavy blow splits skin in a ragged star, or presses torn cloth
		// into the flesh, the blood soaking out into the weave. Every edge is warped noise: no outline, no cell pattern.
		if (kind == EW_CRUSH) {
			vec2 uv = vec2(dot(d, tg), dot(d, across));
			vec2 gv = vec2(dot(ew_down[k].xyz, tg), dot(ew_down[k].xyz, across)) * ew_down[k].w;
			float big = nz_fbm2(uv * 38.0 + seed);
			float big2 = nz_fbm2(uv * 45.0 + seed * 1.7 + 17.0);
			float mid = nz_fbm2(uv * 95.0 + seed * 3.0);
			float fine = nz_value(uv * 320.0 + seed * 2.0);
			vec2 wp = uv + (vec2(big, big2) - 0.5) * hw * 0.8 + (mid - 0.5) * hw * 0.2;
			float rw = length(wp);
			vec2 dir = wp / max(rw, 1e-5);
			float q = rw / max(hw * (0.75 + 0.35 * force), 1e-4);
			float heavy = smoothstep(0.45, 0.6, force);
			bool skin = bare > 0.5;
			vec3 base = o.albedo;
			vec3 blood = min(soak_wet, base * mix(blood_soak_filter_wet, blood_soak_filter_dry, dd) + mix(blood_soak_floor_wet, blood_soak_floor_dry, dd));
			blood = mix(blood, soak_dry, dd * 0.7);
			float x = clamp(length(uv) / (hw * 1.25), 0.0, 1.0);
			float bowl = x * (1.0 - x * x);      // slope of a dome or a bowl, 0 in the middle and at the edge
			float keep_runs = 1.0 - ran * 0.85;
			if (skin) {
				float soft = (1.0 - smoothstep(0.45, 1.6, q + (mid - 0.5) * 0.9)) * same;
				float plum = smoothstep(0.38, 0.62, mid * 0.45 + big2 * 0.55) * (1.0 - smoothstep(0.2, 1.15, q)) * same;
				// from the skin's grade-grey, not its colour: the grade keeps red, and a bruise in the skin's own warm tint read as blood
				float tone = dot(base, vec3(0.04, 0.56, 0.40));
				vec3 col = mix(base, tone * mix(vec3(0.62, 0.50, 0.58), vec3(0.45, 0.32, 0.43), big), clamp(soft * (0.7 + 0.8 * big), 0.0, 1.0));
				col = mix(col, tone * mix(vec3(0.34, 0.19, 0.30), vec3(0.62, 0.17, 0.24), fine * mid), plum * (0.75 + 0.25 * force));
				// blood under the skin: small pin spots, and an angry rim where the swelling rises
				float pin = smoothstep(0.73, 0.82, nz_value(uv * 210.0 + seed * 7.0)) * smoothstep(0.45, 0.6, mid) * (1.0 - smoothstep(0.3, 0.8, q));
				col = mix(col, blood * 1.2, pin * same * 0.85);
				o.albedo = mix(o.albedo, col, keep_runs);
				// swollen skin shines a little; more than this and the lantern washes the bruise out again
				o.rough = mix(o.rough, 0.78, soft);
				o.spec = mix(o.spec, 0.02, soft);
				o.cover = max(o.cover, max(soft * 0.7, pin * same));
				// swollen when light, beaten in when heavy
				o.grad += lat_dir * mix(-0.9, 1.5, heavy) * bowl * same;
				o.albedo *= 1.0 - 0.25 * heavy * soft * (1.0 - smoothstep(0.2, 0.9, x)) * keep_runs;
			} else {
				// dirt ground into the weave, in broad smears across the blow
				float smear = nz_fbm2(vec2(uv.x * 55.0, uv.y * 190.0) + seed * 4.0);
				float scuff = (1.0 - smoothstep(0.45, 1.2, q)) * smoothstep(0.32, 0.62, smear * 0.6 + big * 0.4) * same;
				o.albedo = mix(o.albedo, base * 0.34 + vec3(0.012, 0.008, 0.006), scuff * 0.92 * keep_runs);
				float chafe = smoothstep(0.55, 0.85, q) * (1.0 - smoothstep(1.0, 1.35, q)) * smoothstep(0.45, 0.7, big2) * (1.0 - heavy) * same;
				o.albedo = mix(o.albedo, base * 1.5 + vec3(0.014, 0.012, 0.010), chafe * 0.6 * keep_runs);
				// scraped fibres catch the light in places
				float nap = smoothstep(0.66, 0.82, nz_value(vec2(uv.x * 130.0, uv.y * 620.0) + seed)) * (1.0 - smoothstep(0.5, 1.0, q)) * same;
				o.albedo = mix(o.albedo, base * 1.7 + 0.012, nap * 0.5 * (1.0 - heavy) * keep_runs);
				o.rough = mix(o.rough, 0.95, scuff);
				o.cover = max(o.cover, scuff * 0.6);
				o.grad += lat_dir * (1.1 + 0.6 * heavy) * bowl * same;
				o.albedo *= 1.0 - 0.3 * (1.0 - smoothstep(0.0, 0.75, x)) * same * keep_runs;
				// the blood coming through: a small blot after a tap, soaked far out along the threads after a heavy blow
				float weft = nz_fbm2(vec2(uv.x * 330.0 + mid * 4.0, uv.y * 70.0) + seed) + nz_fbm2(vec2(uv.x * 70.0, uv.y * 330.0 + big * 4.0) - seed) - 1.0;
				vec2 low = wp - gv * hw * mix(0.1, 0.45, heavy);
				float reach = hw * mix(0.95, 0.95 + 0.25 * grow, heavy);
				float sq = length(low) / max(reach, 1e-4) + (mid - 0.5) * 0.7 + weft * 0.35;
				float wet = (1.0 - smoothstep(mix(0.55, 0.5, heavy), mix(1.0, 1.2, heavy), sq)) * same;
				if (wet > 0.001) {
					vec3 col = mix(blood * (0.75 + 0.5 * big2), vec3(0.13, 0.002, 0.012) * (0.4 + 1.2 * mid), (1.0 - dd) * 0.5);
					col *= clamp(dot(base, vec3(0.04, 0.56, 0.40)) * 5.0, 0.55, 1.25);    // the folds and weave stay in it
					o.albedo = mix(o.albedo, col, wet * mix(0.82, 0.92, heavy));
					o.rough = mix(o.rough, mix(0.5, 0.9, dd), wet);
					o.spec = mix(o.spec, mix(0.05, 0.02, dd), wet);
					o.cover = max(o.cover, wet);
					o.blunt = max(o.blunt, wet);
				}
			}
			// a tap still breaks the skin, or brings blood through the cloth: a ragged bloody patch, and on a head (mark) a
			// split with blood under it, so that it is seen from where one fights
			if (heavy < 1.0) {
				float light = 1.0 - heavy;
				vec2 down2 = length(gv) > 0.05 ? normalize(gv) : vec2(0.0, -1.0);
				vec2 hu = vec2(uv.x * down2.y - uv.y * down2.x, dot(uv, down2));
				float patch_r = hw * (mark ? 0.62 : 0.50);
				float pd = length((hu - vec2(0.0, hw * 0.16)) * vec2(0.85, 1.15)) / patch_r + (mid - 0.5) * 1.3 + (fine - 0.5) * 0.35;
				float raw_patch = (1.0 - smoothstep(0.7, 1.05, pd)) * same * light;
				vec3 red = mix(vec3(0.17, 0.004, 0.016), vec3(0.070, 0.002, 0.009), smoothstep(0.35, 0.7, big2));
				red = mix(red, red * 0.45, dd);
				o.albedo = mix(o.albedo, red, raw_patch * (skin ? 0.9 : 0.85));
				o.rough = mix(o.rough, mix(0.45, 0.85, dd), raw_patch);
				o.spec = mix(o.spec, 0.04 * (1.0 - dd), raw_patch);
				o.cover = max(o.cover, raw_patch);
				o.blunt = max(o.blunt, raw_patch);
				if (mark) {
					float len = hw * 0.62;
					float x_s = hu.x / len;
					float jag = (nz_value(vec2(hu.x * 140.0 + seed, 2.0)) - 0.5) * 0.012 + hu.x * 0.25;
					float gape = 0.0052 * max(1.0 - x_s * x_s, 0.0);
					float split = (1.0 - smoothstep(gape - aa, gape + aa + 0.0006, abs(hu.y - jag))) * step(abs(x_s), 1.0) * same * light;
					o.albedo = mix(o.albedo, vec3(0.022, 0.001, 0.003), split);
					o.open = max(o.open, split);
					o.cover = max(o.cover, split);
				}
			}
			// the club's spikes: small ragged broken places, raw and bleeding a little, never black dots
			for (int i = 1; i < min(n, EW_PTS); i++) {
				vec3 sp = p - ew_pts[k * EW_PTS + i].xyz;
				sp -= nm * dot(sp, nm);
				float size = nz_value(vec2(float(i) * 7.0 + seed, 1.0));
				float sr = (0.0012 + 0.0036 * size) * (0.75 + 0.5 * force) * (skin || heavy > 0.5 || size > 0.45 ? 1.0 : 0.0);
				float sd2 = length(sp) * (1.0 + (mid - 0.5) * 1.6 + (fine - 0.5) * 0.5);
				float halo = (1.0 - smoothstep(sr, sr * 2.8 + aa, sd2)) * same * step(0.0001, sr);
				float raw = (1.0 - smoothstep(sr * 0.7 - aa, sr * 1.2 + aa, sd2)) * same * step(0.0001, sr);
				o.albedo = mix(o.albedo, skin ? o.albedo * vec3(0.55, 0.40, 0.46) : blood * 0.9, halo * 0.75);
				o.albedo = mix(o.albedo, vec3(0.12, 0.005, 0.012) * (0.45 + 0.9 * fine) * (1.0 - 0.5 * dd) * (skin || heavy > 0.5 ? 1.0 : 0.5), raw);
				o.rough = mix(o.rough, 0.4, raw * (1.0 - dd));
				o.spec = mix(o.spec, 0.07, raw * (1.0 - dd));
				o.cover = max(o.cover, halo);
			}
			// the smashed middle of a heavy blow
			if (heavy > 0.0) {
				bool star = mark || skin;
				float n1 = nz_value(dir * 2.6 + seed);
				float n2 = nz_value(dir * 9.0 - seed);
				float edge;
				float re = rw;
				if (star) {
					float ang = atan(dir.y, dir.x);
					float ray = 0.0;
					for (int i = 0; i < 4; i++) {
						float way = seed * 2.3 + float(i) * 1.65 + 0.6 * sin(seed * 7.0 + float(i) * 3.1);
						float lobe = max(cos(ang - way), 0.0);
						lobe *= lobe * lobe;
						lobe *= lobe * lobe;
						ray = max(ray, lobe * lobe * (1.0 - 0.17 * float(i)));
					}
					edge = hw * ((mark ? 0.19 : 0.22) + 0.12 * n1 + 0.09 * (n2 - 0.5) + ray * 0.50 * (0.7 + 0.6 * n2));
				} else {
					re = length(wp * vec2(0.85, 1.2));
					edge = hw * (0.24 + 0.36 * n1 + 0.30 * (n2 - 0.5));
				}
				edge *= (0.9 + 0.3 * force) * heavy;
				float gap = re - edge + (fine - 0.5) * 0.002;
				// radial fibres of the torn weave, or small tags of skin
				float fib = nz_value(dir * 21.0 + seed * 3.0 + re * 18.0);
				float rim = (1.0 - smoothstep(0.0, hw * 0.32, gap + (mid - 0.5) * 0.012)) * same;
				if (skin) {
					o.albedo = mix(o.albedo, mix(vec3(0.085, 0.006, 0.012), o.albedo * vec3(0.55, 0.30, 0.40), smoothstep(0.0, hw * 0.3, gap)), rim * 0.9);
					// the lips stand up, torn
					o.grad -= lat_dir * 1.1 * sin(PI * 2.0 * clamp(gap / (hw * 0.3), 0.0, 1.0)) * rim * step(0.0, gap);
				} else {
					o.albedo = mix(o.albedo, mix(blood * 0.35, base * vec3(0.55, 0.22, 0.22), smoothstep(0.45, 0.8, fib)), rim * 0.85);
					if (mark) {
						// matted hair (or a soaked hood): dark wet clumps lying the way the blood runs
						vec2 down2 = length(gv) > 0.05 ? normalize(gv) : vec2(0.0, -1.0);
						vec2 hu = vec2(uv.x * down2.y - uv.y * down2.x, dot(uv, down2));
						float ring = (1.0 - smoothstep(hw * 0.25, hw * 0.75, gap + (big - 0.5) * hw * 0.5)) * same;
						float clump = smoothstep(0.34, 0.66, nz_value(vec2(hu.x * 230.0 + (mid - 0.5) * 3.0, hu.y * 32.0) + seed));
						o.albedo = mix(o.albedo, mix(vec3(0.030, 0.002, 0.004), vec3(0.12, 0.006, 0.012), clump), ring * 0.85);
						o.rough = mix(o.rough, mix(0.75, 0.35, clump), ring);
						o.spec = mix(o.spec, 0.10 * clump * (1.0 - dd), ring);
						o.cover = max(o.cover, ring);
					}
				}
				float inside = (1.0 - smoothstep(-aa - 0.0012, aa + 0.0012, gap)) * same;
				// fibres of cloth or skin tags that reach in over the edge
				float tags = smoothstep(0.55, 0.72, fib) * (1.0 - smoothstep(0.0, hw * (star ? 0.07 : 0.16), -gap));
				inside *= 1.0 - tags * 0.9;
				if (inside > 0.001) {
					float deep = clamp(1.0 - re / max(edge, 1e-4), 0.0, 1.0);
					vec3 pulp = mix(vec3(0.18, 0.005, 0.018) * (0.3 + 1.4 * mid), vec3(0.050, 0.001, 0.006) * (0.6 + 0.8 * big2),
							smoothstep(0.2, 0.75, deep + (big - 0.5) * 1.1));
					// the crease at the bottom, crooked and broken
					pulp *= 1.0 - 0.85 * smoothstep(0.38, 0.72, deep + (nz_fbm2(uv * 60.0 - seed) - 0.5) * 1.3);
					// crushed irregular depth: dark hollows and lumps of pressed flesh (or cloth driven into it)
					float hollow = smoothstep(0.52, 0.70, nz_fbm2(uv * 130.0 + seed * 9.0));
					pulp *= 1.0 - 0.5 * hollow;
					if (!skin) {
						float driven = smoothstep(0.60, 0.74, nz_fbm2(uv * vec2(75.0, 130.0) - seed * 5.0));
						pulp = mix(pulp, base * vec3(0.55, 0.16, 0.17) * (0.5 + fine), driven * 0.85);
					}
					pulp = mix(pulp, pulp * 0.45, dd);
					// broad soft wet patches, none of them a thin line
					float shine = smoothstep(0.45, 0.70, nz_value(uv * 70.0 - seed * 2.0)) * (1.0 - hollow) * (1.0 - dd);
					o.albedo = mix(o.albedo, pulp, inside);
					o.rough = mix(o.rough, mix(mix(0.6, 0.34, shine), 0.85, dd), inside);
					o.spec = mix(o.spec, 0.004 + 0.10 * shine, inside);
					o.open = max(o.open, inside);
					o.grad = mix(o.grad, lat_dir * 1.3 * (1.0 - deep), inside);
				}
				o.cover = max(o.cover, max(rim, inside));
				o.blunt = max(o.blunt, max(rim, inside));
			}
			continue;
		}

		// an axe's chop: the margins crushed and bruised along the whole wedge
		if (shape == 1) {
			float bm = nz_fbm2(vec2(s * 110.0 + seed, side * r * 120.0));
			float band = (1.0 - smoothstep(0.35, 1.0, (r - w) / (0.014 * (0.6 + 0.8 * bm)))) * same * smoothstep(0.02, 0.3, taper);
			vec3 grey = vec3(dot(o.albedo, vec3(0.04, 0.56, 0.40)));
			o.albedo = mix(o.albedo, grey * mix(vec3(0.30, 0.24, 0.32), vec3(0.12, 0.09, 0.14), bm), band * 0.9);
			// blood welled along both walls, uneven, never an even rim
			float wall_edge = (1.0 - smoothstep(0.001, 0.003 + 0.009 * bm * bm, r - w)) * same * smoothstep(0.1, 0.4, taper);
			o.albedo = mix(o.albedo, vec3(0.085, 0.002, 0.009), wall_edge * 0.9);
			o.spec = mix(o.spec, 0.015, band);
			o.cover = max(o.cover, band);
		}
		// a tine's hole: the cloth drawn in after it in a few creases, a thread or two torn out, black inside
		if (kind == EW_STAB && mark) {
			vec2 turn = vec2(dot(lat, tg), dot(lat, across)) / max(r, 1e-5);
			float crease = smoothstep(0.56, 0.78, nz_value(turn * 3.4 + seed * 2.0));
			float reach = (1.0 - smoothstep(hw * 0.9, hw * (2.4 + 1.6 * nz_value(turn * 2.0 - seed)), r)) * same;
			o.albedo *= 1.0 - 0.55 * crease * reach;
			float thread = step(0.74, nz_value(turn * 11.0 - seed)) * (1.0 - smoothstep(0.0, 0.004, r - w));
			o.albedo = mix(o.albedo, o.albedo * 1.8 + vec3(0.015, 0.012, 0.010), thread * same * 0.6);
			o.grad -= lat_dir * 0.9 * reach * clamp((r - w) / hw, 0.0, 1.0);
			o.cover = max(o.cover, max(crease * reach, thread * same));
		}

		// torn, raised lips
		float nick = max(rag2 - 0.12, 0.0) * 0.55 * hw * taper;
		float lip_w = (0.0032 + 0.22 * hw) * (0.6 + 0.8 * taper);
		float q_lip = (r - w - nick) / lip_w;
		if (q_lip > -0.05 && q_lip < 1.0 && !(kind == EW_STAB && mark)) {
			float m = (1.0 - smoothstep(0.75, 1.0, q_lip)) * same * smoothstep(0.02, 0.25, taper);
			float h = (0.0016 + 0.12 * hw) * (0.6 + rag + 0.4);
			o.grad += lat_dir * (cos(PI * clamp(q_lip, 0.0, 1.0)) * h * PI / lip_w * m * 0.4);
			// frayed threads and skin tags across the cut
			float fray = nz_value(vec2(s * 850.0 + seed, side * 5.0 + q_lip * 3.0));
			float tag = shape > 0 ? 0.0 : smoothstep(0.66, 0.86, fray) * (1.0 - smoothstep(0.3, 0.9, q_lip + (0.5 - fray) * 0.6));
			o.albedo = mix(o.albedo, o.albedo * 1.6 + vec3(0.010, 0.008, 0.008), tag * m * 0.7);
			o.spec = mix(o.spec, 0.01, m);
			float red_edge = 1.0 - smoothstep(0.1, 0.75, q_lip + rag * 0.7);
			o.albedo = mix(o.albedo, mix(vec3(0.050, 0.0025, 0.005), vec3(0.028, 0.009, 0.009), dd), red_edge * m * (1.0 - tag * 0.8));
			o.cover = max(o.cover, m);
		}

		// the opening
		float inside = (1.0 - smoothstep(w + nick - aa * 0.7, w + nick + aa * 0.7, r)) * same * smoothstep(0.0, 0.08, taper);
		if (inside <= 0.001) {
			continue;
		}
		float deep = hw * (0.35 + 1.3 * depth) * taper;
		// parallax: the point seen lies under the skin, on the far side of the eye
		vec3 vt = view_t.xyz - nm * dot(view_t.xyz, nm);
		vec3 lat2 = lat - vt / max(view_t.w, 0.35) * deep * clamp(1.0 - (r / max(w, 1e-5)) * (r / max(w, 1e-5)) * 0.6, 0.0, 1.0);
		float across2 = dot(lat2, across);
		float x2 = length(kind == EW_STAB ? lat2 : lat2 - tg * dot(lat2, tg)) / max(w, 1e-5);
		float xc = clamp(x2, 0.0, 1.0);
		// muscle fibres run across the cut; clots lie in the bottom
		float fibre = nz_value(vec2(s * 230.0 + seed + across2 * 60.0, across2 * 110.0 + seed));
		float clot = nz_value(vec2(s * 120.0 + seed, across2 * 190.0 + seed));
		vec3 wet_floor = ew_floor_color * (0.3 + 0.9 * clot);
		vec3 wall = ew_flesh_color * (0.6 + 0.8 * fibre) * mix(1.0, 0.7, smoothstep(0.45, 0.8, clot));
		vec3 col = mix(wet_floor, wall, smoothstep(0.45, 0.95, xc + (clot - 0.5) * 0.3));
		// bone at the bottom of a cut to the bone
		float bone_k = kind == EW_STAB ? 0.0 : smoothstep(0.72, 0.92, depth) * (shape == 1 ? 0.2 : 1.0);
		if (bone_k > 0.0) {
			float off_c = (nz_value(vec2(s * 55.0 + seed, 1.0)) - 0.5) * 0.5;
			float bw = 0.24 * smoothstep(0.3, 0.75, taper) * smoothstep(0.35, 0.6, nz_value(vec2(s * 160.0 + seed, 8.0)));
			float b = (1.0 - smoothstep(bw * 0.6, bw + aa / max(w, 1e-4), abs(across2 / max(w, 1e-5) - off_c))) * step(0.001, bw);
			col = mix(col, ew_bone_color * (0.55 + 0.5 * clot), b * bone_k * 0.85);
		}
		// pale fat just under the lip, in broken stretches: broad on the far wall, a sliver on the near one
		float fat_n = nz_value(vec2(s * 95.0 + seed, side * 9.0));
		float fat = smoothstep(0.70, 0.82, x2) * (1.0 - smoothstep(0.96, 1.06, x2));
		fat *= smoothstep(0.2, 0.45, depth) * smoothstep(0.3, 0.7, taper) * smoothstep(0.28, 0.6, fat_n) * (kind == EW_STAB ? 0.25 : 1.0)
				* (shape == 1 ? 0.15 : 1.0);
		// a puncture is nearly black at its bottom: it must read as a hole at sword distance
		float hole = kind == EW_STAB ? (1.0 - smoothstep(0.35, 0.95, xc)) : 0.0;
		col = mix(col, mix(ew_fat_color, ew_flesh_color, 0.1 + 0.4 * clot), fat * 0.85);
		// the very edge of the skin, dark with blood; occlusion deeper down
		col *= mix(1.0, 0.4, smoothstep(0.95, 1.1, x2) * (1.0 - smoothstep(1.3, 1.7, x2)));
		col *= mix(0.5, 1.0, smoothstep(0.0, 0.85, xc));
		col = mix(col, mix(col * 0.55, vec3(0.03, 0.008, 0.008), 0.35), dd);
		col *= 1.0 - 0.75 * hole;
		if (shape == 1) {
			// an open chop is dark down its middle: nothing pale lies across it
			col *= mix(0.3, 1.0, smoothstep(0.1, 0.75, xc + (clot - 0.5) * 0.3));
		}
		if (kind == EW_STAB && mark) {
			col = mix(vec3(0.004, 0.0006, 0.001), vec3(0.055, 0.0015, 0.006), smoothstep(0.55, 1.05, x2 + (clot - 0.5) * 0.5) * clot);
		}
		o.albedo = mix(o.albedo, col, inside);
		o.rough = mix(o.rough, mix(0.5, 0.85, dd) + fat * 0.15, inside);
		// all but no sheen (a lantern a metre off turns any sheen into an olive glaze on black): a few wet points only
		o.spec = mix(o.spec, mix(0.004, 0.003, dd) + 0.09 * smoothstep(0.72, 0.85, clot) * (1.0 - dd) * (1.0 - fat), inside);
		o.cover = max(o.cover, inside);
		o.open = max(o.open, inside);
		// walls slope in: height -deep * (1 - x^2), plus clots
		vec3 dir2 = lat2 / max(length(lat2), 1e-5);
		vec3 wall_grad = dir2 * (2.0 * xc * deep / max(w, 1e-4)) + across * ((clot - 0.5) * 0.4) + tg * ((fibre - 0.5) * 0.3);
		wall_grad /= max(1.0, length(wall_grad) / 1.8);
		o.grad = mix(o.grad, wall_grad, inside);
	}
}
