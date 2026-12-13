global uniform float world_storm;
global uniform float world_night;
global uniform float world_dusk;
global uniform vec3 world_bird_pos;
global uniform vec3 world_bird_dir;
global uniform vec3 world_gust;
float hash21(vec2 a) {
	vec3 b = fract(a.xyx*vec3(.1031,.1030,.0973));
	b += dot(b, b.yzx+33.33);
	return fract((b.x+b.y)*b.z);
}
float value_noise(vec2 q){
	vec2 i=floor(q), f=fract(q);
	f=f*f*(3.-2.*f);
	return mix(mix(hash21(i),hash21(i+vec2(1.,0.)),f.x),mix(hash21(i+vec2(0.,1.)),hash21(i+vec2(1.)),f.x),f.y);
}
// Long moving shadows connect the upper mesas and valley floor.
vec2 cloudlight(vec3 p,float time){
	// All materials sample the same moving weather front. The golden gap
	// belongs to a bend in the ravine, not to the moving camera.
	vec2 q=(p.xz+vec2(.48,.39)*p.y+vec2(1.8,-.52)*time)/268.+vec2(2.16,-.71);
	float a=value_noise(q)+.36*value_noise(q*2.17)-.68;
	float sunny=smoothstep(-.19,.12,a);
	sunny=max(sunny,.82*(1.-smoothstep(20.,139.,distance(p.xz,vec2(4.,289.)))));
	float clearing=abs(p.z+162.+sin(p.x*.007+time*.016)*65.+a*76.);
	float belt=1.-smoothstep(26.,181.,clearing);
	float opening=.365+.635*smoothstep(-.41,.138,a);
	return vec2(sunny,belt*opening);
}
vec3 paint(vec3 c){
	if(OUTPUT_IS_SRGB){return c;}
	return pow(max(vec3(.0),c),vec3(2.2));
}
global uniform float world_quality;
global uniform vec3 world_sun_dir;
global uniform float world_underwater;
// The same front rolls from the plateau into the forest. Coordinates are
// world metres: adjacent batches with unrelated rotations share one breeze.
float valley_gust(vec2 xz,float t){
	float bow=dot(xz,vec2(.081,-.026))-1.53*t+1.8*sin(.034*xz.y-.48*t);
	float crosswind=dot(xz,vec2(.035,-.097))-.91*t;
	return (.71*sin(bow)+.29*sin(crosswind))*(.58+.42*world_gust.y);
}
// Direction and load are separate. A calm removes motion without leaving
// a discontinuous frame when the vector turns through zero at a weather cut.
vec2 breeze_load(float wave,float flutter){
	float speed=length(world_gust.xz);
	vec2 direction=world_gust.xz/max(speed,.72);
	vec2 across=vec2(-direction.y,direction.x);
	float thrust=.24+.075*min(speed,7.5)+wave*.59+flutter*.147;
	return (direction*thrust+across*(.089*flutter+.066*wave))*(.84+.55*world_storm);
}
// Project a horizontal world-space offset onto the two local axes. Instanced
// foliage uses scaled, rotated bases; local +X would not be a common wind.
vec2 bend_xz(mat4 model,vec2 wind){
	vec2 e=model[0].xz, n=model[2].xz;
	float area=e.x*n.y-e.y*n.x;
	if(abs(area)<.0001){return vec2(0.);}
	return vec2(n.y*wind.x-n.x*wind.y,e.x*wind.y-e.y*wind.x)/area;
}
// Paired moving caustic networks shared by water, ruins and the lake floor.
float water_caustic(vec3 p,float time){
	vec2 q=(p.xz+vec2(-.39,.18)*p.y)*1.13;
	q+=vec2(sin(q.y*.91+time*.74),cos(q.x*.74-time*.68))*.49;
	float u=abs(sin(q.x+.52*time)+sin(1.46*q.y-.38*time)+.74*cos(1.72*(q.x-q.y)+time*.62));
	float v=abs(sin(q.y*1.71+time*.29)+sin(q.x*1.43+time*.46)+.45*cos(q.x+q.y*2.3));
	return clamp(.64*(1.-smoothstep(.032,.21,u))+.51*(1.-smoothstep(.012,.148,v)),0.,1.);
}
