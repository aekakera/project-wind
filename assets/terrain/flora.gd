extends RefCounted
## Meshed wind-pruned junipers, umbrella pines, shale and wild oat tufts.
## Repeated geometry is batched per shelf, not represented by individual nodes.
const BOTANY := preload("res://assets/forest/botany.gd")
const WIND := preload("res://assets/terrain/leaves.gdshader")
const TERRACE_CAMP := Vector2(650,96)
const CLEAR := [
	Vector3(0,290,18),Vector3(-250,110,27),Vector3(210,-310,20),
	Vector3(-310,-410,37),Vector3(-299,-367,13)
]
const KINDS := ["Juniper","Umbrella","Shale","WildOats","Bellflowers"]
var _rng := RandomNumberGenerator.new()
var _v := PackedVector3Array()
var _n := PackedVector3Array()
var _c := PackedColorArray()
var _assets: Array[ArrayMesh] = []
var _solids: Array[PackedVector3Array] = []
var _solid_faces:=0
var _leaf_detail: Array[ArrayMesh] = []
var _counts := PackedInt32Array([0,0,0,0,0])

func _r(a: float,b: float) -> float:
	return _rng.randf_range(a,b)

func _face(a: Vector3,b: Vector3,c: Vector3,col: Color,top: float=0.0) -> void:
	var normal := (c-a).cross(b-a).normalized()
	if top>0.0:
		normal=normal.lerp(Vector3.UP,top).normalized()
	_v.append(a)
	_v.append(b)
	_v.append(c)
	for i in 3:
		_n.append(normal)
		_c.append(col)

func _shard(pos: Vector3,r: Vector3,sides: int,base: Color,tip: Color,flake: float,lean: Vector2=Vector2.ZERO,leaves: bool=true) -> void:
	# Two offset rings, one underplane and one asymmetric peaked top.
	var radii := PackedFloat32Array()
	for i in sides:
		radii.append(_r(.78,1.14))
	var low: Array[Vector3] = []
	var hi: Array[Vector3] = []
	var apex := pos+Vector3(lean.x,r.y,lean.y)
	var foot := pos-Vector3.UP*r.y*.72
	for i in sides:
		var t := TAU*i/float(sides)
		var d := Vector3(cos(t)*r.x,0,sin(t)*r.z)*radii[i]
		low.append(pos+d+Vector3.UP*r.y*_r(-.56,-.19))
		hi.append(pos+d*flake+Vector3(lean.x*.54,r.y*_r(.31,.67),lean.y*.55))
	var smooth_up := .24 if leaves else 0.0
	for i in sides:
		var j := (i+1)%sides
		var m := base.lerp(tip,_r(.38,.60))
		_face(low[i],foot,low[j],base,smooth_up)
		_face(low[i],low[j],hi[j],base.lerp(m,.72),smooth_up)
		_face(low[i],hi[j],hi[i],m,smooth_up)
		_face(hi[i],hi[j],apex,m.lerp(tip,_r(.57,1.0)),smooth_up)

func _pole(a: Vector3,b: Vector3,width: float,end: float,tint: Color) -> void:
	var axis := (b-a).normalized()
	var dx := axis.cross(Vector3.FORWARD).normalized()
	var dz := dx.cross(axis).normalized()
	for i in 5:
		var theta := TAU*i/5.0
		var d := dx*cos(theta)+dz*sin(theta)
		var e := dx*cos(theta+TAU/5.0)+dz*sin(theta+TAU/5.0)
		_face(a+d*width,a+e*width,b+e*end,tint)
		_face(a+d*width,b+e*end,b+d*end,tint)

# Retain a fractured plane on the broad faces but chamfer the silhouette.
# Neighbours share the exact same edge points; subdividing one prototype
# never changes the deterministic stream of tree and meadow positions.
func _split_shale() -> void:
	var start_v:=_v.duplicate()
	var start_n:=_n.duplicate()
	var start_c:=_c.duplicate()
	var averaged:Dictionary={}
	for k in start_v.size():
		var vertex:=start_v[k]
		averaged[vertex]=Vector3(averaged.get(vertex,Vector3.ZERO))+start_n[k]
	for vertex:Vector3 in averaged.keys():
		averaged[vertex]=Vector3(averaged[vertex]).normalized()
	# The two irregular original shells carry the collision. A slim allowance
	# covers the chamfer without transforming every fine triangle for physics.
	var stone:=PackedVector3Array()
	for point in start_v:
		stone.append(point+Vector3(averaged[point])*.093)
	_solids.append(stone)
	_v.clear()
	_n.clear()
	_c.clear()
	for k in range(0,start_v.size(),3):
		var pin:Array[Vector3]=[]
		var shade:Array[Vector3]=[]
		for j in 3:
			var a:=start_v[k+j]
			var b:=start_v[k+(j+1)%3]
			var l:Vector3=averaged[a]
			var r:Vector3=averaged[b]
			var radial:=(l+r).normalized()
			var half:=(a+b)*.5
			var edge:=minf(.084,a.distance_to(b)*.089)
			edge*=clampf((1.-l.dot(r))*.77,.1,1.)
			pin.append(a)
			pin.append(half+radial*edge)
			shade.append(l)
			shade.append(radial)
		for face:Vector3i in [Vector3i(0,1,5),Vector3i(1,2,3),Vector3i(3,4,5),Vector3i(1,3,5)]:
			var n:=(pin[face.z]-pin[face.x]).cross(pin[face.y]-pin[face.x]).normalized()
			for j:int in [face.x,face.y,face.z]:
				_v.append(pin[j])
				_n.append(n.lerp(shade[j],.56).normalized())
				var c:=start_c[k+j/2]
				_c.append(c.lerp(Color("#566976"),.36))

func _build_assets() -> void:
	# Reuse the eastern woodland species at the original plateau heights.
	var botany := BOTANY.new()
	for kind in 2:
		var pair := botany.tree(kind,true)
		_assets.append(pair[0])
		_leaf_detail.append(pair[1])
		_solids.append(botany.body_profile())
	# Retain the old scatter stream after replacing the first two prototypes.
	for i in 343:
		_rng.randf()
	_shard(Vector3(.1,.18,0),Vector3(1,.79,1.37),7,Color("#394e5a"),Color("#92a1a0"),.8,Vector2(.3,.17),false)
	_shard(Vector3(-.64,.08,.23),Vector3(.71,.42,.71),6,Color("#283f4e"),Color("#788876"),.68,Vector2(.16,.18),false)
	_split_shale()
	_finish(2)
	for kind in [3,4]:
		for i in 15:
			var a := _r(0,TAU)
			var d := Vector3(cos(a),0,sin(a))
			var origin := d*_r(.035,.67)-Vector3.UP*_r(.08,.14)
			var wide := d.cross(Vector3.UP)*_r(.029,.092)
			var tip := origin+d*_r(.033,.26)+Vector3.UP*_r(.24,.57)
			var tint := Color("#45772a").lerp(Color("#b7ca53"),_r(.2,.82))
			if kind==4:
				tint=Color("#387554").lerp(Color("#88b060"),_r(.18,.84))
			var knee:=origin.lerp(tip,.57)-d*.046+Vector3.UP*.044
			var crease:=wide*.55
			_face(origin-wide,knee-crease,knee+crease,tint.darkened(.24),.78)
			_face(origin-wide,knee+crease,origin+wide,tint.darkened(.19),.8)
			_face(knee-crease,tip,knee+crease,tint,.73)
			if kind==3 and i%5==1:
				var seed:=tip+Vector3.UP*.098+d*.04
				var edge:=wide*.28
				_face(tip-edge,seed,tip+edge,Color("#c7ab69"),.69)
			if kind==4 and i%3==0:
				tip+=Vector3.UP*.009
				var hue := Color("#faf4ce") if i%2==0 else Color("#81c5ff")
				for j in 4:
					var petal := Vector3(cos(j*1.57),0,sin(j*1.57))*.085
					var lip := petal.cross(Vector3.UP)*.64
					_face(tip,tip+petal+lip+Vector3.UP*.055,tip+petal-lip+Vector3.UP*.044,hue,.9)
		_finish(kind)

func _finish(kind: int) -> void:
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=_v
	arrays[Mesh.ARRAY_NORMAL]=_n
	arrays[Mesh.ARRAY_COLOR]=_c
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	var mat := ShaderMaterial.new()
	mat.shader=WIND
	preload("res://assets/terrain/gouache.gd").bind(mat)
	mat.set_shader_parameter("breeze",.0 if kind==2 else (1.0 if kind>=3 else .26))
	mat.set_shader_parameter("meadow",1.0 if kind>=3 else .0)
	mesh.surface_set_material(0,mat)
	_assets.append(mesh)
	_v.clear()
	_n.clear()
	_c.clear()

func _is_clear(x: float,z: float) -> bool:
	for site: Vector3 in CLEAR:
		if (x-site.x)*(x-site.x)+(z-site.y)*(z-site.y)<site.z*site.z:
			return true
	return false

func plant(terrain: Node3D,field: PackedFloat32Array) -> void:
	_rng.seed=3311812
	_build_assets()
	for j in 8:
		for i in 8:
			var x0 := i*176.0-704.0
			var z0 := j*176.0-704.0
			var sets := [[],[],[],[],[]]
			var tints := [[],[],[],[],[]]
			# One deterministic population pass. Extra starts and trails get close detail.
			for k in 1300:
				var x := x0+_r(.1,175.9)
				var z := z0+_r(.1,175.9)
				var idx := 4*(roundi((x+704.)/2.75)+513*roundi((z+704.)/2.75))
				if idx<4*513+4 or idx>4*(512*513-2):
					continue
				var dx := field[idx+4]-field[idx-4]
				var dz := field[idx+2052]-field[idx-2052]
				var slope := dx*dx+dz*dz
				var is_grass := k>450
				if field[idx+1]>.10 or field[idx]<12.7 or (is_grass and slope>7.5):
					continue
				var density := field[idx+2]
				var grove := (x-210.)*(x-210.)+(z+310.)*(z+310.)
				var kind := 0
				if is_grass:
					if _rng.randf()>.35+density*.22:
						continue
					kind=4 if _rng.randf()<.14 else 3
				elif slope>8.0 or k%5==1:
					if _rng.randf()>.25 or slope>355.0:
						continue
					kind=2
				else:
					if grove<4600: density=maxf(.86,density)
					if _rng.randf()>.66*density*density+.01:
						continue
					kind=1 if _rng.randf()<(0.72 if grove<4600 else .34) else 0
				if _is_clear(x,z):
					continue
				var h: float=terrain.call("height_at",x,z)
				if h<float(terrain.call("water_at",x,z))+.36:
					continue
				var s := _r(.57,1.34)
				var color := Color(1.,_r(.88,1.0),_r(.78,1.),1.)
				if kind<2:
					if grove<4900.:
						s*=_r(1.18,1.64)
						color=Color(.59,.83,.95)
					elif _rng.randf()<.25:
						color=Color(.85,.89,.98)
					h-=.13
				elif kind==2:
					s*=_r(.31,1.28) if slope<8. else _r(1.2,2.65)
					h-=.21*s
					color=Color(.9,.95,1.)
				else:
					s*=_r(.9,1.4)
				var b := Basis(Vector3.UP,_r(0,TAU)).scaled(Vector3(s,s*_r(.79,1.31),s))
				var seat:=Vector3(x,h,z)
				if kind<=2:
					# Re-evaluate the *sculpted* slope after the original seed
					# draws. Old vertical boulders no longer cling to a wall by
					# one vertex. Their collision follows this same transform.
					var gx:float=terrain.height_at(x+1.,z)-terrain.height_at(x-1.,z)
					var gz:float=terrain.height_at(x,z+1.)-terrain.height_at(x,z-1.)
					var axis:=Vector3(-gx,2.,-gz).normalized()
					if kind<2 and axis.y<.69:
						continue
					if kind==2 and not terrain.supports_stone(Vector2(x,z),s*1.14):
						continue
					if kind==2 and axis.y<.92:
						b=Basis(Quaternion(Vector3.UP,axis))*b
						seat+=Vector3.UP*.21*s-axis*.304*s
				# Reserve the new saddle after drawing scale and bearing. The
				# random stream and the baked shadow atlas elsewhere stay aligned.
				if x>475. and z>65. and z<158. and (Vector2(x,z).distance_squared_to(TERRACE_CAMP)<256. or terrain.trail_at(x,z)>.018):
					continue
				sets[kind].append(Transform3D(b,seat))
				tints[kind].append(color)
			# Cover the immediate walkable verge with bells and wheat.
			for k in (6200 if i in [3,4] and j==5 else 1050):
				var x := x0+_r(0.,176.)
				var z := z0+_r(0.,176.)
				if k>=1050:
					x=_r(-44.,44.)
					z=_r(240.,326.)
					if (x>0.)!=(i==4):
						continue
				var idx := 4*(roundi((x+704.)/2.75)+513*roundi((z+704.)/2.75))
				if idx<2052 or idx>4*(512*513-2):
					continue
				if field[idx+1]>.14 or field[idx]<13.2 or absf(field[idx+2052]-field[idx-2052])>2.9 or absf(field[idx+4]-field[idx-4])>2.9:
					continue
				if k<1050 and field[idx+1]<.002:
					continue
				if _is_clear(x,z):
					continue
				var y: float=terrain.call("height_at",x,z)
				var kind := 4 if _rng.randf()<.21 else 3
				var s := _r(.55,1.49)
				var b := Basis(Vector3.UP,_r(0,TAU)).scaled(Vector3(s,s*_r(.86,1.41),s))
				sets[kind].append(Transform3D(b,Vector3(x,y,z)))
				tints[kind].append(Color(.94,.97,.99))
			_copses(terrain,sets,tints,i,j)
			_ground_objects(terrain,sets,j*8+i)
			for kind in 5:
				if not sets[kind].is_empty():
					_batch(terrain,kind,sets[kind],tints[kind],j*8+i)
	print("FLORA_READY juniper/umbrella/shale/oats/bells=",_counts," collision_triangles=",_solid_faces)

# A separate seed preserves the established rocks, paths and flower banks.
# Nested windbreaks cluster around damp lower slopes, with open grass saddles
# between them. The same trunk shell is appended to the sector's rigid mesh.
func _copses(terrain:Node3D,sets:Array,tints:Array,ix:int,iz:int) -> void:
	var local:=RandomNumberGenerator.new()
	local.seed=41937+771*(ix+iz*8)
	var noise:=FastNoiseLite.new()
	noise.seed=41937
	noise.frequency=.0138
	noise.fractal_octaves=3
	const COUNT:=24
	var spacing:=176./COUNT
	for j in COUNT:
		for i in COUNT:
			var x:float=ix*176.-704.+(i+local.randf_range(.13,.87))*spacing
			var z:float=iz*176.-704.+(j+local.randf_range(.13,.87))*spacing
			var p:=Vector2(x,z)
			if _is_clear(x,z) or p.distance_squared_to(TERRACE_CAMP)<484. or terrain.trail_at(x,z)>.005:
				continue
			if absf(x)<34. and z>196. and z<321.:
				continue
			if absf(x-154.)<37. and z> -212. and z< -60.:
				continue
			if absf(x+187.)<24. and z> -313. and z< -211.:
				continue
			var h:float=terrain.height_at(x,z)
			if h<15.2 or h>203.:
				continue
			var density:float=terrain.forest_at(x,z)
			var shelter:=noise.get_noise_2d(x,z)*.75+.46*density
			var lower:=1.-smoothstep(27.,79.,h)
			var stand:=smoothstep(.013,.401,shelter+.141*lower)
			if local.randf() > stand*(.63+.23*lower):
				continue
			var dx:float=terrain.height_at(x+2.,z)-terrain.height_at(x-2.,z)
			var dz:float=terrain.height_at(x,z+2.)-terrain.height_at(x,z-2.)
			if dx*dx+dz*dz>14.1:
				continue
			var occupied:=false
			for k in 3:
				for other:Transform3D in sets[k]:
					if Vector2(other.origin.x,other.origin.z).distance_squared_to(p)<19.:
						occupied=true
						break
				if occupied:
					break
			if occupied:
				continue
			var kind:=0 if local.randf()<.74-.38*lower else 1
			var size:=local.randf_range(.88,1.81)*(.73+.32*stand)
			var height:=size*local.randf_range(.91,1.25)
			var axes:=Basis(Vector3.UP,local.randf()*TAU).scaled(Vector3(size,height,size))
			sets[kind].append(Transform3D(axes,Vector3(x,h-.16,z)))
			tints[kind].append(Color(local.randf_range(.76,1.),local.randf_range(.82,.99),local.randf_range(.84,1.)))

# Reuse one shell for every instance of each species. Rigid shapes follow
# the true transforms and are grouped into a single static surface per sector.
func _ground_objects(terrain:Node3D,sets:Array,tile:int) -> void:
	var triangles:=PackedVector3Array()
	for kind in 3:
		for pose:Transform3D in sets[kind]:
			triangles.append_array(pose*_solids[kind])
	if triangles.is_empty():
		return
	_solid_faces+=triangles.size()/3
	var body:=StaticBody3D.new()
	body.name="WesternCover_%02d"%tile
	body.collision_layer=1
	body.collision_mask=0
	var volume:=ConcavePolygonShape3D.new()
	volume.set_faces(triangles)
	volume.backface_collision=true
	var physical:=CollisionShape3D.new()
	physical.shape=volume
	body.add_child(physical)
	terrain.add_child(body)

func _batch(terrain: Node3D,kind: int,xforms: Array,colors: Array,tile: int) -> void:
	var mm := MultiMesh.new()
	mm.transform_format=MultiMesh.TRANSFORM_3D
	mm.use_colors=true
	mm.mesh=_assets[kind]
	mm.instance_count=xforms.size()
	_counts[kind]+=xforms.size()
	for i in xforms.size():
		if kind>=3:
			xforms[i]=terrain.call("seat_grass",xforms[i])
		mm.set_instance_transform(i,xforms[i])
		mm.set_instance_color(i,colors[i])
	if kind<2:
		var crowns:=PackedVector2Array()
		for pose:Transform3D in xforms:
			crowns.append(Vector2(pose.origin.x,pose.origin.z))
		mm.set_meta("survey_grove",crowns)
		mm.set_meta("trunk_poses",xforms)
	# The dummy rendering driver has no transform readback; retain for mesh audits.
	if DisplayServer.get_name()=="headless":
		mm.set_meta("qa_transform",xforms)
		mm.set_meta("qa_color",PackedColorArray(colors))
	var node := MultiMeshInstance3D.new()
	node.name="%s_%02d"%[KINDS[kind],tile]
	node.multimesh=mm
	if kind>=3:
		node.visibility_range_end=272.0
		node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	elif kind==2:
		node.visibility_range_end=760.0
	terrain.add_child(node)
	if kind<2:
		# Same placements and trunk silhouette. Add small shoots and twigs only nearby.
		var detail := MultiMesh.new()
		detail.transform_format=MultiMesh.TRANSFORM_3D
		detail.use_colors=true
		detail.mesh=_leaf_detail[kind]
		detail.instance_count=xforms.size()
		for i in xforms.size():
			detail.set_instance_transform(i,xforms[i])
			detail.set_instance_color(i,colors[i])
		if DisplayServer.get_name()=="headless":
			detail.set_meta("qa_transform",xforms)
			detail.set_meta("qa_color",PackedColorArray(colors))
		var near_node := MultiMeshInstance3D.new()
		near_node.name="CoreShoots_%d_%02d"%[kind,tile]
		near_node.multimesh=detail
		near_node.visibility_range_end=182.0
		near_node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		terrain.add_child(near_node)
