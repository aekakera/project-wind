extends RefCounted
## Low water-worn stones and pockets of young rushes. A marker on the
## corresponding water vertex lets moving foam bend around real geometry,
## without a new full-map texture, a viewport, or a per-rock draw call.
const FRINGE:=preload("res://assets/terrain/shingle.gdshader")
const SHOWER:=preload("res://assets/terrain/shower.gdshader")
const NONE:=Color(0,0,0,0)
var _markers:Dictionary={}
var _groups:Dictionary={}
var _v:=PackedVector3Array()
var _n:=PackedVector3Array()
var _c:=PackedColorArray()
var _rng:=RandomNumberGenerator.new()
var _count:=[0,0,0]

func _range(a:float,b:float) -> float:
	return _rng.randf_range(a,b)

func mark(map:Node3D,i:int,j:int) -> Color:
	var site:=i+j*881
	if _markers.has(site):
		return _markers[site]
	_markers[site]=NONE
	# Keep the visual ford and trail unimpeded. Stay out of the landing
	# pools' aeration band and anchor each cluster in the actual shallows.
	var code:=(i*89+j*131+i*j*3)%701
	var x:=i*2.75-704.+float(code%23-11)*.033
	var z:=j*2.75-704.+float((code/23)%23-11)*.034
	var y:=float(map.call("height_at",x,z))
	if y<11.729 or y>11.981 or float(map.call("trail_at",x,z))>.068:
		return NONE
	if (absf(x-154.)<17. and z< -79. and z> -161.) or (absf(x+187.)<9. and z< -242. and z> -306.):
		return NONE
	# An isolated stray at a sheer edge could hang clear of the cliff.
	for d:Vector2 in [Vector2.RIGHT,Vector2.LEFT,Vector2.UP,Vector2.DOWN]:
		if absf(float(map.call("height_at",x+d.x*.74,z+d.y*.74))-y)>.29:
			return NONE
	var exposed:=.5+.25*sin(x*.285+z*.098)+.25*cos(z*.31-x*.077)
	if float((code*37)%109)/109.>.37+.58*exposed:
		return NONE
	var radius:=.183+.014*(code%17)
	var scale_y:=.091+.004*((code*23)%15)
	var model:=2 if y>11.81 and code%5<2 else code%2
	var angle:=code*2.39996323
	var xform:=Basis(Vector3.UP,angle)*Basis.from_scale(Vector3(radius,scale_y,radius))
	var tint:=Color(.574,.671,.794).lerp(Color(.988,.893,.73),exposed)
	var chunk:=(i/64+j/64*14)*3+model
	if not _groups.has(chunk):
		_groups[chunk]=[]
	_groups[chunk].append([Transform3D(xform,Vector3(x,12.,z)),tint])
	_count[model]+=1
	# Every face of this grid has one vertex of each residue class.
	# Its marker can be read separately by the fragment under a rock.
	match (i+2*j)%3:
		0:_markers[site]=Color(1,0,0,0)
		1:_markers[site]=Color(0,0,1,0)
		2:_markers[site]=Color(0,0,0,1)
	return _markers[site]

func _face(a:Vector3,b:Vector3,c:Vector3,pivot:Vector3,hue:Color,kind:float) -> void:
	var normal:=(c-a).cross(b-a).normalized()
	var flip:=normal.dot((a+b+c)/3.-pivot)<0.
	if flip:
		normal=-normal
	_v.append(a)
	_v.append(c if flip else b)
	_v.append(b if flip else c)
	for i in 3:
		var local:=normal
		if kind<.5:
			var radial:=(_v[_v.size()-3+i]-pivot).normalized()
			local=normal.lerp(radial,.49).normalized()
		_n.append(local)
		_c.append(Color(hue,kind))

func _stone(origin:Vector3,radius:float,sides:int,pigment:float) -> void:
	var body:=Color("#435465").lerp(Color("#536057"),pigment)
	var rim:=Color("#879eac").lerp(Color("#aec19f"),pigment)
	var shoulder:=PackedVector3Array()
	var upper:=PackedVector3Array()
	var heel:=PackedVector3Array()
	var bottom:=PackedVector3Array()
	var top:=origin+Vector3(.126,1.05,-.13)*radius
	for i in sides:
		var theta:=TAU*i/sides+_range(-.16,.16)
		var side:=Vector3(1.09*cos(theta),0.,.84*sin(theta))*radius*_range(.92,1.06)
		shoulder.append(origin+side+Vector3.UP*radius*_range(-.11,.16))
		upper.append(origin+side*_range(.61,.78)+Vector3.UP*radius*_range(.51,.91))
		heel.append(origin+side*_range(1.18,1.37)-Vector3.UP*_range(.49,1.14))
		bottom.append(origin+side*_range(1.48,1.77)-Vector3.UP*6.6)
	var center:=origin-Vector3.UP*.15
	for i in sides:
		var k:=(i+1)%sides
		var iron:=body.lerp(rim,_range(.08,.38))
		_face(bottom[i],bottom[k],heel[i],center,body,.1)
		_face(heel[i],bottom[k],heel[k],center,body,.1)
		_face(heel[i],heel[k],shoulder[i],center,iron,.1)
		_face(shoulder[i],heel[k],shoulder[k],center,iron,.1)
		_face(shoulder[i],shoulder[k],upper[i],center,iron,.1)
		_face(upper[i],shoulder[k],upper[k],center,body.lerp(rim,_range(.18,.63)),.1)
		_face(upper[i],upper[k],top,center,rim.lerp(iron,_range(.24,.48)),.1)

func _rushes() -> void:
	for i in 18:
		var theta:=_range(0.,TAU)
		var outward:=Vector3(cos(theta),0.,sin(theta))
		var root:=Vector3(1.,0.,.52)+outward*_range(.19,.62)
		var tip:=root+Vector3.UP*_range(.63,1.4)+outward*_range(.17,.48)
		var wide:=outward.cross(Vector3.UP)*_range(.036,.073)
		var color:=Color("#59823c").lerp(Color("#b8c765"),_range(.06,.87))
		var low:=root-Vector3.UP*4.6
		_face(low-wide,root+wide,low+wide,tip,color.darkened(.32),.86)
		_face(low-wide,root-wide,root+wide,tip,color.darkened(.21),.86)
		_face(root-wide,root+wide,tip,root+outward,color,.86)

func _model(index:int,material:ShaderMaterial) -> ArrayMesh:
	_v.clear()
	_n.clear()
	_c.clear()
	_rng.seed=91317+311*index
	_stone(Vector3.ZERO,1.,11,.15+.34*index)
	if index==1:
		_stone(Vector3(1.1,0.,.73),.52,6,.37)
		_stone(Vector3(-.72,0.,.77),.43,6,.12)
	elif index==2:
		_stone(Vector3(1.51,0.,-.12),.37,6,.65)
		_rushes()
	var arrays:=[]
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=_v
	arrays[Mesh.ARRAY_NORMAL]=_n
	arrays[Mesh.ARRAY_COLOR]=_c
	var mesh:=ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	mesh.surface_set_material(0,material)
	return mesh

func _spray(banks:Node3D,land:Node3D,pool:Vector2,reach:float,total:int,title:String) -> void:
	var vertices:=PackedVector3Array()
	var colors:=PackedColorArray()
	var coords:=PackedVector2Array()
	var timings:=PackedVector2Array()
	var indices:=PackedInt32Array()
	# The second population tears off from either shoulder of the stream.
	# Signed UV2.x distinguishes a ballistic arc from a falling wisp.
	var major:=reach>6.
	for i in total*3:
		var x:=pool.x+_range(-reach,reach)
		var z:=pool.y+_range(-.33,1.51)
		if not land.call("is_water",x,z) or not land.call("is_water",x,z+2.9):
			continue
		var point:=Vector3(x,12.04,z)
		var arc:=Vector2(_range(1.41,6.34),_rng.randf())
		var seed:=Color(_rng.randf(),_rng.randf(),_rng.randf(),1.)
		if i>=total*2:
			# One batch shares the ballistic spray, buoyant mist and the
			# bubbles trapped under the plunge pool. Alpha tags the latter
			# two so their lifetimes can follow the local water depth.
			var depth:=12.-float(land.call("height_at",x,z))
			if i%2==0 and depth>.87:
				point.y=12.-minf(4.7,depth*.76)
				seed.a=.17
				arc.x=_range(.49,1.27)
			else:
				seed.a=.52
				arc.x=_range(1.37,3.54)
		elif i>=total:
			point=Vector3(154.,84.,-104.) if major else Vector3(-187.,55.,-264.)
			arc.x=-sqrt(2.*(point.y-10.6)/9.81)
			seed.r=(_range(.03,.29) if i%2==0 else _range(.71,.97))
		var base:=vertices.size()
		for q:Vector2 in [Vector2.ZERO,Vector2.RIGHT,Vector2.DOWN,Vector2.ONE]:
			vertices.append(point)
			colors.append(seed)
			coords.append(q)
			timings.append(arc)
		for j in [0,1,2,1,3,2]:
			indices.append(base+j)
	var arr:=[]
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX]=vertices
	arr[Mesh.ARRAY_COLOR]=colors
	arr[Mesh.ARRAY_TEX_UV]=coords
	arr[Mesh.ARRAY_TEX_UV2]=timings
	arr[Mesh.ARRAY_INDEX]=indices
	var mesh:=ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arr)
	var mist:=ShaderMaterial.new()
	mist.shader=SHOWER
	mesh.surface_set_material(0,mist)
	var emitter:=MeshInstance3D.new()
	emitter.name=title
	emitter.mesh=mesh
	emitter.extra_cull_margin=19.
	emitter.visibility_range_end=548.
	emitter.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	banks.add_child(emitter)

func finish(parent:Node3D) -> void:
	var banks:=Node3D.new()
	banks.name="Waterline"
	parent.add_child(banks)
	var material:=ShaderMaterial.new()
	material.shader=FRINGE
	var models:Array[ArrayMesh]=[]
	for i in 3:
		models.append(_model(i,material))
	for chunk:int in _groups:
		var sites:Array=_groups[chunk]
		var stones:=MultiMesh.new()
		stones.transform_format=MultiMesh.TRANSFORM_3D
		stones.use_colors=true
		stones.mesh=models[chunk%3]
		stones.instance_count=sites.size()
		for i in sites.size():
			stones.set_instance_transform(i,sites[i][0])
			stones.set_instance_color(i,sites[i][1])
		# The dummy display driver does not retain native MultiMesh buffers.
		if DisplayServer.get_name()=="headless":
			var rows:Array[Transform3D]=[]
			var paint:=PackedColorArray()
			for site in sites:
				rows.append(site[0])
				paint.append(site[1])
			stones.set_meta("qa_transform",rows)
			stones.set_meta("qa_color",paint)
		var group:=MultiMeshInstance3D.new()
		group.name="WetEdge_%03d"%chunk
		group.multimesh=stones
		group.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		group.visibility_range_end=320.
		banks.add_child(group)
	_rng.seed=390652
	_spray(banks,parent.get_parent(),Vector2(152.8,-92.),9.08,224,"RunoffEast")
	_spray(banks,parent.get_parent(),Vector2(-185.8,-252.),3.96,112,"RunoffWest")
	print("WATERLINE_READY shoal/cluster/sedge=",_count)
	_markers.clear()
	_groups.clear()
