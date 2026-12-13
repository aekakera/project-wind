extends Control
## Thin flight instruments. All drawing is in logical 1280 × 720 units,
## without a full-frame screen copy, vignette or bars covering the horizon.
const GOLD:=Color("#ffe3a7")
const SILVER:=Color("#cfe8e8")
const WHITE:=Color("#fffdf2")
const FOAM:=Color("#99f3ef")
const AZURE:=Color("#07192a")
const BEARING:=["С","СВ","В","ЮВ","Ю","ЮЗ","З","СЗ"]
const MODES:={"perched":"ОТДЫХ","takeoff":"ВЗЛЁТ","flight":"ПОЛЁТ","landing":"ПОСАДКА"}
var _hud:Dictionary={}
var _first:=0.0
var _message:=""
var _message_time:=0.0
var _message_total:=0.0
var _metrics:=0.0
var _heading:=0.0
var _alpha:=1.0
var show_help:=false
var pad:=false
var pad_available:=false
var _gradient:GradientTexture2D
var _opening:GradientTexture2D

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	_gradient=GradientTexture2D.new()
	_gradient.width=8
	_gradient.height=96
	_gradient.fill_from=Vector2(.5,0.)
	_gradient.fill_to=Vector2(.5,1.)
	_gradient.gradient=Gradient.new()
	_gradient.gradient.offsets=PackedFloat32Array([0.,.39,1.])
	_gradient.gradient.colors=PackedColorArray([Color(AZURE,.0),Color(AZURE,.12),Color(AZURE,.57)])

	# Keep the short title legible even on a bright bank of cloud, without
	# reducing contrast across the panorama or masking the player.
	_opening=GradientTexture2D.new()
	_opening.width=112
	_opening.height=56
	_opening.fill=GradientTexture2D.FILL_RADIAL
	_opening.fill_from=Vector2(.046,.018)
	_opening.fill_to=Vector2(.996,.018)
	_opening.gradient=Gradient.new()
	_opening.gradient.offsets=PackedFloat32Array([0.,.49,1.])
	_opening.gradient.colors=PackedColorArray([Color(AZURE,.54),Color(AZURE,.433),Color(AZURE,.0)])

func notice(message:String,duration:float) -> void:
	_message=message
	_message_time=duration
	_message_total=duration

func update_flight(dt:float,status:Dictionary,metrics:Dictionary) -> void:
	_first+=dt
	_message_time=maxf(0.,_message_time-dt)
	_metrics+=dt
	_heading=float(status.heading)
	# Keep the compass continuous while stabilising changing digital readouts.
	if _metrics>.087 or _hud.is_empty() or status.mode!=_hud.mode:
		_metrics=0.
		_hud=metrics
		_hud["mode"]=status.mode
		_hud["altitude"]=maxf(0.,float(status.altitude))
		_hud["speed"]=maxf(0.,float(status.speed)*3.6)
		_hud["gust"]=Vector3(status.wind).length()
		_hud["wind"]=str(status.wind_label)
		_hud["wide"]=bool(status.get("wide",false))
		_hud["cinema"]=bool(status.get("cinema",false))
		_hud["tour"]=bool(status.get("tour",false))
		_hud["chapter"]=str(status.get("chapter",""))
		_hud["progress"]=float(status.get("tour_progress",-1.))
	if visible:
		queue_redraw()

func _ink(point:Vector2,text:String,font_size:int,tone:Color,align:=0) -> void:
	var font:=ThemeDB.fallback_font
	var width:=font.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size).x
	var pen:=(point-Vector2(width*float(align)*.5,0)).round()
	var paint:=tone
	paint.a*=_alpha
	draw_string_outline(font,pen,text,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size,4,Color(.012,.036,.065,.37*paint.a))
	draw_string(font,pen,text,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size,paint)

func _arrow(centre:Vector2,angle:float,tone:Color) -> void:
	var path:=PackedVector2Array()
	for p:Vector2 in [Vector2(-7,4),Vector2(0,-6),Vector2(7,4)]:
		path.append(centre+p.rotated(angle))
	draw_polyline(path,Color(AZURE,.5),4.,true)
	draw_polyline(path,tone,1.9,true)

func _guide() -> void:
	var o:=Vector2(40,38)
	var lines:=[
		["W / S","Набрать скорость / тормозить"],["A / D","Поворот"],["Пробел / Ctrl","Выше / ниже, пике"],["Shift","Ускорение"],
		["E","На ветку или землю / отмена / взлёт"],["Мышь / ПКМ","Курс / свободный взгляд"],["Колесо / C","Дистанция / панорама"],
		["P / X / F","Автополёт / кино / фоторакурс"],["Tab / M","Карта и пауза"],["T / F2","Цикл неба / смена погоды"],
		["F3 / F4","Потоки / графика"],["V / − / +","Звук / тише / громче"],
		["R / Esc","К старту / отпустить курсор"],["F1 / H","Скрыть всё / закрыть подсказку"]
	]
	if pad:
		lines=[
			["Левый стик","Высота и курс, до упора вниз: пике"],["RT / LT","Ускорение / торможение"],
			["Правый стик","Осмотреться, нажать для сброса"],["LB / RB","Отдалить / приблизить"],
			["A","Посадка, отмена захода, взлёт"],["B / X","Панорама / кинокамера"],["Y","Начать или завершить автополёт"],
			["Start / L3","Карта и пауза / фоторакурс"],["Крестовина ↑","Скрыть или вернуть приборы"],
			["Крестовина ←","Цикл неба"],["Крестовина →","Сменить погоду"],["Крестовина ↓","Графика"],
			["На карте","Крестовина, A выбрать, B назад"],["View / Back","Закрыть подсказку"]
		]
	draw_rect(Rect2(o,Vector2(436,470)),Color(AZURE,.90))
	draw_rect(Rect2(o+Vector2(0,0),Vector2(3,470)),GOLD)
	_ink(o+Vector2(25,34),"ГЕЙМПАД  /  PROJECT WIND" if pad else "УПРАВЛЕНИЕ  /  PROJECT WIND",16,GOLD)
	for i in lines.size():
		var y:=69.+i*28.
		_ink(o+Vector2(25,y),str(lines[i][0]),14,SILVER)
		_ink(o+Vector2(156,y),str(lines[i][1]),14,WHITE)

func _draw() -> void:
	if _hud.is_empty() or size.x<1. or size.y<1.:
		return
	var ratio:=minf(size.x/1280.,size.y/720.)
	var logical:=size/ratio
	var w:=logical.x
	var h:=logical.y
	draw_set_transform(Vector2.ZERO,0.,Vector2.ONE*ratio)
	_alpha=smoothstep(.57,1.68,_first)
	if _alpha<=0:
		return
	draw_texture_rect(_gradient,Rect2(0,h-164.,w,164.),false,Color(1.,1.,1.,_alpha))
	var base:=h-48.
	var mode:=str(_hud.mode)
	var flight:=str(MODES.get(mode,"ПОЛЁТ"))
	if bool(_hud.tour) and mode=="flight":
		flight="АВТОПОЛЁТ"
	if bool(_hud.cinema):
		flight+="   /   КИНО"
	elif bool(_hud.wide):
		flight+="   /   ПАНОРАМА"
	_ink(Vector2(43,base-38),flight,12,GOLD)
	_ink(Vector2(42,base),"%03d"%roundi(_hud.speed),29,WHITE)
	_ink(Vector2(103,base),"км/ч",13,SILVER)
	draw_line(Vector2(158,base-24),Vector2(158,base+2),Color(SILVER,.56*_alpha),1.)
	_ink(Vector2(175,base),"%d м"%roundi(_hud.altitude),22,WHITE)
	if _hud.gust>.45 and mode=="flight":
		_ink(Vector2(43,base+24),"%s   ·   %.1f м/с"%[_hud.wind,_hud.gust],13,FOAM)
	else:
		var cue:="   /   T   Цикл" if bool(_hud.get("cycling",false)) else "   /   F2"
		if pad:
			cue="   /   ←   Цикл" if bool(_hud.get("cycling",false)) else "   /   →"
		_ink(Vector2(43,base+24),str(_hud.weather)+cue,13,SILVER)
	var target:=str(_hud.target)
	if target.is_empty():
		_ink(Vector2(w-42,base-10),"Плато Семи Ветров",19,WHITE,2)
	else:
		var az:=float(_hud.bearing)
		var total:=maxf(0.,float(_hud.distance))
		var cardinal:String=BEARING[posmod(roundi(az*4.0/PI),8)]
		var range_text:=(" %.2f км"%(total*.001)) if total>=1000. else (" %d м"%roundi(total))
		_ink(Vector2(w-43,base-38),target,16,WHITE,2)
		_ink(Vector2(w-43,base),cardinal+"  ·"+range_text,19,GOLD,2)
		_arrow(Vector2(w-195,base-7),az+_heading,Color(GOLD,_alpha))
	var footer:="Start  Карта   ·   %d / %d   ·   View  Помощь" if pad else "Tab  Карта   ·   %d / %d   ·   H  Помощь"
	_ink(Vector2(w-43,base+24),footer%[_hud.seen,_hud.count],13,SILVER,2)
	if _message_time>0.:
		var opacity:=smoothstep(0.,.32,_message_time)*smoothstep(0.,.20,_message_total-_message_time)
		_ink(Vector2(w*.5,h-65.),_message,16,Color(WHITE,opacity),1)
	elif mode=="perched":
		_ink(Vector2(w*.5,h-61.),"A     Взлететь" if pad else "E     Взлететь",16,GOLD,1)
	elif mode=="landing":
		_ink(Vector2(w*.5,h-61.),"Заход на посадку",15,GOLD,1)
	elif bool(_hud.tour):
		_ink(Vector2(w*.5,h-78.),str(_hud.chapter),16,WHITE,1)
		var prog:=float(_hud.progress)
		if prog>=0.:
			var a:=Vector2(w*.5-96.,h-63.)
			draw_line(a,a+Vector2(192.,0.),Color(SILVER,.38*_alpha),1.2,true)
			draw_line(a,a+Vector2(192.*prog,0.),Color(GOLD,.88*_alpha),1.6,true)
			draw_circle(a+Vector2(192.*prog,0.),2.6,Color(GOLD,_alpha),true,-1.,true)
		_ink(Vector2(w*.5,h-37.),"Y   Свободный полёт       Правый стик   Осмотреться" if pad else "P   Свободный полёт       ПКМ   Осмотреться",13,SILVER,1)
	elif _first<13. and pad:
		_ink(Vector2(w*.5,h-72.),"Левый стик   Курс и высота       RT / LT   Скорость",15,WHITE,1)
		_ink(Vector2(w*.5,h-44.),"Y   Автополёт      X   Кинокамера      A   Посадка      View   Помощь",14,SILVER,1)
	elif _first<13.:
		_ink(Vector2(w*.5,h-72.),"W / S   Скорость      A / D   Курс      Пробел / Ctrl   Высота",15,WHITE,1)
		_ink(Vector2(w*.5,h-44.),"P   Автополёт      X   Кинокамера      E   Посадка      Start   Геймпад" if pad_available else "P   Автополёт       X   Кинокамера       E   Посадка       F1   Без меню",14,SILVER,1)
	if _first<6.2 and not show_help:
		var fade:=1.-smoothstep(4.7,6.2,_first)
		draw_texture_rect(_opening,Rect2(0,0,594.,268.),false,Color(1.,1.,1.,fade*_alpha))
		_ink(Vector2(43,61),"С  А  П  С  А  Н",14,Color(GOLD,fade))
		_ink(Vector2(42,100),"Плато Семи Ветров",30,Color(WHITE,fade))
	if show_help:
		_guide()
