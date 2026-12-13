extends MeshInstance3D
## A wind-pruned juniper on dry ground, in metres relative to the talons.
## One opaque, vertex-painted surface; no billboards or per-frame updates.

const WOOD := Color("#604334")
const HEART := Color("#c59263")
const LICHEN := Color("#a3ae75")
const NEEDLE := Color("#437863")
const TIP := Color("#b1c56c")
const BERRY := Color("#536887")

var _mesh := SurfaceTool.new()
var _rng := RandomNumberGenerator.new()

func build(at: Vector3, heading: float) -> void:
	top_level = true
	global_transform = Transform3D(Basis(Vector3.UP, heading + PI), at)
	_rng.seed = 1119
	_mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	# The tips extend to z = −27 and +66 mm. Leave the talons room to
	# curl over both sides of the 52 mm contact bough. Keep its barrel
	# regular: the top is at +1 mm, with no needles or moss underfoot.
	_bough([Vector3(-.25,-1.23,.17),Vector3(-.184,-.49,.121),Vector3(-.164,-.29,.108),Vector3(-.142,-.167,.073),Vector3(-.129,-.115,.067),Vector3(-.121,-.078,.04),Vector3(-.108,-.023,.013)],[.131,.102,.079,.065,.060,.044,.032], WOOD)
	_bough([Vector3(-.143,-.035,.013),Vector3(-.095,-.025,.013),Vector3(.1,-.025,.013),Vector3(.16,-.026,.018),Vector3(.222,-.006,.049),Vector3(.236,.027,.063)],[.03,.026,.026,.021,.015,.011],WOOD.lightened(.06),true)
	_bough([Vector3(-.178,-.302,.098),Vector3(-.285,-.168,.068),Vector3(-.354,-.153,.038),Vector3(-.385,-.118,-.003)],[.051,.032,.019,.011],WOOD)
	_bough([Vector3(-.281,-.176,.068),Vector3(-.31,-.116,.124),Vector3(-.293,-.095,.157)],[.026,.015,.009],WOOD)
	_bough([Vector3(-.156,-.177,.092),Vector3(-.118,-.143,.151),Vector3(-.071,-.109,.168)],[.027,.017,.007],WOOD.darkened(.05))
	# New growth is pushed out from the forks, clear of the long tail
	# and the tips of the primaries at the bottom of the landing stroke.
	_spray(Vector3(.206,-.014,.042),Vector3(.091,.054,.084),Vector3(-.33,.84,-.13),7)
	_spray(Vector3(.251,.005,.084),Vector3(.031,.017,.067),Vector3.RIGHT,5)
	_spray(Vector3(-.303,-.11,.141),Vector3(-.082,.065,.09),Vector3.UP,6)
	_spray(Vector3(-.078,-.114,.166),Vector3(.063,.042,.068),Vector3.RIGHT,6)
	_spray(Vector3(-.091,-.123,.161),Vector3(-.046,.048,.037),Vector3.UP,5)
	_spray(Vector3(-.344,-.156,.04),Vector3(-.074,.042,.037),Vector3.UP,5)
	# A little blue fruit tucked inside the outermost spray.
	for point: Vector3 in [Vector3(.256,.009,.089),Vector3(.267,.014,.096),Vector3(.258,.014,.101)]:
		_berry(point, .007)
	_mesh.generate_normals()
	mesh = _mesh.commit()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = .92
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	material_override = mat
	_mesh = null

func _bough(line: Array, radii: Array, tint: Color, grip := false, n := 12) -> void:
	var cross_section := PackedVector3Array()
	var tones: Array[Color] = []
	for j in n:
		tones.append(tint.darkened(_rng.randf_range(.01, .23)) if j % 3 else tint.lightened(_rng.randf_range(.038,.14)))
	for i in line.size():
		var origin: Vector3 = line[i]
		var direction: Vector3 = (line[mini(i+1,line.size()-1)] - line[maxi(0,i-1)]).normalized()
		var u := Vector3.UP if grip else Vector3.RIGHT
		if absf(u.dot(direction)) > .985:
			u = Vector3.BACK
		u = (u - direction * direction.dot(u)).normalized()
		if grip and (i == 1 or i == 2):
			u = Vector3.UP
			direction = Vector3.RIGHT
		var v := direction.cross(u)
		var ring := PackedVector3Array()
		for j in n:
			var a := TAU*j/n
			var r: float = radii[i] * (1.0 if grip and i < 3 else _rng.randf_range(.88,1.08))
			ring.append(origin + (u*cos(a)+v*sin(a))*r)
		for j in n:
			var k := (j+1)%n
			if i:
				var active := n > 6 and not (grip and i == 2)
				var tint_a := tones[j].lerp(HEART, _rng.randf_range(.0,.13))
				if n > 6 and (i+j)%3 != 1:
					_rind(cross_section[j],ring[j],ring[k],tint_a)
				else:
					_tri(cross_section[j],ring[j],ring[k],tint_a)
				_tri(cross_section[j],ring[k],cross_section[k],tones[j])
				var moss := grip and i == 4 and j in [0,1,11]
				moss = moss or (line.size() > 6 and i in [3,4,5] and j in [7,8])
				if active and (moss or ((ring[j]-origin).y > -.01 and _rng.randf() < .22)):
					_patch(cross_section[j],ring[j],ring[k])
			if i == line.size()-1:
				if n > 6:
					var centre := origin + direction * .0012
					var a := origin.lerp(ring[j],.73)
					var b := origin.lerp(ring[k],.73)
					_tri(ring[j],a,ring[k],tones[j].lightened(.10))
					_tri(ring[k],a,b,tones[k].lightened(.14))
					_tri(a,centre,b,HEART.darkened(.21 if j%5==1 else .035))
				else:
					_tri(ring[j],origin,ring[k],tint)
		cross_section = ring

func _rind(a: Vector3, b: Vector3, c: Vector3, col: Color) -> void:
	# Two inset points split the bark into narrow, tapering brush strokes.
	# Every face shares its boundary vertices, so there are no overlay cards.
	var d := a.lerp(b, .32).lerp(c, .12)
	var e := a.lerp(b, .69).lerp(c, .28)
	var crease := col.darkened(_rng.randf_range(.24,.45))
	var mid := a.lerp(b, .64).lerp(c, .065)
	_tri(a,b,mid,col)
	_tri(a,mid,d,col.lightened(.057))
	_tri(d,mid,b,col.darkened(.13))
	_tri(d,b,e,crease)
	_tri(e,b,c,col.lightened(.045))
	_tri(e,c,d,col.lightened(.105))
	_tri(d,c,a,col.darkened(.065))

func _patch(a: Vector3, b: Vector3, c: Vector3) -> void:
	var normal := (c-a).cross(b-a).normalized()
	var along := (b-a).normalized()
	var right := normal.cross(along)
	var size := minf(.012, minf(a.distance_to(b), b.distance_to(c))*.45)
	var centre := a.lerp(b, .58).lerp(c, .3)
	for j in 3:
		var origin := centre + along * size * (j-1)*.92 + right * size * _rng.randf_range(-.36,.36)
		var colour := LICHEN.lerp(NEEDLE, _rng.randf_range(.05,.70))
		var radius := size * _rng.randf_range(.40,.98)
		var top := origin + normal * radius * .57
		var first := origin + along * radius - normal * radius*.12
		var last := first
		for k in range(1,7):
			var angle := k*TAU/6.0
			var point := origin + (along*cos(angle)+right*sin(angle))*radius*_rng.randf_range(.67,1.12) - normal * radius*.12
			if k == 6:
				point = first
			_tri(last,top,point,colour.lightened(.115 if k<3 else .01))
			last = point

func _spray(root: Vector3, reach: Vector3, flank: Vector3, pairs: int) -> void:
	var bow := Vector3.DOWN * .006
	var centre := root + reach*.5 + bow
	_bough([root,centre,root+reach],[.0042,.0027,.0011],NEEDLE.darkened(.28),false,5)
	var axis := reach.normalized()
	var side := (flank - axis*axis.dot(flank)).normalized()
	for i in pairs:
		var fraction := .07 + .86 * i / pairs
		var p := root.lerp(centre, fraction*2.0) if fraction < .5 else centre.lerp(root+reach, fraction*2.0-1.0)
		var spread := side.rotated(axis, .62*sin(i*1.76))
		var tone := NEEDLE.lerp(TIP, fraction*.79)
		for signum in [-1,1]:
			var direction: Vector3 = (axis*.65 + spread*signum*.74 + Vector3.UP*.13).normalized()
			var length := _rng.randf_range(.026,.046) * (1.0-fraction*.43)
			var width := direction.cross(axis.cross(spread)).normalized() * length*.245
			var tip := p + direction*length
			var ridge := p.lerp(tip,.42) + axis.cross(spread)*length*.095
			var left := p.lerp(tip,.36) - width
			var right := p.lerp(tip,.36) + width
			_tri(p,left,ridge,tone.darkened(.21))
			_tri(left,tip,ridge,tone)
			_tri(p,ridge,right,tone.darkened(.06))
			_tri(right,ridge,tip,tone.lightened(.10))

func _berry(point: Vector3, radius: float) -> void:
	for i in 6:
		var a := point + Vector3.RIGHT.rotated(Vector3.UP,i*TAU/6.0) * radius
		var b := point + Vector3.RIGHT.rotated(Vector3.UP,(i+1)*TAU/6.0) * radius
		_tri(a,b,point+Vector3.UP*radius,BERRY.lightened(.27 if i==1 else .045))
		_tri(b,a,point-Vector3.UP*radius,BERRY.darkened(.15))

func _tri(a: Vector3,b: Vector3,c: Vector3,col: Color) -> void:
	_mesh.set_color(col)
	_mesh.add_vertex(a)
	_mesh.add_vertex(b)
	_mesh.add_vertex(c)
