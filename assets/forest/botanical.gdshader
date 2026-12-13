shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_disabled;
#include "res://assets/terrain/clouds.gdshaderinc"
#include "res://assets/terrain/gouache.gdshaderinc"

// Each species shares one palette shader. Vertex alpha is a material id:
// .04 live bark, .13 deadwood, .21 rock, .36 crowns, .53 sprays,
// .68 ground leaves, .81 luminous blossom, .94 red canopy, .99 resin.
varying vec3 point_ws;
varying vec3 seed_pos;
varying vec2 canopy_light;
uniform sampler2D sprays : filter_linear_mipmap,repeat_disable;
uniform sampler2D rind : filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool branch=false;
varying float leaf_range;

void vertex() {
    vec3 p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
    seed_pos = VERTEX;
    float kind = COLOR.a;
    float reach=distance(p,CAMERA_POSITION_WORLD);
    leaf_range=(1.-smoothstep(66.,137.,reach))*world_quality;
    if(UV.x>=0. && COLOR.a>.29 && COLOR.a<.62){
        // The small set of structural sprays is part of the primary mesh.
        // Keep their merged silhouette beyond the detailed leaf layer.
        leaf_range=max(leaf_range,.79*(1.-smoothstep(161.,348.,reach))*world_quality);
    }
    if(branch){
        if(kind<.09){
            COLOR.rgb=mix(COLOR.rgb,vec3(.59,.514,.422),INSTANCE_CUSTOM.r*.72);
        }else if(UV.x>=0.){
            UV=UV2*.498+vec2(.001)+INSTANCE_CUSTOM.gb;
        }
    }
    if(UV.x< -1.5 && kind>.29){
        vec3 centre=vec3(UV2.x,UV.y,UV2.y);
        VERTEX=mix(VERTEX,centre,leaf_range*.37-(1.-leaf_range)*.133);
    }
    if (kind > 0.29 && kind < 0.97) {
        float height=max(.0,p.y-MODEL_MATRIX[3].y);
        float front=valley_gust(p.xz,TIME);
        float flicker=sin(dot(p,vec3(.593,.36,.78))-TIME*3.15);
        vec2 wind=breeze_load(front,flicker);
        // The bole stays fixed. A broad, soft bend moves a whole crown
        // and its shoots together; low ferns root directly into the soil.
        float flex=kind>.62 && kind<.89?min(height,1.)*.185:.014+min(height,20.)*.014;
        vec2 shift=wind*flex;
        // The stems flex on the long wave, while bracts turn in the wake.
        if(kind>.47 && kind<.61){
            shift+=vec2(-wind.y,wind.x)*(.036*flicker);
        }
        if(UV.x>=0.){
            float wavering=sin(dot(p,vec3(3.12,.93,2.1))-TIME*5.61);
            shift+=wind*.041*UV2.y*wavering;
            VERTEX.y+=.036*wavering*UV2.y*length(wind);
        }
        VERTEX.xz+=bend_xz(MODEL_MATRIX,shift);
        VERTEX.y-=dot(shift,shift)*.116;
    }
    point_ws = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
    canopy_light = cloudlight(p, TIME);
}

void fragment() {
    float kind = COLOR.a;
    vec3 tone = COLOR.rgb;
    vec3 q = point_ws;
    vec4 spray=vec4(0.);
    if(UV.x>=0.){
        float footprint=length(fwidth(UV2));
        spray=texture(sprays,UV,.21);
        // A grazing leaf can cover only one MSAA sample of a pixel.
        // Suppress extrapolated texels at the far side of the atlas.
        if(footprint>1.65 || min(UV2.x,UV2.y)<0. || max(UV2.x,UV2.y)>1.){discard;}
        // The broad spray silhouette holds while distant mips merge its
        // finest lobes. Discard before sampling any pigment or lighting.
        float cutoff=.319+.609*(1.-leaf_range)+.185*smoothstep(.22,.91,footprint);
        // Even when several individual needles merge into a lower mip,
        // preserve the forked tips and taper of the underlying shoot.
        float margin=abs(UV2.x-.5);
        cutoff+=.115*smoothstep(.22,.46,margin);
        if(spray.a<cutoff){ discard; }
    }
    // Opaque leaves can pass between the boom and the bird at low altitude.
    // Dissolve just that short cone, leaving unrelated silhouettes intact.
    // World-space grain is stable while gliding; no whole-tree visibility pop.
    vec3 shaft = world_bird_pos - CAMERA_POSITION_WORLD;
    float reach = dot(shaft,shaft);
    vec3 rel = q - CAMERA_POSITION_WORLD;
    if (kind>.17 && reach < 196. && dot(rel,rel) < reach + 6.) {
        float u = clamp(dot(rel,shaft)/max(.001,reach), 0., 1.);
        float gap = length(rel - shaft*u);
        float radius = .14 + .54*u;
        if (gap < radius+.21) {
            float edge = smoothstep(radius-.04, radius+.21, gap);
            float grain = hash21(floor((q.xz+vec2(.36,.79)*q.y)*117.));
            if (edge < grain+.00001) { discard; }
        }
    }
    float width=length(fwidth(point_ws));
    // Sample in the resting frame of each branch to keep its paint
    // attached even when a gust moves its tips across a metre of air.
    vec2 grain_space=seed_pos.xz+seed_pos.y*vec2(.31,-.81);
    if(kind>.29 && kind<.62){
        // Break up the long stroke where a leaf plane lies parallel to
        // the projection. Texture stays attached to the swaying wood.
        grain_space+=vec2(.47,.39)*sin(seed_pos.xy*vec2(1.63,1.98)+seed_pos.z*1.72);
    }
    vec4 leaf_sweep=brushwork(grain_space*vec2(.078,.106)+MODEL_MATRIX[3].xz*.014);
    vec4 leaf_ink=brushwork(grain_space*vec2(.36,.52));
    float swipe=broken_edge(leaf_sweep);
    float skips=broken_edge(leaf_ink);
    vec3 surface=normalize((INV_VIEW_MATRIX*vec4(NORMAL,0.)).xyz);
    float direct=clamp(dot(surface,world_sun_dir)*.56+.51,0.,1.);
    float leaf_detail=1.-smoothstep(.085,.56,width);
    float ink = mix(.5,value_noise(q.xz * vec2(1.7, 1.5) + q.y * vec2(-0.74, 0.61)),leaf_detail);
    if (kind < 0.17) {
        if(UV.x< -2.5){
            // Both the grain and the relief follow the bent cambium, all
            // the way out to the short cylindrical span under the talons.
            vec2 coords=UV2*vec2(1.,.61)+fract(MODEL_MATRIX[3].xz*vec2(.127,.263));
            vec4 cut=texture(rind,coords);
            vec4 layer=texture(rind,coords*vec2(2.,2.74)+vec2(.357,.213));
            vec2 vx=dFdx(coords);
            vec2 vy=dFdy(coords);
            vec3 tx=dFdx(VERTEX);
            vec3 ty=dFdy(VERTEX);
            float handedness=sign(vx.x*vy.y-vx.y*vy.x);
            vec3 across=(tx*vy.y-ty*vx.y)*handedness;
            across*=inversesqrt(max(1.e-19,dot(across,across)));
            vec3 along=cross(NORMAL,across);
            vec2 relief=(cut.gb-.5)*1.24+(layer.gb-.5)*.51;
            NORMAL=normalize(NORMAL+across*relief.x+along*relief.y);
            vec4 stain=brushwork(coords.yx*vec2(.59,.73));
            float warmth=mix(.19,.91,smoothstep(.22,.73,broken_edge(stain)));
            float light=smoothstep(.202,.724,cut.r*.77+layer.r*.23);
            vec3 sap=mix(vec3(.167,.112,.104),tone*vec3(1.32,1.23,1.16),light);
            sap*=mix(vec3(.82,.88,1.09),vec3(1.09,1.028,.938),warmth);
            tone=mix(tone,sap,.882);
            if(COLOR.r>.534 && kind<.09){
                float scar=value_noise(coords*vec2(8.,128.)+.29*cut.g);
                tone=mix(tone,vec3(.147,.126,.118),smoothstep(.652,.805,scar)*leaf_detail);
            }
            float foot=branch?0.:1.-smoothstep(.11,2.3,seed_pos.y);
            float moss=smoothstep(.33,.76,ink)*foot;
            vec3 lichen=mix(vec3(.148,.224,.128),vec3(.684,.744,.423),light);
            float bloom=(cut.a*.51+layer.a*.19)*(.35+.65*smoothstep(-.4,.91,surface.y));
            tone=mix(tone,lichen,min(.88,bloom+.65*moss));
            tone=mix(tone,vec3(.047,.075,.137),.25*(1.-direct));
            tone*=.64+.36*smoothstep(-.78,.74,surface.y);
            if(branch){
                // Narrow contact shade below both feet, broad reflected
                // shade under the body. The latter follows takeoff.
                float d=distance(world_bird_pos-vec3(0.,.11,0.),q);
                float hold=1.-smoothstep(.07,.24,d);
                float feet=abs(abs(seed_pos.x-3.38)-.041);
                float nails=(1.-smoothstep(.006,.026,feet))*smoothstep(.2,.87,surface.y);
                tone*=1.-hold*(.21+.325*nails);
            }
            EMISSION=paint(tone)*(.061+.048*direct)*(1.-world_night);
        }
    } else if (kind < 0.29) {
        vec3 n = (INV_VIEW_MATRIX * vec4(NORMAL,0.0)).xyz;
        float fringe = smoothstep(0.28, 0.76, n.y) * smoothstep(0.18, 0.71, ink);
        float vein = value_noise(q.xz * 2.01 + q.y * vec2(11.0, 4.2));
        tone *= 0.80 + 0.37 * vein;
        tone = mix(tone, vec3(0.22, 0.40, 0.20) * (0.68 + ink * 0.68), fringe);
        tone=mix(vec3(.067,.153,.294),tone,.43+.57*direct);
        tone=dry_colour(tone,leaf_ink,vec3(.061,.155,.261),vec3(.914,.748,.392),direct);
    } else {
        vec3 light_up = (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz;
        NORMAL = normalize(mix(NORMAL, light_up, kind>.46 && kind<.62 ? .378 : (kind > 0.46 ? 0.64 : 0.373)));
        vec2 sunplane = q.xz + q.y * vec2(0.75, -0.5);
        float broken=mix(.5,value_noise(sunplane*4.58+vec2(1.63,.44)*ink),1.-smoothstep(.043,.221,width));
        float dapple=smoothstep(.356,.628,.35*ink+.21*broken+.28*swipe+.22*skips);
        float tip = smoothstep(2.3,9.7,seed_pos.y);
        tone*=mix(vec3(.754,.817,.959),vec3(1.185,1.11,.911),dapple);
        // Group crown colours in broader clusters so distant woodland reads
        // as layers instead of individual high-contrast leaf pixels.
        float glade = value_noise(q.xz*.028+q.y*vec2(.009,-.007));
        tone*=mix(vec3(.84,.966,1.114),vec3(1.249,1.035,.902),glade);
        tone+=vec3(.059,.047,.012)*tip*canopy_light.x;
        if(kind<.62){
            // Blue-green shade below, warm apricot and honey crowns on the
            // outer fringes. Ecoranges are broad, not one random hue per leaf.
            float crest=smoothstep(.1,.76,(INV_VIEW_MATRIX*vec4(NORMAL,0.)).y);
            float crown=tip*.31+crest*.4+direct*.29;
            float belt=value_noise(q.xz*vec2(.011,.013)+glade*.21);
            float birch=smoothstep(.487,.718,.59*belt+.41*glade);
            float copper=smoothstep(.667,.839,.78*belt+.22*glade);
            float shade=1.-crown;
            float key=.32*swipe+.15*skips+.31*crown+.11*ink+.16*direct;
            vec3 cool=mix(vec3(.044,.144,.233),vec3(.038,.344,.274),smoothstep(.275,.456,key));
            vec3 wax=mix(vec3(.174,.512,.204),vec3(.602,.728,.205),smoothstep(.574,.756,key));
            vec3 foliage=mix(cool,wax,smoothstep(.416,.546,key));
            foliage=mix(foliage,vec3(.939,.802,.227),smoothstep(.733,.82,key+.127*leaf_sweep.b));
            tone=mix(tone,foliage,.425);
            tone=mix(tone,vec3(.838,.676,.173),birch*crown*(.21+.34*dapple));
            tone=mix(tone,vec3(.886,.353,.094),copper*(.47+.39*crown));
            tone=mix(tone,dry_colour(tone,leaf_sweep,vec3(.025,.176,.243),vec3(.921,.79,.246),direct*crown),.66);
            tone=mix(tone,dry_colour(tone,leaf_ink,vec3(.039,.24,.201),vec3(.841,.751,.278),direct),.44*leaf_detail);
            tone*=.849+.127*crest+.151*tip;
            // Upward leaf planes take a pale rim facing the low sun.
            vec3 normal_world=normalize((INV_VIEW_MATRIX*vec4(NORMAL,0.)).xyz);
            vec3 view_dir=normalize(CAMERA_POSITION_WORLD-q);
            float rim=1.-abs(dot(normal_world,view_dir));
            float back=smoothstep(-.375,.84,dot(normal_world,world_sun_dir));
            float glimmer=rim*rim*back*tip*(.34+.66*dapple);
            vec3 edge=mix(vec3(.832,.944,.537),vec3(1.,.699,.331),world_dusk);
            tone+=edge*.158*glimmer*(.46+.54*canopy_light.x);
            EMISSION=paint(edge)*glimmer*(.018+.099*world_dusk)*(1.-max(world_storm,world_night));
            EMISSION+=paint(vec3(.009,.058,.137))*(1.-direct)*(.61+.39*shade)*(1.-world_night);
        }
        if (kind > 0.73 && kind < 0.88) {
            EMISSION = paint(COLOR.rgb) * (0.31 + world_night * 1.45 + world_dusk * 0.62 + world_storm * 0.48);
        } else if (kind > 0.88) {
            tone=dry_colour(tone,leaf_sweep,vec3(.312,.067,.153),vec3(1.,.616,.147),direct);
            tone+=vec3(.131,.048,.009)*smoothstep(.517,.66,skips);
            float pulse = 0.89 + 0.11 * sin(TIME * 1.3 + q.y * 0.33);
            float strength = kind > 0.975 ? 1.07 : mix(0.069, 0.34, dapple);
            EMISSION = paint(COLOR.rgb) * pulse * strength * (0.44 + 1.43 * world_night + 0.66 * world_storm + 0.92 * world_dusk);
        }
    }
    if(UV.x>=0.){
        float leaf=spray.r;
        float midrib=spray.g;
        float age=spray.b;
        vec3 view_dir=normalize(CAMERA_POSITION_WORLD-q);
        float trans=pow(max(0.,dot(-view_dir,world_sun_dir)),3.1);
        float blade=.561+.482*leaf+.113*age+.069*midrib;
        tone*=blade;
        vec3 warm=kind>.88?vec3(1.,.51,.115):vec3(.917,.857,.237);
        float edge=smoothstep(.31,.77,leaf+.19*age);
        float tip=smoothstep(.35,.91,UV2.y);
        float lively=(.38+.62*canopy_light.x)*(1.-max(world_storm,world_night));
        tone=mix(tone,warm,edge*tip*(.048+.086*direct));
        tone+=vec3(.082,.069,.023)*midrib*leaf_detail;
        EMISSION+=paint(warm)*(.013+.154*trans)*(.15+.85*leaf)*tip*lively;
        if(kind<.62){
            float fresh=age*.43+leaf*.4+UV2.y*.17;
            tone*=mix(vec3(.68,.804,.941),vec3(1.03,.96,.89),fresh);
        }
        if(age<.02){tone*=vec3(.58,.42,.29);}
    }else if(UV.x< -1.5 && kind>.29){
        // A mottled interior with broken edges closes the gaps between live
        // sprays. Two scales of alpha-tested foliage break the old facets.
        vec2 p1=seed_pos.xy+seed_pos.z*vec2(.72,.363);
        vec2 p2=seed_pos.zy+seed_pos.x*vec2(-.37,.751);
        vec4 mass=texture(sprays,fract(p1*.743)*.491+vec2(.504,.004));
        vec4 leaflets=texture(sprays,fract(p2*1.22)*.491+vec2(.004,.504));
        float shell=.515*mass.a+.363*leaflets.a+.122*ink;
        float grazing=1.-abs(dot(NORMAL,VIEW));
        if(shell<(.087+.114*grazing*grazing)*leaf_range){discard;}
        tone*=mix(vec3(1.),vec3(.617,.752,.874),leaf_range);
        tone*=.78+.21*leaflets.r+.18*mass.r+.11*shell;
    }
    tone *= mix(vec3(.49,.77,.989), vec3(1.0), canopy_light.x);
    tone = mix(tone, tone * vec3(0.75,0.86,0.95) + canopy_light.y * vec3(0.23,0.15,0.035), world_storm);
    if(kind>.29 && kind<.62){
        // A gradual pigment shoulder leaves room for backlit edges.
        vec3 overflow=max(vec3(0.),tone-vec3(.54,.629,.584));
        tone-=overflow*.556;
        if(UV.x>=0.){
            float coverage=smoothstep(.035,.161,width);
            tone=mix(tone,min(tone,vec3(.397,.572,.356)),coverage*.81);
            EMISSION*=1.-coverage*.86;
        }
        // In the rain, high crowns fall into the same cobalt shadow as
        // their supporting plateau. Quiet sub-pixel yellow leaf flashes.
        float distance_fade = smoothstep(51.,235.,length(rel));
        float wet = max(world_storm*(1.-canopy_light.y*.76),world_night);
        float fade = wet*(.5+.5*distance_fade);
        tone = mix(tone,tone*vec3(.65,.71,.917)+vec3(.004,.012,.038),fade);
    }
    if(kind>.29 && kind<.62){
        tone=clamp(tone,vec3(.014,.019,.021),vec3(.769,.838,.692));
        EMISSION=clamp(EMISSION,vec3(0.),vec3(.191,.153,.17));
    }
    ALBEDO = paint(tone);
    ROUGHNESS = mix(.94,.65,world_storm);
}
