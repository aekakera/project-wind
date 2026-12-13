extends SceneTree
## godot --headless --fixed-fps 60 -s res://tests/portrait.gd
## Inspect the real scene on pause and the exact boundary before it resumes.

class Witness extends Node:
	signal resumed
	func _notification(what: int) -> void:
		if what == NOTIFICATION_UNPAUSED:
			resumed.emit()

var game
var bird
var frame
var camera: Camera3D
var snapshot := PackedByteArray()
var home := Transform3D.IDENTITY
var lens := 0.
var caught := false
var checks := 0
var failures := 0

func _initialize() -> void:
	_start.call_deferred()

func _test(ok: bool, label: String) -> void:
	checks += 1
	failures += int(not ok)
	print("PASS " if ok else "FAIL ", label)

func _ticks(n: int) -> void:
	for i in n:
		await process_frame

func _send(e: InputEvent) -> void:
	Input.parse_input_event(e)
	Input.flush_buffered_events()

func _key(k: int, state: bool) -> void:
	var e := InputEventKey.new()
	e.keycode = k
	e.physical_keycode = k
	e.pressed = state
	_send(e)

func _tap(k: int) -> void:
	_key(k, true)
	await _ticks(2)
	_key(k, false)
	await _ticks(2)

func _state() -> PackedByteArray:
	var values := [bird.global_transform, bird._stage.global_transform, bird.get_status(),
		bird._time, bird._plumes.wet, game.weather_index, game._blend, game._next_sky]
	for i in bird._rig.get_bone_count():
		values.append(bird._rig.get_bone_global_pose(i))
	return var_to_bytes(values)

func _back() -> void:
	if not snapshot.is_empty():
		caught = _state() == snapshot and camera.global_transform == home and camera.fov == lens
		snapshot.clear()

func _enter() -> void:
	home = camera.global_transform
	lens = camera.fov
	snapshot = _state()
	caught = false
	await _tap(KEY_F)

func _contained() -> bool:
	var inverse := camera.global_transform.affine_inverse()
	var projection := camera.get_camera_projection()
	if frame._corners.is_empty():
		return false
	for offset: Vector3 in frame._corners:
		var q: Vector3 = inverse * (frame._centre + offset)
		if -q.z < camera.near or absf(q.x * projection.x.x) > -.92 * q.z or absf(q.y * projection.y.y) > -.92 * q.z:
			return false
	return true

func _start() -> void:
	root.size = Vector2i(1280,720)
	root.content_scale_size = Vector2i(1280,720)
	game = load("res://main.tscn").instantiate()
	root.add_child(game)
	var witness := Witness.new()
	root.add_child(witness)
	witness.resumed.connect(_back)
	await _ticks(6)
	bird = game.player
	camera = bird.get_camera()
	frame = game.photo
	await _tap(KEY_P)
	await _tap(KEY_T)
	await _tap(KEY_F1)
	await _tap(KEY_TAB)
	await _tap(KEY_F)
	_test(paused and game.chart.visible and not frame.active, "Atlas owns its pause")
	await _tap(KEY_ESCAPE)
	await _ticks(55)
	await _enter()
	_test(frame.active and paused and not game.chart.visible, "F pauses the real flight")
	_test(camera.global_transform == home and camera.fov == lens, "Exact composition at entry")
	_test(not game.layer.visible and not frame._card.visible, "Clean view remains clean")
	await _tap(KEY_F1)
	_test(frame._card.visible and not game.show_ui, "Guide is independent of normal HUD")
	await _tap(KEY_TAB)
	_test(not game.chart.visible and frame.active, "No stacked maps")
	_key(KEY_RIGHT, true)
	_key(KEY_PAGEUP, true)
	await _ticks(69)
	_key(KEY_RIGHT, false)
	_key(KEY_PAGEUP, false)
	await _ticks(38)
	_test(camera.fov < lens - 5. and camera.global_position.distance_to(home.origin) > 1., "Orbit and optical zoom")
	_test(_contained(), "All weighted bone envelopes fit")
	_test(_state() == snapshot, "Flight, sky clock, wet state and pose remain fixed")
	await _tap(KEY_HOME)
	await _ticks(135)
	_test(frame.active and paused and camera.global_transform == home and camera.fov == lens, "Home restores without unpausing")
	await _tap(KEY_ESCAPE)
	_test(caught and not paused and bird._tour.active and game.cycling, "Exact resume before the next flight tick")
	_test(not game.layer.visible and not game.show_ui, "Original hidden HUD restored")
	await _tap(KEY_F1)
	await _tap(KEY_F2)
	await _ticks(8)
	_test(game._blend > 0. and game._blend < 1., "Weather is mid-transition")
	await _enter()
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	_send(click)
	var drag := InputEventMouseMotion.new()
	drag.relative = Vector2(220, -36)
	drag.screen_relative = drag.relative
	_send(drag)
	await _ticks(15)
	var release := InputEventMouseButton.new()
	release.button_index = MOUSE_BUTTON_LEFT
	release.pressed = false
	_send(release)
	await _ticks(30)
	_test(frame.active and not game.layer.visible and frame._spin.length() > .5, "Mouse works with instruments temporarily hidden")
	_test(_state() == snapshot, "No drift during a weather blend")
	await _tap(KEY_HOME)
	await _tap(KEY_F)
	await _ticks(130)
	_test(caught and not paused and game.layer.visible and not frame.active, "Can request exit during recenter")
	await _enter()
	game.queue_free()
	witness.queue_free()
	await _ticks(3)
	_test(not paused, "Replacing a scene releases the photo pause")
	print("PORTRAIT checks=%d failures=%d" % [checks, failures])
	quit(1 if failures else 0)
