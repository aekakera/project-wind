shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled;

// Each tiny octahedron carries a shared phase. Drift is coherent for all of
// its vertices and a little brighter at dusk; no per-frame script loop.
varying float pulse;
void vertex() {
    float t = COLOR.a * 151.7;
    vec3 travel = vec3(sin(TIME * 0.61 + t), cos(TIME * 0.71 - t), cos(TIME * 0.46 + t));
    VERTEX += vec3(0.35, 0.28, 0.31) * travel;
    pulse = 0.25 + 0.75 * smoothstep(-0.9, 0.9, sin(TIME * 2.33 + t));
}

void fragment() {
    ALBEDO = COLOR.rgb;
    ALPHA = pulse * (0.66 + 0.34 * max(dot(NORMAL, VIEW), 0.0));
}
