extends RefCounted
## Aerodynamic follow-through on the native pose, not a second animation player.
## No root motion or physics here. V4.2 local axes: +X left, +Y aft, +Z dorsal.

const TRIM := ["Neck","Head","Tail","Fan.L","Fan.R"]
const WING := ["Shoulder","Wrist","Primaries","Elbow","Secondaries","Scapula"]
const TIPS := 10
const SECONDARIES := 12
const STRIDE := 6 + TIPS + SECONDARIES

# Only the three cached flight-material groups can take spray. Keep the
# original finish to avoid tint drift through repeated wet/dry cycles.
class Finish:
	var material: StandardMaterial3D
	var albedo: Color
	var roughness: float
	var rim: float
	var amount: float

	func _init(m:StandardMaterial3D, strength:float) -> void:
		material = m
		albedo = m.albedo_color
		roughness = m.roughness
		rim = m.rim
		amount = strength

	func apply(damp:float) -> void:
		var k := damp * amount
		material.albedo_color = albedo * Color(1.-.037*k, 1.-.021*k, 1.-.008*k)
		material.roughness = roughness - .14*k
		material.rim = rim + .085*k
		if material.next_pass is ShaderMaterial:
			(material.next_pass as ShaderMaterial).set_shader_parameter("damp", k)

var wet := 0.0
var _painted := 0.0
var _last_time := -1.0
var _finishes: Array[Finish] = []
var _rig: Skeleton3D
var _bones := PackedInt32Array()
var _source: Array[Quaternion] = []
var _active := false
var _weight := 0.0
var _turn := 0.0
var _trail := 0.0
var _load := 0.0
var _cross := 0.0
var _flare := 0.0
var _flex := 0.0
var _pitch := 0.0
var _pressure := 0.0
var _wash := 0.0
var _fan := 0.0
var _rest_clock := 0.
var _quiet := 0.
var _scanning := 0.
var _perched := false
var _beat := Vector2.ZERO
var _lagged_beat := Vector2.ZERO
var _last_height := Vector2.ZERO
var _tracked := false
const REST_JOINTS := [0,1,2,3,4,5,10,5+STRIDE,10+STRIDE]
var _tips := PackedInt32Array([-1, -1])
var _anchors := PackedVector3Array([Vector3.ZERO, Vector3.ZERO])

func bind(rig: Skeleton3D) -> void:
	_rig = rig
	_bones.clear()
	for joint in TRIM:
		_bones.append(rig.find_bone(joint))
	for side in [".L", ".R"]:
		for joint in WING:
			_bones.append(rig.find_bone(joint + side))
		for i in TIPS:
			_bones.append(rig.find_bone("Primary.%02d%s" % [i + 1, side]))
		for i in SECONDARIES:
			_bones.append(rig.find_bone("Secondary.%02d%s" % [i + 1, side]))
	if _bones.has(-1):
		# A different skin may not have the same topology. Keep its own motion.
		_bones.clear()
		push_warning("Flight trim skipped: V4.2 feather joints not found")
	_source.resize(_bones.size())
	preload("res://assets/player/contours.gd").new().build(rig)
	for node: MeshInstance3D in rig.find_children("*", "MeshInstance3D", true, false):
		if str(node.name).begins_with("03 |"):
			_bind_tip(node)
	preload("res://assets/player/vanes.gd").new().build(rig)

func _bind_tip(node: MeshInstance3D) -> void:
	# Save the endpoint in bone-local space. Reading it back requires no
	# mesh download, no marker nodes and no assumed wingspan or flap phase.
	var arrays := node.mesh.surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var n := int(bones.size() / float(points.size()))
	var far := 0.
	for i in points.size():
		var radius := points[i].length_squared()
		if radius <= far:
			continue
		for j in range(i*n, (i+1)*n):
			if weights[j] < .999:
				continue
			var joint := node.skin.get_bind_name(bones[j])
			var side := 0 if joint.ends_with(".L") else 1
			_tips[side] = _rig.find_bone(joint)
			_anchors[side] = node.skin.get_bind_pose(bones[j]) * points[i]
			far = radius
			break

func wing_tips() -> PackedVector3Array:
	if _tips.has(-1):
		return PackedVector3Array()
	var tips := PackedVector3Array()
	for i in 2:
		tips.append(_rig.global_transform * (_rig.get_bone_global_pose(_tips[i]) * _anchors[i]))
	return tips

func reset() -> void:
	undo()
	_weight = 0.0
	_turn = 0.0
	_trail = 0.0
	_load = 0.0
	_cross = 0.0
	_flare = 0.0
	_flex = 0.0
	_pitch = 0.0
	_pressure = 0.0
	_wash = 0.0
	_fan = 0.0
	_rest_clock = 0.
	_quiet = 0.
	_scanning = 0.
	_beat = Vector2.ZERO
	_lagged_beat = Vector2.ZERO
	_tracked = false

func undo() -> void:
	# Return the exact authored sample before advancing, seeking or blending.
	# In particular, two renders without a physics tick must not stack rotations.
	if _perched:
		for i: int in REST_JOINTS:
			_rig.set_bone_pose_rotation(_bones[i], _source[i])
		_perched = false
	if not _active:
		return
	for i in _bones.size():
		_rig.set_bone_pose_rotation(_bones[i], _source[i])
	_active = false

func _rotate(i:int, x:float, y:float, z:float) -> void:
	var j := _bones[i]
	_source[i] = _rig.get_bone_pose_rotation(j)
	var delta := Quaternion.from_euler(Vector3(x, y, z))
	_rig.set_bone_pose_rotation(j, (_source[i] * delta).normalized())

func _look(t:float, start:float, duration:float) -> float:
	var a := t - start
	return smoothstep(0., .18, a) * (1. - smoothstep(duration-.29, duration, a))

func _rest(dt:float, mode:String, clip:String) -> bool:
	# Save the authored preening, rousing, eyelid and throat movements.
	# Interleave short fixations and irregular shoulder settles while the
	# feet follow their support entirely through the native leg chains.
	var perched := mode == "perched"
	var target := 1. if perched and clip=="Idle_Breathe" else 0.
	var alert := 1. if perched and clip=="Idle_Scan" else 0.
	_quiet = move_toward(_quiet, target, dt*(3.3 if target>0. else 7.7))
	_scanning = move_toward(_scanning, alert, dt*6.5)
	if perched:
		_rest_clock += dt
	if _quiet+_scanning <= 0.:
		return perched
	var focus := smoothstep(0.,1.,_quiet)
	var scan := smoothstep(0.,1.,_scanning)
	var t := fposmod(_rest_clock, 17.3)
	var near := _look(t,.51,.88) + _look(t,6.42,1.08) + _look(t,12.76,.94)
	var far := _look(t,1.59,1.37) + _look(t,4.7,1.3) + _look(t,14.18,1.42)
	var watch := _look(t,3.06,.67) + _look(t,10.87,.93) + _look(t,16.,.98)
	var gaze := (.213*near - .316*far + .128*watch)*focus
	var tip := (.122*near-.068*far+.169*watch)*(focus+.54*scan)
	var tilt := (-.127*near+.067*far+.115*watch)*(focus+.68*scan)
	var breath := sin(3.14*t + .46*sin(1.43*t)) * (focus+.82*scan)
	_rotate(0, .32*tip+.012*breath,.28*tilt,.32*gaze)
	_rotate(1, .68*tip-.010*breath,.72*tilt,.68*gaze)
	var shrug := (_look(t,.24,.63)+_look(t,3.24,.58)+_look(t,8.48,.63)+_look(t,14.9,.72))*(focus+.74*scan)
	var flick := sin(t*11.83)*shrug
	_rotate(2, -.057*shrug+.023*flick+.011*breath, -.025*tilt, -.23*gaze+.037*flick)
	_rotate(3, 0., 0., -.034*shrug)
	_rotate(4, 0., 0., .034*shrug)
	for side:float in [1., -1.]:
		var base := TRIM.size() if side>0. else TRIM.size()+STRIDE
		var fold := .014*shrug + .006*breath + side*.008*flick
		_rotate(base, -.59*fold, -side*fold, side*.4*fold)
		_rotate(base+5, -.8*fold, -side*fold*1.22, side*.47*fold)
	_perched = true
	return true

func sample(dt:float, clock:float, mode:String, clip:String, curve:float, nose:float, speed:float, air:Vector3, load_factor:float = 0., brake:float = 0.) -> void:
	if _bones.is_empty() or dt <= 0.0:
		return
	# Glide, banking, maintenance strokes and a skim may take trim. Let the
	# authored pin, landing and grooming poses own the entire skeleton.
	var spread := clip in ["Glide", "Bank_L", "Bank_R"]
	var skim := clip == "Water_Skim"
	var flying := mode == "flight" and (spread or skim or clip in [
		"Fly_Cruise", "Fly_Sprint", "Glide_to_Fly", "Fly_to_Glide", "Accelerate", "Decelerate"
	])
	_weight = move_toward(_weight, 1.0 if flying else 0.0, dt * (4.4 if flying else 6.7))
	if _weight <= 0.0:
		if _rest(dt,mode,clip):
			return
		reset()
		return
	var influence := smoothstep(0.0, 1.0, _weight)
	# Look into a turn before the tail catches up. The glider's two strongest
	# eye movements remain the baked ones; don't add a second metronome.
	var fast := 1.0 - exp(-15.0 * dt)
	var slow := 1.0 - exp(-5.3 * dt)
	_turn = lerpf(_turn, clampf(curve, -1.0, 1.0), fast)
	_trail = lerpf(_trail, _turn, slow)
	_pitch = lerpf(_pitch, clampf(nose, -.55, .55), fast)
	_load = lerpf(_load, clampf(air.y * .115, -.7, 1.0), slow)
	_cross = lerpf(_cross, clampf(air.x * .16, -1.0, 1.0), slow)
	_flare = lerpf(_flare, 1.0 - smoothstep(6.5, 16.5, speed), slow)
	_flex = lerpf(_flex, 1.0 if spread else (.47 if skim else .18), slow)
	# Response travels from the shoulder to the trailing edge. The fan
	# opens on deceleration even before forward speed falls below cruise.
	_pressure = lerpf(_pressure, load_factor, fast)
	_wash = lerpf(_wash, _pressure, slow)
	_fan = lerpf(_fan, maxf(brake, .65 * _flare), 1. - exp(-8.1 * dt))
	var lag := _turn - _trail
	var t := fposmod(clock, 19.7)
	var glance := .083 * _look(t, 3.81, .91) - .108 * _look(t, 9.43, 1.14) + .065 * _look(t, 16.54, .77)
	var gaze := (glance + .066 * _turn + .139 * lag + .058 * _cross) * influence
	var roll := -(.122 * _turn + .094 * lag) * influence
	var nod := (-.144 * _pitch + .024 * _load + .23 * absf(glance)) * influence
	_rotate(0, nod * .34, roll * .36, gaze * .38)
	_rotate(1, nod * .66, roll * .64, gaze * .62)

	# Short, asymmetric corrections: continuously driven by local updraft,
	# side pressure and speed. Shoulder, wrist and tips answer in that order.
	var pressure := 1.0 - .41 * smoothstep(17., 43., speed)
	var pulse := .68 * sin(2.9 * clock + .36 * sin(1.38 * clock)) + .32 * sin(5.34 * clock + .8)
	var ripple := .54 * sin(4.1 * clock + .43) + .31 * sin(6.34 * clock) + .15 * sin(9.42 * clock)
	var carved := smoothstep(.42, .88, absf(_trail))
	var trim := carved * (.62 * sin(2.26 * clock + .34 * sin(.78 * clock)) + .38 * sin(3.84 * clock - 1.09))
	var cant := (.021 * pulse + .028 * _load + .073 * _pitch - .125 * _fan - .078 * _wash) * influence
	var trail := (.068 * _trail + .088 * lag - .033 * _cross + .012 * ripple + .014 * trim) * influence
	var open := (.158 * _fan + .03 * maxf(_load, 0.) + .061 * absf(lag) + .034 * absf(_trail) + .007 * trim + .009 * pulse) * influence
	_rotate(2, cant, (-.052 * lag + .032 * _cross) * influence, trail)
	_rotate(3, 0., 0., -open)
	_rotate(4, 0., 0., open)
	var gain := influence * _flex * pressure
	for side:float in [1.0, -1.0]:
		var start := TRIM.size() if side > 0.0 else TRIM.size() + STRIDE
		# Measure the real shoulder motion before adding trim. The hand
		# trails the humerus in a downstroke and recovers after reversal.
		# The two filters reject abrupt clip changes at frame boundaries.
		var k := 0 if side>0. else 1
		var height := (_rig.get_bone_pose_rotation(_bones[start])*Vector3.RIGHT).z * side
		var rate := (height-_last_height[k])/maxf(.001,dt) if _tracked else 0.
		_last_height[k]=height
		_beat[k]=lerpf(_beat[k],clampf(rate*.12,-1.,1.),1.-exp(-22.*dt))
		_lagged_beat[k]=lerpf(_lagged_beat[k],_beat[k],1.-exp(-13.*dt))
		var flex := (_beat[k]*.64 + _lagged_beat[k]*.36)*influence
		var lean := side * (.74 * lag - .33 * _turn + .55 * _cross)
		var strain := .63 * _load + .39 * _flare + .45 * pulse + lean + .54 * trim
		var delayed := .75 * ripple + .25 * sin(8.12 * clock + side * .69)
		var root_bend := -side * (.032 * strain + .018 * trim + .043 * _pressure) * gain
		var wrist := -.047 * side * (strain + .25 * delayed + 1.10 * _wash) * gain + .067 * side * flex
		var hand := -.042 * side * (.64 * strain + .61 * delayed + .9 * _wash) * gain + .081 * side * flex
		_rotate(start, .016 * _fan * gain, root_bend, 0.)
		_rotate(start+1, 0., wrist, side * (.033 * _fan + .014 * trim) * gain)
		_rotate(start+2, -.012 * delayed * gain, hand, 0.)
		_rotate(start+3, 0., .32 * root_bend, -.017 * side * _fan * gain)
		_rotate(start+4, -.015 * _wash * gain, .24 * wrist, 0.)
		_rotate(start+5, .012 * _pressure * gain, .22 * root_bend, 0.)
		for i in TIPS:
			var span := 1. - float(i) / TIPS
			var wave := sin(9.8 * clock - .53 * i + .76 * side)
			var bend := .73 * hand - side * (.012 * delayed + .013 * wave) * gain
			var twist := (.016 * wave + .018 * _wash)*gain + .034 * flex
			var split := (.035 * _fan + .013 * absf(_trail) + .007 * delayed) * gain
			_rotate(start + WING.size() + i, twist*span, bend*span, -split * side * span*span)
		for i in SECONDARIES:
			var span := sin(PI * (float(i)+1.) / (SECONDARIES + 1.))
			var fold := .012 * _wash + .007 * sin(7.7 * clock - .42 * i + side)
			_rotate(start + WING.size() + TIPS + i, fold * span * gain, .13 * wrist * span, 0.)
	_tracked = true
	_active = true

func bind_material(m:StandardMaterial3D, amount:float) -> void:
	_finishes.append(Finish.new(m, amount))

func dry() -> void:
	wet = 0.
	_last_time = -1.
	_paint(0.)

func _paint(amount:float) -> void:
	if is_equal_approx(_painted,amount):
		return
	_painted = amount
	for finish in _finishes:
		finish.apply(amount)

func moisten(clock:float, spray:float, speed:float, clip:String, phase:float) -> void:
	# Use the flight clock so a paused map cannot dry the feathers.
	var dt := maxf(0., clock - _last_time) if _last_time >= 0. else 0.
	_last_time = clock
	if dt <= 0. or (spray <= 0. and wet <= 0.):
		return
	if spray > wet:
		wet = move_toward(wet, spray, dt * 3.8)
	else:
		var drying := .034 + .019 * smoothstep(11., 42., speed)
		if clip == "Wet_Rouse":
			drying += 1.22 * smoothstep(.13, .52, phase)
		wet = move_toward(wet, spray, dt * drying)
	# Subpixel changes do not need per-frame GPU material uploads.
	_paint(roundf(wet * 128.) / 128.)
