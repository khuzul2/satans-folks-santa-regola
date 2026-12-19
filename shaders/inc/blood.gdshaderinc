// Blood on a surface that moves (skin, cloth, held weapons). Shared by master_skin and master_world.
// art-direction.md 10: wet red for 120 s, then dried brown. Instance uniforms (set per mesh by BloodFx.stain()):
//   blood_amount 0..1 coverage, blood_dry 0..1 (0 = fresh and wet, 1 = dried and matte).
// Blood is dark, never cartoon red: fresh = palette Arterial #8E0F14 pushed darker, dried = #3D1412 lifted to a maroon-brown
// so that it does not read grey under the noon sun. blood_mask_scale = 0 on a material makes it blood-proof (eyes, beaks).
// blood_apply(): old whole-surface coverage (weapons, master_world). blood_apply_splats(): master_skin, blood where wounds are.
// Needs noise.gdshaderinc. Call blood_apply() from fragment() after the base albedo is known.

instance uniform float blood_amount : hint_range(0.0, 1.0) = 0.0;
instance uniform float blood_dry : hint_range(0.0, 1.0) = 0.0;

group_uniforms blood;
uniform vec3 blood_wet_color : source_color = vec3(0.557, 0.059, 0.078);      // #8E0F14 arterial, fresh and wet
uniform vec3 blood_dry_color : source_color = vec3(0.239, 0.078, 0.071);   // thick dried: #3D1412 (art-direction.md 1), maroon not grey
uniform vec3 blood_dry_thin_color : source_color = vec3(0.30, 0.085, 0.06);   // thin dried: rust brown
uniform float blood_mask_scale : hint_range(0.0, 1.0) = 1.0;               // 0 = this material never takes blood
uniform float blood_scale : hint_range(0.5, 4.0) = 1.0;     // pattern size multiplier
group_uniforms;

// p: object-space position (metres). mask 0..1: where the surface collects blood (skin: UV2.y, else 0.5).
// Returns coverage 0..1 and edits albedo, roughness, specular scale.
float blood_apply(vec3 p, float mask, float amount, float dry, inout vec3 albedo, inout float rough, inout float spec_k) {
	amount = clamp(amount, 0.0, 1.0) * blood_mask_scale;
	if (amount < 0.003) {
		return 0.0;
	}
	vec3 q = p * blood_scale;
	// runs: stretched along y; blotches: isotropic; the mask pulls blood to the wounded zones
	float runs = nz_fbm2(vec2(q.x * 9.0 + q.z * 7.0, q.y * 2.4) + 3.1);
	float blot = nz_fbm2(q.xz * 8.0 + vec2(q.y * 5.0, 1.7));
	float field = mix(blot, runs, 0.45) * 0.72 + mask * 0.28;
	float thr = 1.0 - amount * 0.8;
	float cov = smoothstep(thr - 0.05, thr + 0.05, field);
	float thick = smoothstep(thr, thr + 0.22, field);       // the middle of a patch is thicker
	vec3 wet_c = blood_wet_color * mix(1.0, 0.45, thick);
	vec3 col = mix(wet_c, mix(blood_dry_thin_color, blood_dry_color, thick), clamp(dry, 0.0, 1.0));
	albedo = mix(albedo, col, cov * 0.96);
	rough = mix(rough, mix(mix(0.3, 0.2, thick), 0.9, clamp(dry, 0.0, 1.0)), cov);
	spec_k = mix(spec_k, mix(1.0, 0.25, clamp(dry, 0.0, 1.0)), cov);
	return cov;
}

// Skin and cloth: blood gathers at up to 4 wound splats (xyz = model-space position, w = radius in m, 0 = unused) and runs down
// from them (gravity = -y in model space; `ages` = seconds since each wound, the run lengthens for about 25 s). The global
// amount alone only freckles the surface (a light speckle), it never coats it. `wet` 0..1 = how much blood there is overall.
// n1, n2: two noise values 0..1 of the fragment, computed once by the caller (shared by every splat).
float blood_apply_splats(vec3 p, float amount, float dry, vec4 s0, vec4 s1, vec4 s2, vec4 s3, vec4 ages, float n1, float n2, float n3,
		inout vec3 albedo, inout float rough, inout float spec_k) {
	float wet = clamp(amount, 0.0, 1.0) * blood_mask_scale;
	if (wet < 0.003) {
		return 0.0;
	}
	float body = 0.0;       // dense pool of the wound
	float run = 0.0;        // rivulets running down
	float spatter = 0.0;    // droplets around it
	float near = 0.0;       // how close the nearest wound is: blood belongs near wounds, never over the whole torso
	float soak = 0.0;       // the cloth soaked around the wound
	float strength = smoothstep(0.0, 0.25, wet);
	vec4 sp[4] = vec4[4](s0, s1, s2, s3);
	for (int i = 0; i < 4; i++) {
		float r = sp[i].w;
		if (r <= 0.0001) {
			continue;
		}
		vec3 d = p - sp[i].xyz;
		float dist = length(d) / r;
		float edge = dist + (n1 - 0.5) * 0.7;
		body = max(body, 1.0 - smoothstep(0.55, 1.1, edge));
		near = max(near, 1.0 - smoothstep(1.2, 4.0, dist));
		soak = max(soak, (1.0 - smoothstep(0.4, 2.4, dist + (n1 - 0.5) * 0.9)) * 0.75);
		// run-down: below the wound (d.y < 0), narrow rivulets whose count comes from noise across the width
		float len = r * (1.2 + 5.0 * clamp(ages[i] / 25.0, 0.0, 1.0));
		float below = -d.y;
		float across = length(d.xz) / (r * 1.1);
		float rivulet = smoothstep(0.35, 0.65, n2);
		float width = mix(0.55, 0.2, clamp(below / max(len, 0.001), 0.0, 1.0));
		float in_run = step(0.0, below) * (1.0 - smoothstep(len * 0.75, len, below)) * (1.0 - smoothstep(width * 0.6, width, across)) * rivulet;
		run = max(run, in_run);
		// spatter: flecks out to 2.6 radii, thinning with distance
		float fleck = smoothstep(0.7 - 0.25 * (1.0 - smoothstep(1.0, 2.6, dist)), 0.82, n3) * (1.0 - smoothstep(1.0, 2.6, dist));
		spatter = max(spatter, fleck);
	}
	float speckle = smoothstep(1.0 - 0.1 * wet, 1.0 - 0.1 * wet + 0.03, n3 * 0.7 + n1 * 0.3) * 0.55 * near;   // the global amount: freckles only, and only close to a wound
	float cov = clamp(max(max(max(body, soak * 0.7), run * 0.9), max(spatter * 0.85, 0.0)) * strength, 0.0, 1.0);
	cov = max(cov, speckle);
	float thick = clamp(body * strength * smoothstep(0.1, 0.5, wet) * (1.0 - 0.5 * smoothstep(0.3, 0.9, n1)), 0.0, 1.0);
	float dd = clamp(dry, 0.0, 1.0);
	vec3 wet_c = blood_wet_color * mix(1.0, 0.45, thick);
	vec3 col = mix(wet_c, mix(blood_dry_thin_color, blood_dry_color, thick), dd);
	albedo = mix(albedo, col, cov * 0.96);
	rough = mix(rough, mix(mix(0.3, 0.2, thick), 0.9, dd), cov);
	spec_k = mix(spec_k, mix(1.0, 0.25, dd), cov);
	return cov;
}
