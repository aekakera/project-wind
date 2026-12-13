extends Node3D
## Wind-sculpted basalt shelves. All queries work before _ready(), in world metres.
## The source of truth is the uncompressed float grid inside the native Image.
## The same diagonal is used by height queries, collision, and rendered geometry.
const HALF_SIZE := 704.0
const GRID := 513
const CELLS := 512
const STEP := 2.75
const TILE := 64
const EAST_CELLS := 368
const WIDTH := CELLS + EAST_CELLS
const STRIDE := WIDTH + 1
const X_MIN := -704.0
const X_MAX := 1716.0
const Z_MIN := -704.0
const Z_MAX := 704.0
const EXTENSION := preload("res://assets/terrain/east.res")
const SEA := 12.0
const PASS := Vector2(650,96)
const PASS_ROAD := [
	Vector2(488,128),Vector2(529,135),Vector2(563,127),Vector2(590,109),
	Vector2(615,109),PASS,Vector2(668,103),Vector2(686,125),Vector2(704,132)
]
const FALLS := [Vector4(154, -104, 84, 11), Vector4(-187, -264, 55, 5)]
const PROFILE := preload("res://assets/terrain/shelves.res")
const ESCARPMENTS := preload("res://assets/terrain/escarpments.res")
const LAND := preload("res://assets/terrain/shelf.gdshader")
const WATER := preload("res://assets/terrain/water.gdshader")
const CURRENT := preload("res://assets/terrain/flow.res")
const BREEZE := preload("res://assets/terrain/breeze.webp")
const RIFFLES := preload("res://assets/terrain/riffles.gd")
const WAKE_TICK := .02
const WAKE_PERIODS := 16
const WAKE_NAMES := [&"wake_a",&"wake_b",&"wake_c",&"wake_d"]
const FLORA := preload("res://assets/terrain/flora.gd")
const FRINGES:=preload("res://assets/terrain/fringes.gd")
const RELICS := preload("res://assets/terrain/submerged.gd")

var _field := PROFILE.get_data().to_float32_array()
var _atlas := _stitch()
var _ground := ShaderMaterial.new()
var _flow := ShaderMaterial.new()
var _current := CURRENT.get_data()
var _riffles := RIFFLES.new()
var _ripple_samples := PackedVector4Array()
var _ripple_output := PackedVector4Array()
var _ripple_carry := 0.
var _ripple_last := Vector4.ZERO
var _ripple_cursor := 0
var _seam_indices := PackedInt32Array()

func _stitch() -> PackedFloat32Array:
	# Two independent bakes share the exact same edge. Concatenate once before
	# _ready so edge normals, terrain queries and paths see both neighbours.
	var east := EXTENSION.get_data().to_float32_array()
	var atlas := PackedFloat32Array()
	var hills:=ESCARPMENTS.get_data().to_float32_array()
	for row in GRID:
		atlas.append_array(_field.slice(row*GRID*4,(row+1)*GRID*4))
		atlas.append_array(east.slice((row*(EAST_CELLS+1)+1)*4,(row+1)*(EAST_CELLS+1)*4))
		for i in GRID:
			atlas[4*(i+row*STRIDE)]=hills[i+row*GRID]
	_sculpt_pass(atlas)
	_incise(atlas)
	for fall:Vector4 in FALLS:
		_shape_basin(atlas,fall)
	return atlas

# Erosion changes the actual bedrock. The same continuous ridges cast
# shadows, occlude the camera and meet the talus. No cliff props.
func _incise(atlas:PackedFloat32Array)->void:
	var original:=atlas.duplicate()
	var stone:=FastNoiseLite.new()
	stone.seed=4139711
	stone.frequency=.049
	stone.fractal_octaves=3
	stone.fractal_gain=.44
	var changed:=0
	for row in range(2,CELLS-1):
		var z:=row*STEP-HALF_SIZE
		for i in range(2,WIDTH-1):
			var k:=(i+row*STRIDE)*4
			var h:=original[k]
			if h<17. or original[k+1]>.005:continue
			var a:=original[k+4]-original[k-4]
			var b:=original[k+4*STRIDE]-original[k-4*STRIDE]
			var slope2:=(a*a+b*b)/(4.*STEP*STEP)
			if slope2<.87:continue
			var x:=i*STEP-HALF_SIZE
			if (absf(x-154.)<31. and z>-164. and z< -101.) or (absf(x+187.)<17. and z>-306. and z< -261.):continue
			# Cut into the face. The flight corridor remains at least as
			# open as before, including at a vertical spillway.
			var relief:=stone.get_noise_3d(x,h*.208,z)
			var vein:=1.-minf(1.,absf(stone.get_noise_3d(x*1.72+22.,h*.39,z*1.72))*4.3)
			var joint:=.081*h+.019*x-.009*z+relief*.28
			var shelf:=smoothstep(.08,.38,fposmod(joint,1.))*(1.-smoothstep(.54,.91,fposmod(joint,1.)))
			var strength:=smoothstep(.87,5.75,slope2)*smoothstep(17.,25.,h)
			var depth:=minf(10.3,1.68*sqrt(slope2))
			var cut:=.46-.61*relief+.36*vein*vein+.22*shelf
			atlas[k]=h-depth*clampf(cut,.02,1.14)*strength
			changed+=1
	print("BEDROCK vertices=",changed)

# Resculpt the shoulders without touching the actual spillway or moving
# the watershed. Banks are asymmetric even at the two ends of the pool.
func _shape_basin(atlas:PackedFloat32Array,f:Vector4)->void:
	var length:=55. if f.w>9. else 39.
	var width:=2.35*f.w+2.
	var origin:=Vector2(f.x,f.y)
	for j in range(floori((f.y-length-6.+HALF_SIZE)/STEP),ceili((f.y+HALF_SIZE)/STEP)):
		for i in range(floori((f.x-width-5.+HALF_SIZE)/STEP),ceili((f.x+width+5.+HALF_SIZE)/STEP)):
			var q:=Vector2(i,j)*STEP-Vector2.ONE*HALF_SIZE-origin
			var k:=(i+j*STRIDE)*4
			var r:=-q.y/length
			var rock:=.41*sin(q.x*.68+q.y*.23)+.32*sin(q.y*.91-q.x*.11)+.28*sin(q.x*.34-q.y*.37)
			var arm:=q.x+f.w*(.18*sin(r*7.7)+.09*sin(r*11.))+.97*rock
			var half_span:=f.w*(.83+.73*exp(-pow((r-.536)*4.17,2.))+.074*sin(21.*r))
			var lateral:=absf(arm)-half_span
			var end:=(r-.872)*length+arm*arm*.24/f.w+1.6*rock
			var gap:=maxf(lateral,end)+.36*maxf(0.,2.8-absf(lateral-end))
			var ridge:=maxf(0.,rock)*smoothstep(1.,6.,gap)*2.1
			var height:=f.z+clampf(gap*(.43+.139*sin(q.x*.49+q.y*.27))+rock*.43,-2.62,3.54)+ridge
			var guard:=minf(width-absf(q.x),length+q.y)
			# Retain a continuous dry rim around all three closed sides.
			if atlas[k]>f.z-6.:
				var weight:=smoothstep(3.,16.,-q.y)*smoothstep(0.,4.7,guard)
				atlas[k]=lerpf(atlas[k],height,weight)

# Local relief stamps in the native grid. The chart, tree roots, reflected
# shoreline, render mesh and physical colliders all see the same surface.
func _spur(atlas:PackedFloat32Array,centre:Vector2,radii:Vector2,angle:float,rise:float) -> void:
	var reach:=maxf(radii.x,radii.y)*1.32
	var axis:=Vector2.from_angle(angle)
	var normal:=axis.orthogonal()
	for j in range(ceili((centre.y-reach+HALF_SIZE)/STEP),floori((centre.y+reach+HALF_SIZE)/STEP)+1):
		for i in range(ceili((centre.x-reach+HALF_SIZE)/STEP),mini(CELLS,floori((centre.x+reach+HALF_SIZE)/STEP)+1)):
			var k:=(i+j*STRIDE)*4
			if atlas[k]<19. or atlas[k+1]>.01:
				continue
			var offset:=Vector2(i*STEP-HALF_SIZE,j*STEP-HALF_SIZE)-centre
			var along:=offset.dot(axis)
			var side:=offset.dot(normal)+1.88*sin(along*.138)+1.1*cos(along*.271)
			var r:=Vector2(along/radii.x,side/radii.y).length()+.14*(atlas[k+3]-.5)
			var shoulder:=(1.-smoothstep(.42,1.08,r))*.62+(1.-smoothstep(.15,.83,r))*.38
			atlas[k]+=rise*shoulder*(.915+.085*sin(along*.21+side*.061))

func _sculpt_pass(atlas:PackedFloat32Array) -> void:
	# Divergent spurs leave a low pass between two combs of basalt.
	_spur(atlas,Vector2(582,48),Vector2(86,24),-.43,34.)
	_spur(atlas,Vector2(612,53),Vector2(42,14),-.53,18.)
	_spur(atlas,Vector2(616,170),Vector2(76,29),-.45,27.)
	_spur(atlas,Vector2(534,195),Vector2(52,16),-.47,25.)
	_spur(atlas,Vector2(480,62),Vector2(67,21),-.48,16.)
	# Lower ribs lead the eye from the terraces to the western tarn.
	_spur(atlas,Vector2(-344,168),Vector2(69,19),.52,18.)
	_spur(atlas,Vector2(-324,191),Vector2(45,12),.47,12.)
	_spur(atlas,Vector2(-362,46),Vector2(73,24),-.77,24.)
	_spur(atlas,Vector2(288,-360),Vector2(61,14),-.63,24.)
	_spur(atlas,Vector2(309,-334),Vector2(44,18),-.58,15.)
	# A bridle path joins the former dead end at the western edge of the
	# eastern bake. Stop exactly at the seam and retain the original ford.
	for j in range(279,315):
		for i in range(428,CELLS):
			var p:=Vector2(i*STEP-HALF_SIZE,j*STEP-HALF_SIZE)
			var k:=(i+j*STRIDE)*4
			var gap:=p.distance_to(PASS)
			var distance:=INF
			for n in range(1,PASS_ROAD.size()):
				var q:=Geometry2D.get_closest_point_to_segment(p,PASS_ROAD[n-1],PASS_ROAD[n])
				distance=minf(distance,q.distance_to(p))
			var trail:=1.-smoothstep(.75,4.24,distance+.21*sin(p.x*1.03))
			trail*=smoothstep(478.,519.,p.x)*smoothstep(4.,11.,gap)
			atlas[k+1]=maxf(atlas[k+1],trail)
			atlas[k+2]*=smoothstep(2.,8.,distance)*smoothstep(11.,19.,gap)
			atlas[k]=lerpf(133.5,atlas[k],smoothstep(14.,27.,gap))
			atlas[k]-=.083*trail*smoothstep(14.,19.,gap)*(1.-smoothstep(695.,704.,p.x))
	# Extend the climbing path across the old campsite to the ring.
	for j in range(115,132):
		for i in range(140,153):
			var p:=Vector2(i*STEP-HALF_SIZE,j*STEP-HALF_SIZE)
			var k:=(i+j*STRIDE)*4
			var gap:=p.distance_to(Geometry2D.get_closest_point_to_segment(p,Vector2(-306,-390),Vector2(-295,-345)))
			atlas[k+1]=maxf(atlas[k+1],1.-smoothstep(.8,3.8,gap))

func height_at(x: float,z: float) -> float:
	return _sample(x,z,0)

func trail_at(x: float,z: float) -> float:
	return _sample(x,z,1)

func forest_at(x: float,z: float) -> float:
	return _sample(x,z,2)

func _sample(x: float,z: float,channel: int) -> float:
	var a := clampf((x+HALF_SIZE)/STEP,0.0,float(WIDTH))
	var b := clampf((z+HALF_SIZE)/STEP,0.0,float(CELLS))
	var i := mini(int(a),WIDTH-1)
	var j := mini(int(b),CELLS-1)
	var k := 4*(i+j*STRIDE)+channel
	a -= i
	b -= j
	if a+b <= 1.0:
		return _atlas[k]*(1.0-a-b)+_atlas[k+4]*a+_atlas[k+STRIDE*4]*b
	return _atlas[k+4+STRIDE*4]*(a+b-1.0)+_atlas[k+4]*(1.0-b)+_atlas[k+STRIDE*4]*(1.0-a)

# Seat an upright tuft on a local support plane. Only its horizontal axes
# acquire a vertical component; the plants still grow and sway upwards.
# Sample once when the habitat is built, never in the render loop.
func seat_grass(pose:Transform3D) -> Transform3D:
	var centre:=pose.origin
	var height:=pose.basis.y.length()
	var radius:=.74*pose.basis.x.length()
	var width:=1.
	for attempt in 7:
		var r:=radius*width
		var l:=height_at(centre.x-r,centre.z)-centre.y
		var h:=height_at(centre.x+r,centre.z)-centre.y
		var a:=height_at(centre.x,centre.z-r)-centre.y
		var b:=height_at(centre.x,centre.z+r)-centre.y
		var gx:=(h-l)/(2.*r)
		var gz:=(b-a)/(2.*r)
		var bend_x:=(h+l)*.5
		var bend_z:=(a+b)*.5
		var bend:=maxf(absf(bend_x),absf(bend_z))
		var settle:=maxf(0.,-bend_x)+maxf(0.,-bend_z)
		var d:=r*.70710678
		for delta:Vector2 in [Vector2(-d,-d),Vector2(-d,d),Vector2(d,-d),Vector2(d,d)]:
			var err:=height_at(centre.x+delta.x,centre.z+delta.y)-centre.y-delta.x*gx-delta.y*gz
			bend=maxf(bend,absf(err))
			settle=maxf(settle,-err)
		# Tighten only the outliers crossing the rim of a shelf instead of
		# pushing an entire patch below ground to bury one loose stem.
		if attempt<6 and (bend>.095*height or (gx*gx+gz*gz)*width*width>.66):
			width*=.58
			continue
		var lateral:=pose.basis.x*width
		var longitudinal:=pose.basis.z*width
		lateral.y=gx*lateral.x+gz*lateral.z
		longitudinal.y=gx*longitudinal.x+gz*longitudinal.z
		pose.basis=Basis(lateral,pose.basis.y,longitudinal)
		pose.origin.y-=maxf(0.,settle-.046*height)+.014*height
		break
	return pose

func is_ford(x: float,z: float) -> bool:
	var west := absf(z+150.)<=3.9 and absf(x+47.)<=32.
	var east := absf(z-286.)<=3.9 and absf(x-1433.)<=19.
	return (west or east) and height_at(x,z)>=SEA-.22

func _river(z: float, channel: int) -> float:
	var tz := clampf((z+HALF_SIZE)/STEP,0.0,float(CELLS))
	var j := mini(int(tz),CELLS-1)
	var k := (GRID*GRID+j)*4+channel
	return lerpf(_field[k],_field[k+4],tz-j)

func river_center(z: float) -> float:
	return _river(z,0)

## Nominal half-width of the main channel, excluding pools and tributaries.
func river_width(z: float) -> float:
	return _river(z,1)

func water_level(_z: float) -> float:
	return SEA

func water_at(x: float,z: float) -> float:
	for f: Vector4 in FALLS:
		var depth := 46.0 if f.w>9.0 else 30.0
		if z<=f.y and z>=f.y-depth-9.0 and absf(x-f.x)<f.w*2.35+2.0:
			return f.z
	return SEA

# Surface velocity in world X/Z metres per second. A compact signed atlas
# follows both watersheds, not a single guessed direction. The same field
# drives the shader and the spatial mix, on the same diagonal as height_at.
func _current_cell(k: int) -> Vector2:
	return Vector2(int(_current[k*2])-128,int(_current[k*2+1])-128)*.02

func _feeder(x:float,z:float,f:Vector4) -> Vector2:
	var speed:=.32+2.08*(1.-smoothstep(0.,32.,f.y-z))
	return Vector2(clampf((f.x-x)*.028,-.42,.42),speed)

func water_current(x: float,z: float) -> Vector2:
	if x<X_MIN or z<Z_MIN or x>X_MAX or z>Z_MAX or not is_water(x,z):
		return Vector2.ZERO
	if water_at(x,z)>SEA:
		return _feeder(x,z,FALLS[0] if x>0. else FALLS[1])
	var a := (x+HALF_SIZE)/STEP
	var b := (z+HALF_SIZE)/STEP
	var i := mini(int(a),WIDTH-1)
	var j := mini(int(b),CELLS-1)
	var k := i+j*STRIDE
	a -= i
	b -= j
	if a+b<=1.:
		return _current_cell(k)*(1.-a-b)+_current_cell(k+1)*a+_current_cell(k+STRIDE)*b
	return _current_cell(k+STRIDE+1)*(a+b-1.)+_current_cell(k+1)*(1.-b)+_current_cell(k+STRIDE)*(1.-a)

# Interpreted identically by the water material and spatial sound:
# (world X, Y, Z, planar speed), 80/160/240/320 milliseconds ago.
func wake_trail() -> PackedVector4Array:
	return _ripple_output

# Resample the actual flight arc at a fixed 50 Hz. Four interpolated
# look-backs linger in the water for .32 s after the bird pulls away.
# No wake from a pause, teleport, standalone map or an inactive camera.
func track_ripples(focus:Vector3,velocity:Vector3,delta:float) -> void:
	var point:=Vector4(focus.x,focus.y,focus.z,Vector2(velocity.x,velocity.z).length())
	var diff:=Vector3(_ripple_last.x,_ripple_last.y,_ripple_last.z)-focus
	if _ripple_samples.is_empty() or delta<=0. or delta>.16 or diff.length()>maxf(2.5,delta*115.):
		_ripple_output.resize(4)
		_ripple_samples.resize(WAKE_PERIODS+1)
		_ripple_samples.fill(point)
		_ripple_cursor=0
		_ripple_last=point
		_ripple_carry=0.
	else:
		var dt:=WAKE_TICK-_ripple_carry
		while dt<=delta+.00000001:
			_ripple_cursor=(_ripple_cursor+1)%(WAKE_PERIODS+1)
			_ripple_samples[_ripple_cursor]=_ripple_last.lerp(point,minf(dt/delta,1.))
			dt+=WAKE_TICK
		_ripple_carry=clampf(delta+WAKE_TICK-dt,0.,WAKE_TICK)
		_ripple_last=point
	for i in 4:
		var a:=posmod(_ripple_cursor-4*(i+1),WAKE_PERIODS+1)
		var b:=(a+1)%(WAKE_PERIODS+1)
		_ripple_output[i]=_ripple_samples[a].lerp(_ripple_samples[b],_ripple_carry/WAKE_TICK)
		_flow.set_shader_parameter(WAKE_NAMES[i],_ripple_output[i])

func surface_at(x: float,z: float) -> float:
	return maxf(height_at(x,z),water_at(x,z))

func is_water(x: float,z: float) -> bool:
	return height_at(x,z) < water_at(x,z)

# Reject a dangling foot on any side, including at a convex ridge where
# the centre normal alone looks horizontal. Shared by both watersheds.
func supports_stone(p:Vector2,r:float)->bool:
	var h:=height_at(p.x,p.y)
	var level:=water_at(p.x,p.y)
	for j in 8:
		var foot:=p+Vector2.from_angle(j*PI*.25)*r
		if absf(height_at(foot.x,foot.y)-h)>.79*r:return false
		if water_at(foot.x,foot.y)!=level:return false
	return true

func _ready() -> void:
	var start := Time.get_ticks_msec()
	_ground.shader=LAND
	preload("res://assets/terrain/gouache.gd").bind(_ground)
	preload("res://assets/terrain/gouache.gd").mineral(_ground)
	_flow.shader=WATER
	# The water shader traces a short reflection ray against the same stitched
	# elevations that drive terrain, collision and the chart. R16F preserves
	# metre units without a second 3D viewport or any screen-space readback.
	var heights:=Image.create_from_data(STRIDE,GRID,false,Image.FORMAT_RGBAF,_atlas.to_byte_array())
	heights.convert(Image.FORMAT_RH)
	var field_texture:=ImageTexture.create_from_image(heights)
	_flow.set_shader_parameter("eroded_surface",field_texture)
	var ripple_image:=BREEZE.duplicate() as Image
	ripple_image.generate_mipmaps()
	_flow.set_shader_parameter("breeze",ImageTexture.create_from_image(ripple_image))
	_ground.set_shader_parameter("eroded_surface",field_texture)
	# Rebuild with assets/terrain/source/bake_contact.gd after moving trees
	# or changing the escarpments. The native image stores a single channel.
	if ResourceLoader.exists("res://assets/terrain/contact.res"):
		var occlusion:=ResourceLoader.load("res://assets/terrain/contact.res","Image",ResourceLoader.CACHE_MODE_IGNORE) as Image
		occlusion.generate_mipmaps()
		_ground.set_shader_parameter("shelter",ImageTexture.create_from_image(occlusion))
	_seam_indices=_grid_indices(TILE,TILE)
	for j in range(0,CELLS,TILE):
		for i in range(0,WIDTH,TILE):
			_tile(i,j)
	_horizon()
	for f: Vector4 in FALLS:
		_waterfall(f)
	FLORA.new().plant(self,_field)
	RELICS.new().build(self)
	FRINGES.new().build(self,_atlas)
	_riffles.finish(get_node("Fringes"))
	print("TERRAIN_READY tiles=112 step=2.75m ms=",Time.get_ticks_msec()-start)

func _grid_indices(nx: int,nz: int) -> PackedInt32Array:
	var ids := PackedInt32Array()
	ids.resize(nx*nz*6)
	var k := 0
	for j in nz:
		for i in nx:
			var a := (nx+1)*j+i
			ids[k]=a
			ids[k+1]=a+1
			ids[k+2]=a+nx+1
			ids[k+3]=a+1
			ids[k+4]=a+nx+2
			ids[k+5]=a+nx+1
			k+=6
	return ids

func _mesh(label: String,v: PackedVector3Array,n: PackedVector3Array,c: PackedColorArray,idx: PackedInt32Array,mat: Material,shadow: bool,flow:=PackedVector2Array(),bed:=PackedVector2Array()) -> MeshInstance3D:
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = v
	arrays[Mesh.ARRAY_NORMAL] = n
	arrays[Mesh.ARRAY_COLOR] = c
	arrays[Mesh.ARRAY_INDEX] = idx
	if not flow.is_empty():
		arrays[Mesh.ARRAY_TEX_UV]=flow
	if not bed.is_empty():
		arrays[Mesh.ARRAY_TEX_UV2]=bed
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	mesh.surface_set_material(0,mat)
	var obj := MeshInstance3D.new()
	obj.name=label
	obj.mesh=mesh
	if not shadow:
		obj.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(obj)
	return obj

func _tile(x0: int,z0: int) -> void:
	var nx := mini(TILE,WIDTH-x0)
	var count := (nx+1)*(TILE+1)
	var indices := _seam_indices if nx==TILE else _grid_indices(nx,TILE)
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var col := PackedColorArray()
	v.resize(count)
	n.resize(count)
	col.resize(count)
	var p := 0
	var min_h := INF
	for j in range(z0,z0+TILE+1):
		for i in range(x0,x0+nx+1):
			var k := (i+j*STRIDE)*4
			var h := _atlas[k]
			min_h=minf(h,min_h)
			v[p]=Vector3(i*STEP-HALF_SIZE,h,j*STEP-HALF_SIZE)
			var dx := _atlas[k-4 if i>0 else k]-_atlas[k+4 if i<WIDTH else k]
			var dz := _atlas[k-4*STRIDE if j>0 else k]-_atlas[k+4*STRIDE if j<CELLS else k]
			n[p]=Vector3(dx,2.0*STEP,dz).normalized()
			col[p]=Color(_atlas[k+1],_atlas[k+2],_atlas[k+3],1.0)
			p+=1
	var land := _mesh("Shelf_%03d_%03d"%[x0,z0],v,n,col,indices,_ground,true)
	var floor_body := StaticBody3D.new()
	floor_body.name="Bedrock"
	floor_body.collision_mask=0
	var hit := CollisionShape3D.new()
	hit.shape=land.mesh.create_trimesh_shape()
	land.add_child(floor_body)
	floor_body.add_child(hit)
	if min_h>SEA+0.15:
		return
	# Keep only wet cells, so the water doesn't consume fill rate far inland.
	var wet := PackedInt32Array()
	for k in range(0,indices.size(),3):
		var a := indices[k]
		var b := indices[k+1]
		var d := indices[k+2]
		if minf(v[a].y,minf(v[b].y,v[d].y))<SEA+0.15:
			wet.append(a)
			wet.append(b)
			wet.append(d)
	if wet.is_empty():
		return
	# True signed depth, including negative values at dry corners. Interpolating
	# across the same three vertices avoids a bright line up sheer banks.
	var flow:=PackedVector2Array()
	var bed:=PackedVector2Array()
	flow.resize(count)
	bed.resize(count)
	for k in count:
		var site:=x0+k%(nx+1)+(z0+k/(nx+1))*STRIDE
		flow[k]=_current_cell(site)
		var depth:=SEA-v[k].y
		bed[k]=Vector2(depth,1.)
		col[k]=Color(0,0,0,0)
		if depth>-.12 and depth<.42:
			col[k]=_riffles.mark(self,site%STRIDE,site/STRIDE)
		v[k].y=SEA
		n[k]=Vector3.UP
	_mesh("Channel_%03d_%03d"%[x0,z0],v,n,col,wet,_flow,false,flow,bed)

func _clip_edge(poly:PackedVector2Array,axis:int,value:float,sign_in:float) -> PackedVector2Array:
	var result:=PackedVector2Array()
	if poly.is_empty():
		return result
	var previous:=poly[-1]
	var a:=(previous[axis]-value)*sign_in
	for q in poly:
		var b:=(q[axis]-value)*sign_in
		if a*b<0.:
			result.append(previous.lerp(q,a/(a-b)))
		if b>=0.:
			result.append(q)
		previous=q
		a=b
	return result

func _waterfall(f: Vector4) -> void:
	# A broad pool feeds a waterfall with a rounded lip and an accelerating descent.
	var depth := 46.0 if f.w>9.0 else 30.0
	var span := f.w*2.35+2.0
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var col := PackedColorArray()
	var flow:=PackedVector2Array()
	var bed:=PackedVector2Array()
	# Reuse the exact terrain diagonal, clipping only the end faces to
	# water_at()'s rectangle. A separate coarse grid lost over a metre of
	# bank depth at some corners, exposing foam detached from the shore.
	var bounds:=Rect2(f.x-span,f.y-depth-9.,2.*span,depth+9.)
	var upper_idx:=PackedInt32Array()
	for j in range(floori((bounds.position.y+HALF_SIZE)/STEP),ceili((bounds.end.y+HALF_SIZE)/STEP)):
		for i in range(floori((bounds.position.x+HALF_SIZE)/STEP),ceili((bounds.end.x+HALF_SIZE)/STEP)):
			var corner:=Vector2(i,j)*STEP-Vector2(HALF_SIZE,HALF_SIZE)
			var east:=corner+Vector2(STEP,0.)
			var south:=corner+Vector2(0.,STEP)
			var diagonal:=corner+Vector2(STEP,STEP)
			for poly:PackedVector2Array in [PackedVector2Array([corner,east,south]),PackedVector2Array([east,diagonal,south])]:
				if not bounds.has_point(corner) or not bounds.has_point(diagonal):
					poly=_clip_edge(poly,0,bounds.position.x,1.)
					poly=_clip_edge(poly,1,bounds.position.y,1.)
					poly=_clip_edge(poly,0,bounds.end.x,-1.)
					poly=_clip_edge(poly,1,bounds.end.y,-1.)
				if poly.size()<3:
					continue
				var offset:=v.size()
				for q in poly:
					v.append(Vector3(q.x,f.z,q.y))
					n.append(Vector3.UP)
					col.append(Color(0,0,0,1))
					flow.append(_feeder(q.x,q.y,f))
					bed.append(Vector2(f.z-height_at(q.x,q.y),smoothstep(.35,6.8,f.y-q.y)))
				for k in range(1,poly.size()-1):
					if absf((poly[k]-poly[0]).cross(poly[k+1]-poly[0]))>.000001:
						upper_idx.append(offset)
						upper_idx.append(offset+k)
						upper_idx.append(offset+k+1)
	_mesh("HeadPool",v,n,col,upper_idx,_flow,false,flow,bed)
	flow.clear()
	bed.clear()
	v.clear()
	n.clear()
	col.clear()
	# Two nested ribbons, both falling from the same rim under gravity.
	# Follow the measured wet opening at each lip and at the foot of the
	# cliff. The west and east banks are not symmetric. All positions, even
	# with the shader's motion, stay inside controller._flight_floor().
	var back:=f.w<9.
	var lip_shift:=.11 if back else -.17
	var foot_shift:=1.33 if back else -1.19
	var lip_span:=4.23 if back else 11.16
	var foot_span:=4.49 if back else 10.36
	var duration:=sqrt(2.*(f.z-SEA+1.4)/9.81)
	var idx:=PackedInt32Array()
	for layer in 2:
		var rear:=layer==0
		var base:=v.size()
		for j in 49:
			var t:=j/48.
			var slide:=smoothstep(.085,.97,t)
			var center:=lerpf(lip_shift,foot_shift,slide)
			var reach:=lerpf(lip_span,foot_span,slide)*(1.-.137*sin(PI*t))
			if rear:
				reach*=.80
			for i in 57:
				var u:=i/28.-1.
				var width:=center+reach*u
				width+=t*(.092*sin(u*8.14+t*2.7)+.073*sin(u*17.7-t*1.6))
				var x:=f.x+width
				var y:=f.z-(f.z-SEA+1.4)*t*t
				var run:=(10.57 if rear else 12.21)
				run+=sin(u*6.2+.49)*.436+.176*cos(u*18.7-.85)
				var z:=f.y+run*t
				v.append(Vector3(x,y,z))
				n.append(Vector3(0,run,2.*t*(f.z-SEA)).normalized())
				col.append(Color(.5,1.,t,absf(u)))
				flow.append(Vector2(f.w*u,t))
				bed.append(Vector2(-f.w if rear else f.w,duration))
		for k in _grid_indices(56,48):
			idx.append(k+base)
	_mesh("Spillway",v,n,col,idx,_flow,false,flow,bed)

func _horizon() -> void:
	# Stitch successively coarser rings around the full rectangle, not the old east edge.
	# The first ring uses the playable grid's vertices exactly; no daylight cracks.
	const RINGS := 32
	const LOOP := 2*(WIDTH+CELLS)
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var col := PackedColorArray()
	var ids := PackedInt32Array()
	var noise := FastNoiseLite.new()
	noise.seed=314239
	noise.frequency=.0024
	noise.fractal_octaves=4
	for j in RINGS+1:
		var s := j/float(RINGS)
		var reach := 1320.0*pow(s,1.43)
		for edge in 4:
			var length := WIDTH if edge%2==0 else CELLS
			for i in length:
				var a := -1.0+2.0*i/float(length)
				var dir := Vector2(a,-1)
				if edge==1: dir=Vector2(1,a)
				if edge==2: dir=Vector2(-a,1)
				if edge==3: dir=Vector2(-1,-a)
				var sx := (X_MIN+i*STEP) if edge==0 else (X_MAX-i*STEP if edge==2 else (X_MAX if edge==1 else X_MIN))
				var sz := (Z_MIN+i*STEP) if edge==1 else (Z_MAX-i*STEP if edge==3 else (Z_MIN if edge==0 else Z_MAX))
				var x := sx+dir.x*reach
				var z := sz+dir.y*reach
				var w := noise.get_noise_2d(x,z)
				var src := height_at(sx,sz)
				var band := clampf(w*.83+.53,0.0,1.0)
				var tier := lerpf(band*4.,floorf(band*4)+smoothstep(.25,.98,fmod(band*4,1.0)),.29)
				var y := 44.0+tier*19.0+sin(s*7.5)*14.0+s*34.0+w*23.0
				var ridge := noise.get_noise_2d(x*.49-41,z*.53+74)
				var serration:=noise.get_noise_2d(x*1.78+18.,z*1.51+47.)
				var crest:=pow(1.-minf(1.,absf(serration)),2.55)
				var alpine := 138.+(1.-sqrt(.016+ridge*ridge))*115.+w*131.+43.*sin(.006*x+.004*z)
				alpine+=crest*(39.+62.*smoothstep(-.26,.32,w))
				y=lerpf(y,alpine,smoothstep(.39,.89,s))
				y=lerpf(src,y,smoothstep(.0,.147,s))
				if edge==0 or edge==2:
					var t := reach/164.0
					var meander := 71.*sin(1.13*t)+23.*sin(2.46*t)+11.*(cos(6.7*t)-1.)
					var centre := -338.0-meander if edge==0 else 296.0+meander
					var bank := 1.+.27*sin(2.67*t)+.18*sin(5.42*t)-.12*sin(7.*t)
					var half_w := (71.0 if edge==0 else 17.0)*bank
					var distance := absf(x-centre)+w*23.*smoothstep(0.,80.,reach)
					var shore := clampf(12.+(distance-half_w)*.31,4.,34.)
					var edge_fade := (1.-smoothstep(half_w+4.,half_w+95.,distance))*(1.-smoothstep(624.,916.,reach))
					y=lerpf(y,minf(y,shore),smoothstep(0.,8.,reach)*edge_fade)
				var pos := v.size()
				v.append(Vector3(x,y,z))
				n.append(Vector3.UP)
				col.append(Color(0,0,band,.32))
				if j<RINGS:
					var next := pos+1 if pos%LOOP!=LOOP-1 else pos+1-LOOP
					ids.append_array(PackedInt32Array([pos,pos+LOOP,next,next,pos+LOOP,next+LOOP]))
	# Every distant ridge has long radial triangles and short cross-edges.
	# Share the chord normal instead of alternating the two face normals per
	# quad. Only the backdrop is affected; the playable height grid is exact.
	for ring in RINGS+1:
		var row := ring*LOOP
		var inside := maxi(0,ring-1)*LOOP
		var outside := mini(RINGS,ring+1)*LOOP
		for i in LOOP:
			var along := v[row+(i+2)%LOOP]-v[row+(i+LOOP-2)%LOOP]
			var across := v[outside+i]-v[inside+i]
			n[row+i] = along.cross(across).normalized()
	_mesh("NorthReach",v,n,col,ids,_ground,false)
	var sea := PackedVector3Array([Vector3(-2050,SEA,-2050),Vector3(2050,SEA,-2050),Vector3(-2050,SEA,-704),Vector3(2050,SEA,-704), Vector3(-2050,SEA,704),Vector3(2050,SEA,704),Vector3(-2050,SEA,2050),Vector3(2050,SEA,2050)])
	n.resize(8)
	n.fill(Vector3.UP)
	col.resize(8)
	col.fill(Color(.9,0,0,1))
	var bed:=PackedVector2Array()
	bed.resize(8)
	bed.fill(Vector2(7.,0.))
	_mesh("FarLake",sea,n,col,PackedInt32Array([0,1,2,1,3,2,4,5,6,5,7,6]),_flow,false,PackedVector2Array(),bed)

func set_quality(high:bool) -> void:
	# All tree trunks, collision and water stay active in economy mode.
	var detail:=get_node_or_null("Fringes")
	if detail!=null:
		detail.visible=high
	for item:Node in get_children():
		if item.name.begins_with("CoreShoots") and item is MultiMeshInstance3D:
			(item as MultiMeshInstance3D).visible=high
