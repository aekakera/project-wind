shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never, shadows_disabled;

// The mesh stores *centre lines*, not tubes. UV.x measures length in metres;
// UV.y is signed distance to the middle of the strip. UV2 carries arc position
// and per-strand phase. The normals carry the tangent of the airflow.
uniform float wind_clock = 0.0;
uniform float dusk : hint_range(0.0, 1.0) = 0.0;
uniform float night : hint_range(0.0, 1.0) = 0.0;
uniform float storm : hint_range(0.0, 1.0) = 0.0;
varying float view_dist;
varying float catches_light;

void vertex() {
	float u = UV2.x;
	float seed = UV2.y;
	vec3 centre = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 to_eye = CAMERA_POSITION_WORLD - centre;
	view_dist = length(to_eye);
	vec3 tangent = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec3 billboard = cross(tangent, to_eye / max(0.1, view_dist));
	float face = length(billboard);
	catches_light = smoothstep(0.09, 0.40, face);
	vec3 edge = billboard / max(face, 0.015);
	float breath = 0.81 + 0.19 * sin(0.86 * wind_clock + UV.x * 0.064 + seed * 31.0);
	float width = mix(0.30, 1.06, COLOR.r) * (1.0 + smoothstep(42.0, 280.0, view_dist));
	float falloff = smoothstep(0.0, 0.075, u) * (1.0 - smoothstep(0.84, 1.0, u));
	float curl = sin(UV.x * 0.117 - wind_clock * 1.5 + 24.0 * seed) * (0.32 + 0.2 * storm);
	VERTEX += edge * (width * UV.y * breath + curl) * falloff;
}

void fragment() {
	float seed = UV2.y;
	float meters = UV.x;
	float u = UV2.x;
	float period = mix(38.0, 85.0, COLOR.g);
	float speed = mix(11.0, 20.0, seed) * (1.0 + 0.21 * storm);
	float phase = fract((meters - wind_clock * speed) / period + seed * 1.31);
	// A tapered pen stroke: long dissolving tail, short glint at the leading edge.
	float envelope = smoothstep(0.07, 0.47, phase) * (1.0 - smoothstep(0.52, 0.59, phase));
	float wave = 0.14 * sin(meters * 0.14 - wind_clock * 0.85 + seed * 27.1);
	float offset = abs(UV.y - wave);
	float body = 1.0 - smoothstep(0.015, 0.29, offset);
	float feather = 1.0 - smoothstep(0.04, 0.91, offset);
	float side = 1.0 - smoothstep(0.025, 0.14, abs(UV.y + 0.42 + wave * 1.5));
	float glint = 1.0 - smoothstep(0.0, 0.023, abs(phase - 0.532));
	float stroke = body * 0.66 + feather * 0.20 + side * 0.14;
	float ends = smoothstep(0.01, 0.14, u) * (1.0 - smoothstep(0.80, 1.0, u));
	float depth = smoothstep(2.7, 14.0, view_dist) * (1.0 - smoothstep(280.0, 620.0, view_dist));
	float shine = clamp(dusk * 0.64 + night + storm, 0.0, 1.0);
	// Keep the path legible against dark terrain without outshining the wings.
	float intensity = (1.0-.12*dusk-.49*storm-.53*night)*.90;
	vec3 tint = mix(vec3(0.76, 0.95, 1.0), vec3(1.0, 0.92, 0.71), COLOR.b * 0.64);
	tint = mix(tint, vec3(1.0, 0.78, 0.49), dusk * 0.80);
	tint = mix(tint, vec3(0.35, 0.85, 1.0), night);
	tint = mix(tint, vec3(0.60, 0.92, 1.0), storm);
	ALBEDO = tint * (1.12 + 0.64 * shine + 0.66 * glint);
	ALPHA = clamp(stroke * (envelope + glint * 0.31) * depth * ends * catches_light
		* (0.45 + 0.18 * shine) * COLOR.a * intensity, 0.0, 0.77);
}
