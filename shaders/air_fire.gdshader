shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never, shadows_disabled, fog_disabled;
#include "res://shaders/air_common.gdshaderinc"
varying vec2 fire_uv;
varying float flicker;
void vertex(){
	vec3 base=MODEL_MATRIX[3].xyz;
	float phase=seed_air(base.xz)*42.;
	float t=TIME*3.1+phase;
	float y=VERTEX.y+.5;
	fire_uv=vec2(VERTEX.x,y);
	flicker=.70+.14*sin(t)+.16*cos(t*2.43);
	VERTEX.y=y*(.82+.21*flicker);
	VERTEX.xz=INV_VIEW_MATRIX[0].xz*(VERTEX.x+.12*y*y*sin(t+2.7*y));
}
void fragment(){
	float y=fire_uv.y;
	vec2 p=vec2(fire_uv.x*8.6,y*2.7-TIME*3.5);
	float curl=wind_noise(p+vec2(flicker*.44,0.));
	float tongues=wind_noise(p*1.94+vec2(curl,.43*TIME));
	float edge=max(0.,1.-y*.85-y*y*.15);
	float side=1.-smoothstep(.03,.46,abs(fire_uv.x)/max(.02,edge+.12*(tongues-.5)));
	float heat=side*smoothstep(.0,.13,y)*(1.-smoothstep(.29,.83,y+.34*(1.-curl)));
	ALBEDO=air_tint(mix(vec3(.99,.16,.015),vec3(1.,.85,.35),pow(heat,2.)));
	ALPHA=heat*flicker*(.57+.43*tongues)*(.94-.45*world_storm);
}
