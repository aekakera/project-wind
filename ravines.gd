extends Node3D
## Six rock springs descend into existing bodies of water. Each thread
## finds its own bed in the triangular elevation mesh. A short ballistic
## step bridges small ledges before the next impact with the rock.
const SPRINGS:=[
	Vector4(-132,30,5,31),Vector4(-230,-327,5,38),Vector4(-321,-467,5,31),
	Vector4(1450,107,0,47),Vector4(-160,387,4,36),Vector4(-48,-187,0,46)]
const WIDTH:=[3.6,6.1,4.7,3.8,5.2,2.7]
var land:Node3D
var reaches:Array[PackedVector3Array]=[]
var _rng:=RandomNumberGenerator.new()
var _rock:=ShaderMaterial.new()
var _foam:=ShaderMaterial.new()
var _spray:=ShaderMaterial.new()
var _impacts:=PackedVector3Array()
var _v:=PackedVector3Array()
var _c:=PackedColorArray()
var _i:=PackedInt32Array()
var _uv:=PackedVector2Array()

func _ready()->void:
	land=get_node("../Terrain")
	_rng.seed=565592
	_rock.shader=preload("res://shaders/pillars.gdshader")
	preload("res://assets/terrain/gouache.gd").bind(_rock)
	preload("res://assets/terrain/gouache.gd").mineral(_rock)
	_foam.shader=preload("res://shaders/whitewater.gdshader")
	_spray.shader=preload("res://assets/terrain/shower.gdshader")
	_spray.set_shader_parameter("spring",true)
	for index in SPRINGS.size():
		var falls:Vector4=SPRINGS[index]
		var mouth:=Vector2(falls.x,falls.y)
		var up:=Vector2.from_angle(PI*falls.z/6.)
		var side:=up.orthogonal()
		var width:float=WIDTH[index]
		var top:=mouth+up*falls.w
		var lip:float=land.height_at(top.x,top.y)
		reaches.append(PackedVector3Array([Vector3(top.x,lip,top.y),Vector3(mouth.x,12.,mouth.y)]))
		_runnel(top,mouth,width,lip)
		_commit("Rill",_foam,false)
		_splash(index)
		for s:float in [-1.,1.]:
			for j in 17:
				var p:=mouth+up*_rng.randf_range(3.,falls.w+2.)+side*s*(width+_rng.randf_range(1.25,8.35))
				var r:=_rng.randf_range(.43,2.72)
				_stack(p,r,r*_rng.randf_range(.38,.93))
		_commit("Outcrop",_rock,true)
	# Fractured shoulders at the head of each spring. Scan from inside
	# the channel to find the shoreline on the newly sculpted heightmap.
	for fall:Vector4 in land.FALLS:
		var long:=fall.w>9.
		var length:=55. if long else 39.
		for s:float in [-1.,1.]:
			for j in 17:
				var d:=_rng.randf_range(.5,length*.85)
				if j<3:d=1.5+j*3.
				var q:=Vector2(fall.x,fall.y-d)
				while absf(q.x-fall.x)<fall.w*2.35 and land.height_at(q.x,q.y)<fall.z:
					q.x+=s*.31
				var set:=smoothstep(-.75,.85,sin(.279*d+2.6*s))
				var r:=lerpf(.27,2.1 if long else 1.53,set)*_rng.randf_range(.61,1.3)
				if j<2:r=maxf(1.16,r)
				_cluster(q+Vector2(s*.18*r,0.),r,.95 if set>.68 else .61)
			for j in 8:
				var q:=Vector2(fall.x+s*(.42+.96*_rng.randf())*fall.w,fall.y-_rng.randf_range(.78,.967)*length)
				_cluster(q,_rng.randf_range(1.1,3.8 if long else 2.8),_rng.randf_range(.56,1.48))
		_commit("Basin",_rock,true)


func _cluster(q:Vector2,r:float,h:float)->void:
	_stack(q,r,h*r)
	var axis:=Vector2.from_angle(_rng.randf()*TAU)
	for j in 5:
		var p:=q+axis*_rng.randf_range(.43,1.58)*r
		var size:=r*_rng.randf_range(.16,.71)
		_stack(p,size,size*h*_rng.randf_range(.52,1.12))
		axis=axis.rotated(_rng.randf_range(.8,2.1))

func _runnel(top:Vector2,mouth:Vector2,width:float,source:float)->void:
	var direction:=(mouth-top).normalized()
	var side:=direction.orthogonal()
	var run:=top.distance_to(mouth)
	const N:=96
	const M:=22
	var y:=PackedFloat32Array()
	var speed:=PackedFloat32Array()
	var age:=PackedFloat32Array()
	y.resize(M+1)
	speed.resize(M+1)
	age.resize(M+1)
	y.fill(source)
	_impacts.clear()
	for k in N+1:
		var t:=float(k)/N
		var center:=top.lerp(mouth,t)+side*sin(PI*t)*(sin(t*8.6)*1.07+.37)
		for j in M+1:
			var u:=float(j)/M
			var q:=center+side*(u*2.-1.)*width*(.63+.32*t+.16*cos(t*13.4))
			var bed:float=land.height_at(q.x,q.y)
			var dt:=run/N/lerpf(2.,3.8,t)
			var vy:=speed[j]+9.81*dt
			var h:=y[j]-vy*dt
			var impact:=0.
			if h<=bed+.22:
				impact=smoothstep(3.,17.,vy)
				h=bed+.22
				vy*=.29
			if k==0:h=bed-.26
			if k>0 and y[j]>12.12 and h<=12.12 and bed<12.:
				_impacts.append(Vector3(q.x,12.06,q.y))
			elif impact>.47 and k>0 and h>12.2 and j%4==0:
				_impacts.append(Vector3(q.x,h,q.y))
			if k>0:
				age[j]+=dt
			y[j]=h
			speed[j]=vy
			h=maxf(12.05,h)
			_v.append(Vector3(q.x,h,q.y))
			_c.append(Color(t,impact,smoothstep(1.,23.,vy),1.))
			_uv.append(Vector2(u,age[j]))
			if j<M and k<N:
				var a:=k*(M+1)+j
				_i.append_array(PackedInt32Array([a,a+1,a+M+1,a+M+1,a+1,a+M+2]))

func _splash(index:int)->void:
	if _impacts.is_empty():return
	var rng:=RandomNumberGenerator.new()
	rng.seed=502+index*139
	var polar:=PackedVector2Array()
	for j in 271:
		var point:=_impacts[rng.randi_range(0,_impacts.size()-1)]
		var mist:=j<21
		var speed:=rng.randf_range(1.37,3.52) if mist else rng.randf_range(2.1,7.27)
		var dye:=Color(rng.randf(),rng.randf(),rng.randf(),.51 if mist else 1.)
		var offset:=Vector2(speed,rng.randf())
		var k:=_v.size()
		for uv:Vector2 in [Vector2.ZERO,Vector2.RIGHT,Vector2.ONE,Vector2.DOWN]:
			_v.append(point)
			_c.append(dye)
			_uv.append(uv)
			polar.append(offset)
		_i.append_array(PackedInt32Array([k,k+1,k+2,k,k+2,k+3]))
	_commit("Drift",_spray,false,polar)

func _stack(p:Vector2,r:float,h:float)->void:
	var base:float=land.height_at(p.x,p.y)
	if base<8.5 or h<.082:return
	# Test the whole footprint. A high centre alone doesn't support a
	# boulder when the far side is hanging over the lip of the gorge.
	if not land.supports_stone(p,r):return
	if land.water_at(p.x,p.y)<13. and base>19.:return
	var center:=Vector3(p.x,base,p.y)
	var n:=_rng.randi_range(9,14)
	var theta:=_rng.randf()*TAU
	var lean:=Vector3(cos(theta),0.,sin(theta))*r*.38
	var layer:=_rng.randf()
	var hue:=_rng.randf()
	var origin:=_v.size()
	var top:=_rng.randf_range(.23,.59)
	var slide:=_rng.randf_range(.49,.91)
	# Close the underside back into the bank. Projecting each outside
	# vertex all the way to the valley floor made 70 m vertical slivers.
	var dirs:=PackedVector3Array()
	for k in n:
		var a:=theta+TAU*k/n
		var v:=Vector3(cos(a),0.,sin(a))
		v=v.rotated(Vector3.UP,theta)
		v.z*=slide
		v=v.rotated(Vector3.UP,-theta)*(.96+.127*sin(a*3.+layer)+.066*cos(a*5.2))
		dirs.append(v)
	var width:=[.0,.62,.94,1.13,1.04,.94,.96,.86,.72,top,.0]
	var rise:=[-1.42,-.91,-.57,-.2,.12,.43,.48,.77,.89,1.,1.055]
	for ring in 11:
		for k in n:
			var a:=theta+TAU*k/n
			var radius:float=width[ring]
			var height:float=rise[ring]*h
			if ring<4:height=rise[ring]*maxf(r,h*.95)
			var point:=center+dirs[k]*r*radius*(1.+.081*cos(a*4.+ring*.92+layer))
			point+=Vector3.UP*(height+minf(r,h)*(.19*sin(a*2.+layer)+.08*cos(4.*a+ring*.6))*radius)+lean*ring*.10
			_v.append(point)
			_uv.append(Vector2(a,height))
			_c.append(Color(hue,layer,smoothstep(6.5,9.8,ring),smoothstep(.4,4.45,ring)))
			if ring<10:
				var i:=origin+ring*n+k
				var next:=origin+ring*n+(k+1)%n
				if ring>0:_i.append_array(PackedInt32Array([i,next,i+n]))
				if ring<9:_i.append_array(PackedInt32Array([next,next+n,i+n]))

func _commit(title:String,material:ShaderMaterial,solid:bool,extra:=PackedVector2Array())->void:
	if _v.is_empty():return
	var a:=[]
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX]=_v
	a[Mesh.ARRAY_COLOR]=_c
	a[Mesh.ARRAY_TEX_UV]=_uv
	if not extra.is_empty():a[Mesh.ARRAY_TEX_UV2]=extra
	a[Mesh.ARRAY_INDEX]=_i
	var mesh:=ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,a)
	if solid:
		var tool:=SurfaceTool.new()
		tool.create_from(mesh,0)
		tool.generate_normals()
		mesh=tool.commit()
	mesh.surface_set_material(0,material)
	var out:=MeshInstance3D.new()
	out.mesh=mesh
	if not extra.is_empty():out.extra_cull_margin=11.
	out.name=title+str(get_child_count())
	add_child(out)
	if solid:
		var body:=StaticBody3D.new()
		var collider:=CollisionShape3D.new()
		var shape:=mesh.create_trimesh_shape() as ConcavePolygonShape3D
		shape.backface_collision=true
		collider.shape=shape
		body.add_child(collider)
		out.add_child(body)
	else:
		out.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_v.clear()
	_i.clear()
	_uv.clear()
	_c.clear()

