// Blood on a surface that moves (skin, cloth, held weapons). Shared by master_skin and master_world.
// art-direction.md 10: wet red for 120 s, then dried brown. Instance uniforms (set per mesh by BloodFx.stain()):
//   blood_amount 0..1 coverage, blood_dry 0..1 (0 = fresh and wet, 1 = dried and matte).
// Blood is dark, never cartoon red: fresh = palette Arterial #8E0F14 pushed darker, dried = #3D1412.
// Needs noise.gdshaderinc. Call blood_apply() from fragment() after the base albedo is known.

instance uniform float blood_amount : hint_range(0.0, 1.0) = 0.0;
instance uniform float blood_dry : hint_range(0.0, 1.0) = 0.0;

group_uniforms blood;
uniform vec3 blood_wet_color : source_color = vec3(0.19, 0.0042, 0.0065);
uniform vec3 blood_dry_color : source_color = vec3(0.062, 0.0125, 0.0085);
uniform float blood_scale : hint_range(0.5, 4.0) = 1.0;     // pattern size multiplier
group_uniforms;

// p: object-space position (metres). mask 0..1: where the surface collects blood (skin: UV2.y, else 0.5).
// Returns coverage 0..1 and edits albedo, roughness, specular scale.
float blood_apply(vec3 p, float mask, float amount, float dry, inout vec3 albedo, inout float rough, inout float spec_k) {
	amount = clamp(amount, 0.0, 1.0);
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
	vec3 col = mix(wet_c, blood_dry_color * mix(1.0, 0.8, thick), clamp(dry, 0.0, 1.0));
	albedo = mix(albedo, col, cov * 0.96);
	rough = mix(rough, mix(0.12, 0.78, clamp(dry, 0.0, 1.0)), cov);
	spec_k = mix(spec_k, mix(1.0, 0.45, clamp(dry, 0.0, 1.0)), cov);
	return cov;
}
