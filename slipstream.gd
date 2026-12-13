extends Node3D
## Fixed-time samples of the animated primary tips. The wake keeps its
## original wind, side vector and surface current through a turn or pullout.
const VORTEX := preload("res://shaders/vortex.gdshader")
const SPRAY := preload("res://shaders/skim.gdshader")
const STEP := .02
const COUNT := 41
const WATER_STRIDE := 5
const TRACK := 9

class Sample:
	var point: Vector3
	var drift: Vector3
	var level: float
	var spread: Vector2
	var pressure: float
	var wet: float

class Filament:
	var row: Array[Sample] = []
	var points := PackedVector4Array()
	var material := ShaderMaterial.new()
	var ribbon := MeshInstance3D.new()
	var last: Sample
	var gain := 0.
	func _init() -> void:
		points.resize(COUNT)
		row.resize(COUNT + 1)

@onready var _bird := get_node("../Player") as CharacterBody3D
@onready var _terrain := get_node("../Terrain") as Node3D
var _water: ShaderMaterial
var _pair: Array[Filament] = [Filament.new(),Filament.new()]
var _tracks := PackedVector4Array()
var _mist := ShaderMaterial.new()
var _droplets := MultiMeshInstance3D.new()
var _last_focus := Vector3.ZERO
var _clock := 0.
var _carry := 0.
var _head := 0
var _has_history := false
var _last_velocity := Vector3.ZERO
var _load := 0.
var _spraying := false
var _sky_signature := Color(-1.,-1.,-1.)
var tip_pressure := Vector2.ZERO
var surface_contact := Vector2.ZERO

func _ready() -> void:
	process_priority = 11
	_water = _terrain.get("_flow") as ShaderMaterial
	_tracks.resize(TRACK * 2)
	var strip := PlaneMesh.new()
	strip.size = Vector2.ONE
	strip.subdivide_depth = COUNT - 2
	for i in 2:
		var line := _pair[i]
		line.material.shader = VORTEX
		line.material.set_shader_parameter("spin",float(i*2-1))
		line.ribbon.mesh = strip
		line.ribbon.name = "LeftVortex" if i == 0 else "RightVortex"
		line.ribbon.material_override = line.material
		line.ribbon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		line.ribbon.extra_cull_margin = 96.
		line.ribbon.visible = false
		add_child(line.ribbon)
	var quad := QuadMesh.new()
	_mist.shader = SPRAY
	quad.material = _mist
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = quad
	batch.instance_count = 128
	for i in batch.instance_count:
		batch.set_instance_transform(i,Transform3D.IDENTITY)
	_droplets.name = "WingSpray"
	_droplets.multimesh = batch
	_droplets.custom_aabb = AABB(Vector3.ONE * -78.,Vector3.ONE * 156.)
	_droplets.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_droplets.visible = false
	add_child(_droplets)

func _record(tip: Vector3,side: Vector3,wind: Vector3,pressure: float,planar: float) -> Sample:
	var sample := Sample.new()
	sample.point = tip
	sample.drift = wind * .55 + side * (.09 + .24*pressure) - Vector3.UP * (.13 + .22*pressure)
	sample.pressure = pressure
	sample.level = _terrain.call("water_at",tip.x,tip.z)
	var clearance := absf(tip.y - sample.level)
	if planar > 5. and clearance < 2.8 and _terrain.call("is_water",tip.x,tip.z):
		var flow: Vector2 = _terrain.call("water_current",tip.x,tip.z)
		sample.wet = (1.-smoothstep(.62,2.8,clearance))*smoothstep(5.,17.,planar)
		sample.spread = flow + Vector2(side.x,side.z).normalized() * (2.24 + 1.87*sample.wet)
	return sample

func _mix(a: Sample,b: Sample,u: float) -> Sample:
	var s := Sample.new()
	s.point = a.point.lerp(b.point,u)
	s.drift = a.drift.lerp(b.drift,u)
	s.pressure = lerpf(a.pressure,b.pressure,u)
	s.spread = a.spread.lerp(b.spread,u)
	s.level = a.level if u < .5 else b.level
	s.wet = lerpf(a.wet,b.wet,u) if a.level == b.level else 0.
	return s

func _draw_line(i: int,now: Sample) -> float:
	var line := _pair[i]
	var peak := 0.
	var foam := 0.
	# All rows except the live tip interpolate the same two simulation
	# ticks. Avoid a one-frame hitch each time the ring buffer advances.
	var fraction := _carry/STEP
	for j in COUNT:
		var a := line.row[posmod(_head-j,COUNT+1)] if j > 0 else now
		var b := line.row[posmod(_head-j+1,COUNT+1)] if j > 0 else now
		var age := float(j)*STEP
		var raw := a.point.lerp(b.point,fraction)
		var pos := raw + a.drift.lerp(b.drift,fraction)*age
		var strength := lerpf(a.pressure,b.pressure,fraction)
		var life := .27 + .53*strength
		strength *= 1.-smoothstep(.06,life,age)
		line.points[j] = Vector4(pos.x,pos.y,pos.z,strength)
		peak = maxf(peak,strength)
		if j % WATER_STRIDE == 0:
			var q := Vector2(raw.x,raw.z) + a.spread.lerp(b.spread,fraction)*age
			var wet := lerpf(a.wet,b.wet,fraction) if a.level == b.level else 0.
			_tracks[TRACK*i+j/WATER_STRIDE] = Vector4(q.x,a.level,q.y,wet)
			foam = maxf(foam,wet)
	line.ribbon.visible = peak > .009
	if line.ribbon.visible:
		line.material.set_shader_parameter("strand",line.points)
		line.material.set_shader_parameter("clock",_clock)
	return foam

func _process(dt: float) -> void:
	var weather: Dictionary = get_parent().get("conditions")
	var signature: Color = weather.horizon
	if signature != _sky_signature:
		_sky_signature = signature
		for binding in [["horizon","sky_horizon"],["zenith","sky_zenith"],["cloud_lit","sky_cloud"]]:
			var swatch: Color = weather[binding[0]]
			_water.set_shader_parameter(binding[1],Vector3(swatch.r,swatch.g,swatch.b))
		_water.set_shader_parameter("cloud_cover",weather.cover)
	if dt <= 0. or not _bird.has_method("wing_tips"):
		return
	var tips: PackedVector3Array = _bird.call("wing_tips")
	if tips.size() != 2:
		_has_history = false
		for line in _pair:
			line.ribbon.hide()
		_end_spray()
		return
	var focus := _bird.global_position
	_water.set_shader_parameter("primary_left",tips[0])
	_water.set_shader_parameter("primary_right",tips[1])
	global_position = focus
	var state: Dictionary = _bird.call("get_status")
	var velocity := _bird.velocity
	var wind: Vector3 = state.wind
	var airspeed := (velocity-wind).length()
	var planar := Vector2(velocity.x,velocity.z).length() if not state.grounded else 0.
	var reset := not _has_history or dt > .18 or focus.distance_to(_last_focus) > maxf(3.,dt*120.)
	var turn := 0. if reset else _last_velocity.normalized().distance_to(velocity.normalized())/dt
	var bank := clampf(float(state.roll),-1.,1.)
	var dive := maxf(smoothstep(7.,32.,-velocity.y),.85 if state.diving else 0.)
	var humidity := .13 + .59*float(weather.storm) + .11*float(weather.dusk)
	humidity += .51*(1.-smoothstep(1.,27.,float(state.altitude))) if state.water else 0.
	var stream := smoothstep(1.,14.,wind.length())
	var speed := smoothstep(10.,56.,airspeed)
	_load = lerpf(_load,maxf(absf(bank),smoothstep(.14,1.3,turn)),1.-exp(-dt*9.))
	var strength := .14 + .48*speed + .21*_load + .13*stream + .27*humidity + .26*dive
	strength *= smoothstep(4.,16.,airspeed) if not state.grounded else 0.
	_clock += dt
	if reset:
		_carry = 0.
		_load = 0.
	var span := (tips[1]-tips[0]).normalized()
	var pending: Array[Sample] = []
	for i in 2:
		var side := float(i*2-1)
		var line := _pair[i]
		var target := clampf(strength*(1.+.23*side*bank),0.,1.)
		line.gain = 0. if reset else lerpf(line.gain,target,1.-exp(-dt*(13. if target>line.gain else 7.)))
		var now := _record(tips[i],span*side,wind,line.gain,planar)
		if reset:
			var empty := _mix(now,now,0.)
			empty.wet = 0.
			line.row.fill(empty)
			line.last = now
		tip_pressure[i] = now.pressure
		surface_contact[i] = now.wet
		pending.append(now)
	var tick := STEP-_carry
	while tick <= dt+.00000001:
		_head = (_head+1)%(COUNT+1)
		for i in 2:
			_pair[i].row[_head] = _mix(_pair[i].last,pending[i],minf(tick/dt,1.))
		tick += STEP
	_carry = clampf(dt+STEP-tick,0.,STEP)
	var wet := 0.
	for i in 2:
		_pair[i].last = pending[i]
		wet = maxf(wet,_draw_line(i,pending[i]))
	if wet > .006:
		_spraying = true
		_water.set_shader_parameter("tip_wakes",_tracks)
		_water.set_shader_parameter("wing_wake",true)
		_mist.set_shader_parameter("tip_wakes",_tracks)
		_mist.set_shader_parameter("clock",_clock)
		_droplets.multimesh.visible_instance_count = 128 if get_parent().get("high_quality") else 48
		_droplets.show()
	else:
		_end_spray()
	_has_history = true
	_last_focus = focus
	_last_velocity = velocity

func _end_spray() -> void:
	if _spraying:
		_water.set_shader_parameter("wing_wake",false)
		_droplets.hide()
		_spraying = false

func _exit_tree() -> void:
	_end_spray()
