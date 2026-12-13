extends SceneTree
# Diagnostic only. Launch with --fixed-fps 30 --script res://tests/frames.gd -- --tour --clean
func _initialize()->void:
	_run.call_deferred()

func _run()->void:
	var game:=load("res://main.tscn").instantiate() as Node3D
	root.add_child(game)
	root.set_disable_input(true)
	var out:=OS.get_environment("SAPSAN_QA")
	if out.is_empty():
		out="user://"
	var ticks:PackedInt32Array=[3,114,245,325,415,515,630,740]
	RenderingServer.render_loop_enabled=false
	for i in range(741):
		await process_frame
		if i==416:
			game.call("choose_weather",2,2.)
		if i==631:
			game.call("choose_weather",3,2.)
		if ticks.has(i):
			RenderingServer.force_draw(false)
			var image:=root.get_texture().get_image()
			var file:=out.path_join("t%03d.jpg"%i)
			print(file," ",image.save_jpg(file,.96)," ",game.player.global_position," ",game.player.get_status().tour)
	quit()
