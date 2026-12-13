shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never, shadows_disabled, fog_disabled;
#include "res://shaders/air_common.gdshaderinc"
varying float reach;
void vertex(){
	vec3 p=MODEL_MATRIX[3].xyz;
	float d=distance(CAMERA_POSITION_WORLD,p);
	float seed=seed_air(p.xz);
	// Spherical billboard. The surface depth test hides the halo behind rock.
	VERTEX=mat3(INV_VIEW_MATRIX)*VERTEX;
	float gain=.19+.66*world_storm+.80*world_night+.45*world_dusk;
	float scale=length(MODEL_MATRIX[0].xyz);
	float fade=smoothstep(scale*.04,scale*.34,d)*(1.-smoothstep(680.,1120.,d));
	reach=COLOR.a*fade*gain*(.88+.12*sin(TIME*1.29+seed*71.));
	if(reach<.001){VERTEX=vec3(0.);}
}
void fragment(){
	vec2 p=UV*2.-1.;
	float r2=dot(p,p);
	float glow=.73*exp(-r2*6.3)+.27*exp(-r2*34.);
	ALBEDO=air_tint(COLOR.rgb);
	ALPHA=glow*reach*(1.-smoothstep(.72,1.,r2));
}
