shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, depth_test_disabled, shadows_disabled, fog_disabled, blend_mix;
#include "res://shaders/air_common.gdshaderinc"
uniform sampler2D scene_z : hint_depth_texture, filter_nearest, repeat_disable;
uniform sampler3D density_field : filter_linear, repeat_enable;
uniform int steps=12;
uniform vec2 drift_m;
global uniform float world_underwater;
void vertex(){
	POSITION=vec4(VERTEX.xy,1.,1.);
}
// Integrate single scattering only up to the nearest opaque surface.
// Shadow shafts follow the sun through a drifting layer of broken clouds.
void fragment(){
	float z=textureLod(scene_z,SCREEN_UV,0.).x;
	vec3 ndc=vec3(SCREEN_UV*2.-1.,mix(z,z*2.-1.,float(CLIP_SPACE_FAR==-1.)));
	vec4 view=INV_PROJECTION_MATRIX*vec4(ndc,1.);
	vec3 path=mat3(INV_VIEW_MATRIX)*view.xyz/max(.000001,view.w);
	float extent=min(length(path),1020.);
	vec3 dir=normalize(path);
	vec3 sun=normalize(world_sun_dir);
	float phase=pow(max(0.,dot(dir,sun)),6.);
	// Fixed interleaved gradient noise. Remains stable while paused.
	float jitter=.32+.36*fract(52.982*fract(dot(FRAGCOORD.xy,vec2(.06711056,.00583715))));
	float stride=extent/float(steps);
	vec3 walk=CAMERA_POSITION_WORLD+dir*stride*jitter;
	float fog=0.;
	float shaft=0.;
	for(int i=0;i<steps;i++){
		float low=exp(-max(0.,walk.y-16.)*.017);
		vec3 coord=vec3((walk.xz-drift_m)*.0012,walk.y*.004);
		float billow=textureLod(density_field,coord,0.).r;
		float pocket=smoothstep(.34,.69,billow);
		float density=.10+low*(.20+1.6*pocket)+.24*pocket;
		vec2 project=walk.xz+sun.xz*((575.-walk.y)/max(.22,sun.y))-drift_m*1.65;
		float gap=textureLod(density_field,vec3(project*.00038,.31),0.).r;
		float slit=1.-smoothstep(.328,.443,gap);
		float ribbons=textureLod(density_field,vec3(project*.0035,.28),0.).r;
		slit*=.28+1.24*smoothstep(.44,.55,ribbons);
		shaft+=density*slit;
		fog+=density;
		walk+=stride*dir;
	}
	float wet=world_storm;
	float light=shaft*stride*(.00057+.0024*phase)*(1.-.85*wet)*(1.-.85*world_night);
	// All points on a light ray share one coordinate on the sun plane.
	// This keeps even fine light shafts continuous through the vapour.
	vec3 side=normalize(cross(sun,vec3(0.,1.,0.)));
	vec3 up=cross(side,sun);
	vec3 sample_p=CAMERA_POSITION_WORLD+dir*min(extent*.68,424.)-vec3(drift_m.x,0.,drift_m.y);
	vec2 slit_uv=vec2(dot(sample_p,side),dot(sample_p,up));
	float bars=textureLod(density_field,vec3(slit_uv*vec2(.0046,.002),.13),0.).r;
	float thin=textureLod(density_field,vec3(slit_uv*vec2(.018,.004),.28),0.).r;
	float curtain=smoothstep(.546,.675,.72*bars+.28*thin);
	light+=curtain*(.033+.21*phase)*smoothstep(42.,361.,extent)*(1.-wet)*(1.-world_night);
	float air=fog*stride*(.00015+.00037*wet+.00012*world_dusk);
	vec3 cool=mix(vec3(.18,.53,.73),vec3(.13,.25,.49),wet);
	cool=mix(cool,vec3(.24,.32,.49),world_night);
	cool=mix(cool,vec3(.80,.59,.48),world_dusk*.6);
	vec3 warm=mix(vec3(1.,.829,.486),vec3(1.,.566,.266),world_dusk);
	float total=light+air;
	ALBEDO=air_tint((air*cool+light*warm)/max(.00001,total));
	ALPHA=(1.-exp(-total))*(1.-world_underwater)*smoothstep(5.,40.,extent);
}
