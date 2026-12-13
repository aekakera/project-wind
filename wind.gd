extends Node3D
## World-space air over the valley. The chart, lift model and streamers all
## read the same route table. No particles, no moving physics areas, no CPU
## mesh rebuilding per frame. Disabling visuals leaves the simulation intact.

const ROUTES := preload("res://assets/wind/routes.json")
const SILK := preload("res://assets/wind/current.gdshader")
const MAX_UPDRAFT := 23.0
const MAX_TAILWIND := 17.0

var enabled := true
var _terrain: Node3D
var _seconds := 0.0
var _storm := 0.0
var _material := ShaderMaterial.new()
var _columns: Array[Dictionary] = []
var _courses: Array[Dictionary] = []
var _rng := RandomNumberGenerator.new()
var _vertices := PackedVector3Array()
var _tangents := PackedVector3Array()
var _coordinates := PackedVector2Array()
var _arcs := PackedVector2Array()
var _paint := PackedColorArray()
var _indices := PackedInt32Array()

func setup(terrain: Node3D) -> void:
	_terrain = terrain
	top_level = true
	global_transform = Transform3D.IDENTITY
	_rng.seed = 761102
	_material.shader = SILK
	for record: Dictionary in ROUTES.data:
		if record.type == "lift":
			var centre := Vector2(record.x, record.z)
			_columns.append({"route":record, "centre":centre, "floor":_ground(centre)})
			_add_lift(record, centre)
		else:
			var course := _build_path(record)
			var bounds := Rect2(course[0], Vector2.ZERO)
			for p in course:
				bounds = bounds.expand(p)
			_courses.append({"route":record, "path":course, "bounds":bounds.grow(record.radius)})
			_add_stream(record, course)
		_commit(str(record.id))

func locations() -> Array:
	return ROUTES.data.duplicate(true)

func set_weather(state: Dictionary) -> void:
	_storm = clampf(float(state.get("storm", 0.0)), 0.0, 1.0)
	for key in ["storm", "dusk", "night"]:
		_material.set_shader_parameter(key, clampf(float(state.get(key, 0.0)), 0.0, 1.0))

func _process(dt: float) -> void:
	_seconds += dt
	if visible:
		_material.set_shader_parameter("wind_clock", _seconds)

func _ground(p: Vector2) -> float:
	return float(_terrain.call("surface_at", p.x, p.y))

# One weather vector for the pilot, pennants, grasses and treetops. Only
# XZ is velocity in m/s. Y is the strength of the travelling gust (0..1).
func prevailing_wind(seconds:float,storm:float) -> Vector3:
	if not enabled:
		return Vector3.ZERO
	var angle:=-.31+.25*sin(seconds*.082)+.117*sin(seconds*.23-.4)-.19*storm
	var front:=.51+.325*sin(seconds*.727)+.165*sin(seconds*1.41-.19)
	var speed:=(1.1+1.93*front)*(1.+1.54*storm)
	return Vector3(cos(angle)*speed,front,sin(angle)*speed)

func _exposure(p:Vector2,agl:float,ground:float,wind:Vector3) -> Vector3:
	var breeze:=Vector2(wind.x,wind.z)
	var air:=smoothstep(1.4,22.,agl)
	var cover:=1.
	var lift:=0.
	if agl<91.:
		var upwind:=p-breeze.normalized()*32.
		var rise:=ground-_ground(upwind)
		var canopy:float=_terrain.forest_at(p.x,p.y)
		cover=(1.-.77*smoothstep(2.,28.,-rise-agl))*(1.-canopy*.76*(1.-air))
		lift=smoothstep(3.,34.,rise)*(1.-smoothstep(6.,44.,agl))*.29*breeze.length()
		cover=lerpf(cover,1.,smoothstep(59.,91.,agl))
	var flow:=breeze*(.14+.68*air)*cover
	return Vector3(flow.x,lift,flow.y)*smoothstep(.35,4.,agl)

func _gust(p: Vector2, height: float) -> float:
	# Bounded, spatially coherent gusts. Controllers sample velocity in m/s,
	# never acceleration; simply staying inside cannot build infinite speed.
	return (0.965 + 0.035 * sin(1.73 * _seconds + p.x * 0.041 + p.y * 0.117 + height * 0.07)) * (1.0 + 0.10 * _storm)

func sample(at: Vector3, heading: Vector3) -> Dictionary:
	if not enabled:
		return {"vector":Vector3.ZERO, "label":""}
	var p := Vector2(at.x, at.z)
	var course := Vector2(heading.x, heading.z).normalized()
	var ground:=_ground(p)
	var agl := at.y - ground
	var total := _exposure(p,agl,ground,prevailing_wind(_seconds,_storm))
	var strongest := 0.0
	var label := ""
	for column in _columns:
		var r: Dictionary = column.route
		var distance: float = p.distance_to(column.centre) / r.radius
		if distance >= 1.0:
			continue
		var h: float = (at.y - column.floor) / r.height
		var power := (1.0 - smoothstep(0.14, 1.0, distance)) * (1.0 - smoothstep(0.70, 1.0, h))
		power *= smoothstep(0.4, 4.0, agl) * smoothstep(-0.15, 0.04, h)
		var up: float = r.value * power
		total.y += up
		if up > strongest:
			label = str(r.label)
			strongest = up
	for ribbon in _courses:
		var r: Dictionary = ribbon.route
		if not ribbon.bounds.has_point(p) or agl >= r.height or agl < 0:
			continue
		var path: PackedVector2Array = ribbon.path
		var closest: float = r.radius * r.radius
		var lateral := Vector2.ZERO
		for i in range(1, path.size()):
			var ab := path[i] - path[i-1]
			var t := clampf((p - path[i-1]).dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
			var d2 := p.distance_squared_to(path[i-1] + t * ab)
			if d2 < closest:
				closest = d2
				lateral = ab.normalized()
		if lateral == Vector2.ZERO:
			continue
		var power := (1.0 - smoothstep(0.17, 1.0, sqrt(closest) / r.radius))
		power *= smoothstep(0.5, 3.0, agl) * (1.0 - smoothstep(0.41, 1.0, agl / r.height))
		# A crosswind is a gentle nudge. A headwind cannot reverse the player.
		var gain := smoothstep(-0.38, 0.96, course.dot(lateral))
		var speed: float = r.value * power * gain
		var rise: float = r.rise * power * (0.6 + 0.4 * gain)
		total += Vector3(lateral.x * speed, rise, lateral.y * speed)
		if maxf(speed, rise) > strongest:
			label = str(r.label)
			strongest = maxf(speed, rise)
	total *= _gust(p, agl)
	var flat := Vector2(total.x, total.z).limit_length(MAX_TAILWIND)
	total = Vector3(flat.x, clampf(total.y, 0.0, MAX_UPDRAFT), flat.y)
	return {"vector":total, "label":label if strongest > 1.0 else ""}

func _build_path(config: Dictionary) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for coord in config.points:
		pts.append(Vector2(coord[0], coord[1]))
	# Keep paths smooth in bends and use the exact same segments for the
	# physical current as for the centre of its visible ribbons.
	var result := PackedVector2Array()
	for i in range(pts.size() - 1):
		var count := maxi(2, ceili(pts[i].distance_to(pts[i+1]) / 5.5))
		for j in count:
			result.append(pts[i].cubic_interpolate(pts[i+1], pts[maxi(0, i-1)], pts[mini(pts.size()-1, i+2)], float(j) / count))
	result.append(pts[-1])
	return result

func _add_lift(r: Dictionary, centre: Vector2) -> void:
	var ground := _ground(centre)
	# Uneven broken strands, not a closed helix or a solid marker. The inner
	# core is mostly empty so the falcon stays legible when climbing inside.
	for i in 12:
		var line := PackedVector3Array()
		var base := _rng.randf_range(0.01, 0.34)
		var top := _rng.randf_range(0.65, 1.0)
		var phase := i * 2.39996323
		var span := _rng.randf_range(2.6, 5.8)
		var width: float = r.radius * _rng.randf_range(0.23, 0.78)
		for j in 71:
			var t := float(j) / 70
			var h := lerpf(base, top, t)
			var a := phase + span * t
			var pos := centre + Vector2(cos(a), sin(a)) * width * (0.65 + 0.44 * h + 0.11 * sin(7.0*t+phase))
			var y := maxf(_ground(pos) + 2.0, ground + h * r.height)
			line.append(Vector3(pos.x, y, pos.y))
		_add_ribbon(line, i % 4 == 0)

func _add_stream(r: Dictionary, course: PackedVector2Array) -> void:
	var turn := 0.0
	for i in (7 if r.type == "river" else 10):
		var thread := PackedVector3Array()
		turn += 2.39996323
		var side := _rng.randf_range(-0.42, 0.42)
		var h: float = r.offset * _rng.randf_range(0.55, 1.65)
		for j in course.size():
			var norm := (course[mini(j+1, course.size()-1)] - course[maxi(j-1, 0)]).normalized().orthogonal()
			var nudge := 0.14 * sin(turn + 0.133 * j) + 0.053 * cos(0.35 * j + turn)
			var pos := course[j] + norm * (side + nudge) * float(r.radius)
			var y := _ground(pos) + h * (1.0 + 0.18 * cos(0.21 * j + turn))
			thread.append(Vector3(pos.x, y, pos.y))
		# Air rolls over the ridge instead of tracing each isolated rock.
		# A forward and reverse sweep limits the apparent climb per metre.
		for step in [-1,1]:
			for j in range(1,thread.size()):
				var k:int=j if step==1 else thread.size()-1-j
				var q:=thread[k]
				q.y=maxf(q.y,thread[k-step].y-4.1)
				thread[k]=q
		_add_ribbon(thread, i % 3 == 0)

func _add_ribbon(points: PackedVector3Array, accent: bool) -> void:
	var seed_phase := _rng.randf()
	var style := Color(_rng.randf_range(0.26, 0.94), _rng.randf(), float(accent), _rng.randf_range(0.58, 0.99))
	var length := 0.0
	for i in points.size():
		if i > 0:
			length += points[i-1].distance_to(points[i])
		var k := _vertices.size()
		var tangent := (points[mini(i+1, points.size()-1)] - points[maxi(i-1, 0)]).normalized()
		for s in [-1, 1]:
			_vertices.append(points[i])
			_tangents.append(tangent)
			_coordinates.append(Vector2(length, s))
			_arcs.append(Vector2(float(i) / (points.size()-1), seed_phase))
			_paint.append(style)
		if i > 0:
			_indices.append_array(PackedInt32Array([k-2, k, k-1, k-1, k, k+1]))

func _commit(id: String) -> void:
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _vertices
	arrays[Mesh.ARRAY_NORMAL] = _tangents
	arrays[Mesh.ARRAY_TEX_UV] = _coordinates
	arrays[Mesh.ARRAY_TEX_UV2] = _arcs
	arrays[Mesh.ARRAY_COLOR] = _paint
	arrays[Mesh.ARRAY_INDEX] = _indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, _material)
	var obj := MeshInstance3D.new()
	obj.mesh = mesh
	obj.name = id
	obj.extra_cull_margin = 4.0
	obj.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(obj)
	_vertices.clear()
	_tangents.clear()
	_coordinates.clear()
	_arcs.clear()
	_paint.clear()
	_indices.clear()
