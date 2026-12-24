shader_type spatial;
#include "res://shaders/noise.gdshaderinc"
varying vec3 wp;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = wp.xz;
	float far = smoothstep(20.0, 160.0, length(wp - CAMERA_POSITION_WORLD));
	float patches = fbm(p * 0.06);
	float clumps = fbm(p * 1.4);
	float blades = mix(fbm(p * vec2(34.0, 21.0)), 0.5, far);
	// The lawn near the house is mown in stripes, the field beyond isn't.
	float lawn = 1.0 - smoothstep(24.0, 27.0, max(abs(p.x), abs(p.y - 10.0)));
	float stripe = mix(1.0, 0.9 + 0.16 * step(0.5, fract(p.x / 2.2)), lawn);
	vec3 deep = vec3(0.045, 0.095, 0.02);
	vec3 bright = vec3(0.17, 0.25, 0.055);
	vec3 dry = vec3(0.30, 0.27, 0.11);
	vec3 c = mix(deep, bright, clamp(blades * 0.9 + clumps * 0.35, 0.0, 1.0));
	c = mix(c, dry * (0.6 + 0.6 * blades), smoothstep(0.48, 0.72, patches) * mix(0.7, 0.2, lawn));
	ALBEDO = c * stripe;
	ROUGHNESS = 0.95;
	SPECULAR = 0.15;
}
