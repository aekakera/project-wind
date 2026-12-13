shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix, shadows_disabled;

// A glaze over the lit skin. Source UVs follow the real joints. The
// sun-facing flecks catch light in a bank while the pigment stays in place.
global uniform vec3 world_sun_dir;
global uniform float world_night;
global uniform float world_storm;
global uniform float world_dusk;
global uniform float world_quality;
uniform sampler2D skin_map : source_color, filter_linear_mipmap_anisotropic, repeat_disable, hint_default_white;
uniform bool mapped = true;
uniform bool vane = false;
uniform bool hood = false;
uniform bool covert = false;
uniform bool lining = false;
uniform float damp = 0.0;

float grain(vec2 p) {
	vec3 a = fract(vec3(p.xyx) * vec3(.1031, .1030, .0973));
	a += dot(a, a.yzx + 33.33);
	return fract((a.x + a.y) * a.z);
}

float mark(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(grain(i), grain(i + vec2(1.,0.)), f.x),
		mix(grain(i + vec2(0.,1.)), grain(i + vec2(1.,1.)), f.x), f.y);
}

void fragment() {
	vec3 n = normalize(NORMAL);
	if (!FRONT_FACING) {
		n = -n;
	}
	vec3 sun = normalize((VIEW_MATRIX * vec4(world_sun_dir, 0.)).xyz);
	float incidence = dot(n, sun);
	float silhouette = 1. - abs(dot(n, VIEW));
	float day = (1. - world_night) * (1. - .76 * world_storm);
	// Each row of the falcon atlas has a different grain. The split
	// direction is on the vane shaft. Body and hood use shorter dabs.
	vec2 cell = fract(UV * vec2(8.,4.));
	float split = abs(cell.x * 2. - 1.);
	vec2 paint = UV;
	if (vane || covert) {
		paint.y += .037 * split;
	} else {
		paint.x += .27 * UV.y;
	}
	// Remiges share eight atlas columns. An additional per-feather seed
	// keeps neighbouring strokes independent in the open or folded wing.
	paint += UV2.xx * vec2(.118, .173);
	vec2 paper = paint * (vane ? vec2(24.,12.) : vec2(31.,18.));
	float footprint = max(length(dFdx(paper)), length(dFdy(paper)));
	float detail = 1. - smoothstep(.12, .65, footprint);
	float broad = 1. - smoothstep(.36, 1.08, footprint);
	float dab = mark(paper);
	float rag = mix(.5,mark(paper * vec2(2.77,1.63) + vec2(6.7,1.8)),detail);
	float strand = .5;
	if (world_quality > .1 && detail > .001) {
		strand = mark(paper * vec2(7.7, 2.09) + vec2(1.2, 9.5));
	}
	float bristle = mix(.5, strand, detail);
	float pigment = mix(.5, mix(dab, rag, .29), broad) + .11 * (bristle - .5);
	float fleck = smoothstep(.56, .76, pigment);
	float scratch = smoothstep(.70, .83, bristle) * smoothstep(.38, .62, dab);
	vec3 source = texture(skin_map, UV).rgb;
	if (!OUTPUT_IS_SRGB) {
		source = pow(max(source, vec3(.00001)), vec3(.454545));
	}
	float tone = mapped ? dot(source, vec3(.28,.61,.11)) : (hood ? .128 : .236);
	// Keep the peregrine's moustache and the narrow transverse bars of
	// its chest and underwing. Break the transition with dry brush ends.
	float chalk = smoothstep(.401, .538, tone + .077 * (pigment - .5));
	float plane = incidence + .26 * (pigment - .5);
	float wash = .65 * smoothstep(-.36, .34, plane) + .35 * smoothstep(.28,.65,plane);
	float dark = smoothstep(.11,.35,tone);
	float value = clamp(.20 * dark + .54 * wash + .26 * pigment, 0., 1.);
	vec3 dusk_blue = mix(vec3(.076,.124,.235), vec3(.168,.290,.433), .76 * dark);
	vec3 sky_blue = mix(vec3(.241,.376,.556), vec3(.384,.611,.748), .75 * dark);
	vec3 navy = mix(dusk_blue, sky_blue, value);
	navy *= mix(.87, 1.05, smoothstep(.22,.74,pigment));
	navy += vec3(.042,.065,.080) * (fleck + .65 * scratch) * (.44 + wash);
	if (covert) {
		navy += vec3(.046,.065,.070) * (.43 + wash);
	} else if (vane) {
		navy *= vec3(.84,.89,.95);
	}
	if (hood) {
		navy *= vec3(.56,.60,.72);
	} else if (lining) {
		navy *= vec3(.68,.77,.83);
	}
	// Break up the breast's horizontal bars into scalloped feather rows.
	// UV.x wraps around the neck, UV.y runs from the bill to the vent.
	float bib = 0.;
	float shade = 0.;
	float scallop = 0.;
	float throat = 0.;
	if (mapped && !vane && !covert) {
		bib = (1. - smoothstep(.16,.29,abs(UV.x-.5))) * smoothstep(.056,.18,UV.y);
		vec2 tract = UV * vec2(26., 49.);
		tract += vec2(.42,.28) * (dab-.5);
		tract.x += .46 * floor(tract.y);
		vec2 lock = fract(tract);
		float shaft = abs(lock.x - .5) * 2.;
		float tuft = lock.y + .40 * shaft*shaft + .15 * (bristle-.5);
		float fade = 1.-smoothstep(.2,.69,max(fwidth(UV.x)*26.,fwidth(UV.y)*49.));
		scallop = (smoothstep(.56,.89,tuft) - smoothstep(.93,1.04,tuft)) * fade;
		shade = bib * (smoothstep(.31,.44,UV.y)*.15 + .36 * smoothstep(.066,.216,abs(UV.x-.5)));
		throat = (1.-smoothstep(.026,.106,abs(UV.x-.5))) * (1.-smoothstep(.15,.256,UV.y));
		navy *= 1. - .22 * scallop;
	}
	float light = clamp(.15 + .61 * wash + .44*(pigment-.5) - shade - .25 * throat, .0,1.);
	vec3 buff = mix(vec3(.354,.315,.321), vec3(.872,.702,.468), light);
	buff += vec3(.064,.055,.038) * (fleck + .35 * scratch);
	buff *= 1. - .139 * scallop * bib;
	vec3 color = mix(navy, buff, chalk);
	color*=mix(vec3(.76,.815,.90),vec3(1.),chalk);
	if (!vane && !covert && UV2.y>.001) {
		float nib = smoothstep(.54,.91,UV2.y);
		color *= .86+.16*nib+.083*(UV2.x-.5);
		color += vec3(.064,.062,.047)*nib*fleck;
	}
	// A broken primrose margin, a darker overlapping edge and one
	// narrow light stroke on the quill. Avoid hard lines on the torso.
	float edge = 0.;
	if (vane || covert) {
		float nib = cell.y + .053 * (pigment - .5);
		float rim = smoothstep(.817, .956, nib);
		float side = smoothstep(.85, .966, split) * smoothstep(.26,.64,cell.y);
		float quill = 1. - smoothstep(.013, .066 + .45 * fwidth(split), split);
		float fuzz = (1.-smoothstep(.0,.11,abs(nib-.85))) * detail;
		float barbs = mark(vec2(8.7*cell.x, 23.*nib - 4.1*split)+19.*UV2.xx);
		float lobe = smoothstep(.21,.90,cell.y);
		float plane_shift = .90 + .20*UV2.x + .092*(barbs-.5)*detail;
		color *= plane_shift * (1. - .257 * side * (1. - rim));
		color *= mix(.74, 1.05, lobe) - .156*fuzz;
		color += vec3(.102,.132,.148) * quill * (.48 + .52 * pigment) * detail;
		edge = (covert ? .54 : 1.) * max(rim, side * .32 * detail);
		color += vec3(.067,.082,.094) * rim * (1. - chalk);
	}
	float graze = smoothstep(.788,.979,silhouette + .09 * (pigment - .5));
	float copper = smoothstep(.49,.81,plane) * (.31 * fleck + .17 * scratch);
	float facing = smoothstep(-.36, .62, incidence + .13 * (rag - .5));
	float scuff = .29 + .71 * smoothstep(.19,.62,pigment);
	float gilt = max(graze * (.17 + .73 * facing), edge * (.31 + .65 * facing)) * scuff;
	gilt = clamp(gilt + copper * (.31 + .69 * max(edge,graze)),0.,1.) * day;
	vec3 amber = mix(vec3(.96,.717,.394), vec3(1.,.922,.70), smoothstep(.29,.80,pigment));
	amber = mix(amber, vec3(1.,.626,.309), world_dusk * .41);
	color = mix(color, amber, gilt * (1. - .77 * chalk));
	color *= mix(vec3(1.), vec3(.71,.81,.94), world_storm);
	color *= mix(vec3(1.), vec3(.38,.51,.73), world_night);
	color *= mix(vec3(1.), vec3(.73,.82,.91), damp);
	color += vec3(.064,.091,.119) * damp * day * scratch;
	ALBEDO = OUTPUT_IS_SRGB ? color : pow(max(color,vec3(0.)), vec3(2.2));
	// Leave room for the original lit skin, cast shadows and wet sheen.
	ALPHA = clamp(.745 + .15 * gilt + .135 * chalk - .086 * damp - .085 * world_night, .5, .94);
}
