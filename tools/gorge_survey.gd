extends SceneTree
func _initialize()->void:
	var t:=preload("res://terrain.gd").new()
	for z in range(-593,633,7):
		for x in range(-643,1650,7):
			if t.height_at(x,z)>11.28: continue
			for i in 12:
				var vec:=Vector2.from_angle(PI*i/6.)
				var end:=Vector2(x,z)+vec*43.
				var top:=t.height_at(end.x,end.y)
				if top<48.:continue
				var heights:=[]
				var slope:=0.
				for k in range(0,52,4):
					var p:=Vector2(x,z)+vec*k
					var h:=roundi(t.height_at(p.x,p.y))
					if k:slope=maxf(slope,h-heights[-1])
					heights.append(h)
				if slope>=10.:
					print("RAVINE ",x," ",z," ",i," ",heights)
	t.free()
	quit()
