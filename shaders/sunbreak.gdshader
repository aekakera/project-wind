shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never, shadows_disabled, fog_disabled;
#include "res://assets/terrain/clouds.gdshaderinc"
varying float strength;
varying float seed;
varying float sunward;
// A thin volume of light above the river saddle, anchored to the same gap
// in the cloud field as the amber light cast on the ground.
void vertex(){
	vec3 at=MODEL_MATRIX[3].xyz;
	vec3 rel=CAMERA_POSITION_WORLD-at;
	float d=max(.01,length(rel));
	float w=length(MODEL_MATRIX[0].xyz);
	float h=length(MODEL_MATRIX[1].xyz);
	vec3 horizontal=INV_VIEW_MATRIX[0].xyz;
	vec3 up=normalize(mix(vec3(0.,1.,0.),INV_VIEW_MATRIX[1].xyz,.53));
	seed=hash21(at.xz);
	sunward=dot(-rel/d,world_sun_dir);
	float y=VERTEX.y;
	vec3 offset=horizontal*w*(VERTEX.x+sin(TIME*.046+seed*137.)*.036);
	offset+=up*h*(y+.027*sin(TIME*.081+seed*37.));
	vec2 light=cloudlight(at,TIME);
	VERTEX=offset/vec3(w,h,w);
	float range_fade=smoothstep(w*.31,w*.84,d)*(1.-smoothstep(865.,1545.,d));
	strength=range_fade*COLOR.a*mix(.17,1.,light.y)*(world_storm+.17*world_dusk);
	if(strength<.001){VERTEX=vec3(0.);}
}
void fragment(){
	vec2 v=UV-.5;
	float falloff=1.-smoothstep(.007,.245,dot(v,v));
	vec2 uv=UV*vec2(4.7,1.56)+vec2(TIME*.017,0.)+seed*61.;
	float low=value_noise(uv);
	float mid=value_noise(uv*vec2(1.76,3.8)+vec2(.3*low,.35*low+TIME*.02));
	float haze=.37+.63*smoothstep(.22,.795,.52*low+.48*mid);
	float streak=1.-smoothstep(.033,.204,abs(v.y+.056*(low-.5)));
	vec3 color=mix(vec3(1.,.559,.238),vec3(1.,.81,.49),.78*streak+.22*mid);
	ALBEDO=paint(color);
	ALPHA=strength*haze*falloff*(.54+.49*streak+.13*sunward);
}
