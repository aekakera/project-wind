extends SceneTree
## Run after import with --headless --fixed-fps 60 --script res://tests/slipstream.gd
## Exercise a reproducible arc on the real terrain with the animated rig.
var game
var bird
var air
var sound
var failed := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, label: String) -> void:
	if not ok:
		failed += 1
	print("PASS " if ok else "FAIL ",label)

func _pass(from: Vector3,velocity: Vector3,duration: float,hz: int) -> void:
	var dt := 1./hz
	bird.velocity = velocity
	for tick in range(1,roundi(hz*duration)+1):
		var at := from+velocity*(tick*dt)
		bird.global_position = at
		bird._altitude = at.y - game.terrain.surface_at(at.x,at.z)
		# Restore the underlying animation pose between procedural samples,
		# as the normal render callback does before advancing the clip.
		bird._plumes.undo()
		bird._draw_player(at,dt,1.)
		game.terrain.track_ripples(at+Vector3.UP*.111,velocity,dt)
		air._process(dt)
		sound._process(dt)

func _run() -> void:
	var initial_buses := AudioServer.bus_count
	var scene := load(ProjectSettings.get_setting("application/run/main_scene")) as PackedScene
	game = scene.instantiate()
	root.add_child(game)
	await process_frame
	bird = game.player
	air = game.get_node("Slipstream")
	sound = game.soundscape
	if "--tour" in OS.get_cmdline_user_args():
		await _inspect_chase()
		return
	_pass(Vector3(0,115,287),Vector3(0,0,-17),1.,60)
	var cruise: float = air.tip_pressure.x
	_check(cruise > .04 and air.tip_pressure.y > .04,"two active tip filaments")
	var tips: PackedVector3Array = bird.wing_tips()
	for i in 2:
		var point: Vector4 = air._pair[i].points[0]
		_check(tips[i].distance_to(Vector3(point.x,point.y,point.z))<.001,"live primary %d"%i)
	var clear_weather: Dictionary = game.conditions
	game.conditions = clear_weather.duplicate()
	game.conditions.storm = 1.
	_pass(Vector3(0,115,287),Vector3(0,0,-17),1.,60)
	_check(air.tip_pressure.x>cruise+.08,"humid air strengthens the vortex")
	game.conditions = clear_weather
	bird._air = Vector3(9.,3.,0.)
	bird._curve = .73
	_pass(Vector3(0,115,287),Vector3(0,0,-17),1.,60)
	_check(air.tip_pressure.y>air.tip_pressure.x+.07,"bank loads the tips unevenly")
	_check(sound.get_mix().layers.thermal>.02,"crosswind reaches the spatial mix")
	bird._air = Vector3.ZERO
	bird._curve = 0.
	bird._is_diving = true
	_pass(Vector3(0,115,268),Vector3(0,-38,-45),1.,120)
	_check(air.tip_pressure.x > cruise*1.6,"dive strengthens trail")
	_check(sound.get_mix().layers.dive>.07,"dive submix")
	bird._is_diving = false
	_pass(Vector3(-160,12.92,-343),Vector3(0,0,-18),1.,60)
	_check(air.surface_contact.x>.24 and air.surface_contact.y>.24,"left and right water contacts")
	_check(air._spraying and sound.get_mix().layers.wake>.035,"spray and wake sound")
	var start: float = absf(air._tracks[0].x-air._tracks[9].x)
	var spread: float = absf(air._tracks[6].x-air._tracks[15].x)
	_check(spread>start+1.,"wake diverges downstream")
	var sample: Vector4 = air._tracks[6]
	_pass(Vector3(-160,12.92,-343),Vector3(0,0,-18),1.,30)
	print("TRACK 60 Hz ",sample," 30 Hz ",air._tracks[6])
	_check(sample.distance_to(air._tracks[6])<.10,"30 and 60 Hz agree to 10 cm")
	_pass(Vector3(-160,12.92,-361),Vector3(0,18,-18),.25,60)
	_check(air._spraying and air.surface_contact==Vector2.ZERO,"rising flight leaves the previous wake behind")
	_pass(Vector3(0,115,287),Vector3.ZERO,.05,60)
	_check(not air._spraying and air.tip_pressure==Vector2.ZERO,"reset clears the trail")
	sound.set_muted(true)
	_pass(Vector3(0,115,287),Vector3.ZERO,.52,60)
	_check(sound.get_mix().gain==0.,"muting drains all layers")
	game.queue_free()
	await process_frame
	await process_frame
	_check(AudioServer.bus_count==initial_buses,"all scene buses released")
	print("SLIPSTREAM failures=",failed)
	quit(1 if failed else 0)

func _inspect_chase() -> void:
	# Optional 30 Hz projection probe for the tour's first low pass.
	var camera: Camera3D = bird.get_camera()
	RenderingServer.render_loop_enabled = false
	var size := root.get_visible_rect().size
	print("Viewport ",size)
	for i in 354:
		await process_frame
		if i not in [310,319,324,329,339,348]:
			continue
		print("SKIM ",i+1," body ",bird.global_position," strength ",air.surface_contact," velocity ",bird.velocity)
		for slot in [0,9]:
			var q: Vector4 = air._tracks[slot]
			var pos := Vector3(q.x,q.y,q.z)
			var forward := Vector3(bird.velocity.x,0.,bird.velocity.z).normalized()
			print(slot," ",pos," projected ",camera.unproject_position(pos)," +0.6 ",camera.unproject_position(pos+.6*forward)," +1.4 ",camera.unproject_position(pos+1.4*forward))
	quit()
