shader_type sky;
#include "res://shaders/noise.gdshaderinc"
uniform vec3 zenith : source_color = vec3(0.13, 0.30, 0.62);
uniform vec3 horizon : source_color = vec3(0.62, 0.74, 0.86);
uniform vec3 low : source_color = vec3(0.33, 0.36, 0.30);

void sky() {
	float h = EYEDIR.y;
	vec3 c = mix(horizon, zenith, pow(clamp(h, 0.0, 1.0), 0.5));
	if (h < 0.0) c = mix(horizon, low, clamp(-h * 9.0, 0.0, 1.0));
	float sun = max(dot(EYEDIR, LIGHT0_DIRECTION), 0.0);
	c += LIGHT0_COLOR * (pow(sun, 900.0) * 6.0 + pow(sun, 24.0) * 0.16);
	if (h > 0.015) {
		vec2 uv = EYEDIR.xz / (h + 0.12);
		uv += TIME * 0.0025;
		float d = fbm(uv * 0.95);
		float cover = smoothstep(0.50, 0.74, d);
		float shade = fbm(uv * 0.95 + LIGHT0_DIRECTION.xz * 0.12);
		vec3 cloud = mix(vec3(0.98, 0.97, 0.95), vec3(0.62, 0.67, 0.74), clamp((shade - 0.42) * 2.0, 0.0, 1.0));
		c = mix(c, cloud, cover * smoothstep(0.015, 0.16, h) * 0.9);
	}
	COLOR = c;
}
