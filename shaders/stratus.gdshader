shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never, shadows_disabled, fog_disabled;
#include "res://shaders/air_common.gdshaderinc"
// Independent wisps suspended in world space. Keep the centre of the frame
// clear for close turns by dissolving a wisp before entering its bounds.
varying float seed;
varying float visibility;
varying float side_glow;
varying float sunward;
varying float from_above;
void vertex(){
	vec3 p=MODEL_MATRIX[3].xyz;
	float w=length(MODEL_MATRIX[0].xyz);
	float h=length(MODEL_MATRIX[1].xyz);
	seed=seed_air(p.xz);
	vec3 to_eye=CAMERA_POSITION_WORLD-p;
	float d=max(0.01,length(to_eye));
	vec3 view=to_eye/d;
	visibility=COLOR.a*smoothstep(w*.49,w*1.35,d)*(1.-smoothstep(1270.,1910.,d));
	vec3 horizontal=INV_VIEW_MATRIX[0].xyz;
	vec3 up=normalize(mix(vec3(0.,1.,0.),INV_VIEW_MATRIX[1].xyz,.57));
	vec3 world_offset=(VERTEX.x*w+sin(seed*211.+TIME*.031)*w*.095)*horizontal;
	world_offset+=up*VERTEX.y*h*(1.+abs(view.y)*.86);
	sunward=dot(-view,world_sun_dir);
	side_glow=dot(horizontal,world_sun_dir);
	from_above=view.y;
	VERTEX=world_offset/vec3(w,h,w);
	if(visibility<.002){VERTEX=vec3(0.);}
}
void fragment(){
	vec2 v=UV-.5;
	float cushion=1.-smoothstep(.085,.25,dot(v,v));
	vec2 uv=UV*vec2(4.1,2.52)+seed*53.7+vec2(TIME*.019,TIME*.001);
	float low=wind_noise(uv);
	float mid=wind_noise(uv*2.15+vec2(low,TIME*.012));
	float fine=wind_noise(uv*5.25+mid*.48);
	float n=low*.54+mid*.32+fine*.14;
	float body=smoothstep(.32,.68,n+cushion*.15);
	float glow=clamp(.48-v.y*.57+side_glow*v.x*.62+.19*from_above-.18*body+mid*.24,0.,1.);
	vec3 bottom=mix(vec3(.50,.694,.776),vec3(.445,.387,.52),world_dusk);
	vec3 top=mix(vec3(.996,1.,1.),vec3(1.,.809,.61),world_dusk);
	bottom=mix(bottom,vec3(.112,.18,.31),world_storm);
	top=mix(top,vec3(.463,.55,.72),world_storm);
	bottom=mix(bottom,vec3(.073,.123,.23),world_night);
	top=mix(top,vec3(.36,.51,.73),world_night);
	vec3 silver=top*pow(max(0.,sunward),5.)*.18*(1.-body*.45);
	float crest=smoothstep(.23,.71,body)*(1.-smoothstep(.68,.94,body))*(1.-smoothstep(-.23,.14,v.y));
	ALBEDO=air_tint(mix(bottom,top,glow)+silver+top*crest*.127);
	ALPHA=min(.48,visibility*cushion*body*(.57+world_dusk*.13+world_storm*.71));
}
