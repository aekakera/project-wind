extends Node3D
## Nested world-locked samples. Only the cells which meet a moving
## window change, so density is independent of the size of the map.
var _patches:Array[MultiMeshInstance3D]=[]
var _materials:Array[ShaderMaterial]=[]
var _camera:Camera3D
var _terrain:Node3D
var _profile:ImageTexture
var _rng:=RandomNumberGenerator.new()
var _points:=PackedVector3Array()
var _info:=PackedVector2Array()
var _tris:=PackedInt32Array()
var _level:=2
const SIZE:=[124,136,140]
const CELL:=[.398,.89,2.15]
const LIMIT:=[23.,59.,148.]
const DIV:=6
const SIDE:=DIV*DIV
const BLOCK:=8
const COLS:=111
var _lo:=PackedFloat32Array()
var _hi:=PackedFloat32Array()
var _centre:=[Vector3.INF,Vector3.INF,Vector3.INF]
var _width:=PackedInt32Array([0,0,0])

func _ready()->void:
	if DisplayServer.get_name()=="headless":
		return
	_terrain=get_node("../Terrain")
	var data:PackedFloat32Array=_terrain.get("_atlas")
	# Conservative min/max heights in 22 m squares. Include both boundary
	# rows so the full triangular surface stays inside the bounds.
	_lo.resize(COLS*65)
	_hi.resize(COLS*65)
	_lo.fill(INF)
	_hi.fill(-INF)
	for z in 513:
		for x in 881:
			var j:=int(z/BLOCK)*COLS+int(x/BLOCK)
			var h:=data[4*(z*881+x)]
			_lo[j]=minf(_lo[j],h)
			_hi[j]=maxf(_hi[j],h)
	var atlas:=Image.create_from_data(881,513,false,Image.FORMAT_RGBAF,data.to_byte_array())
	_profile=ImageTexture.create_from_image(atlas)
	for band in 3:
		var s:=ShaderMaterial.new()
		s.shader=preload("res://shaders/silvergrass.gdshader")
		s.set_shader_parameter("map",_profile)
		s.set_shader_parameter("cover_map",_terrain.get("_ground").get_shader_parameter("shelter"))
		s.set_shader_parameter("spacing",CELL[band])
		s.set_shader_parameter("ring",band)
		_materials.append(s)
		var m:=MultiMesh.new()
		m.transform_format=MultiMesh.TRANSFORM_3D
		m.mesh=_stand(band)
		var count:=ceili(float(SIZE[band])/DIV)
		m.instance_count=count*count
		for i in m.instance_count:
			m.set_instance_transform(i,Transform3D.IDENTITY)
		for j in SIDE:
			var node:=MultiMeshInstance3D.new()
			node.name=["Blades","SeedHeads","DistantGrass"][band]+str(j)
			node.multimesh=m
			node.material_override=s
			node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(node)
			_patches.append(node)
	process_priority=12
	set_quality(_level)

func set_quality(level:int)->void:
	_level=level
	for i in _materials.size():
		var extent:float=[.53,.81,1.][level]
		var far:float=LIMIT[i]*extent
		var near:float=LIMIT[i-1]*extent if i>0 else 0.
		_materials[i].set_shader_parameter("range_m",Vector2(near,far))
		var n:=ceili(SIZE[i]*extent/DIV)
		_centre[i]=Vector3.INF
		_width[i]=n
		_materials[i].set_shader_parameter("width",n)
		_patches[i*SIDE].multimesh.visible_instance_count=n*n
	_process(0.)

func _process(_dt:float)->void:
	if _patches.is_empty():return
	_camera=get_viewport().get_camera_3d()
	if not _camera:return
	var eye:=_camera.global_position
	for i in 3:
		var spacing:float=CELL[i]
		var at:=(Vector2(eye.x,eye.z)/spacing).floor()
		var key:=Vector3(at.x,floor(eye.y*.5),at.y)
		if _centre[i]==key:continue
		_centre[i]=key
		var n:=_width[i]
		var radius:=n*spacing*.5+4.9
		for j in SIDE:
			var offset:=Vector2(j%DIV,j/DIV)*n-Vector2.ONE*(DIV*n/2-n/2)
			var middle:=(at+offset)*spacing
			var node:=_patches[i*SIDE+j]
			node.position=Vector3(middle.x,0.,middle.y)
			# One grid vertex of overlap covers bilinear/triangle support.
			var start:=(middle+Vector2.ONE*(704.-radius-2.75))/22.
			var end:=(middle+Vector2.ONE*(704.+radius+2.75))/22.
			var bottom:=INF
			var top:=-INF
			for row in range(clampi(floori(start.y),0,64),clampi(floori(end.y),0,64)+1):
				for col in range(clampi(floori(start.x),0,110),clampi(floori(end.x),0,110)+1):
					var k:=row*COLS+col
					bottom=minf(bottom,_lo[k])
					top=maxf(top,_hi[k])
			node.custom_aabb=AABB(Vector3(-radius,bottom-4.,-radius),Vector3(radius*2.,top-bottom+9.,radius*2.))
			node.visible=top>12.1 and eye.y-top<LIMIT[i]+5. and bottom-eye.y<LIMIT[i]+5.

func _strip(a:Vector3,b:Vector3,c:Vector3,wide:Vector3,tint:float,tag:float)->void:
	var k:=_points.size()
	_points.append_array(PackedVector3Array([a-wide,a+wide,b-wide*.71,b+wide*.71,c]))
	for i in 5:
		_info.append(Vector2(tint,tag))
	_tris.append_array(PackedInt32Array([k,k+1,k+3,k,k+3,k+2,k+2,k+3,k+4]))

func _stand(band:int)->ArrayMesh:
	_rng.seed=23347+band*451
	_points.clear()
	_info.clear()
	_tris.clear()
	var blades:int=[21,13,7][band]
	var count:int=[3,3,2][band]
	for i in blades+count:
		var angle:=i*2.39996+_rng.randf_range(-.41,.41)
		var side:=Vector3(cos(angle),0.,sin(angle))
		var axis:=side.cross(Vector3.UP)
		var foot:=side*_rng.randf_range(.017,.52)-Vector3.UP*.135
		var high:=_rng.randf_range(.46,1.03)
		var dye:=_rng.randf()
		if i<blades:
			var width:=_rng.randf_range(.027,.059)*(1.+band*.35)
			var elbow:=foot+side*.12+Vector3.UP*high*.69
			var tip:=elbow+side*_rng.randf_range(.16,.42)+Vector3.UP*high*_rng.randf_range(.16,.59)
			if band==0 and i%3==0:
				# Fold and twist a longer leaf along the midrib. Opposing
				# faces catch the light independently when a gust turns it.
				var k:=_points.size()
				var mid:=axis.rotated(Vector3.UP,.46)*width*.9
				var end:=elbow.lerp(tip,.64)+Vector3.UP*.079
				var wing:=axis.rotated(Vector3.UP,.91)*width*.52
				_points.append_array(PackedVector3Array([foot-axis*width,foot+axis*width,elbow-mid,elbow+mid,end-wing,end+wing,tip]))
				for a in 7:_info.append(Vector2(dye*(.57 if a%2 else 1.),0.))
				_tris.append_array(PackedInt32Array([k,k+1,k+3,k,k+3,k+2,k+2,k+3,k+5,k+2,k+5,k+4,k+4,k+5,k+6]))
			else:_strip(foot,elbow,tip,axis*width,dye,0.)
		else:
			var stalk:=foot+Vector3.UP*(.93+.37*dye)+side*.17
			var middle:=foot.lerp(stalk,.54)-side*.05
			_strip(foot,middle,stalk,axis*(.012+.006*band),dye,1.)
			var head:=stalk-Vector3.UP*.08
			for j in (5 if band==0 else 2):
				var spike:=side.rotated(Vector3.UP,j*2.4)
				var feather:=spike.cross(Vector3.UP)*(.022+.019*band)
				var q:=head+spike*.042+side*.059+Vector3.UP*.14
				var end:=q+spike*.062+side*.098+Vector3.UP*_rng.randf_range(.043,.21)
				_strip(head,q,end,feather,_rng.randf(),2.)
	var arrays:=[]
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=_points
	arrays[Mesh.ARRAY_TEX_UV]=_info
	arrays[Mesh.ARRAY_INDEX]=_tris
	var mesh:=ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	return mesh
