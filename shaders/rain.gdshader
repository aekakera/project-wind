shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
global uniform float world_storm;
global uniform vec3 world_gust;
global uniform vec2 wind_travel;
varying float strength;

// A camera-centred window into stationary, repeating world-space rain;
// rotating the camera doesn't rotate the wind or drag streaks with it.
void vertex() {
	vec3 wind=vec3(world_gust.x,-19.0,world_gust.z);
	vec3 origin=INSTANCE_CUSTOM.xyz*28.0 + vec3(wind_travel.x,-19.*TIME,wind_travel.y)*(0.78+INSTANCE_CUSTOM.w*0.47);
	vec3 rel=mod(origin-CAMERA_POSITION_WORLD+14.0,28.0)-14.0;
	float dist=length(rel);
	vec3 tangent=cross(wind,rel);
	vec3 right=tangent/max(length(tangent),0.01);
	vec3 pos=CAMERA_POSITION_WORLD+rel+right*VERTEX.x*0.026+wind*VERTEX.y*(0.018+INSTANCE_CUSTOM.w*0.015);
	POSITION=PROJECTION_MATRIX*VIEW_MATRIX*vec4(pos,1.0);
	strength=(1.0-smoothstep(8.0,14.0,dist))*smoothstep(1.0,3.8,dist)*world_storm;
}
void fragment() {
	ALBEDO=vec3(0.7,0.84,1.0);
	vec2 f=UV-0.5;
	ALPHA=0.30*strength*max(0.0,1.0-4.0*dot(f,f));
}
