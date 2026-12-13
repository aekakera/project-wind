shader_type spatial;
render_mode cull_disabled, unshaded, shadows_disabled;
#include "res://assets/terrain/clouds.gdshaderinc"
uniform sampler2D map : filter_nearest, repeat_disable;
uniform sampler2D cover_map : filter_linear, repeat_disable;
uniform int width;
uniform int ring;
uniform float spacing;
uniform vec2 range_m;
varying vec3 pigment;
varying float flutter;
// Fetch the same three vertices as terrain.height_at, including the
// diagonal switch. The two derivatives seat a wide fan on the slope.
void vertex(){
	vec2 id=vec2(float(INSTANCE_ID%width),float(INSTANCE_ID/width));
	vec2 cell=round(MODEL_MATRIX[3].xz/spacing)+id-float(width/2);
	float seed=hash21(cell);
	vec2 patch=(cell+.15+.71*vec2(seed,hash21(cell+27.)))*spacing;
	vec2 grid=(patch+vec2(704.))/2.75;
	ivec2 base=ivec2(floor(grid));
	vec2 f=fract(grid);
	bool second=f.x+f.y>1.;
	ivec2 stepdir=second?ivec2(-1,1):ivec2(1,0);
	ivec2 corner=clamp(base+ivec2(stepdir.y),ivec2(1),ivec2(879,511));
	vec3 a=texelFetch(map,corner,0).rgb;
	vec3 b=texelFetch(map,corner+ivec2(stepdir.x,0),0).rgb;
	vec3 c=texelFetch(map,corner+ivec2(0,stepdir.x),0).rgb;
	vec2 st=second?1.-f:f;
	vec3 soil=a+(b-a)*st.x+(c-a)*st.y;
	vec2 slope=vec2(b.x-a.x,c.x-a.x)*(float(stepdir.x)/2.75);
	vec3 origin=vec3(patch.x,soil.x,patch.y);
	float d=distance(origin,CAMERA_POSITION_WORLD);
	float scale=1.-smoothstep(range_m.y*.71,range_m.y,d);
	if(ring!=0){scale*=smoothstep(range_m.x*.68,range_m.x*.97,d);}
	float level=12.;
	if(abs(patch.x-154.)<27.85 && patch.y>=-159. && patch.y<=-104.){level=84.;}
	if(abs(patch.x+187.)<13.75 && patch.y>=-303. && patch.y<=-264.){level=55.;}
	float spring=step(15.,level)*(1.-smoothstep(.82,3.8,soil.x-level));
	float slope2=dot(slope,slope);
	scale*=smoothstep(.016,.37,soil.x-level)*(1.-smoothstep(.32,1.18+spring*.48,slope2));
	scale*=1.-smoothstep(.046,.267,soil.y);
	scale*=1.-smoothstep(228.,312.,soil.x);
	scale*=1.-smoothstep(697.,704.,max(abs(patch.y),abs(patch.x-506.)-506.));
	if(scale<.025){
		VERTEX=vec3(0.,-220.,0.);
		pigment=vec3(0.);
		flutter=0.;
	}else{
		float ribbon=.56*value_noise(patch*.039)+.44*value_noise(patch*.112+41.);
		float river=max(spring,1.-smoothstep(14.,42.,soil.x));
		float meadow=smoothstep(.22,.74,ribbon+.096*river);
		float flower=smoothstep(.48,.637,ribbon+.053*sin(patch.y*.076));
		float canopy=textureLod(cover_map,grid/vec2(880.,512.),0.).r;
		float height=(.638+.47*meadow+.18*river)*(.79+.51*seed)*(.74+.26*canopy);
		float angle=seed*6.28318;
		mat2 rot=mat2(vec2(cos(angle),sin(angle)),vec2(-sin(angle),cos(angle)));
		vec2 foot=rot*VERTEX.xz*spacing*.93*(1.-.41*smoothstep(.33,1.17,slope2));
		float h=max(0.,VERTEX.y);
		float t=clamp(h/1.26,0.,1.24);
		float wave=valley_gust(patch,TIME);
		float ripple=sin(dot(patch,vec2(.73,-.325))+seed*3.2-TIME*3.81);
		vec2 wind=breeze_load(wave,ripple);
		vec3 rel=origin-world_bird_pos;
		scale*=smoothstep(.54,1.6,length(rel));
		float path=clamp(-dot(rel.xz,world_bird_dir.xz),0.,11.);
		vec2 axis=rel.xz+path*world_bird_dir.xz;
		float wake=(1.-smoothstep(.24,2.16+.11*path,length(axis)))*(1.-smoothstep(1.,11.,path));
		wake*=(1.-smoothstep(.64,3.54,abs(rel.y)))*length(world_bird_dir);
		vec2 pressure=axis/max(.36,length(axis))*wake;
		vec2 bend=wind*.535+pressure*.58;
		float stem=UV.y>.5 ? .19+.81*flower : 1.;
		float growth=scale*height*stem;
		// Root height is fixed. Curvature grows towards the tip and shortens
		// the projected height under load, so a gust cannot stretch the blade.
		vec2 arm=bend*t*t*growth;
		float rise=VERTEX.y*growth*(1.-min(.47,.35*dot(bend,bend))*t);
		if(UV.y>.5 && flower<.04){growth=0.;rise=0.;arm=vec2(0.);foot=vec2(0.);}
		vec3 pos=origin+vec3(foot.x+arm.x,dot(foot,slope)+rise-.044,foot.y+arm.y);
		VERTEX=pos-MODEL_MATRIX[3].xyz;
		float east=smoothstep(-212.,184.,patch.x);
		vec3 low=mix(vec3(.052,.227,.205),vec3(.107,.339,.183),meadow);
		vec3 end=mix(vec3(.224,.557,.238),vec3(.84,.799,.258),ribbon);
		end=mix(end,vec3(.489,.708,.243),river*.52);
		float silver=smoothstep(.08,.89,east+.33*sin(patch.y*.051));
		float forest=smoothstep(645.,850.,patch.x);
		end=mix(end,vec3(.31,.67,.40),forest*.52);
		vec3 petals=mix(vec3(1.,.562,.171),vec3(1.,.967,.773),silver);
		petals=mix(petals,vec3(1.,.709,.386),spring*(.4+.49*UV.x));
		petals=mix(petals,vec3(.74,.67,1.),forest*smoothstep(.29,.76,ribbon));
		float flash=smoothstep(.12,.79,wave+.19*ripple);
		float facing=clamp(dot(normalize(vec3(-slope.x,1.,-slope.y)),world_sun_dir),0.,1.);
		vec2 sun=cloudlight(origin,TIME);
		float direct=sun.x;
		float key=clamp(dot(vec2(cos(angle),sin(angle)),world_sun_dir.xz)+.5,.0,1.);
		float glow=pow(max(.0,dot(normalize(origin-CAMERA_POSITION_WORLD),world_sun_dir)),3.);
		float tip=smoothstep(.17,.96,h);
		end=mix(end,vec3(.886,.792,.295),(.11+.48*glow)*key);
		pigment=mix(low,end,smoothstep(.0,.73,h))*(.66+.28*UV.x+.19*flash+.14*key);
		pigment+=vec3(.178,.123,.039)*glow*tip*direct;
		if(UV.y>1.5){pigment=petals*(.68+.21*UV.x+.16*flash+.12*glow);}
		pigment*=mix(vec3(.71,.81,.92),vec3(1.,.99,.92),clamp(direct*.55+facing*.69,0.,1.));
		pigment*=mix(vec3(.46,.59,.79),vec3(1.),canopy);
		vec3 wet=pigment*vec3(.48,.62,.75);
		wet+=vec3(.483,.346,.116)*sun.y*(.43+.64*tip+.24*key);
		pigment=mix(pigment,wet,world_storm);
		pigment*=mix(vec3(1.),vec3(.24,.34,.52),world_night);
		flutter=flash;
	}
}
void fragment(){
	ALBEDO=paint(pigment*(.97+flutter*.055));
}
