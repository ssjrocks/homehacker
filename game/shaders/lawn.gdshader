shader_type spatial;
#include "res://shaders/noise.gdshaderinc"
// The ground of a neighbour's lawn, with the stripes that a mower leaves. The map is that of lawn_blades.
uniform sampler2D map : filter_linear, repeat_disable;
uniform float grown = 0.0;
varying vec3 wp;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec4 m = texture(map, UV);
	vec2 p = wp.xz;
	float far = smoothstep(20.0, 120.0, length(wp - CAMERA_POSITION_WORLD));
	float blades = mix(fbm(p * vec2(34.0, 21.0)), 0.5, far);
	float clumps = fbm(p * 1.4);
	float high = clamp((min(m.r + grown, m.g) - 0.04) / 0.1, 0.0, 1.0);
	vec3 mown = mix(vec3(0.055, 0.115, 0.022), vec3(0.17, 0.27, 0.06), clamp(blades * 0.9 + clumps * 0.3, 0.0, 1.0));
	vec3 tall = mix(vec3(0.035, 0.075, 0.016), vec3(0.17, 0.21, 0.06), clamp(blades * 1.1 + clumps * 0.3 - 0.15, 0.0, 1.0));
	vec2 look = normalize((INV_VIEW_MATRIX * vec4(-VIEW, 0.0)).xz + vec2(1e-4));
	ALBEDO = mix(mown * (1.0 + 0.3 * dot(look, m.ba)), tall, high);
	ROUGHNESS = 0.95;
	SPECULAR = 0.15;
}
