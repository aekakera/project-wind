extends RefCounted
## The eastern understorey. Each stand uses one draw call and one mixed
## population of arching fronds, upright grass leaves and lupine spires.
const BRUSH:=preload("res://assets/forest/glades.gdshader")
const UP:=Vector3.UP
const TINT:=[
	Color("#8568cd"),Color("#674eb2"),Color("#9a9ee1"),
	Color("#ffcca0"),Color("#f9e6a3"),Color("#ec9239"),
	Color("#b74044"),Color("#fa7043"),Color("#fff6e2")
]
const RESERVE:=[Vector3(1100,-146,19.),Vector3(1380,252,11.),Vector3(1480,-415,17.)]
var _rng:=RandomNumberGenerator.new()
var _v:=PackedVector3Array()
var _n:=PackedVector3Array()
var _uv:=PackedVector2Array()
var _mesh:ArrayMesh
var _land:Node3D
var _count:=0
var _noise:=FastNoiseLite.new()

func _r(a:float,b:float) -> float:
	return _rng.randf_range(a,b)

func _tri(a:Vector3,b:Vector3,c:Vector3,tag:float,light:float) -> void:
	var n:=(c-a).cross(b-a).normalized()
	if n.y<0.:
		n=-n
	for p:Vector3 in [a,b,c]:
		_v.append(p)
		_n.append(n)
		_uv.append(Vector2(tag,light))

func _leaf(p:Vector3,axis:Vector3,tip:Vector3,w:float,tag:float,light:float) -> void:
	var edge:=axis.cross(UP).normalized()*w
	var fold:=p+axis+UP*w*.4
	_tri(p,fold+edge,tip,tag,light)
	_tri(p,tip,fold-edge,tag,light*.77)

func _cluster() -> ArrayMesh:
	_rng.seed=419761
	for i in 12:
		var axis:=Vector3.RIGHT.rotated(UP,i*2.399+_r(-.36,.42))
		var root:=axis*_r(.03,.33)-UP*.11
		var knee:=root+UP*_r(.21,.41)+axis*_r(.03,.21)
		var tip:=knee+axis*_r(.12,.33)+UP*_r(-.07,.27)
		var edge:=axis.cross(UP)*_r(.029,.057)
		var shade:=_r(.43,1.)
		_tri(root-edge,root+edge,knee+edge*.69,.0,shade*.7)
		_tri(root-edge,knee+edge*.69,knee-edge*.69,.0,shade*.86)
		_tri(knee-edge*.69,knee+edge*.69,tip,.0,shade)
	for i in 3:
		var axis:=Vector3.RIGHT.rotated(UP,i*2.1)
		var side:=axis.cross(UP)
		var root:=axis*.062-UP*.097
		var prev:=root
		for j in 5:
			var u:=(j+1)*.2
			var joint:=root+axis*.54*u+UP*(1.63*u-1.11*u*u)
			_tri(prev-side*.018,prev+side*.018,joint+axis*.024,.18,.67)
			for s in [-1.,1.]:
				var pin:=prev.lerp(joint,.46)
				var w:=axis*.132+side*float(s)*(.176-.116*u)+UP*.058
				_leaf(pin,w*.48,pin+w,.039,.19,.61+u*.36)
			prev=joint
	# Each stem carries pairs of folded flowers. Their size tapers toward
	# the closed buds. Keep the stalk continuous under a gust.
	for i in 2:
		var axis:=Vector3.RIGHT.rotated(UP,2.4*i)
		var root:=axis*.172-UP*.098
		var end:=root+axis*.119+UP*(1.17-.263*i)
		for edge:Vector3 in [axis*.013,axis.cross(UP)*.013]:
			_tri(root-edge,root+edge,end+edge*.41,.29,.88)
			_tri(root-edge,end-edge*.41,end+edge*.41,.29,.94)
		for j in 12:
			var u:=float(j)/11.
			var p:=root.lerp(end,.64+.35*u)
			var dir:=axis.rotated(UP,j*2.4)
			var span:=.084-.042*u
			var lip:=p+dir*span+UP*.044
			var middle:=p.lerp(lip,.49)+UP*.024
			var w:=dir.cross(UP)*span*.59
			_tri(p,middle+w,lip,.86,.89+.1*u)
			_tri(p,lip,middle-w,.94,.78+.19*u)
			if j%3==0:
				_tri(lip-w*.42,lip+UP*.023,lip+w*.42,1.,1.)
	var arrays:=[]
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=_v
	arrays[Mesh.ARRAY_NORMAL]=_n
	arrays[Mesh.ARRAY_TEX_UV]=_uv
	var material:=ShaderMaterial.new()
	material.shader=BRUSH
	var model:=ArrayMesh.new()
	model.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	model.surface_set_material(0,material)
	return model

func _open(p:Vector2) -> bool:
	for q:Vector3 in RESERVE:
		if p.distance_squared_to(Vector2(q.x,q.y))<q.z*q.z:
			return false
	return p.x>705. and p.x<1714. and absf(p.y)<702.

func _patch(p:Vector2,scale_y:float,tone:Color,poses:Array,colors:Array) -> void:
	if not _open(p) or _land.trail_at(p.x,p.y)>.142:
		return
	var y:float=_land.height_at(p.x,p.y)
	if y<13.2 or y>191.:
		return
	var width:=_r(.62,1.31)
	var r:=.68*width
	var l:float=_land.height_at(p.x-r,p.y)-y
	var h:float=_land.height_at(p.x+r,p.y)-y
	var a:float=_land.height_at(p.x,p.y-r)-y
	var b:float=_land.height_at(p.x,p.y+r)-y
	var grad:=Vector2(h-l,b-a)/(2.*r)
	if grad.length_squared()>.392 or maxf(absf(l+h),absf(a+b))>.116*scale_y:
		return
	var axis:=Vector2.from_angle(_r(.0,TAU))*width
	var side:=Vector2(-axis.y,axis.x)
	var basis:=Basis(Vector3(axis.x,grad.dot(axis),axis.y),UP*scale_y,Vector3(side.x,grad.dot(side),side.y))
	poses.append(Transform3D(basis,Vector3(p.x,y-.026*scale_y,p.y)))
	colors.append(tone)
	_count+=1

func grow(parent:Node3D,land:Node3D) -> void:
	_land=land
	_noise.seed=62303
	_noise.frequency=.017
	_noise.fractal_octaves=3
	_mesh=_cluster()
	for iz in 16:
		for ix in 11:
			_stand(parent,ix,iz)
	print("GLADES_READY tufts=",_count," triangles=",_v.size()/3)

func _stand(parent:Node3D,ix:int,iz:int) -> void:
	var poses:=[]
	var colors:=[]
	_rng.seed=158012+ix*379+iz*7319
	for k in 115:
		var p:=Vector2(704.+ix*92.+_r(0.,92.),-704.+iz*88.+_r(0.,88.))
		var wood:float=_land.forest_at(p.x,p.y)
		var track:float=_land.trail_at(p.x,p.y)
		var light:=_noise.get_noise_2d(p.x,p.y)
		var spread:=smoothstep(-.26,.42,light+.21*wood+.29*track)
		if _rng.randf()>.15+.713*spread:
			continue
		var hue:=_noise.get_noise_2d(p.x*.58+183.,p.y*.6+271.)
		var red:=p.distance_squared_to(Vector2(1100,-146))<10900.
		var colour:=0 if wood>.53 or hue<-.139 else 3
		if red:
			colour=6
		var tint:Color=TINT[colour+_rng.randi_range(0,2)]
		var scale_y:=_r(.62,1.12)*(1.-.33*wood)
		var line:=Vector2.from_angle(.32+.81*light+.48*hue)
		var n:=_rng.randi_range(4,8)+int(5.*spread)
		for i in n:
			var u:=(i+_rng.randf())/n-.5
			var pos:=p+line*(u*7.74)+line.orthogonal()*(sin(4.5*u)*.94+_r(-1.42,1.42))
			var dye:=tint.lerp(TINT[8],_r(.0,.21)).darkened(_r(.0,.09))
			dye.a=clampf(.55+.35*light-.21*wood+_r(-.15,.16),.03,.96)
			_patch(pos,scale_y*_r(.63,1.24),dye,poses,colors)
	if poses.is_empty():
		return
	var mm:=MultiMesh.new()
	mm.transform_format=MultiMesh.TRANSFORM_3D
	mm.use_colors=true
	mm.mesh=_mesh
	mm.instance_count=poses.size()
	for i in poses.size():
		mm.set_instance_transform(i,poses[i])
		mm.set_instance_color(i,colors[i])
	var batch:=MultiMeshInstance3D.new()
	batch.name="Glade_%03d"%(ix+iz*11)
	batch.multimesh=mm
	batch.extra_cull_margin=.72
	batch.visibility_range_end=186.
	batch.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(batch)
