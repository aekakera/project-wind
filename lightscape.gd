extends Node3D
## Surface lighting beyond the single directional light. These effects also
## travel with world.tscn and do not depend on the presence of a player/camera.
const VEIL:=preload("res://shaders/air_veil.gdshader")
const GLINT:=preload("res://shaders/air_glints.gdshader")
const SHAFT:=preload("res://shaders/air_shafts.gdshader")
const FIRE:=preload("res://shaders/air_fire.gdshader")
var land:Node3D
var monuments:Node3D
var rng:=RandomNumberGenerator.new()
var premium:Array[Node3D]=[]
var lamps:Array[OmniLight3D]=[]
var hearth:OmniLight3D
var lamp_gain:=0.22
var clock:=0.0

func _ready() -> void:
	land=get_node("../Terrain")
	monuments=get_node("../Landmarks")
	rng.seed=401307
	_atmosphere()
	_pools()
	_cloud_shelves()
	_air_fronts()
	_rim_clouds()
	set_weather({ "night":0.0,"storm":0.0,"dusk":0.0 })

func _card(rows:Array, p:Vector3, width:float, height:float, tint:Color, opacity:float) -> void:
	var basis:=Basis.from_scale(Vector3(width,height,width))
	rows.append([Transform3D(basis,p),Color(tint,opacity)])

func _layer(title:String, shader:Shader, rows:Array, margin:float, enhanced:=true) -> void:
	if rows.is_empty():
		return
	var plane:=QuadMesh.new()
	plane.size=Vector2.ONE
	var pigment:=ShaderMaterial.new()
	pigment.shader=shader
	plane.material=pigment
	var instances:=MultiMesh.new()
	instances.transform_format=MultiMesh.TRANSFORM_3D
	instances.use_colors=true
	instances.mesh=plane
	instances.instance_count=rows.size()
	var transforms:Array[Transform3D]=[]
	var colours:=PackedColorArray()
	for i in rows.size():
		var tr:Transform3D=rows[i][0]
		var col:Color=rows[i][1]
		instances.set_instance_transform(i,tr)
		instances.set_instance_color(i,col)
		transforms.append(tr)
		colours.append(col)
	# The dummy display driver does not retain MultiMesh's native buffer.
	if DisplayServer.get_name()=="headless":
		instances.set_meta("qa_transform",transforms)
		instances.set_meta("qa_color",colours)
	var clouds:=MultiMeshInstance3D.new()
	clouds.name=title
	clouds.multimesh=instances
	clouds.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	clouds.extra_cull_margin=margin
	add_child(clouds)
	if enhanced:
		premium.append(clouds)

func _f(low:float,high:float) -> float:
	return rng.randf_range(low,high)

func _rim_clouds()->void:
	# Rolling cloud banks outside the flight envelope. Leave broad open
	# saddles rather than tracing the four sides of the height map.
	rng.seed=18414
	var foam:Array=[]
	for i in 78:
		var a:=TAU*i/78.
		var along:=Vector2(cos(a),sin(a))
		var scale_m:=1./maxf(absf(along.x)/1210.,absf(along.y)/704.)
		var rim:=Vector2(506.,0.)+along*scale_m
		var tide:=.52+.28*sin(9.*a)+.20*cos(13.*a+1.6)
		if tide<.22:continue
		var height:=maxf(48.,float(land.surface_at(rim.x,rim.y)))+tide*63.
		for j in 6:
			var q:=rim+along*_f(75.,249.)+along.orthogonal()*_f(-111.,111.)
			var w:=_f(145.,348.)
			var p:=Vector3(q.x,height+_f(-40.,64.)+j*8.,q.y)
			_card(foam,p,w,w*_f(.25,.55),Color.WHITE,_f(.42,.79))
	_layer("CloudReef",preload("res://shaders/breakers.gdshader"),foam,240.,false)

func _at(x:float,z:float) -> Vector3:
	return Vector3(x,float(land.call("surface_at",x,z)),z)

func _atmosphere() -> void:
	var plumes:Array=[]
	var mist:Array=[]
	var columns:Array=[]
	# The two falls have separate, bright spray strata at their feet.
	for f:Vector3 in [Vector3(154,12,-93),Vector3(-187,12,-253)]:
		var factor:=1.0 if f.x>0 else 0.62
		for i in 15:
			var p:=f+Vector3(_f(-12,12),_f(.7,4.7),_f(.2,9.0))*factor
			_card(plumes,p,_f(11,26)*factor,_f(5,16)*factor,Color("#d4f8ff"),_f(.065,.16))
	_layer("CascadeSpray",VEIL,plumes,22.)
	for i in 24:
		var z:=_f(-546.,481.)
		var x:=float(land.call("river_center",z))+_f(-15.,15.)
		_card(mist,_at(x,z)+Vector3.UP*_f(2.4,6.1),_f(41,103),_f(6,14),Color("#8bc6d1"),_f(.072,.18))
	for i in 74:
		var x:=_f(749.,1560.)
		var z:=_f(-550.,557.)
		var foot:=_at(x,z)
		if foot.y>=118.:
			continue
		_card(mist,foot+Vector3.UP*_f(1.,4.7),_f(32.,87.),_f(5.,13.),Color("#78aab1"),_f(.13,.25))
	_layer("GroundMist",VEIL,mist,55.)
	# Groups of narrow, irregular beams rather than giant opaque cones.
	for centre:Vector2 in [Vector2(210,-310),Vector2(730,133),Vector2(837,-219),Vector2(944,36),
		Vector2(1100,-146),Vector2(1207,-243),Vector2(1362,242),Vector2(1072,379),
		Vector2(1431,-51),Vector2(1011,-321),Vector2(1331,35),Vector2(957,230)]:
		for i in 16:
			var p2:=centre+Vector2.from_angle(_f(0.,TAU))*_f(3.,61.)
			var p:=_at(p2.x,p2.y)
			var radius:=_f(2.4,8.5)
			if i%6==0:
				radius*=1.83
			_card(columns,p-Vector3.UP*2.7,radius,_f(14.5,35.),Color("#ffe6a3"),_f(.074,.21))
	_layer("CanopyRays",SHAFT,columns,98.)

func _lamp(title:String, at:Vector3, tint:Color, radius:float, gain:float) -> OmniLight3D:
	var light:=OmniLight3D.new()
	light.name=title
	light.position=at
	light.light_color=tint
	light.omni_range=radius
	light.omni_attenuation=1.6
	light.light_specular=.32
	light.shadow_enabled=false
	light.distance_fade_enabled=true
	light.distance_fade_begin=maxf(52.,radius*7.)
	light.distance_fade_length=35.
	light.set_meta("energy",gain)
	lamps.append(light)
	add_child(light)
	return light

func _pools() -> void:
	var glints:Array=[]
	var flames:Array=[]
	var ring:=monuments.get_node_or_null("observatory") as Node3D
	if ring:
		for i in 84:
			if i>=6 and i<17:
				continue
			var a:=float(i)*TAU/84.
			for sign_z in [-1.,1.]:
				var p:=ring.transform*Vector3(19.67*cos(a),27.+19.67*sin(a),1.26*float(sign_z))
				_card(glints,p,7.6,7.6,Color("#2bceff"),.17)
		var skyline:=ring.get_node_or_null("Skyline") as Node3D
		if skyline:
			var crystal:=ring.transform*(skyline.position-Vector3.UP*65.6)
			_card(glints,crystal,25.,25.,Color("#1a80ff"),.61)
			_card(glints,crystal,8.3,8.3,Color("#6cfaff"),.74)
			_lamp("ZenithLight",crystal,Color("#52cfff"),18.,2.34)
		_lamp("ArchLight",ring.transform*Vector3(0,8.6,1.52),Color("#65eaff"),13.,1.46)
	var camp:=monuments.get_node_or_null("camp") as Node3D
	if camp:
		var embers:=camp.transform*Vector3(1.65,.18,.85)
		for j in 9:
			var offset:=Vector3(_f(-.29,.29),_f(0.,.12),_f(-.26,.26))
			_card(flames,embers+offset,_f(.38,.76),_f(.67,1.42),Color.WHITE,1.0)
		_card(glints,embers+Vector3.UP*.38,3.8,3.8,Color("#ff962a"),.69)
		hearth=_lamp("Hearth",embers+Vector3.UP*.82,Color("#ff862e"),7.5,2.31)
	var tree:=monuments.get_node_or_null("redheart") as Node3D
	if tree:
		for off:Vector3 in [Vector3(0,3.65,-4.27),Vector3(-3.15,6.1,-6.71),Vector3(3.17,7.61,-6.3)]:
			var p:=tree.transform*off
			_card(glints,p,12.4,12.4,Color("#fe4628"),.31)
			_card(glints,p,3.35,3.35,Color("#ffcd84"),.62)
			_lamp("SapAmber",p,Color("#fb6332"),10.7,1.47)
	var shelter:=monuments.get_node_or_null("whisper") as Node3D
	if shelter:
		var point:=shelter.transform*Vector3(3.8,2.45,-1.6)
		_card(glints,point,4.6,4.6,Color("#ffbf44"),.61)
		_lamp("FordLantern",point,Color("#ffb458"),8.65,2.11)
	_layer("BeaconHalos",GLINT,glints,16.,false)
	_layer("Cinders",FIRE,flames,2.,false)

func set_quality(high:bool) -> void:
	for node in premium:
		node.visible=high
	for light in lamps:
		light.visible=high or light==hearth

func set_weather(state: Dictionary) -> void:
	lamp_gain=.18+state.storm*.68+state.night*.91+state.dusk*.44
	for lamp in lamps:
		lamp.light_energy=lamp_gain*float(lamp.get_meta("energy"))

func _process(dt:float) -> void:
	clock+=dt
	if hearth:
		hearth.light_energy=lamp_gain*(2.08+.32*sin(7.43*clock)+.11*sin(13.71*clock))

func _cloud_shelves() -> void:
	var rows:Array=[]
	# Broken banks hug the headlands. Gaps along the valley and over the
	# lake deliberately leave a corridor of open sky on the initial heading.
	rng.seed=160849
	for centre:Vector3 in [Vector3(-410,203,-496),Vector3(-605,241,185),
		Vector3(315,179,-386),Vector3(553,197,-31),Vector3(-284,173,350),
		Vector3(752,264,-573),Vector3(801,156,382),Vector3(935,213,68),
		Vector3(1203,238,-432),Vector3(1440,211,438),Vector3(1580,309,-365),
		Vector3(1835,192,-91),Vector3(513,237,705),Vector3(-18,186,-776)]:
		for i in 7:
			var p:=centre+Vector3(_f(-107.,107.),_f(-14.,22.),_f(-61.,61.))
			var span:=_f(113.,279.)
			_card(rows,p,span,span*_f(.16,.33),Color.WHITE,_f(.16,.355))
	_layer("CloudShelves",preload("res://shaders/stratus.gdshader"),rows,179.)

func _air_fronts() -> void:
	# Hand-placed corridors separate successive terraces in the aerial view.
	# Foreground ribbons disappear before they could obscure the bird.
	var sea:Array=[]
	var dawn:Array=[]
	var gold:Array=[]
	var foam:Array=[]
	rng.seed=160850
	for centre:Vector3 in [Vector3(-363,187,-27),Vector3(-177,143,-282),
		Vector3(242,155,27),Vector3(375,187,-202),Vector3(-264,212,-558),
		Vector3(199,195,-579),Vector3(701,169,74),Vector3(1009,170,-184),
		Vector3(1380,215,-382),Vector3(1608,195,286),Vector3(-552,188,425)]:
		for i in 6:
			var p:=centre+Vector3(_f(-82.,82.),_f(-16.,18.),_f(-60.,60.))
			var span:=_f(145.,281.)
			_card(sea,p,span,span*_f(.196,.385),Color.WHITE,_f(.216,.496))
	_layer("LowClouds",preload("res://shaders/stratus.gdshader"),sea,220.)
	for centre:Vector3 in [Vector3(-243,45,-208),Vector3(-122,27,-304),
		Vector3(-223,52,-478),Vector3(175,63,-206),Vector3(301,108,-308),
		Vector3(-282,84,86),Vector3(-475,145,-253),Vector3(31,35,-383),
		Vector3(933,87,63),Vector3(1087,71,-228),Vector3(1203,96,118),
		Vector3(1358,69,279),Vector3(1497,120,105),Vector3(1622,144,-229)]:
		for i in 4:
			var p:=centre+Vector3(_f(-53.,53.),_f(-15.,12.),_f(-34.,34.))
			p.y=maxf(p.y,float(land.call("surface_at",p.x,p.z))+3.5)
			var span:=_f(98.,234.)
			_card(dawn,p,span,span*_f(.088,.18),Color("#8bc5dd"),_f(.10,.19))
	_layer("ShelfMist",VEIL,dawn,166.)
	for centre:Vector3 in [Vector3(-216,44,-155),Vector3(-133,35,-128),
		Vector3(-36,28,-141),Vector3(59,47,-199),Vector3(124,76,-226),
		Vector3(212,91,-215),Vector3(305,112,-248),Vector3(435,130,-154),
		Vector3(846,89,-108),Vector3(1084,73,-194),Vector3(1241,98,-209)]:
		for i in 3:
			var p:=centre+Vector3(_f(-49.,49.),_f(-5.,9.),_f(-24.,25.))
			p.y=maxf(p.y,float(land.call("surface_at",p.x,p.z))+3.)
			var span:=_f(128.,239.)
			_card(gold,p,span,span*_f(.19,.317),Color.WHITE,_f(.126,.237))
	_layer("Sunbreak",preload("res://shaders/sunbreak.gdshader"),gold,162.)
	for f:Vector3 in [Vector3(154,12,-93),Vector3(-187,12,-253)]:
		var factor:=1.0 if f.x>0 else 0.62
		for i in 14:
			var movement:=_f(0.,1.)
			var p:=f+Vector3(_f(-7,12)+movement*12.,_f(2.5,13.7)+movement*6.,_f(1.7,9.)+movement*6.)*factor
			_card(foam,p,_f(14,32)*factor,_f(8,21)*factor,Color("#d1ecf5"),_f(.125,.27))
	_layer("CascadeDrift",VEIL,foam,36.)
