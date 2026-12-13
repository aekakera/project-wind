extends SceneTree
# At 30 Hz request landing from the start, wait on the chosen branch,
# then press the same action to take off. Use the normal gameplay camera.
func _initialize()->void:
	_start.call_deferred()

func _start()->void:
	var game=load("res://main.tscn").instantiate()
	root.add_child(game)
	root.set_disable_input(true)
	game.layer.hide()
	var perched:=-1
	var before:=""
	var success:=false
	for i in 555:
		await process_frame
		var state:Dictionary=game.player.get_status()
		if state.mode!=before:
			print("MODE ",i," ",state.mode," ",state.perch_label," ",state.perch_position)
			before=state.mode
		if state.mode=="perched" and perched<0 and state.perch_kind=="branch":
			perched=i
		if i==2 or (perched>=0 and i==perched+132):
			Input.action_press("sapsan_land")
		if i==4 or (perched>=0 and i==perched+134):
			Input.action_release("sapsan_land")
		if perched>=0 and i>perched+210:
			success=state.mode=="flight"
			break
	print("BRANCH_FILM ",success)
	game.queue_free()
	await process_frame
	quit(0 if success else 1)
