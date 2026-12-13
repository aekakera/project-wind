// Colours are authored as display values on the Compatibility path.
global uniform vec3 world_sun_dir;
global uniform float world_night;
global uniform float world_storm;
global uniform float world_dusk;
global uniform float world_quality;

vec3 air_tint(vec3 color) {
	return OUTPUT_IS_SRGB?color:pow(max(vec3(0.),color),vec3(2.2));
}
float seed_air(vec2 pos){
	vec3 p=fract(pos.xyx*vec3(.1031,.1030,.0973));
	p+=dot(p,p.yzx+33.33);
	return fract((p.x+p.y)*p.z);
}
float wind_noise(vec2 position){
	vec2 i=floor(position);
	vec2 u=fract(position);
	u=u*u*(3.0-2.0*u);
	return mix(mix(seed_air(i),seed_air(i+vec2(1.,0.)),u.x),mix(seed_air(i+vec2(0.,1.)),seed_air(i+1.),u.x),u.y);
}
