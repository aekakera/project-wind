shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_disabled;
#include "res://assets/terrain/clouds.gdshaderinc"
varying vec3 p;
varying vec2 sunlight;
void vertex(){
	p=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	if(COLOR.a>.22 && COLOR.a<.6){
		float wave=sin(p.x*.57+p.z*.7+TIME*.86+VERTEX.y*.93)+.49*cos(TIME*1.15+p.x*.72);
		VERTEX.xz+=vec2(.182,.076)*wave*VERTEX.y;
	}
	sunlight=cloudlight(p,TIME);
}
void fragment(){
	vec3 col=COLOR.rgb;
	float detail=value_noise(p.xz*.87+vec2(.48,1.86)*p.y)*.6+value_noise(p.xy*2.43+p.z*.63)*.4;
	col*=.76+.41*detail;
	float lum=smoothstep(.72,.93,COLOR.a);
	if(p.y<12.1){
		float flake=water_caustic(p,TIME);
		vec3 blue=col*vec3(.39,.91,1.13);
		ALBEDO=paint(blue*.65);
		EMISSION=paint(blue*(.49+.72*flake)+vec3(.019,.094,.113)+lum*vec3(.23,.88,.79));
	}else{
		vec3 moss=mix(vec3(.147,.301,.177),vec3(.247,.411,.203),detail);
		col=mix(col,moss,smoothstep(.58,.8,detail)*.7);
		ALBEDO=paint(col*mix(vec3(.38,.51,.6),vec3(.93),sunlight.x));
	}
	ROUGHNESS=.88;
}
