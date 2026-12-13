extends SceneTree
## Offline sculpt for the western watershed. Run after rebuilding shelves.res:
## godot --headless --path . --script res://assets/terrain/source/erode_west.gd
## The original atlas supplies the native hydrology and planting seeds.
const N:=513
const S:=2.75
const HALF:=704.
const SOURCES:=preload("res://assets/terrain/shelves.res")
const FLIGHT:=preload("res://tour.gd")
const SITES:=[
	Vector3(0,290,18),Vector3(-250,110,24),Vector3(210,-310,16),
	Vector3(-310,-410,34),Vector3(650,96,24),Vector3(15,142,8)
]
var _noise:=FastNoiseLite.new()
var _ceiling:=PackedFloat32Array()

# Binomial smoothing at three physical scales. Separate horizontal and
# vertical passes preserve the total height without directional drift.
func _blur(src:PackedFloat32Array,reach:int) -> PackedFloat32Array:
	var xpass:=src.duplicate()
	var ypass:=src.duplicate()
	var width:=float(2*reach+1)
	for j in N:
		var total:=0.
		var row:=j*N
		for k in range(-reach,reach+1):
			total+=src[row+maxi(0,k)]
		for i in N:
			xpass[row+i]=total/width
			total+=src[row+mini(N-1,i+reach+1)]-src[row+maxi(0,i-reach)]
	for i in N:
		var total:=0.
		for k in range(-reach,reach+1):
			total+=xpass[i+N*maxi(0,k)]
		for j in N:
			ypass[j*N+i]=total/width
			total+=xpass[N*mini(N-1,j+reach+1)+i]-xpass[N*maxi(0,j-reach)+i]
	return ypass

func _sample(grid:PackedFloat32Array,x:float,z:float) -> float:
	var u:=clampf(x,0.,N-1.0001)
	var v:=clampf(z,0.,N-1.0001)
	var k:=floori(u)+floori(v)*N
	var a:=u-floorf(u)
	return lerpf(lerpf(grid[k],grid[k+1],a),lerpf(grid[k+N],grid[k+N+1],a),v-floorf(v))

func _flight_lanes() -> void:
	_ceiling.resize(N*N)
	_ceiling.fill(999.)
	var route:=FLIGHT.new()
	for q:Vector3 in route._path:
		if q.x>HALF+34.:
			continue
		var ix:=roundi((q.x+HALF)/S)
		var iz:=roundi((q.z+HALF)/S)
		for j in range(maxi(0,iz-13),mini(N,iz+14)):
			for i in range(maxi(0,ix-13),mini(N,ix+14)):
				var d:=Vector2(i*S-HALF-q.x,j*S-HALF-q.z).length()
				var limit:=q.y-19.+smoothstep(10.,35.,d)*92.
				_ceiling[j*N+i]=minf(_ceiling[j*N+i],limit)

func _initialize() -> void:
	var all:=SOURCES.get_data().to_float32_array()
	var old:=PackedFloat32Array()
	var trail:=PackedFloat32Array()
	for i in N*N:
		old.append(all[i*4])
		trail.append(all[i*4+1])
	var road:=_blur(_blur(trail,3),3)
	var local:=_blur(old,1)
	var talus:=_blur(_blur(old,4),4)
	var valley:=_blur(_blur(old,10),10)
	_noise.seed=987362
	_noise.frequency=.01
	_noise.fractal_octaves=3
	_noise.fractal_gain=.47
	_flight_lanes()
	var result:=old.duplicate()
	var mask:=old.duplicate()
	mask.fill(0.)
	var changes:=0
	var max_shift:=0.
	for j in N:
		var z:=j*S-HALF
		for i in N:
			var k:=j*N+i
			var x:=i*S-HALF
			var h:=old[k]
			if h<=13.8 or trail[k]>.01:
				continue
			var p:=Vector2(x,z)
			var allow:=smoothstep(13.8,24.,h)*smoothstep(0.,29.,HALF-maxf(absf(x),absf(z)))
			allow*=1.-smoothstep(.0,.105,road[k])
			for site:Vector3 in SITES:
				var d:=p.distance_to(Vector2(site.x,site.y))-site.z
				allow*=smoothstep(0.,23.,d)
			# Preserve the waterfall's measured lip, but free up both shoulders.
			var cascade:=p.distance_to(Geometry2D.get_closest_point_to_segment(p,Vector2(154,-159),Vector2(154,-84)))
			var spray:=p.distance_to(Geometry2D.get_closest_point_to_segment(p,Vector2(-187,-303),Vector2(-187,-248)))
			allow*=smoothstep(28.,51.,cascade)*smoothstep(16.,33.,spray)
			if allow<.001:
				continue
			var dx:=_noise.get_noise_2d(x*1.52,z*1.52)
			var dz:=_noise.get_noise_2d(x*1.52+372.,z*1.52-654.)
			var u:=i+dx*3.86
			var v:=j+dz*3.86
			var w:=_sample(local,u,v)
			var near:=_sample(talus,u,v)
			var far:=_sample(valley,u,v)
			var relief:=absf(h-far)+absf(near-w)
			var wall:=smoothstep(1.,11.,relief)
			var alpine:=smoothstep(38.,171.,near)
			var fold:=_noise.get_noise_2d(x*.72,z*.93)
			var veins:=_noise.get_noise_2d(x*.97+213.,z*1.43-.39*x)
			var fault:=_noise.get_noise_2d(x*.58+67.,z*.936+53.)
			var broken:=_noise.get_noise_2d(x*5.7,z*6.4)
			var crag:=pow(1.-absf(veins),3.7)
			var skyline:=pow(1.-absf(fault),2.65)
			# Older, partially buried hills carry folds across their crests.
			# Hard ribs and softer debris slopes alternate along the same bed.
			var fan:=smoothstep(-.31,.48,fold+veins*.24)
			var profile:=lerpf(near,far,.29+.39*fan)
			var edge:=lerpf(w,profile,.18+.61*fan)
			var rebuilt:=lerpf(w,edge,.61+.39*wall)
			var ridge:float=(.67*skyline+.33*crag)
			rebuilt+=fold*(5.+13.*alpine)+veins*(1.9+3.8*wall)+broken*(.39+1.6*wall)
			rebuilt+=(ridge-.39)*(2.+10.*wall+12.*alpine)
			rebuilt+=alpine*(.23+ridge)*maxf(0.,fold+.37)*29.
			rebuilt+=wall*maxf(0.,crag-.53)*9.*smoothstep(.0,.57,dx+.23)
			var proposed:=lerpf(h,maxf(14.1,rebuilt),allow)
			proposed=minf(proposed,maxf(h,_ceiling[k]))
			result[k]=proposed
			mask[k]=allow
	# Subdue narrow spikes and let broader exposures carry the silhouette.
	var roundoff:=_blur(result,1)
	var slope:=_blur(result,3)
	for k in N*N:
		var h:=old[k]
		var proposed:=lerpf(result[k],lerpf(roundoff[k],slope[k],.38),mask[k]*.88)
		result[k]=minf(proposed,maxf(h,_ceiling[k]))
		max_shift=maxf(max_shift,absf(proposed-h))
		if absf(proposed-h)>.5:
			changes+=1
	print("EROSION changed ",changes," max shift ",max_shift)
	var img:=Image.create_from_data(N,N,false,Image.FORMAT_RF,result.to_byte_array())
	quit(ResourceSaver.save(img,"res://assets/terrain/escarpments.res",ResourceSaver.FLAG_COMPRESS))
