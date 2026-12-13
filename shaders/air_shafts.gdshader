shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never, shadows_disabled, fog_disabled;
#include "res://shaders/air_common.gdshaderinc"
varying float reach;
varying float seed;
varying vec2 beam_uv;
void vertex() {
	// Each cone is rooted on a clearing. Its upper tip follows the sun.
	// Stretch along the ray rather than rotating a billboard in screen space.
	vec3 at=MODEL_MATRIX[3].xyz;
	vec3 ray=normalize(world_sun_dir);
	vec3 eye=CAMERA_POSITION_WORLD-at;
	float d=max(length(eye),.01);
	float w=length(MODEL_MATRIX[0].xyz);
	float h=length(MODEL_MATRIX[1].xyz);
	vec3 crossed=cross(ray,eye/d);
	float side=length(crossed);
	vec3 across=crossed/max(side,.0005);
	float y=VERTEX.y+.5;
	beam_uv=vec2(VERTEX.x,y);
	seed=seed_air(at.xz);
	float len=h/mix(.39,.91,ray.y);
	vec3 offset=ray*(y*len)+across*w*(1.12-.63*y)*VERTEX.x;
	VERTEX=offset/vec3(w,h,w);
	float altitude=smoothstep(.04,.31,ray.y);
	float falloff=(1.-smoothstep(135.,335.,d))*smoothstep(2.,11.,d);
	reach=COLOR.a*falloff*smoothstep(.015,.42,side)*mix(.66,1.,altitude);
	if(reach<.001){VERTEX=vec3(0.);}
}
void fragment() {
	vec2 p=beam_uv;
	float width=max(0.,1.-4.*p.x*p.x);
	float taper=smoothstep(0.,.26,p.y)*(1.-smoothstep(.48,1.,p.y));
	float gap=wind_noise(vec2(5.3*p.x+42.7*seed+TIME*.094,p.y*.53+TIME*.048));
	float wisps=wind_noise(vec2(33.7*p.x+14.8*seed-TIME*.12,p.y*.29+TIME*.053));
	float rays=(.36+.64*smoothstep(.18,.83,gap))*(.7+.3*wisps);
	vec3 tint=mix(COLOR.rgb,vec3(1.,.616,.24),world_dusk*.85);
	tint=mix(tint,vec3(.34,.55,.98),world_night);
	ALBEDO=air_tint(tint);
	ALPHA=width*width*taper*rays*reach*(1.-.94*world_storm)*(1.-.52*world_night);
}
