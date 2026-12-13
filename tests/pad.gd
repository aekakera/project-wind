extends SceneTree
## godot --headless --fixed-fps 60 -s res://tests/pad.gd
## Synthetic events through the real Godot viewport. No SDL hardware required.

const PAD_ID := 2
var game
var bird
var pad
var chart
var checks := 0
var failures := 0

func _initialize() -> void:
	_start.call_deferred()

func _test(ok: bool, label: String) -> void:
	checks += 1
	failures += int(not ok)
	print("PASS " if ok else "FAIL ", label)

func _ticks(count: int) -> void:
	for i in count:
		await process_frame

func _send(e: InputEvent) -> void:
	Input.parse_input_event(e)
	Input.flush_buffered_events()

func _axis(axis: int, value: float, id: int = PAD_ID) -> void:
	var e := InputEventJoypadMotion.new()
	e.axis = axis
	e.axis_value = value
	e.device = id
	_send(e)

func _button(index: int, down: bool, id: int = PAD_ID) -> void:
	var e := InputEventJoypadButton.new()
	e.button_index = index
	e.pressed = down
	e.device = id
	_send(e)

func _tap(index: int, id: int = PAD_ID) -> void:
	_button(index, true, id)
	await _ticks(2)
	_button(index, false, id)
	await _ticks(2)

func _key(k: int, down: bool) -> void:
	var e := InputEventKey.new()
	e.keycode = k
	e.physical_keycode = k
	e.pressed = down
	_send(e)

func _press(k: int) -> void:
	_key(k, true)
	await _ticks(2)
	_key(k, false)
	await _ticks(2)

func _start() -> void:
	var connections := Input.joy_connection_changed.get_connections().size()
	game = load("res://main.tscn").instantiate()
	root.add_child(game)
	await _ticks(5)
	bird = game.player
	pad = bird.get_node("FlightPad")
	chart = game.chart
	_axis(JOY_AXIS_LEFT_X, 1.)
	await _tap(JOY_BUTTON_Y)
	_test(pad.device == -1 and not pad.steers() and not bird._tour.active, "Controller inactive until Start")
	_axis(JOY_AXIS_LEFT_X, 0.)
	await _tap(JOY_BUTTON_START)
	_test(pad.device == PAD_ID and paused and chart.visible and chart.pad and chart._hover == 0, "Start joins and opens paused atlas")
	var at: Vector3
	await _tap(JOY_BUTTON_DPAD_LEFT)
	_test(chart._hover == chart.points.size() - 1, "Previous location wraps")
	await _tap(JOY_BUTTON_DPAD_RIGHT)
	await _tap(JOY_BUTTON_DPAD_DOWN)
	await _tap(JOY_BUTTON_DPAD_DOWN, 3)
	_test(chart._hover == 1 and pad.device == PAD_ID, "Second device cannot take over")
	await _tap(JOY_BUTTON_A)
	_test(not paused and game.waypoint == chart.points[1].id, "A selects waypoint and resumes")
	await _tap(JOY_BUTTON_START)
	_test(chart._hover == 1, "Atlas reopens on chosen destination")
	await _tap(JOY_BUTTON_X)
	_test(game.waypoint.is_empty() and paused, "Clear waypoint")
	at = bird.global_position
	await _tap(JOY_BUTTON_Y)
	_test(bird._tour.active and paused and at == bird.global_position, "Plan flight without unpausing")
	_axis(JOY_AXIS_LEFT_X, .93)
	await _tap(JOY_BUTTON_B)
	_axis(JOY_AXIS_LEFT_X, .92)
	await _ticks(3)
	_test(not paused and bird._tour.active and not pad.steers(), "A stick held through atlas cannot interrupt the tour")
	_axis(JOY_AXIS_LEFT_X, .05)
	for i in 45:
		_axis(JOY_AXIS_LEFT_Y, -.202 + .015 * sin(float(i) * .32))
		_axis(JOY_AXIS_TRIGGER_RIGHT, .124 + .015 * sin(float(i) * .32))
		await process_frame
	_test(bird._tour.active and pad.throttle == 0. and pad.lift == 0., "Edge fluctuations do not trigger wing beats or exit tour")
	_axis(JOY_AXIS_LEFT_Y, -.12)
	_axis(JOY_AXIS_TRIGGER_RIGHT, .08)
	_axis(JOY_AXIS_RIGHT_X, .8)
	_axis(JOY_AXIS_RIGHT_Y, -.67)
	await _ticks(18)
	_test(bird._tour.active and not pad.steers() and bird._orbit and absf(bird._orbit_yaw)>.2 and bird._orbit_pitch>.07, "Dead zone and free orbit on tour")
	_axis(JOY_AXIS_RIGHT_X, 0.)
	_axis(JOY_AXIS_RIGHT_Y, 0.)
	_button(JOY_BUTTON_RIGHT_SHOULDER, true)
	await _ticks(15)
	_test(bird._tour.active and not bird._orbit and bird._zoom < .94, "Release orbit, zoom in on tour")
	_button(JOY_BUTTON_LEFT_SHOULDER, true)
	await _press(KEY_TAB)
	_test(paused and not chart.pad and not game.hud.pad, "Tab opens with keyboard hints after controller")
	await _press(KEY_TAB)
	_button(JOY_BUTTON_RIGHT_SHOULDER, false)
	await _ticks(3)
	_test(pad.zoom == 0. and bird._tour.active and not paused, "No stale shoulder held through keyboard atlas")
	_button(JOY_BUTTON_LEFT_SHOULDER, false)
	await _tap(JOY_BUTTON_RIGHT_STICK)
	_test(bird._zoom == 1., "R3 centres zoom")
	_axis(JOY_AXIS_LEFT_X, .63)
	await _ticks(10)
	_test(not bird._tour.active and pad.turn > .25 and pad.turn < .6 and bird._curve < 0., "Partial steering exits tour")
	_key(KEY_A, true)
	await _ticks(30)
	_test(bird._curve > .7 and not game.hud.pad, "Keyboard wins over opposing stick")
	_key(KEY_A, false)
	_axis(JOY_AXIS_LEFT_X, 0.)
	await _press(KEY_R)
	_axis(JOY_AXIS_TRIGGER_RIGHT, .58)
	await _ticks(68)
	_test(bird._speed > 24. and bird._speed < 31. and not pad.sprint, "Half trigger gives intermediate speed")
	_axis(JOY_AXIS_TRIGGER_RIGHT, 1.)
	await _ticks(82)
	_test(bird._speed > 42. and pad.sprint, "Full acceleration")
	_axis(JOY_AXIS_TRIGGER_LEFT, .25)
	await _ticks(3)
	_test(pad.throttle > .80 and pad.throttle < .92, "Grazing the brake does not cut all thrust")
	_axis(JOY_AXIS_TRIGGER_LEFT, 1.)
	await _ticks(115)
	_test(bird._speed < 7. and not pad.sprint, "Braking wins over acceleration")
	_axis(JOY_AXIS_TRIGGER_RIGHT, 0.)
	_axis(JOY_AXIS_TRIGGER_LEFT, 0.)
	await _press(KEY_R)
	_axis(JOY_AXIS_LEFT_Y, -1.)
	await _ticks(182)
	_test(bird._altitude > 45. and bird._vertical > 10., "Lift using left stick")
	_axis(JOY_AXIS_LEFT_Y, .58)
	await _ticks(30)
	_test(not bird._is_diving and bird._vertical < -2. and bird._vertical > -12., "Partial descent, no premature dive")
	_axis(JOY_AXIS_LEFT_Y, .99)
	await _ticks(6)
	_test(bird._is_diving, "Full descent allows a safe dive")
	_axis(JOY_AXIS_LEFT_Y, 0.)
	await _press(KEY_R)
	await _tap(JOY_BUTTON_B)
	_test(bird._wide and not bird._cinema, "B chooses panorama")
	await _tap(JOY_BUTTON_X)
	_test(bird._cinema and not bird._wide, "X chooses cinematic lens")
	await _tap(JOY_BUTTON_DPAD_UP)
	_test(not game.show_ui, "Hide instruments")
	await _tap(JOY_BUTTON_BACK)
	_test(game.show_ui and game.hud.show_help and game.hud.pad, "View opens controller guide from hidden HUD")
	await _tap(JOY_BUTTON_BACK)
	await _tap(JOY_BUTTON_DPAD_LEFT)
	_test(game.cycling and not game.hud.show_help, "Start sky cycle")
	var old_weather: int = game.weather_index
	await _tap(JOY_BUTTON_DPAD_RIGHT)
	_test(not game.cycling and old_weather != game.weather_index, "Manual weather takes over")
	var old_quality: bool = game.high_quality
	await _tap(JOY_BUTTON_DPAD_DOWN)
	_test(game.high_quality != old_quality, "Switch graphics")
	await _tap(JOY_BUTTON_DPAD_DOWN)
	await _press(KEY_R)
	await _tap(JOY_BUTTON_A)
	_test(bird._mode == "landing", "Landing approach")
	await _tap(JOY_BUTTON_A)
	_test(bird._mode == "flight", "Abort approach")
	await _press(KEY_R)
	await _tap(JOY_BUTTON_A)
	for i in 860:
		if bird._mode == "perched":
			break
		await process_frame
	_test(bird._mode == "perched", "Reached branch")
	await _tap(JOY_BUTTON_A)
	await _ticks(90)
	_test(bird._mode == "flight", "Takeoff")
	_axis(JOY_AXIS_LEFT_X, -.94)
	pad.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	_axis(JOY_AXIS_LEFT_X, -.82)
	pad.notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	_axis(JOY_AXIS_LEFT_X, -.91)
	_test(not pad.steers(), "Focus loss requires recentering")
	_axis(JOY_AXIS_LEFT_X, 0.)
	_axis(JOY_AXIS_LEFT_X, -.94)
	_axis(JOY_AXIS_RIGHT_X, -.77)
	await _ticks(5)
	_test(pad.steers() and bird._orbit, "Axes resume after recenter")
	pad._connection(PAD_ID, false)
	await _ticks(5)
	_test(not pad.steers() and pad.device < 0 and not bird._orbit and not game.hud.pad, "Disconnect clears all commands")
	await _tap(JOY_BUTTON_START, 3)
	_test(pad.device == 3 and chart.visible and paused, "Explicit transfer to another device")
	var hover: int = chart._hover
	var pointer := InputEventMouseMotion.new()
	pointer.relative = Vector2(1., -1.)
	pointer.position = Vector2(50., 50.)
	_send(pointer)
	await _ticks(2)
	_test(chart.pad and chart._hover == hover, "Minor pointer motion leaves focus alone")
	for i in 4:
		pointer.relative = Vector2(1., -1.)
		pointer.screen_relative = pointer.relative
		_send(pointer.duplicate())
	_test(not chart.pad and not game.hud.pad, "Cumulative pointer motion returns to mouse")
	await _tap(JOY_BUTTON_DPAD_RIGHT, 3)
	_test(chart.pad and chart._hover >= 0, "Controller can reclaim atlas focus")
	await _press(KEY_3)
	_test(not chart.pad and chart.selection == chart.points[2].id and paused, "Keyboard marker takes over on map")
	game.queue_free()
	await _ticks(3)
	_test(not paused and Input.joy_connection_changed.get_connections().size() == connections, "Scene cleanup releases signals and pause")
	print("PAD checks=%d failures=%d" % [checks, failures])
	quit(1 if failures else 0)
