extends RefCounted
## Mortared lintels, an open corbelled passage, two banks of water plants and
## natural talus. The hydrology is owned by Terrain; children are self-contained.
const MATERIAL := preload("res://assets/terrain/relics.gdshader")
const ORIGIN := Vector3(-160,-3.4,-360)
const ROT := .466
const STONE := Color("#6a8583")
const TARNISH := Color("#336e6b")
const BRASS := Color("#b99850")
const GLASS := Color("#84fce4")
var _v := PackedVector3Array()
var _n := PackedVector3Array()
var _c := PackedColorArray()
var _rng := RandomNumberGenerator.new()
var _mat := ShaderMaterial.new()

func _r(a: float,b: float) -> float:
	return _rng.randf_range(a,b)

func _face(a: Vector3,b: Vector3,c: Vector3,tone: Color) -> void:
	var normal := (c-a).cross(b-a).normalized()
	_v.append(a)
	_v.append(b)
	_v.append(c)
	for i in 3:
		_n.append(normal)
		_c.append(tone)

func _quad(a: Vector3,b: Vector3,c: Vector3,d: Vector3,tone: Color) -> void:
	_face(a,b,c,tone)
	_face(a,c,d,tone)

func _slab(a: Vector2,b: Vector2,c: Vector2,d: Vector2,z: float,depth: float,tone: Color) -> void:
	var edge := [a,b,c,d]
	var lo: Array[Vector3] = []
	var hi: Array[Vector3] = []
	for u: Vector2 in edge:
		lo.append(Vector3(u.x,u.y,z-.5*depth))
		hi.append(Vector3(u.x,u.y,z+.5*depth))
	_quad(hi[0],hi[1],hi[2],hi[3],tone)
	_quad(lo[3],lo[2],lo[1],lo[0],tone)
	for i in 4:
		var j := (i+1)%4
		var shade := tone.darkened(.05+.065*(i%3))
		shade.a=tone.a
		_quad(lo[i],lo[j],hi[j],hi[i],shade)

func _block(at: Vector3,size: Vector3,tone: Color,chip: float=.024) -> void:
	var rect := Vector2(size.x,size.y)*.5
	var mid := Vector2(at.x,at.y)
	var a := mid+Vector2(-rect.x,-rect.y)
	var b := mid+Vector2(-rect.x,rect.y)
	var c := mid+Vector2(rect.x,rect.y)
	var d := mid+Vector2(rect.x,-rect.y)
	b.x+=_r(-chip,chip)
	b.y+=_r(-chip,chip)
	c.x+=_r(-chip,chip)
	c.y+=_r(-chip,chip)
	_slab(a,b,c,d,at.z,size.z,tone)

func _fan(t: float,r: float) -> Vector2:
	return Vector2(cos(t)*r,3.54+sin(t)*r)

func _wedge(t0: float,t1: float,r0: float,r1: float,z: float,depth: float,col: Color) -> void:
	_slab(_fan(t0,r0),_fan(t1,r0),_fan(t1,r1),_fan(t0,r1),z,depth,col)

func _arch() -> void:
	# Two-metre deep piers. The middle of the opening remains free at all depths.
	for sign_i: int in [-1,1]:
		var x := sign_i*6.05
		_block(Vector3(x,.24,0),Vector3(2.84,.93,3.35),Color(STONE.darkened(.23),.0))
		_block(Vector3(x,.86,0),Vector3(2.4,.33,2.88),Color(TARNISH,.0))
		for j in 4:
			_block(Vector3(x,1.31+j*.554,0),Vector3(1.71,.548,2.33),Color(STONE.darkened(_r(.03,.24)),.0))
		_block(Vector3(x,3.32,0),Vector3(2.29,.40,2.84),Color(TARNISH,.0))
		for y: float in [1.01,3.13,3.53]:
			_block(Vector3(x,y,0),Vector3(2.27,.078,2.8),Color(BRASS,.0),.005)
		for side: int in [-1,1]:
			for dx: float in [-.58,.58]:
				_block(Vector3(x+dx,2.06,side*1.193),Vector3(.099,2.03,.12),Color(BRASS,.0),0.)
			_block(Vector3(x,2.06,side*1.201),Vector3(.084,1.36,.129),Color(GLASS,.88),.003)
	const COUNT := 27
	for i in COUNT:
		var t0 := PI*i/COUNT+.0012
		var t1 := PI*(i+1)/COUNT-.0012
		var key := i==13
		var inner := 4.81 if key else 5.24+_r(-.033,.043)
		var outer := 7.24 if key else 6.84+_r(-.088,.096)
		var depth := 2.53 if key else _r(2.13,2.33)
		var shade := STONE.lerp(TARNISH,_r(.03,.61))
		_wedge(t0,t1,inner,outer,0.,depth,Color(shade,.0))
		for sign_i: int in [-1,1]:
			var z := depth*.5*sign_i
			_wedge(t0,t1,inner+.06,inner+.19,z,.093,Color(BRASS,.0))
			_wedge(t0,t1,outer-.16,outer-.058,z,.115,Color(TARNISH.lightened(.14),.0))
			_wedge(t0,t1,5.87,6.17,z,.18,Color(TARNISH.darkened(.21),.0))
			_wedge(t0,t1,5.956,6.044,z+.101*sign_i,.078,Color(GLASS,.79))
			if i%3==1:
				var p := _fan((t0+t1)*.5,6.0)
				var e := Vector2(.27 if key else .16,0.)
				var g := Vector2(0.,.49 if key else .21)
				_slab(p-g,p-e,p+g,p+e,z+.18*sign_i,.125,Color(BRASS,.0))
				_slab(p-g*.65,p-e*.58,p+g*.65,p+e*.58,z+.257*sign_i,.074,Color(GLASS,.96))

func _court() -> void:
	# Broken converging procession of stones, tapering to the centre.
	for j in range(-5,12):
		for i in range(-2,3):
			if _rng.randf()<.22:
				continue
			var x := i*1.26+_r(-.095,.095)
			var z := j*1.47+_r(-.066,.066)
			var tint := STONE.lerp(TARNISH,_r(.16,.88)).darkened(_r(.0,.32))
			_block(Vector3(x,-.063,z),Vector3(_r(.97,1.21),_r(.17,.33),_r(1.13,1.43)),Color(tint,.0),.08)
	for sign_i: int in [-1,1]:
		for i in 7:
			var x := sign_i*_r(6.7,8.35)
			var z := (i-2)*5.28+.3
			if absf(z)<2.5:
				continue
			var levels := _rng.randi_range(1,6)
			_block(Vector3(x,.22,z),Vector3(2.42,.77,2.16),Color(TARNISH,.0))
			for j in levels:
				_block(Vector3(x,.93+j*.64,z),Vector3(1.36,.63,1.36),Color(STONE.darkened(_r(.0,.25)),.0),.057)
			var y := 1.0+levels*.64
			_block(Vector3(x,y,z),Vector3(1.54,.21,1.55),Color(BRASS.darkened(.26),.0))
			_block(Vector3(x,y+.22,z),Vector3(1.06,.22,1.09),Color(TARNISH,.0))
			var a := Vector2(x,y+.34)
			_slab(a,a+Vector2(-.18,.36),a+Vector2(0,.84),a+Vector2(.18,.36),z,.34,Color(GLASS,.85))
		for i in 27:
			var x := sign_i*_r(5.2,15.)
			var z := _r(-11.,14.)
			var y := _r(-.07,.19)
			_block(Vector3(x,y,z),Vector3(_r(.37,1.25),_r(.42,.87),_r(.41,.96)),Color(STONE.darkened(_r(.09,.31)),.0),.149)

func _rock() -> void:
	# Faceted slate with angled bedding and a chipped lee side.
	var rings: Array = []
	var tone := Color("#75878c")
	var n := 8
	for stage in 4:
		var loop: Array[Vector3] = []
		var r := [.84,1.0,.79,.51][stage] as float
		for i in n:
			var a := TAU*i/float(n)+.12*sin(i*1.32)
			var x := cos(a)*r*_r(.82,1.11)
			var z := sin(a)*r*1.14*_r(.88,1.09)
			var y := -.79+stage*.53+.16*x-.13*z+_r(-.076,.076)
			loop.append(Vector3(x+stage*.103,y,z))
		rings.append(loop)
	for i in n:
		var j := (i+1)%n
		for k in 3:
			var c := tone.darkened(_r(.08,.27)+.113*(2-k))
			_quad(rings[k][i],rings[k][j],rings[k+1][j],rings[k+1][i],Color(c,.0))
		_face(rings[3][i],rings[3][j],Vector3(.32,.90,0.),Color(tone.lightened(_r(.02,.12)),.0))
		_face(rings[0][j],rings[0][i],Vector3(.0,-.8,0.),Color(tone.darkened(.51),.0))

func _kelp() -> void:
	for i in 7:
		var a := TAU*i/7.
		var dir := Vector3(sin(a),0,cos(a))
		var h := _r(1.01,2.51)
		var base := dir*_r(.019,.37)
		var last_a := base-Vector3.UP*.13
		var last_b := base+dir*.06-Vector3.UP*.14
		var hue := Color("#1b756e").lerp(Color("#9fa344"),_r(.09,.87))
		for j in range(1,7):
			var t := j/6.0
			var pivot := base+Vector3.UP*h*t+dir*(t*.45+sin(t*3.1+a)*.16)
			var r := _r(.071,.13)*pow(sin(PI*.989*t),.55)
			var w := dir.rotated(Vector3.UP,t*2.7+a*.17)*r
			var col := Color(hue.darkened((1.-t)*.65).lightened(.17*t*t),.26+.26*t)
			_quad(last_a,last_b,pivot+w,pivot-w,col)
			last_a=pivot-w
			last_b=pivot+w

func _mesh() -> ArrayMesh:
	var a: Array = []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX]=_v
	a[Mesh.ARRAY_NORMAL]=_n
	a[Mesh.ARRAY_COLOR]=_c
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,a)
	m.surface_set_material(0,_mat)
	_v.clear()
	_n.clear()
	_c.clear()
	return m

func _node(terrain: Node3D,label: String,collide: bool) -> void:
	var obj := MeshInstance3D.new()
	obj.mesh=_mesh()
	obj.name=label
	obj.transform=Transform3D(Basis(Vector3.UP,ROT),ORIGIN)
	obj.visibility_range_end=186.
	obj.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	terrain.add_child(obj)
	if collide:
		var bed := StaticBody3D.new()
		bed.collision_mask=0
		var shape := CollisionShape3D.new()
		var rock := obj.mesh.create_trimesh_shape()
		rock.backface_collision=true
		shape.shape=rock
		bed.add_child(shape)
		obj.add_child(bed)

func _batch(terrain: Node3D,label: String,asset: Mesh,positions: Array,reach: float) -> void:
	if positions.is_empty(): return
	var mm := MultiMesh.new()
	mm.transform_format=MultiMesh.TRANSFORM_3D
	mm.mesh=asset
	mm.instance_count=positions.size()
	for i in positions.size():
		mm.set_instance_transform(i,positions[i])
	if DisplayServer.get_name()=="headless":
		mm.set_meta("qa_transform",positions)
	var node := MultiMeshInstance3D.new()
	node.name=label
	node.multimesh=mm
	node.visibility_range_end=reach
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	terrain.add_child(node)

func _at(x: float,y: float,z: float,rx: float,ry: float,rz: float) -> Transform3D:
	var frame := Basis(Vector3.UP,_r(0,TAU)).scaled(Vector3(rx,ry,rz))
	return Transform3D(frame,Vector3(x,y,z))

func build(terrain: Node3D) -> void:
	_rng.seed=35477
	_mat.shader=MATERIAL
	_arch()
	_node(terrain,"SunkenGate",true)
	_court()
	_node(terrain,"CeremonialWalk",true)
	_rock()
	var rock := _mesh()
	_kelp()
	var eelgrass := _mesh()
	var plants := []
	var stones := []
	for i in 1260:
		var x := _r(-246.,-73.)
		var z := _r(-431.,-253.)
		if i<610:
			x=_r(-187.,-133.)
			z=_r(-389.,-329.)
		var local := (Vector3(x,0,z)-ORIGIN).rotated(Vector3.UP,-ROT)
		if absf(local.x)<4.4 and absf(local.z)<64.:
			continue
		var y: float=terrain.call("height_at",x,z)
		if y>8.6: continue
		var scale := _r(.38,1.61)
		if i%4==0:
			stones.append(_at(x,y-.13*scale,z,scale,scale*_r(.37,1.15),scale*_r(.77,1.41)))
		else:
			var plant:=_at(x,y,z,scale,scale*_r(.59,1.25),scale)
			# Root stays planted. Skew the stem towards the sampled
			# current, then let the existing leaf shader flex the blades.
			var current:Vector2=terrain.call("water_current",x,z)
			plant.basis.y+=Vector3(current.x,0.,current.y)*scale*.159
			plants.append(plant)
	_batch(terrain,"FissureStones",rock,stones,245.)
	_batch(terrain,"Eelgrass",eelgrass,plants,201.)
	# Group outcrops by 176m sectors. Never put stones on marked walking routes.
	for j in 8:
		for i in 14:
			stones=[]
			for k in 68:
				var x := _r(-704.+i*176.,minf(1716.,-528.+i*176.))
				var z := _r(-704.+j*176.,-528.+j*176.)
				var y: float=terrain.call("height_at",x,z)
				if y<12.5 or terrain.call("trail_at",x,z)>.03: continue
				if x>704. and terrain.call("forest_at",x,z)>.25: continue
				if x<704. and y>16.: continue
				if x>-83. and x<0. and z< -204. and z> -258.: continue
				if x>1435. and x<1525. and z< -367. and z> -459.: continue
				if x>1350. and x<1410. and z<280. and z>213.: continue
				var slope := absf(float(terrain.call("height_at",x+2.6,z))-y)+absf(float(terrain.call("height_at",x,z+2.6))-y)
				if slope<2.8 and y>16.: continue
				var s := _r(.16,.73) if y<16. else _r(.52,2.27)
				stones.append(_at(x,y-.31*s,z,s,s*_r(.51,1.29),s*_r(1.0,1.36)))
			_batch(terrain,"Talus%03d"%[i+14*j],rock,stones,548.)
	print("SUBMERGED_READY eelgrass=",plants.size())
