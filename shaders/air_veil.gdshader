shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never, shadows_disabled, fog_disabled;
#include "res://shaders/air_common.gdshaderinc"
varying float amount;
varying float phase;
varying float cascade;
void vertex() {
	vec3 at=MODEL_MATRIX[3].xyz;
	float d=distance(CAMERA_POSITION_WORLD,at);
	float w=length(MODEL_MATRIX[0].xyz);
	float h=length(MODEL_MATRIX[1].xyz);
	// Both #d4f8ff contact spray AND #d1ecf5 drift belong to the falls.
	// The latter quantizes to 209/255, just below the old threshold.
	cascade=step(.78,COLOR.r);
	phase=seed_air(at.xz);
	// A planar layer leans towards the eye at altitude, preserving width.
	vec3 right=normalize(INV_VIEW_MATRIX[0].xyz);
	vec3 high=normalize(mix(vec3(0.,1.,0.),INV_VIEW_MATRIX[1].xyz,0.30));
	vec3 offset=right*(w*VERTEX.x)+high*(h*VERTEX.y);
	offset.x+=sin(phase*43.+TIME*.18)*w*.043;
	offset.y+=sin(phase*73.+TIME*.23)*h*.036;
	VERTEX=offset/vec3(w,h,w);
	float near_fade=smoothstep(h*.42,h*1.6+1.,d);
	float far_fade=1.-smoothstep(480.,970.,d);
	amount=COLOR.a*near_fade*far_fade*mix(.89+world_dusk*.54+world_storm*.49,.244,cascade);
	if(amount<.001){VERTEX=vec3(0.);}
}
void fragment() {
	vec2 u=UV-0.5;
	vec2 advect=vec2(-TIME*.078,TIME*(.046+.155*cascade));
	vec2 p=u*vec2(4.35,2.4)+advect+phase*81.;
	float n=wind_noise(p);
	float n2=wind_noise(p*2.35+advect*-.46+n*.56);
	float foam=.36+.64*mix(n,n2,.44);
	// Break up the top of each plume without exposing its quad corners.
	vec2 w=u*mix(vec2(1.),vec2(1.07-.14*(n-.5),1.125-.24*(n2-.5)),cascade);
	float margin=clamp(1.0-dot(w,w)*4.0,0.,1.);
	vec3 tint=mix(COLOR.rgb,vec3(.94,.70,.47),world_dusk*.55);
	tint=mix(tint,vec3(.31,.44,.69),world_storm*.86);
	tint=mix(tint,vec3(.21,.32,.54),world_night);
	ALBEDO=air_tint(tint);
	ALPHA=amount*margin*margin*foam*foam;
}
