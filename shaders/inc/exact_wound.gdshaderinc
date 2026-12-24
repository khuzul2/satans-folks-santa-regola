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

struct EwOut {
	vec3 albedo;
	float rough;
	float spec;
	float cover;    // 0..1: how much of the surface is now wound or blood (masks rain film, hatching)
	float open;     // 0..1: inside an opening (masks the cloth's normal map)
	vec3 grad;      // rest-space gradient of the height profile (m per m), tangent to the skin
};

// Whether any wound can paint this rest position: the test ew_apply makes first, asked before the costly view frame.
bool ew_near(vec3 p) {
	for (int k = 0; k < min(wound_count, EW_MAX); k++) {
		vec3 sd = p - ew_sphere[k].xyz;
		if (dot(sd, sd) <= ew_sphere[k].w * ew_sphere[k].w) {
			return true;
		}
	}
	return false;
}

// Paint the wounds over `o`. p: rest position of this fragment; aa: metres per pixel; view_t: the view ray in rest space,
// pointing to the eye, split into its part along the skin (xyz) and along the normal (w).
// bare: 0-1, painted skin under this fragment (a club tears cloth and bruises skin).
void ew_apply(vec3 p, float aa, vec4 view_t, bool on_gear, float bare, inout EwOut o) {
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
		float taper = pow(max(sin(PI * clamp(t01, 0.0, 1.0)), 0.0), shape == 1 ? 0.45 : 0.6);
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
			w = hw * (0.92 + 0.3 * nz_value(vec2(atan(dot(lat, tg), dot(lat, across)) * 2.0 + seed, seed)));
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
		float soak_w = (0.007 + 0.022 * depth) * grow * (0.15 + 1.9 * blot * blot) * soak_k * (kind == EW_CRUSH ? 0.0 : 1.0);
		if (kind == EW_STAB) {
			soak_w = (mark ? 0.009 + 0.010 * depth : 0.022 + 0.020 * depth) * grow * (0.6 + 0.8 * blot) * soak_k;   // the cloth round a hole drinks it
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
				float wd = ew_run_width_m * (shape == 2 && j == 0 ? 1.8 : 1.0) * (kind == EW_STAB && mark ? 1.15 : (kind == EW_CRUSH ? 1.9 : (j == 0 ? (kind == EW_STAB ? 1.7 : 1.0) : 0.65))) * mix(1.0, 0.4, fr)
						* (0.45 + 1.1 * nz_value(vec2(al * 95.0 + fj, 2.0)));
				wd += 0.0022 * smoothstep(rn.w - 0.016, rn.w - 0.004, al);
				wd *= smoothstep(rn.w + 0.007, rn.w - 0.003, al);
				float cv = (1.0 - smoothstep(wd - aa, wd + aa, abs(lt))) * smoothstep(-0.004, 0.002, al)
						* (1.0 - smoothstep(0.03 + al * 0.3, 0.05 + al * 0.3, nof));
				if (cv > 0.001) {
					float core = 1.0 - clamp(abs(lt) / max(wd, 0.0001), 0.0, 1.0);
					vec3 col = mix(mix(soak_wet * 1.7, soak_wet * 0.55, core), mix(soak_dry, soak_dry * 0.7, core), dd);
					cv *= 0.75 + 0.25 * nz_value(vec2(al * 30.0, fj + 9.0));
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
		if (same <= 0.001 || taper <= 0.0) {
			continue;
		}

		// a crush: a swollen, scraped bruise as wide as the club's head, with the small round holes of its spikes; a heavy
		// blow over bone splits the skin in a ragged star, on soft parts it tears the cloth. Nothing here is a cut line.
		if (kind == EW_CRUSH) {
			vec2 uv = vec2(dot(d, tg), dot(d, across));
			float big = nz_fbm2(uv * 38.0 + seed);
			float mid = nz_fbm2(uv * 95.0 + seed * 3.0);
			float fine = nz_value(uv * 320.0 + seed * 2.0);
			float q = r / max(hw * (0.62 + 0.76 * big) * (0.85 + 0.45 * force), 1e-4) + (mid - 0.5) * 0.45;
			float patch_k = (1.0 - smoothstep(0.55, 1.2, q + (fine - 0.5) * 0.08)) * same;
			float heart = (1.0 - smoothstep(0.1, 0.75, q)) * same;
			// blood soaked into what lies under it, as a blot: more below than above
			vec3 gv = ew_down[k].xyz * ew_down[k].w;
			vec2 low = uv - vec2(dot(gv, tg), dot(gv, across)) * hw * 0.55;
			float blot_q = length(low) / max(hw * (0.2 + 0.8 * nz_fbm2(uv * 55.0 + seed * 5.0)) * (0.6 + 0.4 * grow), 1e-4);
			float blotch = (1.0 - smoothstep(0.75, 1.0, blot_q + (fine - 0.5) * 0.2)) * same * smoothstep(0.45, 0.8, force) * (mark ? 1.0 : 0.35);
			if (blotch > 0.001) {
				vec3 col = min(mix(soak_wet, soak_dry, dd) * (0.3 + 0.5 * mid), o.albedo * mix(blood_soak_filter_wet, blood_soak_filter_dry, dd) + mix(blood_soak_floor_wet, blood_soak_floor_dry, dd));
				o.albedo = mix(o.albedo, col, blotch * 0.85);
				o.rough = mix(o.rough, mix(0.5, 0.9, dd), blotch);
				o.cover = max(o.cover, blotch);
			}
			if (patch_k > 0.001) {
				// the bruise: blue-black at the heart, mottled and grey-violet round it. Hardly any red: the grade keeps red, and
				// a bruise that kept its colour read as blood
				vec3 grey = vec3(dot(o.albedo, vec3(0.04, 0.56, 0.40)));
				vec3 bruised = mix(grey * vec3(0.36, 0.30, 0.38), grey * vec3(0.11, 0.085, 0.13), smoothstep(0.0, 0.8, heart));
				bruised = mix(bruised, vec3(0.008, 0.006, 0.010), smoothstep(0.34, 0.80, mid * 0.45 + big * 0.55) * (0.35 + 0.6 * force) * (1.0 - smoothstep(0.2, 0.75, q)));
				o.albedo = mix(o.albedo, bruised, patch_k * 0.92);
				// scraped: dirty grazed specks over the swelling and pale frayed skin or weave round it
				float grain = smoothstep(0.69, 0.84, nz_value(uv * 230.0 + seed * 7.0) * 0.6 + mid * 0.4) * (1.0 - smoothstep(0.3, 0.8, q));
				o.albedo = mix(o.albedo, vec3(0.040, 0.014, 0.010) * (0.4 + 1.0 * fine), grain * patch_k * 0.8);
				float scuff = smoothstep(0.60, 0.76, nz_value(uv * 120.0 + seed)) * smoothstep(0.4, 0.62, q) * (1.0 - smoothstep(0.8, 1.05, q));
				o.albedo = mix(o.albedo, grey * 1.15 + vec3(0.012, 0.010, 0.009), scuff * patch_k * 0.35);
				o.rough = mix(o.rough, 0.55, patch_k * heart);      // swollen skin and crushed weave catch a little light
				o.spec = mix(o.spec, 0.05, patch_k);
				o.cover = max(o.cover, patch_k);
			}
			// swelling: a raised welt round the sunk middle
			float x = clamp(r / (hw * 1.5), 0.0, 1.0);
			o.grad += lat_dir * ((0.35 - 0.2 * force) * sin(2.0 * PI * x) * (1.0 - x)) * same;
			o.grad += (tg * (big - 0.5) + across * (mid - 0.5)) * 1.1 * patch_k;
			// heavy on cloth and soft flesh: the weave is burst in ragged holes over bruised flesh, pale threads round them
			float torn_n = nz_fbm2(uv * 62.0 + seed * 11.0) - 0.42 * clamp(q * 1.2, 0.0, 1.0);
			float heavy_k = smoothstep(0.5, 0.75, force) * (mark ? 0.0 : 1.0) * same * (1.0 - smoothstep(0.55, 0.85, q)) * (1.0 - 0.7 * bare);
			float tear = smoothstep(0.27, 0.29, torn_n) * heavy_k;
			float thread = smoothstep(0.215, 0.27, torn_n) * (1.0 - tear) * heavy_k;
			o.albedo = mix(o.albedo, vec3(0.085, 0.072, 0.064) * (0.5 + 0.8 * fine), thread * step(0.3, fine) * 0.8);
			o.albedo = mix(o.albedo, mix(vec3(0.030, 0.006, 0.010), vec3(0.16, 0.030, 0.030), smoothstep(0.5, 0.75, mid)) * (0.5 + 0.8 * fine), tear);
			o.rough = mix(o.rough, 0.6, tear);
			o.cover = max(o.cover, max(tear, thread));
			o.open = max(o.open, tear);
			// the split over bone: a ragged star, its edges crushed, shreds of tissue across it, blood standing in it
			if (mark) {
				float ang = atan(uv.y, uv.x);
				float edge_n = (nz_value(vec2(ang * 5.0 + seed, seed)) - 0.5) * 0.4 + (fine - 0.5) * 0.12 + (mid - 0.5) * 0.18;
				float reach = 0.0;
				for (int i = 0; i < 4; i++) {
					float way = seed * 2.3 + float(i) * 1.65 + 0.5 * sin(seed * 7.0 + float(i) * 3.1);
					float lobe = max(cos(ang - way), 0.0);
					lobe *= lobe * lobe;
					reach = max(reach, lobe * lobe * (0.040 - 0.006 * float(i)));
				}
				float edge = (0.0065 * max(1.0 + edge_n, 0.35) + reach * 1.5 * (1.0 + edge_n * 0.4)) * (0.6 + 0.5 * force) * soak_k;
				float gap = r - edge;
				float rim = (1.0 - smoothstep(0.002, 0.0085, gap + (mid - 0.5) * 0.006)) * same;
				// crushed margins: black, grazed, with a few raised shreds of pale skin
				o.albedo = mix(o.albedo, vec3(0.010, 0.004, 0.006) + vec3(0.05, 0.006, 0.008) * smoothstep(0.55, 0.75, fine), rim * 0.9);
				float shred = step(0.76, nz_value(uv * 260.0 + seed * 9.0)) * (1.0 - smoothstep(0.0, 0.0045, gap)) * step(0.0, gap);
				o.albedo = mix(o.albedo, vec3(0.34, 0.20, 0.18), shred * same * (1.0 - dd * 0.5));
				o.grad += lat_dir * (cos(PI * clamp(gap / 0.008, 0.0, 1.0)) * 0.9 * rim * step(0.0, gap));
				float inside = (1.0 - smoothstep(-aa, aa, gap)) * same;
				if (inside > 0.001) {
					float deep = clamp(1.0 - r / max(edge, 1e-4), 0.0, 1.0);
					vec3 raw = mix(ew_flesh_color * (0.55 + 0.9 * mid), ew_floor_color * (0.25 + 0.8 * fine), smoothstep(0.15, 0.6, deep + (big - 0.5) * 0.5));
					// shreds bridging the split
					vec2 turned = vec2(uv.x * cos(seed) + uv.y * sin(seed), uv.y * cos(seed) - uv.x * sin(seed));
					float strand = 1.0 - smoothstep(0.06, 0.15, abs(fract(turned.x * 85.0 + (mid - 0.5) * 2.4) - 0.5));
					strand *= step(0.52, nz_value(turned * 130.0 + seed)) * (1.0 - smoothstep(0.55, 0.85, deep));
					raw = mix(raw, vec3(0.24, 0.065, 0.065) * (0.7 + 0.5 * fine), strand * (1.0 - dd * 0.5));
					// a bare patch of bone at the bottom of the worst ones
					float bone = smoothstep(0.62, 0.72, big + deep * 0.25) * smoothstep(0.8, 1.0, force) * smoothstep(0.45, 0.8, deep);
					raw = mix(raw, ew_bone_color * (0.5 + 0.5 * fine), bone * 0.8);
					raw = mix(raw, raw * 0.45, dd);
					o.albedo = mix(o.albedo, raw, inside);
					o.rough = mix(o.rough, mix(0.45, 0.85, dd), inside);
					o.spec = mix(o.spec, 0.006 + 0.11 * smoothstep(0.68, 0.85, mid) * (1.0 - dd), inside);
					o.open = max(o.open, inside);
					o.grad = mix(o.grad, lat_dir * (1.4 * (1.0 - deep)) + (tg * (mid - 0.5) + across * (fine - 0.5)) * 0.9, inside);
				}
				o.cover = max(o.cover, max(rim, inside));
			}
			// the spikes' punctures: small round holes, irregular, a ring of raw skin round each
			for (int i = 1; i < min(n, EW_PTS); i++) {
				vec3 sp = p - ew_pts[k * EW_PTS + i].xyz;
				sp -= nm * dot(sp, nm);
				float sr = (0.0026 + 0.0012 * nz_value(vec2(float(i) * 7.0 + seed, 1.0))) * (0.85 + 0.35 * force) * (0.75 + 0.5 * fine);
				float sd2 = length(sp);
				float ring = (1.0 - smoothstep(sr * 1.3, sr * 2.6 + aa, sd2)) * same;
				float hole = (1.0 - smoothstep(sr - aa * 0.5, sr + aa * 0.5, sd2)) * same;
				o.albedo = mix(o.albedo, vec3(0.038, 0.007, 0.010) * (0.6 + 0.8 * mid), ring * 0.8);
				o.albedo = mix(o.albedo, vec3(0.010, 0.0008, 0.0012), hole);
				o.rough = mix(o.rough, 0.5, hole);
				o.spec = mix(o.spec, 0.01, hole);
				o.cover = max(o.cover, ring);
			}
			continue;
		}

		// an axe's chop: the margins crushed and bruised along the whole wedge
		if (shape == 1) {
			float bm = nz_fbm2(vec2(s * 110.0 + seed, side * r * 120.0));
			float band = (1.0 - smoothstep(0.35, 1.0, (r - w) / (0.014 * (0.6 + 0.8 * bm)))) * same * smoothstep(0.02, 0.3, taper);
			vec3 grey = vec3(dot(o.albedo, vec3(0.04, 0.56, 0.40)));
			o.albedo = mix(o.albedo, grey * mix(vec3(0.30, 0.24, 0.32), vec3(0.12, 0.09, 0.14), bm), band * 0.9);
			// the crushed skin's pale broken edge, hard along both walls
			float wall_edge = (1.0 - smoothstep(0.0008, 0.0030, abs(r - w - 0.0022))) * same * smoothstep(0.15, 0.45, taper);
			o.albedo = mix(o.albedo, grey * 1.7 + vec3(0.045, 0.030, 0.028), wall_edge * (0.45 + 0.4 * bm));
			o.spec = mix(o.spec, 0.015, band);
			o.cover = max(o.cover, band);
		}
		// a tine's hole in cloth: a ring of burst, pale threads round it, one side wet and catching the light
		if (kind == EW_STAB && mark) {
			float ang = atan(dot(lat, tg), dot(lat, across));
			float burst = nz_value(vec2(ang * 6.0 + seed, seed * 2.0));
			float ring = (1.0 - smoothstep(0.0, 0.0022 + 0.005 * burst, r - w)) * same;
			o.albedo = mix(o.albedo, mix(vec3(0.055, 0.003, 0.006), o.albedo * 2.4 + vec3(0.03, 0.022, 0.02), step(0.62, burst)), ring * 0.85);
			float wet = (1.0 - smoothstep(0.0012, 0.0035, abs(r - w - 0.0012))) * smoothstep(0.2, 0.9, -dot(lat_dir, ew_down[k].xyz) * -1.0);
			o.albedo = mix(o.albedo, vec3(0.16, 0.006, 0.014), wet * same * (1.0 - dd));
			o.rough = mix(o.rough, 0.22, wet * same * (1.0 - dd));
			o.spec = mix(o.spec, 0.22, wet * same * (1.0 - dd));
			o.cover = max(o.cover, max(ring, wet * same));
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
		float bone_k = kind == EW_STAB ? 0.0 : smoothstep(0.72, 0.92, depth);
		if (bone_k > 0.0) {
			float off_c = (nz_value(vec2(s * 55.0 + seed, 1.0)) - 0.5) * 0.5;
			float bw = 0.24 * smoothstep(0.3, 0.75, taper) * smoothstep(0.35, 0.6, nz_value(vec2(s * 160.0 + seed, 8.0)));
			float b = (1.0 - smoothstep(bw * 0.6, bw + aa / max(w, 1e-4), abs(across2 / max(w, 1e-5) - off_c))) * step(0.001, bw);
			col = mix(col, ew_bone_color * (0.55 + 0.5 * clot), b * bone_k * 0.85);
		}
		// pale fat just under the lip, in broken stretches: broad on the far wall, a sliver on the near one
		float fat_n = nz_value(vec2(s * 95.0 + seed, side * 9.0));
		float fat = smoothstep(0.70, 0.82, x2) * (1.0 - smoothstep(0.96, 1.06, x2));
		fat *= smoothstep(0.2, 0.45, depth) * smoothstep(0.3, 0.7, taper) * smoothstep(0.28, 0.6, fat_n) * (kind == EW_STAB ? 0.25 : 1.0);
		// a puncture is nearly black at its bottom: it must read as a hole at sword distance
		float hole = kind == EW_STAB ? (1.0 - smoothstep(0.35, 0.95, xc)) : 0.0;
		col = mix(col, mix(ew_fat_color, ew_flesh_color, 0.1 + 0.4 * clot), fat * 0.85);
		// the very edge of the skin, dark with blood; occlusion deeper down
		col *= mix(1.0, 0.4, smoothstep(0.95, 1.1, x2) * (1.0 - smoothstep(1.3, 1.7, x2)));
		col *= mix(0.5, 1.0, smoothstep(0.0, 0.85, xc));
		col = mix(col, mix(col * 0.55, vec3(0.03, 0.008, 0.008), 0.35), dd);
		col *= 1.0 - 0.75 * hole;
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
