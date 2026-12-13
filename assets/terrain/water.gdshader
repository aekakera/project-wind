shader_type spatial;
// Even translucent water receives depth: background fog cards must not
// paint a false horizon or silhouettes through the upper spillway.
render_mode cull_disabled, unshaded, blend_mix, depth_draw_always;
#include "res://assets/terrain/clouds.gdshaderinc"
#include "res://assets/terrain/fall_flow.gdshaderinc"

// The river, two head pools and two spillways share one material.
// Horizontal mesh: UV = XZ current in m/s, UV2 = signed depth in m + wave mask.
// Falling mesh: UV = nominal lip position in m + time fraction, UV2 =
// nominal half width in m (negative = rear ribbon) + duration in s. Flow and all effects are in world space.
uniform sampler2D eroded_surface : filter_linear,repeat_disable;
uniform sampler2D breeze : filter_linear_mipmap,repeat_enable;
uniform sampler2D opaque_scene : hint_screen_texture,filter_linear,repeat_disable;
uniform sampler2D opaque_z : hint_depth_texture,filter_nearest,repeat_disable;
uniform vec4 wake_a;
uniform vec4 wake_b;
uniform vec4 wake_c;
uniform vec4 wake_d;
// In standalone terrain previews, the four body samples still work.
// In flight, each set contains 0–800 ms of real left/right tip positions.
uniform bool wing_wake=false;
uniform vec4 tip_wakes[18];
uniform vec3 sky_horizon=vec3(.713,.872,.919);
uniform vec3 sky_zenith=vec3(.124,.416,.707);
uniform vec3 sky_cloud=vec3(.941,.96,.985);
uniform float cloud_cover=.42;
uniform vec3 primary_left=vec3(0.,-100.,0.);
uniform vec3 primary_right=vec3(0.,-100.,0.);
varying vec3 p;
varying vec2 sunlight;

// Reconstruct eye-space distance directly from the two nonzero rows of
// the inverse perspective matrix. Compatibility stores reversed OpenGL
// depth in [0,1] but expects clip Z in [-1,1] for unprojection.
float eye_depth(vec2 uv,vec4 rows,float scale){
	float ndc=textureLod(opaque_z,uv,0.).r*scale+1.-scale;
	return -(rows.x*ndc+rows.y)/max(.000001,rows.z*ndc+rows.w);
}

// March a single reflected ray through the opaque scene. Project its
// origin and direction once. Increasing world-space steps cover a long
// stretch of bank without noisy screen-space jitter on a moving camera.
vec4 bank_reflection(vec4 origin,vec4 along,vec4 rows,float scale,float rise){
	float previous=.0;
	float t=.24+.012*origin.w;
	float fade=.0;
	vec2 hit=vec2(0.);
	for(int i=0;i<17;i++){
		vec4 clip=origin+t*along;
		if(clip.w<.14 || t>119.){break;}
		vec2 uv=.5+.5*clip.xy/clip.w;
		vec2 border=min(uv,1.-uv);
		if(min(border.x,border.y)<.003){break;}
		float z=eye_depth(uv,rows,scale);
		if(clip.w>z){
			// A crossing can lie between two widely spaced probes. Refine
			// it before rejecting foreground silhouettes and sky seams.
			float hi=t;
			float lo=previous;
			hit=uv;
			float delta=clip.w-z;
			for(int k=0;k<5;k++){
				float mid=.5*(lo+hi);
				vec4 q=origin+mid*along;
				vec2 sample_uv=.5+.5*q.xy/q.w;
				float span=q.w-eye_depth(sample_uv,rows,scale);
				if(span>.0){
					hi=mid;
					delta=span;
					hit=sample_uv;
				}else{
					lo=mid;
				}
			}
			vec2 edge=min(hit,1.-hit);
			float tolerance=.105+.011*origin.w+.023*hi;
			fade=smoothstep(.003,.084,min(edge.x,edge.y));
			fade*=1.-smoothstep(.24*tolerance,tolerance,delta);
			fade*=smoothstep(.034,.32,hi*rise);
			fade*=1.-smoothstep(66.,119.,hi);
			break;
		}
		previous=t;
		t=t*1.345+.36;
	}
	if(fade<.001){return vec4(0.);}
	vec3 reflected=textureLod(opaque_scene,hit,0.).rgb;
	if(!OUTPUT_IS_SRGB){reflected=pow(max(reflected,vec3(.0)),vec3(.454545));}
	return vec4(reflected,fade);
}

// Reflect terrain outside the picture directly from the physical atlas.
// A soft angular test avoids a hard pop between successive ray samples.
float bank_hit(vec3 origin,vec3 ray){
	float occ=0.;
	float d=2.61;
	for(int i=0;i<9;i++){
		vec3 look=origin+ray*d;
		vec2 uv=(look.xz+705.375)/vec2(2422.75,1410.75);
		vec2 border=min(uv,vec2(1.)-uv);
		float edge=smoothstep(.0,.012,min(border.x,border.y));
		float h=textureLod(eroded_surface,clamp(uv,vec2(0.),vec2(1.)),0.).r;
		float hit=smoothstep(-.044,.062,(h-look.y)/d);
		occ=max(occ,hit*edge*(1.-smoothstep(80.,415.,d)*.52));
		d*=1.83;
	}
	return occ;
}

// Wind ripple, bent streaks and small broken scum. Two offset copies of
// the same field exchange at zero weight, so no mass texture reset.
vec3 thread_field(vec2 q,float near_detail){
	vec2 bend=vec2(dot(q,vec2(.48,.16)),dot(q,vec2(-.37,.78)));
	float swell=value_noise(bend);
	float slash=value_noise(vec2(q.x*1.12-.33*q.y,.58*q.y+.15*q.x)+.64*swell);
	float flake=.5;
	if(near_detail>.001){
		flake=value_noise(q*vec2(3.62,2.56)+vec2(.57*slash,1.08*swell));
	}
	return vec3(swell,slash,mix(.5,flake,near_detail));
}

// Full mip pyramid of the seeded wave spectrum. Red/green = signed
// slope, blue = height, alpha = curvature. Deliberately non-colour data.
vec4 spectrum(vec2 uv,float lod){
	return (textureLod(breeze,uv,lod)-vec4(.50196))*6.375;
}

// A loaded brush leaves a broad sweep, a broken outer edge and a few
// thin parallel filaments. All three are transported in world metres.
// Keep the low frequencies when individual bristles fall below a pixel.
vec3 wash_field(vec2 q,float fine,float body){
	vec2 xy=vec2(dot(q,vec2(.992,-.126)),dot(q,vec2(.126,.992)));
	float arc=value_noise(xy*vec2(.255,.87));
	xy.y+=.39*arc+.054*sin(xy.x*2.35+xy.y*1.12);
	float load=value_noise(xy*vec2(.61,3.54)+vec2(.46*arc,0.));
	float bristles=.5;
	if(fine>.001){
		vec2 comb=xy*vec2(1.37,19.8)+vec2(arc,1.3*load);
		bristles=mix(.5,value_noise(comb),fine);
	}
	return vec3(arc,mix(.5,load,body),bristles);
}

// Separate cobalt, peacock blue and turquoise facets with a dry edge.
// Narrow thresholds near the viewer, softly integrated in the distance.
vec3 enamel(vec3 base,vec3 ink,float face,float detail,float sun){
	float field=.37*ink.x+.45*ink.y+.18*ink.z+.23*(face-.5);
	float width=.032+.127*(1.-detail);
	float dark=1.-smoothstep(.35-width,.35+width,field);
	float blue=smoothstep(.525-width,.525+width,field);
	float jade=smoothstep(.675-width,.675+width,field);
	vec3 cobalt=vec3(.014,.122,.346);
	vec3 peacock=mix(vec3(.021,.291,.542),vec3(.024,.493,.666),sun);
	vec3 turquoise=mix(vec3(.036,.512,.676),vec3(.062,.741,.753),sun);
	vec3 color=mix(base,cobalt,.67*dark);
	color=mix(color,peacock,.57*blue);
	color=mix(color,turquoise,.72*jade);
	float edge=1.-smoothstep(.005,.023+.029*(1.-detail),abs(field-.595));
	return mix(color,turquoise,.36*edge*detail*smoothstep(.34,.62,ink.z));
}

// A compressed, warm reflection of the illuminated cloud bank. The
// sunset path follows the sun's azimuth, broken by the local wave faces.
// Use colour bands instead of adding white specular light over the hue.
vec4 gilding(vec3 reflection,vec3 viewdir,vec3 ink,float skyfleck,float detail,float bank){
	vec2 sunward=normalize(world_sun_dir.xz);
	vec2 view=-viewdir.xz/max(.001,length(viewdir.xz));
	float aim=dot(view,sunward);
	float reach=smoothstep(.66,.997,aim)*(1.-smoothstep(.49,.95,viewdir.y));
	float vertical=abs(reflection.y-world_sun_dir.y);
	float disk=pow(max(0.,dot(reflection,normalize(world_sun_dir))),19.);
	float path=reach*(1.-smoothstep(.074,.65,vertical));
	float fill=.43*ink.x+.39*ink.y+.18*ink.z;
	float light=.362*path+.19*disk+.132*skyfleck+.594*fill;
	float width=.035+.148*(1.-detail);
	float coral=smoothstep(.696-width,.696+width,light);
	float peach=smoothstep(.828-width,.828+width,light);
	float gold=smoothstep(.922-width,.922+width,light+.056*(ink.z-.5));
	float cut=1.-smoothstep(.009,.044,abs(light-.814));
	float streak=cut*smoothstep(.4,.68,ink.z)*detail;
	vec3 pigment=mix(vec3(1.,.303,.143),vec3(1.,.555,.202),peach);
	pigment=mix(pigment,vec3(1.12,.904,.558),max(gold,.84*streak));
	pigment=mix(pigment,vec3(1.17,1.049,.77),smoothstep(.959,1.072,light));
	pigment=mix(pigment,vec3(.298,.617,.925)+.341*gold,world_night);
	float coverage=coral*(.57+.43*detail)*(1.-.84*bank)*(1.-.91*world_storm);
	return vec4(pigment,coverage);
}

#include "res://assets/terrain/surface_brush.gdshaderinc"

// Each terrain triangle has exactly one corner in each of the
// three classes (x+2z) mod 3. R, B, A mark those corners independently.
// At the offset of a real stone, reconstruct its radius and bend a broken
// wash front upstream; an elongated eddy spills round either side.
vec4 stone_wash(vec2 q,vec2 velocity,vec4 marker,float tick,float fleck){
	ivec2 cell=ivec2(floor((q+vec2(704.))/2.75+.5));
	int slot=(cell.x+2*cell.y)%3;
	float tagged=slot==0?marker.r:(slot==1?marker.b:marker.a);
	vec4 result=vec4(0.);
	if(tagged>.002){
		int code=(cell.x*89+cell.y*131+cell.x*cell.y*3)%701;
		vec2 shift=vec2(float(code%23-11)*.033,float((code/23)%23-11)*.034);
		float radius=.183+.014*float(code%17);
		vec2 from_rock=q-(vec2(cell)*2.75-704.+shift);
		float dist=length(from_rock);
		float speed=length(velocity);
		vec2 push=velocity/max(speed,.043);
		vec2 radial=from_rock/max(dist,.021);
		float head=.51-.49*dot(push,radial);
		float turbulence=.038*fleck+.021*sin(tick*1.78+float(code)*.19);
		float collar=dist-radius+turbulence;
		float bank=1.-smoothstep(.016,.143,abs(collar));
		vec2 retreat=from_rock-.178*push;
		float pressure=length(retreat)-radius;
		float lee=1.-smoothstep(.012,.194,abs(pressure+.043*fleck));
		float spray=(.406+.494*smoothstep(.0,.63,speed))*smoothstep(.002,.13,tagged);
		float lift=smoothstep(-.71,.89,fleck+.21*sin(14.7*from_rock.x+4.41*dist-tick*1.41));
		float ring=.5+.5*cos(collar*21.7-2.65*tick);
		float flutter=ring*(1.-smoothstep(.08,.47,collar));
		float seal=1.-smoothstep(.032,.44,collar);
		float foam=(.76*bank*(.56+.48*head)+.23*lee+.12*flutter)*(.531+.721*lift);
		result=vec4(radial*.157*(bank*(1.16-head)-.81*lee),foam,0.)*spray;
		result.w=seal*smoothstep(.002,.13,tagged);
	}
	return result;
}

// Finite-lived rain rings; a drop never reaches its cell boundary.
vec3 rain_wave(vec2 uv,float time){
	vec2 cell=floor(uv);
	float seed=hash21(cell);
	float age=fract(seed*29.31+time*(.79+.52*seed));
	vec2 local=fract(uv)-.39-.22*vec2(seed,hash21(cell+87.534));
	float d=length(local);
	float arc=d-.30*age;
	float front=1.-smoothstep(.007,.044,abs(arc));
	float trail=1.-smoothstep(.002,.047,abs(arc+.054));
	float mask=smoothstep(.0,.14,age)*(1.-smoothstep(.33,1.,age));
	return vec3(local/max(.014,d)*(front-.69*trail),front)*mask;
}

// Closest point on a recent segment of the actual flight. Each sample
// drifts with the current while the bird continues banking or climbs out.
vec4 segment_hit(vec2 q,vec2 current,vec4 a,vec4 b,float age){
	vec2 start=a.xz+current*age;
	vec2 ds=b.xz+current*(age+.08)-start;
	float u=clamp(dot(q-start,ds)/max(dot(ds,ds),.0001),0.,1.);
	return vec4(q-(start+ds*u),mix(a.y,b.y,u),age+.08*u);
}

vec4 trail_hit(vec2 q,vec2 current){
	vec4 live=vec4(world_bird_pos,wake_a.w);
	vec4 best=segment_hit(q,current,live,wake_a,0.);
	vec4 next_hit=segment_hit(q,current,wake_a,wake_b,.08);
	if(dot(next_hit.xy,next_hit.xy)<dot(best.xy,best.xy)){best=next_hit;}
	next_hit=segment_hit(q,current,wake_b,wake_c,.16);
	if(dot(next_hit.xy,next_hit.xy)<dot(best.xy,best.xy)){best=next_hit;}
	next_hit=segment_hit(q,current,wake_c,wake_d,.24);
	if(dot(next_hit.xy,next_hit.xy)<dot(best.xy,best.xy)){best=next_hit;}
	return best;
}

// Each centreline already includes current advection and sideways
// expansion at the time of emission. Find its nearest live segment.
// Pack the signed slope in XY, the crest in Z and the inner hollow in W.
vec4 wing_front(vec2 q,float plane,int start,float grain,float rough,float footprint){
	float nearest=9.;
	vec2 offset=vec2(0.);
	float age=0.;
	float strength=0.;
	for(int i=0;i<8;i++){
		vec4 a=tip_wakes[start+i];
		vec4 b=tip_wakes[start+i+1];
		if(max(a.w,b.w)<.005 || max(abs(a.y-plane),abs(b.y-plane))>.34){continue;}
		vec2 seg=b.xz-a.xz;
		// Pressure is distributed over a short chord ahead of the
		// downwash. Fade the leading contact into the undisturbed water.
		float ahead=i==0 ? .77/max(.75,length(seg)) : 0.;
		float u=clamp(dot(q-a.xz,seg)/max(.0001,dot(seg,seg)),-ahead,1.);
		vec2 rel=q-(a.xz+u*seg);
		float sq=dot(rel,rel);
		if(sq<nearest){
			offset=rel;
			nearest=sq;
			age=max(0.,(float(i)+u)*.1);
			strength=mix(a.w,b.w,max(0.,u))*(1.-smoothstep(.03,.77,-u*length(seg)));
		}
	}
	float radius=sqrt(nearest);
	if(strength<.001 || radius>.97){return vec4(0.);}
	// White bubbles collect into small packets on the crest. Their
	// uneven rims keep a low skim from drawing two solid white rails.
	float bubbles=value_noise(q*vec2(8.7,6.42)+vec2(rough*.37,-.74*TIME));
	float beads=value_noise(q*vec2(19.2,25.44)+vec2(.65*TIME,bubbles*2.7));
	float spray=smoothstep(.23,.71,.47*bubbles+.31*beads+.22*grain+.13*rough);
	float width=.091+.26*age+min(.095,.45*footprint);
	float d=(radius+.057*(grain-.5)+.022*rough+.048*(bubbles-.5))/width;
	float life=strength*(1.-smoothstep(.15,.80,age));
	float crest=1.-smoothstep(.19,1.19,d);
	float ridge=1.-smoothstep(.08,.57,abs(d-1.82));
	float trough=1.-smoothstep(.0,.62,abs(d-1.15));
	float slope=.34*crest*sin(3.21*d)-.115*ridge;
	float aeration=.19+.79*spray;
	return vec4(offset/max(.016,radius)*slope,(crest+.35*ridge)*aeration,trough*(.52+.48*spray))*life;
}

// Low over water, a softly lit penumbra attaches the real-scale bird to
// its reflection plane. No second camera or screen-space silhouette.
float projected_wing(vec2 v,vec3 tip,vec2 slope,float fuzz){
	vec3 delta=tip-world_bird_pos;
	if(dot(delta,delta)>4.){return 0.;}
	vec2 span=delta.xz-delta.y*slope;
	float along=clamp(dot(v,span)/max(.001,dot(span,span)),0.,1.);
	float d=length(v-span*along);
	return 1.-smoothstep(.0,fuzz,d-mix(.121,.014,along));
}
float bird_shade(vec2 q,float height,vec2 axis,vec3 sun){
	vec2 slope=sun.xz/max(sun.y,.11);
	vec2 v=q-world_bird_pos.xz+height*slope;
	float fwd=dot(v,axis);
	float side=abs(dot(v,vec2(-axis.y,axis.x)));
	float fuzz=.038+.076*height;
	float body=1.-smoothstep(.0,fuzz,length(vec2(fwd*.42,side))-.097);
	float wing=max(projected_wing(v,primary_left,slope,fuzz),projected_wing(v,primary_right,slope,fuzz));
	return max(body,wing)*(1.-smoothstep(.0,4.6,height))*smoothstep(.03,.24,sun.y);
}

// A spread-out impact along the bottom of the sheet, not a dot at the lip.
// X is the local signed distance to the band and Y the outgoing pressure wave.
vec2 plunge(vec2 delta,float size,float time,float bend){
	vec2 r=delta/size;
	if(dot(r,r)>1450.){return vec2(0.);}
	float swell=sin(.91*r.x-.82*time)+.63*cos(1.76*r.x+1.18*time);
	r.x=max(0.,abs(r.x)-6.54);
	r.y-=.54*swell+1.19;
	float dist=length(r*vec2(1.,.81))+1.64*(bend-.5);
	float surge=.5+.5*cos(dist*1.37-time*2.95+1.08*bend+.41*swell);
	float ring=smoothstep(.63,.97,surge)*(1.-smoothstep(3.,21.,dist));
	float boil=1.-smoothstep(1.48,7.67,dist+.39*swell);
	return vec2(boil,ring);
}

// Signed depth is interpolated over the same triangles as collision.
// A filtered bed helps the foam turn the corner between adjacent faces.
// The advancing front uses the local slope in metres per metre. The
// receding front decays more slowly, leaving pockets of foam behind.
vec4 shore_break(vec2 q,float bed,float time,vec2 flow,float grain,float rough,float footprint){
	vec2 texel=vec2(2.75)/vec2(2422.75,1410.75);
	vec2 uv=(q+705.375)/vec2(2422.75,1410.75);
	float h=textureLod(eroded_surface,uv,0.).r;
	float east=textureLod(eroded_surface,uv+vec2(texel.x*.52,0.),0.).r;
	float west=textureLod(eroded_surface,uv-vec2(texel.x*.52,0.),0.).r;
	float south=textureLod(eroded_surface,uv+vec2(0.,texel.y*.52),0.).r;
	float north=textureLod(eroded_surface,uv-vec2(0.,texel.y*.52),0.).r;
	vec2 rise=vec2(east-west,south-north)/2.86;
	float slope=clamp(length(rise),.105,.87);
	vec2 inland=rise/slope;
	float soft_bed=.22*h+.195*(east+west+south+north);
	float depth=bed+clamp(.84*(12.-soft_bed-bed),-.232,.034);
	float gap=depth/slope;
	float exposure=clamp(.55+.105*dot(inland,world_gust.xz)+.11*dot(inland,flow),.15,1.);
	float roughness=value_noise(q*1.67+vec2(.72*grain,.32*rough)-flow*.13);
	float swell=value_noise(q*.408+vec2(-.076,.042)*time);
	float phase=1.94*time+4.57*swell+dot(q,vec2(.28,-.38));
	float push=.5+.5*sin(phase);
	float incoming=.5+.5*cos(phase);
	float amplitude=(.086+.046*exposure)*(1.+.18*world_storm);
	float height=amplitude*(push-.39)+.078*(roughness-.5)+.041*(grain-.5);
	float crest=gap+min(.097,height)/slope;
	float limit=clamp(footprint,.014,.225);
	float film=smoothstep(-.012,.094+limit,crest);
	float edge=1.-smoothstep(.016,.11+.71*limit,abs(crest-.091));
	float holes=smoothstep(.22,.74,.36*swell+.37*roughness+.27*grain+.073*rough);
	// Phase increases towards open water, so a crest travels uphill.
	float train=sin(5.78*gap+phase+1.03*roughness+.33*grain);
	float breaker=smoothstep(.66,.98,train)*(1.-smoothstep(.2,1.71,gap));
	float froth=edge*(.49+.44*incoming)+breaker*(.32+.41*exposure);
	froth*=.11+.95*holes;
	float backwash=(1.-incoming)*(1.-smoothstep(.03,.78,crest));
	froth+=backwash*.43*smoothstep(.43,.69,roughness+.13*rough);
	// Remnants of the previous wash slide downhill as the film retreats.
	// A second rim fragments into individual pockets near the bank.
	float lace=crest-.23-.21*(1.-push)+.128*(grain-.5)+.058*rough;
	float trail=1.-smoothstep(.012,.065+.58*limit,abs(lace));
	float bubble=value_noise(q*vec2(6.7,8.2)-.46*flow*push+vec2(roughness,rough)*.74);
	float flecks=smoothstep(.36,.79,.69*bubble+.31*roughness);
	float detail=1.-smoothstep(.041,.183,footprint);
	froth+=detail*(.41*trail*flecks+.16*backwash*flecks);
	froth*=1.+detail*.36*(bubble-.5);
	float curl=.12*breaker*cos(phase+5.78*gap)+.056*edge;
	return vec4(inland*curl,clamp(froth,0.,1.),film);
}

// One refracted colour on both sides of the brink. Negative time of
// flight in the head pool accelerates into positive time on the sheet.
vec3 rim_light(float x,float flight,float time){
	float phase=flight-time;
	float sweep=value_noise(vec2(.482*x,.842*phase));
	float split=value_noise(vec2(1.47*x+.26*sweep,phase*2.83));
	float linen=value_noise(vec2(3.21*x+.67*sweep,phase*4.29));
	float foam=value_noise(vec2(8.7*x+1.6*linen,9.6*phase+.69*split));
	float veil=.31*sweep+.29*split+.22*linen+.18*foam;
	float line=1.-smoothstep(.007,.036,abs(veil-.588));
	vec3 rim=mix(vec3(.022,.31,.491),vec3(.102,.658,.724),smoothstep(.236,.5,veil));
	rim=mix(rim,vec3(.704,.93,.873),smoothstep(.458,.615,veil));
	return mix(rim,vec3(.991,.915,.713),.84*smoothstep(.626,.766,veil)+.15*line);
}

void vertex(){
	p=VERTEX;
	sunlight=cloudlight(p,TIME);
	if(COLOR.g>.5){
		float t=UV.y;
		float phase=t*UV2.y-TIME;
		float buffeting=.84*sin(phase*3.24)+.44*sin(phase*6.83+.24*UV.x);
		float shoulder=abs(UV.x)/max(.01,abs(UV2.x));
		float ripple=sin(UV.x*.68+phase*1.49)+.41*sin(UV.x*2.15+phase*2.47);
		float fan=sin(PI*t)*(.21+.49*shoulder)*smoothstep(.085,.38,t);
		VERTEX.xz+=fall_bend(t,UV2.y,TIME);
		float scallop=sin(6.82*t-1.28*TIME+sign(UV.x)*1.75);
		VERTEX.x+=.158*t*buffeting+fan*(.57*ripple+.28*sign(UV.x)+.62*scallop*shoulder);
		VERTEX.z+=.24*t*sin(phase*3.47+UV.x*1.03)+fan*ripple;
		// Local bow in the sheet, attached to the bird in world space.
		vec3 separation=p-world_bird_pos;
		float bow=1.-smoothstep(.22,2.38,length(separation));
		VERTEX.xz+=bow*separation.xz*.19*sin(PI*t);
		// Respect the exact parabola used by the flight controller, even
		// at the peak of a gust. Wisps of spray can go past the sheet.
		float lip=abs(UV2.x)>9.?-104.:-264.;
		float rear_limit=UV2.x<.0 ? 9.91 : 11.59;
		VERTEX.z=clamp(VERTEX.z,lip+rear_limit*t,lip+13.14*t);
	}else{
		// Nominal 12/55/84 m fixed. Fades before the banks and both lips.
		float wave=.023*sin(dot(p.xz,vec2(.31,.44))+.89*TIME);
		wave+=.013*cos(dot(p.xz,vec2(-.37,.21))-.97*TIME);
		wave+=.008*sin(dot(p.xz,vec2(.49,-.41))+.53*TIME);
		float run=smoothstep(.25,1.63,length(UV));
		float gust=valley_gust(p.xz,TIME);
		wave+=.016*run*sin(dot(p.xz,vec2(.235,.629))-TIME*(1.12+.31*run)+gust);
		VERTEX.y+=wave*smoothstep(.17,1.24,UV2.x)*UV2.y*world_quality*(1.+.46*world_storm+.18*gust);
		if(p.y<15.){
			// Reserve up to 10 cm of water above the mean level for the
			// thin moving sheet. The fragment discards its exposed edge.
			float shallows=1.-smoothstep(.16,1.45,abs(UV2.x));
			float range=1.-smoothstep(87.,182.,distance(CAMERA_POSITION_WORLD,p));
			VERTEX.y+=.101*shallows*UV2.y*range*world_quality;
		}
	}
}

void fragment(){
	float time=TIME;
	float range_to_eye=distance(p,CAMERA_POSITION_WORLD);
	float close=(1.-smoothstep(71.,262.,range_to_eye))*world_quality;
	float footprint=length(fwidth(p));
	float fine=1.-smoothstep(.032,.21,footprint);
	float middle=1.-smoothstep(.28,1.98,footprint);
	float near_detail=close*fine;
	vec3 col=vec3(0.);
	vec3 glare=vec3(0.);
	float opacity=1.;
	if(COLOR.g>.5){
		// Gravity maps the time coordinate to a curved falling sheet.
		// Wide coherent ribbons at the lip split into frayed white jets.
		float t=UV.y;
		float rear=1.-step(0.,UV2.x);
		float phase=t*UV2.y-time+rear*4.631;
		float u=UV.x;
		float wind=.37*sin(phase*2.14+.52*u)+.37*cos(phase*1.12+.94*u);
		float spread=smoothstep(.0,.93,t);
		float run=value_noise(vec2(.26*u,phase*.69));
		float vane=value_noise(vec2(.84*u+wind*spread,phase*1.84+.22*run));
		float jet=value_noise(vec2(1.71*u+.63*wind+run,phase*3.91));
		float lace=value_noise(vec2(3.81*u+.86*wind+vane,phase*7.33));
		float lod=max(.0,log2(max(.01,footprint)*22.));
		vec4 flux=spectrum(vec2(.083*u+wind*.019,phase*.102),lod);
		vec4 foam_films=spectrum(vec2(.114*u+.037*wind,.169*phase+.019*run),lod);
		float packet=.671*flux.z+.79*foam_films.z;
		float filament=smoothstep(.22,.83,.3*jet+.42*vane+.28*lace+.14*flux.x);
		float cloud=value_noise(vec2(.69*u+.44*wind,phase*5.63+.083*foam_films.x));
		float impact=smoothstep(.54,.91,t);
		// Gusts peel both shoulders out of the main curtain. In the
		// last third of the drop, heavier water and drifting mist part.
		float burst=value_noise(vec2(.44*u+wind*1.07,p.y*.221+time*2.9));
		float shards=value_noise(vec2(1.11*u+1.32*wind-.36*flux.z,p.y*.46+time*3.71));
		float pocket=.25*run+.27*vane+.21*jet+.11*lace+.16*cloud+.072*packet;
		pocket+=impact*(.32*(shards-.5)+.19*(burst-.5));
		float rim=abs(u)/max(.001,abs(UV2.x));
		float air=.105+.157*spread+.078*smoothstep(.43,1.,rim)+.135*smoothstep(.71,.99,t);
		float veil_luma=smoothstep(.21,.76,.44*run+.36*vane+.2*jet+.082*flux.x);
		float white=smoothstep(.36,.86,pocket+air-.134);
		// Stretched ropes of clear water separate into broken fingers
		// below the lip; side lighting is strongest on their leading rim.
		float braid=sin(5.36*u+3.1*run+1.79*wind+2.35*vane+.76*phase);
		vec2 comb_uv=vec2(12.6*u+2.7*wind+vane*3.1,phase*18.+1.78*run);
		float strings=value_noise(comb_uv);
		float drips=value_noise(comb_uv*vec2(1.81,2.52)+lace);
		float silk=(strings-.5)*.8+(drips-.5)*.35;
		float rope=smoothstep(.34,.89,braid+.37*packet)*spread*middle;
		white=clamp(white+.19*rope-.11*spread*(1.-jet),0.,1.);
		float pearl=smoothstep(.264,.78,.28*jet+.2*vane+.52*cloud+.14*foam_films.w);
		white=mix(white,filament,.13+.14*spread);
		float shimmer=smoothstep(.38,.81,.19*run+.46*jet+.35*lace);
		// Thick cyan folds, off-white water on their lit side and
		// narrow sunlit edges that stretch on the way down.
		float bristle=.31*white+.19*pearl+.17*shimmer+.17*veil_luma+.11*run+.052;
		bristle+=silk*(1.-smoothstep(.067,.37,footprint))*.21;
		float lipstroke=smoothstep(.46,.591,bristle);
		float comb=1.-smoothstep(.006,.039,abs(bristle-.569));
		vec3 glass=mix(vec3(.026,.248,.485),vec3(.028,.615,.737),smoothstep(.16,.42,bristle));
		col=mix(glass,vec3(.438,.877,.871),lipstroke);
		col=mix(col,vec3(.858,.962,.889),smoothstep(.547,.673,bristle+.091*t*t));
		float warm=(.43+.57*sunlight.x)*(.41+.59*run);
		float gilded=warm*max(smoothstep(.685,.785,bristle),comb*shimmer*middle);
		col=mix(col,vec3(1.049,.871,.542),gilded);
		col=mix(col,vec3(.024,.278,.491)+.21*veil_luma,.65*rear);
		col+=vec3(.049,.073,.082)*rope*(.4+.6*sunlight.x);
		float cut=1.-smoothstep(.09,1.22,length(p-world_bird_pos));
		col=mix(col,vec3(.98,.991,1.),cut*.57);
		col=mix(col,rim_light(p.x,t*UV2.y,time),1.-smoothstep(.0,.158,t));
		float shoulder=smoothstep(.36,1.,rim);
		float vapour=smoothstep(.66,.917,.28*vane+.38*lace+.34*drips+.16*shoulder);
		col=mix(col,vec3(.853,.954,.951),(.26*vapour+.18*spread)*middle);
		col*=1.-shoulder*(.083+.187*jet);
		col*=.79+.21*sunlight.x;
		float edge_flutter=.081*sin(phase*5.31+2.11*sin(u*.3+phase*1.72));
		float reach=1.011+impact*.149*(burst-.49)+(.137*(jet-.59)+.132*(run-.51)+.074*packet+.17*(cloud-.54)+edge_flutter-.109)*smoothstep(.053,.43,t);
		// A narrowing core and a few thin detached jets. Their edges
		// travel down the same gravity-mapped coordinate as the flow.
		float constrict=.092*sin(PI*t)*(.62+.38*sin(phase*2.7+.61*u));
		float veil=1.-smoothstep(reach-.134-constrict,reach+.065-constrict,rim);
		float fringe_jet=1.-smoothstep(.009,.051,abs(rim-.852-.053*wind-.056*run));
		veil=max(veil,fringe_jet*smoothstep(.22,.74,lace+.23*cloud));
		veil*=1.-smoothstep(.951,1.,rim);
		float torn=smoothstep(.62,.95,rim)*smoothstep(.35,.91,t);
		veil*=1.-.77*torn*(1.-smoothstep(.26,.65,pearl));
		veil*=1.-.31*torn*(1.-smoothstep(.21,.60,shards));
		float fringe=smoothstep(.73,.989,rim)*smoothstep(.42,.93,t);
		veil*=1.-fringe*(.29+.31*(1.-run));
		float body=mix(.46,.974,white)*(.9+.1*jet);
		body=mix(body,.721+.239*white,smoothstep(.72,.96,t));
		body=mix(body,.78,rear);
		opacity=veil*body;
		opacity*=1.-.41*cut;
		opacity*=1.-.40*spread*(1.-smoothstep(.17,.37,pocket));
		// Looking up the cliff, several metres of water fill the lip.
		// Transparent upper falls otherwise show trees through the brink.
		float brim=1.-smoothstep(.22,.51,t);
		opacity=mix(opacity,veil,brim);
		// Do not see the underside of the falling curtain through its
		// own head pool when approaching the brink from upstream.
		float top=10.6+4.905*UV2.y*UV2.y;
		float lip_z=abs(UV2.x)>9.?-104.:-264.;
		if(CAMERA_POSITION_WORLD.y>top && CAMERA_POSITION_WORLD.z<lip_z){
			float s=clamp((top-p.y)/max(.001,CAMERA_POSITION_WORLD.y-p.y),0.,1.);
			vec3 intercept=mix(p,CAMERA_POSITION_WORLD,s);
			float through=1.-smoothstep(-.116,.13,intercept.z-lip_z);
			opacity*=mix(1.,exp(-1.3*s*range_to_eye),through);
		}
		if(CAMERA_POSITION_WORLD.y>=12.){opacity*=smoothstep(11.9,12.42,p.y);}
		if(opacity<.012){discard;}
	}else{
		vec2 q=p.xz;
		float depth=max(0.,UV2.x);
		if(p.y>15.){
			// A camera outside the head pool but below its elevation
			// must not see the underside of that pool against the sky.
			float lip_z=p.y>68.?-104.:-264.;
			float lip_x=p.y>68.?154.:-187.;
			float width=p.y>68.?27.85:13.75;
			float length_z=p.y>68.?55.:39.;
			vec3 eye=CAMERA_POSITION_WORLD;
			if(eye.y<p.y && (eye.z>lip_z || eye.z<lip_z-length_z || abs(eye.x-lip_x)>width)){
				discard;
			}
		}
		vec2 velocity=UV;
		float speed=length(velocity);
		float torrent=smoothstep(.28,1.72,speed);
		vec3 viewdir=normalize(CAMERA_POSITION_WORLD-p);
		float drift=value_noise(q*.092+vec2(time*.013,-time*.028));
		float epoch=time*.37+.514*drift;
		float ta=fract(epoch),tb=fract(epoch+.5);
		float blend=smoothstep(.0,1.,1.-abs(ta*2.-1.));
		vec2 current=velocity+vec2(-.094,.067)*(1.-.77*torrent);
		// Small transverse shear breaks parallel streaks in fast reaches
		// without changing the mean direction of the measured current.
		current+=vec2(-velocity.y,velocity.x)*(.22*(drift-.5))*torrent*close;
		vec3 stroke=vec3(.5);
		vec4 wave=vec4(0.);
		if(world_quality<.5){
			// Economy: recycle the existing spectrum instead of evaluating
			// four distortion noises. No reflection ray, rain ring, or
			// extra wind layer; preserve actual current and gradual phase.
			if(middle>.001){
				float lod=max(.0,log2(max(.001,footprint)*20.));
				vec4 a=spectrum((q-current*((ta-.5)/.37))*.089,lod);
				vec4 b=spectrum((q-current*((tb-.5)/.37))*.089,lod);
				wave=mix(b,a,blend)*middle;
				stroke=clamp(.5+.159*wave.zxw,vec3(.0),vec3(1.));
			}
		}else{
			stroke=thread_field(q-current*((ta-.5)/.37),near_detail);
			if(middle>.001){
				stroke=mix(thread_field(q-current*((tb-.5)/.37),near_detail),stroke,blend);
			}
			stroke=mix(vec3(.5),stroke,middle);
		}
		float swell=stroke.x;
		float slash=stroke.y;
		float grain=stroke.z;
		// Wind chop crosses a second, current-borne pattern at a
		// non-harmonic angle. Explicit metric LOD ignores the wrap of
		// the two flow phases; even fast channels stay free of seams.
		vec4 wavelet=vec4(0.);
		if(close>.001){
			float lod=max(.0,log2(max(.001,footprint)*22.5));
			vec2 bend=vec2(drift-.5,swell-.5)*vec2(.39,.17);
			vec2 wa=q+bend;
			vec4 top_a=spectrum((wa-current*((ta-.5)/.37))*.1087,lod);
			vec4 top_b=spectrum((wa-current*((tb-.5)/.37))*.1087,lod);
			wave=mix(top_b,top_a,blend)*close;
			vec2 wm=vec2(.64*q.x-.768*q.y,.768*q.x+.64*q.y);
			wavelet=spectrum((wm+bend+vec2(.23,-.76)*time)*.0463,max(0.,lod-1.23))*close;
		}
		float broad=dot(q,vec2(.464,.775))-.87*time+2.6*drift;
		float crosswind=dot(q,vec2(-1.026,1.424))+.93*time+2.03*swell;
		vec2 gradient=vec2(.029,.054)*cos(broad)+vec2(-.027,.041)*sin(crosswind);
		gradient+=vec2(.139*(slash-.5),.157*(swell-.5));
		float short_wave=dot(q,vec2(3.59,6.63))-time*2.43+3.45*slash+2.15*drift;
		gradient+=near_detail*vec2(.031*sin(short_wave),.021*cos(short_wave)+.094*(grain-.5));
		gradient*=.60;
		gradient+=vec2(.049,.064)*wave.xy;
		gradient+=vec2(dot(wavelet.xy,vec2(.64,.768)),dot(wavelet.xy,vec2(-.768,.64)))*.044;
		gradient*=middle*(.82+.31*torrent+.64*world_storm);
		float runout=0.;
		if(close*torrent>.001){
			vec2 downstream=velocity/max(.01,speed);
			// A travelling train of ripples, carried by the local current.
			// Use wrapped time on both phases to avoid long-term UV shear.
			vec2 bend=vec2(.44*slash,.78*swell);
			vec2 stripe=vec2(.53,2.61);
			vec2 here_a=q-current*((ta-.5)/.37);
			vec2 here_b=q-current*((tb-.5)/.37);
			float x=value_noise(here_a*stripe+bend);
			float y=value_noise(here_b*stripe+bend);
			float train=mix(y,x,blend)-.5;
			float breaking=smoothstep(.49,1.04,speed)*(1.-smoothstep(1.6,4.7,depth));
			gradient+=downstream*train*(.17+.174*breaking)*close;
			runout=smoothstep(.13,.41,train+.089*wave.w)*breaking*close;
		}
		float rain=0.;
		if(near_detail*world_storm>.001){
			vec3 drops=rain_wave(q*1.27,time);
			drops+=rain_wave(vec2(.71*q.x-.54*q.y,.54*q.x+.71*q.y)+23.1,time+.22);
			gradient+=drops.xy*.087*near_detail*world_storm;
			rain=drops.z*near_detail*world_storm;
		}

		// Aeration pressure and debris spread from both actual spillways.
		vec2 basin=vec2(0.);
		if(p.y<15.){
			basin=max(plunge(q-vec2(152.8,-92.)-fall_toe(true,time),1.,time,swell),
				plunge(q-vec2(-185.8,-252.)-fall_toe(false,time),.52,time,swell));
		}
		gradient+=(.38*basin.x+.106*basin.y)*vec2(slash-.5,grain-.5);
		float lip=0.;
		if(p.y>15.){
			lip=(1.-UV2.y)*smoothstep(1.4,2.14,speed);
			// A string of waves steepens towards the outlet. Long trails
			// of bubbles use the same local transport as the visible slope.
			float gap=(p.y>68.?-104.:-264.)-q.y;
			float phase=gap*.65+time*1.52;
			float ridge=sin(phase*3.28+3.8*drift+.57*swell);
			float folds=value_noise(vec2(2.61*q.x+drift+slash,phase*1.72));
			float churn=smoothstep(.47,.78,.26*ridge+.44*folds+.39*grain+.08*swell);
			gradient+=vec2(.083*(folds-.5),.084*ridge)*middle*(.74+.42*torrent);
			runout+=churn*middle*(.54+1.71*torrent);
		}

		// Integrate unresolved slopes as area grows at grazing angles.
		// Otherwise a single normal can jump from bright sky to a dark
		// cliff several times per metre of forward camera movement.
		float resolved=(1.-smoothstep(.043,.58,footprint))*(1.-smoothstep(27.,151.,range_to_eye));
		if(p.y>15.){resolved=max(resolved,.69*close);}
		gradient*=.19+.81*resolved;
		vec4 ripple=vec4(0.);
		vec2 tiny=vec2(0.);
		if(p.y<15. && close>.001){
			ripple=channel_ripple(q,current,time,stroke,vec2(wavelet.z,wave.z),torrent,vec3(ta,tb,blend),footprint)*close;
			tiny=gradient*(.72-.11*torrent);
			gradient=gradient*(1.-.218*close)+ripple.xy;
		}
		float wake=0.;
		float hollow=0.;
		float shadow=0.;
		vec2 rel=q-world_bird_pos.xz;
		vec2 heading=world_bird_dir.xz;
		float height=world_bird_pos.y-p.y;
		if(abs(height)<26. && dot(rel,rel)<1521. && dot(heading,heading)>.52){
			heading=normalize(heading);
			shadow=bird_shade(q,max(height,0.),heading,world_sun_dir)*smoothstep(-.5,.1,height);
			if(!wing_wake && wake_a.w>5.){
				vec4 contact=trail_hit(q,velocity);
				float altitude=abs(contact.z-p.y);
				float age=contact.w;
				float strength=smoothstep(.001,.043,age)*(1.-smoothstep(.097,.315,age));
				strength*=1.-smoothstep(.92,2.61,altitude);
				float radius=length(contact.xy);
				float gap=radius-(.371+age*1.97+.052*(grain-.5));
				float amp=strength*(1.-smoothstep(.014,.215,abs(gap)));
				gradient+=contact.xy/max(radius,.015)*(.227*amp*sin(29.*gap));
				wake=amp*(.39+.61*grain)*(.60+.40*cos(26.*gap));
				wake+=strength*.19*(1.-smoothstep(.09,.36,radius))*(.36+.64*slash);
				// Air pushed down by the outer wings curls away from each
				// tip. Keep the two 37 cm tracks separate even when viewed
				// from a short camera boom directly behind the bird.
				vec2 wing=vec2(-heading.y,heading.x);
				float fore=dot(rel,heading);
				float side=dot(rel,wing);
				float pressure=clamp(dot(wake_b.xz-wake_a.xz,wing)*.91,-.33,.33);
				float front=abs(side)-(.376-.157*fore+.031*(grain-.5)+.011*wave.x);
				float contact_mask=(1.-smoothstep(.96,2.52,abs(height)))*smoothstep(-1.38,-.29,fore);
				contact_mask*=1.-smoothstep(.022,.494,fore);
				contact_mask*=.93+pressure*sign(side);
				float leading=contact_mask*(1.-smoothstep(.009,.186,abs(front)));
				leading*=clamp(.646+.31*grain+.16*wave.w,.0,1.);
				gradient+=wing*sign(side)*.218*leading*cos(front*34.);
				wake=max(wake,leading*(.352+.37*grain+.272*cos(front*29.)));
			}
		}
		if(wing_wake && dot(rel,rel)<5184. && middle>.01){
			vec4 port=wing_front(q,p.y,0,grain,wave.w,footprint);
			vec4 starboard=wing_front(q,p.y,9,grain,wave.w,footprint);
			gradient+=port.xy+starboard.xy;
			wake=min(1.,1.29*max(port.z,starboard.z))*middle;
			hollow=min(1.,1.11*max(port.w,starboard.w))*middle;
		}
		float collar=0.;
		float contact_shadow=0.;
		vec4 shore=vec4(.0,.0,.0,1.);
		float tidal=world_quality*(1.-smoothstep(87.,182.,range_to_eye));
		if(tidal>.001 && p.y<15. && UV2.y>.5 && depth<1.63){
			shore=shore_break(q,UV2.x,time,velocity,grain,.58*wave.w+.32*wavelet.z,footprint);
			shore=mix(vec4(.0,.0,.0,1.),shore,tidal*(1.-smoothstep(.92,1.63,depth)));
			if(shore.w<.004){discard;}
			gradient+=shore.xy;
		}
		if(close>.001 && p.y<15. && UV2.y>.5 && depth<1.46){
			vec4 gravel=stone_wash(q,velocity,COLOR,time,.43*wave.w+.37*wavelet.z);
			gradient+=gravel.xy*close;
			collar=gravel.z*close*middle*(1.+.27*wake+.14*world_storm);
			contact_shadow=gravel.w*close;
		}
		vec3 n=normalize(vec3(gradient.x,1.,gradient.y));
		vec3 reflection=reflect(-viewdir,n);
		float facing=clamp(abs(dot(n,viewdir)),.0,1.);
		float fresnel=.058+.886*pow(1.-facing,3.54);
		float skyband=smoothstep(.04,.77,reflection.y);
		float sky_height=max(0.,reflection.y);
		vec2 vault=mix(reflection.xz*2.10/(.285+sky_height*.91),
			reflection.xz*5.28/(1.+sky_height),world_storm);
		vec2 sky_drift=vec2(.014,-.006)*time;
		float skyfleck=value_noise(vault+sky_drift);
		if(close>.001){
			vec2 warp=vec2(value_noise(vault*.71),value_noise(vault*.71+35.));
			vec2 clouds=vault+warp*(.94-.48*world_storm)+sky_drift;
			skyfleck=mix(skyfleck,value_noise(clouds)*.71+.29*value_noise(clouds*4.11-21.7),close);
		}
		vec3 sky=mix(sky_horizon,sky_zenith,skyband);
		sky=mix(sky,sky_cloud,.53*smoothstep(cloud_cover,cloud_cover+.23,skyfleck)*smoothstep(.0,.11,sky_height));
		sky=mix(sky,mix(vec3(.031,.348,.594),vec3(.033,.618,.673),skyfleck),.52);
		float bank=0.;
		if(close>.001 && viewdir.y>.0 && reflection.y<.85){
			bank=bank_hit(p+vec3(0.,.072,0.),reflection)*close*(1.-smoothstep(.52,.85,reflection.y));
			vec3 dark=mix(vec3(.018,.093,.283),vec3(.026,.361,.474),skyfleck);
			sky=mix(sky,dark,bank*(.56+.39*resolved));
		}
		vec4 mirrored=vec4(0.);
		if(world_quality>.95 && viewdir.y>.0 && viewdir.y<.85 && range_to_eye<160. && depth>.04){
			// Filter only the narrow ripples for reflected silhouettes.
			// Breaking waves and the bird's pressure wake still distort them.
			vec3 mirror_n=normalize(vec3(gradient.x*.33,1.,gradient.y*.33));
			if(p.y<15.){
				vec2 broad_slope=gradient-.68*tiny-.45*ripple.xy;
				mirror_n=normalize(vec3(broad_slope.x*.33,1.,broad_slope.y*.33));
			}
			vec3 ray=reflect(-viewdir,mirror_n);
			vec3 eye_ray=mat3(VIEW_MATRIX)*ray;
			if(ray.y>.014 && eye_ray.z<-.06){
				vec4 inverse_rows=vec4(INV_PROJECTION_MATRIX[2][2],INV_PROJECTION_MATRIX[3][2],
					INV_PROJECTION_MATRIX[2][3],INV_PROJECTION_MATRIX[3][3]);
				mirrored=bank_reflection(PROJECTION_MATRIX*vec4(VERTEX,1.),PROJECTION_MATRIX*vec4(eye_ray,0.),
					inverse_rows,CLIP_SPACE_FAR==-1. ? 2. : 1.,ray.y);
				mirrored.a*=1.-smoothstep(87.,160.,range_to_eye);
				mirrored.a*=smoothstep(.04,.44,depth)*(1.-smoothstep(.53,.85,viewdir.y));
				mirrored.a*=smoothstep(.014,.092,ray.y)*smoothstep(.06,.38,-eye_ray.z);
				mirrored.a*=1.-.91*max(wake,hollow);
				float screened=mirrored.a;
				if(p.y<15.){
					// Subpixel reeds and light sky gaps blend back into the
					// unbroken bank obtained from the terrain height atlas.
					mirrored.a*=.66+.29*resolved;
					mirrored.rgb=mix(mirrored.rgb,sky,.31*smoothstep(.54,.91,mirrored.g));
					screened=mirrored.a*(.46+.54*bank);
				}
				bank=max(bank,screened);
			}
		}
		if(height>.0 && height<4.6 && dot(rel,rel)<96. && reflection.y>.03 && dot(heading,heading)>.52){
			float silhouette=bird_shade(q,height,heading,reflection);
			sky=mix(sky,vec3(.039,.075,.113),.78*silhouette);
		}

		// Darken with optical path, preserving actual bed and submerged
		// geometry through the alpha channel.
		float shallow=1.-smoothstep(.04,1.56,depth);
		float deep=smoothstep(1.71,7.44,depth);
		float sapphire=smoothstep(5.41,13.7,depth);
		vec3 river=mix(vec3(.014,.424,.559),vec3(.011,.163,.411),deep);
		river=mix(river,vec3(.014,.085,.261),sapphire);
		river=mix(river,vec3(.111,.707,.653),shallow);
		river+=vec3(.009,.042,.076)*smoothstep(.15,.83,drift);
		river*=mix(vec3(.59,.707,.824),vec3(.979,1.,1.014),sunlight.x);
		river*=1.+.23*(swell-.5)+.086*(slash-.5)-.24*hollow;
		if(p.y<15. && shallow*close>.001){
			vec3 bed=channel_bed(river,p,gradient,depth,time,footprint,sunlight.x);
			river=mix(river,bed,close);
		}
		float lobe=max(.0,dot(reflection,normalize(world_sun_dir)));
		float glint=.105*pow(lobe,187.)+.041*pow(lobe,29.);
		glint+=.119*pow(lobe,735.)*near_detail*(.61+.39*grain);
		vec3 sun=mix(vec3(1.,.837,.418),vec3(1.,.665,.281),world_dusk);
		sun=mix(sun,vec3(.61,.821,1.),world_night);
		vec3 pigment=vec3(swell,slash,grain);
		float brush_detail=1.-smoothstep(.068,.58,footprint);
		if(close>.001 && middle>.001){
			vec2 pigment_uv=q+vec2(.18*swell,.086*slash+.027*wavelet.z);
			vec3 brush_a=wash_field(pigment_uv-current*((ta-.5)/.37),fine,brush_detail);
			vec3 brush_b=wash_field(pigment_uv-current*((tb-.5)/.37),fine,brush_detail);
			pigment=mix(pigment,mix(brush_b,brush_a,blend),close);
			if(p.y<15.){
				// Cross the long paint strokes with the local wave faces.
				pigment.y=mix(pigment.y,.5+.39*ripple.w,.225*resolved);
				pigment.z=mix(.5,pigment.z,.71+.22*resolved);
			}
		}

		// Swash and its receding front are tied to the signed depth of
		// each triangle; the white breaks follow the local current.
		float pulse=.5+.5*sin(time*1.68+3.46*drift+.46*broad);
		float swash=.027+.206*pulse+.12*(swell-.5);
		float broken=.43*swell+.27*slash+.19*grain+.055+.052*wave.w+.038*wavelet.z;
		float fringe=1.-smoothstep(.018,.119,abs(depth-swash+.08*(grain-.5)));
		float edge=1.-smoothstep(.0,.073+.11*slash,depth);
		float seam=(.46*edge+.83*fringe)*(.19+.8*smoothstep(.34,.62,broken));
		seam*=.52+.48*middle;
		if(p.y<15.){seam=mix(seam,shore.z,tidal);}
		float rapid=torrent*(1.-smoothstep(.27,1.34,depth));
		float squall=smoothstep(.56,.82,broken+.088*gradient.y);
		float rake=smoothstep(.63,.91,.51*slash+.19*grain+.30*swell);
		float curls=rapid*(.35*squall+.43*rake);
		float streak=smoothstep(.032,.118,abs(wave.x*.026+wavelet.y*.033));
		float silver=smoothstep(.48,.81,.39*swell+.23*grain+.38*slash+.104*wave.w);
		float spume=smoothstep(.24,.704,broken+.13*grain+.17*basin.x);
		float bloom=basin.x*(.48+.58*spume)+basin.y*spume*.42;
		bloom*=.814+.236*grain+.092*wavelet.z+.048*wave.w;
		float foam=seam+middle*(curls+.093*squall*torrent+.16*rain+.29*runout);
		foam+=close*(.21*silver*streak+.091*silver*torrent+.046*max(0.,wavelet.w));
		foam=max(foam,max(bloom,lip*(.22+.67*broken)));
		float cap=smoothstep(.675,.781,.38*pigment.x+.47*pigment.y+.15*pigment.z+.027*wave.w);
		foam=clamp(foam+collar+.97*wake+(.117+.38*torrent)*cap*brush_detail,0.,1.);
		float sheen=smoothstep(.079,.166,gradient.y+.102*(grain-.5))*
			smoothstep(.34,.72,.44*slash+.56*grain);
		float gloss=middle*(.032*sheen+.118*sheen*near_detail)*(.32+.68*sunlight.x);

		if(viewdir.y<.0){
			// Snell window for underwater explorers of the standalone map.
			float window=smoothstep(.623,.751,facing+.06*(slash-.5));
			float lace=water_caustic(p,time);
			col=mix(vec3(.029,.213,.286),vec3(.314,.768,.832),window);
			col+=vec3(.091,.137,.151)*lace+sky*.082;
			opacity=mix(.946,.53,window);
		}else{
			col=mix(river,sky,fresnel*(.31+.51*close+.279*middle*(1.-world_quality)));
			float facet=clamp(.5+2.42*dot(gradient,world_sun_dir.xz),0.,1.);
			vec3 enamel_color=enamel(col,pigment,facet,brush_detail,sunlight.x);
			col=mix(col,enamel_color,middle*(.59+.33*close)*(1.-.56*shallow));
			// Existing river pigment shows through even where the opaque
			// bank is visible. Preserve the stroke field and white crests.
			vec3 reflected_paint=mirrored.rgb*vec3(.72,.93,1.02)+vec3(.007,.041,.092);
			reflected_paint*=.88+.23*pigment.y;
			float coverage=mirrored.a*(.37+.49*fresnel)*(.87+.13*pigment.z);
			col=mix(col,reflected_paint,coverage);
			vec4 aureole=gilding(reflection,viewdir,pigment,skyfleck,brush_detail,bank);
			if(p.y<15.){
				float lit=sunlight.x*(1.-.75*world_storm);
				float glimmer=ripple.z*(.014+.103*lit)*(1.-.62*bank);
				col*=vec3(1.,.945,.984)+vec3(.136,.117,.081)*ripple.w;
				col=mix(col,vec3(.59,.929,.911),glimmer);
				float open_water=smoothstep(29.,92.,range_to_eye)*(1.-smoothstep(325.,734.,range_to_eye));
				open_water*=world_quality*viewdir.y*(1.-shallow);
				if(open_water>.001){
					col=mix(col,channel_sheen(col,q,time,drift,footprint,lit),open_water);
				}
				// Retain the warm cloud band but expose blue wave hollows
				// between its broken facets, even at grazing incidence.
				float hollow_face=1.-smoothstep(-.84,-.14,ripple.w+.62*(pigment.y-.5));
				aureole.a*=.945-.33*hollow_face;
				aureole.rgb=mix(aureole.rgb,vec3(1.11,.954,.674),.34*ripple.z);
				aureole.rgb*=1.-.107*smoothstep(.69,1.054,aureole.g);
			}
			// A gold patch must not expand into a single pink river at
			// altitude once the short-wave pattern is subpixel.
			aureole.a*=1.-smoothstep(54.,212.,range_to_eye);
			aureole.a*=.19+.81*smoothstep(.015,.83,depth);
			// A cold trough brackets the pale wake even against the
			// hottest reflected cloud. Keep a thin broken white lip.
			aureole.a*=1.-.91*max(wake,hollow);
			col=mix(col,aureole.rgb,aureole.a*(.78+.22*sunlight.x));
			col=mix(col,vec3(.007,.124,.307),hollow*.46);
			float fleck=smoothstep(.36,.65,.42*grain+.39*slash+.19*pigment.z);
			vec3 froth=mix(vec3(.41,.845,.873),vec3(.96,.982,.864),fleck);
			froth=mix(froth,vec3(1.024,.884,.598),aureole.a);
			froth=mix(froth,vec3(.738,.96,1.),wake);
			foam=mix(foam,smoothstep(.035,.72,foam),.44*brush_detail);
			col=mix(col,froth*(.81+.19*sunlight.x),foam);
			glare=sun*glint*(.16+.84*sunlight.x)*(1.-.86*world_storm)*(1.-bank*.92);
			glare+=mix(sun,vec3(.69,.921,1.),.61)*gloss*(1.-.64*max(world_storm,world_night))*(1.-.47*bank);
			float attenuate=shadow*sunlight.x*(1.-.7*world_storm);
			col*=1.-.39*attenuate-.214*contact_shadow;
			glare*=1.-.73*attenuate;
			if(p.y<15.){glare*=.69+.38*ripple.z;}
			opacity=.28+.698*(1.-exp(-depth*.858))+(.27+.163*shallow)*fresnel+.47*foam+.337*contact_shadow+.38*aureole.a;
			opacity=mix(min(.982,opacity),.959,smoothstep(81.,255.,range_to_eye));
			opacity*=shore.w;
			if(p.y>15.){
				float brink_z=p.y>68.?-104.:-264.;
				float flowtime=min(0.,(p.z-brink_z)/max(1.23,speed));
				float rim=1.-smoothstep(.0,1.14+.62*slash+.26*grain,abs(flowtime));
				float ribbon=value_noise(vec2(q.x*4.06+drift,(flowtime-time)*2.34));
				float white=smoothstep(.61,.86,.29*slash+.23*grain+.48*ribbon+.087*torrent);
				float shallow_moss=1.-smoothstep(.21,1.22,depth);
				col=mix(col,vec3(.071,.594,.54),.28*shallow_moss);
				col=mix(col,vec3(.739,.904,.889),(.14+.62*torrent)*white*middle);
				col*=.78+.22*smoothstep(.04,.54,depth);
				col=mix(col,rim_light(p.x,flowtime,time)*(.79+.21*sunlight.x),rim);
				glare*=1.-rim;
				opacity=mix(opacity,1.,rim);
			}
		}
	}
	col=mix(col,col*vec3(.42,.53,.74)+vec3(.198,.158,.115)*sunlight.y,world_storm);
	col=mix(col,col*vec3(.934,.783,.871)+vec3(.157,.071,.056)*(.48+.52*sunlight.x),world_dusk);
	col=mix(col,col*vec3(.34,.403,.59)+vec3(.029,.044,.072),world_night);
	float remote=smoothstep(795.,1440.,range_to_eye);
	vec3 mist=mix(vec3(.585,.818,.899),vec3(.11,.18,.31),max(world_storm,world_night));
	mist=mix(mist,vec3(.74,.49,.5),world_dusk);
	ALBEDO=paint(mix(col+glare,mist,.85*remote));
	ALPHA=clamp(opacity,0.,1.);
}
