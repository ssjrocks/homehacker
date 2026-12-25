shader_type spatial;
render_mode cull_disabled, shadows_disabled;
#include "res://shaders/noise.gdshaderinc"
// The grass of a neighbour's lawn. Every tuft is as high as the map says: r how high it was when it was last cut,
// g how high it grows (0 where there is none), b and a which way the mower went.
uniform sampler2D map : filter_nearest, repeat_disable;
uniform vec2 size;
uniform float grown = 0.0;
varying float up;
varying float tone;
varying vec2 way;

void vertex() {
	vec2 at = MODEL_MATRIX[3].xz;
	vec2 on = INSTANCE_CUSTOM.xy;
	vec4 m = textureLod(map, on, 0.0);
	float high = min(m.r + grown, m.g);
	way = m.ba;
	up = VERTEX.y;
	tone = INSTANCE_CUSTOM.z;
	vec3 v = VERTEX;
	float a = tone * 6.283;
	v.xz = mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a))) * v.xz * (0.6 + high * 4.0);
	v.y *= high * (0.75 + 0.5 * INSTANCE_CUSTOM.w);
	float gust = sin(TIME * 1.7 + at.x * 0.35 + at.y * 0.2) + 0.5 * sin(TIME * 3.9 + at.x * 1.3);
	v.x += up * up * high * gust * 0.14;
	// Mown grass leans the way the mower went.
	v.xz += (transpose(mat3(MODEL_MATRIX)) * vec3(way.x, 0.0, way.y)).xz * up * 0.012;
	if (m.g <= 0.0) v = vec3(0.0);
	VERTEX = v;
	NORMAL = vec3(0.0, 1.0, 0.0);
}

void fragment() {
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	vec3 c = mix(vec3(0.07, 0.13, 0.025), mix(vec3(0.17, 0.29, 0.06), vec3(0.30, 0.33, 0.12), tone * 0.5), up);
	vec2 look = normalize((INV_VIEW_MATRIX * vec4(-VIEW, 0.0)).xz + vec2(1e-4));
	ALBEDO = c * (1.0 + 0.28 * dot(look, way));
	ROUGHNESS = 0.9;
	SPECULAR = 0.1;
	BACKLIGHT = vec3(0.10, 0.14, 0.03) * up;
}
