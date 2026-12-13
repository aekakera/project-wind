// The wind train crosses the broader rollers. Both travel with the
// measured current. Local advection uses the same reset phases as the
// seeded spectrum, so the two layers stay attached around bends.
// XY = extra slope, Z = sunlit edge, W = signed relief.
vec4 channel_ripple(vec2 q,vec2 flow,float time,vec3 bed,vec2 swell,float torrent,vec3 turn,float footprint){
	vec2 along=vec2(3.43,-2.36);
	vec2 across=vec2(2.07,8.52);
	vec2 phase=vec2(dot(q,along),dot(q,across))-time*vec2(3.28,4.52);
	phase+=vec2(5.89*bed.x+2.21*bed.y,3.98*bed.x+1.34*bed.z);
	phase+=vec2(.61,.85)*swell;
	vec2 rate=vec2(dot(flow,along),dot(flow,across))/.37;
	vec2 a=phase-rate*(turn.x-.5);
	vec2 b=phase-rate*(turn.y-.5);
	vec2 lump=mix(sin(b),sin(a),turn.z);
	vec2 slope=mix(cos(b),cos(a),turn.z);
	float short_mask=1.-smoothstep(.067,.321,footprint);
	float broad_mask=1.-smoothstep(.146,.658,footprint);
	float wind=clamp(.19*length(world_gust.xz),.0,.95);
	float gust=.63+.42*wind+.51*world_storm;
	vec2 normal=vec2(.034,-.0234)*slope.x*(1.+.42*lump.x)*broad_mask*gust;
	normal+=vec2(.0071,.029)*slope.y*(1.+.46*lump.y)*short_mask*(.63+.59*torrent);
	float ridge=lump.x+.56*short_mask*lump.y+.46*(bed.y-.5);
	float edge=1.-smoothstep(.026,.154+.69*footprint,abs(ridge-.815));
	float crest=edge*smoothstep(-.32,.42,slope.x)*smoothstep(.244,.68,bed.x*.71+bed.z*.29);
	float relief=.46*lump.x+.34*short_mask*lump.y+.184*swell.y;
	return vec4(normal,crest*broad_mask,clamp(relief,-1.,1.)*broad_mask);
}

// From the air, a gust first roughens a patch of open water. Individual
// wavelets merge into a few long streaks with soft, torn ends.
vec3 channel_sheen(vec3 tint,vec2 q,float time,float bend,float footprint,float sky){
	vec2 axis=vec2(.912,-.411);
	vec2 uv=vec2(dot(q,axis),dot(q,vec2(-axis.y,axis.x)));
	float broad=value_noise(uv*vec2(.066,.19)+vec2(-.076*time,2.16*bend));
	float seam=value_noise(uv*vec2(.116,.818)+vec2(-.115*time,broad*1.73+.43*bend));
	float fade=1.-smoothstep(.285,1.34,footprint);
	float field=broad*.71+mix(.5,seam,fade)*.29;
	float glint=smoothstep(.606,.767,field)*smoothstep(.438,.683,seam)*fade;
	return tint*(1.+.31*(field-.5))+vec3(.132,.157,.129)*glint*sky;
}

// Small cobbles seen through the moving film. Their centres remain
// fixed to the bed. The sample offset is proportional to optical depth.
float channel_stone(vec2 xy,vec2 gradient,float depth,float footprint){
	vec2 uv=xy+gradient*(depth*.46);
	uv=vec2(dot(uv,vec2(3.29,-1.64)),dot(uv,vec2(1.64,3.29)));
	vec2 tile=floor(uv);
	float rnd=hash21(tile);
	vec2 shift=vec2(hash21(tile+58.124),hash21(tile-85.2))-.5;
	vec2 local=fract(uv)-.5-.286*shift;
	local.x+=local.y*shift.x;
	local.y*=1.1+.36*shift.y;
	float radius=.131+.16*rnd;
	float rim=length(local)-radius;
	float antialias=.036+1.65*footprint;
	float body=1.-smoothstep(-antialias,antialias,rim);
	float light=dot(local,vec2(-.49,-.87))/radius;
	return body*(.59*light+.62*rnd-.41);
}

vec3 channel_bed(vec3 tint,vec3 world,vec2 slope,float depth,float time,float footprint,float sun){
	float visible=1.-smoothstep(.19,1.58,depth);
	float grain=1.-smoothstep(.017,.091,footprint);
	float pebbles=0.;
	if(grain>.001){
		pebbles=channel_stone(world.xz,slope,depth,footprint)*grain;
	}
	vec3 bed=world-vec3(slope.x*.48,1.,slope.y*.48)*depth;
	float lace=water_caustic(bed,time)*(1.-smoothstep(.047,.23,footprint));
	vec3 sand=mix(vec3(.298,.554,.471),vec3(.087,.627,.597),smoothstep(.035,.57,depth));
	sand+=vec3(.314,.258,.167)*pebbles;
	tint=mix(tint,sand*(.68+.32*sun),.75*visible);
	return tint+lace*sun*vec3(.149,.154,.088)*visible;
}
