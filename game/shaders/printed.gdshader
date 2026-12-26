shader_type spatial;
render_mode cull_disabled;
// Printed plastic: fine lines from layer to layer, and while it is still being printed a cut across it that
// shows the walls and the pattern inside. Heights are in mm from the bed.

uniform vec3 up = vec3(0.0, 0.0, 1.0);
uniform float low = 0.0;
uniform float cut = 1e6;
uniform float infill = 0.15;
uniform vec4 colors[6] : source_color;
uniform float starts[6];

varying vec3 at;
varying vec3 eye;

vec3 band(float h) {
	vec3 c = colors[0].rgb;
	for (int i = 1; i < 6; i++) {
		c = h >= starts[i] ? colors[i].rgb : c;
	}
	return c;
}

void vertex() {
	at = VERTEX;
	eye = (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz;
}

void fragment() {
	float h = dot(at, up) - low;
	if (h > cut) {
		discard;
	}
	ROUGHNESS = 0.5;
	SPECULAR = 0.4;
	if (!FRONT_FACING && cut < 1e5) {
		// The inside, seen through the cut: what lies in the layer that is being printed.
		vec3 ray = at - eye;
		vec3 p = eye + ray * ((cut + low - dot(eye, up)) / dot(ray, up));
		vec3 a = normalize(abs(up.x) < 0.7 ? cross(up, vec3(1.0, 0.0, 0.0)) : cross(up, vec3(0.0, 1.0, 0.0)));
		vec2 q = vec2(dot(p, a), dot(p, cross(up, a)));
		vec2 lines = abs(fract(vec2(q.x + q.y, q.x - q.y) * infill / 1.3) - 0.5);
		float on = infill > 0.9 ? 1.0 : smoothstep(0.5 - infill * 0.75, 0.5 - infill * 0.45, max(lines.x, lines.y));
		ALBEDO = band(cut) * mix(0.35, 1.0, on);
		NORMAL = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(up, 0.0)).xyz);
	} else {
		// Grooves between the layers. From far away they are too fine to see.
		float wide = 0.4;
		float seen = clamp(1.5 - fwidth(h) / wide * 2.0, 0.0, 1.0);
		float wave = sin(h / wide * 6.2832);
		float side = 1.0 - abs(dot(normalize(cross(dFdx(at), dFdy(at))), up));
		ALBEDO = band(h) * (1.0 - 0.16 * seen * side * (0.5 - 0.5 * wave));
		vec3 view_up = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(up, 0.0)).xyz);
		vec3 n = FRONT_FACING ? NORMAL : -NORMAL;
		NORMAL = normalize(n + view_up * cos(h / wide * 6.2832) * 0.28 * seen * side);
	}
}
