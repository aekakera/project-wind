extends SceneTree
# Reproducible, uncut input replay for Movie Maker at 30 Hz. No transforms
# are injected. The first steering input hands control back to the player.
func _initialize()->void:
	_go.call_deferred()

func _go()->void:
	var game=load("res://main.tscn").instantiate()
	root.add_child(game)
	root.set_disable_input(true)
	game.layer.hide()
	game.player.set_tour(true)
	var events:={
		723:["+up","+forward"],763:["+right"],790:["-right","+boost"],
		818:["-up"],838:["+down"],880:["-down","-forward","-boost"],
		902:["+left"],934:["-left","+up"],969:["-up"]
	}
	for i in 1050:
		if i==389:game.choose_weather(2,5.1)
		if i==654:game.choose_weather(1,5.7)
		if events.has(i):
			for cmd:String in events[i]:
				var key:="sapsan_"+cmd.substr(1)
				if cmd.begins_with("+"):Input.action_press(key)
				else:Input.action_release(key)
		if i%30==0:
			var info:Dictionary=game.player.get_status()
			print("FILM ",i," ",game.player.position," ",info.action," speed ",info.speed," tour ",info.tour)
		await process_frame
	game.queue_free()
	await process_frame
	quit()
