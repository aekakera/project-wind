shader_type spatial;
render_mode cull_disabled,unshaded,blend_mix,depth_draw_never,shadows_disabled,fog_disabled;
#include "res://shaders/air_common.gdshaderinc"
varying vec3 key;
global uniform vec2 wind_travel;
void vertex(){
	vec3 p=MODEL_MATRIX[3].xyz;
	float w=length(MODEL_MATRIX[0].xyz);
	float h=length(MODEL_MATRIX[1].xyz);
	float k=seed_air(p.xz);
	vec3 rel=CAMERA_POSITION_WORLD-p;
	float r=length(rel);
	vec3 along=normalize(INV_VIEW_MATRIX[0].xyz);
	vec3 up=normalize(mix(vec3(0.,1.,0.),INV_VIEW_MATRIX[1].xyz,.68));
	vec3 off=along*w*(VERTEX.x+.078*sin(TIME*.058+19.*k))+up*h*VERTEX.y;
	VERTEX=off/vec3(w,h,w);
	float light=max(0.,dot(-normalize(rel),world_sun_dir));
	key=vec3(k,light,smoothstep(.26,.86,r/w)*(1.-smoothstep(394.,835.,r))*COLOR.a);
	if(key.z<.002){VERTEX=vec3(0.);}
}
void fragment(){
	vec2 v=UV-.5;
	vec2 q=UV*vec2(4.,2.8)+key.x*89.-wind_travel*.0029;
	float billow=wind_noise(q);
	float fold=wind_noise(q*2.56+billow*.87);
	float chalk=wind_noise(q*vec2(6.7,14.4)+fold);
	float shape=1.-4.*dot(v,v)+(.53*billow+.28*fold+.19*chalk-.58)*.84;
	float form=smoothstep(.21,.56,shape);
	float stroke=smoothstep(.31,.38,shape)*(1.-smoothstep(.41,.5,shape));
	float lit=smoothstep(.07,.53,.42-.82*v.y+.41*(fold-.5)+.37*(billow-.5));
	vec3 blue=mix(vec3(.094,.298,.567),vec3(.397,.83,.88),lit);
	vec3 foam=mix(blue,vec3(1.,.916,.705),smoothstep(.66,.93,lit)*(.32+.48*key.y));
	foam+=stroke*vec3(.44,.232,.119)*key.y;
	foam=mix(foam,foam*vec3(.39,.46,.69),max(world_storm,world_night));
	ALBEDO=air_tint(foam);
	ALPHA=key.z*(.67*form+.22*stroke)*smoothstep(.01,.21,1.-4.*dot(v,v));
}
