// viewmodel: the first-person arms and what they hold are drawn as if by a camera of their own with a narrower field of view,
// set back from the eye, and always in front of the world (P3-G). A wide world camera (75 degrees and up) stretches anything that is
// ten to fifty centimetres from it: forearms grow long and fat at the bottom edge. The picture of a narrow camera `push` metres further
// back is the same size at the reference depth but has far less perspective.
//
// Instance uniform `vm_params`: x = viewmodel field of view (vertical, degrees; 0 = off, the object is drawn by the world camera),
// y = reference depth (metres: the distance at which the viewmodel keeps the size the world camera would give it),
// z = depth squash (0 = the real depth, 1 = in front of everything), w = overall size (1 = the size the world camera gives at the reference depth). FpRig.mark_viewmodel sets it on every held mesh.
// Lighting is untouched: it is computed from the real world position, so the lantern and the fills still light what they should.
instance uniform vec4 vm_params = vec4(0.0);

vec4 viewmodel_clip(mat4 proj, mat4 modelview, vec3 vertex, vec4 vm) {
	vec4 v = modelview * vec4(vertex, 1.0);
	float tw = 1.0 / max(abs(proj[1][1]), 0.0001);
	float tv = tan(radians(clamp(vm.x, 10.0, 120.0) * 0.5));
	float f = max(tw / tv, 1.0);
	vec4 real = proj * v;
	vec4 c = proj * vec4(v.xy, v.z - vm.y * (f - 1.0), 1.0);
	c.xy *= f * vm.w;
	c.z = min(mix(real.z, real.w * 0.9995, clamp(vm.z, 0.0, 1.0)), c.w * 0.9999);
	return vec4(c.xy, c.z, c.w);
}
