extends Node3D
## Плато Семи Ветров. The sites share the same stonecutters' language:
## split wedges, inlaid brass, seven wind marks, and asymmetrical wing tips.
## Geometry is deterministic, in metres; each site submits at most four surfaces.
## The terrain owns the clearings. Only the centre height needs to be sampled.

const BOTANY = preload("res://assets/forest/botany.gd")
const WEATHERED = preload("res://assets/landmarks/weathered.gdshader")
const MOTES = preload("res://assets/landmarks/motes.gdshader")
const BREEZE = preload("res://assets/landmarks/breeze.gdshader")
const SKYLINE = preload("res://assets/landmarks/skyline.gdshader")
const SITES := [
	["lookout", "Начальный карниз", 0.0, 290.0, 0.0],
	["terraces", "Террасы Ключей", -250.0, 110.0, 0.455],
	["grove", "Роща Корневода", 210.0, -310.0, 0.789],
	["observatory", "Кольцо Зенита", -310.0, -410.0, 0.3844],
	["camp", "Приют у перевала", 650.0, 96.0, -0.38],
	["redheart", "Багряное сердце", 1100.0, -146.0, 0.34],
	["whisper", "Шепчущий брод", 1380.0, 252.0, -0.7854],
	["bluff", "Ветровой утёс", 1480.0, -415.0, 0.184],
]
const STONE := Color("#8297a3")
const BLUE := Color("#526b7b")
const PALE := Color("#c0c8bd")
const ASH := Color("#a6b0ae")
const SLATE := Color("#455767")
const BRASS := Color("#d6aa59")
const BARK := Color("#57453f")
const WOOD := Color("#946844")
const ROPE := Color("#c8a572")
const CLOTH := Color("#157177")
const AQUA := Color("#6feafa")
const IVORY := Color("#f6d990")
const V := Vector3.UP
const FORWARD := Vector3.FORWARD
const BACK := Vector3.BACK

var _terrain: Node
var _rng := RandomNumberGenerator.new()
var _site: Node3D
var _look: ShaderMaterial
var _lit: StandardMaterial3D
var _silk: ShaderMaterial
var _beam: ShaderMaterial
var _sky_strength := 0.0
var _points := PackedVector3Array()
var _normals := PackedVector3Array()
var _colors := PackedColorArray()
var _hits := PackedVector3Array()
var _geom: ArrayMesh
var _locations: Array = []
var _trees := {}


func landmarks() -> Array:
	return _locations.duplicate(true)


func set_storm(amount: float) -> void:
	_sky_strength = clampf(amount, 0.0, 1.0)
	if _beam:
		_beam.set_shader_parameter("storm", _sky_strength)
	if _lit:
		_lit.emission_energy_multiplier = lerpf(0.48, 1.4, _sky_strength)


func _ready() -> void:
	_terrain = get_node("../Terrain")
	_look = ShaderMaterial.new()
	_look.shader = WEATHERED
	preload("res://assets/terrain/gouache.gd").bind(_look)
	preload("res://assets/terrain/gouache.gd").mineral(_look)
	_lit = StandardMaterial3D.new()
	_lit.albedo_color = Color("#58c9db")
	_lit.emission_enabled = true
	_lit.emission = AQUA
	_silk = ShaderMaterial.new()
	_silk.shader = BREEZE
	preload("res://assets/terrain/gouache.gd").bind(_silk)
	_beam = ShaderMaterial.new()
	_beam.shader = SKYLINE
	set_storm(_sky_strength)
	for i in range(SITES.size()):
		var entry: Array = SITES[i]
		var y: float = _terrain.height_at(entry[2], entry[3])
		var origin := Vector3(entry[2], y, entry[3])
		_locations.append({"id": entry[0], "name": entry[1], "position": origin})
		_rng.seed = 19077 + 241 * i
		_site = Node3D.new()
		_site.name = entry[0]
		_site.position = origin
		_site.rotation.y = entry[4]
		add_child(_site)
		_geom = ArrayMesh.new()
		match i:
			0: _lookout()
			1: _terraces()
			2: _grove()
			3: _observatory()
			4: _camp()
			5: _redheart()
			6: _whisper()
			7: _bluff()
		_finish_site()
	# The actual submerged ruins are part of the continuous terrain.
	_locations.append({"id":"drowned","name":"Затонувшие врата","position":Vector3(-160,1.5,-360)})


func _flush(material: Material) -> void:
	if material==_look and _geom.get_surface_count()==0:
		_waystone()
	if _points.is_empty():
		return
	var attrs := []
	attrs.resize(Mesh.ARRAY_MAX)
	attrs[Mesh.ARRAY_VERTEX] = _points
	attrs[Mesh.ARRAY_NORMAL] = _normals
	attrs[Mesh.ARRAY_COLOR] = _colors
	_geom.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, attrs)
	_geom.surface_set_material(_geom.get_surface_count() - 1, material)
	_points = PackedVector3Array()
	_normals = PackedVector3Array()
	_colors = PackedColorArray()


func _finish_site() -> void:
	_flush(_look)
	var node := MeshInstance3D.new()
	node.name = "Stonework"
	node.mesh = _geom
	node.extra_cull_margin = 0.5
	_site.add_child(node)
	if not _hits.is_empty():
		var body := StaticBody3D.new()
		body.name = "Walkable"
		var mesh_shape := ConcavePolygonShape3D.new()
		mesh_shape.backface_collision = true
		mesh_shape.set_faces(_hits)
		var clip := CollisionShape3D.new()
		clip.shape = mesh_shape
		body.add_child(clip)
		_site.add_child(body)
		_hits = PackedVector3Array()

# Inlay a brass departure bearing into the paving. Each long ray points
# at the next actual stop of the sightseeing circuit, even on rotated sites.
func _waystone() -> void:
	var key:=str(_site.name)
	var centres:={
		"lookout":Vector3(0,.141,-5.27),"terraces":Vector3(0,0,6.1),
		"grove":Vector3(0,0,1.3),"camp":Vector3(.2,0,-2.35),
		"redheart":Vector3(0,0,5.7),"whisper":Vector3(0,0,0),"bluff":Vector3.ZERO
	}
	if not centres.has(key):
		return
	var next:={"lookout":2,"grove":8,"terraces":4,"camp":5,"redheart":7,"bluff":6,"whisper":0}
	var hop:int=next[key]
	var mark:=Vector3(-160,0,-360) if hop==8 else Vector3(SITES[hop][2],0,SITES[hop][3])
	var axis:=_site.basis.inverse()*(mark-_site.position)
	axis.y=0.
	axis=axis.normalized()
	var hub:Vector3=centres[key]
	var size:=.81 if key=="lookout" else 1.47
	_rod(hub-V*.084,hub+V*.035,size,size*.965,SLATE,21)
	_rod(hub+V*.035,hub+V*.042,size*.906,size*.904,BRASS,21)
	_rod(hub+V*.042,hub+V*.05,size*.844,size*.84,BLUE,21)
	var p:=hub+V*.053
	for i in 7:
		var ray:=axis.rotated(V,TAU*i/7.)
		var side:=ray.cross(V)*(.092*size)
		var stem:=p+ray*size*.247
		var tip:=p+ray*size*(.83 if i==0 else .59)
		_face(stem-side,stem+side,tip,IVORY if i==0 else _tone(BRASS,.81))
		_face(stem-side,p,stem+side,BRASS)
	_rod(p,p+V*.04,.112*size,.081*size,BRASS,7)


func _rand(a: float, b: float) -> float:
	return _rng.randf_range(a, b)


func _tone(c: Color, amount: float) -> Color:
	return Color(c.r * amount, c.g * amount, c.b * amount, c.a)


# Model in conventional outward order. Godot submits clockwise triangles.
func _hit(a: Vector3, b: Vector3, c: Vector3) -> void:
	_hits.append(a)
	_hits.append(c)
	_hits.append(b)


func _face(a: Vector3, b: Vector3, c: Vector3, col: Color, solid := false) -> void:
	var normal := (b - a).cross(c - a)
	if normal.length_squared() < 1e-14:
		return
	normal = normal.normalized()
	_points.append(a)
	_points.append(c)
	_points.append(b)
	_normals.append(normal)
	_normals.append(normal)
	_normals.append(normal)
	_colors.append(col)
	_colors.append(col)
	_colors.append(col)
	if solid:
		_hit(a, b, c)


func _quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, col: Color, solid := false) -> void:
	_face(a, b, c, col, solid)
	_face(a, c, d, col, solid)


func _cap(ring: PackedVector3Array, col: Color, reverse: bool, solid: bool) -> void:
	for i in range(1, ring.size() - 1):
		if reverse:
			_face(ring[0], ring[i + 1], ring[i], col, solid)
		else:
			_face(ring[0], ring[i], ring[i + 1], col, solid)


func _wall(lo: PackedVector3Array, hi: PackedVector3Array, col: Color, solid: bool) -> void:
	for i in range(lo.size()):
		var j := (i + 1) % lo.size()
		_quad(lo[i], lo[j], hi[j], hi[i], _tone(col, _rand(0.925, 1.035)), solid)


# Worn, chamfered masonry. 'centre' is the midpoint, not the base.
func _slab(centre: Vector3, size: Vector3, yaw: float, col: Color,
		bevel := 0.06, corner := 0.18, solid := false) -> void:
	var x := size.x * 0.5
	var z := size.z * 0.5
	var cut := minf(corner, minf(x, z) * 0.73)
	var chamfer := minf(bevel, minf(minf(x, z) * 0.23, size.y * 0.35))
	var rot := Basis(V, yaw)
	var footprint := [
		Vector3(-x, 0, -z + cut), Vector3(-x, 0, z - cut),
		Vector3(-x + cut, 0, z), Vector3(x - cut, 0, z),
		Vector3(x, 0, z - cut), Vector3(x, 0, -z + cut),
		Vector3(x - cut, 0, -z), Vector3(-x + cut, 0, -z)]
	var lo := PackedVector3Array()
	var hi := PackedVector3Array()
	var lip := PackedVector3Array()
	for p: Vector3 in footprint:
		var outer := centre + rot * p
		lo.append(outer - V * size.y * 0.5)
		hi.append(outer + V * (size.y * 0.5 - chamfer))
		var inset := Vector3(p.x * (1.0 - chamfer / x), 0, p.z * (1.0 - chamfer / z))
		lip.append(centre + rot * inset + V * size.y * 0.5)
	_wall(lo, hi, col, solid)
	_wall(hi, lip, _tone(col, 1.12), solid)
	_cap(lip, _tone(col, 1.05), false, solid)
	_cap(lo, _tone(col, 0.79), true, solid)


# Tapered pole, branch or wrapped binding in any orientation.
func _rod(a: Vector3, b: Vector3, r0: float, r1: float, col: Color,
		sides := 7, solid := false, angle := 0.0) -> void:
	var axis := (b - a).normalized()
	var right := axis.cross(V if absf(axis.y) < 0.92 else BACK).normalized()
	var up := axis.cross(right)
	var lo := PackedVector3Array()
	var hi := PackedVector3Array()
	for i in range(sides):
		var theta := angle + TAU * float(i) / float(sides)
		var dir := right * cos(theta) + up * sin(theta)
		lo.append(a + dir * r0)
		hi.append(b + dir * r1)
	_wall(lo, hi, col, solid)
	_cap(hi, _tone(col, 1.1), false, solid)
	_cap(lo, _tone(col, 0.76), true, solid)


func _cord(a: Vector3, b: Vector3, dip: float, width: float, col: Color) -> void:
	var prev := a
	for i in range(1, 8):
		var u := float(i) / 7.0
		var point := a.lerp(b, u) - V * (dip * 4.0 * u * (1.0 - u))
		_rod(prev, point, width, width, col, 5)
		prev = point


# Toothed pennant: the two tips are woven into the same strip at the hoist.
func _banner(p: Vector3, length: float, height: float, col: Color, side := 1.0) -> void:
	var steps := 13
	var last: Array[Vector3] = []
	for i in range(steps + 1):
		var t := float(i) / float(steps)
		var points: Array[Vector3] = []
		for row in [0.0, 0.17, 0.24, 0.58, 0.89, 1.0]:
			var tip: float = maxf(0.0, 1.0 - absf(row - 0.58) * 2.3) * pow(t, 3.0)
			var u: float = t - tip * 0.30
			var edge := p + Vector3(length * side * u, -height * row * lerpf(1.0, 0.71, t), 0)
			edge.y += height * (-0.44 * u + 0.11 * sin(7.5 * u))
			edge.z += 0.12 * length * (sin(5.5 * u) * 0.4 + u)
			points.append(edge)
		if i > 0:
			for j in range(5):
				var color := col
				if j == 1 or j == 4 or i == 2:
					color = IVORY
				elif j == 0:
					color = _tone(col, 1.24)
				elif j == 3:
					color = _tone(col, 0.87)
				color.a = t
				_quad(last[j], points[j], points[j + 1], last[j + 1], color)
				# Triangle order is A,C,B / A,D,C. Shared A,D vertices
				# must carry *identical* weights on the preceding segment.
				for k in [0, 3, 4]:
					_colors[_colors.size() - 6 + k].a = t - 1.0 / float(steps)
		last = points


# A few narrow blade fans bordering stone, not a second grass field.
func _tuft(p: Vector3, h: float, tint: Color) -> void:
	for i in range(7):
		var root := p + Vector3(_rand(-0.3, 0.3), 0, _rand(-0.3, 0.3)) * h
		var width := Vector3(_rand(0.08, 0.17), 0, 0).rotated(V, _rand(0, TAU)) * h
		var tip := root + Vector3(_rand(-0.64, 0.92), _rand(0.6, 1.3), _rand(-0.8, 0.8)) * h
		var col := _tone(tint, _rand(0.79, 1.14))
		col.a = 0.0
		_face(root - width, root + width, tip, col)
		_colors[_colors.size() - 2] = Color(_tone(col, 1.24), clampf(h * 0.8, 0.18, 0.54))


func _meadow(rad: float, groups: int, start := 0.34) -> void:
	for i in range(groups):
		var a := _rand(0, TAU)
		var base := Vector3(cos(a), 0, sin(a)) * _rand(rad * start, rad)
		for j in range(_rng.randi_range(3, 8)):
			var col := Color("#8ab84b").lerp(Color("#419164"), _rand(0.0, 0.68))
			var point := base + Vector3(_rand(-0.75, 0.75), -0.018, _rand(-0.52, 0.52))
			if _is_clear(point):
				_tuft(point, _rand(0.17, 0.52), col)


func _gravel(p: Vector3, count: int, radius: float, size: float) -> void:
	for i in range(count):
		var spot := p + Vector3(_rand(-1, 1), 0, _rand(-1, 1)) * radius
		var s := size * _rand(0.23, 1.2)
		_rod(spot - V * s * 0.26, spot + V * s * _rand(0.13, 0.55),
			s * 0.88, s * 0.52, STONE.lerp(ASH, _rand(0, 1)), _rng.randi_range(4, 7), false, _rand(0, 1))


# Top-only collision skin: feet cross plank joints without snagging.
func _floor_strip(x: float, width: float, z0: float, z1: float, h0: float, h1: float) -> void:
	var a := Vector3(x - width * 0.5, h0, z0)
	var b := Vector3(x - width * 0.5, h1, z1)
	var c := Vector3(x + width * 0.5, h1, z1)
	var d := Vector3(x + width * 0.5, h0, z0)
	_hit(a, b, c)
	_hit(a, c, d)


func _marker(p: Vector3, height: float) -> void:
	_rod(p - V * 0.3, p + V * height, 0.122, 0.07, BARK, 8, true)
	_rod(p, p + V * 0.47, 0.19, 0.155, SLATE, 8)
	for y in [0.48, height - 1.0, height - 0.11]:
		_rod(p + V * y, p + V * (y + 0.085), 0.126, 0.119, BRASS, 8)
	var crown := p + V * height
	_rod(crown - V * 0.03, crown + V * 0.135, 0.078, 0.14, BRASS, 6)
	_rod(crown + V * 0.135, crown + V * 0.44, 0.14, 0.016, IVORY, 6)


func _lookout() -> void:
	# Leave the spawn coordinate and the entire centre launch lane unobstructed.
	for i in range(12):
		var z := 9.55 - 1.08 * i
		if absf(z) < 0.58:
			continue
		var skew := sin(z * 0.3) * maxf(z, 0.0) * 0.18
		for side: int in [-1, 1]:
			var width := _rand(0.65, 1.36)
			var pos := Vector3(skew + side * (0.06 + width * 0.5), -0.073, z + _rand(-0.07, 0.07))
			_slab(pos, Vector3(width, _rand(0.18, 0.23), _rand(0.78, 1.04)),
				_rand(-0.085, 0.085), STONE.lerp(PALE, _rand(0.28, 0.91)), 0.037, _rand(0.11, 0.28))
	for side: int in [-1, 1]:
		var x: float = 2.73 * side
		_slab(Vector3(x, 0.015, -6.4), Vector3(0.29, 0.24, 8.55), 0, BARK, 0.032, 0.07)
		var prev := Vector3.ZERO
		for j in range(4):
			var post := Vector3(x, 0.0, -2.45 - j * 2.65)
			var top := post + V * _rand(0.87, 1.13)
			_rod(post - V * 0.14, top, 0.16, 0.127, WOOD, 8, true)
			_rod(top - V * 0.072, top + V * 0.043, 0.143, 0.136, BRASS, 8)
			for k in range(3):
				var bind := top - V * (0.17 + k * 0.045)
				_rod(bind - V * 0.024, bind + V * 0.024, 0.144, 0.144, ROPE, 8)
			if j > 0:
				_cord(prev, top - V * 0.2, 0.27, 0.029, ROPE)
			prev = top - V * 0.2
	for i in range(22):
		var z := -2.33 - i * 0.385
		var col := WOOD.lerp(ROPE, _rand(0.17, 0.79))
		var board := Vector3(_rand(-0.045, 0.045), 0.047, z)
		_slab(board, Vector3(_rand(5.26, 5.51), 0.186, _rand(0.346, 0.37)),
			0, col, 0.018, 0.036)
		for x in [-2.38, 2.38]:
			_rod(Vector3(x, 0.137, z), Vector3(x, 0.149, z), 0.038, 0.032, SLATE, 6)
		for j in range(3):
			var stripe := board + Vector3(_rand(-2.2, 0.7), 0.095, _rand(-0.13, 0.13))
			_face(stripe, stripe + BACK * 0.022, stripe + Vector3(_rand(0.41, 1.8), 0, 0.011),
				_tone(col, _rand(0.73, 1.14)))
	_floor_strip(0, 5.4, -11.2, -10.55, -0.02, 0.14)
	_floor_strip(0, 5.4, -10.55, -2.19, 0.14, 0.14)
	_floor_strip(0, 5.4, -2.19, -1.50, 0.14, -0.02)
	_marker(Vector3(-3.17, 0, -8.97), 4.19)
	_marker(Vector3(3.21, 0, -8.13), 3.37)
	_gravel(Vector3(-3.95, 0, -8.9), 15, 1.14, 0.53)
	_gravel(Vector3(3.76, 0, -8.2), 14, 1.03, 0.37)
	for i in range(7):
		_gravel(Vector3(-2.27, 0, 9.0 - i * 1.57), 6, 0.52, 0.124)
	_flush(_look)
	_banner(Vector3(-3.17, 4.0, -8.97), 1.52, 0.72, CLOTH, -1)
	_banner(Vector3(3.21, 3.2, -8.13), 2.25, 0.68, Color("#bb593a"))
	_meadow(12.4, 60)
	for i in 156:
		var patch := Vector3(_rand(3.21, 12.21)*(-1 if i%2==0 else 1), -0.018, _rand(-10.68, 7.08))
		if patch.length_squared() < 155.0:
			_tuft(patch, _rand(0.21,0.57), Color("#73a440").lerp(Color("#afd566"),_rand(0.0,1.0)))
			if i%6==0:
				_flowers(patch, _rand(0.33,0.64), Color("#cbd6ff") if i%3==0 else IVORY)
	for s: int in [-1, 1]:
		for j in range(11):
			var patch := Vector3(s * _rand(3.43, 4.11), -0.02, -2.0 - j * 0.76)
			_tuft(patch, _rand(0.38,0.57), Color("#8ab84b"))
			if j % 3 == 0:
				_flowers(patch, 0.52, IVORY if s > 0 else Color("#d0d5ff"))
		_fern(Vector3(2.84 * s, 0, -1.54), 0.77)
	_flush(_silk)


# Annular masonry in the vertical XY plane, a single piece of an arch.
func _rad(c: Vector3, r: float, a: float, z := 0.0) -> Vector3:
	return c + Vector3(r * cos(a), r * sin(a), z)


func _wedge(c: Vector3, ri: float, ro: float, a: float, b: float, depth: float,
		col: Color, solid := false) -> void:
	var lo := PackedVector3Array()
	var hi := PackedVector3Array()
	for p in [_rad(c, ri, a), _rad(c, ro, a), _rad(c, ro, b), _rad(c, ri, b)]:
		lo.append(p + FORWARD * depth * 0.5)
		hi.append(p + BACK * depth * 0.5)
	_wall(lo, hi, _tone(col, 0.89), solid)
	_cap(hi, col, false, solid)
	_cap(lo, _tone(col, 0.98), true, solid)


func _pier(base: Vector3, height: float, radius: float, damaged := false) -> void:
	var h := height
	var r := radius
	var stone := BLUE.lerp(STONE, _rand(0, 0.65))
	_rod(base - V * 0.31, base + V * 0.38, r * 1.49, r * 1.4, SLATE, 8, true, PI * 0.125)
	_rod(base + V * 0.38, base + V * 0.69, r * 1.45, r * 1.28, ASH, 8, true, PI * 0.125)
	_rod(base + V * 0.69, base + V * h, r * 1.09, r * 0.85, stone, 8, true, PI * 0.125)
	if damaged:
		_rod(base + V * (h - 0.12), base + V * (h + 0.27) + Vector3(0.1, 0, 0.09),
			r * 0.78, r * 0.39, STONE, 6)
	else:
		_rod(base + V * (h - 0.65), base + V * (h - 0.43), r * 0.94, r * 1.28,
			PALE, 8, true, PI * 0.125)
		_rod(base + V * (h - 0.43), base + V * h, r * 1.28, r * 1.28, BLUE, 8, true, PI * 0.125)
		_rod(base + V * (h - 0.13), base + V * h, r * 1.31, r * 1.32,
			BRASS, 8, false, PI * 0.125)
		for s: int in [-1, 1]:
			var foot := base + V * 0.71 + BACK * (s * r)
			var tip := base + V * (h - 0.53) + BACK * (s * r * 0.792)
			_rod(foot, tip, r * 0.12, r * 0.09, ASH, 5)
			_rod(foot + BACK * (s * r * 0.105), tip + BACK * (s * r * 0.084), r * 0.027, r * 0.02, BRASS, 4)


func _terraces() -> void:
	# Two surviving spans. A scalloped flight of steps is crossed by a
	# single continuous collision ramp. The outer wall is broken through.
	_slab(Vector3(0, 0.54, -9.05), Vector3(24.2, 1.38, 6.46), 0, BLUE, 0.15, 0.6, true)
	for i in range(7):
		var z := -5.60 + i * 0.625
		var width := 10.37 + i * 0.93
		var y := 1.228 - i * 0.175
		for j in range(5):
			var p := Vector3((j - 2) * width * 0.2, y * 0.5 - 0.04, z)
			_slab(p, Vector3(width * 0.199, y + 0.08, 0.614), 0,
				ASH.lerp(STONE, _rand(0.0, 0.87)), 0.035, 0.096)
	var top_left := Vector3(-5.27, 1.245, -5.97)
	var bottom_left := Vector3(-8.04, -0.015, -1.32)
	var top_right := Vector3(5.27, 1.245, -5.97)
	var bottom_right := Vector3(8.04, -0.015, -1.32)
	_hit(top_left, bottom_left, bottom_right)
	_hit(top_left, bottom_right, top_right)
	for s: int in [-1, 1]:
		for i in range(6):
			var p := Vector3(s * (5.95 + i * 1.31), 0.14, -5.36 + i * 0.24)
			var y := _rand(0.49, 1.64)
			_slab(p, Vector3(1.38, y, 1.15), -0.15 * s, BLUE.lerp(ASH, _rand(0, 1)), 0.09, 0.16, true)
	for i in range(4):
		var stem := Vector3(-9.0 + 6.0 * i, 1.22, -9.6)
		_pier(stem, 5.2 if i < 3 else 2.85, 0.71, i == 3)
	for j in range(3):
		var c := Vector3(-6 + j * 6, 6.4, -9.6)
		for i in range(17):
			if j == 2 and i < 12:
				continue
			var a := PI * float(i) / 17.0
			var b := a + PI / 17.0
			var out := _rand(3.43, 3.52)
			if i == 8:
				out = 3.74
			_wedge(c, 2.51, out, a, b, 1.22, _tone(STONE, _rand(0.89, 1.12)), true)
			_wedge(c, 2.68, out - 0.16, a + 0.004, b - 0.004, 1.31,
				PALE if i == 8 else ASH)
			_wedge(c, 2.55, 2.64, a, b, 1.29, BRASS)
	for s: int in [-1, 1]:
		for i in range(3):
			var p := Vector3(s * (10.02 + i * 0.7), 0, 0.33 + i * 4.7)
			_pier(p, _rand(1.43, 4.13), 0.85, true)
			_gravel(p, 14, 1.83, 0.56)
		for i in range(9):
			var p := Vector3((6.01 + i * 0.13) * s, -0.11, 0.51 + i * 1.49)
			if _rand(0, 1) < 0.18:
				continue
			_slab(p, Vector3(1.8, _rand(0.24, 0.34), 1.38), _rand(-0.15, 0.12), ASH)
	# The missing voussoirs lie in the grass below the shattered bay.
	for j in 8:
		var a:=.46+j*.302
		var point:=Vector3(10.2+sin(a)*4.7,.04,-10.4-4.3*cos(a))
		_slab(point,Vector3(_rand(.91,1.22),_rand(.52,1.14),1.27),-a,STONE,.112,.22,true)
		_gravel(point,8,1.16,.33)
	_marker(Vector3(-10.56, 1.2, -7.76), 3.8)
	_flush(_look)
	_banner(Vector3(-10.56, 4.79, -7.76), 2.69, 0.85, CLOTH, -1)
	_meadow(21.3, 73, 0.31)
	for s: int in [-1, 1]:
		for j in range(7):
			_fern(Vector3(s * _rand(8.91, 9.72), -0.03, -2.0 + j * 1.69), _rand(0.51, 1.09))
	_ivy(Vector3(-9.0, 6.43, -8.73), 1.23, 2.63)
	_ivy(Vector3(3.0, 6.43, -8.73), 1.31, 1.84)
	_flush(_silk)


# Reuse the same layered species as the eastern valley at the hand-authored
# landmark positions. Near and distant models share their exact branch axes.
func _site_tree(base:Vector3,h:float,yaw:float,kind:int) -> void:
	if not _trees.has(kind):
		_trees[kind] = BOTANY.new().tree(kind)
	var scale_y := h/15.57
	var scale_x := h/15.67 if kind==1 else h/14.24
	var pose := Transform3D(Basis(V,yaw).scaled(Vector3(scale_x,scale_y,scale_x)),base)
	for i in 2:
		var obj := MeshInstance3D.new()
		obj.name = ("Boughs_%d" if i==0 else "Bracts_%d")%_site.get_child_count()
		obj.mesh = _trees[kind][i]
		obj.transform = pose
		if i==1:
			obj.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			obj.visibility_range_end = 210.0
		_site.add_child(obj)
	var points := [Vector3(0,-0.67,0),Vector3(0.18,4.36,-0.17),Vector3(-0.41,7.27,0.49),Vector3(0.85,10.18,0.07)]
	var radius := 0.615 if kind==1 else 0.367
	var factors := [1.0,0.78,0.54,0.36]
	for k in 3:
		for i in 7:
			var d := Vector3.RIGHT.rotated(V,TAU*i/7.0)
			var e := Vector3.RIGHT.rotated(V,TAU*(i+1)/7.0)
			var a:Vector3 = pose*(points[k]+d*radius*factors[k])
			var b:Vector3 = pose*(points[k]+e*radius*factors[k])
			var c:Vector3 = pose*(points[k+1]+e*radius*factors[k+1])
			var top:Vector3 = pose*(points[k+1]+d*radius*factors[k+1])
			_hit(a,b,c)
			_hit(a,c,top)
			if k==2:
				_hit(pose*points[k+1],top,c)


func _wind_tree(base:Vector3,h:float,yaw:float) -> void:
	_site_tree(base,h,yaw,1)


func _small_tree(base:Vector3,h:float,yaw:float) -> void:
	_site_tree(base,h,yaw,2)


func _grove() -> void:
	# A hollow shelter underneath an old, wind-shaped tree. The hanging brass
	# chimes and split lintel point toward the summit, not toward the player.
	_wind_tree(Vector3(-4.3, 0, -3.1), 12.21, 0.29)
	_wind_tree(Vector3(6.83, 0, -7.23), 7.61, -0.59)
	_wind_tree(Vector3(-8.33, 0, -6.93), 6.5, 1.6)
	for i in range(10):
		var a := 0.92 + i * 0.48
		var at := Vector3(sin(a), 0, cos(a)) * _rand(11.25, 13.02)
		if absf(at.x) > 2.71:
			_small_tree(at, _rand(6.7, 11.39), a)
	var centre := Vector3(0, 0, -3.9)
	for s: int in [-1, 1]:
		var post := centre + Vector3(2.23 * s, 0, 0)
		_pier(post, 3.76, 0.52)
		_gravel(post, 11, 1.17, 0.47)
		_slab(post + V * 3.86, Vector3(1.5, 0.31, 1.42), 0, PALE, 0.065, 0.12, true)
		for j in range(4):
			var ends := post + Vector3(s * (0.53 + 0.21 * j), 4.05 + j * 0.175, 0)
			_slab(ends, Vector3(1.01, 0.21, 1.14), 0, BLUE if j < 3 else BRASS)
	_slab(centre + V * 4.11, Vector3(5.96, 0.37, 1.37), 0, CLOTH, 0.069, 0.24, true)
	_slab(centre + V * 4.34, Vector3(5.21, 0.138, 1.51), 0, BRASS, 0.045, 0.16, true)
	for i in range(7):
		var hanging := centre + Vector3((i - 3) * 0.425, 3.951, 0)
		var end := hanging - V * (0.27 + 0.114 * absi(i - 3))
		_rod(hanging, end, 0.019, 0.019, BARK, 5)
		_rod(end, end - V * 0.26, 0.082, 0.142, BRASS, 7)
		_rod(end - V * 0.26, end - V * 0.34, 0.148, 0.17, IVORY, 7)
	for i in range(17):
		var a := 0.47 + i * (TAU - 0.94) / 16.0
		var pos := Vector3(6.24 * sin(a), -0.07, 6.31 * cos(a))
		_slab(pos, Vector3(1.51, _rand(0.25, 0.38), 1.27), a, STONE.lerp(PALE, _rand(0, 1)))
	_flush(_look)
	for s: int in [-1, 1]:
		_rod(centre + Vector3(2.23 * s, 1.89, 0.5), centre + Vector3(2.23 * s, 2.34, 0.5),
			0.059, 0.064, AQUA, 5)
	_flush(_lit)
	_meadow(13.71, 66)
	for i in range(19):
		var at := Vector3.RIGHT.rotated(V, i * 0.675) * _rand(7.43, 9.86)
		_fern(at, _rand(0.71, 1.69))
		_flowers(at, 0.54, Color("#8dcad8") if i % 2 == 0 else IVORY)
	for s: int in [-1, 1]:
		_fern(Vector3(s * 2.98, 0, -2.87), 1.12)
		_fern(Vector3(s * 1.92, 0, -2.87), 0.82)
		_ivy(Vector3(s * 2.52, 4.38, -3.13), 1.05, 2.1 if s < 0 else 1.26)
	_flush(_silk)
	_fireflies()


func _observatory() -> void:
	# Two feet on the shoulder of the hill carry a fractured meridian.
	# In world coordinates its axis points towards the launch ledge and
	# the inscribed 16 m-radius flight corridor is intentionally empty.
	var c := Vector3(0, 27, 0)
	for s: int in [-1, 1]:
		var base := Vector3(s * 14.25, 0, 0)
		_slab(base + V * 0.51, Vector3(9.56, 1.53, 10.1), 0, SLATE, 0.21, 1.51, true)
		_slab(base + V * 1.55, Vector3(8.88, 0.71, 9.16), 0, STONE, 0.115, 1.02, true)
		_slab(base + V * 2.24, Vector3(7.23, 0.98, 7.64), 0, BLUE, 0.14, 0.94, true)
		for j in range(3):
			var x := 11.83 + j * 2.39
			var h := 27.1 - sqrt(21.3 * 21.3 - x * x)
			var p := Vector3(x * s, 2.65, 0)
			_slab(p + V * ((h - 2.65) * 0.5), Vector3(2.35, h - 2.65, 4.86 - 0.15 * j),
				0, _tone(STONE, 0.87 + j * 0.09), 0.13, 0.39, true)
			for side: int in [-1, 1]:
				var foot := p + BACK * (2.43 - j * 0.075) * side
				var head := foot + V * (h - 3.32)
				_rod(foot, head, 0.214, 0.162, BLUE, 6)
				_rod(foot + BACK * (side * 0.17), head + BACK * (side * 0.15),
					0.054, 0.033, BRASS, 6)
		for j in range(2):
			var p := Vector3(s * (19.8 + j * 3.67), 0, 1.3 + j * 0.66)
			_pier(p, 4.1 + 3.2 * (1 - j), 1.83, true)
			_gravel(p, 18, 3.5, 1.21)
		for j in range(11):
			var a := 0.22 + 0.211 * j
			var r := _rand(23.3, 24.7)
			var p := Vector3(s * r * sin(a), -0.084, cos(a) * r)
			if j % 3 == 0:
				_pier(p, _rand(1.7, 4.7), 0.83, true)
			else:
				_slab(p, Vector3(3.88, 0.43, 1.83), s * a, STONE, 0.12, 0.27)
			_gravel(p, 11, 1.76, 0.61)
	# Segments follow the same radial divisions on both sides. The keystones
	# occur on seven bearings like the seven brass tubes at the grove.
	var delta := TAU / 84.0
	for i in range(84):
		if i >= 6 and i < 17:
			continue
		var a := i * delta
		var b := a + delta
		var outer := 23.1 + _rand(-0.15, 0.16)
		var inner := 20.0 + _rand(-0.08, 0.08)
		var stone := STONE.lerp(ASH, _rand(0, 0.86))
		_wedge(c, inner, outer, a, b, 3.26, _tone(BLUE, _rand(0.94, 1.07)), true)
		_wedge(c, inner + 0.35, outer - 0.23, a + 0.0014, b - 0.0014, 3.53, stone)
		_wedge(c, 20.04, 20.21, a, b, 3.56, BRASS)
		if i % 4 != 0:
			_wedge(c, 21.41, 21.61, a + 0.001, b - 0.001, 3.69, PALE)
		if i % 12 == 0:
			_wedge(c, 19.45, 24.03, a, b, 3.79, SLATE, true)
			_wedge(c, 19.86, 23.71, a + 0.007, b - 0.007, 3.98, PALE)
			_wedge(c, 20.98, 23.96, a + 0.0284, b - 0.0284, 4.02, BRASS)
		elif i % 4 == 0:
			_wedge(c, 21.2, 22.88, a + 0.02, b - 0.02, 3.67, BLUE)
		if (i >= 20 and i < 48) or i >= 74 or i <= 3:
			_wedge(c, 24.27, 24.72, a, b, 0.79, ASH, true)
			_wedge(c, 24.28, 24.39, a, b, 0.93, BRASS)
			if i % 4 == 0:
				_rod(_rad(c, 22.75, a), _rad(c, 24.51, a), 0.31, 0.2, BLUE, 7, true)
	var beacon := _rad(c, 21.56, 6.0 * delta)
	_rod(beacon - V * 1.32, beacon + V * 0.52, 1.56, 1.11, SLATE, 8, true)
	_rod(beacon + V * 0.5, beacon + V * 0.9, 1.11, 1.52, BRASS, 8, true)
	for i in range(6):
		var out := Vector3(cos(i * TAU / 6), 0, sin(i * TAU / 6))
		_rod(beacon + out * 1.26 + V * 0.68, beacon + out * 1.46 + V * 2.54,
			0.26, 0.021, ASH, 5)
	for i in range(18):
		var a := TAU * float(i) / 18.0
		_slab(Vector3(sin(a) * 6.1, -0.115, cos(a) * 6.1),
			Vector3(1.89, 0.35, 1.27), a, STONE, 0.062, 0.18)
	_slab(Vector3(0, -0.069, 0), Vector3(4.5, 0.3, 4.5), PI * 0.25, ASH, 0.08, 1.29)
	for i in range(7):
		var d := Vector3(0, 0, 1).rotated(V, TAU * float(i) / 7.0)
		_rod(d * 0.37 + V * 0.075, d * 1.96 + V * 0.075, 0.109, 0.024, BRASS, 5)
	_flush(_look)
	for i in range(84):
		if i >= 6 and i < 17:
			continue
		var a := delta * i
		_wedge(c, 19.83, 20.01, a, a + delta, 2.05, AQUA)
		if i % 12 == 0:
			_wedge(c, 20.12, 20.79, a + 0.021, a + delta - 0.021, 4.11, AQUA)
	_rod(beacon + V * 0.88, beacon + V * 1.82, 0.63, 1.07, AQUA, 8)
	_rod(beacon + V * 1.82, beacon + V * 3.51, 1.07, 0.01, AQUA, 8)
	_flush(_lit)
	_meadow(29.65, 131, 0.17)
	_flush(_silk)
	var shaft := MeshInstance3D.new()
	shaft.name = "Skyline"
	var shaft_mesh := CylinderMesh.new()
	shaft_mesh.rings = 1
	shaft_mesh.radial_segments = 96
	shaft_mesh.top_radius = 7.1
	shaft_mesh.bottom_radius = 6.75
	shaft_mesh.height = 132.0
	shaft_mesh.cap_top = false
	shaft_mesh.cap_bottom = false
	shaft.mesh = shaft_mesh
	shaft.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shaft.material_override = _beam
	shaft.position = beacon + V * 67.55
	_site.add_child(shaft)


func _camp() -> void:
	# The high signal sail is visible from both valleys. Leave the low
	# east-west approach above the bridle path unobstructed.
	var rig:=[Vector3(-6.5,4.7,-5.),Vector3(-1.,10.4,-7.3),Vector3(6.7,5.9,-4.8)]
	for point:Vector3 in rig:
		var foot:=Vector3(point.x,0,point.z)
		_marker(foot,point.y+.23)
		_rod(foot-V*.18,foot+V*.53,.48,.31,BLUE,8,true)
		_cord(point-V*.32,foot+Vector3(.1,0.,-2.51),.21,.028,ROPE)
	for j in 2:
		_cord(rig[j],rig[j+1],.46,.046,ROPE)
	var origin := Vector3(-4.3, 0, 0.2)
	for s: int in [-1, 1]:
		var p := origin + Vector3(0, 0, s * 1.88)
		# Triangulated gable instead of a centre post in the doorway.
		_rod(p + Vector3(-0.88, 2.37, 0), p + Vector3(0.88, 2.37, 0), 0.076, 0.076, BARK, 7, true)
		_rod(p + V * 2.34, p + V * 3.26, 0.092, 0.086, BARK, 7, true)
		for side: int in [-1, 1]:
			var edge := p + Vector3(side * 1.93, 1.52, 0)
			_rod(p + V * 3.02, edge, 0.082, 0.072, WOOD, 6, true)
			_rod(edge - V * 1.7, edge + V * 0.08, 0.089, 0.074, WOOD, 6, true)
			_cord(edge, edge + Vector3(side * 1.8, -1.49, s * 0.66), 0.046, 0.021, ROPE)
			_rod(edge + Vector3(side * 1.8, -1.66, s * 0.66),
				edge + Vector3(side * 1.8, -1.18, s * 0.66), 0.053, 0.064, WOOD, 6)
	_rod(origin + Vector3(0, 3.02, -2.37), origin + Vector3(0, 3.02, 2.37), 0.081, 0.074, WOOD, 8, true)
	for side: int in [-1, 1]:
		for i in range(10):
			var z := -2.13 + i * 0.426
			var a := origin + Vector3(0, 3.07, z)
			var b := origin + Vector3(side * 2.08, 1.5, z)
			var col := _tone(CLOTH, _rand(0.94, 1.075))
			if i == 0 or i == 9:
				col = ROPE
			var off := BACK * 0.426
			_quad(a, b, b + off, a + off, col, true)
			_quad(a + off, b + off, b, a, _tone(col, 0.81))
			_face(b, b + off, b + off * 0.5 - V * 0.24, IVORY if i % 3 == 0 else CLOTH)
	for i in range(3):
		var stump := Vector3(1.8 + cos(i * PI * 0.47) * 1.01, 0.0, 1.31 + sin(i * PI * 0.47) * 1.7)
		_rod(stump - V * 0.14, stump + V * 0.55, 0.384, 0.336, BARK, 8, true)
		_rod(stump + V * 0.54, stump + V * 0.58, 0.31, 0.32, ROPE, 8)
	var hearth := Vector3(1.65, 0, 0.85)
	_rod(hearth - V * 0.14, hearth + V * 0.072, 0.83, 0.83, SLATE, 13)
	for i in range(13):
		var a := TAU * float(i) / 13.0
		var rock := hearth + Vector3(sin(a), 0.051, cos(a)) * 0.86
		_slab(rock, Vector3(0.39, _rand(0.22, 0.43), 0.46), a, STONE, 0.083, 0.13)
	for i in range(4):
		var dir := Vector3(0.54, 0, 0).rotated(V, i * 1.34)
		_rod(hearth + dir + V * 0.15, hearth - dir + V * 0.31, 0.088, 0.067, BARK, 7)
	_marker(Vector3(-2.01, 0, -2.33), 3.55)
	_gravel(Vector3(4, 0, -4), 16, 2.38, 0.51)
	_flush(_look)
	for j in 2:
		var last_top:Vector3=rig[j]
		var last_edge:=last_top
		for i in range(1,17):
			var u:=float(i)/16.
			var ease:=4.*u*(1.-u)
			var top:Vector3=rig[j].lerp(rig[j+1],u)-V*.46*ease
			var edge:=top+Vector3(0.,-1.74,2.52)*ease
			var dye:=CLOTH if j==0 else Color("#bc5731")
			if i in [3,4,12,14]:
				dye=IVORY
			# The fixed hem and moving leech have separate bend weights.
			var first:=_points.size()
			_quad(last_top,last_edge,edge,top,dye)
			for k in range(first,_points.size()):
				_colors[k].a=.91*clampf((_points[k].z-lerpf(-7.3,-4.8,absf((_points[k].x+1.)/(7.7 if j==1 else 5.5))))/2.52,0.,1.)
			last_top=top
			last_edge=edge
	_banner(rig[1],3.1,.83,Color("#d35a2a"))
	_banner(Vector3(-2.01, 3.41, -2.33), 1.76, 0.62, Color("#bd5734"))
	_meadow(10.49, 39)
	_flush(_silk)

func _is_clear(p: Vector3) -> bool:
	# Leave the boardwalk, stepped landing, mosaic and shelter floor clear.
	var x := absf(p.x)
	match str(_site.name):
		"lookout":
			return (x > 3.27 or p.z > -1.7 or p.z < -11.12) and (p.z < -1.7 or absf(p.x - 0.08 * p.z) > 2.1)
		"terraces":
			return not (x < 13.0 and p.z < -1.1 and p.z > -12.7) and not (x > 5.0 and x < 8.7 and p.z < 13.5 and p.z > -2.0)
		"grove":
			return absf(p.length() - 6.27) > 1.09
		"observatory":
			return absf(p.length() - 6.1) > 1.21 and absf(p.length() - 24.0) > 1.6 and not (x > 9.0 and x < 19.6 and absf(p.z) < 5.8)
		"camp":
			return not (p.x > -6.75 and p.x < -1.9 and absf(p.z) < 2.67) and p.distance_to(Vector3(1.65, 0.0, 0.85)) > 1.49
	return true


# Curved fronds with paired leaves, shaded lighter towards the growing tip.
func _fern(base: Vector3, size: float) -> void:
	var start := _points.size()
	for i in range(6):
		var dir := Vector3.RIGHT.rotated(V, i * 1.047 + _rand(-0.24,0.24))
		var scale_f := size * _rand(0.7,1.08)
		var prev := base
		for j in range(1, 6):
			var t := j * 0.2
			var axis := dir * t + V * (1.87 * t - 1.42 * t * t)
			var pos := base + axis * scale_f
			var tint := Color("#29855d").lerp(Color("#9bcf54"), t * t)
			var width := V.cross(dir) * scale_f
			_face(prev - width * 0.024, prev + width * 0.024, pos + dir * 0.041, tint)
			for s: int in [-1, 1]:
				var foot := prev.lerp(pos, 0.39)
				var out := width * (s * (0.205 - 0.13 * t))
				var end := foot + out + dir * scale_f * 0.16 + V * (0.083 * size)
				var fold := foot.lerp(end, 0.52) + V * 0.03
				_face(prev, fold, end, tint)
				_face(foot.lerp(pos,0.91), end, fold, _tone(tint, 1.19))
			prev = pos
	_weight_greenery(start, base.y, 0.79 * size)


func _flowers(base: Vector3, size: float, color: Color) -> void:
	var start := _points.size()
	for i in range(6):
		var p := base + Vector3(_rand(-0.37, 0.37), -0.024, _rand(-0.4, 0.4))
		var top := p + Vector3(_rand(-0.14, 0.14), size * _rand(0.7,1.3), _rand(-0.12, 0.12))
		var tip := top + V * 0.03
		_face(p - Vector3.RIGHT * 0.011, p + Vector3.RIGHT * 0.011, tip, Color("#529843"))
		for j in range(5):
			var dir := Vector3.RIGHT.rotated(V, j * TAU / 5.0)
			var outer := top + dir * 0.084 + V * _rand(0.04, 0.07)
			var edge := V.cross(dir) * 0.038
			_face(top, outer - edge, outer + edge, _tone(color, _rand(0.84, 1.14)))
	_weight_greenery(start, base.y, size)


func _ivy(p: Vector3, width: float, length: float) -> void:
	# Top sprouts spill down the front of a broken lintel.
	var start := _points.size()
	for j in range(7):
		var point := p + Vector3(_rand(-0.5, 0.5) * width, _rand(-0.04, 0.022), _rand(0,0.022))
		_face(point - Vector3.RIGHT * 0.048, point + Vector3.RIGHT * 0.048, p + FORWARD * 0.42, Color("#476d42"))
		var span := length * _rand(0.38,1.0)
		for k in range(7):
			var prev := point
			point += Vector3(_rand(-0.06,0.06), -span/7.0, 0.005)
			var tint := Color("#385e45").lerp(Color("#81ae4c"), _rand(0.1,0.97))
			var dx := Vector3.RIGHT * width * 0.021
			_face(prev, point - dx, point + dx, tint)
			var tip := prev + Vector3((-1 if k % 2 == 0 else 1) * width * 0.086, -0.17, 0.071)
			_quad(prev, tip + V * 0.089, tip, point, tint)
	_weight_greenery(start, p.y, -length)


func _weight_greenery(start: int, y: float, length: float) -> void:
	for i in range(start, _points.size()):
		_colors[i].a = 0.48 * clampf((_points[i].y - y) / length, 0.0, 1.0)


func _fireflies() -> void:
	var mist := ShaderMaterial.new()
	mist.shader = MOTES
	for i in range(74):
		var a := _rand(0,TAU)
		var p := Vector3.RIGHT.rotated(V, a) * _rand(1.24, 7.44)
		p.y = _rand(0.62, 3.22)
		var size := _rand(0.012,0.037)
		var hue := Color("#66ffff").lerp(Color("#f7ec88"), _rand(0,1.0))
		hue.a = _rand(0.01,1.0)
		for k in range(4):
			var v0 := p + Vector3.RIGHT.rotated(V, k * TAU / 4.0) * size
			var v1 := p + Vector3.RIGHT.rotated(V, (k + 1) * TAU / 4.0) * size
			_face(p + V * size * 1.34, v0, v1, hue)
			_face(p - V * size * 1.34, v1, v0, hue)
	_flush(mist)


func _redheart() -> void:
	var plant := BOTANY.new()
	var elder := plant.elder()
	var trunk := Vector3(0,0,-7)
	for i in 2:
		var tree := MeshInstance3D.new()
		tree.name = "EmberMaple" if i==0 else "Cascades"
		tree.mesh = elder[i]
		tree.position = trunk
		tree.extra_cull_margin = 0.48
		_site.add_child(tree)
	# Keep the ancient, twisting trunk solid. Foliage and fine roots deform
	# around a traveller and never become a low invisible wall.
	var axis := [trunk-V*0.48,trunk+Vector3(-0.54,5.08,-0.41),trunk+Vector3(1.11,9.13,-0.86),
		trunk+Vector3(-0.25,15.62,0.84),trunk+Vector3(1.64,22.07,-0.38),trunk+Vector3(0.64,27.18,-1.7)]
	var radii := [2.78,1.96,1.84,1.48,0.82,0.25]
	for i in 5:
		var p: Vector3 = axis[i]
		var q: Vector3 = axis[i+1]
		for j in 12:
			var d := Vector3.RIGHT.rotated(V,TAU*j/12.0)
			var e := Vector3.RIGHT.rotated(V,TAU*(j+1)/12.0)
			_hit(p+d*radii[i],p+e*radii[i],q+e*radii[i+1])
			_hit(p+d*radii[i],q+e*radii[i+1],q+d*radii[i+1])
	var fallen := [Color("#b3312c"),Color("#e16027"),Color("#cc8031")]
	for i in 540:
		var a := _rand(0,TAU)
		var dist := _rand(2.84,12.8)
		var p := trunk+Vector3(cos(a),0,sin(a))*dist
		p.y = _rand(0.017,0.038)
		var along := Vector3.RIGHT.rotated(V,_rand(0,TAU))*_rand(0.12,0.32)
		var side := along.cross(V)*0.31
		var tint: Color = fallen[i%3]
		_face(p,p+along*0.44+side,p+along,tint)
		_face(p,p+along,p+along*0.44-side,_tone(tint,0.83))
	for i in 13:
		var a := TAU*float(i)/13.0
		if i<2 or i>10:
			continue
		var p := Vector3(sin(a),0,cos(a))*_rand(14.1,18.3)
		_gravel(p,11,1.35,_rand(0.67,1.35))
	_flush(_look)
	for i in 104:
		var a := _rand(0,TAU)
		var point := Vector3(sin(a),-0.021,cos(a))*_rand(9.8,20.33)
		if absf(point.x)<4.0 and point.z>0:
			continue
		_fern(point,_rand(0.52,1.54))
		if i%3==0:
			_flowers(point,_rand(0.33,0.72),Color("#f9d675"))
	_meadow(20.1,119,0.19)
	for i in range(93):
		var point := trunk+Vector3.RIGHT.rotated(V,_rand(0,TAU))*_rand(2.9,8.9)
		_tuft(point-V*0.021,_rand(0.21,0.54),Color("#64923d"))
		if i%4==0:
			_fern(point-V*0.023,_rand(0.62,1.08))
	_flush(_silk)
	_fireflies()


func _lantern(p: Vector3) -> void:
	# Hand-forged cage, open ribs, and a pointed canopy.
	_rod(p-V*0.43,p-V*0.28,0.19,0.31,BRASS,8)
	_rod(p+V*0.28,p+V*0.62,0.38,0.08,BLUE,8)
	_rod(p+V*0.58,p+V*0.72,0.09,0.047,BRASS,8)
	for i in 6:
		var v := Vector3.RIGHT.rotated(V,TAU*i/6.0)*0.259
		_rod(p+v-V*0.32,p+v+V*0.32,0.031,0.027,SLATE,4)


func _whisper() -> void:
	# Shelter posts are arranged across the bank, leaving an uninterrupted
	# east-west axis toward the water and the continuation of the foot trail.
	for s: int in [-1,1]:
		var post := Vector3(3.83,0,s*2.88)
		_rod(post-V*0.32,post+V*3.92,0.255,0.16,WOOD,9,true)
		_rod(post-V*0.21,post+V*0.61,0.44,0.33,BLUE,9,true)
		for j in 5:
			var y := 2.84+j*0.076
			_rod(post+V*y,post+V*(y+0.073),0.195,0.198,BRASS if j==2 else ROPE,9)
		var beam := post + Vector3(0,3.54,-1.16*s)
		_rod(post+V*2.38,beam,0.135,0.12,WOOD,7,true)
		_gravel(post,19,1.56,0.75)
		_slab(Vector3(5.2,0.09,4.27*s),Vector3(3.86,0.54,1.19),0,BLUE,0.11,0.23,true)
		_slab(Vector3(5.2,0.42,4.27*s),Vector3(3.96,0.18,1.29),0,ASH,0.075,0.21,true)
	_rod(Vector3(3.83,3.56,-3.96),Vector3(3.83,3.56,3.96),0.19,0.22,WOOD,8,true)
	for j in 5:
		var x := 3.17+j*0.33
		_slab(Vector3(x,3.87-absf(3.83-x)*0.39,0),Vector3(0.42,0.17,8.48),0,WOOD.lerp(BARK,j*0.08),0.031,0.083,true)
	var lamp := Vector3(3.8,2.45,-1.6)
	_lantern(lamp)
	_rod(lamp+V*0.66,lamp+V*1.21,0.034,0.041,BRASS,6)
	_cord(Vector3(3.83,3.42,-2.88),Vector3(3.83,3.42,2.88),0.47,0.029,ROPE)
	for i in range(-2,3):
		var p := Vector3(3.83,2.97+i*i*0.058,i*0.89)
		_rod(p,p-V*0.22,0.057,0.122,BRASS,7)
	for s: int in [-1,1]:
		_small_tree(Vector3(-3.2,0.0,s*8.46),8.56,s*1.57)
		_wind_tree(Vector3(5.65,0,s*9.36),10.79,-s*0.18)
		for j in range(8):
			var p := Vector3(-7.03+j*2.33,-0.09,s*_rand(2.01,2.63))
			_slab(p,Vector3(_rand(1.36,2.13),0.25,_rand(0.72,1.16)),_rand(-0.18,0.18),STONE.lerp(ASH,_rand(0,0.79)),0.06,0.21)
	_flush(_look)
	_rod(lamp-V*0.28,lamp+V*0.28,0.218,0.218,AQUA,8)
	_flush(_lit)
	_meadow(14.5,89,0.59)
	for i in 87:
		var p := Vector3(_rand(-10.72,10.19),-0.023,_rand(3.67,10.57)*(-1 if i%2==1 else 1))
		if p.x>2.7 and p.x<7.7 and absf(p.z)<5.22:
			continue
		_fern(p,_rand(0.41,1.22))
		if i%3==0:
			_flowers(p,0.52,Color("#8bdad4"))
	_flush(_silk)
	_fireflies()


func _bluff() -> void:
	# An old surveyor's vane, east of the landing pad. A seven-armed shadow
	# compass is broken on the seaward side.
	var pole := Vector3(7.7,0,-5.3)
	for j in 3:
		var h := 0.28+j*0.46
		_rod(pole+V*(h-0.43),pole+V*(h+0.16),2.31-0.42*j,2.08-0.41*j,
			BLUE if j!=1 else ASH,10,true)
	_rod(pole+V*1.09,pole+V*7.31,0.28,0.113,BARK,9,true)
	for j in 7:
		var direction := Vector3.RIGHT.rotated(V,TAU*j/7.0)
		var pos := pole+direction*3.04
		_rod(pos-V*0.14,pos+V*_rand(0.19,0.69),0.44,0.36,STONE,7,true)
		_rod(pole+V*(1.46+j*0.84),pole+V*(1.54+j*0.84),0.336-j*0.026,0.343-j*0.026,BRASS,8)
	var tip := pole+V*7.19
	_rod(tip-Vector3.RIGHT*2.31,tip+Vector3.RIGHT*2.17,0.078,0.044,BRASS,6)
	_rod(tip,tip+V*0.92,0.146,0.005,IVORY,7)
	for s: int in [-1,1]:
		var p := tip+Vector3.RIGHT*1.72*s
		_rod(p-V*0.39,p+V*0.38,0.087,0.051,BRASS,5)
		_gravel(pole+Vector3(1.84*s,0,1.59),13,1.32,0.59)
	for j in 7:
		var yaw := TAU*j/7.0
		var direction := Vector3.FORWARD.rotated(V,yaw)
		_slab(direction*6.4-V*0.088,Vector3(0.82,0.26,2.83),yaw,ASH,0.075,0.24)
		_rod(direction*5.73+V*0.031,direction*7.28+V*0.031,0.072,0.028,BRASS,5)
	_flush(_look)
	_banner(tip+Vector3(-1.72,0.34,0),2.4,0.61,CLOTH,-1)
	_banner(tip+Vector3(1.72,0.34,0),1.53,0.51,Color("#c46a2d"))
	_meadow(18.9,113,0.45)
	_flush(_silk)
