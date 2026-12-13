extends Control
## Live chart in world metres. Paths, water, forests, thermals, the peregrine
## and every objective all come from the live scene rather than a copied map.
signal waypoint_changed(id:String)
signal pointer_or_key
const WEST:=-704.0
const EAST:=1716.0
const NORTH:=-704.0
const SOUTH:=704.0
const PPM:=.3125
const MAP_POS:=Vector2(26.,26.)
const MAP_SIZE:=Vector2((EAST-WEST)*PPM,(SOUTH-NORTH)*PPM)
const PANEL:=Vector2(1164.,572.)
const TOUR_BUTTON:=Rect2(805.,477.,331.,40.)
const GUIDE:={
	"lookout":"За срезом скалы открывается вся долина. Возьми чуть правее к светлому руслу.",
	"terraces":"К западу от русла пройди над ступенями и каменными арками.",
	"grove":"На северном берегу за водопадом ищи раскидистую крону.",
	"observatory":"Пройди сквозь светящееся кольцо. На тёмном небе оно видно издалека.",
	"camp":"Между долинами на перевале ищи паруса и очаг.",
	"redheart":"Тёмная кромка леса расходится у дерева с медной листвой.",
	"whisper":"Ищи на востоке узкую переправу между крутыми берегами.",
	"bluff":"Набери высоту над восточным лесом. За ним лежит край высокого плато.",
	"drowned":"Над озером ищи тени древних врат. Спустись ближе к воде."
}
const GOLD:=Color("#ffcd7c")
const INK:=Color("#07192a")
const PAPER:=Color("#fff2d6")
const SOFT:=Color("#abc6ca")
const MARK:=Color("#70ddcd")
const FLOATING:=Color("#a3f4ff")
const BORDER:=Color("#947b51")
const COAL:=Color("#142d3c")
var _serif:=SystemFont.new()
var _labels:Array[Rect2]=[]
var terrain: Node3D
var player: CharacterBody3D
var points: Array
var seen: Dictionary
var selection:=""
var survey: ImageTexture
var routes:Array
var wind_mode:=0
var _cursor_motion:=Vector2.ZERO
var _pointer_clock:=-200
var pad:=false:
	set(value):
		pad=value
		_cursor_motion=Vector2.ZERO
var _hover:=-1
var _resume_mouse:=Input.MOUSE_MODE_VISIBLE
var _journey:=PackedVector2Array()

func setup(land:Node3D, explorer:CharacterBody3D, locations:Array, visits:Dictionary, plate:Image) -> void:
	terrain=land
	player=explorer
	points=locations
	seen=visits
	routes=player.get_node("Wind").call("locations")
	survey=ImageTexture.create_from_image(plate)
	_serif.font_names=PackedStringArray(["Georgia","Constantia","Noto Serif","DejaVu Serif"])
	_serif.font_weight=600
	var trace:PackedVector2Array=player.call("tour_path")
	for p:Vector2 in trace:
		_journey.append(MAP_POS+(p-Vector2(WEST,NORTH))*PPM)
	process_mode=Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter=Control.MOUSE_FILTER_STOP
	get_viewport().size_changed.connect(queue_redraw)
	hide()

func _ratio() -> float:
	return maxf(.01,minf(1.,minf((size.x-24.)/PANEL.x,(size.y-24.)/PANEL.y)))

func _panel(p:Vector2) -> Vector2:
	var scale:=_ratio()
	return (p-(size-PANEL*scale)*.5)/scale

func _hit(p:Vector2) -> int:
	if TOUR_BUTTON.has_point(p):
		return -2
	if Rect2(804,131,330,34*points.size()).has_point(p):
		return clampi(floori((p.y-131.)/34.),0,points.size()-1)
	if not Rect2(MAP_POS,MAP_SIZE).has_point(p):
		return -1
	var badges:=_badge_positions(_on_map(player.global_position))
	var near:=-1
	var radius:=17.
	for i in points.size():
		var d:=minf(p.distance_to(badges[i]),p.distance_to(_on_map(points[i].position))+5.)
		if d<radius:
			near=i
			radius=d
	if near<0:
		for i in _labels.size():
			if _labels[i].has_point(p):
				return i
	return near

func move_focus(step:int) -> void:
	if points.is_empty():
		return
	if _hover<0 or step==0:
		_hover=0
		for i in points.size():
			if points[i].id==selection:
				_hover=i
				break
		if step<0 and selection.is_empty():
			_hover=points.size()-1
	else:
		_hover=posmod(_hover+step,points.size())
	pad=true
	queue_redraw()

func _select(index:int) -> void:
	selection="" if index<0 else str(points[index].id)
	waypoint_changed.emit(selection)
	queue_redraw()

func _route() -> void:
	var state:Dictionary=player.call("get_status")
	if state.mode!="landing":
		player.call("set_tour",not bool(state.tour))
	queue_redraw()

func _toggle() -> void:
	if not visible and get_tree().paused:
		return
	if visible:
		hide()
		Input.mouse_mode=_resume_mouse
		get_tree().paused=false
	else:
		_resume_mouse=Input.mouse_mode
		_hover=-1
		mouse_default_cursor_shape=Control.CURSOR_ARROW
		show()
		get_tree().paused=true
		Input.mouse_mode=Input.MOUSE_MODE_VISIBLE
	queue_redraw()

func _exit_tree() -> void:
	# Return both resources we borrowed even when a paused scene is replaced.
	if visible and get_tree()!=null:
		get_tree().paused=false
		Input.mouse_mode=_resume_mouse

func _pointer_moved(event:InputEventMouseMotion) -> bool:
	# Pixel-space displacement keeps one threshold across different
	# viewport stretch settings and recovers slow continuous movement.
	var now:=Time.get_ticks_msec()
	if now-_pointer_clock>170:
		_cursor_motion=Vector2.ZERO
	_pointer_clock=now
	var delta:=event.screen_relative
	if delta==Vector2.ZERO:
		delta=event.relative*get_viewport().get_final_transform().get_scale()
	_cursor_motion+=delta
	return _cursor_motion.length_squared()>16.

func _input(event:InputEvent) -> void:
	if pad:
		if event is InputEventMouseMotion:
			if not _pointer_moved(event):
				return
			pointer_or_key.emit()
		elif (event is InputEventKey or event is InputEventMouseButton) and event.pressed:
			pointer_or_key.emit()
	if visible and event is InputEventMouseMotion:
		var candidate:=_hit(_panel(event.position))
		if candidate!=_hover:
			_hover=candidate
			mouse_default_cursor_shape=Control.CURSOR_ARROW if _hover==-1 else Control.CURSOR_POINTING_HAND
			queue_redraw()
		return
	if visible and event is InputEventMouseButton and event.pressed:
		if event.button_index==MOUSE_BUTTON_LEFT:
			var hit:=_hit(_panel(event.position))
			if hit==-2:
				_route()
			elif hit>=0:
				_select(hit)
		elif event.button_index==MOUSE_BUTTON_RIGHT:
			_select(-1)
		get_viewport().set_input_as_handled()
		return
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	var key:int=event.physical_keycode if event.physical_keycode else event.keycode
	if key==KEY_TAB or key==KEY_M or (visible and key==KEY_ESCAPE):
		get_viewport().set_input_as_handled()
		_toggle()
	elif visible and key>=KEY_0 and key<=KEY_0+points.size():
		_select(key-KEY_1)
		get_viewport().set_input_as_handled()
	elif visible and key==KEY_P:
		_route()
		get_viewport().set_input_as_handled()

func _route_ink(on:bool) -> void:
	if _journey.size()<4:
		return
	var tint:=Color(GOLD,.96 if on else .64)
	draw_polyline(_journey,Color(INK,.66),4.4,true)
	draw_polyline(_journey,tint,1.67,true)
	for j in range(7,_journey.size()-1,20):
		var mid:=_journey[j]
		var along:=_journey[j-1].direction_to(_journey[j+1])
		var across:=Vector2(-along.y,along.x)
		var pin:=PackedVector2Array([mid+along*4.,mid-along*3.+across*3.,mid-along*3.-across*3.])
		draw_colored_polygon(pin,tint)

func _text(at:Vector2,text:String,px:int,color:Color) -> void:
	draw_string(ThemeDB.fallback_font,at,text,HORIZONTAL_ALIGNMENT_LEFT,-1,px,color)

func _on_map(p:Vector3) -> Vector2:
	return MAP_POS+Vector2(p.x-WEST,p.z-NORTH)*PPM

# Label numbers sit clear of the bird icon, including when a nominal offset
# (e.g. at the saddle) would put a badge exactly under the bird itself.
func _badge_fits(pin:Vector2, icon:Vector2, used:PackedVector2Array, anchors:PackedVector2Array, index:int) -> bool:
	if pin.distance_squared_to(icon)<784.0 or not Rect2(MAP_POS,MAP_SIZE).grow(-14.).has_point(pin):
		return false
	for other:Vector2 in used:
		if pin.distance_squared_to(other)<729.0:
			return false
	for k in anchors.size():
		if k!=index and pin.distance_squared_to(anchors[k])<225.0:
			return false
	return true

func _badge_positions(icon:Vector2) -> PackedVector2Array:
	var anchors:=PackedVector2Array()
	for site:Dictionary in points:
		anchors.append(_on_map(site.position))
	var badges:=PackedVector2Array()
	for i in points.size():
		var mark:=anchors[i]
		var pin:=mark
		match points[i].id:
			"observatory": pin+=Vector2(-16,-18)
			"camp": pin+=Vector2(5,20)
			"drowned": pin+=Vector2(9,-19)
		if not _badge_fits(pin,icon,badges,anchors,i):
			var away:=icon.direction_to(mark)
			if away.is_zero_approx():
				away=Vector2(1,-1).normalized()
			for radius:float in [29.,38.,48.,62.]:
				var found:=false
				for step in [0,-1,1,-2,2,-3,3,-4]:
					var trial:=mark+away.rotated(float(step)*PI/4.)*radius
					if _badge_fits(trial,icon,badges,anchors,i):
						pin=trial
						found=true
						break
				if found:
					break
		badges.append(pin)
	return badges

func _winds() -> void:
	if wind_mode==2:
		return
	for route:Dictionary in routes:
		if route.type=="lift":
			var centre:=_on_map(Vector3(route.x,0,route.z))
			var radius:float=route.radius*PPM
			draw_arc(centre,radius,0.,TAU,33,Color(INK,.34),2.7,true)
			draw_arc(centre,radius,0.,TAU,33,Color(FLOATING,.84),1.15,true)
			draw_arc(centre,radius*.66,-.3,4.1,19,Color(FLOATING,.77),1.,true)
			var v:=PackedVector2Array([centre+Vector2(-4,1),centre+Vector2(0,-3),centre+Vector2(4,1)])
			draw_polyline(v,FLOATING,1.7,true)
		else:
			var path:=PackedVector2Array()
			for coord:Array in route.points:
				path.append(_on_map(Vector3(coord[0],0,coord[1])))
			draw_polyline(path,Color(INK,.47),3.1,true)
			draw_polyline(path,Color(FLOATING,.89),1.21,true)
			for i in range(3,path.size(),6):
				var t:Vector2=(path[i]-path[i-1]).normalized()
				var w:=Vector2(-t.y,t.x)
				var v:=PackedVector2Array([path[i]-t*5.+w*3.,path[i],path[i]-t*5.-w*3.])
				draw_polyline(v,FLOATING,1.75,true)

func _line_art(at:Vector2,coords:Array,tint:Color,k:float) -> void:
	var path:=PackedVector2Array()
	for i in range(0,coords.size(),2):
		path.append(at+Vector2(coords[i],coords[i+1])*k)
	draw_polyline(path,tint,1.45*k,true)

func _symbol(id:String,p:Vector2,tint:Color,k:float=1.) -> void:
	match id:
		"lookout":
			_line_art(p,[-8,4,-3,-5,2,2,5,-2,8,4,-8,4],tint,k)
			draw_circle(p+Vector2(4,-5)*k,1.64*k,tint,true,-1,true)
		"terraces":
			_line_art(p,[-8,5,-3,5,-3,1,1,1,1,-3,7,-3],tint,k)
			_line_art(p,[-8,0,-6,0,-6,-4,-1,-4,-1,-6,5,-6],tint,k)
		"grove":
			for spec:Vector3 in [Vector3(-3,-1,3.8),Vector3(3,-1,3.6),Vector3(0,-4,3.5)]:
				draw_circle(p+Vector2(spec.x,spec.y)*k,spec.z*k,tint,true,-1,true)
			_line_art(p,[0,-1,0,6],tint,k)
			_line_art(p,[-4,6,4,6],tint,k)
		"observatory":
			draw_arc(p,6.*k,0.,TAU,24,tint,1.4*k,true)
			_line_art(p,[-3,0,0,-4,3,0,0,4,-3,0],tint,k)
		"camp":
			_line_art(p,[-7,5,0,-6,7,5,-7,5],tint,k)
			_line_art(p,[-3,5,0,0,3,5],tint,k)
		"redheart":
			_line_art(p,[-6,0,-4,-5,1,-6,6,-6,6,-2,4,3,-2,5,-6,0],tint,k)
			_line_art(p,[-7,7,3,-3],tint,k)
		"whisper":
			_line_art(p,[-8,0,-4,-4,4,-4,8,0],tint,k)
			for y in [2,6]:
				_line_art(p,[-7,y,-4,y-1,0,y,4,y-1,7,y],tint,k)
		"bluff":
			_line_art(p,[-8,5,-1,-6,7,-6,4,-3,4,5,-8,5],tint,k)
			_line_art(p,[-3,5,0,0,4,0],tint,k)
		"drowned":
			draw_arc(p,5.*k,PI,TAU,16,tint,1.55*k,true)
			_line_art(p,[-5,0,-5,4,-7,4,7,4,5,4,5,0],tint,k)
			_line_art(p,[-7,7,0,6,7,7],tint,k)

func _map_names(badges:PackedVector2Array,icon:Vector2) -> void:
	_labels.clear()
	var forbidden:Array[Rect2]=[Rect2(icon-Vector2(17,17),Vector2(34,34))]
	for centre in badges:
		forbidden.append(Rect2(centre-Vector2(15,15),Vector2(30,30)))
	var bounds:=Rect2(MAP_POS,MAP_SIZE).grow(-5.)
	for i in points.size():
		var title:=str(points[i].name)
		var extent:=_serif.get_string_size(title,HORIZONTAL_ALIGNMENT_LEFT,-1,13).x
		var label:=Rect2()
		var w:=extent+8.
		var options:=[Vector2(-w*.5,16),Vector2(-w*.5,-35),Vector2(17,-10),Vector2(-w-17,-10)]
		if points[i].id in ["observatory","redheart","bluff","terraces"]:
			options=[Vector2(-w*.5,-35),Vector2(-w*.5,16),Vector2(-w-17,-10),Vector2(17,-10)]
		for offset:Vector2 in options:
			var q:Vector2=badges[i]+offset
			q.x=clampf(q.x,bounds.position.x,bounds.end.x-w)
			var box:=Rect2(q.round(),Vector2(w,19.))
			if not bounds.encloses(box):continue
			var ok:=true
			for earlier in forbidden:
				if box.intersects(earlier):
					ok=false
					break
			if ok:
				label=box
				break
		_labels.append(label)
		if label.size==Vector2.ZERO:continue
		forbidden.append(label.grow(1.))
		var at:=label.position+Vector2(4.,14.)
		var hot:=i==_hover or str(points[i].id)==selection
		draw_string_outline(_serif,at+Vector2.DOWN,title,HORIZONTAL_ALIGNMENT_LEFT,-1,13,5,Color(INK,.47))
		draw_string_outline(_serif,at,title,HORIZONTAL_ALIGNMENT_LEFT,-1,13,3,Color(INK,.91))
		draw_string(_serif,at,title,HORIZONTAL_ALIGNMENT_LEFT,-1,13,GOLD if hot else PAPER)

func _compass(p:Vector2) -> void:
	draw_circle(p,19.,Color(INK,.63),true,-1,true)
	draw_arc(p,16.,0.,TAU,48,Color(GOLD,.87),1.,true)
	for i in 8:
		var d:=Vector2.UP.rotated(i*TAU/8.)
		var n:=d.orthogonal()
		var reach:=22. if i==0 else (15. if i%2==0 else 9.)
		draw_colored_polygon(PackedVector2Array([p+n*3.,p+d*reach,p-n*3.,p]),GOLD if i==0 else Color(PAPER,.76))
	draw_circle(p,2.4,GOLD,true,-1,true)

func _cascades() -> void:
	# Small survey marks for the six spring mouths and both plunge pools.
	# They stay below the interactive layers and never claim pointer hits.
	var mouths:=[Vector2(-132,30),Vector2(-230,-327),Vector2(-321,-467),
		Vector2(1450,107),Vector2(-160,387),Vector2(-48,-187)]
	for fall:Vector4 in terrain.FALLS:
		mouths.append(Vector2(fall.x,fall.y+12.))
	for i in mouths.size():
		var site:Vector2=mouths[i]
		var at:=_on_map(Vector3(site.x,0.,site.y))
		var k:=1. if i<6 else 1.38
		for offset in [-2,0,2]:
			var top:=at+Vector2(offset-1,-6+abs(offset))*k
			var end:=at+Vector2(offset,0)*k
			draw_line(top,end,Color(INK,.64),2.6*k,true)
			draw_line(top,end,Color("#82f6f7"),1.15*k,true)
		draw_arc(at,3.8*k,.06,3.07,12,Color("#e6ffff"),1.25*k,true)

func _draw() -> void:
	if not visible or survey==null:
		return
	draw_rect(Rect2(Vector2.ZERO,size),Color(.012,.031,.065,.75))
	var ratio:=_ratio()
	draw_set_transform((size-PANEL*ratio)*.5,0.,Vector2.ONE*ratio)
	draw_rect(Rect2(Vector2(0,8),PANEL),Color(INK,.56))
	draw_rect(Rect2(Vector2.ZERO,PANEL),INK)
	draw_rect(Rect2(796,1,367,570),Color("#102636"))
	draw_rect(Rect2(Vector2.ZERO,PANEL),BORDER,false,1)
	draw_rect(Rect2(Vector2(5.,5.),PANEL-Vector2(10.,10.)),Color(BORDER,.37),false,1)
	var paper:=Rect2(MAP_POS,MAP_SIZE)
	draw_texture_rect(survey,paper,false)
	for i in range(1,7):
		var x:=MAP_POS.x+float(i)*MAP_SIZE.x/7.
		draw_line(Vector2(x,26),Vector2(x,466),Color(1,1,1,.069))
	for j in range(1,4):
		var y:=MAP_POS.y+float(j)*MAP_SIZE.y/4.
		draw_line(Vector2(26,y),Vector2(782,y),Color(1,1,1,.069))
	draw_rect(paper,GOLD,false,1)
	draw_rect(paper.grow(4.),Color(BORDER,.62),false,1)
	_cascades()
	var compass:=Vector2(59,434)
	if _on_map(player.global_position).distance_to(compass)>49.:
		_compass(compass)
		draw_string_outline(ThemeDB.fallback_font,compass+Vector2(-5,-27),"С",HORIZONTAL_ALIGNMENT_LEFT,-1,12,3,INK)
		_text(compass+Vector2(-5,-27),"С",12,PAPER)
	_winds()
	var data:Dictionary=player.call("get_status")
	var touring:=bool(data.get("tour",false))
	if touring or _hover==-2:
		_route_ink(touring)
	_text(Vector2(818,40),"АТЛАС    ·    ПАУЗА",12,GOLD)
	draw_line(Vector2(962,36),Vector2(1137,36),Color(BORDER,.65),1.)
	draw_string(_serif,Vector2(816,79),"Плато Семи Ветров",HORIZONTAL_ALIGNMENT_LEFT,-1,28,PAPER)
	_text(Vector2(818,111),"Открыто   %d из %d"%[seen.size(),points.size()],14,SOFT)
	for i in points.size():
		var x:=963.+i*19.7
		draw_line(Vector2(x,106),Vector2(x+15.2,106),GOLD if i<seen.size() else Color("#385566"),3.)
	draw_line(Vector2(816,125),Vector2(1137,125),Color(SOFT,.21))
	var pos:=player.global_position
	var icon:=_on_map(pos)
	var angle:float=-float(data.get("heading",0.0))
	var badges:=_badge_positions(icon)
	# Keep the selected route behind names and crest symbols.
	for loc:Dictionary in points:
		if selection==loc.id:
			var end:=_on_map(loc.position)
			if end.distance_to(icon)>14.:
				draw_dashed_line(icon,end,Color(INK,.84),4.,6.)
				draw_dashed_line(icon,end,GOLD,2.,6.)
			break
	if not touring and _hover!=-2:
		_map_names(badges,icon)
	else:
		_labels.clear()
	for i in points.size():
		var loc:Dictionary=points[i]
		var mark:=_on_map(loc.position)
		var pin:=badges[i]
		var picked:bool=selection==loc.id
		var hot:=picked or i==_hover
		var paint:=GOLD if hot else (MARK if seen.has(loc.id) else PAPER)
		if not pin.is_equal_approx(mark):
			draw_line(pin,mark,paint,1.7)
		draw_circle(mark,3.,paint)
		draw_circle(pin+Vector2(0.,2.),14.,Color(INK,.59),true,-1,true)
		draw_circle(pin,13.,GOLD if hot else INK,true,-1,true)
		draw_arc(pin,12.4,0.,TAU,36,PAPER if hot else GOLD,1.5,true)
		_symbol(str(loc.id),pin,INK if hot else GOLD)
		if seen.has(loc.id):
			draw_circle(pin+Vector2(10,-10),4.,INK,true,-1,true)
			draw_circle(pin+Vector2(10,-10),2.6,MARK,true,-1,true)
		var y:=153+i*34
		if picked or i==_hover:
			draw_rect(Rect2(804,y-22,330,32),Color("#2a403f") if picked else Color("#1b3437"))
			draw_rect(Rect2(804,y-22,2,32),paint)
		_text(Vector2(818,y),str(i+1),13,SOFT)
		_symbol(str(loc.id),Vector2(846,y-5),MARK if seen.has(loc.id) else GOLD,.94)
		_text(Vector2(866,y),str(loc.name),16,paint)
		var at:Vector3=loc.position
		var dist:=Vector2(at.x-pos.x,at.z-pos.z).length()
		draw_string(ThemeDB.fallback_font,Vector2(1064,y),"%d м"%roundi(dist),HORIZONTAL_ALIGNMENT_RIGHT,72,14,SOFT)
	var arrow:=PackedVector2Array()
	for v:Vector2 in [Vector2(0,-10),Vector2(3,-4),Vector2(12,2),Vector2(4,2),Vector2(1,1),Vector2(3,10),Vector2(-3,10),Vector2(-1,1),Vector2(-4,2),Vector2(-12,2),Vector2(-3,-4)]:
		arrow.append(icon+v.rotated(angle))
	draw_circle(icon,15,INK,true,-1,true)
	draw_arc(icon,14.,0.,TAU,36,Color("#ff854b"),1.8,true)
	draw_colored_polygon(arrow,Color("#ff925c"))
	_text(Vector2(813,463),"Крестовина   ·   A  выбрать   ·   X  сброс" if pad else "ЛКМ / 1–9   цель      ПКМ / 0   сброс",14,SOFT)
	var cue:="P     Свободный полёт" if touring else "P     Автополёт   ·   6,5 км"
	if pad:
		cue="Y     Свободный полёт" if touring else "Y     Автополёт   ·   6,5 км"
	if data.mode=="landing":
		cue="Автополёт после посадки"
	draw_rect(TOUR_BUTTON,GOLD if _hover==-2 else Color("#244458"))
	draw_rect(TOUR_BUTTON,GOLD if touring else BORDER,false,1.)
	_text(Vector2(819,503),cue,16,INK if _hover==-2 else GOLD)
	_text(Vector2(813,548),"B / Start   вернуться в игру" if pad else "Tab   вернуться в игру",15,GOLD)
	draw_colored_polygon(PackedVector2Array([Vector2(35,483),Vector2(41,498),Vector2(35,495),Vector2(29,498)]),Color("#ffb459"))
	_text(Vector2(49,496),"Твой курс",14,PAPER)
	if wind_mode<2:
		draw_arc(Vector2(203,491),7.,0.,TAU,24,FLOATING,1.5,true)
		_text(Vector2(218,496),"Подъём",14,PAPER)
		draw_line(Vector2(314,491),Vector2(343,491),FLOATING,1.8,true)
		_text(Vector2(354,496),"Попутный ветер",14,PAPER)
	else:
		_text(Vector2(188,496),"Ветер отключён   ·   F3 в игре",14,SOFT)
	# Keep both corners clear, including the western return approaches.
	draw_colored_polygon(PackedVector2Array([Vector2(552,481),Vector2(558,499),Vector2(552,495),Vector2(546,499)]),SOFT)
	_text(Vector2(565,496),"Север",14,PAPER)
	var scale_end:=657.+100.*PPM
	draw_line(Vector2(657,491),Vector2(scale_end,491),PAPER,2)
	draw_line(Vector2(657,487),Vector2(657,495),PAPER,1)
	draw_line(Vector2(scale_end,487),Vector2(scale_end,495),PAPER,1)
	_text(Vector2(699,496),"100 м",14,PAPER)
	draw_line(Vector2(26.,515.),Vector2(782.,515.),Color(SOFT,.26))
	var id:=str(points[_hover].id) if _hover>=0 else selection
	var hint:=str(GUIDE.get(id,"Выбери место крестовиной, затем нажми A." if pad else "Выбери место на карте или в списке, чтобы задать курс."))
	if _hover==-2 or (touring and _hover<0 and id.is_empty()):
		hint="Золотая линия   /   "+str(data.chapter) if touring else ("Круг через девять мест. Нажми Y или поверни, чтобы лететь самостоятельно." if pad else "Круг через девять мест. Нажми P или поверни, чтобы лететь самостоятельно.")
	_text(Vector2(27,547),hint,14,GOLD if _hover==-2 else SOFT)
