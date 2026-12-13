shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_disabled;
#include "res://assets/terrain/clouds.gdshaderinc"
#include "res://assets/terrain/gouache.gdshaderinc"
varying vec3 ws;
varying vec2 sun_cover;
varying float local_height;
void vertex(){
	vec3 anchor=MODEL_MATRIX[3].xyz;
	float kind=COLOR.a;
	float limit=kind<.2?760.:(kind<.55?515.:317.);
	float fade=1.-smoothstep(.72*limit,limit,distance(CAMERA_POSITION_WORLD,anchor));
	vec3 point=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	local_height=clamp(VERTEX.y,.0,1.);
	if(kind>.2){
		float gust=valley_gust(point.xz,TIME);
		float tremor=cos(point.x*1.334+point.z*.581-TIME*3.13)*.235;
		vec2 bend=breeze_load(gust,tremor*4.);
		float flex=length(MODEL_MATRIX[1].xyz)*local_height*local_height*(kind<.55?.091:.24);
		VERTEX.xz+=bend_xz(MODEL_MATRIX,bend*flex);
	}
	VERTEX*=fade;
	ws=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	sun_cover=cloudlight(anchor,TIME);
}
void fragment(){
	vec3 to_bird=world_bird_pos-CAMERA_POSITION_WORLD;
	float reach=dot(to_bird,to_bird);
	vec3 rel=ws-CAMERA_POSITION_WORLD;
	if(reach<196. && dot(rel,rel)<reach+4.){
		float t=clamp(dot(rel,to_bird)/max(.001,reach),0.,1.);
		float gap=length(rel-to_bird*t);
		float edge=smoothstep(.103+t*.54,.266+t*.54,gap);
		if(edge<hash21(floor(ws.xz*113.+ws.y*74.))+.00001){discard;}
	}
	float kind=COLOR.a;
	float grove=sun_cover.x;
	vec3 hue=COLOR.rgb;
	float mottle=value_noise(ws.xz*vec2(1.7,1.3)+ws.y*vec2(.79,2.1));
	if(kind<.2){
		// Silver shale on steep scarps, warm moss along the rim.
		float tip=clamp((INV_VIEW_MATRIX*vec4(NORMAL,0.)).y,0.,1.);
		hue*=.85+.246*mottle;
		hue=mix(hue,vec3(.39,.483,.248),tip*step(.54,mottle)*.49);
	}else{
		vec3 up=(VIEW_MATRIX*vec4(0.,1.,0.,0.)).xyz;
		NORMAL=normalize(mix(NORMAL,up,kind<.55?.36:.78));
		hue*=.77+.25*local_height+.194*mottle;
		hue+=vec3(.055,.062,.007)*local_height*grove;
	}
	vec4 brush=brushwork((ws.xz+vec2(.47,.86)*ws.y)*vec2(.262,.405));
	vec3 axis=normalize((INV_VIEW_MATRIX*vec4(NORMAL,.0)).xyz);
	float sun=smoothstep(-.31,.86,dot(world_sun_dir,axis));
	hue=dry_colour(hue,brush,vec3(.047,.154,.257),vec3(.848,.685,.293),sun);
	if(kind>.45 && kind<.54){
		float garden=value_noise(MODEL_MATRIX[3].xz*.026);
		vec3 petals=mix(vec3(.827,.337,.307),vec3(.987,.768,.329),smoothstep(.51,.68,garden));
		petals=mix(petals,vec3(.889,.932,.821),smoothstep(.71,.81,garden));
		hue=mix(vec3(.421,.626,.219),petals,smoothstep(.372,.48,garden));
		hue*=.86+.25*mottle;
	}
	hue*=mix(vec3(.414,.65,.945),vec3(.986,1.,.945),grove);
	hue=mix(hue,hue*vec3(.65,.73,.886)+sun_cover.y*vec3(.231,.159,.094),world_storm);
	ALBEDO=paint(hue);
	ROUGHNESS=.93;
	EMISSION=paint(vec3(.58,.42,.27))*world_storm*sun_cover.y*.18;
}
