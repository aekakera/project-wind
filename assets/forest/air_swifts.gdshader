shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_disabled;
#include "res://assets/terrain/clouds.gdshaderinc"
uniform float wind_clock=0.;
uniform vec2 ellipse=vec2(16.,7.);
uniform vec2 cadence=vec2(-.77,-1.047);
varying vec2 canopy_light;

void vertex(){
	float k=float(INSTANCE_ID);
	float t=wind_clock;
	float seed=2.451*k;
	float follower=step(.5,k);
	float lag=.247*k+.073*sin(seed+.713*t)*follower;
	float tick=t*cadence.x+cadence.y-sign(cadence.x)*lag;
	float a=tick+.147*sin(2.*tick);
	float spread=1.+(.161*sin(seed)+.063*sin(t*1.059+seed))*follower;
	vec2 axes=ellipse*spread;
	float rise=1.56*sin(2.*a+.46)+.57*sin(1.7*t+cadence.y+seed)+follower*1.36*cos(seed);
	// Shallow river patrols keep their strokes just above the water; higher
	// groups can rise and fall through their complete vertical envelope.
	float room=clamp((MODEL_MATRIX[3].y-12.45)/3.96,.0,1.);
	float soaring=smoothstep(36.,77.,MODEL_MATRIX[3].y);
	float thermal=.355*t+cadence.y-.14*lag;
	rise+=3.8*sin(thermal)*soaring;
	vec3 sweep=vec3(axes.x*cos(a),room*rise,axes.y*sin(a));
	vec3 center=(MODEL_MATRIX*vec4(sweep,1.)).xyz;
	float scare=1.-smoothstep(3.,17.,distance(center,world_bird_pos));
	sweep.y+=2.85*room*scare;
	center.y+=2.85*room*scare;
	vec2 split=vec2(cos(a),sin(a))*follower*scare*(1.14+1.79*room)*sign(cos(seed));
	sweep.xz+=split;
	center+=(MODEL_MATRIX*vec4(split.x,0.,split.y,0.)).xyz;
	// Cycles of quick strokes taper into glides; the outer span trails
	// the wrist, and individuals break formation when a raptor comes close.
	float strokes=smoothstep(-.42,.51,sin(t*2.35+cadence.y+seed));
	strokes*=1.-.84*soaring*smoothstep(.04,.77,cos(thermal));
	float beat=(29.83+.47*sin(seed))*t+seed;
	float span=max(.0,abs(VERTEX.x)-.028);
	float flex=mix(.15,.83,max(strokes,scare))*sin(beat-3.1*span)+.097;
	VERTEX.x=sign(VERTEX.x)*(min(.028,abs(VERTEX.x))+span*cos(flex));
	VERTEX.y+=span*sin(flex);
	float arc=cadence.x*(1.+.294*cos(2.*tick));
	float ascent=3.12*arc*cos(2.*a+.46)+.969*cos(1.7*t+cadence.y+seed)+1.349*cos(thermal)*soaring;
	vec3 heading=normalize(vec3(-axes.x*sin(a)*arc,(ascent+scare)*room,axes.y*cos(a)*arc));
	vec3 right_side=normalize(cross(heading,vec3(0.,1.,0.)));
	vec3 skyward=cross(right_side,heading);
	float bank=-sign(arc)*(.41+.265*cos(2.*a))+.136*sin(t*1.9+seed);
	vec3 lateral=right_side*cos(bank)+skyward*sin(bank);
	vec3 vertical=skyward*cos(bank)-right_side*sin(bank);
	mat3 pose=mat3(lateral,vertical,-heading);
	float visibility=1.-smoothstep(.28,.92,max(world_storm,world_night));
	visibility*=1.-smoothstep(92.,184.,distance(CAMERA_POSITION_WORLD,center));
	visibility*=smoothstep(.78,2.1,distance(CAMERA_POSITION_WORLD,center));
	visibility*=smoothstep(1.1,2.5,distance(world_bird_pos,center));
	VERTEX=sweep+pose*VERTEX*(1.-.086*follower*cos(seed))*visibility;
	NORMAL=pose*NORMAL;
	canopy_light=cloudlight(center,TIME);
}
void fragment(){
	vec3 skyward=(VIEW_MATRIX*vec4(.0,1.,.0,.0)).xyz;
	NORMAL=normalize(mix(NORMAL,skyward,.67));
	// Ivory belly and inner wing catch the sky on the banking turn.
	vec3 pigment=COLOR.rgb;
	if(!FRONT_FACING && pigment.b>.204){
		pigment=mix(pigment,vec3(.923,.905,.815),.83);
	}
	pigment*=mix(vec3(.74,.82,.96),vec3(1.),canopy_light.x);
	ALBEDO=paint(pigment);
	ROUGHNESS=.88;
	EMISSION=paint(pigment)*.12*smoothstep(.22,.74,pigment.r);
}
