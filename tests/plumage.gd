extends SceneTree
## After the initial import, run in the project directory:
## godot --headless --fixed-fps 60 -s res://tests/plumage.gd
## Real keyboard and actual skin data. No direct pose, time or position writes.

class EndFrame:
	extends Node
	signal sampled
	func _process(_dt: float) -> void:
		sampled.emit()

var game
var bird
var rig: Skeleton3D
var feathers: StandardMaterial3D
var joints := PackedInt32Array()
var anchors := PackedVector3Array()
var held := {}
var checks := 0
var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _test(ok: bool, label: String) -> void:
	checks += 1
	failures += int(not ok)
	print("PASS " if ok else "FAIL ", label)

func _key(k: int, state: bool) -> void:
	if held.get(k, false) == state:
		return
	var e := InputEventKey.new()
	e.physical_keycode = k
	e.keycode = k
	e.pressed = state
	e.ctrl_pressed = state and k == KEY_CTRL
	Input.parse_input_event(e)
	Input.flush_buffered_events()
	held[k] = state

func _tap(k: int) -> void:
	_key(k, true)
	for i in 2:
		await process_frame
	_key(k, false)
	for i in 2:
		await process_frame

func _bind() -> bool:
	# Find one outermost fully-bound primary vertex on each native wing.
	# Its motion can be checked in bird space, independent of chase-camera lag.
	for node: MeshInstance3D in bird._bird.find_children("*", "MeshInstance3D"):
		if not str(node.name).begins_with("03 |"):
			continue
		var arrays := node.mesh.surface_get_arrays(0)
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
		var stride := int(bones.size() / float(points.size()))
		var far := 0.0
		var joint := -1
		var anchor := Vector3.ZERO
		for i in points.size():
			var d := points[i].length_squared()
			if d <= far:
				continue
			for j in range(i * stride, (i + 1) * stride):
				if weights[j] > 0.999:
					joint = rig.find_bone(node.skin.get_bind_name(bones[j]))
					anchor = node.skin.get_bind_pose(bones[j]) * points[i]
					far = d
					break
		if joint < 0 or far < 0.25:
			return false
		joints.append(joint)
		anchors.append(anchor)
		feathers = node.get_active_material(0) as StandardMaterial3D
	return joints.size() == 2 and joints[0] != joints[1] and feathers != null

func _turns() -> void:
	# A physics tick may briefly expose the unmixed rig. Read only the
	# post-process skeleton which the camera and rendering thread receive.
	var observer := EndFrame.new()
	observer.process_priority = 999
	root.add_child(observer)
	var prev := PackedVector3Array([Vector3.ZERO, Vector3.ZERO])
	var velocity := prev.duplicate()
	var peak := 0.0
	var change := 0.0
	var n := 0
	var banked := {}
	# Re-press while the outgoing and incoming animations overlap.
	for k in [KEY_A, KEY_D]:
		for frames in [42, -7, 68, -17, 103, -58]:
			_key(k, frames > 0)
			for i in absi(frames):
				await observer.sampled
				if bird._hold_bank and bird._clip_time > .95:
					banked[bird._clip] = true
				for j in 2:
					var v := rig.get_bone_global_pose(joints[j]) * anchors[j]
					var step := v - prev[j]
					if n >= 2:
						peak = maxf(peak, step.length())
						change = maxf(change, (step - velocity[j]).length())
					velocity[j] = step
					prev[j] = v
				n += 1
	observer.queue_free()
	print("Outer primaries, max step / second difference (mm): ", snappedf(peak * 1000., .1), " / ", snappedf(change * 1000., .1))
	_test(banked.has("Bank_L") and banked.has("Bank_R"), "sustained turns on both sides")
	_test(peak < .075 and change < .041, "no wing rewind or single-frame recoil on re-entry")

func _land() -> void:
	await _tap(KEY_E)
	for i in 1800:
		await process_frame
		if bird._mode == "perched":
			break

func _skim(high_only: bool) -> void:
	await _tap(KEY_R)
	var dry := feathers.roughness
	var color := feathers.albedo_color
	var wettest := dry
	var high_pass := 0
	var top := 0.
	var high_gain := false
	_key(KEY_W, true)
	for i in 2280:
		var pos: Vector3 = bird.global_position
		var goal := Vector2(-117, -244) if pos.z > -244. else (Vector2(-160, -360) if pos.z > -350. else Vector2(-290, -446))
		var delta := goal - Vector2(pos.x, pos.z)
		var turn := angle_difference(float(bird._yaw), atan2(-delta.x, -delta.y))
		_key(KEY_A, turn > .02)
		_key(KEY_D, turn < -.02)
		_key(KEY_CTRL, (pos.z < -65. and pos.z > -162.) or (not high_only and pos.z < -210. and pos.z > -362.))
		_key(KEY_SPACE, pos.z < -364. and pos.z > -394.)
		var before := feathers.roughness
		await process_frame
		var at: Vector3 = bird._stage.to_global(bird.ANCHOR)
		if bird._clip == "Water_Skim" and bird._water(at) and at.y - bird._surface(at) >= 6.5:
			high_pass += 1
			top = maxf(top, at.y - bird._surface(at))
			high_gain = high_gain or feathers.roughness < before - .0001
		wettest = minf(wettest, feathers.roughness)
		if pos.z < (-248. if high_only else -397.):
			break
	for k in held.keys():
		_key(k, false)
	print("High skim frames / max altitude (m): ", high_pass, " / ", snappedf(top, .01))
	_test(high_pass >= 6 and not high_gain, "no wet tint from the skim action alone")
	if high_only:
		await _land()
		_test(wettest == dry and bird._mode == "perched" and bird._clip == "Idle_Breathe", "dry approach does not trigger a wet shake")
		return
	_test(wettest < dry - .10 and feathers.roughness < dry - .05, "low pass changes the actual vane finish")
	await _tap(KEY_TAB)
	var paused_finish := feathers.roughness
	for i in 60:
		await process_frame
	_test(paused and feathers.roughness == paused_finish, "map pauses drying")
	await _tap(KEY_TAB)
	await _tap(KEY_F4)
	_test(not feathers.rim_enabled and not feathers.backlight_enabled, "economy mode")
	await _tap(KEY_F4)
	_test(feathers.rim_enabled and feathers.backlight_enabled, "full-quality response restored")
	await _land()
	_test(bird._clip == "Wet_Rouse" and feathers.roughness < dry - .01, "arrived damp, rousing")
	for i in 120:
		await process_frame
	_test(feathers.roughness == dry and feathers.albedo_color == color, "dry base restored exactly")

func _run() -> void:
	var scene := load(ProjectSettings.get_setting("application/run/main_scene")) as PackedScene
	if scene == null:
		quit(1)
		return
	game = scene.instantiate()
	root.add_child(game)
	await process_frame
	bird = game.player
	rig = bird._rig
	_test(rig.get_bone_count() == 75 and bird._player.get_animation_list().size() == 26, "approved rig and clip set")
	var ready := _bind()
	_test(ready, "both outer primaries")
	if ready:
		await _turns()
		await _skim(false)
		await _skim(true)
	game.queue_free()
	for i in 5:
		await process_frame
	print("PLUMAGE checks=", checks, " failures=", failures)
	quit(1 if failures > 0 else 0)
