extends SceneTree
# Time real display frames, not engine delta or movie encoding. Fly the
# same 12 s path per preset with --fixed-fps 30 --disable-vsync.
func _initialize()->void:
	_start.call_deferred()

func _start()->void:
	var game=load("res://main.tscn").instantiate()
	root.add_child(game)
	root.set_disable_input(true)
	var bird=game.player
	for level in [2,1,0]:
		game.select_quality(level)
		bird._reset()
		bird.set_tour(true)
		var frames:=PackedFloat64Array()
		var draws:=0.
		var tris:=0.
		for i in 360:
			var start:=Time.get_ticks_usec()
			await process_frame
			if i>=60:
				frames.append((Time.get_ticks_usec()-start)*.001)
				draws+=Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
				tris+=Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
		frames.sort()
		var total:=0.
		for ms in frames:total+=ms
		print("PROFILE preset=",level," size=",root.size," frames=",frames.size()," fps=",snappedf(1000.*frames.size()/total,.1)," ms_p50=",frames[150]," ms_p95=",frames[284]," draws=",int(draws/300.)," tris=",int(tris/300.)," end=",bird.position)
	quit()
