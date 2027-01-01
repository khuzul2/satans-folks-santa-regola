// craft_coals: charcoal in the iron dish of the brewing bench (tools/forge/craft, shapes.coals). `glow` 0: grey and dead, a thread of red deep between
// the lumps at 0.2, 1: blown bright. Vertex colour: r the lump's own number, g how shut in the place is (the heat lies there), b 1 on the ash bed.
shader_type spatial;
render_mode cull_back, shadows_disabled;

#include "res://shaders/inc/viewmodel.gdshaderinc"
#include "res://shaders/inc/viewmodel_projection.gdshaderinc"
#include "res://shaders/inc/noise.gdshaderinc"

uniform float glow : hint_range(0.0, 1.0) = 0.25;
uniform vec3 ash_color : source_color = vec3(0.40, 0.385, 0.365);
uniform vec3 char_color : source_color = vec3(0.105, 0.098, 0.092);
uniform vec3 hot_color : source_color = vec3(1.0, 0.20, 0.035);
uniform vec3 core_color : source_color = vec3(1.0, 0.50, 0.14);
uniform float energy : hint_range(0.0, 12.0) = 4.2;            // at `glow` 1, in the hottest cracks
uniform float pulse_speed : hint_range(0.0, 6.0) = 0.9;

varying vec3 v_at;
varying vec3 v_up;
varying vec3 v_own;

void vertex() {
	v_at = VERTEX;
	v_up = NORMAL;
	v_own = COLOR.rgb;
	if (vm_params.x > 0.0) {
		PROJECTION_MATRIX = viewmodel_projection(PROJECTION_MATRIX, MODELVIEW_MATRIX, VERTEX, vm_params);
	}
}

float around(vec3 p, vec3 n, float scale) {
	vec3 w = abs(n) + 0.05;
	w /= w.x + w.y + w.z;
	return nz_fbm2(p.yz * scale) * w.x + nz_fbm2(p.xz * scale + 5.0) * w.y + nz_fbm2(p.xy * scale + 11.0) * w.z;
}

void fragment() {
	float own = v_own.r;
	float bed = step(0.5, v_own.b);
	vec3 p = v_at + own * 3.7 * (1.0 - bed);
	float big = around(p, v_up, 70.0);
	float mid = around(p, v_up, 230.0);
	float fine = around(p, v_up, 900.0);
	// charcoal keeps the wood it was: fine lines along one way of every lump, cracks across
	float along = nz_value(vec2(dot(p, normalize(vec3(own - 0.5, 0.25, 0.5 - fract(own * 7.0)))) * 1500.0, own * 40.0));
	float crack = 1.0 - smoothstep(0.0, 0.045, abs(around(p + 0.31, v_up, 120.0) - 0.5));      // where it split in the fire
	vec3 coal = char_color * (0.45 + 0.75 * along + 0.5 * mid);
	float ash = smoothstep(0.10, 0.75, v_up.y + 0.9 * (big - 0.5) + 0.5 * (fine - 0.5) + 0.25 * (fract(own * 5.3) - 0.5));
	ash *= 1.0 - 0.30 * smoothstep(0.55, 1.0, glow);                       // blown off
	vec3 c = mix(coal, ash_color * (0.50 + 0.8 * fine), ash * 0.80);
	c = mix(c, ash_color * (0.35 + 0.75 * mid) * (0.7 + 0.6 * fine), bed);
	ALBEDO = c * mix(1.0, 0.45, v_own.g);
	ROUGHNESS = 0.96;
	SPECULAR = 0.12;
	// the heat: deep between the lumps, in the cracks, at their lower edges; every lump breathes in its own time
	float slow = 0.80 + 0.20 * sin(TIME * pulse_speed * (0.7 + 0.6 * own) + own * 40.0) * (0.6 + 0.8 * nz_value(vec2(TIME * 0.7, own * 60.0)));
	float reach = mix(0.88, 0.24, clamp(glow, 0.0, 1.0));        // how shut in a place must be to be red
	float deep = smoothstep(reach, reach + 0.42, v_own.g + 0.45 * (big - 0.5) + 0.38 * (own - 0.5));
	float vein = (1.0 - bed) * crack * smoothstep(0.35, 0.9, glow) * smoothstep(0.25, 0.6, big + 0.25 * v_own.g);
	float heat = clamp(deep * mix(0.80, 1.0, crack) + 0.6 * vein, 0.0, 1.0) * mix(1.0, 0.45, ash * (1.0 - 0.6 * deep)) * mix(1.0, 0.55, bed);
	heat *= mix(1.0, mix(0.35, 0.8, glow), (1.0 - bed) * smoothstep(0.25, 0.85, v_up.y));                 // a lump is dark on top, under its own ash
	heat *= smoothstep(0.0, 0.10, glow) * slow;
	float power = energy * mix(0.10, 1.0, pow(clamp(glow, 0.0, 1.0), 1.6));
	vec3 fire = mix(hot_color * vec3(0.62, 0.42, 0.30), hot_color, smoothstep(0.20, 0.70, heat));                // dark red at its edge
	fire = mix(fire, core_color, smoothstep(0.70, 1.0, heat) * smoothstep(0.35, 1.0, glow));
	EMISSION = fire * heat * heat * power;
	AO = 1.0 - 0.85 * v_own.g;
	AO_LIGHT_AFFECT = 0.6;
}
