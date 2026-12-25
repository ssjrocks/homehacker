shader_type spatial;
render_mode cull_disabled, depth_draw_never, shadows_disabled;
uniform float now;
uniform float width;
uniform float life;
uniform vec3 wind;
uniform vec4 tint = vec4(0.86, 0.86, 0.86, 0.75);
uniform float fall = 0.0;  // m/s^2
varying float age;
varying float thick;

float hash(vec2 p) { return fract(sin(dot(p, vec2(41.3, 289.1))) * 43758.5); }
float noise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	// NORMAL is the way the rocket flew, UV.x the side, UV.y the length so far, UV2.x when it was here, UV2.y how thick.
	age = max(now - UV2.x, 0.0);
	thick = UV2.y;
	float n = noise(vec2(UV.y * 0.8, 3.0)) - 0.5;
	vec3 at = VERTEX + wind * max(age - 0.15, 0.0) + vec3(n, noise(vec2(UV.y * 0.7, 9.0)) - 0.5, -n) * 0.16 * age;
	at.y -= fall * 0.5 * age * age;
	vec3 side = cross(NORMAL, CAMERA_POSITION_WORLD - at);
	side = length(side) > 1e-4 ? normalize(side) : vec3(1.0, 0.0, 0.0);
	VERTEX = at + side * UV.x * width * (0.35 + 1.5 * sqrt(age));
	NORMAL = vec3(0.0, 1.0, 0.0);
}

void fragment() {
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	float edge = 1.0 - UV.x * UV.x;
	float n = noise(vec2(UV.x * 1.5 + UV.y * 0.6, UV.y * 2.2)) * 0.6 + noise(vec2(UV.x * 4.0 - UV.y, UV.y * 6.0)) * 0.4;
	float left = clamp(1.0 - age / life, 0.0, 1.0);
	ALBEDO = tint.rgb;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
	ALPHA = smoothstep(0.0, 0.7, edge * (0.45 + n)) * left * left * tint.a * thick;
}
