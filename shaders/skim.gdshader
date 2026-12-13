shader_type spatial;
render_mode world_vertex_coords, unshaded, cull_disabled, depth_draw_never, blend_mix;
#include "res://assets/terrain/clouds.gdshaderinc"
// The two banks of spray share the advancing crests on the water. Read
// the launch point at each droplet's actual age, even during a tight turn.
uniform vec4 tip_wakes[18];
uniform float clock;
varying float density;
varying float light;

void vertex(){
	float id=float(INSTANCE_ID);
	float seed=hash21(vec2(id,3.54));
	float elevation=hash21(vec2(id,1.81));
	float speed=.74+2.97*elevation;
	float duration=2.*speed/9.81;
	float t=fract(clock/duration+seed);
	float age=t*duration;
	float cursor=age*10.;
	int side=INSTANCE_ID%2;
	int i=int(floor(cursor))+side*9;
	vec4 a=tip_wakes[i], b=tip_wakes[i+1];
	vec4 site=mix(a,b,fract(cursor));
	vec2 direction=a.xz-b.xz;
	vec2 wing=vec2(-direction.y,direction.x)/max(.001,length(direction));
	float lift=age*(speed-4.905*age);
	vec3 p=site.xyz;
	p.y+=.043+lift;
	p.xz+=wing*(seed-.5)*(.08+1.6*age);
	p.xz+=direction/max(.001,length(direction))*.38*(1.-t);
	vec2 q=(UV*2.-1.)*(.006+.021*seed);
	q.y*=1.+.39*abs(speed-9.81*age);
	VERTEX=p+INV_VIEW_MATRIX[0].xyz*q.x+INV_VIEW_MATRIX[1].xyz*q.y;
	density=smoothstep(.17,.95,site.w)*smoothstep(.0,.12,t)*(1.-smoothstep(.64,1.,t));
	density*=smoothstep(.31,.96,distance(CAMERA_POSITION_WORLD,p))*(1.-step(.4,abs(a.y-b.y)));
	light=seed;
}

void fragment(){
	vec2 q=UV*2.-1.;
	vec3 hue=mix(vec3(.58,.814,.95),vec3(.996,1.,.946),light);
	hue*=mix(vec3(1.),vec3(.35,.47,.68),world_night+.52*world_storm);
	ALBEDO=paint(hue);
	ALPHA=.74*density*(1.-smoothstep(.12,1.,dot(q,q)));
}
