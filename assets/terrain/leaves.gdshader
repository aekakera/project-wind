shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_disabled;
#include "res://assets/terrain/clouds.gdshaderinc"
#include "res://assets/terrain/gouache.gdshaderinc"
uniform float breeze = .2;
uniform float meadow = .0;
varying vec2 sunlight;
varying vec3 site;
varying float local_y;
void vertex(){
	vec3 p = (MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	site=p;
	local_y=VERTEX.y;
	if(breeze>.001){
		float pulse=valley_gust(p.xz,TIME);
		float wave=sin(dot(p.xz,vec2(.51,.28))-3.17*TIME);
		vec2 sway=breeze_load(pulse,wave);
		float h=max(.0,VERTEX.y)*length(MODEL_MATRIX[1].xyz);
		vec2 bend=breeze*h*mix(.023,.24,meadow)*sway;
		VERTEX.xz+=bend_xz(MODEL_MATRIX,bend);
		site=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	}
	if(meadow>.5){
		float shrink=1.-smoothstep(80.,143.,distance(CAMERA_POSITION_WORLD,p));
		VERTEX*=shrink;
	}
	sunlight=cloudlight(p,TIME);
}
void fragment(){
	vec3 pigment=COLOR.rgb;
	vec4 dabs=brushwork((site.xz+site.y*vec2(.42,.79))*vec2(.118,.182));
	vec4 scuffs=brushwork((site.xz+site.y*vec2(-.49,.73))*vec2(.713,1.14));
	vec3 facing=normalize((INV_VIEW_MATRIX*vec4(NORMAL,.0)).xyz);
	float lamp=smoothstep(-.23,.84,dot(facing,world_sun_dir));
	if(breeze<.001 && meadow<.5 && world_quality>.5){
		// Silver veins, layers of oxidised shale and lichen on the upper lip.
		float footprint=length(fwidth(site));
		float sharp=1.-smoothstep(.034,.32,footprint);
		vec2 uv=site.xz*vec2(.73,.88)+site.y*vec2(-.29,.89);
		float light=value_noise(uv*1.41);
		float cut=value_noise(vec2(.95*site.x-.87*site.z,site.y*4.12)+uv*.18+.59*light);
		float mineral=value_noise(uv*3.76+.74*cut);
		float fleck=mix(.5,value_noise(uv*11.37+.69*mineral),sharp);
		float lime=1.-smoothstep(.012,.065,abs(.6*cut+.4*mineral-.427));
		float cavities=1.-smoothstep(.005,.062,abs(.655*light+.345*cut-.58));
		float shelf=clamp((INV_VIEW_MATRIX*vec4(NORMAL,0.)).y,0.,1.);
		float moss=smoothstep(.555,.756,.48*light+.24*mineral+.28*fleck);
		float edge=smoothstep(.744,.99,.47*mineral+.53*fleck);
		float stain=clamp(.45*light+.18*cut+.24*mineral+.13*fleck,.0,1.);
		pigment=mix(pigment,mix(vec3(.169,.243,.279),vec3(.556,.606,.622),stain),.39);
		pigment*=.864+.34*stain+sharp*(.097*lime-.134*cavities+.164*(fleck-.5));
		float split=smoothstep(.552,.706,.43*cut+.32*fleck+.25*light);
		pigment+=vec3(.132,.157,.149)*split;
		pigment=mix(pigment,vec3(.33,.397,.199),moss*shelf*.878);
		pigment+=edge*sharp*vec3(.067,.064,.036);
		pigment*=.74+.26*smoothstep(-.05,.72,local_y);
	}
	if(meadow<.5){
		pigment=mix(vec3(.081,.17,.31),pigment,.47+.53*lamp);
		pigment=dry_colour(pigment,dabs,vec3(.064,.151,.277),vec3(.938,.73,.318),lamp);
		pigment=dry_colour(pigment,scuffs,vec3(.092,.183,.291),vec3(.849,.741,.56),lamp*.64);
	}else{
		pigment=dry_colour(pigment,scuffs,vec3(.095,.297,.221),vec3(.97,.855,.289),lamp);
	}
	vec3 c=pigment*mix(vec3(.352,.638,.923),vec3(1.),sunlight.x);
	c=mix(c,c*vec3(.69,.78,.9)+sunlight.y*vec3(.32,.23,.11),world_storm);
	if(meadow>.5){
		NORMAL=normalize(mix(NORMAL,(VIEW_MATRIX*vec4(0.,1.,0.,0.)).xyz,.96));
		float tips=smoothstep(.0,.37,local_y);
		c=mix(c,COLOR.rgb,.107+.113*tips);
		c*=mix(vec3(.526,.639,.687),vec3(.916,.872,.834),tips);
	}
	ALBEDO=paint(c);
	ROUGHNESS=.88;
}
