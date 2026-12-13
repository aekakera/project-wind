shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never, shadows_disabled, fog_disabled;

// A soft, hollow column projected from the outer pillar. Not a solid hazard.
uniform float storm : hint_range(0.0, 1.0) = 0.0;
varying float height;
void vertex() {
    height = clamp(0.5 + VERTEX.y / 132.0, 0.0, 1.0);
}

void fragment() {
    // Measure across the shaft in plan. A full 3D dot would erase the core
    // while standing beneath it or diving toward it from high above.
    vec2 radial = (mat3(INV_VIEW_MATRIX) * NORMAL).xz;
    vec2 eye = (mat3(INV_VIEW_MATRIX) * VIEW).xz;
    float face = clamp(abs(dot(radial, eye)) / max(length(radial) * length(eye), 0.001), 0.0, 1.0);
    float breath = 0.92 + 0.08 * sin(TIME * 1.7 - height * 8.0);
    float core = pow(face, 96.0);
    float halo = pow(face, 4.0);
    float fade = 1.0 - smoothstep(0.25, 1.0, height);
    ALBEDO = mix(vec3(0.03, 0.29, 1.0), vec3(0.24, 0.76, 1.0), core);
    ALPHA = (core + halo * 0.30) * fade * breath * mix(0.012, 0.43, storm);
}
