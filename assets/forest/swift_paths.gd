extends Node3D
## Small, independent rookeries. The ellipses are in world metres and
## were checked against both banks, all tree crowns and the waterfall pools.
## Only the falcon is playable. The swifts have no collision or game state.
const FLIGHT = preload("res://assets/forest/air_swifts.gdshader")
# Centre, radii, bearing (degrees), angular rate & start phase, family size.
const PATHS := [
	[Vector3(34,61,179), Vector2(23,14), -18., Vector2(.51, .82), 5],
	[Vector3(69,14.4,71), Vector2(16,5.4), -53., Vector2(-.77, 1.71), 6],
	[Vector3(117,22,-31), Vector2(16,7), 34., Vector2(.72, 1.94), 4],
	[Vector3(-118,21,-270), Vector2(24,17), 37., Vector2(-.45, .73), 7],
	[Vector3(210,141,-301), Vector2(22,18), -80., Vector2(.56, -1.43), 5],
	[Vector3(1150,79,-77), Vector2(17,10), -16., Vector2(-.67, .22), 6],
	[Vector3(1375,50,256), Vector2(16,13), 25., Vector2(.63, -.93), 5],
	[Vector3(1440,252,-385), Vector2(23,13), 12., Vector2(-.48, 2.75), 6],
	[Vector3(651,157,92), Vector2(21,11), 24., Vector2(.53, 1.14), 7],
	[Vector3(-248,77,104), Vector2(19,12), 68., Vector2(-.61, -.49), 5],
	[Vector3(-329,225,-451),Vector2(18,9),-19.,Vector2(.58,2.76),4],
	[Vector3(1381,22,18),Vector2(21,14),53.,Vector2(-.51,-1.34),6]
]
var _clock := 0.
var _visual: Node3D
var _turns: Array[Basis] = []
var _materials: Array[ShaderMaterial] = []
var _vertices := PackedVector3Array()
var _tones := PackedColorArray()
var _normals := PackedVector3Array()


func _ready() -> void:
	add_to_group("seven_winds_wildlife")
	var mesh := _swift()
	for i in PATHS.size():
		var route: Array = PATHS[i]
		var material := ShaderMaterial.new()
		material.shader = FLIGHT
		material.set_shader_parameter("ellipse",route[1])
		material.set_shader_parameter("cadence",route[3])
		_materials.append(material)
		var turn := Basis(Vector3.UP,deg_to_rad(route[2]))
		_turns.append(turn)
		var flock := MultiMesh.new()
		flock.transform_format = MultiMesh.TRANSFORM_3D
		flock.mesh = mesh
		flock.instance_count = route[4]
		var transforms: Array[Transform3D] = []
		for j in flock.instance_count:
			var pose := Transform3D(turn,route[0])
			flock.set_instance_transform(j,pose)
			if DisplayServer.get_name()=="headless":
				transforms.append(pose)
		if not transforms.is_empty():
			flock.set_meta("qa_transform",transforms)
		var batch := MultiMeshInstance3D.new()
		batch.name = "Family_%02d" % (i+1)
		batch.multimesh = flock
		batch.material_override = material
		batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# Covers the whole circuit including the separation of following birds.
		batch.extra_cull_margin = 34.
		batch.visibility_range_end = 232.
		add_child(batch)


func _process(delta: float) -> void:
	# A pausable clock shared with the audio positions; not a renderer timer.
	_clock += delta
	for material in _materials:
		material.set_shader_parameter("wind_clock",_clock)


func swift_centres() -> PackedVector3Array:
	# The leader in each family, including the defensive ascent near the
	# peregrine. Mirrors instance zero in air_swifts.gdshader.
	if not is_instance_valid(_visual):
		_visual = get_node_or_null("../../Player/Visuals") as Node3D
	var bird := _visual.to_global(Vector3(0,.111,0)) if _visual else Vector3(0,-100,0)
	var positions := PackedVector3Array()
	for i in _turns.size():
		var route: Array = PATHS[i]
		var centre: Vector3 = route[0]
		var axes: Vector2 = route[1]
		var cadence: Vector2 = route[3]
		var a := cadence.x*_clock+cadence.y
		a += .147*sin(2.*a)
		var rise := 1.56*sin(2.*a+.46)+.57*sin(1.7*_clock+cadence.y)
		var room := clampf((centre.y-12.45)/3.96,0.,1.)
		# High families trade speed for height, then descend across the
		# thermal again. Keep the audible flock centre on the visible lead.
		rise+=3.8*sin(.355*_clock+cadence.y)*smoothstep(36.,77.,centre.y)
		var point := centre+_turns[i]*Vector3(axes.x*cos(a),room*rise,axes.y*sin(a))
		point.y += 2.85*room*(1.-smoothstep(3.,17.,point.distance_to(bird)))
		positions.append(point)
	return positions


func _tri(a:Vector3,b:Vector3,c:Vector3,tone:Color) -> void:
	var normal := (c-a).cross(b-a).normalized()
	var flip := normal.y < 0.
	if flip:
		normal = -normal
	_vertices.append(a)
	_vertices.append(c if flip else b)
	_vertices.append(b if flip else c)
	for i in 3:
		_normals.append(normal)
		_tones.append(tone)


func _swift() -> ArrayMesh:
	# Original forked tail and long swept sickle wings, approximately half
	# the span of the player. A narrow, ivory rump shows on the banking turn.
	var ink := Color("#17263b")
	var shoulder := Color("#324860")
	var wing := Color("#212e45")
	var ivory := Color("#f0e2c2")
	var nose := Vector3(0,.003,-.132)
	var chest := Vector3(0,-.041,-.028)
	var mantle := Vector3(0,.035,-.054)
	var root := Vector3(0,.019,.066)
	var tail := Vector3(0,-.004,.115)
	for side in [-1.,1.]:
		var edge := Vector3(.039*side,.0,-.048)
		var flank := Vector3(.029*side,.0,.059)
		var point := Vector3(.057*side,-.013,.177)
		_tri(nose,mantle,edge,ink)
		_tri(nose,chest,edge,ivory)
		_tri(mantle,edge,flank,shoulder)
		_tri(mantle,root,flank,shoulder)
		_tri(chest,edge,flank,ivory)
		_tri(chest,flank,tail,ivory)
		_tri(root,flank,tail,ivory)
		_tri(flank,point,tail,ink)
		var wrist := Vector3(.148*side,.023,-.079)
		var elbow := Vector3(.139*side,.018,.012)
		var back := Vector3(.108*side,.016,.028)
		var tip := Vector3(.287*side,-.014,.098)
		var bow := Vector3(.241*side,.007,-.005)
		var seam := Vector3(.174*side,.022,-.042)
		_tri(mantle,wrist,edge,shoulder)
		_tri(edge,wrist,elbow,wing)
		_tri(edge,elbow,flank,wing)
		_tri(elbow,back,flank,ink)
		_tri(wrist,seam,elbow,ivory.darkened(.23))
		_tri(wrist,bow,seam,ink)
		_tri(seam,bow,tip,wing)
		_tri(seam,tip,elbow,ink)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _vertices
	arrays[Mesh.ARRAY_NORMAL] = _normals
	arrays[Mesh.ARRAY_COLOR] = _tones
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	return mesh
