shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_disabled;
#include "res://assets/terrain/clouds.gdshaderinc"
#include "res://assets/terrain/gouache.gdshaderinc"
varying vec3 site;
varying vec3 seed;
varying float high;
void vertex(){
	high=clamp(VERTEX.y,0.,1.4);
	seed=INSTANCE_CUSTOM.xyz;
	site=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	if(seed.z>.75){
		vec2 wind=world_gust.xz/(1.+length(world_gust.xz));
		float beat=valley_gust(site.xz,TIME);
		vec2 motion=wind*(.13+.14*beat+.056*sin(dot(site.xz,vec2(4.,2.))+TIME*3.1));
		VERTEX.xz+=bend_xz(MODEL_MATRIX,motion)*high*high;
	}
}
void fragment(){
	vec4 ink=brushwork(site.xz*.78+site.y*.11);
	vec3 pigment=mix(vec3(.077,.16,.28),vec3(.225,.335,.396),seed.x);
	float wet=smoothstep(12.02,12.13,site.y);
	if(seed.z>.75){
		pigment=mix(vec3(.089,.371,.305),COLOR.rgb,.73)*(.81+.55*high);
		pigment+=smoothstep(.85,1.16,high)*vec3(.24,.17,.04);
	}else{
		pigment=mix(pigment,vec3(.73,.65,.46),smoothstep(.36,.88,high+.25*ink.b)*(.66+.26*seed.y));
		pigment*=mix(vec3(.44,.77,.94),vec3(1.),wet);
		pigment+=vec3(.088,.315,.32)*(1.-smoothstep(.0,.051,abs(site.y-12.048)));
	}
	pigment=dry_colour(pigment,ink,pigment*.62,vec3(1.,.75,.39),wet*.53);
	ALBEDO=paint(pigment);
	ROUGHNESS=.93;
	EMISSION=paint(pigment)*(.16+.075*high)*(1.-.86*world_night);
	if(seed.z>.75){
		vec3 straw=mix(vec3(.066,.283,.205),vec3(.69,.656,.283),smoothstep(.20,1.30,high));
		EMISSION+=paint(straw)*(.56+.20*high)*(1.-world_night*.84);
	}
}

