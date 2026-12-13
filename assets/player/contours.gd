extends RefCounted
## Shape the tips in bind space. Both surfaces of a vane share offsets,
## so it stays closed when folded, gliding or seen from beneath.

var _finish := {}

func build(rig: Skeleton3D) -> void:
	for part: MeshInstance3D in rig.find_children("*", "MeshInstance3D", true, false):
		var id := str(part.name).get_slice(" |", 0)
		if id in ["03","04","05","06"]:
			_shape(part, id)
		if id in ["01","07","08","09","10","12"]:
			_exposure(part)
		if id == "01":
			_contours(part,rig)

func _exposure(part: MeshInstance3D) -> void:
	# Reserve highlight headroom on the pale bib, amber cere and ankles.
	# Keep these local to the instanced player and leave native glints alone.
	for i in part.mesh.get_surface_count():
		var base := part.get_active_material(i) as StandardMaterial3D
		if not base:
			continue
		if not _finish.has(base):
			var multiplier: Color
			match base.resource_name.get_slice(" |",0):
				"Mantle": multiplier = Color(.72,.728,.765)
				"Cere","Tarsus": multiplier = Color(.79,.71,.64)
				"Keratin": multiplier = Color(.84,.80,.77)
				"Pupil","Brow": multiplier = Color(.54,.55,.72)
				_: continue
			var local := base.duplicate(false) as StandardMaterial3D
			local.resource_name = base.resource_name
			local.albedo_color *= multiplier
			local.metallic_specular *= .63
			_finish[base] = local
		part.set_surface_override_material(i, _finish[base])

func _shape(part: MeshInstance3D, id: String) -> void:
	if part.mesh.get_surface_count()!=1 or part.skin==null:
		return
	var a := part.mesh.surface_get_arrays(0)
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
	var b: PackedInt32Array = a[Mesh.ARRAY_BONES]
	var w: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]
	if uv.size()!=v.size() or b.size()!=4*v.size():
		return
	var lift := PackedVector3Array()
	var pigments := PackedFloat32Array()
	var fan := PackedFloat32Array()
	for i in part.skin.get_bind_count():
		var joint := str(part.skin.get_bind_name(i))
		var primary := joint.begins_with("Primary.")
		var index := float(joint.get_slice(".",1))
		var side := 1. if joint.ends_with(".L") else -1.
		var phase := i*2.39 + 1.47*side
		var r := .5+.5*sin(phase)
		var offset := Vector3.ZERO
		if primary:
			# Preserve the long pointed second primary. Allow a shallow
			# slot between the exposed fingers and turn their ends up.
			var edge := 1.-smoothstep(2.,8.,index)
			offset = Vector3(side*(r-.55)*.008, .0036*sin(index*1.7)+.0045*edge, .006*(r-.5))
		elif joint.begins_with("Secondary."):
			offset = Vector3(.0018*side*cos(phase),.0025*sin(phase+.7),.009*(r-.5))
		lift.append(offset)
		pigments.append(r)
		fan.append(side if joint.begins_with("Fan.") else 0.)
	var variety := PackedVector2Array()
	var tail := id=="06"
	for i in v.size():
		var span := fposmod(uv[i].y*4.,1.)
		var tip := span*span
		var offset := Vector3.ZERO
		var seed := 0.
		var paddle := 0.
		for k in range(i*4,i*4+4):
			seed += w[k]*pigments[b[k]]
			offset += w[k]*lift[b[k]]
			paddle += w[k]*fan[b[k]]
		if tail:
			# Twelve rectrices share three joints; the middle joint's
			# complement gives the true distance from the centre pair.
			var ripple := sin(16.5*paddle+.64)
			offset = Vector3(.005*paddle, .0022*ripple, .012*paddle*paddle+.003*ripple)
			seed = .5+.5*ripple
		elif id!="03":
			offset *= .57
		v[i] += offset*tip
		variety.append(Vector2(seed,0.))
	a[Mesh.ARRAY_VERTEX]=v
	a[Mesh.ARRAY_TEX_UV2]=variety
	var result := ArrayMesh.new()
	result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,a)
	result.surface_set_material(0,part.mesh.surface_get_material(0))
	part.mesh=result

func _contours(body: MeshInstance3D, rig: Skeleton3D) -> void:
	# Fit the short contour feathers to the cylindrical UV grid of the
	# original skin, so each row inherits its own neck or chest weights.
	var source := body.mesh.surface_get_arrays(0)
	var p: PackedVector3Array = source[Mesh.ARRAY_VERTEX]
	var n: PackedVector3Array = source[Mesh.ARRAY_NORMAL]
	var tex: PackedVector2Array = source[Mesh.ARRAY_TEX_UV]
	var b: PackedInt32Array = source[Mesh.ARRAY_BONES]
	var w: PackedFloat32Array = source[Mesh.ARRAY_WEIGHTS]
	if p.size()!=65*89 or tex.size()!=p.size() or b.size()!=p.size()*4:
		return
	var grid := PackedInt32Array()
	grid.resize(p.size())
	grid.fill(-1)
	for i in tex.size():
		var row := roundi((tex[i].y-.0024414)/.0056263)
		var col := roundi(tex[i].x*64.)
		if row<0 or row>88 or col<0 or col>64:
			return
		grid[row*65+col]=i
	if grid.has(-1):
		return
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var uv := PackedVector2Array()
	var detail := PackedVector2Array()
	var joints := PackedInt32Array()
	var weights := PackedFloat32Array()
	var indices := PackedInt32Array()
	for row in range(18,76,3):
		for x in range(0,64,4):
			var seed := .5+.5*sin(row*2.35+x*3.79)
			var head := row<29
			var col := x + (2 if row%2==0 else 0)
			# Keep the orbital masks, beak corners and crown uninterrupted.
			if head and (col<21 or col>43) and row<24:
				continue
			var base := points.size()
			var height := lerpf(.0014,.0033,seed)*(.61 if head else 1.)
			var length := 5 if seed>.66 and not head else 4
			for j in length+1:
				var f := float(j)/length
				var half_width := (1.84+.32*seed)*(.77+.32*sin(f*PI))*(1.-.946*smoothstep(.57,1.,f))
				for lane:float in [-1.,0.,1.]:
					var u := float(col)+(seed-.5)*1.3*f+half_width*lane
					var left := (row+j)*65+posmod(floori(u),64)
					var a := grid[left]
					var c := grid[left+1]
					var ratio := u-floorf(u)
					var normal := n[a].lerp(n[c],ratio).normalized()
					var lateral := (p[c]-p[a]).normalized()
					var curve := height*(smoothstep(.0,.92,f)-.28*absf(lane)*(1.-f))
					var rise := curve-.0014*(1.-smoothstep(.0,.42,f))
					points.append(p[a].lerp(p[c],ratio)+normal*rise)
					normals.append((normal+.21*lateral*lane).normalized())
					uv.append(Vector2(minf(absf(u)/64.,1.),tex[a].y))
					detail.append(Vector2(seed,f))
					for k in range(a*4,a*4+4):
						joints.append(b[k])
						weights.append(w[k])
			var reverse := (points[base+1]-points[base]).cross(points[base+3]-points[base]).dot(normals[base])>0.
			for j in length:
				for k in 2:
					var i := base+j*3+k
					var l := i+3 if reverse else i+1
					var r := i+1 if reverse else i+3
					indices.append_array(PackedInt32Array([i,l,r,l,i+4,r]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=points
	arrays[Mesh.ARRAY_NORMAL]=normals
	arrays[Mesh.ARRAY_TEX_UV]=uv
	arrays[Mesh.ARRAY_TEX_UV2]=detail
	arrays[Mesh.ARRAY_BONES]=joints
	arrays[Mesh.ARRAY_WEIGHTS]=weights
	arrays[Mesh.ARRAY_INDEX]=indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	mesh.surface_set_material(0,body.get_active_material(0))
	var tufts := MeshInstance3D.new()
	tufts.name="16 | Neck and breast contours"
	tufts.mesh=mesh
	tufts.skin=body.skin
	tufts.skeleton=NodePath("..")
	tufts.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	tufts.extra_cull_margin=.46
	rig.add_child(tufts)
