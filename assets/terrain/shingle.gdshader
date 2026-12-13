shader_type spatial;
render_mode cull_disabled, diffuse_lambert;
#include "res://assets/terrain/clouds.gdshaderinc"
varying vec3 site;
varying vec2 incoming;
varying float blade;

void vertex(){
	vec3 center=MODEL_MATRIX[3].xyz;
	blade=clamp(VERTEX.y,.0,1.34);
	incoming=cloudlight(center,TIME);
	vec3 ws=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	if(COLOR.a>.5){
		float side=sin(dot(ws.xz,vec2(1.7,-.34))+1.94*TIME);
		side+=.38*sin(dot(ws.xz,vec2(.45,2.4))+3.1*TIME);
		VERTEX.xz+=vec2(.116,.059)*side*blade*blade*(1.+.45*world_storm);
	}
	// A slight refractive displacement only below the water line;
	// exposed stones remain fixed. Fade it out while submerged.
	if(ws.y<12. && CAMERA_POSITION_WORLD.y>12.){
		float ray=smoothstep(.0,.18,12.-ws.y)*smoothstep(12.,12.32,CAMERA_POSITION_WORLD.y);
		float phase=dot(ws.xz,vec2(2.16,-4.73))+.71*ws.y;
		VERTEX.xz+=ray*vec2(.129*sin(phase+TIME*1.93),.084*cos(phase*1.93-TIME*.81));
	}
	site=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
}

void fragment(){
	vec3 hue=COLOR.rgb;
	float direct=incoming.x;
	float wet=1.-smoothstep(11.98,12.113,site.y);
	float vein=value_noise(site.xz*4.83+site.y*.27);
	if(COLOR.a<.5){
		float salt=value_noise(site.xz*vec2(13.14,17.92)+vein*.69);
		float layer=abs(sin(site.x*3.86+site.z*2.7+site.y*27.1+vein*1.72));
		float seam=(1.-smoothstep(.013,.16,layer))*smoothstep(.18,.79,salt);
		hue*=.79+.23*vein+.21*salt;
		hue=mix(hue,vec3(.692,.743,.706),.41*seam);
		hue*=mix(vec3(1.),vec3(.617,.724,.782),wet);
		ROUGHNESS=mix(.72,.384,wet);
		SPECULAR=.32;
	}else{
		vec3 up=(VIEW_MATRIX*vec4(0.,1.,0.,0.)).xyz;
		NORMAL=normalize(mix(NORMAL,up,.69));
		hue*=.81+.21*blade+.14*vein;
		hue+=vec3(.093,.074,.018)*blade*direct;
		ROUGHNESS=.88;
		SPECULAR=.15;
	}
	hue*=mix(vec3(.576,.655,.724),vec3(.98,1.,.945),direct);
	hue=mix(hue,hue*vec3(.69,.78,.894)+.083*incoming.y,world_storm);
	// Looking through the shallows, attenuate the silhouette of the
	// embedded base by the actual ray length through water. Seen from
	// below water no extra layer of silt is needed.
	vec3 eye=CAMERA_POSITION_WORLD-site;
	float path=max(.0,12.-site.y)*length(eye)/max(.013,abs(eye.y));
	float buried=smoothstep(.006,.21,path)*smoothstep(11.98,12.16,CAMERA_POSITION_WORLD.y);
	float lime=.836+.274*vein;
	vec3 silt=vec3(.572,.517,.379)*lime;
	silt*=mix(vec3(.536,.59,.731),vec3(1.,1.,.98),direct);
	hue=mix(hue,silt,.969*buried);
	vec3 bed_normal=(VIEW_MATRIX*vec4(.0,1.,.0,.0)).xyz;
	NORMAL=normalize(mix(NORMAL,bed_normal,.989*buried));
	ALBEDO=paint(hue);
	EMISSION=paint(hue*mix(.061,.193,wet))*(1.-.72*world_night);
	if(buried>.0){
		float light_trace=water_caustic(site,TIME);
		EMISSION+=paint((vec3(.107,.146,.119)+vec3(.146,.218,.193)*light_trace)*buried)*direct;
	}
}
