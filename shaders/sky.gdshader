shader_type sky;
uniform sampler3D density_field : filter_linear, repeat_enable;
uniform int steps=0;
uniform vec2 drift_m;
uniform float lightning : hint_range(0.0,1.0) = 0.0;
uniform float storm : hint_range(0.0,1.0) = 0.0;
uniform float night : hint_range(0.0,1.0) = 0.0;
uniform float dusk : hint_range(0.0,1.0) = 0.0;
uniform float cover = 0.46;
uniform vec3 sun_ray = vec3(-0.49,0.55,-0.68);
uniform vec4 horizon : source_color = vec4(0.78,0.93,0.98,1.);
uniform vec4 zenith : source_color = vec4(0.27,0.62,0.81,1.);
uniform vec4 cloud_dark : source_color = vec4(0.57,0.74,0.83,1.);
uniform vec4 cloud_lit : source_color = vec4(0.98,1.,1.,1.);
uniform vec4 glow : source_color = vec4(1.,0.87,0.67,1.);

// A polynomial hash is stable on low-precision mobile GPUs, unlike large sin().
float hash21(vec2 a) {
	vec3 b = fract(a.xyx * vec3(0.1031,0.1030,0.0973));
	b += dot(b, b.yzx+33.33);
	return fract((b.x+b.y)*b.z);
}
float noise2(vec2 v) {
	vec2 i=floor(v); vec2 f=fract(v); vec2 u=f*f*(3.0-2.0*f);
	return mix(mix(hash21(i), hash21(i+vec2(1.0,0.0)),u.x),mix(hash21(i+vec2(0.0,1.0)),hash21(i+vec2(1.0)),u.x),u.y);
}
float fbm(vec2 p) {
	mat2 turn=mat2(vec2(0.81,0.59),vec2(-0.59,0.81));
	return 0.50*noise2(p)+0.26*noise2((turn*p)*2.03+13.0)+0.14*noise2(p*4.11-21.7)+0.065*noise2((turn*p)*8.4+3.0)+0.035*noise2(p*17.09+8.0);
}
float stardust(vec3 d, float clock) {
	// Stereographic projection instead of lat/long: no pole or meridian seams.
	vec2 p = d.xz*127.0 / (1.0 + max(0.0,d.y));
	vec2 tile=floor(p);
	float seed=hash21(tile);
	vec2 star=vec2(hash21(tile+14.1),hash21(tile-21.7))*0.72+0.14;
	float radiance=smoothstep(0.939,1.0,seed);
	float size = mix(0.070,0.19,pow(radiance,6.0));
	float spot = 1.0-smoothstep(0.0,size,length(fract(p)-star));
	return radiance*spot*(0.78+0.21*sin(clock*1.6+seed*1071.0))*smoothstep(0.03,0.22,d.y);
}
// A 240 m cloud deck. Integrate transmittance front to back and sample
// towards the sun for self-shadowing. Eco retains the distant painted sky.
float vapour(vec3 p){
	float y=(p.y-550.)/240.;
	float envelope=smoothstep(.0,.21,y)*(1.-smoothstep(.41,1.,y));
	vec3 uvw=vec3((p.xz-drift_m*1.65)*.00038,p.y*.00097-.34);
	float mass=textureLod(density_field,uvw,0.).r;
	float detail=textureLod(density_field,uvw*3.93+vec3(.11,.05,TIME*.0018),0.).r;
	float field=mass*.79+detail*.21;
	return smoothstep(.53,.73,field+(envelope-1.)*.245+.49*(.435-cover)+.09*storm)*envelope;
}
vec3 deck(vec3 sky_color, vec3 eye, vec3 dir, vec3 sun, float alignment, vec2 pixel){
	float horizon_fade=smoothstep(.054,.265,dir.y);
	float h=max(dir.y,.087);
	float ds=240./(h*float(steps));
	float substep=.355+.29*fract(52.982*fract(dot(pixel,vec2(.06711056,.00583715))));
	vec3 p=eye+dir*((550.-eye.y)/h+substep*ds);
	float thru=1.;
	vec3 sum=vec3(0.);
	vec3 shade=cloud_dark.rgb*.89;
	vec3 rim=glow.rgb*(.18+.86*pow(alignment,13.))*(1.-storm*.86);
	for(int i=0;i<steps;i++){
		float v=vapour(p);
		if(v>.001){
			float depth=.58*vapour(p+sun*38.)+.42*vapour(p+sun*103.);
			float direct=exp(-3.2*depth);
			float height=smoothstep(558.,776.,p.y);
			float lambert=clamp(.19+.41*height+.52*direct-.12*v,0.,1.);
			float wash=.58*lambert+.42*smoothstep(.35,.68,lambert);
			vec3 pigment=mix(shade,cloud_lit.rgb,wash);
			float red=pow(alignment,6.)*(1.-max(storm,night));
			pigment=mix(pigment,vec3(1.,.317,.125),red*.85*(1.-smoothstep(.59,.82,lambert)));
			pigment+=rim*direct*(1.-v)*(.34+height);
			pigment+=vec3(.155,.19,.25)*lightning*storm;
			float opacity=1.-exp(-v*ds*.032);
			sum+=thru*opacity*pigment;
			thru*=1.-opacity;
			if(thru<.014){break;}
		}
		p+=dir*ds;
	}
	float opacity=1.-thru;
	vec3 value=sum/max(.001,opacity);
	float paper=mix(opacity,smoothstep(.21,.82,opacity),.51);
	return mix(sky_color,value,paper*horizon_fade);
}
void sky() {
	vec3 d=normalize(EYEDIR);
	float h=max(d.y,0.0);
	vec3 ray=normalize(sun_ray);
	float s=max(dot(d,ray),0.0);
	float low_sun=dusk*pow(s,4.0);
	// Dawn has a warm eastern horizon, but the western vault holds the
	// blue of the high sky. All weights vary continuously with the sun.
	float early=smoothstep(.04,.31,ray.x)*dusk*(1.-night);
	float opposite=1.-smoothstep(-.48,.67,dot(d,ray));
	float vault=(.41+.36*early)*opposite*(1.-max(storm,night));
	float gradient=pow(h,.487-.147*vault);
	vec3 low=mix(horizon.rgb,vec3(.554,.802,.953),early*opposite*.646);
	vec3 col=mix(low,zenith.rgb,gradient);
	float clear=1.-max(storm,night);
	col=mix(col,vec3(1.,.45,.215),clear*pow(s,8.)*(1.-smoothstep(.08,.52,h))*.82);
	col+=glow.rgb*(pow(s,19.0)*mix(0.139,0.084,night)+0.18*low_sun);
	if(!AT_CUBEMAP_PASS) {
		if(night>0.001) {
			col+=night*vec3(0.86,0.95,1.0)*stardust(d,TIME);
		}
		// High, feathered ice clouds move on a slower track than the cumulus.
		if(h>.012 && night<.995){
			vec2 veil_uv=d.xz/(.31+h)*vec2(2.6,8.35)+TIME*vec2(-.0038,.0015);
			float flow=noise2(veil_uv*.46);
			float bands=noise2(veil_uv+vec2(flow*.68,flow*2.16));
			float filament=noise2(veil_uv*vec2(2.26,3.09)+flow*3.48);
			float ice=smoothstep(.48,.82,bands*.68+filament*.32)*smoothstep(.01,.20,h);
			vec3 high_cloud=mix(cloud_lit.rgb,glow.rgb,dusk*.68);
			col=mix(col,high_cloud,ice*(.086+.113*low_sun)*(1.-night)*(1.-storm));
		}
		float disk=smoothstep(0.99919,0.99935,s);
		vec3 moon=vec3(0.84,0.96,1.0)*(0.87+0.13*noise2(d.xy*116.0));
		vec3 sun=glow.rgb*1.46;
		col=mix(col,mix(sun,moon,night),disk*(1.0-storm*0.98));
		col+=glow.rgb*pow(s,214.0)*(0.205+0.19*dusk)*(1.0-storm*0.91);
		if(h > 0.002) {
			vec2 uv=(d.xz/(0.285+h*.91))*2.10;
			vec2 drift=vec2(0.014,-0.006)*TIME;
			// A lowering front has a larger angular footprint than fair-
			// weather cumulus. Stereographic view keeps it round at the
			// skyline rather than stretching into a row of white streaks.
			vec2 front=d.xz*(5.28/(1.+h));
			uv=mix(uv,front,storm);
			vec2 warp=vec2(noise2(uv*0.71),noise2(uv*0.71+35.0));
			vec2 plane=uv+warp*(.94-.48*storm)+drift;
			// A shallow second field swells in the lee of the leading
			// cloud, rather than scrolling the entire painting rigidly.
			float feather=noise2(plane*14.31-drift*2.7+warp*2.21);
			float body=fbm(plane)+(.051-.027*storm)*(feather-.5);
			float side=fbm(plane+normalize(ray.xz)*(.157-.036*storm));
			// A second, more distant bank at the horizon behind the moving
			// local cumulus. Lower contrast at the skyline, silver on top.
			vec2 distant=uv*vec2(.74,2.01)+drift*.48;
			float distant_group=noise2(distant)*.69+noise2(distant*2.39+14.2)*.31;
			float bank=smoothstep(.43,.686,distant_group)*smoothstep(.0,.053,h)*(1.-smoothstep(.096,.281,h));
			col=mix(col,mix(cloud_dark.rgb,cloud_lit.rgb,.73),bank*(.57-.29*storm));
			float veil=smoothstep(cover,cover+0.133,body)*smoothstep(0.003,0.068,h);
			// A bright leading edge on the sunward face, indigo within the cloud.
			float lit=clamp(.541+(body-side)*4.44-(body-.52)*1.596+.106*(feather-.5),0.0,1.0);
			float weight=smoothstep(.22,.74,body);
			float form=.493+3.59*(body-side)-.32*weight+.104*(feather-.5);
			lit=mix(lit,clamp(form,.0,.98),storm);
			vec3 cloud=mix(cloud_dark.rgb,cloud_lit.rgb,lit);
			float edge=smoothstep(0.51,0.84,lit)*(1.0-smoothstep(cover+0.10,cover+0.32,body));
			cloud+=glow.rgb*(.081*pow(s,6.0)+edge*(.136*night+.233*dusk+.109))*(1.-.7*storm);
			cloud+=vec3(.11,.19,.33)*storm*edge*.33;
			// A narrow amber break between the lifting rain curtain and
			// the ridge. The western bank catches the strongest afterglow.
			float stripe=1.-smoothstep(.0,.089,abs(h-.092-.054*(warp.x-.5)));
			float opening=stripe*(.86-.75*weight)*(.12+.88*s);
			col+=storm*vec3(1.,.59,.23)*opening*.54;
			cloud+=storm*vec3(1.,.59,.23)*opening*(.25+.39*lit);
			float backlit=pow(s,17.0)*(1.0-smoothstep(cover+.02,cover+.26,body));
			cloud+=glow.rgb*backlit*mix(.18,.32,dusk)*(1.-storm*.83);
			cloud*=.933+.044*noise2(plane*24.1)+.047*feather;
			float lightning_lobe=max(0.,dot(d,normalize(vec3(-.45,.34,-.81))));
			cloud+=vec3(.135,.183,.21)*lightning*pow(lightning_lobe,5.)*lit;
			float background=steps>0 ? .48-.35*smoothstep(.03,.24,h) : 1.;
			col=mix(col,cloud,min(veil*1.23,0.985)*background);
			if(steps>0 && h>.054){
				col=deck(col,POSITION,d,ray,s,FRAGCOORD.xy);
			}
			// Rake broken horizontal strokes through the glowing edge of the deck.
			vec2 sweep=vec2(dot(d,normalize(vec3(ray.z,0.,-ray.x))),d.y);
			sweep.y+=noise2(d.xz*12.+drift*.41)*.036;
			vec2 rake=sweep*vec2(8.,57.)+drift*1.25;
			float bristle=noise2(rake*vec2(3.21,6.57));
			float fibre=.54*noise2(rake)+.32*noise2(rake*2.35)+.14*bristle;
			float rimlight=pow(s,9.)*smoothstep(.045,.15,h)*clear;
			float fire=smoothstep(.522,.585,fibre);
			float glint=smoothstep(.658,.726,fibre+.066*bristle);
			vec3 vermilion=mix(vec3(1.,.295,.108),vec3(1.,.862,.48),glint);
			col=mix(col,vermilion,fire*rimlight*.88);
			col+=vec3(.62,.44,.17)*pow(s,170.)*(.44+.56*fire)*clear;
			col=mix(col,vec3(1.,.976,.731),disk*clear);
		}
		// Distant serrated ridges close the gaps between the near 3D shelves.
		if(h<.35 && h>.0){
			vec2 bearing=normalize(d.xz);
			float ridge=.103+.118*noise2(bearing*7.)+.060*(1.-abs(noise2(bearing*15.)*2.-1.));
			ridge+=.026*(noise2(bearing*70.)-.5)+.011*(noise2(bearing*237.)-.5);
			ridge-=POSITION.y*.00025;
			float peak=1.-smoothstep(ridge-.002,ridge+.001,h);
			vec3 blue=mix(vec3(.085,.29,.55),vec3(.25,.65,.76),1.-smoothstep(.015,.26,h));
			blue=mix(blue,vec3(.248,.231,.449),dusk);
			blue=mix(blue,vec3(.055,.108,.225),max(storm,night));
			float fold=noise2(bearing*85.+h*35.)*.57+noise2(bearing*26.-h*15.)*.43;
			float snow=smoothstep(.51,.68,fold-(ridge-h)*3.2);
			blue=mix(blue,mix(vec3(.47,.74,.886),vec3(1.,.71,.41),pow(s,12.)),snow*.61*clear);
			col=mix(col,blue,peak*.71*smoothstep(.04,.21,h));
		}
	}
	float haze=exp(-abs(d.y)*21.0)*0.57;
	COLOR=mix(col,low,haze);
}

