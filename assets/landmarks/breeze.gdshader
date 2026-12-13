shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_disabled;
#include "res://assets/terrain/clouds.gdshaderinc"
#include "res://assets/terrain/gouache.gdshaderinc"
varying vec2 canopy_light;
varying float herb;
varying vec2 weave_uv;

// The alpha channel is a hand-painted bend constraint, not opacity.
// Stake knots stay fixed; strips and seed heads move together in gusts.
void vertex() {
    vec3 p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
    weave_uv=VERTEX.xy+VERTEX.z*vec2(.61,.71);
    float phase = TIME * 2.25 + 0.53 * p.x + 0.36 * p.z;
    float pulse = sin(phase) + 0.25 * sin(phase * 2.83 + p.y * 1.5);
    float amount = COLOR.a * COLOR.a;
    // The local tufts and the cloth share a batch, but the tiny green
    // triangles should not shine like green glass on a shadowed plateau.
    herb = smoothstep(.001,.12,COLOR.g - max(COLOR.b,COLOR.r));
    canopy_light = cloudlight(p,TIME);
    float gust = valley_gust(p.xz,TIME);
    vec2 weave = vec2(.10*pulse,.26*sin(phase + 2.3*p.x + p.y + .6*pulse));
    weave *= smoothstep(.0,1.8,length(world_gust.xz));
    vec2 wind = breeze_load(gust,pulse);
    vec2 bend = bend_xz(MODEL_MATRIX,wind*(.36+.19*world_storm));
    VERTEX.xz += amount * mix(weave+.17*bend,bend,herb);
    VERTEX.y += .105 * amount * (.99-.67*herb) * sin(phase + p.y * 1.7)*smoothstep(.0,1.,length(world_gust.xz));
}

void fragment() {
    vec3 c = COLOR.rgb;
    float shade = canopy_light.x;
    float height = smoothstep(.0,.32,COLOR.a);
    vec3 herb_tone = mix(c,vec3(.132,.34,.18),.56-.30*height);
    herb_tone *= mix(vec3(.457,.593,.749),vec3(.96,.979,.923),shade);
    herb_tone *= .72+.31*height;
    herb_tone = mix(herb_tone,herb_tone*vec3(.55,.683,.873)+vec3(.052,.085,.081)
        +canopy_light.y*vec3(.362,.286,.149),world_storm);
    herb_tone *= mix(vec3(1.),vec3(.51,.65,.85),world_night);
    vec3 silk = c*mix(vec3(.73,.82,.92),vec3(1.),shade);
    vec4 fibres=brushwork(weave_uv*vec2(.35,.47));
    vec3 work=dry_colour(mix(silk,herb_tone,herb),fibres,vec3(.039,.168,.261),vec3(.923,.76,.296),shade*.71);
    ALBEDO = paint(work);
    vec3 up = (VIEW_MATRIX*vec4(.0,1.,.0,.0)).xyz;
    if(herb>.5){NORMAL = normalize(mix(NORMAL,up,.72));}
    ROUGHNESS = 1.0;
}
