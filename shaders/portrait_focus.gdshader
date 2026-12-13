shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, depth_test_disabled, shadows_disabled, fog_disabled;
uniform sampler2D camera_color:hint_screen_texture,filter_linear,repeat_disable;
uniform sampler2D zbuffer:hint_depth_texture,filter_nearest,repeat_disable;
uniform float strength;
uniform float focus_m;
void vertex(){ POSITION=vec4(VERTEX.xy,1.,1.); }
void fragment(){
	float z=textureLod(zbuffer,SCREEN_UV,0.).x;
	float ndc=CLIP_SPACE_FAR==-1.?z*2.-1.:z;
	vec4 eye=INV_PROJECTION_MATRIX*vec4(SCREEN_UV*2.-1.,ndc,1.);
	float d=-eye.z/max(.000001,eye.w);
	float coc=smoothstep(.35,2.1,d-focus_m)*strength;
	vec3 rgb=vec3(0.);
	vec2 uv=SCREEN_UV;
	float sum=0.;
	// Fibonacci disc. Reject samples on the sharp side of the focal plane
	// to keep the silhouette crisp against moving leaves.
	if(coc>.01){
		for(int i=0;i<24;i++){
			float a=float(i)*2.399963;
			vec2 off=vec2(cos(a),sin(a))*sqrt(float(i)+.5)*coc*.0015;
			vec2 tap=uv+off*vec2(VIEWPORT_SIZE.y/VIEWPORT_SIZE.x,1.);
			float valid=step(textureLod(zbuffer,tap,0.).x,z*1.42+.000012);
			rgb+=textureLod(camera_color,tap,0.).rgb*valid;
			sum+=valid;
		}
	}
	ALBEDO=rgb/max(sum,.01);
	ALPHA=.92*coc*step(.5,sum);
}
