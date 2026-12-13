extends RefCounted
## Hillshade for the in-flight atlas. One coloured pixel per actual terrain
## vertex, including the eastern forest. The worker sees only value arrays;
## it never reads the scene tree, draws a Control or calls the GPU.
const TEAL:=Color("#095561")
const GRASS:=Color("#97bc53")
const MOSS:=Color("#378e68")
const OCHRE:=Color("#ebae54")
const FOG:=Color("#f9eec7")
const STONE:=Color("#718398")
const RIVER:=Color("#2ae1dc")
const DEEP:=Color("#13468b")
const BANK:=Color("#ffdc8c")
const ROAD:=Color("#ffdc87")
const EMBER:=Color("#d44228")
const BIRCH:=Color("#f4b24e")
const SHALE:=Color("#13335c")
const SUN:=Color("#ffe799")
const PINE:=Color("#073851")
const SPRING:=Color("#9dd95c")
var _falls:Array=[]
var _thread:=Thread.new()
var _result:Image
var _width:=0
var _height:=0
var _source:=PackedFloat32Array()
var _water:=PackedFloat32Array()
var _scale:=1.0
var _west:=0.
var _north:=0.

func start(terrain:Node3D) -> void:
	# The stitched float atlas is shared. Never mutate or clear it.
	_source=terrain.get("_atlas")
	_width=int(terrain.STRIDE)
	_height=int(terrain.GRID)
	_scale=float(terrain.STEP)
	_west=float(terrain.X_MIN)
	_north=float(terrain.Z_MIN)
	_falls=terrain.FALLS.duplicate()
	# Resolve raised pools from the same function as the flight model. The
	# rest of the watershed uses the constant sea-level of the main rivers.
	_water.resize(_width*_height)
	_water.fill(terrain.SEA)
	for j in _height:
		var z:=_north+_scale*j
		for fall:Vector4 in terrain.FALLS:
			if terrain.water_at(fall.x,z)<=terrain.SEA:
				continue
			var centre:=roundi((fall.x-_west)/_scale)
			for step:int in [-1,1]:
				var i:=centre
				while i>=0 and i<_width:
					var v:float=terrain.water_at(_west+_scale*i,z)
					if v<=terrain.SEA:
						break
					_water[j*_width+i]=v
					i+=step
	if _thread.start(_engrave,Thread.PRIORITY_LOW)!=OK:
		_result=_engrave()

func ready() -> bool:
	return not _thread.is_alive()

func finish() -> Image:
	if _thread.is_started():
		_result=_thread.wait_to_finish()
	_source=PackedFloat32Array()
	_water=PackedFloat32Array()
	return _result

func _engrave() -> Image:
	var sheet:=Image.create(_width,_height,false,Image.FORMAT_RGB8)
	var noise:=FastNoiseLite.new()
	noise.seed=23901
	noise.frequency=.113
	noise.fractal_octaves=3
	var inv:=.5/_scale
	for j in _height:
		var a:=maxi(0,j-1)*_width
		var b:=mini(_height-1,j+1)*_width
		var up:=maxi(0,j-4)*_width
		var down:=mini(_height-1,j+4)*_width
		var line:=j*_width
		var z:=_north+_scale*j
		for i in _width:
			var id:=line+i
			var h:=_source[id*4]
			var depth:=_water[id]-h
			var brush:=noise.get_noise_2d(float(i)*.83+float(j)*.42,float(j)*2.36)
			var dapple:=noise.get_noise_2d(float(i)*.21,float(j)*.34)
			if depth>=0.:
				var blue:=RIVER.lerp(DEEP,smoothstep(.35,12.,depth+brush*.59))
				blue=blue.lerp(Color("#93f5dc"),.21*smoothstep(.17,.61,brush+.21*dapple))
				var coast:=1.-smoothstep(.0,1.05,depth)
				sheet.set_pixel(i,j,blue.lerp(Color("#fdf5bd"),coast*.77))
				continue
			var left:=maxi(i-1,0)
			var right:=mini(i+1,_width-1)
			var gx:=(_source[(line+right)*4]-_source[(line+left)*4])*inv
			var gz:=(_source[(b+i)*4]-_source[(a+i)*4])*inv
			var slope:=sqrt(gx*gx+gz*gz)
			var east:=mini(i+4,_width-1)
			var west:=maxi(i-4,0)
			var rel:=h-.25*(_source[(up+i)*4]+_source[(down+i)*4]+_source[(line+west)*4]+_source[(line+east)*4])
			var sharp:=smoothstep(.48,1.48,slope+.23*brush)
			var sun:=(.57+.72*gx+.41*gz)/sqrt(1.+slope*slope)
			var stroke:=.24*brush+.12*dapple
			var lit:=sun+stroke+.037*clampf(rel,-9.,9.)
			var shade:=1.-smoothstep(-.32,.42,lit)
			var tone:=MOSS.lerp(GRASS,smoothstep(19.,102.,h+41.*dapple+17.*brush))
			tone=tone.lerp(OCHRE,smoothstep(112.,207.,h+22.*dapple+15.*brush))
			var x:=_west+_scale*i
			var canopy:=_source[id*4+2]
			if canopy>.001:
				var wood:=TEAL
				var red:=smoothstep(.0,1.,1.-Vector2(x-1100.,z+146.).length()*.009)
				var grove:=smoothstep(.0,1.,1.-Vector2(x-210.,z+310.).length()*.008)
				wood=wood.lerp(EMBER,red).lerp(BIRCH,grove)
				tone=tone.lerp(wood,clampf(canopy*(.93 if x>704. else .69)+.084*brush,.0,1.))
			var crag:=STONE.lerp(FOG,smoothstep(83.,229.,h+25.*brush))
			crag=crag.lerp(SHALE,.51*(1.-smoothstep(.09,.43,lit)))
			tone=tone.lerp(crag,sharp)
			tone=tone.lerp(SHALE,.76*shade)
			tone=tone.lerp(SUN,.35*smoothstep(.69,.94,lit))
			tone=tone.lerp(FOG,smoothstep(.78,1.17,lit)*sharp*.7)
			tone*=.98+.11*brush+.067*dapple
			tone=tone.lerp(BANK,(1.-smoothstep(.0,1.8,-depth))*.82)
			# Thin contour bands conform to the relief; fade on sheer walls.
			var ridge:=absf(fposmod(h+11.5,23.)-11.5)
			var ink:=(1.-smoothstep(.12,.25+minf(1.45,slope*2.7),ridge))*(1.-sharp)
			tone*=1.-.139*ink*smoothstep(.02,.13,slope)
			tone=tone.lerp(ROAD,_source[id*4+1]*.86)
			sheet.set_pixel(i,j,tone)
	for fall:Vector4 in _falls:
		var centre:=roundi((fall.x-_west)/_scale)
		var lip:=roundi((fall.y-_north)/_scale)
		var half:=roundi(fall.w/_scale)
		for row in 6:
			for offset in range(-half,half+1):
				var froth:=.89 if row in [0,5] else (.69 if offset%2==0 else .22)
				sheet.set_pixel(centre+offset,lip+row,RIVER.lerp(Color.WHITE,froth))
	return sheet

# Print a shadow and sunward crown for each real stand. The two tiny
# strokes use positions recorded as the MultiMeshes were planted, not a
# random dither or a synchronous GPU readback of 8,000 transforms.
func add_canopy(scene:Node3D) -> int:
	var count:=0
	for block:MultiMeshInstance3D in scene.find_children("*","MultiMeshInstance3D",true,false):
		if not block.multimesh.has_meta("survey_grove"):
			continue
		var crowns:PackedVector2Array=block.multimesh.get_meta("survey_grove")
		var west:=str(block.name).begins_with("Juniper") or str(block.name).begins_with("Umbrella")
		var thick:=str(block.name).begins_with("Beech") or str(block.name).begins_with("Umbrella")
		var shade:=.48 if west else .63
		for tree:Vector2 in crowns:
			var x:=roundi((tree.x-_west)/_scale)
			var z:=roundi((tree.y-_north)/_scale)
			if x<0 or z<0 or x>=_width or z>=_height:
				continue
			count+=1
			var tint:=.5+.5*sin(.17*x+.31*z+sin(.22*z))
			var dark:=PINE.lerp(TEAL,tint*.63)
			var rim:=SPRING.lerp(SUN,tint*.84 if thick else tint*.24)
			if tree.distance_squared_to(Vector2(1100,-146))<8300.:
				dark=Color("#863442")
				rim=Color("#ff963e")
			var base:=_result.get_pixel(x,z)
			_result.set_pixel(x,z,base.lerp(dark,shade))
			if x<1 or z<1 or x>=_width-1 or z>=_height-1:
				continue
			_result.set_pixel(x,z+1,_result.get_pixel(x,z+1).lerp(dark,shade*.73))
			_result.set_pixel(x+1,z+1,_result.get_pixel(x+1,z+1).lerp(PINE,.29))
			_result.set_pixel(x-1,z-1,_result.get_pixel(x-1,z-1).lerp(rim,.27 if west else .33))
			_result.set_pixel(x,z-1,_result.get_pixel(x,z-1).lerp(rim,.27))
			if thick:
				_result.set_pixel(x+1,z,_result.get_pixel(x+1,z).lerp(dark,shade*.76))
				_result.set_pixel(x,z-1,_result.get_pixel(x,z-1).lerp(rim,.15))
	return count
