// The held things' clip position as a projection matrix (VIS-10). Include after viewmodel.gdshaderinc, whose viewmodel_clip() it uses.

// VIS-10: a shader must not write POSITION, not even in this branch: Godot 4.7 then throws away the dual-paraboloid warp of omni shadow
// passes for the whole shader, and every lamp shadow of the surface lands in the wrong place. Assigned to PROJECTION_MATRIX, this gives the
// same clip position (the engine multiplies it by (VERTEX in view space, 1), so only the last column counts) and leaves VERTEX, VIEW, fog and
// normals alone. In a paraboloid pass it ignores the warp too, as POSITION did: the held things behave there as before.
mat4 viewmodel_projection(mat4 proj, mat4 modelview, vec3 vertex, vec4 vm) {
	return mat4(vec4(0.0), vec4(0.0), vec4(0.0), viewmodel_clip(proj, modelview, vertex, vm));
}
