extends SceneTree
## godot --headless --fixed-fps 60 --script res://tests/excursion.gd
## Real input from a fresh F5 scene. A complete flight through the living sky.
var game
var bird
var camera:Camera3D
var chart:Control
var checks:=0
var failures:=0

func _initialize() -> void:
	_run.call_deferred()

func _test(ok:bool,what:String) -> void:
	checks+=1
	if not ok:
		failures+=1
	print("PASS " if ok else "FAIL ",what)

func _key(k:int,down:bool) -> void:
	var event:=InputEventKey.new()
	event.physical_keycode=k
	event.keycode=k
	event.pressed=down
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func _step(count:int) -> void:
	for i in count:
		await process_frame

func _tap(k:int) -> void:
	_key(k,true)
	await _step(2)
	_key(k,false)
	await _step(2)

func _click(at:Vector2,button:int=MOUSE_BUTTON_LEFT) -> void:
	# Chart hit tests are in canvas space, but parse_input_event takes a
	# physical window position. Exercise the stretch transform on resize.
	var ratio:float=chart._ratio()
	var p:Vector2=(chart.size-chart.PANEL*ratio)*.5+at*ratio
	p=root.get_final_transform()*p
	for down:bool in [true,false]:
		var event:=InputEventMouseButton.new()
		event.button_index=button
		event.position=p
		event.global_position=p
		event.pressed=down
		Input.parse_input_event(event)
		Input.flush_buffered_events()
		await process_frame

func _map() -> void:
	await _tap(KEY_TAB)
	var hold:Vector3=bird.global_position
	_test(paused and chart.visible and chart.survey.get_size()==Vector2(881,513),"full-resolution relief and pause")
	var good:=true
	for bounds:Vector2i in [Vector2i(1280,720),Vector2i(3440,1440),Vector2i(900,1600)]:
		root.size=bounds
		await _step(3)
		var marks:PackedVector2Array=chart._badge_positions(chart._on_map(hold))
		for j in marks.size():
			await _click(marks[j])
			good=good and game.waypoint==game.locations[j].id
		await _click(Vector2(926,153+3*34))
		good=good and game.waypoint=="observatory"
		await _click(Vector2(318,113),MOUSE_BUTTON_RIGHT)
		good=good and game.waypoint.is_empty()
	_test(good,"pins, list and clear in 16:9 / ultrawide / portrait")
	root.size=Vector2i(1280,720)
	await _step(4)
	await _click(chart.TOUR_BUTTON.get_center())
	_test(bird.get_status().tour and bird.get_status().cinema and hold.is_equal_approx(bird.global_position),"preview a route while paused")
	await _tap(KEY_P)
	_test(not bird.get_status().tour and hold.is_equal_approx(bird.global_position),"decline a route without moving")
	await _tap(KEY_ESCAPE)
	_test(not paused and not chart.visible and not bird.get_status().tour,"return to free flight")
	await _tap(KEY_C)
	await _tap(KEY_P)
	await _step(30)
	_test(bird.get_status().tour and not bird.get_status().wide,"P starts from manual panorama")
	await _tap(KEY_A)
	_test(not bird.get_status().tour and bird.get_status().wide,"steer to leave; previous lens restored")
	await _tap(KEY_X)
	_test(bird.get_status().cinema and not bird.get_status().wide,"X independent of P")
	await _tap(KEY_T)
	await _step(10)
	var before:float=game._next_sky
	await _tap(KEY_TAB)
	await _step(15)
	_test(game.cycling and is_equal_approx(before,game._next_sky),"pause also holds the moving sky")
	await _tap(KEY_TAB)
	await _tap(KEY_F2)
	_test(not game.cycling and game.weather_index==1,"F2 reclaims manual weather")
	for i in 4:
		await _tap(KEY_F2)
	await _step(145)
	_test(game.conditions.key=="day" and game._blend==1.,"return to sunlight without abrupt reset")

func _flight() -> void:
	await _tap(KEY_R)
	await _tap(KEY_T)
	await _tap(KEY_P)
	await _tap(KEY_F1)
	_test(game.cycling and bird.get_status().tour and not game.layer.visible,"clean sky-cycle excursion")
	var ring:Vector3=game.locations[3].position+Vector3.UP*27.
	var closest:=INF
	var ceiling:=0.
	var min_clear:=INF
	var eye_clear:=INF
	var max_shift:=0.
	var fov_min:=INF
	var max_step:=0.
	var prev:=camera.global_basis.get_rotation_quaternion()
	var zoom:=camera.fov
	var blocked:=0
	var slides:=0
	var frames:=0
	var peaks:Dictionary={}
	var modes:Dictionary={}
	var last:float=bird._tour.distance
	for tick in 60*275:
		await process_frame
		frames+=1
		var loc:Vector3=bird.global_position
		var eye:=camera.global_position
		var pivot:Vector3=bird._stage.to_global(bird.ANCHOR)
		closest=minf(closest,loc.distance_to(ring))
		ceiling=maxf(ceiling,loc.y)
		min_clear=minf(min_clear,bird._altitude)
		eye_clear=minf(eye_clear,eye.y-game.terrain.surface_at(eye.x,eye.z))
		var current:=camera.global_basis.get_rotation_quaternion()
		max_step=maxf(max_step,rad_to_deg(prev.angle_to(current)))
		prev=current
		max_shift=maxf(max_shift,absf(camera.fov-zoom))
		zoom=camera.fov
		fov_min=minf(fov_min,zoom)
		var query:=PhysicsRayQueryParameters3D.create(eye,pivot,1)
		if not bird.get_world_3d().direct_space_state.intersect_ray(query).is_empty():
			blocked+=1
		slides+=bird.get_slide_collision_count()
		modes[bird._clip]=true
		if game._blend==1.:
			peaks[game.conditions.key]=true
		var dist:float=bird._tour.distance
		if frames>6000 and dist<last-3000.:
			break
		last=dist
	_test(frames<60*275 and bird.get_status().tour,"continuous lap without teleporting")
	_test(game.discovered.size()==9 and closest<1.,"all nine places and centre of the ring")
	_test(min_clear>.8 and ceiling<bird.CEILING and slides==0,"terrain, water and colliders clear")
	_test(eye_clear>.20 and blocked==0,"unobstructed eye to chest")
	_test(max_step<2.1 and max_shift<1.45 and fov_min<26.,"continuous native profile lens")
	_test(peaks.size()==5 and game.cycling,"all five settled lighting states")
	_test(modes.has("Water_Skim") and modes.has("Splash_Dodge") and modes.has("Glide") and modes.has("Fly_Sprint"),"water, lift and ridge poses")
	print("LAP seconds=",frames/60.," ring=",closest," agl=",min_clear," eye=",eye_clear," max degrees/frame=",max_step," max lens step=",max_shift," actions=",modes.size()," events=",game.soundscape.get_mix().events)
	await _tap(KEY_E)
	_test(not bird.get_status().tour,"landing command has priority over the guide")
	await _tap(KEY_R)
	_test(not bird.get_status().tour and not bird.get_status().cinema,"reset returns manual control")

func _run() -> void:
	root.size=Vector2i(1280,720)
	var scene:=load(ProjectSettings.get_setting("application/run/main_scene")) as PackedScene
	if scene==null:
		quit(1)
		return
	game=scene.instantiate()
	root.add_child(game)
	await _step(6)
	bird=game.player
	camera=bird.get_camera()
	chart=game.chart
	_test(not game.cycling and not bird.get_status().tour and not bird.get_status().cinema,"free flight remains the default")
	_test(bird.get_status().water==game.terrain.is_water(bird.global_position.x,bird.global_position.z),"surface state")
	await _map()
	await _flight()
	game.queue_free()
	await _step(5)
	print("EXCURSION checks=",checks," failures=",failures)
	quit(1 if failures>0 else 0)
