shader_type spatial;
render_mode blend_mix, depth_draw_always;
#include "res://shaders/noise.gdshaderinc"
// The gravel track: stones in three sizes, two paler lanes where wheels have run, and a ragged edge.
uniform vec4 oval; // middle x and z, half length of its straights, radius of its bends
uniform float wide;
varying vec3 wp;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

// Stones: how far up this spot of one is, its own number, and which way it slopes.
vec4 stones(vec2 p) {
	vec2 cell = floor(p);
	float best = 9.0;
	vec2 to = vec2(0.0);
	float id = 0.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 c = cell + vec2(float(x), float(y));
			vec2 at = c + 0.15 + 0.7 * vec2(hash21(c), hash21(c + vec2(71.0, 13.0))) - p;
			float d = dot(at, at);
			if (d < best) {
				best = d;
				to = at;
				id = hash21(c + vec2(5.0, 91.0));
			}
		}
	}
	return vec4(1.0 - clamp(sqrt(best) * 1.35, 0.0, 1.0), id, to);
}

void fragment() {
	vec2 p = wp.xz - oval.xy;
	float side = length(vec2(p.x - clamp(p.x, -oval.z, oval.z), p.y)) - oval.w;
	float edge = wide * 0.5 - abs(side) + (fbm(wp.xz * 1.7) - 0.45) * 0.7;
	float far = smoothstep(5.0, 28.0, length(wp - CAMERA_POSITION_WORLD));
	vec4 a = stones(wp.xz * 38.0);
	vec4 b = stones(wp.xz * 85.0 + 7.0);
	vec4 top = a.y > 0.45 ? a : b;
	float light = mix(0.45 + 0.75 * top.y, 0.8, far) * mix(0.35 + 0.8 * smoothstep(0.0, 0.45, top.x), 0.86, far);
	float lanes = smoothstep(0.45, 0.1, abs(abs(side) - 0.75));
	vec3 c = mix(vec3(0.27, 0.25, 0.22), vec3(0.36, 0.33, 0.28), clamp(fbm(wp.xz * 0.5) + lanes * 0.45 - 0.2, 0.0, 1.0));
	c = mix(c, vec3(0.13, 0.11, 0.07), smoothstep(0.35, 0.0, edge) * 0.55);
	ALBEDO = c * light;
	vec3 n = normalize(vec3(-top.z, 0.9, -top.w) * vec3(1.0 - far, 1.0, 1.0 - far));
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	ROUGHNESS = 0.95;
	SPECULAR = 0.2;
	ALPHA = smoothstep(0.0, 0.12, edge);
}
