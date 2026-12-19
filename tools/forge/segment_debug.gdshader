// Debug view for segmented bodies (architecture.md 6.4). Proof tool only: master_skin is the real shader.
// mode 0: vertex tint (the forge's COLOR_0); 1: colour by segment id (UV2.x); 2: tint, caps red; 3: colour by wear (UV2.y).
shader_type spatial;
render_mode cull_back;

uniform int mode = 0;
uniform int severed_mask = 0;   // bit i set: segment i hidden
uniform int keep_only = 0;      // non-zero: only segments whose bit is set are visible

varying flat vec3 seg_colour;
varying flat float is_cap;

vec3 palette(int i) {
	vec3 p[13] = vec3[13](
		vec3(0.85, 0.25, 0.20), vec3(0.95, 0.85, 0.30), vec3(0.25, 0.55, 0.90), vec3(0.30, 0.80, 0.40),
		vec3(0.70, 0.35, 0.85), vec3(0.95, 0.60, 0.25), vec3(0.25, 0.80, 0.80), vec3(0.85, 0.40, 0.60),
		vec3(0.55, 0.85, 0.25), vec3(0.35, 0.40, 0.85), vec3(0.85, 0.75, 0.55), vec3(0.15, 0.55, 0.45),
		vec3(0.60, 0.30, 0.20));
	return p[clamp(i, 0, 12)];
}

bool seg_hidden(int s) {
	bool hid = ((severed_mask >> s) & 1) == 1;
	if (keep_only != 0 && ((keep_only >> s) & 1) == 0) {
		hid = true;
	}
	return hid;
}

void vertex() {
	int seg = int(floor(UV2.x * 16.0));
	bool cap = UV2.y > 1.0;
	bool hidden = seg_hidden(seg);
	if (cap) {
		int partner = int(floor((UV2.y - 1.0) * 16.0));
		hidden = hidden || !seg_hidden(partner);
	}
	if (hidden) {
		VERTEX = vec3(0.0);
	}
	seg_colour = palette(seg);
	is_cap = cap ? 1.0 : 0.0;
}

void fragment() {
	vec3 c = COLOR.rgb * 2.2;
	if (mode == 1) {
		c = seg_colour;
		if (is_cap > 0.5) {
			c = seg_colour * 0.45;
		}
	} else if (mode == 3) {
		c = vec3(0.0);
	}
	if (mode == 2 && is_cap > 0.5) {
		c = vec3(0.75, 0.08, 0.06);
	}
	ALBEDO = c;
	ROUGHNESS = 0.85;
}
