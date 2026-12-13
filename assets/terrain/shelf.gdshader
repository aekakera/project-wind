shader_type spatial;
render_mode diffuse_lambert, specular_disabled;
#include "res://assets/terrain/clouds.gdshaderinc"
#include "res://assets/terrain/gouache.gdshaderinc"
#include "res://assets/terrain/schist.gdshaderinc"
uniform sampler2D shelter : hint_default_white,filter_linear_mipmap,repeat_disable;
uniform sampler2D eroded_surface : filter_linear,repeat_disable;
vec3 recovered_slope(vec3 pos){
	vec2 grid=(pos.xz+704.+1.375)/vec2(2422.75,1410.75);
	vec2 d=1.09/vec2(881.,513.);
	float nw=textureLod(eroded_surface,grid-d,0.).r;
	float ne=textureLod(eroded_surface,grid+vec2(d.x,-d.y),0.).r;
	float sw=textureLod(eroded_surface,grid+vec2(-d.x,d.y),0.).r;
	float se=textureLod(eroded_surface,grid+d,0.).r;
	vec3 n=normalize(vec3(nw+sw-ne-se,11.99,nw+ne-sw-se));
	return n;
}
varying vec3 p;
varying vec3 up;
varying vec2 sunlight;

// Two overlapping projections follow the large folds. Taking separate
// texture samples avoids stretching a brush across the corner of a bluff.
vec4 cliff_strokes(vec3 q,float wx){
	vec2 along=vec2(q.x-.19*q.y,q.y+.057*q.x);
	vec2 across=vec2(q.z+.12*q.y,q.y-.116*q.z);
	return mix(brushwork(along),brushwork(across+vec2(.237,.71)),wx);
}

void vertex(){
	p=VERTEX;
	up=NORMAL;
	sunlight=cloudlight(p,TIME);
}
void fragment(){
	vec3 f=normalize(cross(dFdx(p),dFdy(p)));
	if(f.y<.0){ f=-f; }
	// Blend grass from the continuous interpolated slope, not each face's
	// derivative. At the toe of a cliff a single large triangle otherwise
	// turns completely green while its neighbour is bare stone.
	float horizon=1.-smoothstep(.4,.99,COLOR.a);
	float dist=distance(p,CAMERA_POSITION_WORLD);
	vec3 ridge_n=normalize(up);
	float hf=mix(mix(up.y,ridge_n.y,.71),mix(f.y,ridge_n.y,.915),horizon);
	if(world_quality>.5 && horizon<.96 && dist<930.){
		// Reconstruct from the same stitched height atlas that drives the
		// water. Independent of triangle orientation and cell diagonals.
		vec3 slope=recovered_slope(p);
		float weight=(1.-horizon)*(1.-smoothstep(530.,930.,dist));
		vec3 bank=normalize(mix(normalize(up),slope,.97*weight));
		hf=mix(hf,bank.y,weight);
		vec3 normal_world=normalize(mix(normalize(up),slope,.84*weight));
		NORMAL=normalize((VIEW_MATRIX*vec4(normal_world,0.)).xyz);
	}
	// Physical size of one pixel at the surface. Band-limit the mineral,
	// pasture and sand flecks before they can become temporal chatter.
	float footprint=length(fwidth(p));
	float fine=1.-smoothstep(.022,.17,footprint);
	float small=1.-smoothstep(.117,.89,footprint);
	float close=(1.-smoothstep(42.,135.,dist))*world_quality*small;
	// Horizontal brushwork for fields and separate planes for walls.
	// Skewing the grass by world height used to smear matching slopes.
	vec2 uv=p.xz;
	float bristle=mix(.5,value_noise(uv*vec2(.43,.58)),1.-smoothstep(.52,3.8,footprint));
	float clump=value_noise(uv*.088+bristle*.29);
	vec2 brush=vec2(.80*uv.x+.60*uv.y,-.60*uv.x+.80*uv.y);
	float patch=value_noise(brush*vec2(.017,.039)+.32*clump);
	float tufts=value_noise(brush*vec2(.09,.26)+vec2(.32*bristle,patch*.61));
	// Broad slanting strokes stay coherent across tile and cell boundaries.
	vec4 field=brushwork(brush*vec2(.0097,.0132)+vec2(.057*clump,.036*patch));
	vec4 grass_marks=brushwork(brush*vec2(.041,.062)+vec2(.13*patch,.19*clump));
	float dragged=broken_edge(field);
	float rake=broken_edge(grass_marks);
	float sunlit=clamp(dot(ridge_n,world_sun_dir)*.63+.42,.0,1.);
	float tint=clamp(COLOR.b*.61+patch*.47+clump*.19+bristle*.106+tufts*.125+.416*dragged+.22*rake-.578,0.,1.);
	float green=smoothstep(.654,.827,hf+.235*(clump-.5)+.164*(bristle-.5)+.198*(dragged-.48)+.148*(rake-.48));
	green*=smoothstep(.387,.691,.59*hf+.41*f.y+.09*(rake-.48));
	float stony=1.-smoothstep(.35,.81,hf);
	float fold=.141*p.y+.009*p.x+.006*p.z+.61*patch+.195*clump+.047*bristle;
	float tier=value_noise(vec2(p.x*.072+p.z*.047,fold*1.72)+.13*bristle);
	float fleck=mix(.5,value_noise(uv*vec2(1.38,1.66)+p.y*.45*vec2(.31,.59)),small);
	float joint=value_noise(vec2(p.x*.31-p.z*.41+.041*p.y,p.y*.19+p.z*.039));
	float broken=smoothstep(.248,.775,.27*tier+.51*joint+.22*patch+.19*(bristle-.5)+.11*(fleck-.5));
	// Broad, raked ribbons establish the windward grain at flying height;
	// small uneven islands break up their edges close to the ground.
	float east=smoothstep(585.,821.,p.x+84.*(patch-.5));
	float blade=value_noise(brush*vec2(.024,.095)+vec2(.39*patch,.76*clump)+tufts*.14);
	float mass=.49*blade+.23*patch+.18*tufts+.1*clump;
	float thicket=smoothstep(.56,.723,mass+.08*(bristle-.5));
	float hay=smoothstep(.57,.72,.54*patch+.25*clump+.21*tufts+.144*(bristle-.5));
	// The damp gorge floor, upland fescue and sun-baked rims each have
	// their own value range. Gold stays in dry stands away from the river.
	float upland=smoothstep(29.,148.,p.y+29.*(patch-.5));
	float drought=hay*smoothstep(13.,42.,p.y)*(1.-.7*COLOR.g);
	float wet=smoothstep(.31,.52,tint);
	float bloom=smoothstep(.49,.65,tint+.097*(dragged-.45));
	float dry_tip=smoothstep(.639,.759,tint+.19*(rake-.5));
	vec3 meadow=mix(vec3(.052,.227,.259),vec3(.113,.436,.281),wet);
	meadow=mix(meadow,vec3(.369,.658,.218),bloom);
	meadow=mix(meadow,vec3(.809,.807,.277),dry_tip);
	vec3 moor=mix(vec3(.151,.37,.295),vec3(.563,.711,.256),wet*.28+bloom*.72);
	moor=mix(moor,vec3(.839,.72,.252),dry_tip);
	vec3 grass=mix(meadow,moor,upland);
	grass=mix(grass,vec3(.889,.631,.214),drought*(.59-.31*east));
	grass=mix(grass,mix(vec3(.099,.396,.238),vec3(.066,.339,.281),east),.44*thicket);
	grass=mix(grass,vec3(.071,.251,.259),COLOR.g*(.46+.085*east));
	grass=dry_colour(grass,field,vec3(.052,.208,.273),vec3(.941,.817,.327),sunlit);
	grass=dry_colour(grass,grass_marks,vec3(.091,.361,.272),vec3(.984,.89,.377),sunlit);
	// Cool the exposed shoulders. Long planar strokes turn into clumps
	// of shorter mountain grass wherever the soil is too steep for a field.
	float ledge_grass=1.-smoothstep(.74,.97,min(hf,f.y));
	vec3 alpine_herbs=mix(vec3(.089,.302,.227),vec3(.404,.59,.217),.6*clump+.4*tufts);
	grass=mix(grass,alpine_herbs,.79*ledge_grass);
	float seed_light=smoothstep(.53,.69,rake+.09*fleck+.031*tufts);
	grass+=vec3(.082,.081,.017)*seed_light*small;
	if(world_quality>.5 && dist<740. && green>.001){
		float swell=valley_gust(p.xz,TIME);
		float ripple=smoothstep(.427,.911,swell+.28*tufts+.17*bristle-.23);
		float stalks=smoothstep(.32,.68,.46*tufts+.31*bristle+.23*fleck);
		float roll=ripple*(1.-smoothstep(336.,740.,dist))*(1.-.83*COLOR.g);
		grass+=mix(vec3(.035,.044,.027),vec3(.103,.082,.041),stalks)*roll;
	}
	// Dark cobalt underpainting, cold turquoise deposits and warm light.
	// Rock strata remain long brush contours, with hand-broken margins.
	float wx=smoothstep(.14,.86,ridge_n.x*ridge_n.x/max(.001,dot(ridge_n.xz,ridge_n.xz)));
	vec4 mass_marks=cliff_strokes(p*vec3(.0099,.0132,.0097),wx);
	vec4 stone_marks=cliff_strokes(p*vec3(.034,.059,.039),wx);
	float stone_drag=broken_edge(mass_marks);
	float chips=broken_edge(stone_marks);
	float contour=p.y*.081+p.x*.0046-p.z*.008+.33*patch+.177*clump+.29*sin(.034*p.x+.019*p.z+.039*p.y);
	float basalt=value_noise(vec2(.034*p.x-.037*p.z+.021*p.y,contour*.89));
	float crown=smoothstep(.236,.643,hf+.124*(tier-.5)+.07*(bristle-.5));
	float stone_key=.52*stone_drag+.27*chips+.15*basalt+.14*joint+.12*crown-.073;
	float corner=smoothstep(.34,.48,stone_key);
	float plane=smoothstep(.476,.584,stone_key);
	float top=smoothstep(.579,.709,stone_key);
	vec3 slate=mix(vec3(.081,.146,.279),vec3(.127,.261,.386),corner);
	slate=mix(slate,vec3(.241,.388,.458),plane);
	slate=mix(slate,vec3(.447,.542,.545),top);
	float rusty=smoothstep(.39,.7,.64*basalt+.36*patch);
	float copper=smoothstep(.419,.85,sunlit+.19*(chips-.49))*rusty;
	slate=mix(slate,mix(vec3(.487,.334,.261),vec3(.777,.54,.316),top),.62*copper);
	float strat=fract(contour+.063*joint+.18*(stone_drag-.48));
	float crack=(1.-smoothstep(.017,.119,abs(strat-.325)))*(1.-smoothstep(.29,1.3,footprint));
	float lip=smoothstep(.32,.44,strat)*(1.-smoothstep(.44,.62,strat));
	slate*=1.-.24*crack+.107*lip;
	float talus=1.-smoothstep(14.,42.+18.*patch,p.y);
	slate=mix(slate,vec3(.077,.218,.314),talus*.47);
	slate=dry_colour(slate,stone_marks,vec3(.056,.136,.271),vec3(.977,.737,.37),sunlit);
	float capping=smoothstep(.523,.676,stone_drag+.17*mass_marks.b);
	slate+=vec3(.134,.102,.056)*capping*lip*sunlit;
	if(green<.98 && dist<750. && world_quality>.5){
		vec4 rift=cliff_strokes(p*vec3(.119,.203,.153),wx);
		float grain=broken_edge(rift);
		float weather=1.-smoothstep(364.,742.,dist);
		float lichen=smoothstep(.556,.649,.31*grain+.39*tufts+.30*chips)*crown;
		slate=mix(slate,vec3(.202,.394,.209),lichen*weather*.82);
		slate=dry_colour(slate,rift,vec3(.054,.157,.234),vec3(.818,.772,.542),sunlit*.53);
		if(close>.001){
			vec4 flecks=cliff_strokes(p*.579,wx);
			float mineral=broken_edge(flecks);
			float oxidation=smoothstep(.621,.774,mineral+.22*(chips-.49));
			float cracks=1.-smoothstep(.018,.062,abs(grain-.34-.13*flecks.a));
			slate*=1.+close*(.31*(mineral-.5)-.196*cracks*fine);
			slate=mix(slate,vec3(.58,.357,.201),.47*oxidation*close);
		}
	}
	// Wind rounds gravel along the high-water mark, leaving a narrow dark
	// wet strip. No pure-white painted border between the water and land.
	float datum=12.;
	if(abs(p.x-154.)<27.85 && p.z>=-159. && p.z<=-104.){datum=84.;}
	if(abs(p.x+187.)<13.75 && p.z>=-303. && p.z<=-264.){datum=55.;}
	float bank_y=p.y-datum;
	float shore=1.-smoothstep(.135,.63+.54*bristle+.52*clump,bank_y+.26*(fleck-.5));
	float dry=smoothstep(.016,.316+.245*clump,bank_y+.181*(fleck-.5)+.203*(tufts-.5)+.227*(bristle-.5));
	vec3 sand_col=mix(vec3(.428,.446,.357),vec3(.87,.675,.369),dry);
	sand_col*=.721+.311*fleck+.15*clump+.08*tufts;
	if(shore>.001 && small>.001 && world_quality>.5){
		vec2 stones=brush*vec2(4.35,5.08)+1.4*bristle+.23*fleck;
		float pick=hash21(floor(stones));
		float size=hash21(floor(stones)-831.);
		vec2 hub=.5+.38*vec2(hash21(floor(stones)+6.61)-.5,hash21(floor(stones)+26.7)-.5);
		vec2 away=fract(stones)-hub;
		float width=.122+.181*size;
		float disk=1.-smoothstep(width-.055,width+.055,length(away));
		float dot_rock=disk*smoothstep(.714,.926,pick)*smoothstep(.27,.65,bristle)*(1.-dry*.61);
		vec3 gravel=mix(vec3(.31,.28,.234),vec3(.692,.642,.528),size-away.y*1.7);
		sand_col=mix(sand_col,gravel,dot_rock*(1.-smoothstep(.033,.15,footprint)));
	}
	if(datum>15.){sand_col=mix(vec3(.167,.276,.29),vec3(.558,.56,.365),dry)*(.67+.66*fleck);}
	grass=mix(grass,sand_col,shore);
	float trail=smoothstep(.23,.86,COLOR.r+.17*(bristle-.5)+.17*(clump-.5));
	vec3 soil=mix(vec3(.544,.351,.217),vec3(.824,.632,.322),rake);
	if(close>.001){
		float seed=mix(.5,value_noise(uv*vec2(4.21,6.52)+fleck*.26),fine);
		float needle=mix(.5,value_noise(brush*vec2(9.18,19.83)+vec2(.46*bristle,.36*seed)),1.-smoothstep(.012,.065,footprint));
		float pebble=smoothstep(.626,.877,seed*.67+needle*.33);
		float dapple=(.46*seed+.24*needle+.22*fleck+.08*bristle-.5);
		vec4 fine_paint=brushwork(brush*vec2(.327,.518));
		grass=dry_colour(grass,fine_paint,vec3(.086,.311,.221),vec3(.918,.817,.303),sunlit);
		grass*=1.+close*.31*dapple;
		grass=mix(grass,vec3(.34,.31,.155),close*COLOR.g*COLOR.g*smoothstep(.31,.79,seed)*.68);
		soil*=1.+close*.47*dapple;
		soil=mix(soil,vec3(.678,.598,.503),close*pebble);
		trail=clamp(trail+close*dapple*.43*smoothstep(.015,.18,COLOR.r),0.,1.);
	}
	grass=mix(grass,soil,trail*.88);
	// Contact beneath the moving fields. Let bare paths keep their ochre.
	grass*=1.-(1.-smoothstep(14.,106.,dist))*.22*(1.-shore)*(1.-trail);
	vec3 erosion=vec3(0.);
	if(dist<792. && horizon<.96 && green<.997){
		vec3 cliff=normalize(mix(ridge_n,f,.22));
		float detail=1.-smoothstep(532.,790.,dist);
		vec3 plates;
		vec2 layer=schist_rock(p*vec3(.0163,.019,.0163),cliff,plates);
		vec3 engraved=mix(slate,cleavage(slate,layer,sunlit),.38+.45*smoothstep(.35,.68,joint));
		erosion=plates*.32;
		// Dark narrow seams follow the bedding of each fold. A broken,
		// warm bevel catches the sun, even on a nearly vertical wall.
		float along=p.x*.174+p.z*.122;
		float fault=value_noise(vec2(along,p.y*.038));
		float vein=p.y*.219+.026*p.z-.017*p.x+.38*basalt+.192*fault+.057*(layer.x-.5);
		float w=clamp(footprint*.15,.007,.123);
		float cut=abs(fract(vein)-.5);
		float cleft=(1.-smoothstep(.012,.06+w,cut))*smoothstep(.21,.76,.41*joint+.59*fault);
		float trim=(1.-smoothstep(.016,.094+w,abs(fract(vein+.087)-.5)))*smoothstep(.27,.74,fault);
		engraved*=1.-cleft*.41+trim*.22;
		engraved+=vec3(.104,.068,.025)*trim*sunlit;
		erosion.y+=(trim-cleft)*.27;
		if(dist<245. && world_quality>.5){
			vec3 flake;
			vec2 inclusion=schist_rock(p*vec3(.094,.119,.094),cliff,flake);
			float wear=1.-smoothstep(80.,234.,dist);
			engraved=mix(engraved,cleavage(engraved,inclusion,sunlit),.72*wear);
			erosion+=flake*.33*wear;
		}
		// Thin belts of moss cling to eroded ledges beneath the soil.
		float pad=smoothstep(.40,.67,hf+.18*(layer.x-.5)+.12*(chips-.5));
		float seep=value_noise(vec2(p.x*.716+p.z*.59+.64*joint,p.y*.109));
		pad=max(pad,.74*smoothstep(.12,.73,hf+seep*.515-.13)*smoothstep(.38,.72,fault));
		float moss=pad*smoothstep(.39,.62,.48*clump+.25*layer.x+.27*seep+.12*(rake-.5));
		engraved=mix(engraved,mix(vec3(.056,.2,.187),vec3(.386,.54,.162),layer.x),.72*moss);
		engraved*=.83+.17*smoothstep(.0,1.96,bank_y+.39*fleck);
		slate=mix(slate,engraved,detail);
		erosion*=detail*(1.-green);
	}
	if(close>.001){
		// Pebble beds and gravel in the tracks share the same mineral.
		vec4 grit=texture(schist,p.xz*.58+vec2(.17,.4));
		float gravel=max(shore*.26,trail);
		grass*=1.+close*(grit.b-.47)*(.21+.29*gravel);
		grass*=1.-close*gravel*(1.-grit.a)*.32;
		erosion+=vec3(grit.r-.5,0.,grit.g-.5)*green*close*(.12+.32*gravel);
	}
	vec3 col=mix(slate,grass,green);
	// Broad ambient shelter and object contact, independent of the moving sun.
	vec2 atlas_uv=(p.xz+704.)/vec2(2420.,1408.);
	float shade=pow(1.-texture(shelter,atlas_uv).r,1.81)*(1.-horizon);
	shade*=mix(.52,1.,world_quality);
	col*=vec3(1.)-shade*vec3(.468,.389,.286);
	float lit=mix(sunlight.x,smoothstep(.23,.71,sunlight.x+.148*(dragged-.48)),.7);
	vec3 skylight=mix(vec3(.063,.151,.337),vec3(.039,.274,.312),green);
	vec3 cloudy=mix(skylight,col*vec3(.81,.914,1.),.78);
	col=mix(cloudy,col,lit);
	col+=vec3(.005,.014,.026)*(1.-lit)*green;
	col+=vec3(.046,.051,.041)*(1.-lit)*green*shore;
	// The hole in the cloud deck lights the crest first, leaving amber
	// filaments over the grass instead of a uniform gold carpet in rain.
	float rainshaft=sunlight.y*(.66+.48*smoothstep(.19,.8,.68*patch+.32*clump));
	col=mix(col,col*vec3(.59,.72,.897)+rainshaft*mix(vec3(.176,.144,.102),vec3(.302,.258,.118),green),world_storm);
	float snow=smoothstep(232.,323.,p.y+clump*35.-stony*41.);
	vec3 glacis=mix(vec3(.138,.36,.549),vec3(.882,.922,.88),snow);
	col=mix(col,glacis,horizon*(.52+.47*snow));
	ALBEDO=paint(col);
	ROUGHNESS=.95;
	vec3 face=normalize((VIEW_MATRIX*vec4(f,0.)).xyz);
	vec3 gravity=(VIEW_MATRIX*vec4(0.,1.,0.,0.)).xyz;
	float relief=.16*(stone_drag-.48)+.119*(chips-.48)+.074*(fleck-.5);
	NORMAL=normalize(mix(NORMAL,face,.013+.034*stony+.023*horizon)+gravity*relief*stony*(1.-.7*horizon));
	NORMAL=normalize(NORMAL+mat3(VIEW_MATRIX)*erosion);
	EMISSION=paint(vec3(.72,.502,.216))*rainshaft*world_storm*(.123+.315*green)*(.63+.37*lit);
	EMISSION+=paint(vec3(.038,.054,.072))*(1.-lit)*(.81-.67*world_night);
	float reflected=1.-smoothstep(.18,.67,sunlit);
	EMISSION+=paint(vec3(.042,.073,.092))*reflected*(1.-world_night);
	if(bank_y<.03 && dist<285.){
		float depth=-bank_y;
		float sand=.51*fleck+.32*bristle+.17*tier;
		float blue=smoothstep(0.,11.,depth);
		vec3 silt=mix(vec3(.569,.539,.391),vec3(.076,.302,.327),blue);
		silt=mix(silt,vec3(.161,.42,.346),smoothstep(.61,.94,sand)*blue);
		silt*=.72+.44*sand;
		float lace=water_caustic(p,TIME)*close*fine;
		vec3 seabed=mix(col,silt,smoothstep(.0,.63,depth));
		ALBEDO=paint(seabed);
		EMISSION+=paint((silt*.39+vec3(.079,.264,.216)*lace)*(.71+.29*lit))*smoothstep(.07,.82,depth);
	}
	float remote=smoothstep(762.,1720.,dist);
	vec3 mist=mix(vec3(.387,.658,.839),vec3(.11,.18,.31),max(world_storm,world_night));
	vec2 direction=p.xz-CAMERA_POSITION_WORLD.xz;
	float sunward=dot(direction/max(.001,length(direction)),normalize(world_sun_dir.xz));
	float dawn=smoothstep(.04,.31,world_sun_dir.x)*world_dusk*(1.-world_night);
	vec3 blush=mix(vec3(.746,.526,.523),vec3(.439,.568,.753),dawn*(1.-smoothstep(-.61,.71,sunward)));
	mist=mix(mist,blush,world_dusk);
	float mountain_light=clamp(dot(normalize(mix(f,ridge_n,.93*horizon)),world_sun_dir),0.,1.);
	float alpine=smoothstep(142.,386.,p.y);
	EMISSION+=paint(mist)*remote*(.673+.119*mountain_light-.109*alpine);
	EMISSION+=paint(vec3(.151,.145,.116))*mountain_light*alpine*remote*(1.-world_night);
	EMISSION+=paint(vec3(.106,.133,.179))*world_storm*mountain_light*alpine*remote;
	if(horizon>.5 && world_storm>.001){
		// Near ramparts stay cobalt; the farther slope receives a diffuse
		// violet scattering layer. Base both on the real stitched rim.
		float reach=max(max(-704.-p.x,p.x-1716.),abs(p.z)-704.);
		float mantle=smoothstep(632.,1048.,reach+63.*(patch-.5));
		float above=smoothstep(145.,296.,p.y+13.*(clump-.5));
		float shield=1.-smoothstep(.0,.68,ridge_n.y);
		float source=smoothstep(-.67,.67,sunward);
		float crest=smoothstep(.22,.836,mountain_light+.27*(patch-.5)-.12*shield);
		float bands=smoothstep(.245,.765,.63*patch+.243*clump+.127*tier);
		float etched=.28+.38*bands+.42*crest;
		vec3 haze=vec3(.123,.078,.199)*mantle*(.53+.47*above)*(.683+.317*source);
		vec3 glint=mix(vec3(.014,.033,.062),vec3(.121,.135,.174),crest);
		float thread=pow(max(.0,sunward),3.)*crest*above;
		vec3 scatter=haze+glint*etched*above*(.47+.53*source)+vec3(.074,.042,.009)*thread;
		EMISSION+=paint(scatter)*world_storm;
	}
	ALBEDO*=1.-remote*.685;
}
