extends RefCounted
## Small landscape accents. Group along the real contour instead of sprinkling
## dots in screen space. They belong to the map and are decorative, not physics.
const MATERIAL:=preload("res://assets/terrain/fringe.gdshader")
const NAMES:=["Rift", "Heath", "Rush"]
const FAR:=[940.,712.,515.]
const CELLS:=880
const SIDE:=513
const STRIDE:=881
const STEP:=2.75
const EDGE:=-704.
const UP:=Vector3.UP
const KEY_SITES:=[Vector3(0,290,18),Vector3(-250,110,26),Vector3(210,-310,21),
	Vector3(-310,-410,30),Vector3(650,96,17),Vector3(1100,-146,24),
	Vector3(1380,252,15),Vector3(1480,-415,22)]
var _v:=PackedVector3Array()
var _n:=PackedVector3Array()
var _c:=PackedColorArray()
var _rng:=RandomNumberGenerator.new()
var _field:=PackedFloat32Array()
var _models:Array[ArrayMesh]=[]
var _material:=ShaderMaterial.new()
var count:=[0,0,0]

func _r(a:float,b:float) -> float:
	return _rng.randf_range(a,b)

func _tri(a:Vector3,b:Vector3,c:Vector3,tint:Color,tag:float,outer:Vector3) -> void:
	var normal:=(c-a).cross(b-a).normalized()
	var flip:=normal.dot((a+b+c)/3.-outer)<0.
	if flip:
		normal=-normal
	_v.append(a)
	_v.append(c if flip else b)
	_v.append(b if flip else c)
	for i in 3:
		_n.append(normal)
		_c.append(Color(tint,tag))

func _mass(origin:Vector3, size:Vector3, bottom:Color, top:Color, steps:int, tag:float) -> void:
	var low:Array[Vector3]=[]
	var high:Array[Vector3]=[]
	var point:=origin+size*Vector3(.1,1.,-.12)
	var below:=origin-size*Vector3(.07,.92,.16)
	for i in steps:
		var theta:=TAU*i/steps+_r(-.09,.09)
		var side:=Vector3(cos(theta),0.,sin(theta))*_r(.81,1.17)
		low.append(origin+size*(side+UP*_r(-.6,-.27)))
		high.append(origin+size*(side*_r(.57,.98)+UP*_r(.21,.76)))
	for i in steps:
		var j:=(i+1)%steps
		_tri(low[i],below,low[j],bottom,tag,origin)
		var pigment:=bottom.lerp(top,_r(.28,.65))
		_tri(low[i],high[i],low[j],pigment,tag,origin)
		_tri(high[i],high[j],low[j],pigment.lerp(top,_r(.12,.49)),tag,origin)
		_tri(high[i],point,high[j],top.lerp(pigment,_r(.0,.21)),tag,origin)

func _emit() -> void:
	var arrays:=[]
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=_v
	arrays[Mesh.ARRAY_NORMAL]=_n
	arrays[Mesh.ARRAY_COLOR]=_c
	var model:=ArrayMesh.new()
	model.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	model.surface_set_material(0,_material)
	_models.append(model)
	_v.clear()
	_n.clear()
	_c.clear()

func _craft() -> void:
	_rng.seed=84095
	_material.shader=MATERIAL
	preload("res://assets/terrain/gouache.gd").bind(_material)
	_mass(Vector3(.11,.014,.0),Vector3(.92,.86,.64),Color("#354958"),Color("#98a8aa"),7,.09)
	_mass(Vector3(-.69,.13,.31),Vector3(.48,.58,.46),Color("#43575e"),Color("#a1a99e"),5,.09)
	_emit()
	_mass(Vector3(-.32,.19,.04),Vector3(.57,.48,.578),Color("#264833"),Color("#89a647"),6,.37)
	_mass(Vector3(.34,.18,-.21),Vector3(.61,.43,.472),Color("#1c4939"),Color("#658c42"),5,.37)
	_mass(Vector3(.13,.21,.38),Vector3(.41,.44,.49),Color("#355633"),Color("#a5ad48"),5,.37)
	# Arcing willowherb shoots around each shrub. The flower palette
	# groups by habitat, with shaded green tips between flowering stands.
	for j in 11:
		var ray:=Vector3.RIGHT.rotated(UP,j*2.399)
		var side:=ray.cross(UP)
		var p:=ray*.166+UP*.224
		var q:=ray*(.49+.18*sin(j*4.3))+UP*(.675+.214*cos(j*2.45))
		_tri(p-side*.027,p+side*.027,q,Color("#577441"),.37,p-UP)
		for k in 3:
			var leaf:=p.lerp(q,.31+k*.226)
			var out:=side*(.183 if k%2==0 else -.183)+ray*.124
			var fold:=leaf+out*.58+UP*.075
			var tip:=leaf+out+UP*.062
			_tri(leaf,fold-ray*.074,tip,Color("#52963d"),.37,p-UP)
			_tri(leaf,fold+ray*.074,tip,Color("#96b644"),.37,p-UP)
		for i in 5:
			var petal:=ray.rotated(UP,i*TAU/5.)
			var bud:=q+petal*.094+UP*(.063+.034*cos(j+i*1.16))
			var margin:=petal.cross(UP)*.043
			_tri(q,bud-margin,bud+margin,Color("#ffebb0"),.494,q-UP)
	_emit()
	for i in 21:
		var angle:=_r(0.,TAU)
		var side:=Vector3(cos(angle),0.,sin(angle))
		var root:=side*_r(.03,.54)-UP*.11
		var width:=side.cross(UP)*_r(.024,.056)
		var tip:=root+UP*_r(.29,.98)+side*_r(.04,.31)
		var bend:=root.lerp(tip,.57)-side*.068
		var tint:=Color("#56814d").lerp(Color("#b8c17a"),_r(.0,.87))
		_tri(root-width,root+width,bend+width,tint.darkened(.17),.77,root-UP)
		_tri(bend+width,bend-width,root-width,tint.darkened(.10),.77,root-UP)
		_tri(bend+width,bend-width,tip,tint,.77,root-UP)
		if i%4==0:
			_tri(tip-UP*.094-width*.52,tip-UP*.094+width*.52,tip+UP*.092,Color("#dfc28b"),.77,root-UP)
	_emit()

func _free(x:float,z:float) -> bool:
	for site:Vector3 in KEY_SITES:
		if (x-site.x)*(x-site.x)+(z-site.y)*(z-site.y)<site.z*site.z:
			return false
	return true

func build(terrain:Node3D, atlas:PackedFloat32Array) -> void:
	_field=atlas
	_craft()
	var detail:=Node3D.new()
	detail.name="Fringes"
	terrain.add_child(detail)
	for gz in range(0,SIDE-1,64):
		for gx in range(0,CELLS,64):
			_populate(detail,terrain,gx,gz)
	detail.set_meta("count",count)
	print("FRINGES_READY slate/heath/reeds=",count)
	_field=PackedFloat32Array()

# Intermittent bunches follow the true 12-metre shoreline; the absolute
# seed is local so this layer cannot move the rest of the vegetation.
func _banks(terrain:Node3D,gx:int,gz:int,width:int,tile:int,poses:Array,colors:Array) -> void:
	_rng.seed=91439+tile*6907
	for iz in range(gz,gz+64,2):
		for ix in range(gx,gx+width,2):
			var k:=(ix+iz*STRIDE)*4
			var h:=_field[k]
			if h<11.38 or h>15.2 or _field[k+1]>.075:
				continue
			var x:=ix*STEP+EDGE
			var z:=iz*STEP+EDGE
			var patch:=clampf(.61+.23*sin(x*.084+z*.131)+.32*sin(z*.167-x*.044),.156,.92)
			if _rng.randf()>patch or not _free(x,z):
				continue
			var size:=_r(.71,1.3)
			var dry:=_r(.0,1.)
			for j in _rng.randi_range(2,7):
				var u:=x+_r(-3.2,3.2)
				var v:=z+_r(-3.2,3.2)
				if u<EDGE or u>1716. or v<EDGE or v>704.:
					continue
				var hh:=float(terrain.call("height_at",u,v))
				if hh<11.89 or hh>15.19 or float(terrain.call("trail_at",u,v))>.08:
					continue
				if absf(float(terrain.call("height_at",u+.5,v))-hh)>.23 or absf(float(terrain.call("height_at",u,v+.5))-hh)>.23:
					continue
				var factor:=size*_r(.43,.88)*(1.-.48*smoothstep(12.51,14.4,hh))
				var axis:=Basis(UP,_r(0.,TAU))*Basis.from_scale(Vector3(factor*1.2,factor,factor))
				var tint:=Color(.512,.729,.788).lerp(Color(.956,.916,.681),dry)
				var value:=_r(.73,.988)
				poses[2].append(Transform3D(axis,Vector3(u,hh,v)))
				colors[2].append(Color(tint.r*value,tint.g*value,tint.b*value))

func _populate(detail:Node3D,terrain:Node3D,gx:int,gz:int) -> void:
	var tile:=gx/64+gz/64*14
	_rng.seed=490669+tile*11467
	var poses:=[[],[],[]]
	var colors:=[[],[],[]]
	var width:=mini(64,CELLS-gx)
	# Plants come in islands of related colours, leaving most clearings open.
	for origin in (366 if gx<512 else 139):
		var ix:=gx+_rng.randi_range(0,width-1)
		var iz:=gz+_rng.randi_range(0,63)
		var k:=(ix+iz*STRIDE)*4
		var h:=_field[k]
		if h<10.9 or _field[k+1]>.079:
			continue
		var x:=ix*STEP+EDGE
		var z:=iz*STEP+EDGE
		var hot:=_field[k+2]
		var dx:=h-_field[k+4]
		var dz:=h-_field[k+STRIDE*4]
		var steep:=dx*dx+dz*dz
		var wet:=h<14.04
		var seam:=steep>2.91
		if not seam and not wet and _rng.randf()>.046+.15*hot:
			continue
		if not _free(x,z):
			continue
		if absf(x-154.)<32. and z< -82. and z> -161.:
			continue
		if absf(x+187.)<18. and z< -246. and z> -306.:
			continue
		var power:=_r(.72,1.06)
		var dry:=_r(.01,1.)
		var samples:=_rng.randi_range(2,5) if not seam else _rng.randi_range(1,3)
		for j in samples:
			var u:=x+_r(-4.3,4.3)
			var v:=z+_r(-3.8,3.8)
			if u<EDGE or u>1716. or v<EDGE or v>704.:
				continue
			var hh:=float(terrain.call("height_at",u,v))
			if hh<11.63 or float(terrain.call("trail_at",u,v))>.09:
				continue
			var xx:=(u-EDGE)/STEP
			var zz:=(v-EDGE)/STEP
			var a:=mini(int(xx),CELLS-1)
			var b:=mini(int(zz),SIDE-2)
			var c:=(a+b*STRIDE)*4
			# The normal is exactly that of the triangle under this anchor.
			var nx:=_field[c]-_field[c+4]
			var nz:=_field[c]-_field[c+STRIDE*4]
			if xx-a+zz-b>1.:
				var far:=_field[c+STRIDE*4+4]
				nx=_field[c+STRIDE*4]-far
				nz=_field[c+4]-far
			var normal:=Vector3(nx,STEP,nz).normalized()
			var kind:=0
			if normal.y>.805:
				if hh<13.51:
					kind=2 if _rng.randf()<.69 else 0
				elif _rng.randf() < (.59 if not seam else .38):
					kind=1
			var pos:=Vector3(u,hh,v)
			var axis:=Basis.IDENTITY
			var tone:=Color.WHITE
			if kind==0:
				if normal.y<.816:
					var contour:=normal.cross(UP).normalized()
					var dip:=contour.cross(normal).normalized()
					var s:=_r(.67,2.4)
					axis=Basis(contour*s,normal*_r(.087,.192),dip*_r(.27,.64))
					pos-=normal*.076
				else:
					var s:=_r(.16,.57) if hh<14.6 else _r(.27,1.09)
					axis=Basis(Quaternion(UP,normal))*Basis(UP,_r(0.,TAU))*Basis.from_scale(Vector3(s,s*.456,s*.872))
					pos-=normal*s*.049
				tone=Color(.795,.835,.919).lerp(Color(1.,.989,.93),dry)
				if normal.y<.816:
					tone=tone.darkened(.24)
			elif kind==1:
				var s:=_r(.45,1.31)
				axis=Basis(Quaternion(UP,normal))*Basis(UP,_r(0.,TAU))*Basis.from_scale(Vector3(s,.92*s,s))
				pos-=normal*s*.058
				tone=Color(.552,.774,.828).lerp(Color(1.,.93,.77),dry)
			else:
				var s:=_r(.38,.93)
				axis=Basis(UP,_r(0.,TAU))*Basis.from_scale(Vector3(s*1.4,s,s))
				tone=Color(.59,.805,.852).lerp(Color(1.,.902,.713),dry)
			var value:=power*_r(.89,1.)
			poses[kind].append(Transform3D(axis,pos))
			colors[kind].append(Color(tone.r*value,tone.g*value,tone.b*value))
	_banks(terrain,gx,gz,width,tile,poses,colors)
	for kind in 3:
		var rows:Array=poses[kind]
		if rows.is_empty():
			continue
		count[kind]+=rows.size()
		var mm:=MultiMesh.new()
		mm.transform_format=MultiMesh.TRANSFORM_3D
		mm.use_colors=true
		mm.mesh=_models[kind]
		mm.instance_count=rows.size()
		for q in rows.size():
			if kind==2:
				rows[q]=terrain.call("seat_grass",rows[q])
			mm.set_instance_transform(q,rows[q])
			mm.set_instance_color(q,colors[kind][q])
		if DisplayServer.get_name()=="headless":
			mm.set_meta("qa_transform",rows)
			mm.set_meta("qa_color",PackedColorArray(colors[kind]))
		var group:=MultiMeshInstance3D.new()
		group.name="%s_%03d"%[NAMES[kind],tile]
		group.multimesh=mm
		group.extra_cull_margin=1.5
		group.visibility_range_end=FAR[kind]
		if kind==2:
			group.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		detail.add_child(group)
