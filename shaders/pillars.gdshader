shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_disabled;
#include "res://assets/terrain/clouds.gdshaderinc"
#include "res://assets/terrain/gouache.gdshaderinc"
#include "res://assets/terrain/schist.gdshaderinc"
varying vec3 stone;
varying vec2 canopy;
void vertex(){
	stone=VERTEX;
	canopy=cloudlight(VERTEX,TIME);
}
void fragment(){
	vec3 f=normalize(cross(dFdx(VERTEX),dFdy(VERTEX)));
	if(dot(f,VIEW)<0.){f=-f;}
	vec3 n=normalize(mix(NORMAL,f,.34));
	vec3 normal=mat3(INV_VIEW_MATRIX)*n;
	vec3 p=stone+COLOR.r*vec3(3.2,0.,4.7);
	vec2 q=vec2(p.x+.73*p.z,p.y+.07*p.x-.04*p.z);
	vec4 daub=brushwork(q*vec2(.078,.149));
	float warm=smoothstep(.03,.81,dot(normal,world_sun_dir));
	vec3 bump;
	vec2 flake=schist_rock(p*.067,normal,bump);
	float dist=distance(CAMERA_POSITION_WORLD,stone);
	if(dist<120. && world_quality>.5){
		vec3 grit;
		vec2 scratch=schist_rock(p*.473,normal,grit);
		float w=1.-smoothstep(42.,117.,dist);
		bump+=grit*.58*w;
		flake.x+=w*(scratch.x-.49)*.53;
		flake.y*=mix(1.,scratch.y,.66*w);
	}
	float layer=.41*COLOR.r+.34*flake.x+.25*broken_edge(daub);
	vec3 slate=mix(vec3(.095,.175,.273),vec3(.365,.457,.503),smoothstep(.17,.72,layer));
	slate=mix(slate,vec3(.54,.413,.296),warm*.42*COLOR.g);
	float lichen=COLOR.b*.54+.19*normal.y+.31*daub.r+.21*flake.x+.33*COLOR.g;
	float moss=smoothstep(.83,1.08,lichen);
	vec3 dye=mix(slate,mix(vec3(.086,.286,.167),vec3(.46,.606,.24),layer),moss);
	dye=dry_colour(dye,daub,slate*.62,vec3(.752,.652,.44),warm*.67);
	dye=mix(dye,cleavage(dye,flake,warm),.72);
	float water=12.;
	if(abs(stone.x-154.)<27.85 && stone.z>=-159. && stone.z<=-104.){water=84.;}
	if(abs(stone.x+187.)<13.75 && stone.z>=-303. && stone.z<=-264.){water=55.;}
	float wash=1.-smoothstep(.03,.85,stone.y-water+.34*daub.g);
	dye*=mix(vec3(1.),vec3(.566,.749,.829),wash);
	dye*=mix(vec3(.72,.86,1.),vec3(1.),canopy.x);
	dye*=.69+.31*COLOR.a;
	ALBEDO=paint(dye);
	ROUGHNESS=.88;
	NORMAL=normalize(n+mat3(VIEW_MATRIX)*bump*.31);
	EMISSION=paint(vec3(.025,.051,.07))*(1.-world_night);
}
