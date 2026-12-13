shader_type spatial;
render_mode cull_disabled, unshaded;
uniform float clock;
global uniform float world_night;
void vertex(){
	float seed=float(INSTANCE_ID)*1.72;
	float phase=clock*12.7+seed;
	float span=max(0.,abs(VERTEX.x)-.034);
	float beat=sin(phase-span*4.)*.83*smoothstep(-.4,.62,sin(clock*1.52+seed))+.14;
	VERTEX.x=sign(VERTEX.x)*(min(abs(VERTEX.x),.034)+cos(beat)*span);
	VERTEX.y+=sin(beat)*span;
	float grow=smoothstep(.0,1.48,clock)*(1.-smoothstep(11.,15.,clock));
	VERTEX*=3.1*grow*(.92+.07*sin(seed));
}
void fragment(){
	vec3 gold=vec3(1.,.817,.49);
	vec3 mark=mix(vec3(.031,.091,.18),gold,smoothstep(.12,.22,COLOR.r));
	ALBEDO=mark*(1.-.39*world_night);
}
