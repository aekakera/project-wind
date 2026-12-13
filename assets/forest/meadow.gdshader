shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_disabled;
#include "res://assets/terrain/clouds.gdshaderinc"
varying vec2 canopy_light;
varying float growth;
varying float breeze;
varying float brightness;
varying float recede;
void vertex(){
	vec3 anchor=MODEL_MATRIX[3].xyz;
	float d=distance(CAMERA_POSITION_WORLD,anchor);
	recede=smoothstep(14.,95.,d);
	float size=(1.-smoothstep(91.,161.,d))*smoothstep(.19,1.,d)*world_quality;
	growth=clamp(VERTEX.y/.73,.0,1.);
	brightness=COLOR.a;
	breeze=0.;
	canopy_light=vec2(0.);
	if(size>.001){
		breeze=valley_gust(anchor.xz,TIME);
		float tremor=sin(dot(anchor.xz,vec2(.42,.215))+COLOR.a*5.73-3.98*TIME);
		vec2 gust=breeze_load(breeze,tremor);
		// Near the ground the slipstream folds stalks outwards. No emitter
		// follows the camera and a perched bird produces no sustained wake.
		vec3 rel=anchor-world_bird_pos;
		float wake=(1.-smoothstep(.36,2.54,length(rel)))*length(world_bird_dir);
		vec2 side=rel.xz/max(.39,length(rel.xz));
		vec2 bend=gust*.307+side*wake*.377;
		VERTEX.xz+=bend_xz(MODEL_MATRIX,bend)*growth*growth;
		VERTEX.y-=(wake*.157+dot(bend,bend)*.42)*growth*growth;
		canopy_light=cloudlight(anchor,TIME);
	}
	VERTEX*=size;
}
void fragment(){
	NORMAL=normalize((VIEW_MATRIX*vec4(.0,1.,.0,.0)).xyz);
	float top=smoothstep(.193,.85,growth);
	float leaf=UV.y;
	float warmth=.64*brightness+.27*leaf+.14*breeze;
	vec3 root=vec3(.146,.273,.167);
	vec3 end=mix(vec3(.274,.458,.269),vec3(.689,.661,.355),warmth);
	vec3 dye=mix(root,end,smoothstep(.096,.706,growth))*(.625+.48*leaf);
	if(UV.x>.24){dye=mix(dye,COLOR.rgb,.321*growth);}
	if(UV.x>.64){dye=mix(COLOR.rgb*(.598+.43*leaf),end,recede*.77);}
	// Beyond individual petal resolution, the patches become softer grasses.
	dye=mix(dye,mix(end,vec3(.392,.534,.28),.49),recede*.58);
	dye*=mix(vec3(.516,.624,.76),vec3(1.,.988,.95),canopy_light.x);
	dye=mix(dye,dye*vec3(.63,.744,.871)+canopy_light.y*vec3(.291,.181,.067),world_storm);
	ALBEDO=paint(dye);
	ROUGHNESS=.88;
	EMISSION=paint(dye)*top*(.038+.072*world_dusk)*(1.-.94*world_night);
}
