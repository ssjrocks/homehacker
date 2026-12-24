shader_type spatial;
#include "res://shaders/noise.gdshaderinc"
uniform vec3 light_tone : source_color = vec3(0.68, 0.47, 0.28);
uniform vec3 dark_tone : source_color = vec3(0.42, 0.25, 0.13);
uniform float plank = 0.14;
uniform bool along_x = true;
uniform float gloss = 0.45;
varying vec3 lp;

void vertex() {
	lp = VERTEX * vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz)) + vec3(5.0);
}

void fragment() {
	vec3 n = normalize(cross(dFdy(lp), dFdx(lp)));
	vec2 uv = abs(n.y) > 0.6 ? lp.xz : (abs(n.x) > 0.6 ? lp.zy : lp.xy);
	if (!along_x) uv = uv.yx;
	float board = floor(uv.y / plank);
	float edge = abs(fract(uv.y / plank) - 0.5) * 2.0;
	vec2 g = vec2(uv.x * 1.1 + board * 7.3, uv.y * 14.0 + board * 3.1);
	float warp = fbm(g * vec2(1.0, 0.35)) * 2.2;
	float ring = 0.5 + 0.5 * sin((g.y + warp * 3.0) * 4.0);
	float grain = fbm(vec2(uv.x * 9.0, uv.y * 260.0));
	vec3 c = mix(dark_tone, light_tone, clamp(0.35 + 0.45 * ring + 0.45 * (grain - 0.4), 0.0, 1.0));
	c *= 0.86 + 0.26 * hash21(vec2(board, 3.0));
	c *= mix(1.0, 0.5, smoothstep(0.975, 0.995, edge));
	ALBEDO = c;
	ROUGHNESS = clamp(gloss + 0.3 * (1.0 - ring) * 0.5 + 0.15 * grain, 0.0, 1.0);
}
