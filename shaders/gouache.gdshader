shader_type canvas_item;
render_mode unshaded, blend_disabled;
// Apply paint to the world only. The instruments, map and photo overlay
// are composited later, so small type and one-pixel lines stay clean.
uniform sampler2D frame : hint_screen_texture, filter_linear, repeat_disable;
global uniform float world_quality;
global uniform float world_night;
global uniform float world_storm;
float luma(vec3 x){return dot(x,vec3(.254,.646,.1));}
float fleck(vec2 cell){
	vec3 z=fract(cell.xyy*vec3(.103,.097,.109));
	z+=dot(z,z.yzx+33.33);
	return fract((z.x+z.y)*z.z);
}
float fibre(vec2 p){
	vec2 i=floor(p),f=fract(p);
	f=f*f*(3.-2.*f);
	return mix(mix(fleck(i),fleck(i+vec2(1.,0.)),f.x),mix(fleck(i+vec2(0.,1.)),fleck(i+1.),f.x),f.y);
}
// Smooth along the local stroke, choose the more coherent side across it.
// A range kernel keeps the primary tips and bright water glints intact.
vec4 dab(vec2 p,vec3 center){
	vec3 pigment=textureLod(frame,p,0.).rgb;
	vec3 diff=pigment-center;
	float w=1./(1.+130.*dot(diff,diff));
	return vec4(pigment*w,w);
}
void fragment(){
	vec2 uv=SCREEN_UV;
	vec2 dx=vec2(SCREEN_PIXEL_SIZE.x,0.);
	vec2 dy=vec2(0.,SCREEN_PIXEL_SIZE.y);
	vec3 mid=textureLod(frame,uv,0.).rgb;
	vec3 a=textureLod(frame,uv-dx,0.).rgb;
	vec3 b=textureLod(frame,uv+dx,0.).rgb;
	vec3 c=textureLod(frame,uv-dy,0.).rgb;
	vec3 d=textureLod(frame,uv+dy,0.).rgb;
	// Trim single-sample highlights that sit above all four neighbours.
	// Preserve connected highlights on the crests and on the feathers.
	vec3 surround=(a+b+c+d)*.25;
	float isolated=luma(mid)-max(max(luma(a),luma(b)),max(luma(c),luma(d)));
	mid=mix(mid,surround,.84*smoothstep(.22,.51,isolated));
	vec2 grad=vec2(luma(b-a),luma(d-c));
	float contrast=length(grad);
	vec2 sheet=uv/SCREEN_PIXEL_SIZE;
	float grain=fleck(floor(sheet))-.5;
	float dry=fibre(vec2(sheet.x*.096+.02*sheet.y,.37*sheet.y+.033*sheet.x))-.5;
	vec3 paint=mid;
	if(world_quality>.5){
		vec2 stroke=normalize(vec2(-grad.y,grad.x)+vec2(.014+dry*.013,.002));
		vec2 du=stroke*SCREEN_PIXEL_SIZE*(1.55+dry*.75);
		vec2 dv=vec2(-stroke.y,stroke.x)*SCREEN_PIXEL_SIZE;
		vec4 inner=dab(uv+du,mid)+dab(uv-du,mid)+vec4(mid*1.6,1.6);
		if(world_quality>.85){
			vec4 top=dab(uv+dv*1.5,mid)+dab(uv+dv+du*1.8,mid)+dab(uv+dv-du*1.8,mid);
			vec4 bot=dab(uv-dv*1.5,mid)+dab(uv-dv+du*1.8,mid)+dab(uv-dv-du*1.8,mid);
			inner+=mix(bot,top,smoothstep(-.4,.4,top.w-bot.w));
		}
		paint=mix(mid,inner.rgb/inner.a,.78);
	}
	float v=luma(paint);
	float shadow=(1.-smoothstep(.085,.585,v))*(1.-world_night*.69);
	float hot=smoothstep(.57,.98,v);
	// Prussian blue in penumbra, a warmer broken edge on sunlit planes.
	vec3 tint=mix(vec3(.026,.106,.23),vec3(.087,.20,.38),v);
	paint=mix(paint,tint,.128*shadow);
	paint+=vec3(.004,.016,.027)*shadow;
	// Remap diffuse exposure with a shoulder to preserve solar glints.
	paint+=max(vec3(0.),paint*(1.-paint))*(.426-.26*world_storm-.32*world_night);
	paint+=vec3(.055,.014,-.047)*hot*(1.-world_night)*(1.-world_storm);
	paint=mix(vec3(luma(paint)),paint,1.043);
	float bristle=(dry*.021+grain*.011)*(.56+.44*smoothstep(.018,.135,contrast));
	float steps=19.;
	float level=fract((v+dry*.024)*steps);
	float glaze=(smoothstep(.32,.68,level)-level)/steps;
	paint+=(glaze*.36+bristle)*smoothstep(.0,.13,v);
	float line=smoothstep(.045,.28,luma((a+b+c+d)*.25-mid));
	paint=mix(paint,vec3(.028,.073,.15),.26*line);
	paint+=.112*(mid-(a+b+c+d)*.25);
	vec2 border=uv-.5;
	paint*=1.-.112*dot(border,border);
	COLOR=vec4(clamp(paint,vec3(.006,.016,.047),vec3(1.)),1.);
}
