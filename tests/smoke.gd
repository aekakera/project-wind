extends SceneTree
## After the initial import, run from the project directory:
## godot --headless --fixed-fps 60 --script res://tests/smoke.gd
## All movement uses the keyboard. No teleportation or direct animation calls.
var checks := 0
var failures := 0
var held: Dictionary = {}
var clips: Dictionary = {}
var game
var bird
var land
var wind
var camera: Camera3D
var skeleton: Skeleton3D

func _initialize() -> void:
	_run.call_deferred()

func _test(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures += 1
	print("PASS " if condition else "FAIL ", label)

func _key(k: int, state: bool) -> void:
	if held.get(k, false) == state:
		return
	var e := InputEventKey.new()
	e.physical_keycode = k
	e.keycode = k
	e.pressed = state
	e.shift_pressed = state and k == KEY_SHIFT
	e.ctrl_pressed = state and k == KEY_CTRL
	Input.parse_input_event(e)
	Input.flush_buffered_events()
	held[k] = state

func _release() -> void:
	for k in held.keys():
		_key(k, false)

func _look(pressed: bool) -> void:
	var mouse := InputEventMouseButton.new()
	mouse.button_index = MOUSE_BUTTON_RIGHT
	mouse.pressed = pressed
	Input.parse_input_event(mouse)
	Input.flush_buffered_events()

func _step(count: int) -> void:
	for i in count:
		await process_frame
		if not paused:
			clips[bird.get_status().action] = true

func _tap(k: int, count: int = 2) -> void:
	_key(k, true)
	await _step(count)
	_key(k, false)
	await _step(2)

func _reset() -> void:
	_release()
	await _tap(KEY_R)
	await _step(7)
	_test(bird.global_position.distance_to(Vector3(0,115,287)) < 6. and not bird.get_status().wide, "R: starting point and chase camera")

func _handshake() -> bool:
	var scene := load(ProjectSettings.get_setting("application/run/main_scene")) as PackedScene
	_test(scene != null, "startup scene")
	_test(root.content_scale_aspect == Window.CONTENT_SCALE_ASPECT_EXPAND, "adaptive window aspect")
	if scene == null:
		return false
	game = scene.instantiate()
	root.add_child(game)
	bird = game.get_node_or_null("Player")
	land = game.get_node_or_null("Terrain")
	_test(bird != null and land != null and game.get_node_or_null("Soundscape") != null, "scene entry")
	if failures:
		return false
	var rigs: Array = bird.find_children("*","Skeleton3D",true,false)
	var players: Array = bird.find_children("*","AnimationPlayer",true,false)
	_test(rigs.size() == 1 and players.size() == 1 and game.find_children("*","CharacterBody3D",true,false).size() == 1, "one playable character and rig")
	if failures:
		return false
	skeleton = rigs[0]
	wind = bird.get_node("Wind")
	camera = bird.get_camera()
	_test(skeleton.get_bone_count() == 75 and skeleton.global_basis.get_scale().is_equal_approx(Vector3.ONE), "75 bones, 1:1 scale")
	_test(players[0].get_animation_list().size() == 26, "23 + 3 animations")
	for action in ["Water_Skim","Splash_Dodge","Wet_Rouse"]:
		_test(players[0].has_animation(action) and players[0].get_animation(action).get_track_count() > 5, "retargeted " + action)
	_test(land.find_children("Shelf_*","MeshInstance3D",true,false).size() == 112, "112 terrain tiles")
	var trees: Dictionary = game.forest.population()
	# Snapshot after the new erosion pass. Check the actual mesh batches
	# independently so counts cannot drift away from the living forest.
	var trunks:=0
	for batch:MultiMeshInstance3D in game.forest.find_children("*","MultiMeshInstance3D",true,false):
		if batch.multimesh.has_meta("trunk_poses"):
			trunks+=batch.multimesh.instance_count
	_test(trunks==6018 and trees.fir+trees.beech+trees.silver==trunks and trees.collision_triangles>=trunks*10,"eastern canopy and collision")
	_test(not land.supports_stone(Vector2(154.,-99.),3.0),"reject unsupported stone at brink")
	_test(not land.supports_stone(Vector2(-187.,-259.),2.5),"reject stone on western waterfall")
	var dry_rims:=true
	for fall:Vector4 in land.FALLS:
		var span:=fall.w*2.35+2.
		var run:=55. if fall.w>9. else 39.
		for i in 121:
			var t:=i/120.
			for side in [-1.,1.]:
				if land.height_at(fall.x+side*span,fall.y-run*t)<fall.z:dry_rims=false
			if land.height_at(fall.x+(2.*t-1.)*span,fall.y-run)<fall.z:dry_rims=false
	_test(dry_rims,"closed elevated waterline except for outlets")
	_test(game.locations.size() == 9 and wind.locations().size() == 11, "nine destinations and eleven currents")
	return true

func _controls() -> void:
	var p: Vector3 = bird.global_position
	await _step(45)
	_test(bird.get_status().mode == "flight" and bird.get_status().altitude > 12. and p.distance_to(bird.global_position) > 4., "spawns gliding")
	_test(camera.is_current() and skeleton.is_visible_in_tree(), "camera and model visible")
	# A formerly selectable landing point inside the large western boulder.
	var rock := Vector3(15.280,34.541,141.732)
	var cast := PhysicsRayQueryParameters3D.create(rock+Vector3.UP*18., rock-Vector3.UP*3., 1)
	cast.hit_back_faces = true
	var hit: Dictionary = bird.get_world_3d().direct_space_state.intersect_ray(cast)
	_test(not hit.is_empty() and str(hit.collider.name).begins_with("WesternCover_"), "western boulder present in physics")
	_test(not bird.call("_landing_point",rock).is_finite(), "reject landing inside a western boulder")
	await _tap(KEY_F1)
	_test(not game.layer.visible, "F1: clean view")
	await _tap(KEY_H)
	_test(game.layer.visible and game.hud.show_help, "H: restore instructions")
	await _tap(KEY_H)
	_look(true)
	await _step(2)
	_test(bird.get("_orbit"), "right mouse: look around")
	await _tap(KEY_TAB)
	_look(false)
	var stopped: Vector3 = bird.global_position
	_test(paused and game.chart.visible and game.chart.survey != null, "Tab: generated map and pause")
	var readable := true
	for site: Dictionary in game.locations:
		var centre: Vector2 = game.chart._on_map(site.position)
		for offset: Vector2 in [Vector2.ZERO, Vector2(-16,-18), Vector2(5,20), Vector2(9,-19), Vector2(16,-15)]:
			var cursor := centre + offset
			var positions: PackedVector2Array = game.chart._badge_positions(cursor)
			for ix in positions.size():
				readable = readable and positions[ix].distance_to(cursor) >= 27.9
				for iy in ix:
					readable = readable and positions[ix].distance_to(positions[iy]) >= 26.9
	_test(readable, "numbered chart pins clear the player and each other")
	var choices := true
	for i in 9:
		await _tap(KEY_1 + i)
		choices = choices and game.waypoint == game.locations[i].id
	_test(choices and game.waypoint == "drowned" and stopped.is_equal_approx(bird.global_position), "1..9 select targets without moving")
	await _tap(KEY_0)
	await _tap(KEY_M)
	_test(not paused and not game.chart.visible and game.waypoint == "", "0/M: automatic target and resume")
	_test(not bird.get("_orbit"), "right mouse release during map pause")
	await _step(32)
	var mix: Dictionary = game.soundscape.get_mix()
	_test(mix.layers.size() >= 8 and mix.gain > .05 and not mix.muted, "sound layers active")
	await _tap(KEY_V)
	await _step(33)
	_test(game.soundscape.get_mix().gain < .01 and game.muted, "V: fade to mute")
	await _tap(KEY_MINUS)
	await _step(28)
	_test(game.gain < mix.volume and not game.muted and game.soundscape.get_mix().gain > .05, "volume down restores sound")
	await _tap(KEY_EQUAL)
	_test(is_equal_approx(game.gain, mix.volume), "volume up")
	await _tap(KEY_F4)
	_test(not game.high_quality and not game.fill.visible and not land.get_node("Fringes").visible and game.forest.visible and root.msaa_3d == Viewport.MSAA_DISABLED, "F4: economy retains forest")
	await _tap(KEY_F4)
	_test(game.quality_level==1 and root.msaa_3d==Viewport.MSAA_2X, "F4: balanced")
	await _tap(KEY_F4)
	_test(game.high_quality and game.fill.visible and land.get_node("Fringes").visible and root.msaa_3d == Viewport.MSAA_4X, "F4: high quality restored")
	var levels := ["dawn","sunset","storm","night","day"]
	for mood: String in levels:
		await _tap(KEY_F2)
		await _step(147)
		var c: Dictionary = game.conditions
		_test(c.key == mood and is_equal_approx(float(game.atmosphere.get_shader_parameter("storm")),float(c.storm)) and game.rain.visible == (mood == "storm"), "F2: " + mood)
	await _tap(KEY_C)
	await _step(73)
	_test(bird.get_status().wide and camera.global_position.distance_to(skeleton.global_position) > 2.63, "C: wide camera")

func _flight() -> void:
	_test(wind.enabled and not wind.visible, "wind active without permanent ribbons")
	await _tap(KEY_F3)
	await _tap(KEY_F3)
	var gains: Array[float] = []
	for i in 3:
		if i > 0:
			await _tap(KEY_F3)
		await _reset()
		var start_y: float = bird.global_position.y
		await _step(354)
		gains.append(bird.global_position.y - start_y)
		_test(wind.visible == (i == 0) and wind.enabled == (i < 2), "F3: wind state %d" % i)
	_test(gains[0] > gains[2] + 8. and gains[1] > gains[2] + 8., "visible and hidden currents lift " + str(gains))
	await _reset()
	await _tap(KEY_W,75)
	var speed: float = bird.get_status().speed
	await _tap(KEY_SHIFT,95)
	var boost: float = bird.get_status().speed
	await _tap(KEY_S,137)
	_test(speed > 18. and boost > speed + 1. and bird.get_status().speed < speed, "W, Shift, S: speed response")
	var level: float = bird.global_position.y
	await _tap(KEY_SPACE,91)
	var peak: float = bird.global_position.y
	await _tap(KEY_CTRL,126)
	await _step(78)
	_test(peak > level + 8. and bird.global_position.y < peak - 16. and clips.has("Dive") and clips.has("Pullout"), "Space, Ctrl: climb, dive, recovery")
	await _reset()
	await _tap(KEY_E)
	await _step(24)
	_test(bird.get_status().mode == "landing", "E: approach")
	await _tap(KEY_E)
	await _step(100)
	_test(bird.get_status().mode == "flight" and clips.has("Air_Recover"), "E: cancel approach")

func _falls() -> void:
	await _reset()
	_key(KEY_W,true)
	var nearest := INF
	var peak := 0.
	var contact := 0
	for i in 1680:
		var pos: Vector3 = bird.global_position
		var goal := Vector2(154., -94. if pos.z > -89. else -202.)
		var offset := goal - Vector2(pos.x,pos.z)
		var steering := angle_difference(float(bird.get("_yaw")), atan2(-offset.x,-offset.y))
		_key(KEY_A, steering > .02)
		_key(KEY_D, steering < -.02)
		_key(KEY_CTRL, pos.z < 132. and pos.z > -175.)
		nearest = minf(nearest,Vector2(pos.x-154.,pos.z+94.).length())
		peak = maxf(peak,bird.get_node("../Soundscape").get_mix().layers.falls)
		contact += bird.get_slide_collision_count()
		await _step(1)
		if pos.z < -194.:
			break
	_release()
	_test(nearest < 9. and bird.global_position.z < -184. and contact == 0, "clear passage over the cascade")
	_test(peak > .13, "waterfall layer rises on approach")

func _lake() -> void:
	# A complete low pass from spawn using A/D to line up three bends.
	await _reset()
	clips.clear()
	var clearance := INF
	var across := 0
	var blockage := 0
	_key(KEY_W,true)
	for i in 2280:
		var pos: Vector3 = bird.global_position
		var goal := Vector2(-117,-244) if pos.z > -244. else (Vector2(-160,-360) if pos.z > -350. else Vector2(-290,-446))
		var delta := goal - Vector2(pos.x,pos.z)
		var steering := angle_difference(float(bird.get("_yaw")), atan2(-delta.x,-delta.y))
		_key(KEY_A, steering > .02)
		_key(KEY_D, steering < -.02)
		_key(KEY_CTRL, pos.z < -65. and pos.z > -362.)
		_key(KEY_SPACE, pos.z < -364. and pos.z > -394.)
		if pos.z < -215. and land.is_water(pos.x,pos.z):
			across += 1
			clearance = minf(clearance, minf(pos.y, camera.global_position.y) - 12.)
		var target := skeleton.global_transform * skeleton.get_bone_global_pose(skeleton.find_bone("Body")).origin
		var ray := PhysicsRayQueryParameters3D.create(camera.global_position, target, 1)
		ray.exclude = [bird.get_rid()]
		if not bird.get_world_3d().direct_space_state.intersect_ray(ray).is_empty():
			blockage += 1
		await _step(1)
		if pos.z < -397.:
			break
	_release()
	_test(game.discovered.has("drowned") and across > 30, "discover the arch in flight")
	_test(clearance > .1 and blockage == 0, "no submersion or blocked camera on lake run")
	_test(clips.has("Water_Skim") and clips.has("Splash_Dodge"), "low skim and lift out")
	await _tap(KEY_E)
	for i in 1840:
		if bird.get_status().mode == "perched":
			break
		await _step(1)
	var pad: Vector3 = bird.global_position
	_test(bird.get_status().mode == "perched" and not land.is_water(pad.x,pad.z), "E: dry perch")
	_test(clips.has("Wet_Rouse"), "shake after a wet flight")
	await _step(90)
	await _tap(KEY_E)
	await _step(150)
	_test(bird.get_status().mode == "flight" and clips.has("Takeoff"), "E: return to free flight")
	_test(game.soundscape.get_mix().events.wing > 0, "wing foley triggered")

func _run() -> void:
	if _handshake():
		await _controls()
		await _flight()
		await _falls()
		await _lake()
	_release()
	paused = false
	if game != null:
		game.queue_free()
	for i in 5:
		await process_frame
	print("SOLO_SMOKE checks=",checks," failures=",failures)
	quit(1 if failures else 0)
