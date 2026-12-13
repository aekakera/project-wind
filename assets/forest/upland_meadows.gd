extends RefCounted
## Low, wind-combed swards in the rough ground above the wet bank. Grows
## once on the same triangles as the flight simulation. Width and altitude
## follow a local plane, but the shoots always grow upright.
const WAVES = preload("res://assets/forest/meadow.gdshader")
const CORE := [
	Vector3(0,290,13), Vector3(-250,110,24), Vector3(210,-310,17),
	Vector3(-310,-410,27), Vector3(650,96,13), Vector3(1100,-146,17),
	Vector3(1380,252,11), Vector3(1480,-415,17)
]
const PALETTE := [
	Color("#d2b369"), Color("#f0ce7d"), Color("#fff4d7"),
	Color("#b2a1ed"), Color("#8c86d1"), Color("#e88c78")
]
const UP := Vector3.UP
const TILES := 22
const ROWS := 13
var _terrain: Node3D
var _rng := RandomNumberGenerator.new()
var _points := PackedVector3Array()
var _uv := PackedVector2Array()
var _batches := {}
var _total := 0


func _r(a:float,b:float) -> float:
	return _rng.randf_range(a,b)


func grow(parent:Node3D,land:Node3D) -> void:
	var started := Time.get_ticks_msec()
	_terrain=land
	var mesh := _grass()
	_rng.seed=627713
	# Irregular arcs, not a row of isolated single plants along a contour.
	for j in 169:
		for i in 293:
			var x := -700.+8.22*(i+_r(.09,.91))
			var z := -699.+8.23*(j+_r(.09,.91))
			var h:float = land.height_at(x,z)
			if h<=13.16 or h>234.:
				continue
			var east := smoothstep(555.,922.,x)
			var river := 1.-smoothstep(16.7,23.,h)
			var central := 1.-smoothstep(136.,411.,absf(x-34.)+absf(z-73.)*.24)
			var woods:float = land.forest_at(x,z)
			var band := clampf(.55+.279*sin(x*.032+z*.041)+.238*sin(z*.079-x*.022),0.,1.)
			var open := .023+.034*central-.012*east
			var bank := .126+.29*central+.144*east
			var chance := (open+bank*river)*(.3+1.23*band)*(1.-.52*woods*east)
			if _rng.randf()>=chance:
				continue
			var family := _rng.randf()
			var hue := 0 if family<.47 else (1 if family<.729 else 2)
			if east>.57 and family>.325:
				hue=3 if family<.664 else (4 if family<.829 else 2)
			elif family>.917:
				hue=5 if band>.51 else 3
			var n := _rng.randi_range(10,21)
			if river>.5 or (band>.614 and _rng.randf()<.49):
				n+=_rng.randi_range(9,24)
			var line := Vector2.from_angle(_r(-.8,1.35)+1.16*(band-.46))
			var cross := line.orthogonal()
			var side := _r(1.58,4.76)
			var arc := _r(.12,1.55)
			var spread := n*_r(.303,.619)
			var length_scale := _r(.7,1.27)
			for k in n:
				var u := (float(k)+_rng.randf())/n-.5
				var width := (.49+.47*cos(u*PI))*_r(-side,side)
				var drift := cos(3.1*u+arc)*side*.83+width
				var pt := Vector2(x,z)+line*(u*spread)+cross*drift
				_root(pt.x,pt.y,length_scale*(.82+.24*cos(u*PI)),hue)
	var batches := 0
	for tile in _batches:
		var record:Array=_batches[tile]
		_batch(parent,mesh,tile,record[0],record[1])
		batches+=1
	parent.set_meta("meadow_tufts",_total)
	print("MEADOW_READY tufts=",_total," tiles=",batches," tris_per=",int(_points.size()/3.)," ms=",Time.get_ticks_msec()-started)


func _root(x:float,z:float,size:float,hue:int) -> void:
	if x< -702. or z< -702. or x>1714. or z>702.:
		return
	var y:float=_terrain.height_at(x,z)
	if y<_terrain.water_at(x,z)+1.205 or _terrain.trail_at(x,z)>.079:
		return
	for site:Vector3 in CORE:
		if (x-site.x)*(x-site.x)+(z-site.y)*(z-site.y)<site.z*site.z:
			return
	var scale_x := _r(.81,1.61)*size
	var scale_y := _r(.61,1.23)*size
	var radius := .41*scale_x
	var a:float=_terrain.height_at(x-radius,z)-y
	var b:float=_terrain.height_at(x+radius,z)-y
	var c:float=_terrain.height_at(x,z-radius)-y
	var d:float=_terrain.height_at(x,z+radius)-y
	var slope := Vector2(b-a,d-c)/(.82*scale_x)
	# Suppress shoots straddling a hard ridge. Each root has a short skirt
	# below its plane, keeping both corners attached on a triangle diagonal.
	if slope.length_squared()>.224 or maxf(absf(a+b),absf(c+d))>.078*scale_y:
		return
	var angle := _r(0.,TAU)
	var u := Vector2.from_angle(angle)*scale_x
	var v := Vector2(-u.y,u.x)
	var basis := Basis(Vector3(u.x,u.dot(slope),u.y),UP*scale_y,Vector3(v.x,v.dot(slope),v.y))
	var pose := Transform3D(basis,Vector3(x,y-.041*scale_y,z))
	var ix:=clampi(floori((x+704.)*TILES/2420.),0,TILES-1)
	var iz:=clampi(floori((z+704.)*ROWS/1408.),0,ROWS-1)
	var tile := ix+iz*TILES
	if not _batches.has(tile):
		_batches[tile]=[[],[]]
	var record:Array=_batches[tile]
	var dye:Color = PALETTE[hue]
	dye=dye.lerp(PALETTE[0],_r(.01,.21)).darkened(_r(.0,.13))
	dye.a = _r(.02,.98)
	record[0].append(pose)
	record[1].append(dye)
	_total+=1


func _batch(parent:Node3D,mesh:ArrayMesh,tile:int,poses:Array,tints:Array) -> void:
	var mm := MultiMesh.new()
	mm.transform_format=MultiMesh.TRANSFORM_3D
	mm.use_colors=true
	mm.mesh=mesh
	mm.instance_count=poses.size()
	var low:=Vector3.INF
	var high:=-Vector3.INF
	for i in poses.size():
		var origin:Vector3=poses[i].origin
		low=low.min(origin)
		high=high.max(origin)
		mm.set_instance_transform(i,poses[i])
		mm.set_instance_color(i,tints[i])
	if DisplayServer.get_name()=="headless":
		mm.set_meta("qa_transform",poses)
		mm.set_meta("qa_color",PackedColorArray(tints))
	var node := MultiMeshInstance3D.new()
	node.name="Sward_%03d"%tile
	node.multimesh=mm
	node.extra_cull_margin=1.2
	# All blades disappear smoothly at 161 m. The renderer measures the
	# batch centre, so account for horizontal spread and cliff height as
	# well as the small centre shift caused by the individual blade fans.
	var centre:=(high+low)*.5
	var radius_sq:=0.
	for pose:Transform3D in poses:
		radius_sq=maxf(radius_sq,pose.origin.distance_squared_to(centre))
	node.visibility_range_end=165.+sqrt(radius_sq)
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)


func _tri(a:Vector3,b:Vector3,c:Vector3,material:float,value:float) -> void:
	_points.append(a)
	_points.append(b)
	_points.append(c)
	for i in 3:
		_uv.append(Vector2(material,value))


func _grass() -> ArrayMesh:
	_rng.seed=2250147
	# Seven blade fans plus two stalks. Four folded petals curl outwards.
	for i in 7:
		var angle := 2.4*i+_r(-.46,.46)
		var side := Vector3(cos(angle),0,sin(angle))
		var across := side.cross(UP)
		var width := across*_r(.055,.107)
		var foot := side*_r(.036,.235)-UP*.089
		var knee := foot+UP*_r(.25,.39)+side*_r(.037,.271)
		var point := knee+UP*_r(.029,.283)+side*_r(.196,.41)
		var light := _r(.28,.92)
		_tri(foot-width,foot+width,knee+width*.91,.15,light*.74)
		_tri(foot-width,knee+width*.91,knee-width*.91,.15,light)
		_tri(knee-width*.91,knee+width*.91,point,.15,light*1.117)
	for i in 2:
		var side := Vector3(.84,0,.54)*(-1. if i==0 else 1.)
		var foot := side*.159-UP*.089
		var neck := foot+UP*(.625+.145*i)+side*(.167-.052*i)
		# A second face keeps the stalk present even from exactly side-on.
		for stem in 2:
			var w := (side if stem==1 else side.cross(UP))*.019
			_tri(foot-w,foot+w,neck+w*.46,.41,.65)
			_tri(foot-w,neck+w*.46,neck-w*.46,.41,.87)
		for j in 4:
			var dir := side.rotated(UP,j*PI*.5+.31*i)
			var edge := dir.cross(UP)*.051
			var heart := neck+UP*.084+dir*.034
			var tip := neck+UP*(.144-.012*j)+dir*(.077+.011*i)
			_tri(neck,heart+edge,tip,.83,.78+.045*j)
			_tri(neck,tip,heart-edge,.83,.995-.029*j)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	var normals := PackedVector3Array()
	normals.resize(_points.size())
	normals.fill(UP)
	arrays[Mesh.ARRAY_VERTEX]=_points
	arrays[Mesh.ARRAY_NORMAL]=normals
	arrays[Mesh.ARRAY_TEX_UV]=_uv
	var material := ShaderMaterial.new()
	material.shader=WAVES
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	mesh.surface_set_material(0,material)
	return mesh
