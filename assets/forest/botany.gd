extends RefCounted
## Reusable botanical meshes. Every tree is generated from a single skeleton.
## Its silhouette, trunk and scaffold limbs are permanent; all finer shoots,
## buttresses, bracts and leaf blades are an additive near-distance surface.
## Curved, world-oriented sprays follow each bough with individual leaves.

const CANOPY := preload("res://assets/forest/botanical.gdshader")
const UP := Vector3.UP
const BARK := 0.04
const TIMBER := 0.13
const ROCK := 0.21
const CROWN := 0.36
const SPRIG := 0.53
const FERN := 0.68
const BULB := 0.81
const MAPLE := 0.94
const AMBER := 0.99
const PITCH := Color("#4b352d")
const HEART := Color("#72402c")
static var _sprays:ImageTexture
static var _rind:ImageTexture

class Surface:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var uv := PackedVector2Array()
	var pivots := PackedVector2Array()

var _rng := RandomNumberGenerator.new()
var _mat := ShaderMaterial.new()
var _main: Surface
var _near: Surface
var _draw: Surface
var _scale := 1.0
var _bole := PackedVector3Array()
var _species:=1


func _init() -> void:
	_mat.shader = CANOPY
	if _sprays==null:
		_sprays=ImageTexture.create_from_image(preload("res://assets/forest/sprays.res"))
	if _rind==null:
		_rind=ImageTexture.create_from_image(preload("res://assets/forest/rind.res"))
	_mat.set_shader_parameter("sprays",_sprays)
	_mat.set_shader_parameter("rind",_rind)
	preload("res://assets/terrain/gouache.gd").bind(_mat)


func _begin(seed_id: int) -> void:
	_rng.seed = seed_id
	_scale = 1.0
	_bole = PackedVector3Array()
	_main = Surface.new()
	_near = Surface.new()
	_draw = _main


func _mesh(data: Surface) -> ArrayMesh:
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = data.v
	a[Mesh.ARRAY_NORMAL] = data.n
	a[Mesh.ARRAY_COLOR] = data.c
	a[Mesh.ARRAY_TEX_UV] = data.uv
	a[Mesh.ARRAY_TEX_UV2] = data.pivots
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	mesh.surface_set_material(0, _mat)
	return mesh


func _r(a: float, b: float) -> float:
	return _rng.randf_range(a,b)


func _d(a: float) -> Vector3:
	return Vector3(cos(a),0,-sin(a))


func _pigment(c: Color, f: float) -> Color:
	return Color(c.r*f,c.g*f,c.b*f,c.a)


func _tri(a: Vector3,b: Vector3,c: Vector3,col: Color,tag: float,soften := 0.0) -> void:
	var n := (b-a).cross(c-a)
	if n.length_squared() < 1e-14:
		return
	n = n.normalized()
	if soften > 0.0:
		n = n.lerp(UP,soften).normalized()
	col.a = tag
	_draw.v.append(a*_scale)
	_draw.v.append(c*_scale)
	_draw.v.append(b*_scale)
	for i in 3:
		_draw.n.append(n)
		_draw.c.append(col)
		_draw.uv.append(Vector2(-1.,-1.))
		_draw.pivots.append(Vector2.ZERO)


func _tube(a: Vector3,b: Vector3,r: float,t: float,color: Color,k := 5,tag := BARK,cap := false) -> void:
	var axis := (b-a).normalized()
	var dx := axis.cross(Vector3.BACK if absf(axis.z) < 0.86 else UP).normalized()
	var dz := axis.cross(dx)
	var lap:=maxf(1.,roundf((r+t)*PI/1.53))
	var growth:=maxf(.49,(r+t)*PI*2.83/lap)
	var base:=a.dot(axis)/growth
	var top:=base+a.distance_to(b)/growth
	for i in range(k):
		var angle := TAU*float(i)/float(k)
		var d := dx*cos(angle)+dz*sin(angle)
		var e := dx*cos(angle+TAU/k)+dz*sin(angle+TAU/k)
		var tint := _pigment(color,_r(.988,1.012))
		var start:=_draw.v.size()
		_tri(a+d*r,a+e*r,b+e*t,tint,tag)
		_tri(a+d*r,b+e*t,b+d*t,tint,tag)
		if tag<.17:
			_bark_strip(start,d,e,d,e,lap*float(i)/k,lap*float(i+1)/k,base,top)
		if cap:
			_tri(b,b+d*t,b+e*t,_pigment(color,1.11),tag)

func _bark_strip(start:int,d:Vector3,e:Vector3,f:Vector3,g:Vector3,u:float,v:float,bottom:float,top:float) -> void:
	# Exact angular seam and local arc length. A shared radial normal across
	# neighbouring faces gives the branch a rounded, continuous highlight.
	var normals:=[d,g,e,d,f,g]
	for j in 6:
		_draw.n[start+j]=normals[j]
		_draw.uv[start+j]=Vector2(-3.,0.)
		_draw.pivots[start+j]=Vector2(u if j==0 or j==3 or j==4 else v,top if j==1 or j>3 else bottom)

func limb(points:PackedVector3Array,radii:PackedFloat32Array,bark:Color,sides:int) -> void:
	# Sweep a joined, tapering branch through the given centres. The local
	# frame is parallel transported so no twist appears at changes of slope.
	var old_ring:=PackedVector3Array()
	var old_normals:=PackedVector3Array()
	var north:=UP
	var distance:=0.
	for j in points.size():
		var p:=points[j]
		var before:=points[maxi(0,j-1)]
		var axis:=(points[mini(points.size()-1,j+1)]-before).normalized()
		north=(north-axis*north.dot(axis)).normalized()
		if absf(p.x-3.38)<.17:
			north=UP
		var side:=axis.cross(north)
		var ring:=PackedVector3Array()
		var normal:=PackedVector3Array()
		var radius:=radii[j]
		for i in sides:
			var theta:=TAU*i/sides
			var radial:=north*cos(theta)+side*sin(theta)
			var flute:=.021*sin(3.*theta+p.x*4.65)+.016*cos(7.*theta-p.x*3.1)
			if absf(p.x-3.38)<.17:
				flute=0.
			ring.append(p+radial*radius*(1.+flute))
			normal.append(radial)
		var next:=distance+before.distance_to(p)/maxf(.53,(radius+radii[maxi(j-1,0)])*8.15)
		if j>0:
			for i in sides:
				var k:=(i+1)%sides
				var initial:=_draw.v.size()
				_tri(old_ring[i],old_ring[k],ring[k],bark,BARK)
				_tri(old_ring[i],ring[k],ring[i],bark,BARK)
				_bark_strip(initial,old_normals[i],old_normals[k],normal[i],normal[k],float(i)/sides,float(i+1)/sides,distance,next)
		old_ring=ring
		old_normals=normal
		distance=next


func _stem(a: Vector3,b: Vector3,r: float,t: float,tint: Color,sides := 5) -> void:
	var extra := (b-a).normalized() * minf(0.11,r*0.52)
	_tube(a-extra,b+extra,r,t,tint,sides)


# The dense crown remains brushable. Every rigid trunk segment contributes
# exactly the faces displayed by the mesh, plus two tiny closed end fans.
func body_profile() -> PackedVector3Array:
	return _bole

func _bole_segment(a:Vector3,b:Vector3,r:float,t:float,tint:Color,sides:int) -> void:
	var start:=_draw.v.size()
	_stem(a,b,r,t,tint,sides)
	_bole.append_array(_draw.v.slice(start))
	var extra:=(b-a).normalized()*minf(.11,r*.52)
	for i in sides:
		var j:=start+i*6
		_bole.append((a-extra)*_scale)
		_bole.append(_draw.v[j])
		_bole.append(_draw.v[j+2])
		_bole.append((b+extra)*_scale)
		_bole.append(_draw.v[j+1])
		_bole.append(_draw.v[j+4])


# An offset crown with scalloped edge. Breaking it into many overlapping
# masses gives both a shadowing underside and a torn contour from the air.
func _spray(root:Vector3,reach:Vector3,half_width:float,tilt:float,tone:Color,tag:float) -> void:
	# A folded leaf-bearing shoot in three dimensions. Its tip droops and
	# the two halves catch different sky light. None turn toward the camera.
	var axis:=reach.normalized()
	var side:=axis.cross(UP).normalized().rotated(axis,tilt)
	var normal:=side.cross(axis).normalized()
	var layer:=3 if tag==MAPLE else _species
	var atlas:=Vector2(layer%2,layer/2)*.5
	var width:=side*half_width
	var middle:=root+reach*.49+normal*half_width*.224
	var end:=root+reach-normal*half_width*.16
	tone.a=tag
	var corners:=[root-width*.84,root+width*.84,middle-width,middle+width,end-width*.67,end+width*.67]
	for point:int in [0,2,1,1,2,3,2,4,3,3,4,5]:
		var uv:=Vector2(point%2,(point/2)*.5)
		var leaf_normal:=(normal+side*(uv.x-.5)*.54+UP*.44+axis*(uv.y-.2)*.46).normalized()
		_draw.v.append(corners[point]*_scale)
		_draw.n.append(leaf_normal)
		_draw.c.append(tone)
		_draw.uv.append(atlas+Vector2(.001,.001)+uv*.498)
		_draw.pivots.append(uv)

func _mass(p: Vector3, size: Vector3, color: Color, tag: float, sides := 6) -> void:
	var first := _draw.v.size()
	var middle := PackedVector3Array()
	var upper := PackedVector3Array()
	var off := _r(0,TAU)
	var shift := _d(off)*size.x*0.13
	var needles:=tag==CROWN and _species==0
	for i in sides:
		var d := _d(TAU*float(i)/sides+off)*size
		var skirt:=_r(0.78,1.19)
		var rim:=_r(-0.44,0.02)
		var neck:=_r(0.45,0.87)
		var ridge:=_r(0.18,0.77)
		if needles:
			# Sloping sprays break into pointed, alternating drooping tips.
			skirt*=1.24 if i%2==0 else .9
			rim-=.26 if i%2==0 else .06
			neck*=.74
		middle.append(p+d*skirt+UP*size.y*rim)
		upper.append(p+d*neck+UP*size.y*ridge+shift)
	var apex := p+UP*size.y+shift
	var foot := p-UP*size.y*_r(0.65,0.89)
	var foliage := tag > 0.28
	var under := color.lerp(Color("#122e38"),0.48) if foliage else _pigment(color,0.73)
	var tip := color.lerp(Color("#ffc152") if tag==MAPLE else Color("#c0c965"),0.23) if foliage else _pigment(color,1.14)
	for i in sides:
		var j := (i+1)%sides
		var m := _pigment(color,_r(0.88,1.13))
		_tri(foot,middle[j],middle[i],under,tag,0.24 if foliage else 0.0)
		_tri(middle[i],middle[j],upper[j],m,tag,0.21 if foliage else 0.0)
		_tri(middle[i],upper[j],upper[i],m.lerp(tip,0.26),tag,0.23 if foliage else 0.0)
		_tri(apex,upper[i],upper[j],_pigment(tip,_r(0.88,1.11)),tag,0.11 if foliage else 0.0)
	if foliage:
		# Pull the shadow core inside the shoots only at near distances.
		# UV2 stores the 3D centre together with UV.y on core vertices.
		for i in range(first,_draw.v.size()):
			var radial := (_draw.v[i]/_scale-p)/size
			radial.y += 0.26
			_draw.n[i] = radial.normalized()
			var leaf_colour:=under.lerp(color,smoothstep(-.64,.15,radial.y))
			leaf_colour=leaf_colour.lerp(tip,smoothstep(.15,1.15,radial.y))
			leaf_colour.a=tag
			_draw.c[i]=leaf_colour
			_draw.uv[i]=Vector2(-2.,p.y*_scale)
			_draw.pivots[i]=Vector2(p.x,p.z)*_scale
		# Break the silhouette with three fans per side, ranging from the
		# underside to the upper lip. All root on the original crown faces.
		if _draw==_main:
			_draw = _near
			for i in sides:
				var a := middle[i]
				var b := middle[(i+1)%sides]
				var w := size.x*(0.092 if tag!=MAPLE else 0.068)
				var tint := _pigment(color,0.87+0.13*sin(1.7*i))
				var leaf_tag := MAPLE if tag==MAPLE else SPRIG
				for j in 3:
					var f := 0.12+0.34*j
					var anchor := a.lerp(b,f)
					var radial := (anchor-p).normalized()
					var axis := radial*(size.x*(.282+.123*sin(j+1.713*i)))
					if j==0:
						anchor = anchor.lerp(foot,.145)
						axis -= UP*size.y*.36
					elif j==1:
						anchor = anchor.lerp(upper[(i+1)%sides],.33)
						axis -= UP*size.y*(.14+.09*cos(i))
					else:
						anchor = upper[i].lerp(upper[(i+1)%sides],.41)
						axis += UP*size.y*(.274+.146*cos(i*2.52))
					if needles:
						axis+=radial*w*.76-UP*w*(.62+.23*j)
					elif tag==MAPLE:
						axis+=UP*w*.51*sin(j*2.7+i)
					var root:=p.lerp(anchor,.47)
					var span:=anchor+axis-root
					var angle:=sin(i*1.83+j*3.4)*.64
					if j==1:
						angle+=1.02 if i%2==0 else -1.02
					_spray(root,span,w*(5.32+.53*sin(i+j*3.)),angle,tint,leaf_tag)
				# Upright tips and side fans break the horizon at a different
				# scale to the drooping lower sprays.
				var shoot:=upper[i]+(upper[i]-p)*.27+UP*.32*size.y
				# Keep a single top shoot per lobe at middle distance, where
				# it replaces the straight silhouette of receding crowns.
				_draw=_main if i%2==0 else _near
				_spray(p.lerp(upper[i],.45),shoot-p.lerp(upper[i],.45),size.x*.361,i*.83,tip,leaf_tag)
				_draw=_near
				var drop:=middle[i].lerp(middle[(i+1)%sides],.52)
				_spray(p.lerp(drop,.46),(drop-p)*.71-UP*size.y*.69,size.x*.362,sin(i*2.7),tint,leaf_tag)
			_draw = _main


func _leaf(p: Vector3,d: Vector3,w: float,col: Color,tag: float) -> void:
	var side := d.cross(UP).normalized()*w
	var rise := UP*w*0.38
	var middle := p+d*0.42
	_tri(p,middle+side+rise,p+d,col,tag,0.31)
	_tri(p,p+d,middle-side+rise,_pigment(col,0.86),tag,0.35)


func _shoot(p: Vector3,dir: Vector3,span: float,tint: Color,tag: float) -> void:
	var right := dir.cross(UP).normalized()
	var tip := p+dir*span+UP*span*_r(-0.48,0.42)
	_tri(p-right*span*0.023,p+right*span*0.023,tip,PITCH,BARK)
	if tag==SPRIG or tag==MAPLE:
		_spray(p,tip-p,span*.412,sin(p.x*3.49),tint,tag)
		_spray(p.lerp(tip,.162),(tip-p)*.71+right*span*.414,span*.285,1.24*sin(p.y*8.01),_pigment(tint,.88),tag)
		_spray(p.lerp(tip,.315),(tip-p)*.64-right*span*.369,span*.265,-.81*cos(p.y*5.96),_pigment(tint,1.08),tag)
		# Preserve the deterministic skeleton when swapping leaf geometry.
		for j in 3:
			_r(.21,.34)
		return
	for j in 3:
		var root := p.lerp(tip,0.18+j*0.28)
		var out := dir*span*(0.39-j*0.037)
		var side := right*span*_r(0.21,0.34)
		_leaf(root,out+side+UP*span*0.06,span*0.093,tint,tag)
		_leaf(root,out-side-UP*span*0.11,span*0.085,_pigment(tint,1.13),tag)


func _roots(origin: Vector3,r: float,count: int,color: Color,hero := false) -> void:
	for i in count:
		var a := TAU*i/float(count)+_r(-0.19,0.19)
		var d := _d(a)
		var side := d.cross(UP)
		var elbow := origin+d*r*_r(1.52,2.1)+UP*r*_r(0.04,0.26)
		var tip := elbow+d*r*_r(0.95,1.98)+side*r*_r(-0.78,0.78)-UP*r*0.40
		var top := origin+UP*r*_r(1.24,2.54)+d*r*0.41
		_stem(top,elbow,r*0.49,r*0.31,color,7 if hero else 4)
		_stem(elbow,tip,r*0.333,r*0.064,color,6 if hero else 4)
		if hero:
			var fork := tip + side*r*1.35 - d*r*0.43
			_stem(elbow,fork,0.34,0.074,color)
			# Short, discontinuous inclusions. No straight luminous stripe.
			for j in [1,3,4,7]:
				var u := float(j)/9.0
				var p := elbow.lerp(tip,u)+UP*r*lerpf(0.31,0.071,u)+side*0.082*sin(i+j)
				_tube(p,p+d*0.13-UP*0.061,0.048,0.009,Color("#ff923b"),5,AMBER)


func _crown(end: Vector3,side: Vector3,tint: Color,span: Vector3,tag := CROWN,sprays := 6) -> void:
	_draw = _main
	_mass(end,span,tint,tag,6)
	_draw = _near
	for j in sprays:
		var angle := j*2.399+side.x*1.7
		var dir := _d(angle)
		var pos := end+dir*span*_r(0.59,0.82)+UP*span.y*_r(-0.26,0.43)
		var col := _pigment(tint,_r(0.76,1.19))
		if j%3 == 0:
			_mass(pos,span*Vector3(0.49,0.64,0.51),col,tag,5)
		_shoot(pos,dir,span.x*_r(0.41,0.78),col,MAPLE if tag==MAPLE else SPRIG)
	_draw = _main


func _fir() -> void:
	var bark := Color("#664b3b")
	var root := Vector3(0,-0.65,0)
	var joint := Vector3(0.14,6.65,-0.12)
	var head := Vector3(0.45,15.28,-0.37)
	_bole_segment(root,joint,0.44,0.291,bark,7)
	_bole_segment(joint,head,0.319,0.055,PITCH,6)
	_draw = _near
	_roots(Vector3.ZERO,0.52,6,bark)
	for j in range(5):
		var base := root.lerp(joint,0.39+0.12*j)
		var end := base+_d(2.4*j)*_r(0.57,1.53)+UP*_r(0.11,0.44)
		_stem(base,end,0.104,0.024,PITCH,4)
	for i in range(11):
		var u := float(i)/10.0
		var dir := _d(i*2.399+0.31)
		var base := joint.lerp(head,1.05*u-0.18)
		var reach := lerpf(3.77,0.99,u)
		var end := base+dir*reach*.59+UP*(_r(-0.26,0.26)-.072*reach)
		var pine := Color("#17423f").lerp(Color("#427f53"),u)
		_draw = _main
		_stem(base,end,0.135,0.061,PITCH,4)
		_crown(end,dir,pine,Vector3(.58*reach,1.14+u*.44,.53*reach),CROWN,5)
	_draw = _main
	_mass(head,Vector3(.91,2.26,.94),Color("#468755"),CROWN,6)


func _broad(kind: int) -> void:
	var birch := kind==2
	var bark := Color("#bcb7a3") if birch else Color("#72513f")
	var r := 0.367 if birch else 0.615
	var anchor := Vector3(0,-0.67,0)
	var joint := Vector3(0.18,4.36,-0.17)
	var mid := Vector3(-0.41,7.27,0.49)
	var high := Vector3(0.85,10.18,0.07)
	var apex := Vector3(1.17,12.83,-0.59)
	_bole_segment(anchor,joint,r,r*0.77,bark,8)
	_bole_segment(joint,mid,r*0.84,r*0.53,bark,6)
	_bole_segment(mid,high,r*0.55,r*0.37,bark,6)
	_bole_segment(high,apex,r*0.41,r*0.19,bark,5)
	_draw = _near
	_roots(Vector3.ZERO,r*1.14,7,bark)
	if birch:
		for i in 14:
			var y := _r(0.29,4.21)
			var dir := _d(float(i)*2.399)
			var p := joint*(y/joint.y)+dir*lerpf(r,r*0.77,y/4.36)
			var dx := dir.cross(UP)
			_tri(p-dx*0.24,p+dx*0.16,p+UP*0.107,PITCH,BARK)
	for i in range(8):
		var t := float(i)/7.0
		var dir := _d(i*2.399+0.63)
		var radius := (3.77 if birch else 5.84)*lerpf(1.0,0.65,t)
		var side := dir.cross(UP)
		var start := joint.lerp(mid,t*2.0) if t<0.5 else mid.lerp(high,(t-0.5)*2.0)
		var elbow := start+dir*radius*0.35+UP*_r(1.09,1.93)
		var end := elbow+dir*radius*_r(0.17,0.38)+UP*_r(0.39,1.73)
		_draw = _main
		_stem(start,elbow,r*0.47,r*0.25,bark,5)
		_stem(elbow,end,r*0.27,r*0.069,bark,4)
		_draw = _near
		for s: int in [-1,1]:
			var fork := elbow + side*(s*radius*0.23) + UP*_r(0.85,1.99)
			_stem(elbow,fork,r*0.23,r*0.054,bark,4)
			_shoot(fork,dir,0.95,Color("#5e9848"),SPRIG)
		var tint := Color("#26746b").lerp(Color("#82ab48"),t) if birch else Color("#225d4d").lerp(Color("#538e3d"),t)
		var span := Vector3(1.92,2.08,1.82) if birch else Vector3(2.74,1.77,2.47)
		_crown(end,dir,tint,span*_r(0.84,1.23),CROWN,7)
	_draw = _main
	_crown(apex,Vector3.RIGHT,Color("#7fa948") if birch else Color("#548a37"),Vector3(2.38,1.99,2.44),CROWN,8)


func tree(kind: int, core := false) -> Array:
	_begin(21630+kind*381)
	_species=kind
	if core:
		_scale = 0.49 if kind==0 else 0.51
	if kind==0:
		_fir()
	else:
		_broad(kind)
	return [_mesh(_main),_mesh(_near)]


func stone() -> ArrayMesh:
	_begin(922327)
	_mass(Vector3(0.0,0.21,0.0),Vector3(1.62,1.16,1.33),Color("#687982"),ROCK,7)
	_mass(Vector3(-0.98,0.18,0.83),Vector3(0.95,0.66,0.91),Color("#778e93"),ROCK,6)
	_mass(Vector3(0.97,0.09,0.94),Vector3(0.61,0.47,0.61),Color("#849493"),ROCK,5)
	return _mesh(_main)


func log_mesh() -> ArrayMesh:
	_begin(22732)
	var a := Vector3(-2.39,0.36,-0.27)
	var b := Vector3(2.51,0.31,0.24)
	var d := (b-a).normalized()
	_tube(a,b,0.44,0.33,PITCH,9,TIMBER)
	for e in [0,1]:
		var origin := a if e==0 else b
		var outward := -d if e==0 else d
		var r := 0.431 if e==0 else 0.321
		for j in 5:
			var tint := Color("#a77449") if j%2==0 else Color("#c69c61")
			var w := r*(1.0-j*0.173)
			_tube(origin,origin+outward*(0.004+j*0.005),w,w,tint,9,TIMBER,true)
	for j in 4:
		var point := a.lerp(b,0.17+j*0.219)
		_tube(point,point+Vector3(_r(-0.33,0.33),_r(0.53,0.92),_r(-0.49,0.51)),0.15,0.064,PITCH,6,TIMBER,true)
		var moss := point + Vector3(_r(-0.23,0.23),0.38,0)
		_mass(moss,Vector3(_r(0.29,0.53),0.175,0.28),Color("#658d3d"),CROWN,5)
	return _mesh(_main)


func understory(luminous: bool) -> ArrayMesh:
	_begin(1927 if luminous else 2249)
	for i in 7:
		var dir := _d(i*2.4)
		var side := dir.cross(UP)
		var base := dir*_r(0.02,0.21)-UP*0.13
		var high := base+dir*_r(0.29,0.43)+UP*_r(0.39,0.83)
		var tip := high+dir*_r(0.34,0.52)-UP*0.11
		var tint := Color("#2f7554").lerp(Color("#809e3a"),_r(0.16,0.77))
		_leaf(base,high-base,0.115,tint,FERN)
		_leaf(high,tip-high,0.105,_pigment(tint,1.14),FERN)
		if not luminous:
			for j in 3:
				var p := high.lerp(tip,j*0.21)
				for s: int in [-1,1]:
					_tri(p,p+side*s*(0.22-0.039*j)+dir*0.09,p+dir*0.21,_pigment(tint,1.17),FERN,0.41)
		elif i%2==0:
			var p := high+UP*0.15
			_tri(high-side*0.021,p,high+side*0.021,Color("#477747"),FERN)
			for j in 5:
				var axis := _d(j*TAU/5.0)
				var petal := p+axis*0.114+UP*0.086
				var w := axis.cross(UP)*0.064
				_tri(p,petal-w,petal+w,Color("#94ecdb") if i!=0 else Color("#f7d983"),BULB,0.51)
	return _mesh(_main)


# A single giant fire maple. Curved grain, exposed bifurcation, and glints of
# resin are actual surfaces, not a texture pasted onto an oversized tree.
func elder() -> Array:
	_begin(138514)
	_species=3
	var root := Vector3(0,0,0)
	var bend := Vector3(-0.54,5.08,-0.41)
	var fork := Vector3(1.11,9.13,-0.86)
	var lean := Vector3(-0.25,15.62,0.84)
	var high := Vector3(1.64,22.07,-0.38)
	var top := Vector3(0.64,27.18,-1.7)
	_stem(root-UP*0.59,bend,2.77,1.96,HEART,18)
	_stem(bend,fork,2.13,1.82,PITCH,16)
	_stem(fork,lean,1.89,1.49,HEART,14)
	_stem(lean,high,1.52,0.81,PITCH,12)
	_stem(high,top,0.87,0.23,HEART,10)
	_roots(root,2.74,15,HEART,true)
	for j in 17:
		var theta := TAU*j/17.0
		var point := root + _d(theta) * 2.71
		var r := _r(0.22,0.44)
		for k in 6:
			var u := float(k+1)/6.0
			var centre := root.lerp(bend,u*2.0) if u<0.5 else bend.lerp(fork,(u-0.5)*2.0)
			var radial := _d(theta+0.391*u+0.092*sin(k*1.1+j))
			var next := centre + radial*(2.62-u*1.04+0.11*cos(k*2.7+j))
			_stem(point,next,r,r*0.87,_pigment(HEART,_r(0.67,1.16)),6)
			if j%4==0 and k%4!=3:
				var start := point+radial*r
				var finish := next+radial*r*0.85
				_tube(start.lerp(finish,0.09),start.lerp(finish,0.31),0.012,0.038,Color("#d56d23"),4,AMBER)
				_tube(start.lerp(finish,0.31),start.lerp(finish,0.46)+UP*0.024,0.037,0.006,Color("#ff9a34"),4,AMBER)
			point = next
			r *= 0.94
	# Three faceted inclusions in the wood. Their points are used by the
	# environment lighting rig; no loose magical objects need to hover here.
	for p: Vector3 in [Vector3(0,3.65,2.73),Vector3(-3.15,6.1,0.29),Vector3(3.17,7.61,0.70)]:
		var contact := Vector3(-0.12,p.y-0.77,-0.5)
		_stem(contact,p,0.83,0.28,PITCH,8)
		_tube(p-UP*0.41,p+UP*0.17,0.036,0.291,Color("#f36b29"),7,AMBER)
		_tube(p+UP*0.17,p+UP*0.69,0.291,0.035,Color("#ffbc53"),7,AMBER)
	for i in 12:
		var t := float(i)/11.0
		var dir := _d(1.14+i*2.399)
		var side := dir.cross(UP)
		var origin := bend.lerp(fork,t*2.5) if t<0.4 else fork.lerp(lean,(t-0.4)*1.37)
		var arm := lerpf(11.71,7.43,t)*_r(0.89,1.18)
		var a := origin + dir*arm*0.32 + UP*_r(2.84,5.16)
		var b := a + dir*arm*0.46 + side*_r(-1.88,2.36) + UP*_r(0.98,3.02)
		var c := b + dir*arm*0.26 + UP*_r(2.59,4.87)
		var r := lerpf(1.04,0.58,t)
		_stem(origin,a,r,r*0.72,HEART,10)
		_stem(a,b,r*0.76,r*0.46,PITCH,9)
		_stem(b,c,r*0.48,r*0.17,HEART,8)
		for j in 5:
			var start := a.lerp(b,0.29+j*0.18)
			var other := 1.0 if j%2==0 else -1.0
			var joint := start+side*other*_r(1.58,3.27)+UP*_r(1.58,4.11)
			var end := joint+dir*_r(1.0,2.21)+UP*_r(0.38,1.79)
			_stem(start,joint,r*0.39,r*0.19,PITCH,7)
			_stem(joint,end,r*0.2,r*0.045,HEART,5)
			var tint := Color("#9d2332").lerp(Color("#f75228"),_r(0.0,0.76)+0.21*t)
			_crown(end,dir,tint,Vector3(_r(2.41,3.91),_r(1.29,2.06),_r(2.23,3.68)),MAPLE,17)
			if j%2==0:
				var p := joint
				for k in 6:
					var v := p + side*other*0.14 - UP*_r(0.41,0.72)
					_tube(p,v,0.051,0.048,HEART,4)
					_leaf(v,dir*0.38-UP*0.49,0.16,Color("#c54525"),MAPLE)
					p = v
				_tube(p,p-UP*0.15,0.061,0.022,Color("#ffa840"),5,AMBER)
		_crown(c,dir,Color("#d73523"),Vector3(3.72,1.94,3.27),MAPLE,16)
	for j in 9:
		var dir := _d(TAU*j/9.0)
		var p := high+dir*_r(3.0,5.6)+UP*_r(1.22,5.58)
		_stem(high,p,0.47,0.14,HEART,7)
		_crown(p,dir,Color("#e54821"),Vector3(4.09,2.61,3.99),MAPLE,22)
	_crown(top,Vector3.RIGHT,Color("#f26828"),Vector3(4.98,2.29,4.76),MAPLE,24)
	return [_mesh(_main),_mesh(_near)]

func floor_mesh() -> ArrayMesh:
	_begin(423348)
	# Mossy needles, clover and small litter on a footprint under two metres.
	for i in 19:
		var dir := _d(i*2.399)
		var prev := dir*_r(0.12,0.94) - UP*_r(0.035,0.091)
		var axis := _d(_r(0,TAU))
		var side := axis.cross(UP)
		var size := _r(0.16,0.39)
		var tint := Color("#337553").lerp(Color("#96b53a"), _r(0.0,0.86))
		if i%6==0:
			tint = Color("#948048")
		var w := side*size*0.15
		var point := prev+axis*size*0.58+UP*size
		_tri(prev-w,prev+w,point,tint,FERN,0.68)
		_tri(prev-w,prev+w,prev+UP*size*0.84-axis*size*0.48,_pigment(tint,1.18),FERN,0.62)
		if i%3==0:
			_leaf(prev+UP*0.078,side*0.21+UP*0.097,0.051,tint,FERN)
	return _mesh(_main)
