shader_type spatial;
#include "res://shaders/noise.gdshaderinc"
uniform vec3 color : source_color = vec3(0.42, 0.41, 0.39);
uniform float joints = 0.0; // metres between expansion joints, 0 for none
uniform bool bricks = false;
varying vec3 wp;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 n = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec2 uv = abs(n.y) > 0.5 ? wp.xz : (abs(n.x) > 0.5 ? wp.zy : wp.xy);
	float big = fbm(uv * 1.3);
	float fine = fbm(uv * 38.0);
	float stain = smoothstep(0.55, 0.75, fbm(uv * 0.9 + 31.0));
	vec3 c = color * (0.72 + 0.38 * big + 0.22 * (fine - 0.5));
	c = mix(c, c * vec3(0.62, 0.58, 0.54), stain * 0.6);
	if (joints > 0.0) {
		vec2 g = abs(fract(uv / joints + 0.5) - 0.5) * joints;
		c *= mix(0.45, 1.0, smoothstep(0.003, 0.009, min(g.x, g.y)));
	}
	if (bricks) {
		vec2 b = uv / vec2(0.225, 0.075);
		b.x += 0.5 * mod(floor(b.y), 2.0);
		vec2 id = floor(b);
		vec2 e = abs(fract(b) - 0.5) * vec2(0.225, 0.075);
		float mortar = max(smoothstep(0.1045, 0.1085, e.x), smoothstep(0.0295, 0.0335, e.y));
		// Joints finer than a pixel fade into the wall's average instead of shimmering.
		mortar = mix(mortar, 0.2, smoothstep(0.006, 0.03, fwidth(uv.y) + fwidth(uv.x)));
		c *= 0.78 + 0.45 * hash21(id);
		c = mix(c, vec3(0.50, 0.47, 0.43) * (0.8 + 0.4 * fine), mortar);
	}
	ALBEDO = c;
	ROUGHNESS = 0.82 - 0.25 * stain;
	SPECULAR = 0.35;
}
