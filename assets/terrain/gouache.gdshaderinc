// R broad stroke, G short stroke, B dry highlight, A grain. The shared
// mip chain lets outlines break into paint without glittering on approach.
uniform sampler2D bristles : filter_linear_mipmap,repeat_enable;
vec4 brushwork(vec2 pos){
	return texture(bristles,pos);
}
float broken_edge(vec4 stroke){
	return stroke.r*.43+stroke.g*.30+stroke.b*.31+stroke.a*.23;
}
// A deep underpainting shows where the brush skips, with a much sparser
// sunward ridge of pale impasto. All marks use object or world coordinates.
vec3 dry_colour(vec3 dye,vec4 stroke,vec3 shadow,vec3 glint,float sun){
	float ink=broken_edge(stroke);
	float dark=1.-smoothstep(.26,.39,ink);
	float bright=smoothstep(.625,.756,ink+.12*stroke.b);
	vec3 under=mix(dye,shadow,dark*.58);
	under*=.86+.125*smoothstep(.31,.43,ink)+.097*smoothstep(.52,.61,ink);
	return mix(under,glint,bright*(.11+.45*sun));
}
