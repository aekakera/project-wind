extends SceneTree
# Controlled approaches to each side and diagonal of the flight box.
func _initialize()->void:
	_start.call_deferred()

func _start()->void:
	var game=preload("res://main.tscn").instantiate()
	root.add_child(game)
	root.set_disable_input(true)
	var bird=game.player
	var guides=game.get_node("Homeward")
	var failed:=0
	var checks:=0
	await process_frame
	for i in 8:
		var course:=Vector3.FORWARD.rotated(Vector3.UP,i*TAU/8.)
		bird._reset()
		var p:=Vector3(506.,362.,0.)
		if absf(course.x)>.1:p.x+=signf(course.x)*978.
		if absf(course.z)>.1:p.z+=signf(course.z)*471.
		bird.position=p
		bird._previous=p
		bird._heading=i*TAU/8.
		bird._yaw=bird._heading
		bird._speed=43.
		bird.velocity=course*43.
		Input.action_press("sapsan_boost")
		var closest:=INF
		var turned:=false
		var count:int=guides.route_count
		var ok:=true
		for j in 590:
			await process_frame
			var margin:float=bird._margin(bird.position)
			closest=minf(closest,margin)
			if bird._auto_turn:turned=true
			if margin<1. or not bird.position.is_finite():ok=false
			if turned and not bird._auto_turn and margin>88.:break
		Input.action_release("sapsan_boost")
		ok=ok and turned and guides.route_count>count and bird.velocity.dot(course)<0.
		checks+=1
		if not ok:failed+=1
		print("PASS " if ok else "FAIL ","edge ",i," margin=",closest," flocks=",guides.route_count-count)
	game.queue_free()
	await process_frame
	print("EDGES checks=",checks," failures=",failed)
	quit(1 if failed>0 else 0)
