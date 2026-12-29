shader_type spatial;
render_mode cull_disabled, shadows_disabled;
#include "res://shaders/noise.gdshaderinc"
// Grass that is only ever drawn around the camera: each tuft wraps to the nearest copy of itself.
uniform float reach = 17.0;
uniform vec4 pressed = vec4(1e6, 1e6, 0.0, 1.0); // the scooter: where it is, and the sine and cosine of its turn
// Places where something else grows or lies: each matrix turns its place into a square from -0.5 to 0.5.
uniform mat4 plots[20];
uniform int plot_count = 0;
uniform vec4 oval; // the gravel track: middle x and z, half length of its straights, radius of its bends
uniform float oval_wide = 0.0;
uniform vec4 strip = vec4(0.0, 0.0, 1.0, 1.0); // the runway, see turf.gdshader
uniform float mown = 0.0; // how many of its three lanes are
varying float up;
varying float tone;

bool bare(vec2 p) {
	for (int i = 0; i < plot_count; i++) {
		vec2 q = (plots[i] * vec4(p.x, 0.0, p.y, 1.0)).xz;
		if (max(abs(q.x), abs(q.y)) < 0.5) return true;
	}
	vec2 o = p - oval.xy;
	if (abs(length(vec2(o.x - clamp(o.x, -oval.z, oval.z), o.y)) - oval.w) < oval_wide * 0.5 - 0.1 * hash21(floor(p * 9.0))) return true;
	bool garage = abs(p.x) < 4.0 && p.y > -3.6 && p.y < 3.4;
	bool drive = abs(p.x) < 1.95 && p.y > 0.0 && p.y < 15.2;
	bool pad = length(p - vec2(0.0, 22.0)) < 0.75;
	bool house = p.x > 3.7 && p.x < 10.9 && p.y > -4.8 && p.y < 2.8;
	bool step_ = p.x > 3.75 && p.x < 6.85 && p.y > 2.0 && p.y < 4.65;
	bool path = p.x > 1.7 && p.x < 4.0 && p.y > 3.55 && p.y < 4.5;
	vec2 r = p - vec2(-10.0, 27.0); // the ring of the robot club, and the boards in front of it: see RobotRing
	bool ring = max(abs(r.x), abs(r.y)) < 1.0 || abs(r.x) < 2.3 && abs(r.y + 1.97) < 0.56;
	return garage || drive || pad || house || step_ || path || ring;
}

// How high the grass of the runway may stand here.
float turf(vec2 p) {
	vec2 q = (p - strip.xy) / strip.zw * 0.5 + 0.5;
	if (min(q.x, q.y) < 0.0 || max(q.x, q.y) > 1.0) return 1.0;
	float lane = min(floor(q.y * 3.0), 2.0);
	if (lane + (mod(lane, 2.0) < 0.5 ? q.x : 1.0 - q.x) > mown) return 1.0;
	p -= strip.xy;
	return mown >= 3.0 && (abs(p.x) < 0.22 || abs(length(p) - 1.0) < 0.09) ? 0.0 : 0.035;
}

void vertex() {
	vec2 home = MODEL_MATRIX[3].xz;
	vec2 cam = CAMERA_POSITION_WORLD.xz;
	vec2 at = cam + mod(home - cam + reach, reach * 2.0) - reach;
	float d = length(at - cam);
	float lawn = 1.0 - smoothstep(24.0, 27.0, max(abs(at.x), abs(at.y - 10.0)));
	float size = mix(0.12 + 0.24 * fbm(at * 0.4), 0.05, lawn) * (1.0 - smoothstep(reach * 0.55, reach, d));
	if (bare(at)) size = 0.0;
	if (mown > 0.0) size = min(size, turf(at));
	vec2 to = at - pressed.xy;
	to = vec2(to.x * pressed.w - to.y * pressed.z, to.x * pressed.z + to.y * pressed.w);
	if (abs(to.x) < 0.17 && abs(to.y) < 0.72) size = min(size, 0.07);
	up = VERTEX.y;
	tone = hash21(floor(at * 7.0));
	vec3 v = VERTEX;
	float a = tone * 6.283;
	v.xz = mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a))) * v.xz * (0.5 + size * 3.0);
	v.y *= size;
	float gust = sin(TIME * 1.7 + at.x * 0.35 + at.y * 0.2) + 0.5 * sin(TIME * 3.9 + at.x * 1.3);
	v.x += up * up * size * gust * 0.12;
	VERTEX = v;
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(vec4(1.0, 0.0, 0.0, 0.0), vec4(0.0, 1.0, 0.0, 0.0), vec4(0.0, 0.0, 1.0, 0.0), vec4(at.x, 0.0, at.y, 1.0));
	NORMAL = vec3(0.0, 1.0, 0.0);
	MODELVIEW_NORMAL_MATRIX = mat3(VIEW_MATRIX);
}

void fragment() {
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	vec3 c = mix(vec3(0.07, 0.13, 0.025), mix(vec3(0.20, 0.30, 0.06), vec3(0.34, 0.33, 0.13), tone * 0.55), up);
	ALBEDO = c;
	ROUGHNESS = 0.9;
	SPECULAR = 0.1;
	BACKLIGHT = vec3(0.10, 0.14, 0.03) * up;
}
