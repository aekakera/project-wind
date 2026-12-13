shader_type spatial;
render_mode world_vertex_coords, unshaded, cull_disabled, depth_draw_never, blend_mix, fog_disabled;
#include "res://assets/terrain/clouds.gdshaderinc"
// Each 20 ms row is attached to a tip sample in world coordinates.
// The pair rolls in opposite directions and widens as circulation decays.
uniform vec4 strand[41];
uniform float spin;
uniform float clock;
varying float strength;
varying float phase;
varying float age;

void vertex(){
	int i=int(round(UV.y*40.));
	vec4 sample_pos=strand[i];
	vec3 tangent=strand[max(0,i-1)].xyz-strand[min(40,i+1)].xyz;
	vec3 eye=CAMERA_POSITION_WORLD-sample_pos.xyz;
	vec3 edge=cross(eye,tangent);
	float len=length(edge);
	edge=len>.0001 ? edge/len : INV_VIEW_MATRIX[0].xyz;
	age=float(i)*.025;
	phase=spin*age*10.1+2.67*clock+sample_pos.x*.78+sample_pos.z*.53;
	float wobble=.062*age*(sin(phase)+.42*cos(phase*1.77));
	float radius=(.012+.019*sample_pos.w+.102*age)*(.94+.06*sin(phase*1.67));
	VERTEX=sample_pos.xyz+vec3(wobble*spin,.071*age*cos(phase),-.58*wobble)
		+edge*(UV.x*2.-1.)*radius;
	strength=sample_pos.w*smoothstep(.22,.91,length(eye));
}

void fragment(){
	float x=UV.x*2.-1.;
	float haze=1.-smoothstep(.0,1.,abs(x));
	float core=1.-smoothstep(.015,.37+age*.24,abs(x+.16*age*cos(phase)));
	float curl=1.-smoothstep(.0,.21,abs(x-.52*sin(phase)));
	float veil=(.23*haze+.27*core+.13*curl)*(.93+.07*sin(2.1*phase));
	vec3 hue=mix(vec3(.813,.941,1.),vec3(1.,.839,.704),world_dusk);
	hue=mix(hue,vec3(.69,.832,.963),world_storm);
	hue=mix(hue,vec3(.485,.645,.832),world_night);
	ALBEDO=paint(hue);
	ALPHA=strength*veil*(1.-smoothstep(.34,1.,age));
}
