extends Node3D
## Trace the actual 12 m contour. Accrete gravel at the downstream shoulder
## of a headstone, with bent reeds taking root in its sheltered backwater.
const BRUSH=preload("res://assets/terrain/gouache.gd")
var land:Node3D
var rng:=RandomNumberGenerator.new()
var batches:Dictionary={}
var models:Array[ArrayMesh]=[]
var solid:=PackedVector3Array()
var silt:=ShaderMaterial.new()
var _v:=PackedVector3Array()
var _c:=PackedColorArray()
var _n:=PackedVector3Array()
var detail:Array[MultiMeshInstance3D]=[]
var groups:=0

func _ready()->void:
	land=get_node("../Terrain")
	rng.seed=17736
	silt.shader=preload("res://shaders/shore.gdshader")
	BRUSH.bind(silt)
	# Reuse the game's native rounded stone geometry. Material and distribution
	# differ from the small isolated pebbles carried by the water grid.
	var mason:=preload("res://assets/terrain/riffles.gd").new()
	models.append(mason._model(0,silt))
	models.append(mason._model(1,silt))
	_reeds()
	# Interpolate crossing edges in the source field. Two sampled grid lines
	# out of three are skipped to keep clusters well separated.
	var data:PackedFloat32Array=land.get("_atlas")
	for j in range(4,509,2):
		for i in range(4,876,2):
			var k:=(i+881*j)*4
			var h:=data[k]-12.
			if absf(h)>1.65:continue
			var a:=data[k+8]-12.
			var b:=data[k+7048]-12.
			if h*a>0. and h*b>0.:continue
			var q:=Vector2(i*2.75-704.,j*2.75-704.)
			var rise:=Vector2(a-h,b-h)
			if rise.length()>.0 and rise.length()<3.35:
				if h*a<=0. and absf(a-h)>.001:
					q.x+=5.5*h/(h-a)
				elif h*b<=0. and absf(b-h)>.001:
					q.y+=5.5*h/(h-b)
				else:continue
				_bar(q,rise.normalized())
	for key:Vector3i in batches:
		var list:Array=batches[key]
		var multi:=MultiMesh.new()
		multi.transform_format=MultiMesh.TRANSFORM_3D
		multi.use_custom_data=true
		multi.mesh=models[key.z]
		multi.instance_count=list.size()
		for i in list.size():
			multi.set_instance_transform(i,list[i][0])
			multi.set_instance_custom_data(i,list[i][1])
		var patch:=MultiMeshInstance3D.new()
		patch.multimesh=multi
		patch.visibility_range_end=215. if key.z==2 else 365.
		patch.visibility_range_end_margin=32.
		patch.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if key.z==2 else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		add_child(patch)
		detail.append(patch)
	if not solid.is_empty():
		var bank:=StaticBody3D.new()
		var body:=CollisionShape3D.new()
		var shape:=ConcavePolygonShape3D.new()
		shape.set_faces(solid)
		shape.backface_collision=true
		body.shape=shape
		bank.add_child(body)
		add_child(bank)
	print("BANKS bars=",groups," batches=",batches.size()," collision=",solid.size()/3)

func _bar(p:Vector2,inland:Vector2)->void:
	var shelter:=.52+.27*sin(p.x*.109+p.y*.126)+.21*cos(p.y*.251-p.x*.06)
	if rng.randf()>.29+shelter*.71 or land.trail_at(p.x,p.y)>.15:return
	if absf(land.water_at(p.x,p.y)-12.)>.02:return
	if land.is_ford(p.x,p.y):return
	var tangent:=Vector2(-inland.y,inland.x)
	if tangent.y<0.:tangent=-tangent
	var scale_m:=rng.randf_range(.42,1.35)
	var color:=rng.randf()
	groups+=1
	for j in 17:
		var t:=float(j)/17.
		var q:=p+tangent*scale_m*(4.7*t+rng.randf_range(-.65,.65))
		q+=inland*scale_m*(rng.randf_range(-1.,1.)+.46*sin(5.*t))
		var y:float=land.height_at(q.x,q.y)
		if y<11.63 or y>12.98:continue
		var r:=scale_m*pow(1.-t,1.8)*rng.randf_range(.14,.55)+.06
		if j==0:r=.83*scale_m
		if y+r*.6<11.94:continue
		var h:=r*rng.randf_range(.41,.72)
		var rot:=Basis(Vector3.UP,-tangent.angle()+rng.randf_range(-.53,.53))
		var tr:=Transform3D(rot*Basis.from_scale(Vector3(r,h,r*.73)),Vector3(q.x,y-.052,q.y))
		_add(0 if r>.39 else 1,tr,color)
		if h>.205:
			for v:Vector3 in models[0].get_faces():
				solid.append(tr*v)
	if shelter>.38:
		for j in 9:
			var q:=p+tangent*rng.randf_range(-2.7,1.4)+inland*rng.randf_range(-.5,1.18)
			var y:float=land.height_at(q.x,q.y)
			if y<11.68 or y>12.54:continue
			var h:=rng.randf_range(.54,1.38)*(.42+.88*shelter)
			_add(2,Transform3D(Basis(Vector3.UP,rng.randf()*TAU).scaled(Vector3(.76,h,.76)),Vector3(q.x,y-.06,q.y)),color)

func _add(kind:int,tr:Transform3D,tint:float)->void:
	var key:=Vector3i(floori(tr.origin.x/220.),floori(tr.origin.z/220.),kind)
	if not batches.has(key):batches[key]=[]
	batches[key].append([tr,Color(tint,rng.randf(),float(kind)*.5,1.)])

func _leaf(a:Vector3,b:Vector3,c:Vector3,col:Color)->void:
	for p in [a,b,c]:
		_v.append(p)
		_n.append(Vector3.UP)
		_c.append(col)

func _reeds()->void:
	for k in 19:
		var dir:=Vector3.FORWARD.rotated(Vector3.UP,k*2.4)
		var start:=dir*rng.randf_range(.04,.46)
		var h:=rng.randf_range(.56,1.24)
		var width:=dir.cross(Vector3.UP)*rng.randf_range(.018,.049)
		var root:=start-Vector3.UP*.39
		var bend:=start+Vector3.UP*h*.58+dir*.14
		var top:=start+Vector3.UP*h+dir*rng.randf_range(.21,.56)
		var tint:=Color("#1b6960").lerp(Color("#b8c848"),rng.randf())
		_leaf(root-width,root+width,bend+width,tint)
		_leaf(root-width,bend+width,bend-width,tint)
		_leaf(bend-width,bend+width,top,tint.lightened(.12))
		if k%4==0:
			var head:=top+Vector3.UP*.115+dir*.04
			for axis:Vector3 in [Vector3.RIGHT,Vector3.FORWARD]:
				_leaf(top,head-axis*.038,head+axis*.038,Color("#de8137"))
				_leaf(head-axis*.038,head+axis*.038,head*2.-top,Color("#ffd983"))
	var a:=[]
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX]=_v
	a[Mesh.ARRAY_COLOR]=_c
	a[Mesh.ARRAY_NORMAL]=_n
	var mesh:=ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,a)
	mesh.surface_set_material(0,silt)
	models.append(mesh)

func set_quality(high:bool)->void:
	for patch in detail:
		var reeds:=patch.multimesh.mesh==models[2]
		patch.visibility_range_end=(215. if reeds else 365.) if high else (86. if reeds else 176.)
