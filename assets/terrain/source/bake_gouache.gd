extends SceneTree
## Offline generation of tileable masks for the opaque landscape materials.
## godot --headless --path . --script res://assets/terrain/source/bake_gouache.gd
## R broad strokes, G middle deposits, B isolated thin strokes, A dry grain.
const WIDTH:=512
var _bytes:=PackedByteArray()
var _random:=RandomNumberGenerator.new()

func _initialize() -> void:
	_random.seed=722846
	_bytes.resize(WIDTH*WIDTH*4)
	for i in WIDTH*WIDTH:
		_bytes[i*4]=119
		_bytes[i*4+1]=111
		_bytes[i*4+2]=0
		_bytes[i*4+3]=_random.randi_range(46,189)
	for i in 632:
		_mark(0,39,153,9,38)
	for i in 1490:
		_mark(1,13,91,4,19)
	for i in 638:
		_mark(2,7,72,2,6)
	for i in 6310:
		_mark(3,3,33,1,4)
	var img:=Image.create_from_data(WIDTH,WIDTH,false,Image.FORMAT_RGBA8,_bytes)
	img.generate_mipmaps()
	quit(ResourceSaver.save(img,"res://assets/terrain/gouache.res",ResourceSaver.FLAG_COMPRESS))

func _mark(channel:int,min_l:int,max_l:int,min_w:int,max_w:int) -> void:
	var start_x:=_random.randi_range(0,WIDTH-1)
	var start_y:=_random.randi_range(0,WIDTH-1)
	var span:=_random.randi_range(min_l,max_l)
	var width:=_random.randi_range(min_w,max_w)
	var pigment:=_random.randf_range(.02,.99)
	var roll:=_random.randf_range(-.19,.19)
	var curve:=_random.randf_range(-.42,.42)
	var lean:=_random.randf_range(-.35,.35)
	var phase:=_random.randf()*TAU
	var wet:=_random.randf_range(.74,1.)
	for bristle in width:
		var v:=(bristle+.5)/width-.5
		var amount:=clampf(pigment+_random.randf_range(-.086,.092),0.,1.)
		var edge:=absf(v)*absf(v)
		var left:=roundi(span*(lean*v+edge*.57+_random.randf_range(-.033,.103)))
		var right:=roundi(span*(1.-edge*.83+_random.randf_range(-.215,.041)))
		var base:=wet*_random.randf_range(.63,1.)
		if _random.randf()<.12:
			base*=.18
		for i in range(left,right):
			var u:=float(i)/span
			var x:=(start_x+i)&511
			var drag:=width*(curve*u*(1.-u)*4.+.033*sin(u*5.7+phase))
			var y:=(start_y+bristle+roundi(roll*i+drag))&511
			var index:=(x+y*WIDTH)*4+channel
			var alpha:=base*(1.-smoothstep(.77,1.05,u)*.69)
			_bytes[index]=roundi(lerpf(_bytes[index],amount*255.,alpha))
