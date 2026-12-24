shader_type spatial;
render_mode cull_disabled;
#include "res://shaders/noise.gdshaderinc"
varying vec3 op;
varying float tone;

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float n = fbm(w.xz * 1.7 + w.y * 1.3) - 0.5;
	VERTEX += NORMAL * n * 0.25;
	VERTEX.x += sin(TIME * 1.1 + w.z) * 0.012;
	op = w;
	tone = INSTANCE_CUSTOM.x;
}

void fragment() {
	float n = fbm(op.xz * 5.0 + op.y * 4.0);
	vec3 c = mix(vec3(0.035, 0.075, 0.015), vec3(0.16, 0.24, 0.05), n);
	ALBEDO = mix(c, c * vec3(1.5, 1.15, 0.6), tone * 0.7);
	if (!FRONT_FACING) NORMAL = -NORMAL;
	BACKLIGHT = c * 0.8;
	ROUGHNESS = 0.9;
	SPECULAR = 0.1;
}
