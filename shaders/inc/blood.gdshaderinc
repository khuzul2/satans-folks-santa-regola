// Blood on a surface that moves (skin, cloth, held weapons). Shared by master_skin and master_world.
// art-direction.md 10: wet red for 120 s, then dried brown. Instance uniforms (set per mesh by BloodFx.stain()):
//   blood_amount 0..1 coverage, blood_dry 0..1 (0 = fresh and wet, 1 = dried and matte).
// Blood is dark, never cartoon red: fresh = palette Arterial #8E0F14 pushed darker, dried = #3D1412 lifted to a maroon-brown
// so that it does not read grey under the noon sun. blood_mask_scale = 0 on a material makes it blood-proof (eyes, beaks).
// blood_apply(): old whole-surface coverage (weapons, master_world). blood_apply_splats(): master_skin, blood where wounds are.
// Needs noise.gdshaderinc. Call blood_apply() from fragment() after the base albedo is known.

instance uniform float blood_amount : hint_range(0.0, 1.0) = 0.0;
instance uniform float blood_dry : hint_range(0.0, 1.0) = 0.0;
// (blood_zone, the weapon zone, is an instance uniform of master_world only: master_skin is at its instance-uniform budget.)

group_uniforms blood;
uniform vec3 blood_wet_color : source_color = vec3(0.40, 0.045, 0.06);       // #8E0F14 arterial, fresh and wet
uniform vec3 blood_dry_color : source_color = vec3(0.239, 0.078, 0.071);   // thick dried: #3D1412 (art-direction.md 1), maroon not grey
uniform vec3 blood_dry_thin_color : source_color = vec3(0.30, 0.085, 0.06);   // thin dried: rust brown
uniform float blood_mask_scale : hint_range(0.0, 1.0) = 1.0;               // 0 = this material never takes blood
uniform float blood_scale : hint_range(0.5, 4.0) = 1.0;     // pattern size multiplier
// Held pieces (blade, tines, head in the player's hands). The grade greys any colour that is dim or washed out, so the
// stain replaces the steel under it: nothing grey shows through, and no white sheen that a lantern turns copper.
uniform vec3 blood_held_color : source_color = vec3(0.45, 0.004, 0.075);        // the wet film
uniform vec3 blood_held_deep_color : source_color = vec3(0.27, 0.002, 0.045);    // where it lies thick: about half as bright
uniform vec3 blood_held_dry_color : source_color = vec3(0.30, 0.012, 0.060);     // dried thin: dull dark red
uniform vec3 blood_held_dry_deep_color : source_color = vec3(0.23, 0.008, 0.045);   // dried thick
uniform float blood_held_specular : hint_range(0.0, 1.0) = 0.0;
uniform float blood_held_specular_dry : hint_range(0.0, 1.0) = 0.0;
uniform float blood_held_lamp : hint_range(0.0, 1.0) = 0.13;              // share of a lamp's light the stain takes: a hand away it read as paint
uniform float blood_held_roughness : hint_range(0.0, 1.0) = 0.55;
uniform float blood_held_roughness_dry : hint_range(0.0, 1.0) = 0.92;
// Share of the bloodied steel a stain covers at blood amount a: blood_held_reach * min(0.8 * (a - 0.075), 0.42 + 0.45 * (a - 0.6)),
// so 0.15 about 6%, one hit (0.45) about 30%, 0.6 42%, 1.0 60%.
uniform float blood_held_reach : hint_range(0.0, 1.0) = 1.0;
// The range the noise field really takes on a wide head and on a thin blade (measured on the meshes), remapped to 0..1.
uniform vec2 blood_held_field_head = vec2(0.37, 0.785);
uniform vec2 blood_held_field_blade = vec2(0.33, 0.73);
// A head that stands out sideways from the haft (an axe): heavy at the edge (large x), thin at the thick eye and poll.
uniform vec2 blood_held_edge_x = vec2(0.05, 0.17);                        // m from the haft: the bias rises between the two
uniform float blood_held_edge_bias = 0.07;
uniform float blood_held_poll_bias = 0.05;
// The hand axe (its own material): 1 = the stain gathers from the ground edge (blood_held_edge_x) toward the eye in a ragged
// front with short fingers, instead of the bands across the head that read as painted stripes on so wide a plate.
uniform float blood_held_from_edge : hint_range(0.0, 1.0) = 0.0;
// Skin and cloth (blood_apply_splats): soaked fabric, not paint on top. The colour is the pigment, but never lighter than
// the surface under it seen through the blood (surface x filter + floor, linear), so a stain darkens black wool as well as linen.
// share of the surface a full stain replaces. On a pale body (the Revived) the 3% left of it turned the night's red brown
uniform float blood_cover : hint_range(0.9, 1.0) = 0.97;
uniform vec3 blood_soak_color : source_color = vec3(0.22, 0.008, 0.024);    // wet in cloth: darker than the arterial on a blade
uniform vec3 blood_soak_dry_color : source_color = vec3(0.165, 0.045, 0.055);      // thick dried in cloth: maroon and flat; browner read as mud under the lantern
uniform vec3 blood_soak_dry_thin_color : source_color = vec3(0.19, 0.060, 0.065);  // thin dried in cloth: red-brown
uniform vec3 blood_soak_filter_wet = vec3(0.85, 0.035, 0.09);
uniform vec3 blood_soak_filter_dry = vec3(0.75, 0.16, 0.22);                // dried keeps a little more green: darker red, not brown
uniform vec3 blood_soak_floor_wet = vec3(0.008, 0.0004, 0.0004);            // shows as dark red even on black cloth
uniform vec3 blood_soak_floor_dry = vec3(0.005, 0.003, 0.002);
uniform float blood_soak_specular_wet : hint_range(0.0, 1.0) = 0.06;        // low: a lantern a metre off must not glint pale
uniform float blood_soak_specular_dry : hint_range(0.0, 1.0) = 0.04;
uniform float blood_soak_roughness_wet : hint_range(0.0, 1.0) = 0.62;       // at the thick middle of a wound
uniform float blood_soak_roughness_thin : hint_range(0.0, 1.0) = 0.75;
uniform float blood_soak_roughness_dry : hint_range(0.0, 1.0) = 0.95;
group_uniforms;

// p: object-space position (metres). mask 0..1: where the surface collects blood (skin: UV2.y, else 0.5).
// Returns coverage 0..1 and edits albedo, roughness, specular scale.
float blood_apply(vec3 p, float mask, float amount, float dry, float zone, float held, inout vec3 albedo, inout float rough, inout float spec_k) {
	amount = clamp(amount, 0.0, 1.0) * blood_mask_scale;
	if (amount < 0.003) {
		return 0.0;
	}
	vec3 q = p * blood_scale;
	float dd = clamp(dry, 0.0, 1.0);
	if (held > 0.5) {
		// Two noise lookups and a fleck: broad patches, and fine runs that follow the steel (along a thin blade, from the edge
		// of a wide head towards its eye). The end of the zone raises the threshold, so it breaks up instead of fading.
		bool head = abs(p.x) > 0.035 || abs(p.z) > 0.007;
		float patches = nz_fbm2(q.xz * 8.0 + vec2(q.y * 5.0, 1.7));
		float runs_h = nz_fbm2((head ? vec2(q.y * 34.0 + patches * 7.0, (q.x + q.z) * 11.0) : vec2((q.x + q.z) * 70.0 + patches * 4.0, q.y * 13.0)) + 5.9);
		float speck = nz_value(vec2(q.x * 95.0 + q.z * 75.0, q.y * 95.0));
		float edge = smoothstep(blood_held_edge_x.x, blood_held_edge_x.y, p.x);
		float poll = (1.0 - smoothstep(0.035, 0.06, p.x)) * smoothstep(0.007, 0.014, abs(p.z));
		float field = mix(patches, runs_h, 0.55) + edge * blood_held_edge_bias - poll * blood_held_poll_bias;
		vec2 range = head ? blood_held_field_head : blood_held_field_blade;
		if (head && blood_held_from_edge > 0.5) {
			// toward the edge more: broad blots, a front of uneven depth, and a run or two that reach on toward the eye
			float blots = nz_fbm2(vec2(q.y * 30.0 + patches * 2.0, q.x * 26.0 + q.z * 20.0) + 2.3);
			float wander = nz_fbm2(vec2(q.y * 27.0 + blots * 1.7, q.x * 19.0) + 7.7) - 0.5;
			float run = smoothstep(0.62, 0.80, nz_value(vec2(q.y * 41.0 + wander * 2.0, 3.7)));
			float reach_x = p.x + wander * 0.075 + run * 0.05;
			field = blots * 0.45 + smoothstep(0.06, 0.19, reach_x) * 0.55;
			range = vec2(0.2, 0.82);
		}
		float u = smoothstep(range.x, range.y, field);          // about evenly spread over 0..1, so 1 - u < cover is that share
		float cover = blood_held_reach * max(min(0.8 * (amount - 0.075), 0.42 + 0.45 * (amount - 0.6)), 0.0);
		float ragged = clamp(1.0 - zone + (speck - 0.5) * 0.9 * step(zone, 0.99), 0.0, 1.0);   // a torn end, not a soft one
		float thr = 1.0 - cover + ragged * 0.35;
		float body = smoothstep(thr - 0.025, thr + 0.025, u) * mix(0.72, 1.0, smoothstep(thr, thr + 0.12, u));
		float spatter = step(0.77, speck) * step(thr - min(cover, 0.14), u);             // drops just beyond the ragged edge
		float held_cov = max(body, spatter * 0.9) * step(0.02, zone) * step(0.001, cover) * (1.0 - dd * step(mix(speck, runs_h, 0.6), 0.42));   // dried blood flakes off
		float deep = smoothstep(thr + 0.18, thr + 0.40, u);
		albedo = mix(albedo, mix(mix(blood_held_color, blood_held_deep_color, deep),
				mix(blood_held_dry_color, blood_held_dry_deep_color, deep), dd), held_cov);
		rough = mix(rough, mix(blood_held_roughness, blood_held_roughness_dry, dd), held_cov);
		spec_k = mix(spec_k, mix(blood_held_specular, blood_held_specular_dry, dd), held_cov);
		return held_cov;
	}
	amount = min(amount, 0.6);      // never flat red
	// runs: stretched along y; blotches: isotropic; the mask pulls blood to the wounded zones
	float runs = nz_fbm2(vec2(q.x * 9.0 + q.z * 7.0, q.y * 2.4) + 3.1);
	float blot = nz_fbm2(q.xz * 8.0 + vec2(q.y * 5.0, 1.7));
	float streak = nz_fbm2(vec2(q.x * 5.0 + q.z * 4.0, q.y * 0.9) + 8.2);    // long streaks along the blade
	float field = mix(blot, runs, 0.45) * 0.55 + streak * 0.3 + mask * 0.15;
	float thr = 1.0 - amount * 0.85 - 0.14 * zone;
	float cov = smoothstep(thr - 0.08, thr + 0.08, field) * 0.92 * zone;
	float thick = smoothstep(thr, thr + 0.25, field);       // the middle of a patch is thicker
	vec3 wet_c = blood_wet_color * 0.72 * mix(1.0, 0.45, thick);     // dark wine, about #4D0A0C: lit by the lantern it must not turn bright red
	vec3 col = mix(wet_c, mix(blood_dry_thin_color, blood_dry_color, thick), clamp(dry, 0.0, 1.0));
	col *= mix(1.0, 0.7, clamp(dry, 0.0, 1.0));              // dried blood darkens
	albedo = mix(albedo, col, cov * 0.9);
	float rough_b = mix(mix(0.34, 0.24, thick), 0.9, clamp(dry, 0.0, 1.0));
	float spec_b = mix(0.8, 0.25, clamp(dry, 0.0, 1.0));
	rough = mix(rough, rough_b, cov);
	spec_k = mix(spec_k, spec_b, cov);
	return cov;
}

// Skin and cloth: blood gathers at up to 4 wound splats (xyz = model-space position, w = radius in m, 0 = unused) and runs down
// from them (gravity = -y in model space; `ages` = seconds since each wound, the run lengthens for about 25 s). The global
// amount alone only freckles the surface (a light speckle), it never coats it. `wet` 0..1 = how much blood there is overall.
// `lift` 0..1: cloth of a person by day (VIS-29). There the stain takes the colours of the blood on blades and is not
// held under the cloth: dim as above, the grade no longer saw red in it and, almost blind to red in its grey, painted
// it black. `weave` 0.75..1.25: the cloth's own fine paint, so the blood lies in it.
// `thread` = the body's UV in metres (xy) and how near the eye is (z): patterns taken from the skinned position crawl.
float blood_apply_splats(vec3 p, float amount, float dry, vec4 s0, vec4 s1, vec4 s2, vec4 s3, vec4 ages,
		float lift, float weave, vec3 thread, inout vec3 albedo, inout float rough, inout float spec) {
	float wet = clamp(amount, 0.0, 1.0) * blood_mask_scale;
	if (wet < 0.003) {
		return 0.0;
	}
	float body = 0.0;       // dense pool of the wound
	float run = 0.0;        // rivulets running down
	float spatter = 0.0;    // droplets around it
	float soak = 0.0;       // the cloth soaked around the wound
	float core = 0.0;       // the day's darker core: off the middle, ragged and sagging, or the stain reads as a target
	float strength = smoothstep(0.0, 0.25, wet);
	float thick_k = 0.0;    // the pool, broken up by its own noise
	float speckle = 0.0;    // the global amount: freckles only, and only close to a wound
	vec4 sp[4] = vec4[4](s0, s1, s2, s3);
	for (int i = 0; i < 4; i++) {
		float r = sp[i].w;
		if (r <= 0.0001) {
			continue;
		}
		vec3 d = p - sp[i].xyz;
		float dist = length(d) / r;
		// run-down: below the wound (d.y < 0), narrow rivulets whose count comes from noise across the width
		float len = r * (1.2 + 5.0 * clamp(ages[i] / 25.0, 0.0, 1.0));
		float below = -d.y;
		float across = length(d.xz) / (r * 1.1);
		if (dist > 2.6 && (below < 0.0 || below > len || across > 0.6)) {
			continue;       // out of this wound's reach
		}
		// The noise lies around the wound's own centre (BloodFx moves that with the body, so the pattern travels along), with
		// an offset of its own so two wounds do not look alike. Each wound has its own, so no seam where one ends
		vec3 q3 = d + vec3(7.31, 3.17, 5.93) * float(i);
		float n1 = nz_fbm2(vec2(q3.x * 23.0 + q3.z * 19.0, q3.y * 7.0) + 5.3);
		float n2 = nz_fbm2(vec2(q3.x * 17.0 + q3.z * 13.0, q3.y * 1.2) + 1.7);
		float n3 = nz_fbm2(vec2(q3.x * 34.0 + q3.z * 27.0, q3.y * 31.0) + 2.9);
		float edge = dist + (n1 - 0.5) * 0.7;
		float body_i = 1.0 - smoothstep(0.35, 1.15, edge);
		body = max(body, body_i);
		thick_k = max(thick_k, body_i * (1.0 - 0.5 * smoothstep(0.3, 0.9, n1)));
		float near_i = 1.0 - smoothstep(0.8, 2.6, dist);
		speckle = max(speckle, smoothstep(1.0 - 0.1 * wet, 1.0 - 0.1 * wet + 0.12, n3 * 0.7 + n1 * 0.3) * 0.5 * near_i * near_i);
		vec2 q = vec2((d.x + d.z) / r + 0.24 + (n3 - 0.5) * 0.5, d.y / r - 0.10);
		q.y *= q.y < 0.0 ? 0.5 : 1.0;
		core = max(core, 1.0 - smoothstep(0.15, 0.6, length(q) + (n1 - 0.5) * 1.1 + (n2 - 0.5) * 0.4));
		soak = max(soak, (1.0 - smoothstep(0.3, 1.5, dist + (n1 - 0.5) * 0.9)) * 0.45);
		float rivulet = smoothstep(0.3, 0.75, n2);
		float width = mix(0.55, 0.2, clamp(below / max(len, 0.001), 0.0, 1.0));
		float in_run = step(0.0, below) * (1.0 - smoothstep(len * 0.75, len, below)) * (1.0 - smoothstep(width * 0.3, width, across)) * rivulet;
		run = max(run, in_run);
		// spatter: flecks out to 2.6 radii, thinning with distance
		float fleck = smoothstep(0.66 - 0.2 * (1.0 - smoothstep(1.0, 2.6, dist)), 0.9, n3) * (1.0 - smoothstep(1.0, 2.6, dist));
		spatter = max(spatter, fleck);
	}
	float cov = clamp(max(max(max(body, soak * 0.7), run * 0.9), max(spatter * 0.85, 0.0)) * strength, 0.0, 1.0);
	cov = max(cov, speckle);
	float thick = clamp(thick_k * strength * smoothstep(0.1, 0.5, wet), 0.0, 1.0);
	float dd = clamp(dry, 0.0, 1.0);
	vec3 wet_c = blood_soak_color * 0.72 * mix(1.0, 0.6, thick);
	vec3 col = mix(wet_c, mix(blood_soak_dry_thin_color, blood_soak_dry_color, thick), dd);
	col *= mix(1.0, 0.8, dd);
	col = min(col, albedo * mix(blood_soak_filter_wet, blood_soak_filter_dry, dd) + mix(blood_soak_floor_wet, blood_soak_floor_dry, dd));
	float deep = core * strength;
	vec3 bright = mix(mix(blood_held_color, blood_held_deep_color, deep),
			mix(blood_held_dry_color, blood_held_dry_deep_color, deep * 0.6), dd);   // the full dried tone fell below the window
	col = mix(col, bright * weave, lift);
	if (lift > 0.0 && cov > 0.02) {
		// the rim creeps along the threads (about 4 mm), neither a sticker's edge nor a wide half-red band
		float grain = (nz_value(thread.xy * 240.0) - 0.5) * thread.z;
		float soaked = smoothstep(0.08, 0.66, cov + (weave - 1.0) * 0.6 + grain * 0.45 * (1.0 - smoothstep(0.75, 0.95, cov)));
		cov = mix(cov, soaked, lift);
	}
	albedo = mix(albedo, col, cov * blood_cover);
	rough = mix(rough, mix(mix(blood_soak_roughness_thin, blood_soak_roughness_wet, thick), blood_soak_roughness_dry, dd), cov);
	spec = mix(spec, mix(blood_soak_specular_wet, blood_soak_specular_dry, dd), cov);
	return cov;
}

// How much of a piece the blood reaches: 1 inside the zone measured from the tip down, 0 below it. The reach grows with the
// amount (0 .. 50% of the piece), with a ragged lower edge. zone = (tip y, length); length 0 = no zone.
float blood_zone_k(vec3 p, float amount, vec2 zone, float edge_noise) {
	if (zone.y <= 0.0001) {
		return 1.0;
	}
	float t = (zone.x - p.y) / mod(zone.y, 10.0);            // (10 added: master_world's blunt flag)                          // 0 at the tip, 1 at the far end
	float reach = mix(0.3, 0.5, clamp(amount / 0.6, 0.0, 1.0));   // the tip and edge take it first
	return 1.0 - smoothstep(reach - 0.12, reach, t + (edge_noise - 0.5) * 0.12);
}
