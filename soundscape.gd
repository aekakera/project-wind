extends Node3D
## Seven Winds · stereo foley and acoustic perspective for the solo peregrine.
## All material is synthesized offline. No runtime synthesis, plug-in or network.
signal storm_flash

const BEDS := {
	"air": preload("res://assets/audio/air.ogg"),
	"thermal": preload("res://assets/audio/thermal.ogg"),
	"slip": preload("res://assets/audio/slip.ogg"),
	# A second independently phased, low-passed bed under the high rush.
	"dive": preload("res://assets/audio/thermal.ogg"),
	"leaves": preload("res://assets/audio/leaves.ogg"),
	"dusk": preload("res://assets/audio/dusk.ogg"),
	"water": preload("res://assets/audio/water.ogg"),
	"falls": preload("res://assets/audio/falls.ogg"),
	"vane": preload("res://assets/audio/vane.ogg"),
	"riffle": preload("res://assets/audio/riffle.ogg"),
	"spume": preload("res://assets/audio/spume.ogg"),
	"wake": preload("res://assets/audio/wake.ogg"),
	"rain": preload("res://assets/audio/rain.ogg")
}
const SHOTS := {
	"eechip": preload("res://assets/audio/eechip.ogg"),
	"barbs": preload("res://assets/audio/barbs.ogg"),
	"wet_shake": preload("res://assets/audio/wet_shake.ogg"),
	"wing_0": preload("res://assets/audio/wing_0.ogg"),
	"wing_1": preload("res://assets/audio/wing_1.ogg"),
	"wing_2": preload("res://assets/audio/wing_2.ogg"),
	"contact": preload("res://assets/audio/contact.ogg"),
	"grip": preload("res://assets/audio/grip.ogg"),
	"arch": preload("res://assets/audio/arch.ogg"),
	"brass_0": preload("res://assets/audio/brass_0.ogg"),
	"brass_1": preload("res://assets/audio/brass_1.ogg"),
	"mist": preload("res://assets/audio/mist.ogg"),
	"splash": preload("res://assets/audio/splash.ogg"),
	"thunder": preload("res://assets/audio/thunder.ogg"),
	"call_0": preload("res://assets/audio/call_0.ogg"),
	"splay": preload("res://assets/audio/splay.ogg"),
	"brush": preload("res://assets/audio/brush.ogg"),
	"swift_0": preload("res://assets/audio/swift_0.ogg"),
	"swift_1": preload("res://assets/audio/swift_1.ogg"),
	"marsh": preload("res://assets/audio/marsh.ogg"),
	"nightbird": preload("res://assets/audio/nightbird.ogg"),
	"call_1": preload("res://assets/audio/call_1.ogg")
}
# (phase, relative pressure), measured by skinning both Remiges meshes at
# 120 Hz in Godot. Pressure begins ~50 ms before peak downstroke velocity.
# No metronome on glide or dive, only one return stroke when leaving a bank.
const STROKES := {
	"Fly_Cruise": [Vector2(.026,1), Vector2(.226,1), Vector2(.426,1), Vector2(.626,1), Vector2(.826,1)],
	"Fly_Sprint": [Vector2(.006,1), Vector2(.173,1), Vector2(.34,1), Vector2(.506,1), Vector2(.673,1), Vector2(.84,1)],
	"Takeoff": [Vector2(.471,.85), Vector2(.781,1)],
	"Accelerate": [Vector2(.053,.92), Vector2(.412,1), Vector2(.72,1)],
	"Decelerate": [Vector2(.006,1), Vector2(.309,.94), Vector2(.643,.87)],
	"Air_Recover": [Vector2(.155,.36), Vector2(.424,1), Vector2(.751,.73)],
	"Glide_to_Fly": [Vector2(.119,.39), Vector2(.536,1)],
	"Fly_to_Glide": [Vector2(.061,1), Vector2(.517,.47)],
	"Landing": [Vector2(.078,.91), Vector2(.382,1), Vector2(.703,.57)],
	"Pullout": [Vector2(.401,.42), Vector2(.637,.94), Vector2(.858,.37)],
	"Splash_Dodge": [Vector2(.276,.85), Vector2(.588,.57)],
	"Bank_L": [Vector2(.702,.61)], "Bank_R": [Vector2(.707,.61)],
	"Flare": [Vector2(.585,.8)]
}
# Local gestures are single, cancellable notes. After an interrupted preen
# or takeoff no queued ticks or calls can fire for a previous animation.
const GESTURES := {
	"Idle_Call": [.243, .395, .575],
	"Idle_Preen": [.170, .258, .370, .695, .813],
	"Idle_Rouse": [.27, .425],
	"Wet_Rouse": [.129]
}
# Two independent handles leave a lingering tail alone on quick repeats.
const RETRIGGER := ["barbs", "eechip", "wing_0", "wing_1", "wing_2"]
const PAN_LIMIT := {
	"air": .21, "slip": .235, "dive": .19, "wings": .39,
	"falls": .42, "water": .51, "riffle": .56, "spume": .51,
	"leaves": .48, "vane": .32, "wake": .25, "thermal": .28,
	"chorus": .59, "flock": .55
}
const CHORUS := ["brush","call_0","call_1","marsh","nightbird","brass_0","brass_1"]
const FLOCK := ["swift_0","swift_1"]
const FIELD_BUSES := ["chorus","flock"]
const MEASURE_RADII := [0.0, 8.0, 22.0, 43.0]
const SWIFT_FADE := 86.0
var volume := 0.8
# Per-scene foley trim for integration. Does not affect the landscape.
@export_range(0.0,1.0,0.01) var effects_volume := 1.0
var muted := false
@onready var _bird := get_node("../Player") as Node3D
@onready var _terrain := get_node("../Terrain") as Node3D
@onready var _ravines := get_node_or_null("../Ravines") as Node3D
@onready var _visual := get_node_or_null("../Player/Visuals") as Node3D
var _bus := ""
var _voices := {}
var _bed_levels := {}
var _surround := {}
var _pan := {}
var _filters := {}
var _dive_load := 0.
var _surge := 0.
var _last_speed := -1.
var _fall_rate := 1.
var _water_rate := 1.
var _wing_level := 0.
var _tip_mix := Vector2.ZERO
var _surface_mix := Vector2.ZERO
var _slipstream: Node
var _field_gain := {}
var _field_levels := {}
var _chorus_at := Vector3.ZERO
var _chorus_until := 0.0
var _chorus_key := ""
var _brush_in := 1.0
var _next_splay := 0.0
var _flock_at := Vector3.ZERO
var _flock_until := 0.0
var _flock_index := -1
var _swift_in := 1.65
var _wildlife: Node
var _swift_centres := PackedVector3Array()
var _to_leaf := Vector3.ZERO
var _to_rapid := Vector3.ZERO
var _to_foam := Vector3.ZERO
var _near_bank := Vector3.ZERO
var _bank_distance := INF
var _crowns := {}
var _tree_count := 0
var _near_tree := Vector3.ZERO
var _flow_speed := 0.0
var _rapid := 0.0
var _foam := 0.0
var _high_grove := 0.0
var _blades := 0.0
var _dawn := 0.0
var _prev_roll := 0.0
var _pressure := 0.0
var _wet_probe := false
var _trail_probe := false
var _last_splash := "splash"
var _shore := 0.
var _last_sheet := -10.
var _sheet_origin := Vector3.ZERO
var _spread := 0.
var _ring: Node3D
var _brass: Node3D
var _site_scan := 0.
var _arc_valid := false
var _arc_from := Vector3.ZERO
var _next_arc := 0.
var _next_brass := 0.
var _to_water := Vector3.ZERO
var _to_falls := Vector3.ZERO
# Per-sample ramps within the mixer block keep even a slow audio device
# from turning V, Tab or volume changes into hard waveform steps.
var _level := AudioEffectAmplify.new()
var _foley_level := AudioEffectAmplify.new()
var _fx_gain := 1.0
var _has_played := false
var _layers := {}
var _events := {
	"wing":0, "contact":0, "grip":0, "arch":0, "chime":0, "splash":0, "thunder":0, "call":0,
	"bill":0, "feather":0, "shake":0, "swift":0, "brush":0, "splay":0
}
var _rng := RandomNumberGenerator.new()
var _gain := 0.0
var _focused := true
var _storm := 0.0
var _night := 0.0
var _dusk := 0.0
var _grove := 0.0
var _water := 0.0
var _fall := 0.0
var _probe_in := 0.0
var _clock := 0.0
var _thunder_in := -1.0
var _flash_in := 3.0
var _call_in := 4.5
var _prev_action := ""
var _prev_frame := 0.0
var _prev_grounded := false
var _next_beat := 0.0
var _next_splash := 0.0
var _wing_take := 0


func _ready() -> void:
	# Continue only the master fade during Tab pause; freeze the sound clocks.
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = 12 # after the interpolated tips and water contacts
	_rng.randomize()
	_wet_probe = _terrain.has_method("water_current")
	_trail_probe = _terrain.has_method("wake_trail")
	_index_canopy()
	_bus = "SevenWinds_" + str(get_instance_id())
	var index := AudioServer.bus_count
	AudioServer.add_bus()
	AudioServer.set_bus_name(index, _bus)
	AudioServer.set_bus_send(index, "Master")
	_level.volume_db = -80.0
	var guard := AudioEffectHardLimiter.new()
	# Peak protection applies to this scene only, never to the host's Master.
	guard.pre_gain_db = 9.7
	guard.ceiling_db = -4.0
	guard.release = 0.18
	AudioServer.add_bus_effect(index, guard)
	AudioServer.add_bus_effect(index, _level)
	# Keep the ambient stereo fields intact rather than collapsing each
	# to a mono point source. Separate sends follow their visual bearings.
	AudioServer.add_bus_effect(_sub_bus("foley"), _foley_level)
	var wings := _sub_bus("wings")
	AudioServer.set_bus_send(wings,_bus+"_foley")
	_panner(wings,"wings")
	# Two independent spatial buses: a bird wheeling over the river can
	# pass the listener while a voice in a stationary grove stays behind.
	for field: String in FIELD_BUSES:
		var spatial := _sub_bus(field)
		_panner(spatial, field)
		var distance := AudioEffectAmplify.new()
		distance.volume_db = -80.0
		AudioServer.add_bus_effect(spatial, distance)
		_field_levels[field] = distance
		_field_gain[field] = 0.0
	# Do not touch the volume or bus of a running AudioStreamPlayer.
	# In particular, Godot 4.7.2 can retire a playback's bus details while
	# a slow mixer thread is reading them (godotengine/godot#124217).
	# Each loop has a fixed send; gains interpolate within the mixer block.
	for label: String in BEDS:
		var id := _sub_bus(label)
		var level := AudioEffectAmplify.new()
		level.volume_db = -80.0
		AudioServer.add_bus_effect(id, level)
		_bed_levels[label] = level
		if label in PAN_LIMIT:
			_panner(id, label)
		if label in ["slip","dive","leaves","water","falls","riffle"]:
			var filter := AudioEffectLowPassFilter.new()
			filter.cutoff_hz = 1550. if label == "dive" else 9600.
			filter.resonance = .42
			AudioServer.add_bus_effect(id,filter)
			_filters[label] = filter
		_layers[label] = 0.0
		_voice(label, BEDS[label], true)
	for label: String in SHOTS:
		_voice(label, SHOTS[label], false)
		if label in RETRIGGER:
			_voice(label + "_tail", SHOTS[label], false)


func _panner(index: int, label: String) -> void:
	var panner := AudioEffectPanner.new()
	AudioServer.add_bus_effect(index,panner)
	_surround[label] = panner
	_pan[label] = 0.0


func _sub_bus(label: String) -> int:
	var id := AudioServer.bus_count
	AudioServer.add_bus()
	AudioServer.set_bus_name(id, _bus + "_" + label)
	AudioServer.set_bus_send(id, _bus)
	return id


func _voice(label: String, clip: AudioStreamOggVorbis, repeat: bool) -> void:
	var voice := AudioStreamPlayer.new()
	voice.name = label
	# Also honour the loop if the asset .import metadata is regenerated.
	if clip.loop != repeat:
		clip.loop = repeat
	voice.stream = clip
	if repeat:
		voice.bus = _bus + "_" + label
	elif label.begins_with("wing_") or label in ["barbs","barbs_tail","splay"]:
		voice.bus = _bus + "_wings"
	elif label in CHORUS:
		voice.bus = _bus + "_chorus"
	elif label in FLOCK:
		voice.bus = _bus + "_flock"
	elif label == "thunder":
		voice.bus = _bus
	else:
		voice.bus = _bus + "_foley"
	add_child(voice)
	_voices[label] = voice


func _exit_tree() -> void:
	if _bus.is_empty():
		return
	var index := AudioServer.get_bus_index(_bus)
	if index > 0:
		AudioServer.set_bus_mute(index, true)
	# AudioStreamPlayer pauses as it leaves the tree. Release the playback
	# before removing its bus, not later in the node's destructor. Godot
	# retires stopped Vorbis voices asynchronously in the *next* mixer block.
	for voice: AudioStreamPlayer in _voices.values():
		voice.stream_paused = false
		voice.stop()
		voice.stream = null
	_voices.clear()
	# A final mix can lag a short headless run (4096 frames on Dummy).
	# Drain only on teardown, bounded even for an unavailable audio device.
	var stopped := Time.get_ticks_usec()
	while _has_played and Time.get_ticks_usec() - stopped < 150000:
		if Time.get_ticks_usec() - AudioServer.get_time_since_last_mix()*1e6 > stopped + 100.0:
			break
		OS.delay_msec(2)
	for label: String in BEDS.keys() + ["wings","foley"] + FIELD_BUSES:
		var id := AudioServer.get_bus_index(_bus + "_" + label)
		if id > 0:
			AudioServer.remove_bus(id)
	_surround.clear()
	_filters.clear()
	_field_levels.clear()
	_bed_levels.clear()
	if index > 0:
		AudioServer.remove_bus(index)
	_bus = ""


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_focused = false
	elif what == NOTIFICATION_APPLICATION_FOCUS_IN:
		_focused = true


func set_weather(c: Dictionary) -> void:
	_storm = float(c.get("storm", 0.0))
	_night = float(c.get("night", 0.0))
	_dusk = float(c.get("dusk", 0.0))
	# Both low suns share an amber sky but morning carries more bird voices.
	var sun: Vector3 = c.get("ray", Vector3.ZERO)
	_dawn = _dusk * smoothstep(0.0, 0.6, sun.x)


func set_muted(value: bool) -> void:
	muted = value


func set_volume(linear_gain: float) -> void:
	volume = clampf(linear_gain, 0.0, 1.0)


func set_effects_volume(linear_gain: float) -> void:
	effects_volume = clampf(linear_gain, 0.0, 1.0)


func get_mix() -> Dictionary:
	var index := AudioServer.get_bus_index(_bus)
	var peak := -80.0
	if index > 0 and _gain > 0.0001:
		peak = maxf(AudioServer.get_bus_peak_volume_left_db(index, 0), AudioServer.get_bus_peak_volume_right_db(index, 0))
	return {"muted":muted, "volume":volume, "gain":_gain, "peak_db":peak, "bus":_bus,
			"pan":_pan.duplicate(), "effects_volume":effects_volume,
			"layers":_layers.duplicate(), "events":_events.duplicate(),
			"current_mps":_flow_speed, "wildlife":_field_gain.duplicate(), "crowns":_tree_count,
			"spray":_shore, "spread":_spread, "dive_load":_dive_load,
			"wing_pressure":_tip_mix, "tip_spray":_surface_mix}


func _master(dt: float, paused: bool) -> void:
	if _fx_gain != effects_volume:
		_fx_gain = lerpf(_fx_gain, effects_volume, 1.0 - exp(-dt * 22.0))
		if absf(_fx_gain-effects_volume) < 0.00025:
			_fx_gain = effects_volume
		var fx := AudioServer.get_bus_index(_bus + "_foley")
		if fx > 0:
			_foley_level.volume_db = linear_to_db(maxf(0.0001, _fx_gain))
			AudioServer.set_bus_mute(fx, _fx_gain == 0.0)
	var target := 0.0 if muted or paused or not _focused else volume
	var gain := lerpf(_gain, target, 1.0 - exp(-dt * (34.0 if target < _gain else 12.0)))
	if absf(gain-target) < 0.00025:
		gain = target
	if _gain == gain:
		return
	_gain = gain
	var index := AudioServer.get_bus_index(_bus)
	if index > 0:
		_level.volume_db = linear_to_db(maxf(0.0001, _gain))
		AudioServer.set_bus_mute(index, _gain == 0.0)
		if _gain == 0.0:
			# Sleep dormant decoders and discard transients, don't replay stale
			# wings or thunder when returning after a pause.
			for voice: AudioStreamPlayer in _voices.values():
				voice.stop()
			# A muted flight can finish in a different biome. Never fade up
			# an old waterfall from the other side of the map.
			for label: String in _layers:
				_layers[label] = 0.0
			_probe_in = 0.0
			_chorus_until = _clock
			_flock_until = _clock
			_flock_index = -1
			_prev_roll = 0.0
			_pressure = 0.0
			_last_speed = -1.
			_surge = 0.
			_dive_load = 0.
			_wing_level = 0.
			_shore = 0.0
			_last_sheet = -10.
			_spread = 0.0
			_arc_valid = false
			# Reset suspended spatial buses as well as the loops.
			for field: String in FIELD_BUSES:
				var fx: AudioEffectAmplify = _field_levels[field]
				fx.volume_db = -80.0
				_field_gain[field] = 0.0


func _process(delta: float) -> void:
	var dt := clampf(delta, 0.00001, 0.2)
	_master(dt, get_tree().paused)
	if get_tree().paused:
		return
	_clock += dt
	_weather_pulse(dt)
	var state: Dictionary = _bird.call("get_status")
	if not is_instance_valid(_slipstream):
		_slipstream = get_node_or_null("../Slipstream")
	if _slipstream != null:
		_tip_mix = _slipstream.get("tip_pressure")
		_surface_mix = _slipstream.get("surface_contact")
	_wing_level *= exp(-dt*12.)
	_foley(state)
	if _gain == 0.0:
		return
	var pos := _bird.global_position
	_probe_in -= dt
	if _probe_in <= 0.0:
		_probe(pos)
		_probe_in = .095 if float(state.speed) < 33. else .067
	var camera := get_viewport().get_camera_3d()
	var right := camera.global_basis.x.normalized() if camera != null else Vector3.RIGHT
	var forward := -camera.global_basis.z.normalized() if camera != null else Vector3.FORWARD
	var ear := camera.global_position if camera != null else pos
	var boom := ear.distance_to(pos)
	# If the scene is previewed from a detached camera, keep meaningful
	# distances around the subject and still honour the camera's azimuth.
	if boom > 16.0:
		ear = pos
		boom = 3.26
	_locate("water", _to_water.dot(right), dt)
	_locate("falls", _to_falls.dot(right), dt)
	_locate("spume", _to_foam.dot(right), dt)
	_locate("riffle", _to_rapid.dot(right), dt)
	_locate("leaves", _to_leaf.dot(right), dt)
	var speed := float(state.speed)
	var wind: Vector3 = state.get("wind", Vector3.ZERO)
	var heading := float(state.get("heading",0.0))
	var roll := clampf(float(state.get("roll",0.0)), -1.0, 1.0)
	var bank := absf(roll)
	var turn_speed := minf(1., absf(roll-_prev_roll)/(3.5*dt))
	_prev_roll = roll
	_pressure = lerpf(_pressure, turn_speed, 1.-exp(-dt*(9.6 if turn_speed>_pressure else 4.9)))
	var side := Vector3(cos(heading),0.,-sin(heading)).dot(right)
	var bearing := (pos-ear).normalized().dot(right)
	var differential := clampf((_tip_mix.y-_tip_mix.x)*2.1,-.72,.72)
	_locate("vane", -side*roll+.43*bearing+.36*side*differential, dt)
	_locate("wings", bearing+.55*side*differential-.43*roll*side,dt)
	_locate("thermal", wind.dot(right)/maxf(4.,wind.length()), dt)
	var velocity: Vector3 = (_bird as CharacterBody3D).velocity if _bird is CharacterBody3D else Vector3.ZERO
	var true_speed := (velocity-wind).length() if _bird is CharacterBody3D else speed
	var pace := smoothstep(4.0, 56.0, true_speed)
	var airflow := (velocity-wind).normalized()
	var crossing := airflow.dot(right)
	_locate("air", -wind.dot(right)/maxf(5.,wind.length()),dt)
	_locate("slip", crossing-.51*side*roll,dt)
	_locate("dive", crossing+.24*side*roll,dt)
	var acceleration := 0. if _last_speed<0. else (true_speed-_last_speed)/dt
	_last_speed = true_speed
	var impulse := smoothstep(4.,24.,absf(acceleration))*pace
	_surge = lerpf(_surge,impulse,1.-exp(-dt*(11. if impulse>_surge else 3.8)))
	var current := smoothstep(.5, 9.0, wind.length())
	var lift := smoothstep(.7,15.,wind.y)
	var drift := smoothstep(.6,13.,Vector2(wind.x,wind.z).length())
	var descent := smoothstep(4.,36.,-velocity.y)*smoothstep(14.,42.,true_speed)
	var requested := maxf(descent,.38*pace if state.get("diving",false) else 0.)
	_dive_load = lerpf(_dive_load,requested,1.-exp(-dt*(7.8 if requested>_dive_load else 2.85)))
	var dive := _dive_load
	var far := 1.0 - .24*smoothstep(2.2,4.35,boom)
	var height := float(state.altitude)
	var sky := smoothstep(14.,128.,height)
	var low := 1.0-smoothstep(12.,56.,height)
	var shelter := _grove*(1.-smoothstep(3.,25.,height))
	var quiet := (1.-.53*pace) * (1.-.78*_storm)
	# Pull the scenery back at the perch so the beak, bark and feather
	# gestures remain distinct. All targets pass through the usual fades.
	var resting := 1. if state.grounded else 0.
	var landscape := 1.-.39*resting
	var open_air := .107 + .078*sky + .030*current + .059*_storm + .042*pace
	var rush := (.243*pace + .044*dive + .026*bank + .013*current + .039*_surge)*far
	var thermal := (.144*lift + .088*drift) * (1.-.31*pace)
	var tip := (.078*bank + .06*_pressure + .042*dive + .021*pace + .057*maxf(_tip_mix.x,_tip_mix.y) + .061*_wing_level) * smoothstep(5.,21.,true_speed)
	var gust_phase := fmod(float(Time.get_ticks_msec())*.001, 3600.0)
	var gust := .5+.5*sin(.081*pos.x-.026*pos.z-1.53*gust_phase+1.8*sin(.034*pos.z-.48*gust_phase))
	var pulse := .5+.5*sin(.035*pos.x-.097*pos.z-.91*gust_phase)
	var leaf_motion := (_grove+.30*_blades*low*(1.-_grove)) * (.71+.31*gust+.13*pulse)
	var insects := maxf(_grove,low*(.22+.42*_water+.23*_blades)) * (.088*_dusk + .119*_night - .054*_dawn)
	# Occlusion softens stationary sources when passing them or diving
	# behind a stand of trees. Only the radial speed shifts the pitch.
	_focus_band("leaves",_to_leaf,forward,maxf(_grove,_high_grove),.15*_storm,dt)
	_focus_band("water",_to_water,forward,_water,.42*shelter,dt)
	_focus_band("riffle",_to_rapid,forward,_rapid,.31*shelter,dt)
	_focus_band("falls",_to_falls,forward,_fall,.63*shelter,dt)
	_cutoff("slip",2600.+9950.*pace+1240.*_surge,dt)
	_cutoff("dive",525.+1375.*dive+411.*_surge,dt)
	_fall_rate = 1.+clampf(_to_falls.dot(velocity)/343.,-.108,.108)
	_water_rate = 1.+clampf(_to_rapid.dot(velocity)/343.,-.077,.077)
	_bed("air", open_air * (1.-.42*shelter)*(1.-.21*resting), .92 + .16*pace + .045*_storm, 1.61, dt)
	_bed("slip", rush, .76+.44*pace+.109*dive+.043*bank, 5.41, dt)
	_bed("dive", (.139+.061*_surge)*dive*far, .57+.23*pace+.088*dive, 6.42, dt)
	_bed("vane", tip*far*_fx_gain, .77+.29*pace+.153*_pressure, 8.25, dt)
	var brush := .052*_high_grove*smoothstep(8.,32.,speed)
	_bed("leaves", ((.211+.038*_storm)*leaf_motion+brush)*landscape*(1.-.39*pace), .94+.061*_storm+.047*gust+.092*_high_grove*pace, 3.5, dt)
	# Physical wind alone drives this bed. Hidden wind ribbons stay audible.
	_bed("thermal", thermal, .81+.31*lift+.12*drift, 4.7, dt)
	_bed("dusk", insects*quiet*(1.-.27*resting), .94+.064*_dusk, 1.47, dt)
	_bed("rain", .186*_storm*(1.-.51*shelter)*(1.-.23*resting), .97+.072*pace, 2.7, dt)
	_water_mix(pos,velocity,state,pace,far,landscape,dt)
	_locate("wake", -side*roll + side*_spread*1.17, dt)
	_stones(pos,ear,gust,dt)
	_life(pos,ear,right,speed,quiet,dt)


func _cutoff(label: String,hz: float,dt: float) -> void:
	var effect: AudioEffectLowPassFilter = _filters[label]
	var f := lerpf(effect.cutoff_hz,hz,1.-exp(-dt*6.4))
	if absf(f-effect.cutoff_hz) > 3.:
		effect.cutoff_hz = f


func _focus_band(label: String,direction: Vector3,forward: Vector3,presence: float,cover: float,dt: float) -> void:
	var behind := clampf(-direction.dot(forward),0.,1.)
	var clarity := (.23+.77*presence)*(1.-.47*behind)*(1.-cover)
	_cutoff(label,1230.+12500.*clarity,dt)


func _wake_energy(focus: Vector3, velocity: Vector3, trail: PackedVector4Array) -> Vector2:
	# Return the spray envelope and the lean of the two wingtip trails.
	# Reuse the water shader's four 80 ms samples, not a second history
	# running on render frames. This preserves the arc as the bird pulls up.
	var path := Vector2(velocity.x,velocity.z)
	var motion := path.length()
	var valid := trail.size() >= 4
	if valid:
		var newest := Vector3(trail[0].x,trail[0].y,trail[0].z)
		valid = newest.distance_squared_to(focus) < 225.
	var at_speed := trail[0].w if valid else motion
	if at_speed <= 5. or motion <= 6.:
		return Vector2.ZERO
	var lead := 0.
	var tail := 0.
	var pressure := 0.
	if _terrain.call("is_water",focus.x,focus.z):
		var height := absf(focus.y - float(_terrain.call("water_at",focus.x,focus.z)))
		lead = 1.-smoothstep(.96,2.52,height)
	if valid:
		var wing := Vector2(-path.y,path.x)/motion
		var drift := Vector2(trail[1].x-trail[0].x,trail[1].z-trail[0].z)
		pressure = clampf(drift.dot(wing)*.91,-.33,.33)
		# The fourth sample bounds the shader curve; its foam has faded.
		for i in 3:
			var q: Vector4 = trail[i]
			if not _terrain.call("is_water",q.x,q.z):
				continue
			var height := absf(q.y - float(_terrain.call("water_at",q.x,q.z)))
			var decay := 1.-smoothstep(.097,.315,.08*(i+1))
			tail = maxf(tail,(1.-smoothstep(.92,2.61,height))*decay)
	var speed_gain := smoothstep(5.,19.,at_speed)
	return Vector2(maxf(lead,.81*tail)*speed_gain,pressure)



func _body_wake(pos: Vector3, velocity: Vector3) -> Vector2:
	# Use the same point and gate as world_bird_dir and the visible wake.
	var focus := pos + Vector3.UP*.111
	if _visual != null:
		var actual := _visual.to_global(Vector3(0.,.111,0.))
		if actual.distance_squared_to(pos) < 9.:
			focus = actual
	var history := PackedVector4Array()
	if _trail_probe:
		history = _terrain.call("wake_trail")
	return _wake_energy(focus, velocity, history)


func _water_mix(pos: Vector3, velocity: Vector3, state: Dictionary, pace: float, far: float, landscape: float, dt: float) -> void:
	var wake := Vector2.ZERO
	if not state.grounded and float(state.altitude) < 27.:
		wake = _body_wake(pos,velocity)
	_shore = maxf(wake.x,maxf(_surface_mix.x,_surface_mix.y))
	if _shore > .035:
		_last_sheet = _clock
		_sheet_origin = pos
	_spread = clampf(wake.y+.86*(_surface_mix.y-_surface_mix.x),-.82,.82)
	var skim := _shore if state.action=="Water_Skim" else .45*_shore
	var pool := (.185+.064*(1.-_rapid))*_water + .089*skim
	var run := .227*_rapid*(1.-.30*_foam)
	_bed("water", pool*(1.-.49*_fall)*landscape, .925+.071*_rapid+.043*skim, 4.85, dt)
	_bed("riffle", run*landscape, (.81+.36*smoothstep(.35,2.3,_flow_speed))*_water_rate, 5.06, dt)
	_bed("falls", .249*_fall*landscape, .99*_fall_rate, 3.16, dt)
	_bed("spume", .149*_foam*landscape, (.978+.051*_storm)*_fall_rate, 4.62, dt)
	_bed("wake", (.145+.059*pace)*_shore*far*_fx_gain, .91+.247*pace, 19.2, dt)


func _plant_sound(crown: Vector3) -> void:
	var cell := Vector2i(floori(crown.x/32.),floori(crown.z/32.))
	if not _crowns.has(cell):
		_crowns[cell] = []
	_crowns[cell].append(crown)
	_tree_count += 1


func _index_canopy() -> void:
	# The atlas and soundscape share the same plantings. The painted density
	# alone also covers some dry clearings, rocky slopes and open lake water.
	# Snapshot static positions once: no GPU readback, tree walk or ray cast
	# while flying. Height is an acoustic estimate from the species bounds.
	for owner_node: Node in [_terrain,get_node_or_null("../Forest")]:
		if owner_node == null:
			continue
		for batch: Node in owner_node.get_children():
			if not batch is MultiMeshInstance3D:
				continue
			var instances := (batch as MultiMeshInstance3D).multimesh
			if instances == null or not instances.has_meta("survey_grove"):
				continue
			var points: PackedVector2Array = instances.get_meta("survey_grove")
			var lift := 5.
			if instances.mesh != null:
				lift = clampf(instances.mesh.get_aabb().end.y*.69,2.,10.4)
			for q in points:
				var base := float(_terrain.call("height_at",q.x,q.y))
				_plant_sound(Vector3(q.x,base+lift,q.y))


func _canopy_at(p: Vector3) -> void:
	var cell := Vector2i(floori(p.x/32.),floori(p.z/32.))
	var closest := INF
	var weight := 0.
	_to_leaf = Vector3.ZERO
	for dx in range(-2,3):
		for dz in range(-2,3):
			var bucket := cell + Vector2i(dx,dz)
			if not _crowns.has(bucket):
				continue
			for top: Vector3 in _crowns[bucket]:
				var offset := top-p
				var d2 := offset.length_squared()
				if d2 >= 3364.:
					continue
				var dist := sqrt(d2)
				if dist < closest:
					closest = dist
					_near_tree = top
				var reach := 1.-smoothstep(2.,58.,dist)
				var density := reach*reach/(1.+.037*dist)
				weight += density
				_to_leaf += offset*(density/maxf(1.,dist))
	_to_leaf /= maxf(.20,weight*.83)
	_grove = 1.-exp(-.30*weight)
	# One nearby branch may rustle over a sparse bank; a high flyover only
	# hears the shared, distant canopy. Never fire a close brush from a void.
	_high_grove = (1.-smoothstep(4.,17.,closest))*maxf(.61,_grove)



func _probe(p: Vector3) -> void:
	# Sparse polar quadrature against the same physical height field/current
	# as the rendered shoreline. Weight nearby streams more than a far lake.
	var immersed := bool(_terrain.call("is_water",p.x,p.z))
	var dry := Vector2.ZERO
	var dry_range := INF
	var trees := 0.
	if _tree_count == 0 and not immersed:
		trees = float(_terrain.call("forest_at",p.x,p.z))*2.
	var nearest := INF
	var trunk := INF
	var total := 0.0
	var rapid_weight := 0.0
	var representative := 0.0
	var speed_total := 0.0
	_to_water = Vector3.ZERO
	_to_rapid = Vector3.ZERO
	_to_leaf = Vector3.ZERO
	_near_bank = p
	_near_tree = p
	for radius: float in MEASURE_RADII:
		for i in (1 if radius == 0. else 8):
			var dir := Vector2.from_angle(i*TAU/8.)
			var q := Vector2(p.x,p.z)+dir*radius
			var wet := bool(_terrain.call("is_water",q.x,q.y))
			if _tree_count == 0 and radius == 22. and not wet:
				var tree := float(_terrain.call("forest_at", q.x, q.y))
				trees += tree
				_to_leaf += Vector3(dir.x,0.,dir.y)*tree
				var crown := Vector3(q.x,float(_terrain.call("height_at",q.x,q.y))+7.5,q.y)
				var metric := crown.distance_to(p)/(tree+.001)
				if metric < trunk and tree > .044:
					trunk = metric
					_near_tree = crown
			if not wet:
				if immersed and radius < dry_range:
					dry = q
					dry_range = radius
				continue
			var h := float(_terrain.call("water_at", q.x, q.y))
			var point := Vector3(q.x,h,q.y)
			var offset := point-p
			var distance := offset.length()
			if distance < nearest:
				nearest = distance
				_near_bank = point
			var weight := (1.-smoothstep(0.,56.,distance))/(1.+distance*.040)
			if weight <= .0001:
				continue
			var motion := .0
			if _wet_probe:
				var flow: Vector2 = _terrain.call("water_current",q.x,q.y)
				motion = flow.length()
			else:
				# Keeps this module portable to a bare V1 terrain.
				var width := float(_terrain.call("river_width",q.y))
				if absf(q.x-float(_terrain.call("river_center",q.y))) < width and h <= 12.1:
					motion = lerpf(1.32,.16,smoothstep(24.,63.,width))
			var rapid := smoothstep(.28,1.65,motion)
			var bearing := offset / maxf(distance,1.0)
			_to_water += bearing*weight
			_to_rapid += bearing*weight*rapid
			total += weight
			rapid_weight += weight*rapid
			var relative := weight*weight
			speed_total += relative*motion
			representative += relative
	# Resolve the nearest real shoreline for dusk voices. There is no
	# close reed bed directly under the listener in the middle of a lake.
	_bank_distance = INF
	if nearest < 56. and (not immersed or dry_range < INF):
		var wet_end := Vector2(_near_bank.x,_near_bank.z)
		var land_end := dry if immersed else Vector2(p.x,p.z)
		for j in 3:
			var middle := (wet_end+land_end)*.5
			if _terrain.call("is_water",middle.x,middle.y):
				wet_end = middle
			else:
				land_end = middle
		_near_bank = Vector3(wet_end.x,float(_terrain.call("water_at",wet_end.x,wet_end.y)),wet_end.y)
		_bank_distance = _near_bank.distance_to(p)

	_to_water /= maxf(total,.05)
	_to_rapid /= maxf(rapid_weight,.05)
	_to_leaf /= maxf(trees*.47,.35)
	_flow_speed = speed_total / maxf(representative,.0001)
	_water = 1.-smoothstep(3.,56.,nearest)
	_rapid = _water*(.72*smoothstep(.32,1.64,_flow_speed)+.28*rapid_weight/maxf(total,.05))
	var above := p.y - float(_terrain.call("surface_at", p.x,p.z))
	if _tree_count > 0:
		_canopy_at(p)
	else:
		# Older terrain without the atlas still supports an approximate bed.
		_grove = smoothstep(.045,.57,trees*.1)*(1.-smoothstep(14.,68.,above))
		_high_grove = _grove*(1.-smoothstep(8.,23.,above))
	var meadow := (1.-smoothstep(128.,178.,absf(p.x-32.))) * (1.-smoothstep(238.,289.,absf(p.z-35.)))
	var white := 1.-smoothstep(23.,97.,Vector2(p.x+250.,p.z-110.).length())
	_blades = maxf(meadow,white)*(1.-smoothstep(3.,23.,above))*(1.-_water)
	_fall = 0.
	_foam = 0.
	_to_falls = Vector3.ZERO
	_to_foam = Vector3.ZERO
	for f: Vector4 in _terrain.FALLS:
		var toe := f.x + (-1.2 if f.x > 0. else 1.2)
		var low := Vector3(toe, _terrain.SEA, f.y + 12.)
		var lip := Vector3(f.x, f.z, f.y)
		var near := Geometry3D.get_closest_point_to_segment(p, lip, low)
		var distance := near.distance_to(p)
		var behind := smoothstep(4.,33.,f.y-p.z)*(1.-smoothstep(f.z-3.,f.z+8.,p.y))
		var presence := (1.-smoothstep(f.w,113.,distance))*(1.-.54*behind)
		if presence > _fall:
			_fall = presence
			_to_falls = (near-p)/maxf(distance,f.w)
		var foot := low.distance_to(p)
		var spray := (1.-smoothstep(f.w,58.,foot))*(1.-.88*behind)
		if spray > _foam:
			_foam = spray
			_to_foam = (low-p)/maxf(foot,f.w)
	if _ravines:
		for reach:PackedVector3Array in _ravines.reaches:
			var source:=Geometry3D.get_closest_point_to_segment(p,reach[0],reach[1])
			var radius:=source.distance_to(p)
			var loudness:=.79*(1.-smoothstep(3.,79.,radius))
			if loudness>_fall:
				_fall=loudness
				_to_falls=(source-p)/maxf(2.,radius)
			var splash:=.67*(1.-smoothstep(2.,39.,reach[1].distance_to(p)))
			if splash>_foam:
				_foam=splash
				_to_foam=(reach[1]-p).normalized()


func _arc_time(a: Vector3, b: Vector3, dt: float) -> float:
	# Return the crossing time in the actual 16 m clear aperture. A near
	# miss, teleport, grazing the rim or circling the site earns no sound.
	if not ((a.z > 0. and b.z <= 0.) or (a.z < 0. and b.z >= 0.)):
		return -1.
	if a.distance_to(b) > maxf(2.5,118.*dt) or absf(a.z-b.z) < 3.*dt:
		return -1.
	var phase := a.z/(a.z-b.z)
	var at := a.lerp(b,phase)
	return phase if at.length_squared() < 256. else -1.


func _stones(pos: Vector3, ear: Vector3, gust: float, dt: float) -> void:
	# These are parts of the scene, not world-space constants. A user can
	# move or remove the landmarks without leaving sound hanging in the air.
	if _clock >= _site_scan:
		_ring = get_node_or_null("../Landmarks/observatory") as Node3D
		_brass = get_node_or_null("../Landmarks/grove") as Node3D
		_site_scan = _clock + 3.
	if is_instance_valid(_ring):
		var at := _ring.to_local(pos)-Vector3.UP*27.
		if _arc_valid and _clock > _next_arc and _arc_time(_arc_from,at,dt) >= 0.:
			var speed := smoothstep(7.,46.,absf(_arc_from.z-at.z)/dt)
			_hit("arch","arch",.235+.101*speed,.91+.19*speed)
			_next_arc = _clock + 2.8
		_arc_valid = true
		_arc_from = at
	else:
		_arc_valid = false
	if not is_instance_valid(_brass) or _clock < maxf(_next_brass,_chorus_until):
		return
	var hanging := _brass.to_global(Vector3(0.,3.42,-3.9))
	var distance := hanging.distance_to(ear)
	if distance > 49. or (gust < .31 and _storm < .41 and distance > 19.):
		return
	_chorus_at = hanging
	_chorus_key = "brass_"+str(_rng.randi_range(0,1))
	_hit(_chorus_key,"chime",.091+.031*gust+.014*_storm,_rng.randf_range(.947,1.035))
	_chorus_until = _clock + 2.5
	_next_brass = _clock + _rng.randf_range(12.4,26.8)
	_swift_in = maxf(_swift_in,1.9)



func _wild_probe() -> void:
	# Ownership matters: importing another Solo scene into the same tree
	# must not make its birds sound in this scene.
	if not is_instance_valid(_wildlife):
		for node: Node in get_tree().get_nodes_in_group("seven_winds_wildlife"):
			if get_parent().is_ancestor_of(node) and node.has_method("swift_centres"):
				_wildlife = node
				break
	if is_instance_valid(_wildlife):
		_swift_centres = _wildlife.call("swift_centres")
	else:
		_swift_centres.clear()


func _field(label: String, delta_pos: Vector3, right: Vector3, target: float, dt: float) -> void:
	var level: float = _field_gain[label]
	if level == 0. and target <= 0.:
		if absf(float(_pan[label])) > .0001:
			_locate(label, 0., 2.)
		return
	# The first note needs the new emitter's bearing, not the last one's.
	_locate(label, delta_pos.dot(right)/maxf(3.,delta_pos.length()), 2. if level == 0. else dt)
	level = lerpf(level, target, 1.-exp(-dt*(19.0 if target>level else 10.4)))
	if absf(level-target) < .00025:
		level = target
	if _field_gain[label] != level:
		var amp: AudioEffectAmplify = _field_levels[label]
		amp.volume_db = linear_to_db(maxf(.0001,level))
		_field_gain[label] = level


func _life(pos: Vector3, ear: Vector3, right: Vector3, speed: float, quiet: float, dt: float) -> void:
	_swift_in -= dt
	_call_in -= dt
	_brush_in -= dt
	var daylight := 1.-smoothstep(.28,.92,maxf(_storm,_night))
	# Keep the chirp attached to the same flock throughout the phrase. Move
	# neither the sampled voice nor its bus; only pan and fade the fixed send.
	if _clock < _flock_until or (_swift_in <= 0. and daylight > .35):
		_wild_probe()
	if _swift_in <= 0. and daylight > .35 and not _swift_centres.is_empty():
		var nearest := INF
		var candidate := -1
		for i in _swift_centres.size():
			var d := ear.distance_to(_swift_centres[i])
			if d < nearest:
				nearest = d
				candidate = i
		if nearest < SWIFT_FADE*.73 and candidate >= 0:
			_flock_index = candidate
			_flock_until = _clock+2.03
			_hit("swift_"+str(_rng.randi_range(0,1)), "swift", .093, _rng.randf_range(.91,1.05))
			_swift_in = _rng.randf_range(6.72,14.27)
			_call_in = maxf(_call_in,2.1)
		else:
			_swift_in = .157
	var flock_gain := .0
	if _clock < _flock_until and _flock_index >= 0 and _flock_index < _swift_centres.size():
		_flock_at = _swift_centres[_flock_index]
		var distance := _flock_at.distance_to(ear)
		flock_gain = (1.-smoothstep(8.,SWIFT_FADE,distance))*daylight*(.74+.26*quiet)
	_field("flock", _flock_at-ear, right, flock_gain, dt)

	var noon := _storm < .27 and _night < .55
	var brush := _high_grove > .33 and _brush_in <= 0. and speed > 17. and _clock >= _chorus_until
	if brush:
		_chorus_key = "brush"
		_chorus_at = _near_tree if _near_tree.distance_squared_to(pos) > 1. else pos + right*4.
		_chorus_until = _clock + 1.35
		_brush_in = _rng.randf_range(3.2,6.65)
		_hit("brush","brush",.16+.065*_high_grove,_rng.randf_range(.89,1.15))
	elif _call_in <= 0. and _clock >= _chorus_until:
		var label := ""
		var gain := .0
		if _bank_distance < 46. and _water > .31 and _fall < .27 and _storm < .18 and maxf(_night,_dusk) > .53 and speed < 24.:
			label = "marsh"
			gain = .067+.053*_water
			_chorus_at = _near_bank
		elif _grove > .31 and speed < 34.:
			if noon:
				label = "call_"+str(_rng.randi_range(0,1))
				gain = .069+.039*_grove
			elif _night > .75 and _storm < .28:
				label = "nightbird"
				gain = .049+.029*_grove
			_chorus_at = _near_tree
		if not label.is_empty():
			_chorus_key = label
			_chorus_until = _clock+2.45
			_hit(label,"call",gain*quiet,_rng.randf_range(.89,1.08))
			_call_in = _rng.randf_range(8.7,21.5)*(1.-.41*_dawn)
			_swift_in = maxf(_swift_in,2.4)
		else:
			_call_in = .57
	var chorus_gain := 0.
	if _clock < _chorus_until:
		var dist := _chorus_at.distance_to(ear)
		var range_max := 57. if _chorus_key == "brush" else 71.
		chorus_gain = 1.-smoothstep(6.,range_max,dist)
		if _chorus_key.begins_with("call_"):
			chorus_gain *= daylight
		elif _chorus_key == "nightbird":
			chorus_gain *= _night
		elif _chorus_key == "marsh":
			chorus_gain *= maxf(_night, _dusk)*(1.-_storm)
	_field("chorus", _chorus_at-ear, right, chorus_gain, dt)



func _locate(label: String, bearing: float, dt: float) -> void:
	var target := clampf(bearing,-1.,1.) * float(PAN_LIMIT[label])
	var value := lerpf(float(_pan[label]), target, 1.0 - exp(-6.2*dt))
	if absf(value - float(_pan[label])) > .0001:
		_pan[label] = value
		var fx: AudioEffectPanner = _surround[label]
		fx.pan = value


func _bed(label: String, target: float, pitch: float, response: float, dt: float) -> void:
	var voice: AudioStreamPlayer = _voices[label]
	var fade := 1.0 - exp(-response*dt)
	var level := lerpf(float(_layers[label]), target, fade)
	if level < 0.0004 and target < 0.0004:
		if voice.playing:
			voice.stop()
		_layers[label] = 0.0
		return
	if not voice.playing or absf(float(_layers[label]) - level) > 0.000001:
		var trim: AudioEffectAmplify = _bed_levels[label]
		trim.volume_db = linear_to_db(maxf(level, 0.0001))
	_layers[label] = level
	if not voice.playing:
		voice.pitch_scale = pitch
		_has_played = true
		voice.play(_rng.randf_range(0.0, voice.stream.get_length() * 0.82))
	elif absf(voice.pitch_scale - pitch) > 0.00005:
		voice.pitch_scale = lerpf(voice.pitch_scale, pitch, fade)


func _hit(label: String, category: String, level: float, pitch: float) -> void:
	if muted or not _focused or _gain < 0.0001 or volume <= 0.0 or level < 0.0001:
		return
	var voice: AudioStreamPlayer = _voices[label]
	if effects_volume == 0.0 and voice.bus in [_bus + "_foley",_bus + "_wings"]:
		return
	if voice.playing:
		if label not in RETRIGGER:
			return
		var other: AudioStreamPlayer = _voices[label + "_tail"]
		if not other.playing or other.get_playback_position() > voice.get_playback_position():
			voice = other
	# stop() clears even a just-finished playback not yet released by the
	# mixer's housekeeping pass. Set gain only on an empty handle, then play.
	voice.stop()
	_has_played = true
	voice.pitch_scale = pitch
	voice.volume_db = linear_to_db(level)
	voice.play()
	_events[category] += 1


func _dodge_sound() -> void:
	# The dodge can start up to 9 m above water. A plume has a light spray;
	# a river needs an actual contact, not merely an animation name.
	var pos := _bird.global_position
	var rate := _rng.randf_range(.91,1.08)
	for f: Vector4 in _terrain.FALLS:
		if pos.y > _terrain.SEA+4. and pos.y < f.z+19. and Vector2(pos.x-f.x,pos.z-f.y-10.).length() < 23.:
			_last_splash = "mist"
			_hit("mist","splash",.359,rate)
			return
	var body := _bird as CharacterBody3D
	var touch := _body_wake(pos,body.velocity).x if body != null else 0.
	# Let a few drops follow a real pull-up, but never a warp/reset or
	# a high dry pass. This clock is independent of volume and bus gain.
	var age := _clock-_last_sheet
	if age < .32 and pos.distance_squared_to(_sheet_origin) < 400.:
		touch = maxf(touch,.25*(1.-smoothstep(0.,.32,age)))
	if touch > .025:
		_last_splash = "splash"
		_hit("splash","splash",lerpf(.18,.45,smoothstep(.04,.64,touch)),rate)
	elif _clock > _next_splay:
		_hit("splay","splay",.163,rate)
		_next_splay = _clock + 1.41


func _foley(s: Dictionary) -> void:
	var frame := float(s.get("frame", 0.0))
	var clip := str(s.action)
	var fresh := clip != _prev_action
	var grounded := bool(s.grounded)
	if not _prev_grounded and grounded and _prev_action != "" and s.mode in ["landing","perched"]:
		_hit("contact", "contact", 0.35, _rng.randf_range(0.94,1.04))
	# The controller plants at Landing frame 59 and releases the branch
	# on Takeoff frame 18. Resetting mid-flight must not sound like a launch.
	if _prev_grounded and not grounded and clip == "Takeoff":
		_hit("grip", "grip", .207, _rng.randf_range(.91,1.12))
	if fresh and clip == "Splash_Dodge" and _clock > _next_splash:
		_dodge_sound()
		_next_splash = _clock + 1.12
	if fresh and clip in ["Pullout","Flare","Air_Recover"]:
		if _clock > _next_splay:
			var pressure := 0.249 if clip == "Pullout" else 0.187
			_hit("splay","splay",pressure,_rng.randf_range(.91,1.08))
			_next_splay = _clock + 1.41
	var last := 0.0 if fresh else _prev_frame
	if clip in GESTURES:
		var notes: Array = GESTURES[clip]
		for i in notes.size():
			if last < notes[i] and frame >= notes[i]:
				_gesture(clip, i)
				break
	if clip in STROKES and _clock >= _next_beat:
		for marker: Vector2 in STROKES[clip]:
			var point := marker.x
			var crossed := last < point and frame >= point
			if last - frame > 0.5 and clip in ["Fly_Cruise","Fly_Sprint"]:
				crossed = point > last or point <= frame
			if not crossed:
				continue
			_wing_take = (_wing_take + _rng.randi_range(1,2)) % 3
			var strength := 0.191
			if clip in ["Takeoff","Landing","Splash_Dodge","Pullout"]:
				strength = 0.244
			elif clip in ["Fly_Sprint","Accelerate"]:
				strength = 0.204
			if s.get("wide", false):
				strength *= 0.72
			var rate := 1.15 if clip == "Fly_Sprint" else 1.0
			_wing_level = marker.y
			var wet := maxf(_surface_mix.x,_surface_mix.y)
			rate *= .954+.114*smoothstep(5.,42.,float(s.speed))-.068*wet
			strength *= 1.+.118*_pressure+.075*wet
			_hit("wing_"+str(_wing_take), "wing", strength*marker.y*_rng.randf_range(0.83, 1.09), rate*_rng.randf_range(0.94,1.08))
			_next_beat = _clock + 0.115
			break
	_prev_action = clip
	_prev_grounded = grounded
	_prev_frame = frame


func _gesture(clip: String, note: int) -> void:
	match clip:
		"Idle_Call":
			var rate: float = [.97, 1.04, .86][note]
			_hit("eechip", "bill", .132, rate * _rng.randf_range(.986, 1.014))
		"Idle_Preen":
			_hit("barbs", "feather", .117, _rng.randf_range(.92, 1.12))
		"Idle_Rouse":
			_hit("barbs", "feather", .189, _rng.randf_range(.72, .82))
		"Wet_Rouse":
			_hit("wet_shake", "shake", .248, _rng.randf_range(.97, 1.03))


func _weather_pulse(dt: float) -> void:
	if _storm < 0.67:
		_flash_in = 3.0
		_thunder_in = -1.0
		return
	_flash_in -= dt
	if _flash_in <= 0.0:
		storm_flash.emit()
		_thunder_in = 1.24
		_flash_in = _rng.randf_range(24.0, 46.0)
	elif _thunder_in > 0.0:
		_thunder_in -= dt
		if _thunder_in <= 0.0:
			_hit("thunder", "thunder", _rng.randf_range(0.38, 0.48), _rng.randf_range(0.88, 1.03))
