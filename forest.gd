extends Node3D
## East of the old plateau: a layered temperate forest with a clear central
## trail. Stand boundaries are a rendering optimization, not ecological zones.
## Each cell owns one simplified static collider, never a body per tree.

const BOTANY = preload("res://assets/forest/botany.gd")
const SWIFTS = preload("res://assets/forest/swift_paths.gd")
const MEADOWS = preload("res://assets/forest/upland_meadows.gd")
const NAMES := ["Fir", "Beech", "Silver", "Basalt", "Windfall", "Fern", "Foxfire", "LeafLitter"]
const WEST := 704.0
const NORTH := -704.0
const NX := 11
const NZ := 16
const DX := 92.0
const DZ := 88.0
const SITES := [
	Vector3(1100,-146,21.6), Vector3(1380,252,16.3), Vector3(1480,-415,23.5)
]
const V := Vector3.UP
const RADIUS := [0.435,0.61,0.37]
const HEIGHT := [12.52,10.21,10.21]
const TOP := [Vector3(0.27,12.52,-0.23),Vector3(-0.15,10.21,0.12),Vector3(-0.15,10.21,0.12)]
var _terrain: Node
var _rng := RandomNumberGenerator.new()
var _assets: Array[ArrayMesh] = []
var _detail: Array[ArrayMesh] = []
var _fine_nodes: Array[MultiMeshInstance3D] = []
var _counts := PackedInt32Array([0,0,0,0,0,0,0,0])
var _hits := PackedVector3Array()
var _high := true
var _triangles := 0
var _meadows: Node3D


func set_quality(high: bool) -> void:
	_high = high
	if _meadows:
		_meadows.visible=high
	for batch in _fine_nodes:
		# Keep flower patches and silhouette. Disabling the additive shoots
		# has no effect on navigation, tree population or collision.
		batch.visible = high or not batch.name.begins_with("Shoots")
		batch.visibility_range_end = float(batch.get_meta("far")) * (1.0 if high else 0.67)


func population() -> Dictionary:
	return {
		"fir":_counts[0], "beech":_counts[1], "silver":_counts[2],
		"basalt":_counts[3], "windfall":_counts[4], "fern":_counts[5],
		"foxfire":_counts[6], "ground":_counts[7], "collision_triangles":_triangles
	}


func _ready() -> void:
	var start := Time.get_ticks_msec()
	_terrain = get_node("../Terrain")
	var plant := BOTANY.new()
	for i in 3:
		var pair := plant.tree(i)
		_assets.append(pair[0])
		_detail.append(pair[1])
	_assets.append(plant.stone())
	_assets.append(plant.log_mesh())
	_assets.append(plant.understory(false))
	_assets.append(plant.understory(true))
	_assets.append(plant.floor_mesh())
	for z in NZ:
		for x in NX:
			_stand(x,z)
	var swifts := SWIFTS.new()
	swifts.name = "Swifts"
	add_child(swifts)
	_meadows = Node3D.new()
	_meadows.name = "WindMeadows"
	add_child(_meadows)
	MEADOWS.new().grow(_meadows,_terrain)
	preload("res://assets/forest/glades.gd").new().grow(_meadows,_terrain)
	set_quality(_high)
	print("FOREST_READY ",population()," ms=",Time.get_ticks_msec()-start)


func _r(a: float,b: float) -> float:
	return _rng.randf_range(a,b)


func _reserved(x: float,z: float) -> bool:
	for p: Vector3 in SITES:
		if (x-p.x)*(x-p.x)+(z-p.y)*(z-p.y) < p.z*p.z:
			return true
	return false


func _stand(ix: int,iz: int) -> void:
	var tile := ix+iz*NX
	var x0 := WEST+ix*DX
	var z0 := NORTH+iz*DZ
	_rng.seed = 764037 + tile*1193
	var placements := [[],[],[],[],[],[],[],[]]
	var colors := [[],[],[],[],[],[],[],[]]
	# Stratified, jittered starts: no roads through trunks, no perfect rows,
	# and a smaller group of saplings near the edge of mature stands.
	var cells := 12
	for j in cells:
		for i in cells:
			var x := x0+(i+_r(0.14,0.86))*DX/cells
			var z := z0+(j+_r(0.14,0.86))*DZ/cells
			var density: float = _terrain.forest_at(x,z)
			if density < 0.058 or _rng.randf() > 0.94*density:
				continue
			if _reserved(x,z) or _terrain.trail_at(x,z)>0.015:
				continue
			var y: float = _terrain.height_at(x,z)
			if y < _terrain.water_at(x,z)+0.67:
				continue
			var dy1: float = _terrain.height_at(x+1.5,z)-_terrain.height_at(x-1.5,z)
			var dy2: float = _terrain.height_at(x,z+1.5)-_terrain.height_at(x,z-1.5)
			if dy1*dy1+dy2*dy2>4.65:
				continue
			var mixed := 0.52+0.19*sin(z*0.042+x*0.013)+0.25*cos(0.021*x-0.034*z)
			var kind := 0 if _rng.randf()<clampf(mixed*0.65+(y-78.)*0.004,0.13,0.91) else 1
			if kind==1 and _rng.randf()<0.37+0.19*sin(x*0.034):
				kind = 2
			var size := _r(0.73,1.24)*lerpf(0.61,1.18,density)
			if _rng.randf()<0.156:
				size *= _r(0.42,0.76)
			var vertical := size*_r(0.91,1.29)
			var basis := Basis(V,_r(0,TAU)).scaled(Vector3(size,vertical,size))
			var origin := Vector3(x,y-0.096*size,z)
			var cast := Transform3D(basis,origin)
			placements[kind].append(cast)
			var shade := _r(0.82,1.0)
			colors[kind].append(Color(shade*_r(0.77,1.0),shade,_r(0.79,1.0)))
			# The crown and fine twigs brush past the bird. The woody centre
			# remains solid, including in economy mode.
			var tip: Vector3 = cast * TOP[kind]
			_shell(origin-V*0.30,tip,RADIUS[kind]*size,0.171*size,5)
	# Vigorous undergrowth is clustered along the margins of the walking trail,
	# in mossy pockets, and at natural breaks in the canopy.
	for i in 276:
		var x := x0+_r(0.5,DX-0.5)
		var z := z0+_r(0.5,DZ-0.5)
		if _reserved(x,z):
			continue
		var density: float = _terrain.forest_at(x,z)
		var trail: float = _terrain.trail_at(x,z)
		if trail>0.42 or (density<0.24 and trail<0.035):
			continue
		if _rng.randf()>density*0.88+trail*0.75:
			continue
		var y: float = _terrain.height_at(x,z)
		if y<_terrain.water_at(x,z)+0.27:
			continue
		var k := 6 if _rng.randf()<0.16 else 5
		var chance := _rng.randf()
		if trail<0.012 and density>0.25:
			if chance<0.067:
				k = 3
			elif chance<0.095:
				k = 4
		var size := _r(0.62,1.49)
		var angle := _r(0,TAU)
		var basis := Basis(V,angle).scaled(Vector3(size,size,size))
		var pos := Vector3(x,y,z)
		var tint:=Color(_r(0.81,1.0),_r(0.87,1.0),_r(0.76,1.0)) if k==3 else Color.WHITE
		if k==4:
			# Follow the surface at both ends of a fallen tree. Reject sharp
			# drops rather than leaving a log suspended over an escarpment.
			var end := basis*Vector3(2.42,0,0.24)
			var h0: float = _terrain.height_at(x-end.x,z-end.z)
			var h1: float = _terrain.height_at(x+end.x,z+end.z)
			if absf(0.5*(h0+h1)-y)>0.19 or absf(h0-h1)>0.96:
				continue
			if _terrain.trail_at(x-end.x,z-end.z)>0.05 or _terrain.trail_at(x+end.x,z+end.z)>0.05:
				continue
			basis = basis * Basis(Vector3.BACK,atan2(h1-h0,2.0*end.length()))
			pos.y = 0.5*(h0+h1)-0.07*size
			_shell(pos+basis*Vector3(-2.39,0.36,-0.27),pos+basis*Vector3(2.51,0.31,0.24),0.42*size,0.33*size,6)
		elif k==3:
			if not _terrain.supports_stone(Vector2(x,z),1.33*size):continue
			pos.y -= 0.13*size
			if size>0.8:
				_shell(pos-V*0.18,pos+V*1.14*size,1.33*size,0.72*size,6)
		placements[k].append(Transform3D(basis,pos))
		colors[k].append(tint if k==3 else Color(_r(0.81,1.0),_r(0.87,1.0),_r(0.76,1.0)))
		if k>=5:
			for j in _rng.randi_range(1,3):
				var u := x+_r(-1.51,1.51)
				var w := z+_r(-1.51,1.51)
				if _terrain.trail_at(u,w)>0.53 or _reserved(u,w):
					continue
				var h: float = _terrain.height_at(u,w)
				if h < _terrain.water_at(u,w)+0.11 or absf(h-y)>0.84:
					continue
				var b := Basis(V,_r(0,TAU)).scaled(Vector3.ONE*size*_r(0.48,0.91))
				placements[k].append(Transform3D(b,Vector3(u,h,w)))
				colors[k].append(Color(0.92,1.0,0.93))
	# A second scale of vegetation. Plant close to trunk flares and along
	# trail verges, without filling the whole hillside with tiny distant meshes.
	for k in 3:
		for cast: Transform3D in placements[k]:
			for j in 4:
				var offset := Vector3.RIGHT.rotated(V,j*1.571+_r(-0.49,0.48))*_r(0.88,2.1)
				_scatter_leaf(cast.origin.x+offset.x,cast.origin.z+offset.z,placements,colors)
	for i in 208:
		var x := x0+_r(0.33,DX-0.33)
		var z := z0+_r(0.33,DZ-0.33)
		var d: float = _terrain.forest_at(x,z)
		var verge: float = _terrain.trail_at(x,z)
		if d<0.24 and verge<0.012:
			continue
		if _rng.randf()>d+verge*4.0:
			continue
		_scatter_leaf(x,z,placements,colors)
		if verge>0.02 or d>0.73:
			_scatter_leaf(x+_r(-1,1),z+_r(-1,1),placements,colors)
	for k in NAMES.size():
		if placements[k].is_empty():
			continue
		_counts[k] += placements[k].size()
		var far := 0.0 if k<=2 else (471.0 if k<=4 else (158.0 if k<7 else 113.0))
		_batch("%s_%03d"%[NAMES[k],tile],_assets[k],placements[k],colors[k],far,k<5)
		if k<3:
			_batch("Shoots_%s_%03d"%[NAMES[k],tile],_detail[k],placements[k],colors[k],184.0,false)
	if not _hits.is_empty():
		_triangles += floori(_hits.size()/3.0)
		var body := StaticBody3D.new()
		body.name = "Trunks_%03d"%tile
		body.collision_mask = 0
		var shape := ConcavePolygonShape3D.new()
		shape.set_faces(_hits)
		shape.backface_collision = true
		var collider := CollisionShape3D.new()
		collider.shape = shape
		body.add_child(collider)
		add_child(body)
		_hits = PackedVector3Array()


func _scatter_leaf(x:float,z:float,placements:Array,colors:Array) -> void:
	if _reserved(x,z) or _terrain.trail_at(x,z)>0.58:
		return
	var y: float = _terrain.height_at(x,z)
	if y<_terrain.water_at(x,z)+0.13:
		return
	var dx: float = _terrain.height_at(x+0.5,z)-_terrain.height_at(x-0.5,z)
	var dz: float = _terrain.height_at(x,z+0.5)-_terrain.height_at(x,z-0.5)
	if dx*dx+dz*dz>0.62:
		return
	var axis := Vector3(-dx,1,-dz).normalized()
	var basis := Basis(Quaternion(V,axis)) * Basis(V,_r(0,TAU))
	var scallop := _r(0.63,1.48)
	placements[7].append(Transform3D(basis.scaled(Vector3.ONE*scallop),Vector3(x,y-0.02,z)))
	colors[7].append(Color(_r(0.71,0.96),_r(0.74,1.0),_r(0.67,0.87)))


func _batch(label: String,mesh: ArrayMesh,placements: Array,colors: Array,far: float,shadow: bool) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = placements.size()
	for i in placements.size():
		mm.set_instance_transform(i,placements[i])
		mm.set_instance_color(i,colors[i])
	if shadow and far<=0.0:
		var crowns:=PackedVector2Array()
		for pose:Transform3D in placements:
			crowns.append(Vector2(pose.origin.x,pose.origin.z))
		mm.set_meta("survey_grove",crowns)
		mm.set_meta("trunk_poses",placements)
	if DisplayServer.get_name()=="headless":
		mm.set_meta("qa_transform",placements)
		mm.set_meta("qa_color",PackedColorArray(colors))
	var node := MultiMeshInstance3D.new()
	node.name = label
	node.multimesh = mm
	node.extra_cull_margin = 0.44
	if far>0.0:
		node.set_meta("far",far)
		node.visibility_range_end = far
		_fine_nodes.append(node)
	if not shadow:
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)


func _shell(a: Vector3,b: Vector3,r: float,t: float,sides: int) -> void:
	var axis := (b-a).normalized()
	var dx := axis.cross(Vector3.BACK if absf(axis.z)<0.85 else V).normalized()
	var dz := axis.cross(dx)
	var prev := dx
	for i in range(1,sides+1):
		var angle := TAU*float(i)/sides
		var dir := dx*cos(angle)+dz*sin(angle)
		_hits.append(a+prev*r)
		_hits.append(b+dir*t)
		_hits.append(a+dir*r)
		_hits.append(a+prev*r)
		_hits.append(b+prev*t)
		_hits.append(b+dir*t)
		_hits.append(b)
		_hits.append(b+dir*t)
		_hits.append(b+prev*t)
		_hits.append(a)
		_hits.append(a+prev*r)
		_hits.append(a+dir*r)
		prev = dir
