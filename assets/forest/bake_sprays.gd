extends SceneTree
## Offline atlas of articulated leaf sprays. Each quadrant is one species.
## Channels encode light, vein ridges, young growth and coverage.
const W:=512
var _rng:=RandomNumberGenerator.new()
var _img:=Image.create(W*2,W*2,false,Image.FORMAT_RGBA8)
var _offset:=Vector2i.ZERO

func _r(a:float,b:float) -> float:
	return _rng.randf_range(a,b)

func _blade(a:Vector2,b:Vector2,width:float,type:int) -> void:
	var axis:=(b-a).normalized()
	var perp:=axis.orthogonal()
	var length:=a.distance_to(b)
	var brightness:=_r(.22,.81)
	var spin:=_r(-.31,.31)
	var age:=_r(.06,.98)
	var sidelight:=_r(-.24,.24)
	for i in range(-1,ceili(length)+2):
		var u:=clampf(float(i)/maxf(1.,length),.0,1.)
		var arc:=maxf(.0,sin(u*PI))
		var envelope:=1.-.33*u
		if type==0:
			envelope*=sqrt(arc)
		if type>0:
			envelope=pow(arc,.61)*(.89+.164*(1.-u))
			envelope*=.935+.065*sin(u*72.)
		if type==3:
			envelope*=.7+.3*absf(sin(u*11.3))
		var w:=maxf(.62,envelope*width)
		var middle:=a+axis*i+perp*spin*width*arc
		for j in range(-ceili(w),ceili(w)+1):
			var p:=middle+perp*j
			var x:=roundi(p.x)
			var y:=roundi(p.y)
			if mini(x,y)<3 or maxi(x,y)>W-4:
				continue
			var side:=float(j)/w
			var value:=brightness+.125*u+sidelight*side
			var vein:=1.-smoothstep(.0,1.3,absf(float(j)))
			if type>0:
				vein+=.43*(1.-smoothstep(.0,.105,absf(fposmod(u*5.7-.58*absf(side),1.)-.5)))
				value+=.14*signf(side)*sidelight
			elif type<0:
				value=.16
				age=.0
				vein=.0
			_img.set_pixel(x+_offset.x,y+_offset.y,Color(value,vein,age,clampf(w+.65-absf(j),0.,1.)))

func _initialize() -> void:
	_rng.seed=927130
	for kind in 4:
		_offset=Vector2i((kind%2)*W,(kind/2)*W)
		var root:=Vector2(256,6)
		var head:=Vector2(256+_r(-43.,43.),455)
		_blade(root,head,4.7,-1)
		var n:=15 if kind==0 else 10
		for step in n:
			var u:=(step+.27)/n
			for side in [-1.,1.]:
				var p:=root.lerp(head,u*.92)
				var axis:=Vector2(side*_r(102.,169.)*(1.-.48*u),_r(69.,132.))
				var end:=p+axis
				_blade(p,end,2.4,-1)
				var leaves:=24 if kind==0 else 7
				for j in leaves:
					var f:=(j+.06)/leaves
					var joint:=p.lerp(end,f)
					var angle:=_r(.39,1.28)*(1. if j%2==0 else -1.)
					var d:=axis.normalized().rotated(angle)
					var l:=_r(28.,67.) if kind==0 else _r(39.,85.)
					var w:=_r(1.7,3.8) if kind==0 else l*_r(.203,.364)
					_blade(joint,joint+d*l,w,kind)
				_blade(end,end+axis.normalized()*48.,3. if kind==0 else 18.,kind)
		_blade(head,head+Vector2(0,51),4. if kind==0 else 15.,kind)
	_img.fix_alpha_edges()
	_img.generate_mipmaps()
	quit(ResourceSaver.save(_img,"res://assets/forest/sprays.res",ResourceSaver.FLAG_COMPRESS))
