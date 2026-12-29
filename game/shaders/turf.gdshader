shader_type spatial;
#include "res://shaders/noise.gdshaderinc"
// The mown runway: lanes that shine lighter and darker by the way the mower went, a white line across the middle, thin
// ones five and ten metres from it, and a ring for drones. Lanes that the tractor hasn't reached yet aren't drawn.
uniform vec4 strip; // middle x and z, half its length and width
uniform float done = 0.0; // lanes that are mown, of three
varying vec3 wp;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = wp.xz - strip.xy;
	float lane = clamp(floor((p.y / strip.w * 0.5 + 0.5) * 3.0), 0.0, 2.0);
	float way = mod(lane, 2.0) < 0.5 ? 1.0 : -1.0;
	if (lane + p.x * way / strip.z * 0.5 + 0.5 > done) discard;
	float edge = min(strip.w - abs(p.y), strip.z - abs(p.x));
	if (edge < 0.25 * fbm(wp.xz * 3.0)) discard;
	float far = smoothstep(20.0, 120.0, length(wp - CAMERA_POSITION_WORLD));
	float blades = mix(fbm(wp.xz * vec2(34.0, 21.0)), 0.5, far);
	float clumps = fbm(wp.xz * 1.4);
	vec3 c = mix(vec3(0.06, 0.125, 0.024), vec3(0.18, 0.285, 0.065), clamp(blades * 0.9 + clumps * 0.3, 0.0, 1.0));
	vec2 look = normalize((INV_VIEW_MATRIX * vec4(-VIEW, 0.0)).xz + vec2(1e-4));
	c *= 1.0 + 0.28 * look.x * way;
	float x = abs(p.x);
	float line = step(x, 0.2);
	line = max(line, step(abs(length(p) - 1.0), 0.07));
	float dash = step(0.5, fract(p.y * 0.6));
	line = max(line, dash * max(step(abs(x - 5.0), 0.07), step(abs(x - 10.0), 0.07)));
	c = mix(c, vec3(0.82, 0.83, 0.8) * (0.75 + 0.25 * blades), line * step(3.0, done) * (0.72 + 0.28 * blades));
	ALBEDO = c;
	ROUGHNESS = 0.95;
	SPECULAR = 0.15;
}
