extends CharacterBody3D
## The bird is the playable character. 1 metre in the source = 1 world unit.
## World motion belongs to this controller; the 75-bone rig supplies the pose.
## Public surface: get_status(), get_camera(), set_weather(), set_wind_*().

const MIN_X := -675.0
const MAX_X := 1687.0
const LIMIT_Z := 675.0
const MAP_CENTRE := Vector3((MIN_X + MAX_X) * 0.5, 0.0, 0.0)
const WIND := preload("res://wind.gd")
const PERCH := preload("res://perch.gd")
const DIRECTOR := preload("res://tour.gd")
const PAD := preload("res://wingpad.gd")
const WATER_RIG := "res://assets/player/water_flights.glb"
const WATER_CLIPS := ["Water_Skim", "Splash_Dodge", "Wet_Rouse"]
const CEILING := 490.0
const FALLS := preload("res://terrain.gd").FALLS
const CRUISE := 17.0
const CRUISE_PITCH := -0.315
const AIR_BOOM := 1.94
const PANORAMA_BOOM := 3.26
const MIN_AIR_BOOM := 1.65
const MAX_LENS_FOV := 72.
const CLEARANCE := 1.65
const MAX_AIRSPEED := 64.0
const MAX_LIFT := 37.0
const PATH_SAMPLES := [1.1, 2.3, 3.8, 5.5, 7.5, 9.5, 12.0, 15.0, 18.5, 22.0, 26.0, 31.0, 37.0, 44.0, 52.0, 61.0, 71.0, 82.0, 94.0]
const HULL_RING := [
	Vector3(0,0,-0.70), Vector3(0.50,0,-0.50), Vector3(0.70,0,0), Vector3(0.50,0,0.50),
	Vector3(0,0,0.70), Vector3(-0.50,0,0.50), Vector3(-0.70,0,0), Vector3(-0.50,0,-0.50)
]
const SKIM := 0.90
const ANCHOR := Vector3(0, 0.111, 0)
# The centre of the authored toe grip lies 13 mm in front of the rig.
const GRIP_FORWARD := .013
const TOUCHDOWN := .8 + 59. / 60.
const RELEASE := .30
const ROOST_RANGE := 106.
const FALCON := preload("res://assets/peregrine.glb")
const KEYS := {
	"sapsan_forward": KEY_W, "sapsan_back": KEY_S,
	"sapsan_left": KEY_A, "sapsan_right": KEY_D,
	"sapsan_up": KEY_SPACE, "sapsan_down": KEY_CTRL, "sapsan_boost": KEY_SHIFT,
	"sapsan_land": KEY_E, "sapsan_reset": KEY_R, "sapsan_cursor": KEY_ESCAPE,
	"sapsan_camera": KEY_C, "sapsan_tour": KEY_P, "sapsan_cinema": KEY_X
}
# Short bouts of corrective strokes between long unpowered glides.
const GLIDE_PAUSES := [15.4, 18.3, 12.9, 21.3]
# These one-shots end on frame zero of the stated successor. Crossfading
# from the stopped last frame suppresses the first beats of the next stroke.
const MATCHED_ENDS := {
	"Glide_to_Fly": ["Fly_Cruise"], "Fly_to_Glide": ["Glide"],
	"Accelerate": ["Fly_Sprint"], "Decelerate": ["Fly_Cruise", "Fly_to_Glide"],
	"Dive_Enter": ["Dive"], "Takeoff": ["Fly_Cruise"], "Flare": ["Landing"],
}
const LOOPS := ["Fly_Cruise", "Fly_Sprint", "Glide", "Dive"]
const REST := ["Idle_Breathe", "Idle_Scan", "Idle_Preen", "Idle_Breathe", "Idle_Rouse", "Idle_Scan", "Idle_Call"]

var _terrain: Node3D
var _wind := WIND.new()
var _air := Vector3.ZERO
var _wind_label := ""
var _wet_until := -1.0
var _can_dodge_until := -1.0
var _dodge_cooldown := 0.0
var _show_currents := true
var _camera: Camera3D
var _stage: Node3D
var _bird: Node3D
var _player: AnimationPlayer
var _rig: Skeleton3D
var _spawn: Vector3
var _previous: Vector3
var _trail_point: Vector3
var _trail_attitude := Vector3.ZERO
var _last_display := 0.
var _resume_phase := false
var _prev_attitude := Vector3.ZERO
var _yaw := 0.0
var _heading := 0.0
var _pitch := CRUISE_PITCH
var _lens_yaw := 0.0
var _lens_pitch := CRUISE_PITCH
var _lens_bank := 0.0
var _lens_lead := 0.0
var _lens_lift := 0.0
var _zoom := 1.0
var _boom := AIR_BOOM
var _boom_rate := 0.0
var _lens_limit := 20.0
var _lens_hold := 0.0
var _lens_sweep := PhysicsShapeQueryParameters3D.new()
var _glass_query := PhysicsShapeQueryParameters3D.new()
var _glass_aspect := 0.0
var _perch_arc := 0.0
var _intro := 0.0
var _wide := false
var _tour := DIRECTOR.new()
var _cinema := false
var _prior_cinema := false
var _prior_wide := false
var _director_clock := 0.0
var _telephoto := 0.0
var _close_glide := 0.0
var _dolly := Vector3(0, 0, AIR_BOOM)
var _director_mix := 0.0
var _mouse_nudge := 0.0
var _tour_up := false
var _tour_fast := false
var _gamepad: PAD
var _stick_view := false
var _orbit := false
var _orbit_yaw := 0.0
var _orbit_pitch := 0.0
var _last_mouse := 0.0
var _mode := "flight"
var _age := 0.0
var _speed := CRUISE
var _vertical := 0.0
var _time := 0.0
var _roll := 0.0
var _nose := 0.0
var _is_diving := false
var _pulled_out := 0.0
var _curve := 0.0
var _yaw_velocity := 0.0
var _thrust_accel := 0.0
var _brake_pressure := 0.0
var _dive_time := 0.0
var _load_factor := 0.0
var _flight_lens := 0.0
var _lens_speed := 0.0
var _dive_lens := 0.0
var _motion := Vector3.ZERO
var _motion_lag := Vector3.ZERO
var _open_air := 0.
var _glide_arc := 0.
var _distance_phase := 0.
var _grounded := false
var _altitude := 0.0
var _hint := ""
var _hint_time := 0.0
var _pad := Vector3.ZERO
var _pad_heading := 0.0
var _roosts: Node3D
var _support: Node3D
var _support_rest := Basis.IDENTITY
var _support_loaded := false
var _support_kind := ""
var _support_label := ""
var _perch_side := 1.
var _next_roost_scan := 0.
var _next_roost_hint := 0.
var _roost_visible := false
var _branch_sweep := PhysicsShapeQueryParameters3D.new()
var _perches: Array[MeshInstance3D] = []
var _rest_index := 0
var _flare_time := -1.0
var _approach_start := Vector3.ZERO
var _flare_tangent := Vector3.ZERO
var _go_around := 0.0
var _path_limit := MAX_AIRSPEED
var _canopy_query := PhysicsShapeQueryParameters3D.new()
var _perch_query := PhysicsShapeQueryParameters3D.new()
var _clear_trunk := 0.0
var _auto_turn := false
var _edge_pressure := 0.
var _edge_normal := Vector3.ZERO
var _edge_sign := 1.
var _water_lens := 0.
var _clip := ""
var _clip_time := 0.0
var _pose_time := 0.0
var _hold_bank := false
var _bank_blend := 0.0
var _plumes := preload("res://plumage.gd").new()
var _free_glide := 0.0
var _stroke_time := 0.0
var _cadence := 0

func _ready() -> void:
	_terrain = get_node("../Terrain")
	_roosts = get_node_or_null("../Roosts") as Node3D
	var span := SphereShape3D.new()
	span.radius = .64
	_branch_sweep.shape = span
	_branch_sweep.collision_mask = 1
	_wind.name = "Wind"
	add_child(_wind)
	_wind.setup(_terrain)
	_spawn = global_position
	_spawn.y = _surface(_spawn) + 29.0
	collision_layer = 2
	collision_mask = 1
	motion_mode = MOTION_MODE_FLOATING
	safe_margin = 0.002
	var shape := SphereShape3D.new()
	shape.radius = 0.10
	var physical := CollisionShape3D.new()
	physical.name = "FalconHull"
	physical.shape = shape
	var sweep := SphereShape3D.new()
	sweep.radius = 0.70
	_canopy_query.shape = sweep
	_canopy_query.collision_mask = 1
	var lens_space := CylinderShape3D.new()
	lens_space.radius = 2.86
	lens_space.height = 1.60
	_perch_query.shape = lens_space
	_perch_query.collision_mask = 1
	var lens_path := SphereShape3D.new()
	lens_path.radius = 0.63
	_lens_sweep.shape = lens_path
	_lens_sweep.collision_mask = 1
	_glass_query.shape = SphereShape3D.new()
	_glass_query.collision_mask = 1
	physical.position = ANCHOR
	add_child(physical)
	for key in KEYS:
		if InputMap.has_action(key):
			continue
		InputMap.add_action(key)
		var event := InputEventKey.new()
		event.physical_keycode = KEYS[key]
		InputMap.action_add_event(key, event)
	_stage = Node3D.new()
	_stage.name = "Visuals"
	add_child(_stage)
	_stage.top_level = true
	_bird = FALCON.instantiate() as Node3D
	_stage.add_child(_bird)
	_player = _bird.find_children("*", "AnimationPlayer")[0] as AnimationPlayer
	_rig = _bird.find_children("*", "Skeleton3D")[0] as Skeleton3D
	_plumes.bind(_rig)

	_import_water_clips()
	for loop in LOOPS:
		_player.get_animation(loop).loop_mode = Animation.LOOP_LINEAR
	_player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	_camera = Camera3D.new()
	_camera.name = "ChaseCamera"
	_camera.near = 0.046
	_camera.far = 4800.0
	add_child(_camera)
	_camera.top_level = true
	_camera.current = true
	_reset()
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _import_water_clips() -> void:
	# Keep the original V4.2 scene reusable: do not append to its shared library
	# or instantiate a second visible falcon. Match bone names, not object IDs.
	if not ResourceLoader.exists(WATER_RIG):
		return
	var package := load(WATER_RIG) as PackedScene
	if package == null:
		return
	var source := package.instantiate()
	var players := source.find_children("*", "AnimationPlayer", true, false)
	if players.is_empty():
		source.free()
		push_warning("No animation player in " + WATER_RIG)
		return
	var donor := players[0] as AnimationPlayer
	var target_path := str(_player.get_node(_player.root_node).get_path_to(_rig))
	var combined := AnimationLibrary.new()
	var old := _player.get_animation_library("")
	for title in old.get_animation_list():
		combined.add_animation(title, old.get_animation(title))
	for title: String in WATER_CLIPS:
		var found := ""
		for candidate in donor.get_animation_list():
			if candidate == title or candidate.ends_with("|" + title):
				found = candidate
				break
		if found.is_empty():
			push_warning("Missing water animation: " + title)
			continue
		var anim := donor.get_animation(found).duplicate(true) as Animation
		var has_body := false
		for i in range(anim.get_track_count() - 1, -1, -1):
			var path := anim.track_get_path(i)
			var bone := str(path.get_subname(0)) if path.get_subname_count() else str(path.get_concatenated_names()).get_file()
			if _rig.find_bone(bone) < 0:
				anim.remove_track(i)
				continue
			has_body = has_body or bone == "Body"
			anim.track_set_path(i, NodePath(target_path + ":" + bone))
		if not has_body or anim.length < 0.15:
			push_warning("Water clip has no valid Body transform: " + title)
			continue
		anim.loop_mode = Animation.LOOP_LINEAR if title == "Water_Skim" else Animation.LOOP_NONE
		combined.add_animation(title, anim)
	_player.remove_animation_library("")
	_player.add_animation_library("", combined)
	source.free()

func set_weather(state: Dictionary) -> void:
	_wind.set_weather(state)

func set_wind_visible(display: bool) -> void:
	_show_currents = display
	_wind.visible = display and _wind.enabled

func set_wind_enabled(active: bool) -> void:
	_wind.enabled = active
	_wind.visible = active and _show_currents
	if not active:
		_air = Vector3.ZERO
		_wind_label = ""

func setup_pad(host: Node, chart: Control, hud: Control) -> void:
	_gamepad = PAD.new()
	_gamepad.name = "FlightPad"
	add_child(_gamepad)
	_gamepad.setup(host, chart, hud)

func _stick_camera(dt: float) -> int:
	if _gamepad == null:
		return 0
	if _gamepad.device < 0 and not _stick_view:
		return 0
	var buttons := _gamepad.consume()
	if _gamepad.look != Vector2.ZERO:
		_stick_view = true
		_orbit = true
		_orbit_yaw = wrapf(_orbit_yaw - _gamepad.look.x * dt * 2.45, -PI, PI)
		_orbit_pitch = clampf(_orbit_pitch - _gamepad.look.y * dt * 1.53, -.93, .96)
	elif _stick_view:
		_stick_view = false
		_orbit = Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT)
	if _gamepad.zoom != 0.:
		_zoom = clampf(_zoom + _gamepad.zoom * dt * .64, .71, 1.95)
	if (buttons & PAD.CENTRE) != 0:
		_orbit_yaw = 0.
		_orbit_pitch = 0.
		_zoom = 1.
	return buttons

func get_camera() -> Camera3D:
	return _camera

func wing_tips() -> PackedVector3Array:
	return _plumes.wing_tips()

func tour_path() -> PackedVector2Array:
	return _tour.ribbon

func set_cinema(active: bool) -> void:
	_cinema = active
	if _cinema:
		_wide = false
		_director_clock = 0.0

func set_tour(active: bool) -> void:
	if active == _tour.active:
		return
	if active:
		if _mode == "landing":
			_hint_for("Заверши посадку или прерви заход кнопкой A" if _gamepad != null and _gamepad.hints() else "Заверши посадку или прерви заход клавишей E")
			return
		if _mode == "perched":
			_takeoff()
		_prior_cinema = _cinema
		_prior_wide = _wide
		_mouse_nudge = 0.
		_tour_up = false
		_tour_fast = false
		_tour.start(global_position, _heading)
		set_cinema(true)
		_hint_for("Автополёт   ·   Y или левый стик, чтобы выйти" if _gamepad != null and _gamepad.hints() else "Автополёт   ·   P или управление, чтобы выйти", 2.3)
	else:
		_tour.stop()
		_yaw = _heading
		_cinema = _prior_cinema
		_wide = _prior_wide
		_hint_for("Свободный полёт", 1.15)

func get_status() -> Dictionary:
	var phase := 0.0
	if _player.current_animation != "":
		phase = _player.current_animation_position / maxf(_player.current_animation_length, 0.001)
	return {
		"mode": _mode, "speed": velocity.length(), "altitude": _altitude,
		"grounded": _grounded, "action": _clip, "frame": phase,
		"hint": _hint if _hint_time > 0.0 else "", "wide": _wide,
		"heading": _heading, "wind": _air, "wind_label": _wind_label,
		"cinema": _cinema, "tour": _tour.active, "chapter": _tour.chapter,
		"tour_progress": _tour.distance / _tour.length if _tour.joined else -1.,
		"roll": _curve, "diving": _is_diving, "water": _water(global_position),
		"perch_kind": _support_kind, "perch_label": _support_label,
		"perch_position": _pad, "perch_available": _roost_visible
	}

func _notification(what: int) -> void:
	# When the atlas pauses this node it cannot receive a released RMB.
	# Reconcile on resume instead of leaving free look latched indefinitely.
	if what == NOTIFICATION_PAUSED and _gamepad != null:
		_gamepad.quiet()
		_stick_view = false
	elif what == NOTIFICATION_UNPAUSED:
		_resume_phase = true
		_orbit = _orbit and Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT)
	elif what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_orbit = false

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_RIGHT:
			_orbit = event.pressed
		elif event.pressed:
			match event.button_index:
				MOUSE_BUTTON_LEFT: Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
				MOUSE_BUTTON_WHEEL_UP: _zoom = maxf(0.71, _zoom - 0.09)
				MOUSE_BUTTON_WHEEL_DOWN: _zoom = minf(1.95, _zoom + 0.09)
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		if _gamepad != null and _gamepad.hints():
			return
		# A slight vibration should not disengage a four-minute flight.
		# Hold RMB to look around without changing the course.
		if _tour.active and not _orbit:
			if _time - _last_mouse > 0.15:
				_mouse_nudge = 0.
			_mouse_nudge += event.relative.length()
			_last_mouse = _time
			if _mouse_nudge < 6.:
				return
			set_tour(false)
		_last_mouse = _time
		if _orbit or _mode == "perched":
			_orbit_yaw = wrapf(_orbit_yaw - event.relative.x * 0.0043, -PI, PI)
			_orbit_pitch = clampf(_orbit_pitch - event.relative.y * 0.003, -0.93, 0.96)
		else:
			if _mode == "flight" and not _auto_turn:
				_yaw = wrapf(_yaw - event.relative.x * 0.0024, -PI, PI)
			_pitch = clampf(_pitch - event.relative.y * 0.0022, -1.10, 0.22)

func _reset() -> void:
	_leave_support()
	_next_roost_hint = _time + .24
	_next_roost_scan = _time + .15
	_perch_side = 1.
	if _gamepad != null:
		_gamepad.quiet()
	_stick_view = false
	_plumes.reset()
	_plumes.dry()
	_tour.stop()
	_cinema = false
	_director_clock = 0.
	_telephoto = 0.0
	_close_glide = 0.0
	_director_mix = 0.
	_dolly = Vector3(0., 0., AIR_BOOM)
	_mouse_nudge = 0.
	_wet_until = -1.0
	_can_dodge_until = -1.0
	_dodge_cooldown = 0.0
	global_position = _spawn
	_previous = _spawn
	_trail_point = _spawn
	_trail_attitude = Vector3.ZERO
	_resume_phase = false
	_prev_attitude = Vector3.ZERO
	_air = Vector3.ZERO
	_wind_label = ""
	_mode = "flight"
	_heading = 0.0
	_yaw = 0.0
	_pitch = CRUISE_PITCH
	_orbit = false
	_orbit_yaw = 0.0
	_orbit_pitch = 0.0
	_intro = 0.0
	_zoom = 1.0
	_wide = false
	_last_mouse = -10.0
	_boom_rate = 0.0
	_lens_limit = 20.0
	_lens_hold = 0.0
	_perch_arc = 0.0
	_grounded = false
	_auto_turn = false
	_roll = 0.0
	_nose = 0.0
	_curve = 0.0
	_clear_forces()
	_flight_lens = 0.0
	_lens_speed = CRUISE
	_dive_lens = 0.0
	_motion = Vector3.ZERO
	_motion_lag = Vector3.ZERO
	_open_air = 0.
	_glide_arc = 0.
	_distance_phase = 0.
	_water_lens = 0.0
	_is_diving = false
	_pulled_out = 0.0
	_speed = CRUISE
	_vertical = 0.0
	velocity = _facing(_heading) * _speed
	_age = 0.0
	_hint_time = 0.0
	_flare_time = -1.0
	_altitude = _spawn.y - _surface(_spawn)
	_go_around = 0.0
	_path_limit = MAX_AIRSPEED
	_clear_trunk = 0.0
	_free_glide = 0.0
	_stroke_time = 0.0
	_cadence = 0
	_clip = ""
	_player.stop()
	_play("Glide", 0.0)
	_draw_player(_spawn, 0.0)
	_update_camera(_spawn, 0.0)

func _hint_for(text: String, seconds := 2.4) -> void:
	_hint = text
	_hint_time = seconds

func _surface(at: Vector3) -> float:
	return float(_terrain.call("surface_at", at.x, at.z))

func _water(at: Vector3) -> bool:
	return bool(_terrain.call("is_water", at.x, at.z))

func _ray(a: Vector3, b: Vector3) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(a, b, 1)
	query.hit_back_faces = true
	return get_world_3d().direct_space_state.intersect_ray(query)

func _facing(heading: float) -> Vector3:
	return Vector3(-sin(heading), 0.0, -cos(heading))

func _margin(at: Vector3) -> float:
	return minf(minf(at.x - MIN_X, MAX_X - at.x), LIMIT_Z - absf(at.z))


func _physics_process(dt: float) -> void:
	if Input.is_action_just_pressed("sapsan_cursor"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		_orbit = false
	if Input.is_action_just_pressed("sapsan_reset") or global_position.y < -250.0:
		_reset()
		return
	var buttons := _stick_camera(dt)
	if Input.is_action_just_pressed("sapsan_tour") or (buttons & PAD.TOUR) != 0:
		set_tour(not _tour.active)
	if _tour.active and (_gamepad != null and _gamepad.steers() or (buttons & PAD.LAND) != 0):
		set_tour(false)
	if _tour.active:
		for key in ["sapsan_forward", "sapsan_back", "sapsan_left", "sapsan_right", "sapsan_boost", "sapsan_up", "sapsan_down", "sapsan_land"]:
			if Input.is_action_pressed(key) or Input.is_action_just_pressed(key):
				set_tour(false)
				break
	if Input.is_action_just_pressed("sapsan_cinema") or (buttons & PAD.CAMERA) != 0:
		set_cinema(not _cinema)
		_hint_for("Кинокамера" if _cinema else "За крылом", 1.4)
	if Input.is_action_just_pressed("sapsan_camera") or (buttons & PAD.WIDE) != 0:
		set_cinema(false)
		_wide = not _wide
		_hint_for("Панорама" if _wide else "За крылом", 1.4)
	_trail_point = _previous
	_trail_attitude = _prev_attitude
	_previous = global_position
	_prev_attitude = Vector3(_nose, _heading, _roll)
	_age += dt
	_intro += dt
	_time += dt
	_hint_time -= dt
	_clip_time += dt
	_altitude = maxf(0.0, global_position.y - _surface(global_position))
	if Input.is_action_just_pressed("sapsan_land") or (buttons & PAD.LAND) != 0:
		match _mode:
			"perched": _takeoff()
			"flight": _request_landing()
			"landing":
				if _flare_time < TOUCHDOWN:
					_abort_landing()
	if _mode != "flight":
		_air = Vector3.ZERO
		_wind_label = ""
	match _mode:
		"perched": _resting()
		"takeoff": _launch(dt)
		"flight":
			_fly(dt)
			_scan_roosts()
		"landing": _land(dt)
	global_position.x = clampf(global_position.x, MIN_X, MAX_X)
	global_position.z = clampf(global_position.z, -LIMIT_Z, LIMIT_Z)
	global_position.y = clampf(global_position.y, _surface(global_position), CEILING)
	_altitude = maxf(0.0, global_position.y - _surface(global_position))
	_grounded = _mode == "perched" or (_mode == "takeoff" and _age < RELEASE) or (_mode == "landing" and _flare_time >= TOUCHDOWN)
	# Actual displacement includes lift and excludes motion blocked by a cliff.
	velocity = (global_position - _previous) / dt

func _resting() -> void:
	if is_instance_valid(_support):
		_pad = _support_position()
		global_position = _pad
	elif _support_loaded:
		_leave_support()
		_takeoff()
		return
	if _clip_time >= _player.get_animation(_clip).length - 0.035:
		_rest_index = (_rest_index + 1) % REST.size()
		_play(REST[_rest_index], 0.13)

func _takeoff() -> void:
	if is_instance_valid(_support) and not _launch_clear(_pad, _pad_heading):
		_hint_for("Взлёт перекрыт ветвями.")
		return
	_mode = "takeoff"
	_path_limit = MAX_AIRSPEED
	_age = 0.0
	_yaw = _heading
	_vertical = 0.0
	_speed = 0.0
	_hint_time = 0.0
	_play("Takeoff", 0.11)

func _launch(_dt: float) -> void:
	# Sapsan V4.2: release the grip on frame 18 of 66.
	if is_instance_valid(_support):
		if _age < RELEASE:
			_pad = _support_position()
			global_position = _pad
		else:
			_leave_support()
	var lift := smoothstep(0.30, 0.88, _age)
	_speed = CRUISE * lift
	_vertical = 12.0 * smoothstep(0.30, 0.60, _age) * (1.0 - 0.55 * smoothstep(0.74, 1.1, _age))
	velocity = _facing(_heading) * _speed + Vector3.UP * _vertical
	move_and_slide()
	if _age >= 1.10:
		_support_kind = ""
		_support_label = ""
		_mode = "flight"
		_age = 0.0
		_play("Fly_Cruise", 0.075)

func _clear_forces() -> void:
	_yaw_velocity = 0.0
	_thrust_accel = 0.0
	_brake_pressure = 0.0
	_dive_time = 0.0
	_load_factor = 0.0
	_edge_pressure = 0.
	_edge_normal = Vector3.ZERO

func _return_flow(dt: float, steer: float, max_turn: float) -> void:
	# Blend the two nearest boundary normals at corners. Use predicted
	# ground travel so a crosswind cannot push the bird against the edge.
	var p := global_position
	var course := _facing(_heading)
	var travel := course * _speed + _air
	var horizon := 2.20 if not _is_diving else 2.65
	var ahead := p + travel * horizon
	var margin := _margin(p)
	var risk := _margin(ahead)
	if not _auto_turn and (risk < 18. or margin < 12.) and risk < margin:
		var contact := p.lerp(ahead, .62)
		var normal := Vector3(
			maxf(0., 96. - (contact.x - MIN_X)) - maxf(0., 96. - (MAX_X - contact.x)),
			0., maxf(0., 96. - (contact.z + LIMIT_Z)) - maxf(0., 96. - (LIMIT_Z - contact.z)))
		_edge_normal = normal.normalized()
		if _edge_normal == Vector3.ZERO:
			return
		_auto_turn = true
		# Commit to one side of the arc, even on a head-on approach where
		# tiny heading errors would otherwise reverse the turn repeatedly.
		var cross := course.cross(_edge_normal).y
		if absf(cross) < .16:
			cross = -steer if absf(steer) > .10 else course.cross(MAP_CENTRE - p).y
		_edge_sign = 1. if cross >= 0. else -1.
		_yaw = _heading
		_hint_for("Встречный ветер", 2.15)
	if _auto_turn:
		var escape := course.dot(_edge_normal)
		if escape > (.37 if absf(steer) > .12 else .82) and margin > 19.:
			# Retain the small angular lead so the final rate eases out
			# through the same bearing controller as a released stick.
			_auto_turn = false
		else:
			var assist := clampf(1. - steer * _edge_sign * .32, .68, 1.32)
			var rate := maxf(1.14, max_turn) * (.27 + .65 * _edge_pressure) * assist
			_yaw = wrapf(_yaw + _edge_sign * rate * dt, -PI, PI)
			# Limit the lead during a dive and while flying against the
			# wind. Once facing home, wait for the ground track to follow.
			var lead := clampf(angle_difference(_heading, _yaw), -.29, .29)
			_yaw = _heading + lead * (1. - smoothstep(.83, .98, escape))
	_edge_pressure = lerpf(_edge_pressure, 1. if _auto_turn else 0., 1. - exp(-dt * (3.4 if _auto_turn else 1.92)))
	if _edge_pressure < .0001:
		_edge_pressure = 0.

func _turn_air(dt: float, steer: float, max_turn: float) -> void:
	# The stick asks for a bearing. Accelerate the body into that turn and
	# let it settle onto the commanded bearing without overshooting on release.
	var error := angle_difference(_heading, _yaw)
	var command := clampf(error * 7.6, -max_turn * 1.16, max_turn * 1.16)
	if _tour.active and not _auto_turn:
		# The director already supplies a rate-limited path and a look-ahead.
		_heading = rotate_toward(_heading, _yaw, dt * max_turn * 1.38)
		_yaw_velocity = angle_difference(_prev_attitude.y, _heading) / dt
		command = clampf(error * 2.8 - steer * .83, -1., 1.)
	else:
		_yaw_velocity = lerpf(_yaw_velocity, command, 1. - exp(-dt * 19.))
		var delta := clampf(_yaw_velocity * dt, minf(error, 0.), maxf(error, 0.))
		_heading = wrapf(_heading + delta, -PI, PI)
		# Centripetal demand inclines the flight plane, with an anticipatory
		# contribution from the stick to start rolling before the turn.
		var demand := atan2(_yaw_velocity * maxf(_speed, 10.), 9.81)
		var bank := lerpf(steer, -_edge_sign, _edge_pressure)
		command = clampf(.72 * demand / 1.2 - .33 * bank, -1., 1.)
	_curve = lerpf(_curve, command, 1. - exp(-dt * 6.8))

func _airspeed(dt: float, target: float, power: bool, pitch_input: float) -> void:
	if _tour.active and not _auto_turn:
		_speed = move_toward(_speed, target, dt * (21.5 if _speed > target else 14.5))
		_thrust_accel = 0.
		return
	# Gravity contributes tangential acceleration along the air-relative
	# trajectory. Pulling up trades some of the dive speed for height.
	var path_angle := atan2(_vertical, maxf(6., _speed))
	var gravity := -9.81 * sin(path_angle)
	var bank_loss := 1.85 * _curve * _curve
	var induced := maxf(pitch_input, 0.) * (2.1 if power else 3.8)
	var trim := maxf(6.5, target - induced - bank_loss)
	var drag := .0064 * _speed * _speed
	var drive := 16.8 if power else 10.1
	var resistance := lerpf(5.9 + drag, 20.5 + drag, _brake_pressure)
	var response := lerpf(3.35 if power else 1.62, 6.5, _brake_pressure)
	if _pulled_out > 0. and _brake_pressure < .1:
		resistance *= .61
	var accel := clampf((trim - _speed) * response, -resistance, drive)
	accel += gravity * (1. - _brake_pressure) * (.47 if pitch_input > 0. else .83)
	_thrust_accel = lerpf(_thrust_accel, accel, 1. - exp(-dt * 12.5))
	_speed = clampf(_speed + _thrust_accel * dt, 6.35, 48.)

func _fly(dt: float) -> void:
	var steer := Input.get_axis("sapsan_left", "sapsan_right")
	var brake := Input.is_action_pressed("sapsan_back")
	var boost := Input.is_action_pressed("sapsan_boost") and not brake
	var push := Input.is_action_pressed("sapsan_forward") and not brake
	var vertical_input := Input.get_axis("sapsan_down", "sapsan_up")
	var thrust := 0.
	var analogue_pitch := false
	# Keyboard intent wins on its own axis. A partial trigger or stick
	# should not request a full sprint or powered dive.
	if _gamepad != null and _gamepad.device >= 0 and not _tour.active:
		if steer == 0.:
			steer = _gamepad.turn
		if vertical_input == 0. and _gamepad.lift != 0.:
			vertical_input = _gamepad.lift
			analogue_pitch = true
		if not (push or brake or boost):
			thrust = _gamepad.throttle
			brake = thrust < 0.
			push = thrust > 0.
			boost = _gamepad.sprint
	var max_turn := lerpf(1.72, 1.05, smoothstep(13.0, 49.0, _speed))
	max_turn *= 1. - .42 * smoothstep(15., 46., -_vertical)
	if _tour.active and not _auto_turn:
		_tour.sample(global_position, _heading, _speed, _air, dt)
		_yaw = _tour.heading
		steer = -_tour.rate
		# Hysteresis keeps a small correction from interrupting a stroke.
		_tour_up = _tour.climb > (1.3 if _tour_up else 4.5)
		_tour_fast = _tour.speed > (35.0 if _tour_fast else 40.0)
		vertical_input = 1.0 if _tour_up else 0.0
		var effort := _tour.effort()
		boost = _tour_fast and effort == 2
		push = effort == 1
	elif not _auto_turn:
		_yaw = wrapf(_yaw - steer * max_turn * dt, -PI, PI)
	_return_flow(dt, steer, max_turn)
	if _auto_turn:
		max_turn = maxf(1.14, max_turn)
	_turn_air(dt, steer, max_turn)
	var forward := _facing(_heading)
	var at := global_position
	var field := _wind.sample(at, forward)
	var drift: Vector3 = field.vector
	# Ctrl always wins over lift, and braking reduces lateral drift. Filter
	# velocity instead of accumulating forces: gusts cannot multiply speed.
	if vertical_input < 0.0:
		drift.y *= lerpf(1., .07, -vertical_input) if analogue_pitch else .07
	if brake:
		var resistance := lerpf(1., .15, -thrust) if thrust < 0. else .15
		drift.x *= resistance
		drift.z *= resistance
	if _edge_pressure > 0.:
		var stream := _edge_normal * minf(10., .41 * _speed)
		stream.y = maxf(0., drift.y) + (2.65 if vertical_input >= 0. else 0.)
		drift = drift.lerp(stream, _edge_pressure)
	_air = _air.lerp(drift, 1.0 - exp(-dt * 4.25))
	_air.y = minf(_air.y, maxf(0.0, CEILING - at.y) * 1.65)
	_wind_label = str(field.label) if _air.length() > 0.95 else ""
	if _edge_pressure > .18:
		_wind_label = "Встречный ветер"
	var wind_flat := Vector3(_air.x, 0.0, _air.z)
	var air_course := forward * _speed + wind_flat
	var floor_now := _flight_floor(at)

	var clearance := SKIM if _water(at) else CLEARANCE
	var wing := forward.cross(Vector3.UP) * 0.59
	var near := at + air_course * 0.23
	var safe := maxf(floor_now, maxf(_flight_floor(near + wing), _flight_floor(near - wing)) - 0.20)
	safe = maxf(safe, _flight_floor(at + air_course * 0.56) - 0.8)
	var gap := at.y - safe
	var was_diving := _is_diving
	var dive_input := vertical_input < (-.49 if was_diving else -.66) if analogue_pitch else vertical_input < 0.
	# Reserve a pullout arc below the bird. A shallow dive can continue
	# closer to the river than a terminal descent over the same ground.
	var sink := maxf(0., -_vertical - _air.y)
	var recovery_height := 3.35 + sink * .095 + sink * sink / 111.
	_is_diving = dive_input and gap > (recovery_height if was_diving else 32.) and not brake and _pulled_out <= 0.0
	_dive_time = _dive_time + dt if _is_diving else 0.
	var tuck := smoothstep(0., .83, _dive_time)
	if was_diving and not _is_diving:
		_pulled_out = 1.16
	_pulled_out = maxf(0.0, _pulled_out - dt)
	var target_speed := CRUISE
	if push:
		target_speed = 28.0
	if boost:
		target_speed = 43.0
	if brake:
		target_speed = 6.5
	if thrust != 0.:
		target_speed = lerpf(CRUISE, 43. if thrust > 0. else 6.5, absf(thrust))
	if _is_diving:
		target_speed = lerpf(target_speed, 38. if boost else 28., tuck)
	if _tour.active and not _auto_turn:
		target_speed = _tour.speed
	target_speed = lerpf(target_speed, minf(19.5, target_speed), _edge_pressure)
	var brake_goal := (-thrust if thrust < 0. else 1.) if brake else 0.
	_brake_pressure = lerpf(_brake_pressure, brake_goal, 1. - exp(-dt * (10. if brake else 6.)))
	_airspeed(dt, target_speed, boost or push, vertical_input)
	# A shallow glide loses energy in still air. Reduce sink near the
	# ground and in rising air. S fans the tail and briefly converts
	# deceleration into lift before the slow, higher-drag descent.
	var glide_loss := (.68 + .78 * _curve * _curve) * smoothstep(2., 12., gap)
	var climb := 0. if boost or push else -glide_loss
	climb += _brake_pressure * (4.4 * smoothstep(10., 33., _speed) - .9)
	if vertical_input > 0.0:
		climb = (22.0 if boost else 13.5) * lerpf(.65, 1., smoothstep(6.5, 15., _speed))
		climb += 3.6 * smoothstep(23., 42., _speed) * (1. - _brake_pressure)
	elif vertical_input < 0.0:
		var descent := clampf((gap - clearance) * 1.48, 0., 16.5)
		climb = -lerpf(descent, 46., tuck)
		climb *= 1. - .52 * _brake_pressure
	elif _pulled_out > 0.:
		climb = maxf(climb, 4.7 * smoothstep(0., .76, _pulled_out))
	if analogue_pitch:
		climb *= absf(vertical_input)
	if _tour.active and not _auto_turn:
		climb = _tour.climb
	climb = maxf(climb, minf(MAX_LIFT, (clearance - gap) * 3.75))
	_go_around = maxf(0.0, _go_around - dt)
	if _go_around > 0.0 and vertical_input >= 0.0:
		climb = maxf(climb, 9.0 * smoothstep(0.0, 0.47, _go_around))
	climb = minf(climb, maxf(0.0, (CEILING - at.y) * 1.9))
	var prior_vertical := _vertical
	_advance_air(forward * _speed + wind_flat, climb, _air.y, dt, false)
	var loading := clampf((_vertical - prior_vertical) / (dt * 42.), -1., 1.)
	_load_factor = lerpf(_load_factor, loading, 1. - exp(-dt * 7.6))
	if global_position.y > CEILING:
		_vertical = minf(_vertical, 0.0)
	# The unprompted stroke is purely a pose, never an input or a force.
	var still := not boost and not push and not brake and vertical_input == 0.0 and steer == 0.0
	var stroke := _maintenance_stroke(dt, still)
	_animate_flight(boost, push or stroke, vertical_input, brake)
	var bank_scale := 0.20 if _clip.begins_with("Bank") else 1.0
	_roll = lerpf(_roll, -0.54 * _curve * bank_scale, 1.0 - exp(-5.3 * dt))
	var pitch_offset := -clampf(atan2(_vertical + _air.y * .38, maxf(_speed, 10.0)), -0.73, 0.63)
	if _is_diving or _pulled_out > 0.0:
		pitch_offset *= .12
	else:
		pitch_offset -= .145 * _brake_pressure + .045 * _load_factor
	_nose = lerpf(_nose, pitch_offset, 1.0 - exp(-4.1 * dt))

func _maintenance_stroke(dt: float, idle_control: bool) -> bool:
	var steady := idle_control and not _auto_turn and not _orbit and _age > 0.5
	steady = steady and absf(_curve) < 0.12 and absf(_vertical) < 1.8
	if not steady or _altitude < 23.0 or _air.length() > 0.55:
		_free_glide = 0.0
		_stroke_time = 0.0
		return false
	if _stroke_time > 0.0:
		_stroke_time = maxf(0.0, _stroke_time - dt)
		return _stroke_time > 0.0
	if _clip != "Glide":
		_free_glide = 0.0
		return false
	_free_glide += dt
	if _free_glide < float(GLIDE_PAUSES[_cadence]):
		return false
	_free_glide = 0.0
	_stroke_time = 1.35
	_cadence = (_cadence + 1) % GLIDE_PAUSES.size()
	return true


func _flight_floor(at: Vector3) -> float:
	# The free-falling sheet sits in front of the bedrock. Follow its outer
	# envelope, allowing a little extra for the animated scallops and spray.
	# This never changes the map, the actual water surface, or reported AGL.
	var ground := _surface(at)
	for fall: Vector4 in FALLS:
		var along := at.z - fall.y
		if along >= 0.0 and along <= 13.16 and absf(at.x - fall.x) <= 1.22 * fall.w + 1.6:
			var t := along / 13.16
			ground = maxf(ground, fall.z - (fall.z - 10.6) * t * t)
	return ground

func _floor_envelope(at: Vector3) -> float:
	# The rig is at 1:1, so a 70 cm aperture around its root covers the beak,
	# tail and fully extended primaries at any bank. This matters at the lip
	# of nearly vertical falls where a root-only height test can bury a wing.
	var floor_y := _flight_floor(at) + SKIM
	for offset: Vector3 in HULL_RING:
		floor_y = maxf(floor_y, _flight_floor(at + offset) + 0.65)
	return floor_y

func _rise_time(dy: float, vertical: float) -> float:
	# Acceleration-limited climb including time to arrest a descent.
	var vy := clampf(vertical, -46.0, MAX_LIFT)
	var ramp := (MAX_LIFT - vy) / 81.0
	var ascent := 0.5 * (MAX_LIFT + vy) * ramp
	if dy >= ascent:
		return ramp + (dy - ascent) / MAX_LIFT
	return (sqrt(maxf(0.0, vy * vy + 162.0 * dy)) - vy) / 81.0

func _advance_air(horizontal: Vector3, desired_y: float, lift: float, dt: float, approach: bool) -> void:
	var at := global_position
	var pace := horizontal.length()
	var ahead := horizontal.normalized() if pace > 0.02 else _facing(_heading)
	var cross_span := ahead.cross(Vector3.UP) * 0.63
	var rate_limit := MAX_AIRSPEED
	var max_look := maxf(8.0, 1.55 * pace + 2.0)
	var climb := desired_y
	if approach:
		max_look = minf(max_look, Vector2(at.x - _pad.x, at.z - _pad.z).length())
	# Look ahead along the actual ground course, including lateral air drift.
	# Shed a little horizontal speed if there is not enough time to clear a
	# shelf. Releasing this budget is gradual, so there is no stop/go chatter.
	for item in PATH_SAMPLES:
		var d := float(item)
		if d > max_look:
			break
		var q := at + ahead * d
		var ridge := maxf(_flight_floor(q) + 0.91, maxf(_flight_floor(q + cross_span), _flight_floor(q - cross_span)) + 0.82)
		var gain := ridge - at.y
		if gain <= 0.025:
			continue
		var eta := d / maxf(pace, 5.0)
		var urgent := 1.0 - smoothstep(0.98, 1.65, eta)
		var demand := minf(MAX_LIFT, (gain + 0.50) / maxf(0.15, eta * 0.83 - 0.06))
		climb = maxf(climb, lerpf(desired_y, demand - lift, urgent))
		var seconds := _rise_time(gain, _vertical + lift)
		var safe_speed := maxf(0.0, d - 0.85) / (seconds + 0.06)
		rate_limit = minf(rate_limit, safe_speed)
	# Ray profiles leave the opening of a real stone arch traversable, while
	# the trunks and a column brushing just one wing trigger a gentle rise.
	var probe := at + ANCHOR
	var urgent_limit := MAX_AIRSPEED
	var distance := minf(max_look, maxf(3.0, pace * 0.89))
	var reach := ahead * distance + Vector3.UP * clampf((_vertical + lift) * 0.18, -1.6, 1.7)
	for offset: Vector3 in [Vector3.ZERO, cross_span, -cross_span]:
		var start := probe + offset
		var wall := _ray(start, start + reach)
		if wall.is_empty() or wall.collider.name == "Bedrock" or Vector3(wall.normal).y < -0.5:
			continue
		var travel := start.distance_to(wall.position)
		var urgency := 1.0 - smoothstep(0.46, 0.90, travel / maxf(pace, 6.0))
		climb = maxf(climb, lerpf(desired_y, 20.0 - lift, urgency))
		rate_limit = minf(rate_limit, sqrt(92.0 * maxf(0.0, travel - 0.83)))
	# The trunk can taper to less than the gap between the three rays. Sweep
	# the full span on the sloping segment too, with a short, fading response.
	_clear_trunk = maxf(0.0, _clear_trunk - dt)
	if _altitude < 37.0 and pace > 3.5:
		var yaw_rate := clampf(angle_difference(_prev_attitude.y, _heading) / dt, -2.35, 2.35)
		var centre := probe
		var elapsed := 0.0
		for split in [0.18, 0.41, 0.72]:
			var t := minf(float(split), distance / pace)
			if t <= elapsed + 0.00001:
				break
			# Midpoint headings trace the curve rather than a straight line
			# through the forest when steering hard or circling a column.
			var yaw_delta := yaw_rate * (elapsed + t) * 0.5
			var offset := horizontal.rotated(Vector3.UP, yaw_delta)
			offset.y = clampf(_vertical + lift, -27.0, 25.0)
			var leg := offset * (t - elapsed)
			_canopy_query.transform = Transform3D(Basis.IDENTITY, centre)
			_canopy_query.motion = leg
			var contact := get_world_3d().direct_space_state.cast_motion(_canopy_query)
			if contact.size() == 2 and contact[0] < 0.999:
				var travel := (elapsed + (t - elapsed) * contact[0]) * pace
				var nearest := centre + leg * contact[0]
				if nearest.y > _surface(nearest) + 1.04:
					_clear_trunk = 0.37
					rate_limit = minf(rate_limit, sqrt(88.0 * maxf(0.0, travel - 0.58)))
					urgent_limit = minf(urgent_limit, maxf(0.0, travel - 0.08) * 11.0)
					break
			centre += leg
			elapsed = t
	if _clear_trunk > 0.0:
		climb = maxf(climb, lerpf(desired_y, 17.0 - lift, smoothstep(0.0, 0.26, _clear_trunk)))
	var coeff := 1.0 if approach else 1.0 - exp(-dt * (6.6 if _vertical < climb else 4.1))
	var accel := 55.0 if approach else (106.0 if _vertical < climb else 83.0)
	if not approach and not _tour.active and climb <= desired_y + .01:
		# Limit normal acceleration in open air. Terrain and trunk avoidance
		# retain their full authority during an emergency climb.
		if _vertical < climb:
			accel = 61. if _pulled_out > 0. else 45.
			coeff = 1. - exp(-dt * 5.65)
		else:
			accel = 43. if _is_diving else 49.
			coeff = 1. - exp(-dt * 4.8)
	_vertical = move_toward(_vertical, lerpf(_vertical, climb, coeff), dt * accel)
	var vy := minf(41.0, _vertical + lift)
	var reserve := sqrt(maxf(0.0, MAX_AIRSPEED * MAX_AIRSPEED - vy * vy))
	if rate_limit < pace:
		_path_limit = minf(_path_limit, pace)
	_path_limit = move_toward(_path_limit, rate_limit, dt * (48.0 if rate_limit < _path_limit else 18.0))
	_path_limit = minf(_path_limit, urgent_limit)
	var cruise := horizontal.limit_length(minf(_path_limit, reserve))
	# Last line of defence for a sharp spur between samples. Stop just short
	# of it without teleporting the model vertically or changing the camera.
	var target_y := at.y + vy * dt
	var end := at + cruise * dt
	if _floor_envelope(end) > target_y + 0.0001:
		var minimum := _floor_envelope(at)
		if target_y < minimum:
			vy = maxf(vy, minf(MAX_LIFT, (minimum - at.y) / dt))
			_vertical = vy - lift
			target_y = maxf(at.y + vy * dt, minimum)
		if _floor_envelope(end) > target_y + 0.0001:
			var lo := 0.0
			var hi := 1.0
			for i in 7:
				var middle := (lo + hi) * 0.5
				if _floor_envelope(at.lerp(end, middle)) <= target_y:
					lo = middle
				else:
					hi = middle
			cruise *= lo
			_path_limit = cruise.length()
	velocity = cruise + Vector3.UP * vy
	move_and_slide()


func _water_action(up: float) -> bool:
	# Flying just above the surface never transfers control below the water.
	if _clip == "Splash_Dodge" and _clip_time < _player.get_animation(_clip).length - 0.045:
		return true
	var p := global_position
	var agl := p.y - _surface(p)
	# Anticipate the low-water posture sooner at speed. Spray still uses
	# the real surface separation, independently of this animation threshold.
	var approach := lerpf(7.8, 8.65, smoothstep(13., 28., _speed))
	var close := _water(p) and agl <= (9.0 if _clip == "Water_Skim" else approach)
	var mist := (Vector2(p.x, p.z).distance_to(Vector2(154, -94)) < 22.0 and p.y < 103.0) or (Vector2(p.x, p.z).distance_to(Vector2(-187, -254)) < 19.0 and p.y < 73.0)
	if close and _speed > 6.0:
		_can_dodge_until = _time + 1.25
	if _player.has_animation("Splash_Dodge") and _time >= _dodge_cooldown and (mist or (_time < _can_dodge_until and up > 0.0)):
		_can_dodge_until = -1.0
		_dodge_cooldown = _time + 4.0
		_play("Splash_Dodge", 0.16)
		return true
	if close and _speed > 6.0 and up <= 0.0 and absf(_curve) < (.69 if _tour.active and _clip == "Water_Skim" else .55) and _player.has_animation("Water_Skim"):
		_play("Water_Skim", 0.24)
		return true
	return false

func _animate_flight(boost: bool, push: bool, up: float, braking: bool) -> void:
	# Skim and dodge can start well above the water. Qualify a wet landing
	# only at a physical spray contact, even during a pullout or a dodge.
	# Use the fixed-tick anchor rather than the interpolated camera/pose.
	if _spray(global_position + ANCHOR) > .02:
		_wet_until = _time + 55.0
	# Bank and dive angles are already animated *inside* the skeleton.
	_hold_bank = false
	if _is_diving:
		if _clip != "Dive" and _clip != "Dive_Enter":
			_play("Dive_Enter", 0.20)
		elif _clip == "Dive_Enter" and _clip_time >= 0.7:
			_play("Dive", 0.06)
		return
	if _pulled_out > 0.0:
		_play("Pullout", 0.16)
		return
	if _clip == "Takeoff" or (_clip == "Fly_Cruise" and _age < 0.52) or (_clip == "Air_Recover" and _clip_time < 0.84):
		return
	if _water_action(up):
		return
	if absf(_curve) > 0.55 and not braking:
		var bank := "Bank_L" if _curve > 0.0 else "Bank_R"
		if _clip != bank:
			_play(bank, 0.23)
		elif _clip_time >= .6:
			_hold_bank = true
		return
	var desired := "Fly_Sprint" if boost else ("Fly_Cruise" if push or up > 0.0 else "Glide")
	if _clip.begins_with("Bank"):
		# Blend straight out of the carve on release. This also prevents a
		# quick retap rewinding the first full downstroke back into the hold.
		_play(desired, lerpf(.32, .51, smoothstep(.08, .59, _clip_time)))
		return
	if _clip == desired:
		return
	if desired == "Fly_Sprint":
		if _clip == "Fly_Cruise":
			_play("Accelerate", 0.15)
		elif _clip != "Accelerate" or _clip_time >= 0.65:
			_play(desired, 0.16)
	elif desired == "Fly_Cruise":
		if _clip == "Fly_Sprint":
			_play("Decelerate", 0.16)
		elif _clip == "Glide":
			_play("Glide_to_Fly", 0.11)
		elif (_clip != "Glide_to_Fly" or _clip_time >= 0.4999) and (_clip != "Decelerate" or _clip_time >= 0.65):
			_play(desired, 0.16)
	else:
		if braking and _clip == "Fly_Sprint":
			_play("Decelerate", 0.18)
		elif _clip == "Decelerate":
			if _clip_time >= 0.6499:
				_play("Fly_to_Glide", 0.14)
		elif _clip == "Fly_Cruise" or _clip == "Fly_Sprint":
			_play("Fly_to_Glide", 0.19)
		elif _clip != "Fly_to_Glide" or _clip_time >= 0.566:
			_play(desired, 0.18)

func _play(clip: String, fade: float) -> void:
	if _clip == clip:
		return
	_plumes.undo()
	# The outgoing clip was last sampled between ticks. Advance it to the
	# current boundary so the first frame of the blend is not a frozen wing.
	if not _clip.is_empty() and _clip_time > _pose_time and _player.is_playing():
		_player.advance(_clip_time - _pose_time)
	if _clip.begins_with("Bank") and _clip_time >= .36:
		# Keep the outgoing layer on its plateau while the new layer
		# blends in. Its own custom speed can't leak into the next clip.
		_player.play(_clip, 0.0, 1.0 - smoothstep(.24, .60, _clip_time))
	if MATCHED_ENDS.has(_clip) and clip in MATCHED_ENDS[_clip] and _clip_time + 0.0001 >= _player.get_animation(_clip).length:
		fade = 0.0
	# An early re-entry can still have an outgoing bank underneath
	# the level glide. Keep both fade windows, without altering timing.
	var old_bank := _clip.begins_with("Bank")
	var new_bank := clip.begins_with("Bank")
	if (old_bank and clip == "Glide") or (new_bank and (_clip == "Glide" or old_bank)):
		_bank_blend = maxf(fade, _bank_blend - _clip_time)
	else:
		_bank_blend = 0.0
	_clip_time = 0.0
	_pose_time = 0.0
	_hold_bank = false
	_clip = clip
	_player.speed_scale = 1.0
	_player.play(clip, fade)
	_player.advance(0.0)


func _support_position() -> Vector3:
	if _support_kind == "ledge":
		return _support.global_position + Vector3.UP * .0045
	var axis := _support.global_basis.orthonormalized() * _support_rest.inverse()
	# The lowest surface of both toe pads lies 2 mm above the nominal
	# root contact. Seat the pads on the bark without burying the toes.
	var seat := _facing(_pad_heading) * GRIP_FORWARD + Vector3.UP * .002
	return _support.global_position - axis * seat

func _load_support(occupied: bool) -> void:
	if _support_loaded == occupied:
		return
	_support_loaded = occupied
	if is_instance_valid(_support) and is_instance_valid(_roosts) and _roosts.has_method("set_occupied"):
		_roosts.call("set_occupied", _support, occupied)

func _leave_support() -> void:
	_load_support(false)
	_support = null
	_support_rest = Basis.IDENTITY
	_support_kind = ""
	_support_label = ""
	_roost_visible = false

func _clear_span(start: Vector3, end: Vector3) -> bool:
	var space := get_world_3d().direct_space_state
	_branch_sweep.transform = Transform3D(Basis.IDENTITY, start)
	_branch_sweep.motion = Vector3.ZERO
	if not space.intersect_shape(_branch_sweep, 1).is_empty():
		return false
	_branch_sweep.motion = end - start
	var hit := space.cast_motion(_branch_sweep)
	return hit.size() == 2 and hit[0] >= .999

func _launch_clear(at: Vector3, heading: float) -> bool:
	# The first downstroke lifts the bird vertically. The following
	# stroke accelerates it horizontally past the twigs and crown.
	var forward := _facing(heading)
	var knee := at + forward * 1.55 + Vector3.UP * 2.35
	var beyond := at + forward * 10.1 + Vector3.UP * 6.35
	return _clear_span(at + Vector3.UP * .78, knee) and _clear_span(knee, beyond)

func _support_clear(at: Vector3, heading: float) -> bool:
	if _margin(at) < 15. or _water(at) or _flight_floor(at) > at.y + .008:
		return false
	# Reserve the spread wings on the final curve as well as on departure.
	var direction := _facing(heading)
	if not _clear_span(at - direction * 7.6 + Vector3.UP * 3.15, at + Vector3.UP * .78):
		return false
	for offset in [-.25, 0., .25]:
		var grip := at + direction.cross(Vector3.UP) * float(offset)
		if not _ray(grip + Vector3.UP * .85, grip + Vector3.UP * .03).is_empty():
			return false
	return _launch_clear(at, heading)

func _best_roost() -> Dictionary:
	if not is_instance_valid(_roosts):
		return {}
	var sites: Array = _roosts.call("nearby", global_position, ROOST_RANGE) if _roosts.has_method("nearby") else _roosts.call("sites")
	var best := {}
	var score := INF
	var lead := clampf(2. * _speed, 20., 73.)
	for site: Dictionary in sites:
		var marker := site.get("node") as Node3D
		if not is_instance_valid(marker) or not marker.is_inside_tree():
			continue
		var heading := float(site.heading)
		var at := marker.global_position - _facing(heading) * GRIP_FORWARD
		var delta := at - global_position
		var height := delta.y
		delta.y = 0.
		var distance := delta.length()
		if distance < maxf(8., .52 * _speed) or distance > ROOST_RANGE:
			continue
		if height > minf(18., distance * .5) or -height > minf(100., distance * 1.48 + 6.):
			continue
		var bearing := atan2(-delta.x, -delta.z)
		var aim := absf(angle_difference(_heading, bearing))
		var final_turn := absf(angle_difference(bearing, heading))
		if aim > .82 or final_turn > .94:
			continue
		var cost := aim * 58. + final_turn * 13. + absf(distance - lead) * .38 + absf(height) * .24
		if cost >= score or not _support_clear(at, heading):
			continue
		best = site
		score = cost
	return best

func _scan_roosts() -> void:
	if _time < _next_roost_scan:
		return
	_next_roost_scan = _time + .32
	_roost_visible = false
	if _tour.active or _auto_turn or _is_diving or _go_around > 0.:
		return
	var best := _best_roost()
	_roost_visible = not best.is_empty()
	if not _roost_visible or _time < _next_roost_hint or _hint_time > 0.:
		return
	var key := "A" if _gamepad != null and _gamepad.hints() else "E"
	var target := "карниз" if best.kind == "ledge" else "ветку"
	_hint_for("%s  ·  Сесть на %s" % [key, target], 1.8)
	_next_roost_hint = _time + 9.

func _select_support(site: Dictionary) -> void:
	_support = site.node
	_support_rest = _support.global_basis.orthonormalized()
	_support_kind = site.kind
	_support_label = site.label
	_pad_heading = float(site.heading)
	_pad = _support_position()
	# Choose the open side of the tree for the portrait arc. The ordinary
	# boom and near-plane sweeps still protect the lens in manual orbit.
	var pivot := _pad + ANCHOR
	var best := -1.
	for side: float in [1., -1.]:
		var room := 0.
		for angle: float in [.72, 1.25, 1.9, 2.29]:
			var eye := pivot - _facing(_pad_heading + side * angle) * 2.1 + Vector3.UP * .32
			var hit := _ray(pivot, eye)
			room += 2.1 if hit.is_empty() else pivot.distance_to(hit.position)
		if room > best:
			best = room
			_perch_side = side

func _request_landing() -> void:
	# Prefer a longer, forward glide to a sudden U turn or a vertical drop.
	# Check inexpensive bounds first; most requests find a site in 1–3 probes.
	var ground_speed := Vector2(velocity.x, velocity.z).length()
	_perch_side = 1.
	_roost_visible = false
	var roost := _best_roost()
	if not roost.is_empty():
		_select_support(roost)
		_begin_approach(ground_speed)
		return
	var lead := clampf(maxf(ground_speed * 1.40, _altitude * 1.21), 19.0, 182.0)
	var shelf := _find_ledge(lead)
	if shelf.is_finite():
		_pad = shelf
		_pad_heading = atan2(global_position.x - shelf.x, global_position.z - shelf.z)
		_support_kind = "ledge"
		_support_label = "Каменный карниз"
		_begin_approach(ground_speed)
		return
	var site := Vector3.INF
	var best_cost := INF
	for reach in [lead, lead*1.35, lead*0.68, 32.0, 52.0, 70.0, 92.0, 113.0, 155.0, 225.0]:
		var radius := float(reach)
		var cost := absf(radius - lead) * 0.52 + maxf(0.0, ground_speed * 1.25 - radius) * 1.2
		if cost >= best_cost:
			continue
		for i in 24:
			var angle := floorf((i + 1) * 0.5) * TAU / 24.0
			var departure := cost + absf(angle) * 50.0
			if departure >= best_cost:
				break
			if i % 2 == 0:
				angle = -angle
			var sample := global_position + _facing(_heading + angle) * radius
			var candidate := _landing_point(sample)
			if not candidate.is_finite():
				continue
			var drop := global_position.y - candidate.y
			var score := departure + maxf(0.0, drop - radius * 1.12) * 0.87 + maxf(0.0, -drop) * 0.62
			if score < best_cost:
				best_cost = score
				site = candidate
	if not site.is_finite():
		# A narrow strip of dry shore can fall between two ordinary spokes.
		# Try staggered bearings before asking for a closer approach.
		for i in 48:
			var bearing := _heading + (1.0 if i % 2 == 0 else -1.0) * (floorf(i * 0.5) + 0.5) * TAU / 48.0
			for radius in [24.0, 46.0, 78.0, 103.0, 128.0, 154.0, 183.0, 208.0, 240.0, 271.0]:
				site = _landing_point(global_position + _facing(bearing) * float(radius))
				if site.is_finite():
					break
			if site.is_finite():
				break
	if not site.is_finite():
		_hint_for("Нет сухой опоры. Набери высоту у берега и нажми E.")
		return
	_pad = site
	var to_pad := _pad - global_position
	_pad_heading = atan2(-to_pad.x, -to_pad.z)
	var branch := PERCH.new()
	branch.name = "Juniper"
	add_child(branch)
	branch.build(_pad, _pad_heading)
	_perches.append(branch)
	if _perches.size() > 8:
		_perches.pop_front().queue_free()
	_support_kind = "ground"
	_support_label = "Можжевельник"
	_begin_approach(ground_speed)

func _find_ledge(lead: float) -> Vector3:
	# Footing directly on the terrain mesh. A short, flat lip before a
	# drop gives the launch stroke room without adding a ground perch.
	for angle: float in [0., -.18, .18, -.35, .35]:
		var heading := _heading + angle
		var ahead := _facing(heading)
		for reach: float in [lead, lead * .73, lead * 1.36, 24., 41., 60., 84.]:
			if reach < _speed * .86 or reach > 165.:
				continue
			var top := global_position + ahead * reach
			top.y = _surface(top)
			if top.y - _surface(top + ahead * 9.) < 3.5 or global_position.y - top.y > reach * 1.4:
				continue
			var hit := _ray(top + Vector3.UP, top - Vector3.UP * .1)
			if hit.is_empty() or hit.collider.name != "Bedrock" or hit.normal.y < .999:
				continue
			var level := true
			for offset: Vector3 in HULL_RING:
				if absf(_surface(top + offset * .32) - top.y) > .009:
					level = false
					break
			if not level or not _landing_point(top).is_finite():
				continue
			# Lowest claw tips in the planted pose are 4.3 mm below root.
			var pad := Vector3(hit.position) + Vector3.UP * .0045
			if _support_clear(pad, heading):
				return pad
	return Vector3.INF

func _begin_approach(ground_speed: float) -> void:
	_mode = "landing"
	_clear_forces()
	_speed = ground_speed
	_vertical = velocity.y
	_go_around = 0.0
	_is_diving = false
	_pulled_out = 0.0
	_flare_time = -1.0
	_age = 0.0
	_curve = 0.0
	_auto_turn = false
	_play("Glide", 0.31)
	var key := "A" if _gamepad != null and _gamepad.hints() else "E"
	_hint_for("%s  ·  %s — прервать заход" % [_support_label, key], 2.0)

func _landing_point(p: Vector3) -> Vector3:
	if _margin(p) < 15.0 or _water(p):
		return Vector3.INF
	for existing in _perches:
		if Vector2(existing.global_position.x - p.x, existing.global_position.z - p.z).length() < 1.8:
			return Vector3.INF
	var ground := _surface(p)
	if _flight_floor(p) > ground + 0.05:
		return Vector3.INF
	var travel := Vector2(global_position.x - p.x, global_position.z - p.z).length()
	if ground > global_position.y + minf(21.0, travel * 0.42):
		return Vector3.INF
	var centre := Vector3(p.x, ground, p.z)
	var hit := _ray(centre + Vector3.UP * 21.0, centre - Vector3.UP * 0.3)
	if not hit.is_empty():
		if hit.normal.y < 0.91 or absf(hit.position.y - ground) > 0.04:
			return Vector3.INF
	var approach := Vector3(p.x - global_position.x, 0, p.z - global_position.z).normalized()
	var wing := approach.cross(Vector3.UP) * 0.73
	for dir in [Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK]:
		var nearby: Vector3 = p + dir * 1.55
		if absf(_surface(nearby) - ground) > 0.63 or _water(nearby):
			return Vector3.INF
	var pad := centre + Vector3.UP * 0.67
	# A narrow tree between two rays is enough to knock the lens forward
	# during the slow orbit. Test a continuous volume before committing.
	_perch_query.transform = Transform3D(Basis.IDENTITY, pad + Vector3.UP * 0.97)
	if not get_world_3d().direct_space_state.intersect_shape(_perch_query, 1).is_empty():
		return Vector3.INF
	# Also guard below the cylinder and against the moving spillway.
	for offset: Vector3 in HULL_RING:
		# A lip between the larger probes could expose the bottom of the snag.
		var footing := pad + offset * (0.66 / 0.70)
		if float(_terrain.call("height_at", footing.x, footing.z)) < ground - 0.38:
			return Vector3.INF
		var edge := pad + offset * 3.75 + Vector3.UP * 0.46
		if _flight_floor(edge) > edge.y - 0.36 or not _ray(pad + ANCHOR, edge).is_empty():
			return Vector3.INF
	for offset: Vector3 in [Vector3.ZERO, wing, -wing]:
		var q := pad + offset
		if not _ray(q - approach*5.6 + Vector3.UP*2.15, q).is_empty():
			return Vector3.INF
		if not _ray(q, q + approach*10.0 + Vector3.UP*5.6).is_empty():
			return Vector3.INF
	return pad

func _abort_landing() -> void:
	_leave_support()
	_next_roost_hint = _time + 2.6
	_mode = "flight"
	_age = 0.0
	# Preserve the current glide velocity; build lift rather than teleporting
	# from a steep descent to a positive climb on a single input tick.
	_go_around = 0.90
	_flare_time = -1.0
	_yaw = _heading
	_play("Air_Recover", 0.23)
	_hint_for("Посадка отменена.")


func _land(dt: float) -> void:
	if is_instance_valid(_support):
		_pad = _support_position()
	elif _support_kind not in ["ground", "ledge"]:
		_abort_landing()
		return
	var to_pad := _pad - global_position
	var flat := Vector3(to_pad.x, 0.0, to_pad.z)
	var distance := flat.length()
	if is_instance_valid(_support) and _flare_time < 0.:
		# Aim a few metres short on the approach axis and feed that lead
		# out in the last span. This avoids sliding sideways over the fork.
		var gate := minf(8.5, maxf(0., distance - 4.5) * .53)
		flat -= _facing(_pad_heading) * gate
	var height := -to_pad.y
	var pitch_goal := 0.0
	var bank := 0.0
	if _flare_time < 0.0:
		pitch_goal = clampf(-atan2(_vertical, maxf(10.0, _speed)), -0.27, 0.65) * smoothstep(2.0, 14.0, height)
		bank = clampf(angle_difference(_heading, atan2(-flat.x, -flat.z)) * 1.46, -1.0, 1.0)
	_curve = lerpf(_curve, bank, 1.0 - exp(-5.0 * dt))
	_nose = lerpf(_nose, pitch_goal, 1.0 - exp(-5.0 * dt))
	_roll = lerpf(_roll, -0.47 * _curve, 1.0 - exp(-5.0 * dt))
	if _flare_time < 0.0:
		if _age > 29.0:
			_abort_landing()
			_hint_for("Подлёт закрыт. Выбери другое место.")
			return
		# Follow the turn, don't slide sideways toward a distant branch. A
		# shallow leg sheds speed before the flare. Bank into longer turns.
		var target_heading := atan2(-flat.x, -flat.z) if distance > 0.38 else _pad_heading
		_heading = rotate_toward(_heading, target_heading, 1.72 * dt)
		_yaw = _heading
		var glide_time := maxf(0.48, (height - 1.7) / 26.0)
		var aim_speed := minf(clampf(distance * 1.04, 3.5, 31.0), distance / glide_time)
		var corner := smoothstep(0.12, 1.13, absf(angle_difference(_heading, target_heading)))
		aim_speed = lerpf(aim_speed, minf(aim_speed, 8.5), corner)
		_speed = move_toward(_speed, aim_speed, dt * 25.0)
		var direction := _facing(_heading)
		var path := direction * minf(distance, 3.0 + _speed * 0.73)
		var floor_ahead := _surface(global_position)
		for part in [0.33, 0.67, 1.0]:
			floor_ahead = maxf(floor_ahead, _surface(global_position + path * float(part)))
		var desired_y := maxf(_pad.y + 0.93 + minf(14.0, distance * 0.23), floor_ahead + 1.55)
		var sink := clampf((desired_y - global_position.y) * 2.4, -34.0, 23.0)
		_advance_air(direction * _speed, sink, 0.0, dt, true)
		if distance < 4.7 and height < 4.0 and height > 0.12:
			_approach_start = global_position
			var tangent := (global_position - _previous) * ((0.8 + 59.0 / 60.0) / dt)
			var flat_tangent := Vector3(tangent.x,0.0,tangent.z).limit_length(distance * 2.7)
			_flare_tangent = flat_tangent + Vector3.UP * clampf(tangent.y, -height * 2.7, 0.0)
			_flare_time = 0.0
			_play("Flare", 0.17)
		return
	_flare_time += dt
	if _flare_time >= 0.8:
		_play("Landing", 0.055)
	# Exact planted contact from frame 59 of Landing. Keep the end of the
	# clip stationary; the rig already contains the settling body recoil.
	var t := minf(1.0, _flare_time / TOUCHDOWN)
	# Hermite arrival matches the incoming velocity and ends at zero. The
	# contact frame is fixed to Landing, not the render frame rate.
	_heading = rotate_toward(_heading, _pad_heading, dt * 1.64)
	var next := _approach_start.lerp(_pad, smoothstep(0.0, 1.0, t)) + _flare_tangent * (t * (1.0 - t) * (1.0 - t))
	velocity = (next - global_position) / dt
	move_and_slide()
	_speed = Vector2(velocity.x,velocity.z).length()
	_vertical = velocity.y
	if t >= 1. and is_instance_valid(_support) and global_position.distance_to(_pad) < .012:
		_load_support(true)
	if _flare_time < 2.20:
		return
	if global_position.distance_to(_pad) > 0.012:
		_abort_landing()
		_hint_for("Путь к опоре перекрыт.")
		return
	global_position = _pad
	_heading = _pad_heading
	_mode = "perched"
	_age = 0.0
	_grounded = true
	_vertical = 0.0
	_speed = 0.0
	_nose = 0.0
	_roll = 0.0
	_hint_time = 0.0
	velocity = Vector3.ZERO
	_rest_index = 0
	# A long glide may dry the feathers before the recent-contact timer runs out.
	if _wet_until > _time and _plumes.wet > .02 and _player.has_animation("Wet_Rouse"):
		_play("Wet_Rouse", 0.12)
		_rest_index = -1
	else:
		_play(REST[0], 0.10)
	_wet_until = -1.0
	_can_dodge_until = -1.0

func _process(dt: float) -> void:
	_plumes.undo()
	var f := clampf(Engine.get_physics_interpolation_fraction(), 0.0, 1.0)
	# SceneTree pauses the flight but not the display clock. At 144 Hz the
	# first fractional tick after Tab or F can now be *earlier* than the
	# one on screen. Ease the clocks together along the last two real
	# physics segments. If a new tick has already started, finish the old
	# one first. Never extrapolate a route past a bank, tree or river bed.
	var hz := float(Engine.physics_ticks_per_second)
	if _resume_phase:
		var last := (_last_display - _time) * hz
		var step := dt * hz
		var next := move_toward(last + step, f, step * .25)
		if next > f:
			# Share what's left of this tick across the intervening frames.
			next = lerpf(last, 1., step / maxf(.00001, 1. - f + step))
		_resume_phase = next != f
		f = clampf(next, -1., 1.)
	_last_display = _time + f / hz
	var p := _previous.lerp(_trail_point, -f) if f < 0. else _previous.lerp(global_position, f)
	if _support_loaded and is_instance_valid(_support):
		p = _support_position()
	# Keep contacts and state changes on physics ticks, but sample the rig
	# at the rendered fraction too. Otherwise a 120 Hz display sees the exact
	# same 60 Hz wing pose twice even though the camera continues moving.
	var phase := maxf(0., _clip_time + f / hz)
	if _hold_bank:
		# Decelerate into the extended-wing plateau before the bank's flap.
		# Integrating 1 - smoothstep(s) matches the incoming speed at .612 s
		# and lands at .756 s. Never scrub a downstroke backwards.
		var u := clampf((phase - .612) / .288, 0., 1.)
		var settle := minf(phase, .612) + .288 * u * (1.0 - u * u * (1.0 - .5 * u))
		var drift := (.032 * sin(2.07 * phase) + .013 * sin(4.01 * phase + .3 * sin(1.37 * phase))) * smoothstep(.04, .47, phase - .612)
		_player.seek(settle + drift, true)
	elif phase > _pose_time:
		_player.advance(phase - _pose_time)
		if _pose_time < _bank_blend:
			# Godot advances outgoing weights after sampling the active
			# layer. Resolve both at this instant: no extra clip time
			# and no one-frame wing recoil on a quick A/D re-press.
			_player.advance(0.0)
	_pose_time = maxf(_pose_time, phase)
	_draw_player(p, dt, f)
	_update_camera(p, dt)

func _draw_player(p: Vector3, dt: float, f: float = NAN) -> void:
	if is_nan(f):
		f = clampf(Engine.get_physics_interpolation_fraction(), 0.0, 1.0) if dt > 0.0 else 1.0
	var attitude: Vector3
	if f < 0.:
		attitude = _prev_attitude.lerp(_trail_attitude, -f)
		attitude.y = lerp_angle(_prev_attitude.y, _trail_attitude.y, -f)
	else:
		attitude = Vector3(lerpf(_prev_attitude.x, _nose, f), lerp_angle(_prev_attitude.y, _heading, f), lerpf(_prev_attitude.z, _roll, f))
	var basis_flight := Basis.from_euler(Vector3(attitude.x, attitude.y + PI, attitude.z))
	if _support_loaded and is_instance_valid(_support):
		var sway := _support.global_basis.orthonormalized() * _support_rest.inverse()
		_stage.global_transform = Transform3D(sway * Basis(Vector3.UP, _pad_heading + PI), p)
	else:
		_stage.global_transform = Transform3D(basis_flight, p + ANCHOR - basis_flight * ANCHOR)
	var local_air := _air.rotated(Vector3.UP, -attitude.y - PI)
	var clock := _time + f / float(Engine.physics_ticks_per_second)
	_plumes.sample(dt, clock, _mode, _clip, _curve, attitude.x, _speed, local_air, _load_factor, _brake_pressure)
	_plumes.moisten(clock, _spray(_stage.to_global(ANCHOR)), _speed, _clip, _clip_time)

func bind_feather_material(material:StandardMaterial3D, amount:float) -> void:
	_plumes.bind_material(material, amount)

func _spray(at:Vector3) -> float:
	# Being in the water animation range (up to 9 m) is not spray contact.
	# Sample the same interpolated body point as the wake, not camera height.
	if _mode != "flight":
		return 0.
	var planar := Vector2(velocity.x, velocity.z).length()
	if planar <= 6.:
		return 0.
	for fall:Vector4 in FALLS:
		# The splash clip may start before the bird reaches the spray.
		# Invert the falling sheet's parabolic centreline at this height.
		var down := at.z - fall.y
		if down < -4.2 or down > 16.2 or at.y > fall.z + 4.2 or absf(at.x-fall.x) > fall.w + 5.6:
			continue
		var t := sqrt(clampf((fall.z - at.y) / (fall.z - 10.6), 0., 1.))
		var centre := fall.x + (-1.2 if fall.x > 0. else 1.3) * t
		var delta := Vector3(maxf(absf(at.x-centre) - fall.w, 0.), maxf(at.y-fall.z, 0.), down-12.*t)
		var distance := delta.length()
		if distance < 4.2:
			return 1. - smoothstep(1.7, 4.2, distance)
	if _altitude > 3.5 or not _water(at):
		return 0.
	var height := maxf(at.y - _surface(at), 0.)
	return (1. - smoothstep(1.05, 2.3, height)) * smoothstep(6., 14., planar)

# Authored shoulders and profile passes. Only desired boom, pitch and yaw
# are affected: the camera still goes through framing, obstacle sweeps and
# the spring arm. RMB remains a true orbit; it does not steer the tour.
func _direct(dt: float, portrait: float) -> void:
	if dt <= 0.0:
		return
	if not _cinema and _director_mix <= 0.0001:
		_director_mix = 0.0
		_dolly = Vector3(0., 0., AIR_BOOM)
		return
	if _cinema and not _orbit:
		_director_clock += dt
	var t := _director_clock
	var shot := Vector3.ZERO
	var weight := 0.0
	if _cinema:
		if _mode == "perched":
			weight = portrait
			shot = Vector3(.66 * sin(t * .22), .092 * sin(t * .41), 1.07 + .15 * cos(t * .37))
		elif _mode == "flight":
			if _tour.active:
				weight = 1.
				shot = _tour.composition()
			else:
				# In free flight, keep steering/banking readable. Let the lens
				# drift briefly alongside the falcon only on clear glides.
				var calm := smoothstep(.28, 1.85, _time - _last_mouse) * (1. - smoothstep(.10, .52, absf(_curve)))
				var room := calm * smoothstep(6., 23., _altitude) * (1. - smoothstep(.18, .64, absf(_motion.y)))
				# Sweep from the trailing quarter to a profile and hold the
				# nose in frame. A change of course brings us back behind.
				var arc := sin(.243 * t + .31 + .15 * sin(.49 * t))
				var slide := smoothstep(.29, .96, absf(arc)) * signf(arc)
				var pedestal := .15 * sin(.37 * t) + .108 * absf(slide)
				var distance := 2.49 + .65 * cos(.303 * t) - .31 * absf(slide)
				weight = 1.
				shot = Vector3(.16 * arc * calm + 1.98 * slide * room, pedestal * room, lerpf(2.16, distance, room))
	if _orbit:
		return
	if weight > 0.:
		var step := 1. - exp(-dt * 3.7)
		var pan_rate := .89 if _tour.active else lerpf(.96, 1.75, smoothstep(.13,.72,absf(_curve) + absf(_motion.y)))
		_dolly.x += clampf((shot.x - _dolly.x) * step, -dt * pan_rate, dt * pan_rate)
		_dolly.y = lerpf(_dolly.y, shot.y, step)
		_dolly.z = lerpf(_dolly.z, shot.z, step)
	_director_mix = lerpf(_director_mix, weight, 1. - exp(-dt * (2.65 if weight > 0.0 else 2.0)))

# Ease a long lens into a clean profile while the real arm still
# protects the camera. Reserve the full upstroke in powered flight.
# Open up *before* a bank. Never change scale or detach the falcon.
func _profile(dt: float, aspect: float, yaw: float, pitch: float) -> void:
	if dt <= 0. or (not _cinema and _telephoto <= .0001):
		_telephoto = 0.
		_close_glide = 0.
		return
	var angle := absf(angle_difference(_heading, _lens_yaw))
	var broadside := smoothstep(.60, 1.46, angle) * (1. - smoothstep(2.01, 2.88, angle))
	var breathing := smoothstep(.95, 1.57, aspect) * smoothstep(6., 16., _altitude)
	var calm := 1. - smoothstep(.26, .68, absf(_curve))
	var level := 1. - smoothstep(.36, .91, absf(_lens_pitch))
	# Free-look can cross the entire frame on one mouse event. Anticipate
	# steep new sight lines while the eye is still clear of the lower wing.
	if _orbit:
		level = minf(level, 1. - smoothstep(.235, .60, absf(pitch)))
		var pan := absf(angle_difference(_lens_yaw, yaw))
		level *= 1. - smoothstep(.58, 1.25, pan) * smoothstep(.05, .24, _telephoto)
	var available := broadside * breathing * calm * level if _cinema and _mode == "flight" and not _is_diving else 0.
	var release := 5.2
	var pullback := not _cinema and _mode == "flight" and _clip == "Glide" and absf(_curve) < .20
	if pullback:
		# When the user exits with X or C on a clear glide, ease out once.
		# Releasing both the long lens and close-up crop at once felt like a snap.
		release = 2.45
	elif _orbit and _mode == "flight" and absf(_curve) < .20 and not _is_diving:
		release = 3.95
	var easing := 1. - exp(-dt * (2.65 if available >= _telephoto else release))
	_telephoto = lerpf(_telephoto, available, easing)
	var quiet := _clip == "Glide" and _clip_time >= .48 and (available > .25 or (pullback and _close_glide > .20))
	_close_glide = lerpf(_close_glide, 1. if quiet else 0., 1. - exp(-dt * (1.82 if quiet else 11.25)))

func _camera_motion(dt: float, airspeed: float) -> void:
	# Two response times retain the short impulse at roll-in, push-over
	# and flare. The difference decays to zero in steady flight. Never
	# differentiate world positions or feed a collision into the lens.
	var bank := clampf(_yaw_velocity * maxf(_speed, 14.) / 31., -1., 1.)
	var slope := atan2(_vertical, maxf(10., _speed))
	var drive := clampf((_thrust_accel - sin(slope) * 7.5) / 17., -1., 1.)
	var goals := Vector3(bank, slope, drive)
	_motion = _motion.lerp(goals, 1. - exp(-dt * 8.5))
	_motion_lag = _motion_lag.lerp(_motion, 1. - exp(-dt * 2.65))
	var clearance := smoothstep(6., 34., _altitude)
	_open_air = lerpf(_open_air, clearance, 1. - exp(-dt * (1.65 if clearance > _open_air else 5.3)))
	# A broad tracking drift on a sustained, open glide. Its phase is
	# distance travelled, so slowing down also brings the camera to rest.
	var quiet := smoothstep(.46, 1.96, _time - _last_mouse) * _open_air
	quiet *= 1. - smoothstep(.07, .48, absf(_curve) + absf(_motion.y) + absf(_motion.z))
	quiet *= 1. - smoothstep(19., 33., airspeed)
	if _mode != "flight" or _orbit or _wide or _cinema or _tour.active:
		quiet = 0.
	else:
		_distance_phase = fposmod(_distance_phase + dt * airspeed * .020, TAU * 2.)
	_glide_arc = lerpf(_glide_arc, quiet, 1. - exp(-dt * (1.18 if quiet > _glide_arc else 3.8)))

func _update_camera(p: Vector3, dt: float) -> void:
	# Smooth a boom and lead angles, not the world position: the true-size
	# bird stays in frame even at 55 m/s. Free look never steers the bird.
	var instant := dt <= 0.0
	if not _orbit and _mode != "perched":
		_orbit_yaw = lerp_angle(_orbit_yaw, 0.0, 1.0 - exp(-dt * 4.4))
		_orbit_pitch = lerpf(_orbit_pitch, 0.0, 1.0 - exp(-dt * 4.4))
		if _time - _last_mouse > 2.0:
			_pitch = lerpf(_pitch, CRUISE_PITCH, 1.0 - exp(-dt * 1.25))
	var opening := 1.0 - smoothstep(0.0, 3.6, _intro)
	var wider := 1.0 if _wide else opening
	# The lens walks round the snag long before it moves in for the portrait.
	# Wait for the final downstroke to close before bringing the eye closer.
	var landing_arc := _mode == "perched" or (_mode == "landing" and _flare_time >= 0.0)
	_perch_arc = move_toward(_perch_arc, 1.0 if landing_arc else 0.0, dt * (0.445 if landing_arc else 0.61))
	var portrait := smoothstep(0.0, 1.0, _perch_arc)
	_direct(dt, portrait)
	var focus := 1.0 if _mode == "perched" else 0.0
	if _mode == "landing":
		focus = smoothstep(1.84, 2.25, _flare_time)
	# Filter air-relative speed separately from the lens. A gust or a
	# collision correction should not pump the field of view. A steep dive
	# carries substantial vertical speed even at a moderate ground pace.
	var airspeed := Vector2(_speed, _vertical).length()
	_camera_motion(dt, airspeed)
	_lens_speed = lerpf(_lens_speed, airspeed, 1. if instant else 1. - exp(-dt * 4.8))
	var speed_mix := smoothstep(13., 49., _lens_speed)
	var chase := 1. if _mode == "flight" and not _orbit and not _tour.active else 0.
	_flight_lens = lerpf(_flight_lens, chase, 1. - exp(-dt * 3.2))
	var steep := smoothstep(13., 41., -_vertical) * smoothstep(4., 23., _altitude)
	_dive_lens = lerpf(_dive_lens, steep * _flight_lens, 1. - exp(-dt * 4.6))
	var river := 0.
	if _mode == "flight" and not _orbit and _altitude < 6. and _water(p):
		river = 1. - smoothstep(2.5, 6., _altitude)
	_water_lens = lerpf(_water_lens, river, 1. - exp(-dt * (4.1 if river > _water_lens else 2.7)))
	var gain := _flight_lens * (1. - .82 * _water_lens) * (1. - .64 * wider)
	var punch := gain * (1. + .32 * _director_mix)
	var lag := _motion - _motion_lag
	var curve := clampf(.54 * _curve + .46 * _motion.x, -1., 1.)
	var drift := _glide_arc * gain
	var glance := sin(_distance_phase) * drift
	var sweep := cos(_distance_phase * .5) * drift
	var surge := clampf(.68 * _motion.z + .54 * lag.z, -1., 1.)
	# Preserve the valley horizon in rising air. A deliberate climb carries
	# the eye higher than a thermal; an actual dive follows the river below.
	var velocity_pitch := atan2(_vertical, maxf(_speed, 18.0))
	var lift_pitch := atan2(_air.y, maxf(_speed, 17.0))
	var up_gain := lerpf(.17, .34, _flight_lens)
	var look := clampf(velocity_pitch * (0.47 if _vertical < 0.0 else up_gain) + lift_pitch * 0.085, -0.43, 0.23)
	look -= .19 * _dive_lens + .137 * _water_lens
	# Follow the climb with the lagging flight path. At the crest the
	# horizon arrives after the bird. Hold a little longer on a pullout.
	look += punch * (.111 * _motion_lag.y - .17 * lag.y - .053 * absf(curve))
	look += .058 * sweep
	if _mode == "landing":
		look = clampf(look, -0.28, 0.13)
	var perch_angle := 2.45 if _support_kind == "branch" else 1.90
	var aim_yaw := _heading + _orbit_yaw - 0.25 * opening * (1. - _director_mix) + perch_angle * _perch_side * portrait + _dolly.x * _director_mix
	aim_yaw += .315 * glance - punch * (.155 * curve + .114 * lag.x)
	# A below-ground orbit would put the thick snag between the eye and
	# the talons. Keep the low view just above the bough for the portrait.
	var perch_floor := lerpf(0.83, 0.055, smoothstep(0.08, 0.88, portrait))
	var aim_pitch := clampf(lerpf(_pitch + look - 0.033 * opening, -0.165, portrait) + _orbit_pitch + _dolly.y * _director_mix, -1.29, perch_floor)
	var aim_bank := (.063 + .043 * _flight_lens) * _curve * (1.0 - 0.5 * wider)
	var turn_lead := (.063 + .026 * _flight_lens) * _curve * (1.0 - focus)
	aim_bank = clampf(aim_bank + punch * (.046 * curve + .029 * lag.x), -.175, .175)
	turn_lead += punch * (.065 * curve + .056 * lag.x) - .041 * glance
	var motion_fov := _flight_lens * (2.4 * speed_mix - 2.5 * _brake_pressure) + 2.1 * _dive_lens
	motion_fov += punch * (3.7 * speed_mix + 3.4 * surge + 1.55 * absf(curve) + 2.6 * _dive_lens)
	motion_fov -= 4.5 * drift + 1.7 * sweep
	var goal_fov := lerpf(minf(MAX_LENS_FOV, 54.0 + speed_mix * 6.5 + wider * 5.0 + motion_fov), 42.0 + wider * 8.0, focus)
	var size := get_viewport().get_visible_rect().size
	var aspect := size.x / maxf(size.y, 1.0)
	var frame_fit := clampf(pow(1.778 / maxf(0.45, aspect), 0.75), 0.90, 2.75)
	var air_radius := lerpf(AIR_BOOM, PANORAMA_BOOM, wider) + 0.12 * speed_mix
	air_radius += _flight_lens * (.22 * speed_mix - .11 * _brake_pressure + .12 * absf(_curve)) + .16 * _dive_lens
	var directed_radius := lerpf(lerpf(air_radius, 0.90 + 0.51 * wider, focus), _dolly.z, _director_mix)
	# Draw close on a calm run and open a little room through the crest.
	# Tucked wings occupy less of the frame, so close in during a dive.
	directed_radius += punch * (.24 * surge + .17 * absf(lag.y) + .14 * absf(curve) - .42 * _dive_lens)
	directed_radius -= .125 * drift + .147 * sweep
	directed_radius = lerpf(directed_radius, maxf(3.38, directed_radius), _water_lens)
	directed_radius += .43 * _edge_pressure
	var distance := directed_radius * _zoom * frame_fit
	var bank_room := 0.215 * smoothstep(0.08, 0.56, absf(_curve))
	var safe_frame := maxf(MIN_AIR_BOOM + bank_room, 1.52 / maxf(aspect, 0.45))
	# At steep free-look angles the tail projects almost vertically.
	var oblique := maxf(absf(_orbit_pitch), 0.24 * absf(angle_difference(0.0, _orbit_yaw)))
	var perch_room := 0.80 + 0.29 * smoothstep(0.0, 0.46, oblique)
	distance = maxf(distance, lerpf(safe_frame, maxf(perch_room, 0.55 / maxf(aspect, 0.45)), focus))
	# Keep even a maximum-zoom panorama inside the surveyed turn-around
	# while circling the perch. Ease back out after launch, not before.
	var compact := 0.0
	if _mode == "landing":
		compact = 1.0 - smoothstep(5.5, 24.0, p.distance_to(_pad))
	elif _mode == "perched":
		compact = 1.0
	elif _mode == "takeoff":
		compact = 1.0 - smoothstep(0.31, 1.10, _age)
	var portrait_limit := 1.76 if is_instance_valid(_support) else 2.51
	distance = lerpf(distance, minf(distance, portrait_limit), compact)
	_profile(dt, aspect, aim_yaw, aim_pitch)
	if _telephoto > .0001:
		var half_height := lerpf(.595, .365, _close_glide)
		var tele_fov := rad_to_deg(2. * atan2(half_height, maxf(1.59, _boom)))
		goal_fov = lerpf(goal_fov, clampf(tele_fov, 17.8, goal_fov), _telephoto)
		var lead := -.024 * sin(angle_difference(_heading, _lens_yaw))
		turn_lead = lerpf(turn_lead, lead, _telephoto)
	var blend := 1.0 if instant else 1.0 - exp(-dt * 5.5)
	var old_yaw := _lens_yaw
	var old_pitch := _lens_pitch
	var yaw_step := angle_difference(_lens_yaw, aim_yaw) * (1.0 - exp(-dt * 7.5))
	var yaw_rate := 3.35 if _orbit else 2.33
	var optical := (1. - smoothstep(30., 49., _camera.fov)) if _orbit else 0.
	yaw_rate = lerpf(yaw_rate, 1.45, optical)
	_lens_yaw = aim_yaw if instant else wrapf(_lens_yaw + clampf(yaw_step, -yaw_rate * dt, yaw_rate * dt), -PI, PI)
	if optical > .001 and not instant:
		var step_limit := lerpf(5.05, .86, optical) * dt
		_lens_pitch += clampf((aim_pitch - _lens_pitch) * blend, -step_limit, step_limit)
	else:
		_lens_pitch = lerpf(_lens_pitch, aim_pitch, blend)
	_lens_bank = lerpf(_lens_bank, aim_bank, blend)
	_lens_lead = lerpf(_lens_lead, turn_lead, blend)
	# As the arm starts to tuck, trade a little sky for room below a full
	# downstroke. Let the horizon return slowly with the arm, not on impact.
	var shoulder := 1.0 - smoothstep(1.58, 2.48, _lens_limit)
	var tilted := smoothstep(0.54, 0.89, absf(_orbit_pitch)) * (1.0 - smoothstep(1.70, 2.55, distance))
	shoulder = maxf(shoulder, tilted)
	var framed_lift := lerpf(0.114, 0.014, maxf(focus, shoulder))
	framed_lift += punch * clampf(.056 * _motion.y + .069 * lag.y, -.093, .032) * (1. - shoulder)
	framed_lift = lerpf(framed_lift, -.029, _water_lens)
	_lens_lift = lerpf(_lens_lift, lerpf(framed_lift, -.003, _telephoto), blend)
	var fov_step := 75. * dt
	_camera.fov = goal_fov if instant else _camera.fov + clampf((goal_fov - _camera.fov) * blend, -fov_step, fov_step)
	var base := Basis.from_euler(Vector3(_lens_pitch, _lens_yaw, 0.0))
	var pivot := p + ANCHOR
	if not instant and (_mode == "flight" or (_mode == "landing" and _flare_time < 0.0)):
		var spin := angle_difference(old_yaw, _lens_yaw) / dt
		var tilt := (_lens_pitch - old_pitch) / dt
		distance = _lookout(pivot, base.z, distance, spin, tilt, dt)
	else:
		_lens_limit = 20.0
		_lens_hold = 0.0
	var opening_wings := _mode == "takeoff" and _boom < 1.44 and distance > _boom
	var rate := 15.0 if opening_wings else 8.3
	if _lens_hold > 0.0 and _boom > distance:
		# Settle the last metre early enough for a close pass without a
		# correspondingly fast change from a fully extended panorama.
		rate = lerpf(16.0, 9.4, smoothstep(0.35, 1.65, _boom - distance))
	# After a narrow pass the eye must recover before the next downstroke.
	# Damping only the retract would leave it too close for several poses.
	if _mode == "flight" and _boom < 1.26 and distance > _boom:
		distance = minf(distance, 1.43)
		rate = 34.0
	var eased := _spring_arm(distance, dt, rate)
	var boom_end := pivot + base.z * eased
	# Probe the actual damped arm, not the input target. A shorter target
	# is not a wall; C and scroll must ease just as smoothly in both directions.
	var available := eased
	# Sight lines from the breast converge on the pupil. Parallel rays
	# can falsely pull the lens inward when a tree merely brushes the
	# side of the arm. Protect the actual eye and near plane separately.
	for offset: Vector3 in [Vector3.ZERO, base.x * 0.047, -base.x * 0.047]:
		var hit := _ray(pivot + offset, boom_end)
		if not hit.is_empty():
			available = minf(available, maxf(0.27, pivot.distance_to(hit.position) - 0.14))
	if not is_equal_approx(_glass_aspect, aspect):
		# Circumscribe the near rectangle at the widest in-game FOV, not
		# the entire arm. The extra centimetre covers lens shift and roll.
		var diagonal := _camera.near * tan(deg_to_rad(MAX_LENS_FOV) * 0.5) * sqrt(1.0 + aspect * aspect)
		(_glass_query.shape as SphereShape3D).radius = maxf(_camera.near, diagonal) + 0.010
		_glass_aspect = aspect
	# Sweep the pupil up to the damped position too. A thin branch can fit
	# between the three breast rays yet clip an ultrawide near-plane corner.
	_glass_query.transform = Transform3D(Basis.IDENTITY, pivot)
	_glass_query.motion = base.z * (available - _camera.near)
	var glass := get_world_3d().direct_space_state.cast_motion(_glass_query)
	if glass.size() == 2 and glass[0] < .999:
		available = minf(available, maxf(.27, _glass_query.motion.length() * glass[0] - .025))
	_glass_query.motion = Vector3.ZERO
	for i in 5:
		_glass_query.transform = Transform3D(Basis.IDENTITY, pivot + base.z * (available - _camera.near))
		if get_world_3d().direct_space_state.intersect_shape(_glass_query, 1).is_empty():
			break
		available = maxf(0.27, available - 0.12)
	if available < eased:
		_boom_rate = 0.0
	_boom = available
	var eye := pivot + base.z * _boom
	var floor_y := _flight_floor(eye) + .25
	if eye.y < floor_y:
		# A low orbit at a river bank can lift the eye above its original ray.
		# Check the corrected sight line as well, including the moving sheet.
		eye.y = floor_y
		var occluder := _ray(pivot, eye)
		if not occluder.is_empty():
			var reach := maxf(.27, pivot.distance_to(occluder.position) - .16)
			eye = pivot + (eye - pivot).limit_length(reach)
			_boom = minf(_boom, reach)
			_boom_rate = 0.
	_camera.look_at_from_position(eye, pivot, Vector3.UP)
	_camera.rotate_object_local(Vector3.RIGHT, _lens_lift)
	_camera.rotate_object_local(Vector3.UP, _lens_lead)
	_camera.rotate_object_local(Vector3.BACK, _lens_bank)


func _lookout(pivot: Vector3, arm: Vector3, target: float, spin: float, tilt: float, dt: float) -> float:
	# A rotating boom can sweep through a tree even when both the bird
	# and the final eye position are clear. Project a sequence of spheres
	# along the arm ahead of time; the final hard rays still guard the view.
	_lens_hold = maxf(0.0, _lens_hold - dt)
	if _lens_hold <= 0.0:
		_lens_limit = move_toward(_lens_limit, 20.0, dt * 2.65)
	if _altitude < 36.0 and (_orbit or _director_mix > .015 or maxf(target, _boom) > 2.4):
		var future := 0.46
		# Preserve a panorama outside the trees. Under the canopy stay close
		# enough that an airborne manual orbit can thread between two stems.
		if target > 3.8 and _terrain.has_method("forest_at"):
			var ahead := pivot + velocity * future
			var forest: float = maxf(_terrain.forest_at(pivot.x, pivot.z), _terrain.forest_at(ahead.x, ahead.z))
			var canopy := smoothstep(0.06, 0.54, forest) * (1.0 - smoothstep(14.0, 29.0, _altitude))
			target = minf(target, lerpf(8.0, 3.8, canopy))
		var yaw := _lens_yaw + clampf(spin * future, -0.82, 0.82)
		var pitch := clampf(_lens_pitch + tilt * future, -1.29, 0.83)
		var swing := Basis.from_euler(Vector3(pitch, yaw, 0.0)).z - arm
		var travel := velocity * future
		travel.y = maxf(travel.y, _flight_floor(pivot + travel) + SKIM + ANCHOR.y - pivot.y)
		for i in 7:
			var r := 1.28 + i * 1.12
			if r > maxf(target, _boom) + 0.58:
				break
			_lens_sweep.transform = Transform3D(Basis.IDENTITY, pivot + r * arm)
			_lens_sweep.motion = travel + swing * r
			var contact := get_world_3d().direct_space_state.cast_motion(_lens_sweep)
			if contact.size() == 2 and contact[0] < 0.999:
				var retreat := 1.30 if _orbit and _wide else (1.49 if _orbit else 1.78)
				var bound := maxf(retreat, r - 1.05)
				if bound <= _lens_limit:
					_lens_limit = bound
					_lens_hold = 0.33
				break
	return minf(target, _lens_limit)

func _spring_arm(target: float, dt: float, frequency: float) -> float:
	# Exact critically damped spring, independent of render/physics ratios.
	if dt <= 0.0:
		_boom_rate = 0.0
		return target
	var gap := _boom - target
	var step := (_boom_rate + frequency * gap) * dt
	var decay := exp(-frequency * dt)
	_boom_rate = (_boom_rate - frequency * step) * decay
	return target + (gap + step) * decay
