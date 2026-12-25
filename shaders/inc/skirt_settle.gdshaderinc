// The skirt of a dead woman sags (P3-71). Cloth to the ankles is weighted to the legs alone, so it stood up from the floor
// with them, 0.5 to 0.8 m high. Past the waist, along the line from the hips to the feet, the height over the ground plane is
// limited softly: low cloth stays as it is, high cloth comes down towards the cap (never past it, and never past the cloth
// below it, so nothing changes places) and spreads a little sideways. Set per corpse by SkirtSettle (src/render), off (w = 0)
// on every other body. World space. Arms and head are left alone. Used by master_skin, exact_skin and exact_inside.
// The shader that includes this declares the instance uniforms first (their slots go by the order of declaration):
// settle_plane (unit normal of the ground, dot(normal, a point of it)), settle_hip (hips; w: how far it has settled),
// settle_leg (unit, hips to feet along the ground; w: untouched below this height), settle_shape (cap height; ramp from, to,
// metres past the hips; widening).

// `seg` is the vertex's body segment (UV2.x). Only call it with settle_hip.w > 0.
void skirt_settle(mat4 model, int seg, inout vec3 vertex, inout vec3 normal, inout vec3 tangent, inout vec3 binormal) {
	if (seg != 0 && seg != 2 && seg < 9) {
		return;
	}
	vec3 up = settle_plane.xyz;
	vec3 along = settle_leg.xyz;
	vec3 at = (model * vec4(vertex, 1.0)).xyz;
	vec3 from_hip = at - settle_hip.xyz;
	float span = max(settle_shape.z - settle_shape.y, 0.01);
	float t = clamp((dot(from_hip, along) - settle_shape.y) / span, 0.0, 1.0);
	float height = dot(up, at) - settle_plane.w;
	float knee = settle_leg.w;
	float over = height - knee;
	if (t <= 0.0 || over <= 0.0) {
		return;
	}
	float amount = settle_hip.w * t * t * (3.0 - 2.0 * t);
	float room = max(settle_shape.x - knee, 0.01);
	float soft = knee + room * over / (over + room);
	float slope = room * room / ((over + room) * (over + room));
	float drop = soft - height;
	vec3 side = cross(up, along);
	float spread = settle_shape.w * amount * (-drop / max(height, 0.01)) * clamp(dot(from_hip, side), -0.5, 0.5);
	at += up * (drop * amount) + side * spread;
	// the normal of the lowered surface (the inverse transpose of the drop's Jacobian); the tangents follow the surface
	vec3 grad = up * (amount * (slope - 1.0)) + along * (settle_hip.w * 6.0 * t * (1.0 - t) / span * drop);
	float k = max(1.0 + dot(up, grad), 0.2);
	mat3 basis = mat3(model);
	mat3 back = inverse(basis);
	vec3 n = normalize(basis * normal);
	vec3 tn = basis * tangent;
	vec3 bn = basis * binormal;
	vertex += back * (at - (model * vec4(vertex, 1.0)).xyz);
	normal = normalize(back * (n - grad * (dot(up, n) / k)));
	tangent = normalize(back * (tn + up * dot(grad, tn)));
	binormal = normalize(back * (bn + up * dot(grad, bn)));
}
