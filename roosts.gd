extends Node3D
## Landing branches grow from real tree poses. All branches in a woodland
## sector share one mesh and one collider. Only loaded branches move.
const UP:=Vector3.UP
const REST:=Vector3(3.38,.966,0.)
const BARK:=Color("#76503a")
const WOOD:=Color("#91623d")
const BOTANY:=preload("res://assets/forest/botany.gd")
const CELL:=16.
const SECTOR:=176.
var _terrain:Node3D
var _trees:Dictionary={}
var _bins:Dictionary={}
var _patches:Dictionary={}
var _sites:Array[Dictionary]=[]
var _active:Dictionary={}
var _mesh:ArrayMesh
var _wood:=PackedVector3Array()
var _rng:=RandomNumberGenerator.new()
var _time:=0.
var _wind:Node3D

func sites() -> Array[Dictionary]:
	return _sites

func nearby(at:Vector3,radius:float) -> Array[Dictionary]:
	var selected:Array[Dictionary]=[]
	var point:=Vector2(at.x,at.z)
	var first:=Vector2i(((point-Vector2.ONE*radius)/CELL).floor())
	var last:=Vector2i(((point+Vector2.ONE*radius)/CELL).floor())
	for x in range(first.x,last.x+1):
		for z in range(first.y,last.y+1):
			for site:Dictionary in _bins.get(Vector2i(x,z),[]):
				var p:Vector3=site.node.global_position
				if Vector2(p.x-at.x,p.z-at.z).length_squared()<=radius*radius:
					selected.append(site)
	return selected

func _cell(p:Vector3) -> Vector2i:
	return Vector2i(floori(p.x/CELL),floori(p.z/CELL))

func _ready() -> void:
	var start:=Time.get_ticks_msec()
	_terrain=get_node("../Terrain")
	_rng.seed=149773
	_craft()
	for owner_node:Node in [_terrain,get_node("../Forest")]:
		for batch in owner_node.get_children():
			if not batch is MultiMeshInstance3D or not batch.multimesh.has_meta("trunk_poses"):
				continue
			var species:=str(batch.name).get_slice("_",0)
			var small:=species in ["Juniper","Umbrella"]
			var fir:=species in ["Juniper","Fir"]
			var fraction:=.49 if species=="Juniper" else (.51 if small else 1.)
			for tr:Transform3D in batch.multimesh.get_meta("trunk_poses"):
				var cell:=_cell(tr.origin)
				if not _trees.has(cell):
					_trees[cell]=[]
				_trees[cell].append([tr,fraction,fir,species])
	for cell:Vector2i in _trees:
		var close:=PackedVector3Array()
		for x in range(-1,2):
			for z in range(-1,2):
				for item:Array in _trees.get(cell+Vector2i(x,z),[]):
					close.append(item[0].origin)
		for tree:Array in _trees[cell]:
			_candidate(tree[0],tree[1],tree[2],tree[3],close)
	for key:Vector2i in _patches:
		_commit(key,_patches[key])
	_patches.clear()
	_trees.clear()
	set_physics_process(false)
	var branches:=_sites.size()
	_ledges()
	print("ROOSTS_READY branches=",branches," ledges=",_sites.size()-branches," ms=",Time.get_ticks_msec()-start)

func _ledges() -> void:
	# The two surviving keystones and the unbroken highest wedge of the
	# outer ring. Both use the same local centres and divisions as the masonry.
	var terraces:=get_node_or_null("../Landmarks/terraces") as Node3D
	var ring:=get_node_or_null("../Landmarks/observatory") as Node3D
	if terraces:
		var level:=6.4+3.74*sin(8.*PI/17.)
		for x in [-6.,0.]:
			_ledge(terraces,Vector3(x,level,-9.6),"Свод Террас")
	if ring:
		_ledge(ring,Vector3(0,51.72,0),"Вершина Кольца")

func _ledge(ruin:Node3D,local:Vector3,label:String) -> void:
	var node:=Node3D.new()
	node.name="Ledge_%d"%_sites.size()
	add_child(node)
	node.global_transform=Transform3D(ruin.global_basis,ruin.to_global(local))
	var site:={"node":node,"heading":node.global_rotation.y,"kind":"ledge","label":label}
	_sites.append(site)
	var key:=_cell(node.position)
	if not _bins.has(key):
		_bins[key]=[]
	_bins[key].append(site)

func _candidate(tr:Transform3D,fraction:float,fir:bool,species:String,neighbours:PackedVector3Array) -> void:
	var base:=tr.origin
	if base.x< -669. or base.x>1680. or absf(base.z)>667.:
		return
	# A change to a distant stand must not reorient all subsequent limbs.
	_rng.seed=hash(Vector3i(roundi(base.x*100.),149773,roundi(base.z*100.)))
	var near_start:=Vector2(base.x,base.z-290.).length()<111.
	if not near_start and _rng.randf()>.26:
		return
	if absf(base.x-154.)<49. and absf(base.z+105.)<75.:
		return
	if absf(base.x+187.)<32. and absf(base.z+264.)<63.:
		return
	if Vector2(base.x+310.,base.z+410.).length()<44.:
		return
	if Vector2(base.x-1100.,base.z+146.).length()<32.:
		return
	var height:=tr.basis.y.length()*fraction
	if height<.504:
		return
	# Match the bent lower bole in botany.gd before branching outward.
	var grip:=Vector3(.075,3.98,-.079) if fir else Vector3(.133,3.19,-.135)
	var origin:=tr*(grip*fraction)
	var yaw:=_rng.randf_range(-PI,PI)
	# Author the launch spruce facing the open approach. It goes through
	# the same neighbour, terrain and controller checks as every other limb.
	if fir and Vector2(base.x+41.914,base.z-224.230).length()<.09:
		yaw=.75147
	for attempt in 5:
		var angle:=wrapf(yaw+attempt*2.399963,-PI,PI)
		var mount:=Transform3D(Basis(UP,angle),origin)
		var point:=mount*REST
		var forward:=-mount.basis.z
		if not _clear(point,forward,neighbours):
			continue
		var marker:=Node3D.new()
		marker.name="Bough_%05d"%_sites.size()
		marker.transform=Transform3D(mount.basis,point)
		add_child(marker)
		var label:="Ветка ели" if fir else ("Ветка берёзы" if species=="Silver" else "Ветка бука")
		var site:={"node":marker,"heading":angle,"kind":"branch","label":label}
		_sites.append(site)
		var cell:=_cell(point)
		if not _bins.has(cell):
			_bins[cell]=[]
		_bins[cell].append(site)
		var key:=Vector2i(floori(point.x/SECTOR),floori(point.z/SECTOR))
		if not _patches.has(key):
			_patches[key]=[]
		var species_data:=Color(1.,0.,.5) if species=="Silver" else (Color(0.,0.,0.) if fir else Color(0.,.5,0.))
		_patches[key].append([marker,mount,species_data])
		return

func _clear(point:Vector3,forward:Vector3,near:PackedVector3Array) -> bool:
	for other in near:
		var relative:=other-point
		var t:=clampf(relative.dot(forward),-9.,12.)
		var gap:=relative-forward*t
		if gap.x*gap.x+gap.z*gap.z<8.12:
			return false
	for step in [-9.,-6.,-3.,0.,3.,6.,9.,12.]:
		var q:=point+forward*float(step)
		if _terrain.surface_at(q.x,q.z)>point.y-1.68:
			return false
	return true

func _craft() -> void:
	var plant:=BOTANY.new()
	plant._begin(161561)
	var a:=Vector3.ZERO
	var b:=Vector3(.83,.43,.115)
	var c:=Vector3(1.69,.67,-.091)
	var d:=Vector3(2.42,.84,.025)
	var e:=Vector3(2.89,.94,0.)
	var f:=Vector3(3.99,.94,0.)
	plant._bole_segment(a,b,.173,.129,BARK,8)
	plant._bole_segment(b,c,.137,.098,BARK,7)
	_wood=plant.body_profile()
	plant._begin(161561)
	plant._mat.set_shader_parameter("branch",true)
	# Preserve the tested fork collision. Sweep a continuous visual surface
	# down to a straight section at x=3.38, r=26 mm under both feet.
	var line:=PackedVector3Array([a,Vector3(.34,.226,.083),b,Vector3(1.11,.55,.096),
			Vector3(1.41,.591,-.028),c,Vector3(1.98,.739,-.078),d,
			Vector3(2.62,.873,.018),Vector3(2.779,.915,.005),e,
			Vector3(2.969,.958,-.012),Vector3(3.043,.958,-.013),
			Vector3(3.129,.944,-.005),Vector3(3.203,.94,0.),
			Vector3(3.267,.94,0.),Vector3(3.494,.94,0.),
			Vector3(3.556,.94,0.),Vector3(3.712,.924,.021),
			Vector3(3.854,.919,.024),f,Vector3(4.17,1.02,-.018),Vector3(4.41,1.08,-.041)])
	var profile:=PackedFloat32Array([.192,.153,.142,.118,.121,.108,.086,.073,.056,
			.053,.042,.044,.036,.031,.028,.026,.026,.026,.024,.021,.022,.013,.004])
	plant.limb(line,profile,BARK,16)
	# Bud scars, coppice stubs and a small fork keep the grip clear.
	for j in [8,11,18,19]:
		var direction:=Vector3(.82,.48 if j%2==1 else -.53,-.68 if j%2==1 else .78).normalized()
		var root:=line[j]
		var length:=profile[j]*(1.69 if j!=11 else 2.19)
		var tip:=root+direction*length
		plant._tube(root,tip,profile[j]*.5,profile[j]*.169,BARK,8)
		plant._tube(tip,tip+direction*.002,profile[j]*.17,profile[j]*.132,WOOD,8,plant.TIMBER,true)
		if j==19:
			var sprout:=tip+direction*.081+Vector3.UP*.052
			plant._stem(tip,sprout,.006,.003,BARK,6)
			plant._spray(sprout,Vector3(.17,.067,.095),.071,-.64,Color("#658e4a"),plant.SPRIG)
			plant._spray(sprout,Vector3(.082,.154,-.073),.073,.85,Color("#50763d"),plant.SPRIG)
	for i in 6:
		var pos:=b.lerp(c,.13*i)
		var side:=1. if i%2==0 else -1.
		var tip:=pos+Vector3(.48+.09*i,.35+.08*i,side*(.43+.097*i))
		plant._stem(pos,tip,.054,.014,BARK,5)
		var stem:=Vector3(.46,.13,side*.52)
		plant._stem(tip,tip+stem*.87,.013,.002,BARK,5)
		plant._spray(tip,stem,.214,.94*sin(i),Color("#487336"),plant.SPRIG)
		for k in 3:
			var reach:=Vector3(.28,k*.098-.057,.18*side).rotated(UP,sin(i+k*3.)*1.17)
			plant._spray(tip+stem*(k+.19)*.213,reach,.144,1.09*cos(i+k*.91),Color("#64913d"),plant.SPRIG)
	plant._stem(Vector3(3.98,.94,0),Vector3(4.27,.87,.161),.023,.008,BARK,5)
	plant._shoot(Vector3(4.23,.87,.146),Vector3(.89,.11,.44),.35,Color("#b57837"),plant.SPRIG)
	plant._spray(f,Vector3(.544,.136,-.139),.214,.65,Color("#95ac4f"),plant.SPRIG)
	plant._spray(Vector3(4.23,.87,.146),Vector3(.293,.054,.182),.139,-.78,Color("#db9838"),plant.SPRIG)
	_mesh=plant._mesh(plant._main)

func _commit(key:Vector2i,items:Array) -> void:
	var mm:=MultiMesh.new()
	mm.transform_format=MultiMesh.TRANSFORM_3D
	mm.use_colors=true
	mm.use_custom_data=true
	mm.mesh=_mesh
	mm.instance_count=items.size()
	var faces:=PackedVector3Array()
	for i in items.size():
		var marker:Node3D=items[i][0]
		var mount:Transform3D=items[i][1]
		mm.set_instance_transform(i,mount)
		mm.set_instance_color(i,Color.WHITE)
		mm.set_instance_custom_data(i,items[i][2])
		marker.set_meta("branch",[mm,i,mount])
		faces.append_array(mount*_wood)
	var node:=MultiMeshInstance3D.new()
	node.name="Boughs_%d_%d"%[key.x,key.y]
	node.multimesh=mm
	node.extra_cull_margin=.41
	node.visibility_range_end=264.
	add_child(node)
	var body:=StaticBody3D.new()
	body.name="Forks_%d_%d"%[key.x,key.y]
	body.collision_mask=0
	var shape:=ConcavePolygonShape3D.new()
	shape.backface_collision=true
	shape.set_faces(faces)
	var hit:=CollisionShape3D.new()
	hit.shape=shape
	body.add_child(hit)
	add_child(body)

func set_occupied(node:Node3D,landed:bool) -> void:
	if not is_instance_valid(node) or not node.has_meta("branch"):
		return
	if not is_instance_valid(_wind):
		_wind=get_node_or_null("../Player/Wind") as Node3D
	var state:Dictionary=_active.get(node,{"load":0.,"goal":0.,"elapsed":0.})
	state.goal=1. if landed else 0.
	state.elapsed=0.
	_active[node]=state
	set_physics_process(true)

func _physics_process(dt:float) -> void:
	_time+=dt
	var gust:=Vector3(1.,.51,0.)
	if is_instance_valid(_wind):
		gust=_wind.prevailing_wind(_wind._seconds,_wind._storm)
	for marker:Node3D in _active.keys():
		var state:Dictionary=_active[marker]
		state.elapsed+=dt
		state.load=lerpf(state.load,state.goal,1.-exp(-dt*9.1))
		var data:Array=marker.get_meta("branch")
		var rest:Transform3D=data[2]
		var load_factor:float=state.load
		var moving:=rest
		if state.goal==0. and load_factor<.001:
			_active.erase(marker)
		else:
			var pulse:=sin(_time*2.97+rest.origin.x*.053)*.0021+sin(_time*5.2)*.00073
			pulse*=.34+.67*gust.y
			var landing:=.0039*sin(17.*state.elapsed)*exp(-4.3*state.elapsed)
			moving.basis=rest.basis*Basis(Vector3.BACK,load_factor*(-.0062+pulse-landing))
			var across:=gust.dot(rest.basis.z)
			moving.basis=moving.basis*Basis(UP,-.00039*across*load_factor)
		marker.transform=Transform3D(moving.basis,moving*REST)
		data[0].set_instance_transform(data[1],moving)
	if _active.is_empty():
		set_physics_process(false)
