extends SceneTree
## Offline bark relief. Wrapped coordinates let the grain follow a bent limb.
## R is pigment, GB store local slopes and A marks crusts of lichen.
const W:=1024
const MASK:=W-1
func field(seed_id:int,frequency:float,cells:=false)->Image:
	var n:=FastNoiseLite.new()
	n.seed=seed_id
	n.frequency=frequency
	n.fractal_octaves=4
	n.fractal_gain=.47
	if cells:
		n.noise_type=FastNoiseLite.TYPE_CELLULAR
		n.fractal_type=FastNoiseLite.FRACTAL_NONE
		n.cellular_distance_function=FastNoiseLite.DISTANCE_EUCLIDEAN
		n.cellular_return_type=FastNoiseLite.RETURN_DISTANCE2_SUB
	else:
		n.noise_type=FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	return n.get_seamless_image(W,W,false,false,.11,true)

func _initialize()->void:
	var plates:=field(45921,.019,true)
	var slivers:=field(21271,.044,true)
	var warp:=field(78134,.0057)
	var patina:=field(36575,.0094)
	var grain:=field(32661,.0537)
	var img:=Image.create(W,W,false,Image.FORMAT_RGBA8)
	var height:=PackedFloat32Array()
	height.resize(W*W)
	for y in W:
		for x in W:
			var shake:=warp.get_pixel(x,y).r-.5
			var dust:=grain.get_pixel(x,y).r-.5
			var a:=(x+roundi(36.*shake+5.7*dust))&MASK
			var b:=(y+roundi(42.*(patina.get_pixel(x,y).r-.5)+8.4*dust))&MASK
			var face:=plates.get_pixel(a,b).r
			var fibre:=slivers.get_pixel(a,b).r
			var weather:=patina.get_pixel((x*2)&MASK,(b*3)&MASK).r
			var stain:=patina.get_pixel(x,y).r
			var chisel:=smoothstep(.028,.149,face)
			var curl:=smoothstep(.013,.113,fibre)
			var split:=smoothstep(.6,.81,stain+dust*.41)
			var crust:=smoothstep(.62,.741,.81*weather+.19*stain+dust*.41)
			var raised:=.36*chisel+.146*curl+.165*face+.108*fibre+.072*stain+.113*dust-.201*split
			height[y*W+x]=raised+.09*crust
			var tint:=raised*.71+.239*stain+.102*dust+.116*shake
			img.set_pixel(x,y,Color(tint,0.,0.,crust))
	for y in W:
		for x in W:
			var u:=height[y*W+((x-1)&MASK)]-height[y*W+((x+1)&MASK)]
			var v:=height[((y-1)&MASK)*W+x]-height[((y+1)&MASK)*W+x]
			var c:=img.get_pixel(x,y)
			c.g=clampf(.5+u*.88,0.,1.)
			c.b=clampf(.5+v*.49,0.,1.)
			img.set_pixel(x,y,c)
	img.generate_mipmaps()
	quit(ResourceSaver.save(img,"res://assets/forest/rind.res",ResourceSaver.FLAG_COMPRESS))
