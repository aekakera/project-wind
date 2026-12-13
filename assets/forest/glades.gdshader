shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_disabled;
#include "res://assets/terrain/clouds.gdshaderinc"
varying float growth;
varying float recede;
varying vec2 canopy;
void vertex(){
	vec3 anchor=MODEL_MATRIX[3].xyz;
	float d=distance(CAMERA_POSITION_WORLD,anchor);
	float size=(1.-smoothstep(66.,109.,d))*smoothstep(.59,1.71,d)*world_quality;
	growth=clamp(VERTEX.y,.0,1.05);
	recede=smoothstep(23.,99.,d);
	canopy=vec2(0.);
	if(size>.001){
		float gust=valley_gust(anchor.xz,TIME);
		float wave=sin(dot(anchor.xz,vec2(.418,-.37))+COLOR.a*4.37-3.63*TIME);
		vec3 rel=anchor-world_bird_pos;
		float wake=(1.-smoothstep(.29,2.44,length(rel)))*length(world_bird_dir);
		vec2 side=rel.xz/max(.39,length(rel.xz));
		vec2 tilt=breeze_load(gust,wave)*(.214+.128*COLOR.a)+wake*.34*side;
		VERTEX.xz+=bend_xz(MODEL_MATRIX,tilt)*growth*growth;
		VERTEX.y-=(.15*wake+.39*dot(tilt,tilt))*growth*growth;
		canopy=cloudlight(anchor,TIME);
	}
	VERTEX*=size;
}
void fragment(){
	vec3 sky=(VIEW_MATRIX*vec4(.0,1.,.0,.0)).xyz;
	NORMAL=normalize(mix(NORMAL,sky,.81));
	float tip=smoothstep(.02,.53,growth);
	vec3 root=vec3(.033,.171,.201);
	vec3 tender=mix(vec3(.095,.377,.263),vec3(.716,.783,.235),COLOR.a);
	vec3 leaf=mix(root,tender,tip)*(.61+.51*UV.y);
	if(UV.x>.14 && UV.x<.24){
		leaf=mix(leaf,vec3(.069,.48,.31),.29*tip);
	}
	if(UV.x>.7){
		vec3 bloom=COLOR.rgb*(.43+.638*UV.y);
		if(UV.x>.98){bloom=mix(bloom,vec3(1.,.837,.426),.67);}
		leaf=mix(bloom,tender,recede*.53);
	}
	leaf*=mix(vec3(.44,.669,.943),vec3(1.,1.,.96),canopy.x);
	leaf=mix(leaf,leaf*vec3(.65,.756,.931)+canopy.y*vec3(.271,.16,.046),world_storm);
	ALBEDO=paint(leaf);
	ROUGHNESS=.93;
	EMISSION=paint(leaf)*(.037+.112*world_dusk)*step(.76,UV.x)*(1.-.84*world_night);
}
