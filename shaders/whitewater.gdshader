shader_type spatial;
render_mode cull_disabled,unshaded,blend_mix,depth_draw_never,shadows_disabled;
#include "res://assets/terrain/clouds.gdshaderinc"
varying vec3 site;
void vertex(){
	site=VERTEX;
	float gust=sin(TIME*2.36+VERTEX.y*.166+UV.x*2.1);
	VERTEX.xz+=world_gust.xz*.052*gust*COLOR.b;
	VERTEX.y+=sin(7.6*TIME-UV.y*5.1+UV.x*9.)*.049;
}
void fragment(){
	vec2 q=vec2(UV.x*18.,(UV.y-TIME)*1.16);
	float jet=value_noise(q);
	float ribbon=value_noise(q*vec2(2.48,1.84)+jet);
	float grain=value_noise(q*vec2(3.2,6.1)+ribbon);
	float mist=value_noise(vec2(site.x*.9+site.z*.73,site.y*.49+TIME*4.68));
	float droplets=value_noise(q*vec2(4.6,9.3)+vec2(.52*mist,.44*jet));
	float body=.33*jet+.27*ribbon+.2*grain+.2*droplets;
	float cap=smoothstep(.36,.76,body+.19*COLOR.g+.085*COLOR.b);
	float froth=smoothstep(.58,.8,body+.25*COLOR.g);
	float edge=smoothstep(.0,.17,min(UV.x,1.-UV.x)+.162*(ribbon-.54)+.08*(mist-.5));
	float drop=smoothstep(.0,.066,COLOR.r)*(1.-smoothstep(.85,1.,COLOR.r));
	vec3 hue=mix(vec3(.032,.301,.435),vec3(.113,.769,.88),ribbon);
	hue=mix(hue,vec3(.837,.946,.965),cap);
	hue=mix(hue,vec3(1.,.945,.816),froth);
	hue*=.762+.194*cloudlight(site,TIME).x+.084*mist;
	hue+=vec3(.086,.112,.144)*mist*COLOR.b;
	hue*=1.-.49*world_storm-.61*world_night;
	ALBEDO=paint(hue);
	ALPHA=edge*drop*(.44+.51*smoothstep(.29,.64,body+.21*(mist-.49)));
}
