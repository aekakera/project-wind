extends SceneTree
## Optional source for the loading plate. Run directly; not part of gameplay.
## godot --headless --script res://tools/flightplate.gd -- res://assets/flightplate.png
## Contours are extracted from the same two elevation grids as the flying world.

const HEADER := """<svg xmlns="http://www.w3.org/2000/svg" width="1280" height="720" viewBox="0 0 1280 720">
<defs>
<linearGradient id="flight" x1="0" y1="0" x2="0.35" y2="1">
<stop stop-color="#FFF8D7"/><stop offset="0.54" stop-color="#ffe2a4"/><stop offset="1" stop-color="#da9448"/>
</linearGradient>
<radialGradient id="air" cx="0.5" cy="0.46" r="0.49">
<stop stop-color="#133444"/><stop offset="1" stop-color="#081b29"/>
</radialGradient>
</defs>
<rect width="1280" height="720" fill="#081b29"/>
<ellipse cx="640" cy="333" rx="482" ry="356" fill="url(#air)"/>"""
const MARK := """
<g transform="translate(512 172)">
<circle cx="128" cy="128" r="112" fill="none" stroke="#25505e" stroke-width="1"/>
<path d="M37 124A93 93 0 0 1 199 59M219 128A93 93 0 0 1 57 193" fill="none" stroke="#6abac1" stroke-width="2.35" stroke-linecap="round"/>
<circle cx="210" cy="74" r="4.3" fill="#ffda91"/>
<path d="M25 168Q67 130 106 124Q85 79 48 55Q110 69 143 111L160 101Q174 91 188 104L194 115L181 113L168 121Q131 150 113 206Q105 180 117 151Q85 143 25 168Z" fill="url(#flight)"/>
<path d="M105 124Q109 131 129 135L77 162L87 147L68 148Z" fill="#9ad7d8"/>
<path d="M85 78Q127 98 144 121Q116 111 85 78Z" fill="#c77c39"/>
<path d="M120 189Q119 155 150 132Q132 155 120 189Z" fill="#c9863e"/>
<circle cx="176" cy="104" r="3.3" fill="#172c34"/>
<path d="M75 162L46 184M88 163L66 180" fill="none" stroke="#78c7ce" stroke-width="2.25" stroke-linecap="round"/>
</g>
<g fill="none" stroke-linecap="square" stroke-width="3.65" stroke="#fff1d2">
<path d="M390 485V445H405C424 445 424 468 405 468H390"/>
<path d="M436 485V445H452C470 445 470 468 452 468H436M450 468L465 485"/>
<ellipse cx="500" cy="465" rx="17" ry="20"/>
<path d="M533 477C537 490 558 488 558 474V445"/>
<path d="M603 445H579V485H603M579 464H600"/>
<path d="M650 450C640 440 620 445 620 465C620 485 640 490 650 480"/>
<path d="M666 445H698M682 445V485"/>
<path d="M739 445L751 485L764 449L777 485L789 445"/>
<path d="M806 445V485"/>
<path d="M828 485V445L858 485V445"/>
<path d="M879 445H890C917 445 917 485 890 485H879Z"/>
</g>
<path d="M540 528H622M658 528H740" fill="none" stroke="#4b8e99" stroke-width="1.25"/>
<path d="M640 522L645 528L640 534L635 528Z" fill="#ffdc96"/>
</svg>"""

var _west := (load("res://assets/terrain/shelves.res") as Image).get_data().to_float32_array()
var _east := (load("res://assets/terrain/east.res") as Image).get_data().to_float32_array()

func _elevation(x:int, z:int) -> float:
	return _west[(z*513+x)*4] if x<=512 else _east[(z*369+x-512)*4]

func _contours() -> String:
	var paths:Array[PackedStringArray]=[]
	for k in 10:
		paths.append(PackedStringArray())
	var dirs:=[Vector2(0,0),Vector2.RIGHT,Vector2.ONE,Vector2.DOWN]
	const STEP:=4
	for j in range(0,512,STEP):
		for i in range(0,880,STEP):
			var q:=Vector2(i,j)+Vector2.ONE*STEP*.5
			var paper:=q*1.4+Vector2(24,1.6)
			var radius:=((paper-Vector2(640,358))*Vector2(.86,1.)).length()
			var opacity:=smoothstep(186.,396.,radius)*smoothstep(5.,93.,minf(minf(1280.-paper.x,paper.x),minf(720.-paper.y,paper.y)))
			var density:=roundi(opacity*9.)
			if density<=0:
				continue
			var h:=[_elevation(i,j),_elevation(i+STEP,j),_elevation(i+STEP,j+STEP),_elevation(i,j+STEP)]
			for value in range(12,245,30):
				if value<h.min() or value>h.max():
					continue
				var seg:=PackedVector2Array()
				for edge in 4:
					var nxt:=(edge+1)%4
					if (h[edge]<value)==(h[nxt]<value):
						continue
					var t:=inverse_lerp(float(h[edge]),float(h[nxt]),value)
					var pos:Vector2=dirs[edge].lerp(dirs[nxt],t)
					seg.append((Vector2(i,j)+pos*STEP)*1.4+Vector2(24,1.6))
				for k in range(0,seg.size()-1,2):
					paths[density].append("M%.1f %.1fL%.1f %.1f"%[seg[k].x,seg[k].y,seg[k+1].x,seg[k+1].y])
	var text:=""
	for k in range(1,paths.size()):
		if not paths[k].is_empty():
			text+='<path d="'+''.join(paths[k])+'" fill="none" stroke="#6597a0" stroke-width="1.1" stroke-linecap="round" opacity="%.3f"/>'%(k*.019)
	return text

func _initialize() -> void:
	var args:=OS.get_cmdline_user_args()
	if args.is_empty() or not args[0].ends_with(".png"):
		print("Supply a destination PNG after --")
		quit(1)
		return
	var logo:=Image.new()
	var result:=logo.load_svg_from_string(HEADER+_contours()+MARK)
	if result==OK:
		logo.convert(Image.FORMAT_RGB8)
		result=logo.save_png(args[0])
	print("FLIGHTPLATE ",logo.get_size()," status=",result)
	quit(result)
