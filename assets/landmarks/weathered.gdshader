shader_type spatial;
render_mode diffuse_lambert, specular_disabled;
#include "res://assets/terrain/clouds.gdshaderinc"
#include "res://assets/terrain/gouache.gdshaderinc"
#include "res://assets/terrain/schist.gdshaderinc"

// Hand-cut stone, oxidised brass, grained heartwood and slate. Work in metres
// so large and small masonry share the same scale of pores and mineral seams.
varying vec3 site_pos;
varying vec3 sun_pos;
varying vec2 canopy_light;

void vertex() {
    vec3 p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
    site_pos = VERTEX;
    sun_pos = p;
    canopy_light = cloudlight(p, TIME);
}

void fragment() {
    vec3 c = COLOR.rgb;
    vec3 q = site_pos;
    vec3 n = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz;
    vec2 sample_pos = q.xz + q.y * vec2(0.51, -0.83);
    float stain = value_noise(sample_pos * 0.86);
    float flake = value_noise(sample_pos * 6.27 + stain * 2.7);
    float grain = value_noise(sample_pos * 27.1);
    float contact = 1.0 - smoothstep(0.02, 0.83, q.y);
    float detail = 1.0 - smoothstep(67.0, 213.0, distance(CAMERA_POSITION_WORLD,sun_pos));
    vec3 painted = c;
    if (c.r > c.g * 1.14 && c.g > c.b * 1.04) {
        if (c.r > 0.74 && c.b < 0.39 && c.g > 0.53) {
            float patina = smoothstep(0.55,0.84,flake*0.49+stain*0.51);
            painted *= 0.91 + 0.17 * grain;
            painted = mix(painted, vec3(0.18,0.43,0.39), patina*0.54);
        } else {
            // Long grain along the deck boards, vertical fibres on the posts.
            vec2 uv = abs(n.y) > 0.75 ? q.xz * vec2(1.02,41.0) : vec2(q.x+q.z,q.y)*vec2(37.0,0.91);
            float knots = value_noise(0.145 * uv.yx + stain * 1.56);
            float fibres = value_noise(uv + 1.49 * knots);
            painted *= (0.78 + 0.31 * fibres + 0.176 * grain) * (1.0 - 0.34*smoothstep(0.67,0.86,fibres));
            painted *= vec3(1.00,0.97,0.94);
        }
    } else if (c.g > c.r * 1.31 && c.b > c.r * 1.3) {
        painted *= 0.91 + 0.19 * grain;
    } else {
        vec2 fault = vec2(q.x+q.z*0.38, q.y+q.z*0.21 + stain*0.19);
        float strata = value_noise(fault*vec2(0.89,14.7));
        float lines = value_noise(sample_pos*1.38+stain*0.81+flake*0.19);
        float fissure = 1.0-smoothstep(0.001,0.024,abs(lines-0.44));
        painted *= 0.74 + 0.13*stain + 0.17*flake + 0.11*strata + 0.11*grain;
        painted *= 1.0 - fissure*smoothstep(0.28,0.69,stain)*0.43;
        // Fractured, warm calcite appears only on a few deposits.
        painted = mix(painted,vec3(0.91,0.76,0.51),fissure*smoothstep(0.68,0.93,flake)*0.67);
        float patch = smoothstep(0.53,0.82,stain*0.48+flake*0.36+grain*0.16);
        float ledge = max(contact, smoothstep(0.38,0.95,n.y)*0.63);
        painted = mix(painted, vec3(0.29,0.42,0.23)*(0.79+0.33*grain), patch*ledge);
        if(detail>.001 && world_quality>.5){
            vec3 cut;
            vec2 strata_detail=schist_rock(q*.163,n,cut);
            painted=cleavage(painted,strata_detail,max(.0,dot(n,world_sun_dir)));
            NORMAL=normalize(NORMAL+mat3(VIEW_MATRIX)*cut*.29*detail);
        }
    }
    c = mix(c,painted,detail);
    // Broken colour follows each local block, including the tilted ring.
    vec4 work=brushwork(sample_pos*vec2(.083,.136));
    vec4 chisel=brushwork(sample_pos*vec2(.514,.692));
    float light=smoothstep(-.26,.78,dot(world_sun_dir,n));
    float gleam=smoothstep(.649,.841,broken_edge(work)+.127*chisel.b);
    float brass=step(.73,COLOR.r)*step(.51,COLOR.g)*(1.-step(.4,COLOR.b));
    c=mix(c,vec3(.093,.171,.293),(.33-.24*light)*(1.-brass));
    c=dry_colour(c,work,vec3(.062,.13,.243),vec3(.997,.802,.407),light);
    c=mix(c,dry_colour(c,chisel,vec3(.084,.159,.248),vec3(.938,.742,.351),light),detail*.75);
    c+=vec3(.229,.146,.069)*gleam*light;
    EMISSION=paint(vec3(.928,.492,.137))*brass*gleam*(.092+.193*world_dusk);
    c *= 1.0 - contact * 0.088;
    c *= mix(vec3(.48,.697,.991),vec3(1.0),canopy_light.x);
    c = mix(c, c*vec3(0.73,0.82,0.94)+canopy_light.y*vec3(0.14,0.086,0.024), world_storm);
    ALBEDO = paint(c);
    ROUGHNESS = 0.92;
}
