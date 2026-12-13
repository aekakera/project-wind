extends SceneTree
# Diagnostic camera pass for the secondary falls and the two head pools.
func _initialize()->void:
	_run.call_deferred()

func _run()->void:
	var game=load("res://main.tscn").instantiate()
	root.add_child(game)
	root.set_disable_input(true)
	game.layer.hide()
	var tour:=Camera3D.new()
	game.add_child(tour)
	tour.far=2080.
	tour.fov=52.
	RenderingServer.render_loop_enabled=false
	await process_frame
	var positions:=[]
	for chain:PackedVector3Array in game.get_node("Ravines").reaches:
		var dir:=chain[0]-chain[1]
		dir.y=0.
		dir=dir.normalized()
		positions.append([chain[1]-dir*47.+dir.cross(Vector3.UP)*19.+Vector3.UP*18.,chain[1].lerp(chain[0],.44)])
	for f:Vector4 in game.terrain.FALLS:
		var centre:=Vector3(f.x,f.z,f.y)
		positions.append([centre+Vector3(3.,4.,14.),centre+Vector3(0.,0.,-16.)])
		positions.append([centre+Vector3(17.,8.,52.),centre+Vector3(0.,-18.,3.)])
	tour.make_current()
	for i in positions.size():
		tour.position=positions[i][0]
		if i<6:
			var a:Vector3=game.get_node("Ravines").reaches[i][1]
			for j in 21:
				if game.terrain.height_at(tour.position.x,tour.position.z)<tour.position.y-2.:break
				tour.position=tour.position.lerp(a+Vector3.UP*18.,.137)
		tour.look_at(positions[i][1])
		await process_frame
		await process_frame
		RenderingServer.force_draw(false)
		var image:=root.get_texture().get_image()
		print("VALLEY ",i," ",image.save_jpg(OS.get_environment("SAPSAN_QA").path_join("spring%02d.jpg"%i),.95))
	quit()
