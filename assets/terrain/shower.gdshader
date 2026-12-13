shader_type spatial;
render_mode cull_disabled, blend_mix, unshaded, depth_draw_never;
#include "res://assets/terrain/clouds.gdshaderinc"
#include "res://assets/terrain/fall_flow.gdshaderinc"
// World-space spray thrown from the actual impact. A few wet beads
// in front of the broad atmospheric mist; never a screen-space overlay.
varying float density;
varying float light;
varying float mist;
varying float trapped;
varying float phase;
uniform bool spring=false;

void vertex(){
	vec3 site=VERTEX;
	float speed=abs(UV2.x);
	float duration=2.*speed/9.81;
	float seed=UV2.y;
	mist=step(.3,COLOR.a)*(1.-step(.7,COLOR.a));
	trapped=1.-step(.3,COLOR.a);
	float age=fract(TIME/duration+seed);
	float life=smoothstep(.0,.081,age)*(1.-smoothstep(.62,1.,age));
	float apex=.5*speed*speed/9.81;
	float air=4.*age*(1.-age);
	vec3 point=site+vec3((COLOR.r-.5)*1.58*age,apex*air,(.43+2.34*COLOR.g)*age);
	float falling=1.-step(0.,UV2.x);
	vec2 toe=fall_toe(site.x>0.,TIME);
	if(falling>.5){
		age=fract(TIME/speed+seed);
		life=smoothstep(.09,.35,age)*(1.-smoothstep(.88,.994,age));
		float major=step(68.,site.y);
		float span=mix(4.44,10.81,major)*(1.-.124*sin(PI*age));
		float heading=(2.*COLOR.r-1.)*span;
		float torn=.44*sin(age*7.26+seed*3.74)*age;
		point.x=site.x+heading+torn+age*mix(1.33,-1.19,major);
		point.y=site.y-(site.y-10.6)*age*age;
		point.z=site.z+(12.25+.71*COLOR.g)*age;
		point.xz+=fall_bend(age,speed,TIME);
		point.xz+=sin(PI*age)*vec2(.62*heading/span,.27*sin(seed*9.1+age*7.4));
	}
	if(mist>.5){
		age=fract(TIME/speed+seed);
		float gust=valley_gust(site.xz,TIME);
		float radius=age*(1.9+4.36*COLOR.r);
		point=site+vec3((COLOR.g-.5)*radius+gust*age,.29+radius,age*(.91+4.4*COLOR.b));
		point.xz+=(vec2(-.64,.86)+world_gust.xz*.54)*age*age*(1.+.64*world_storm);
		life=smoothstep(.0,.22,age)*(1.-smoothstep(.33,1.,age));
	}else if(trapped>.5){
		age=fract(TIME*speed/(12.-site.y)+seed);
		point=site+vec3(.11*sin(age*12.7+seed*3.1),age*(11.94-site.y),.46*age);
		life=smoothstep(.0,.19,age)*(1.-smoothstep(.81,1.,age));
	}
	if(spring){
		point=site+(point-site)*.69;
		point.xz+=world_gust.xz*age*age*.23;
	}else if(falling<.5 && trapped<.5){point.xz+=toe;}
	phase=seed*4.77+age;
	vec3 gap=point-world_bird_pos;
	float along=clamp(-dot(gap,world_bird_dir),0.,3.7);
	vec3 radial=gap+world_bird_dir*along;
	if(dot(radial,radial)<8. && trapped<.5){
		float proximity=(1.-smoothstep(.21,2.75,length(radial)))*(1.-.19*along);
		point+=radial*(.51+.65*mist)*proximity*life;
		point.y-=.23*proximity*life;
	}
	float dist=distance(point,CAMERA_POSITION_WORLD);
	float radius=.025+.071*COLOR.b;
	float stretch=1.+.091*abs(speed*(1.-2.*age));
	if(falling>.5){
		radius=.141+.218*COLOR.b;
		stretch=1.06+3.46*age;
		if(COLOR.b>.69){
			radius=.251+.91*age*age;
			stretch=1.44+1.21*age;
			float peel=.67*age*age*sign(COLOR.r-.5);
			point.x+=peel*abs(sin(age*7.8+seed*3.7));
		}
	}
	if(mist>.5){
		radius=.78+age*(2.43+1.43*COLOR.b);
		stretch=.84+age*.64;
	}else if(trapped>.5){
		radius=.009+.037*COLOR.b;
		stretch=1.;
	}
	vec2 local=(2.*UV-1.)*radius;
	VERTEX=point+INV_VIEW_MATRIX[0].xyz*local.x+INV_VIEW_MATRIX[1].xyz*local.y*stretch;
	density=life*(1.-smoothstep(29.,92.,dist))*smoothstep(.74,2.2,dist)*(.27+.31*COLOR.b);
	if(mist>.5){
		density=.153*life*smoothstep(1.1,4.7,dist)*(1.-smoothstep(277.,491.,dist));
	}
	if(falling>.5){density*=(COLOR.b>.69 ? .179 : .51);}
	if(spring){density*=.73;}
	light=cloudlight(site,TIME).x;
}
void fragment(){
	vec2 d=UV*2.-1.;
	float feather=1.-smoothstep(.0,1.,dot(d,d));
	if(mist>.5){
		feather*=.29+.82*value_noise(d*2.7+vec2(.71,-1.47)*phase);
	}else if(trapped>.5){
		feather=(1.-smoothstep(.04,.31,abs(length(d)-.68)))*(.69+.31*d.y);
	}
	vec3 hue=mix(vec3(.458,.799,.903),vec3(.933,.965,.864),light);
	hue=mix(hue,vec3(1.,.876,.65),.37*mist*light*smoothstep(-.73,.91,-d.x));
	hue=mix(hue,hue*vec3(.542,.621,.751),world_storm);
	hue=mix(hue,hue*vec3(.952,.757,.713),world_dusk);
	hue=mix(hue,hue*vec3(.39,.526,.742),world_night);
	ALBEDO=paint(hue);
	ALPHA=density*feather;
}
