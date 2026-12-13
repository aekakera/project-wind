extends Node3D
## Single peregrine. Geometry and lighting are independent of flight and sound.
const PORTRAIT:=preload("res://portrait.gd")
const ATLAS:=preload("res://chart.gd")
const INSTRUMENTS:=preload("res://instruments.gd")
const WEATHER:=preload("res://weather.gd")
const SKY_SHADER:=preload("res://shaders/sky.gdshader")
const RAIN_SHADER:=preload("res://shaders/rain.gdshader")
const BLEND_SECONDS:=2.35
# A full arc of the sky fits a continuous lap from the starting ledge.
# [time until the next cue, blend-in]. This is opt-in: F2 remains manual.
const SKY_ORDER:=[0,3,2,4,1] # day · storm · sunset · moon · dawn
const SKY_CUES:=[Vector2(63.,17.),Vector2(37.,19.),Vector2(49.,22.),Vector2(41.,20.),Vector2(33.,21.)]
const FEATHER_LAYER:=1<<18
const RADIUS:={"lookout":32.,"terraces":44.,"grove":54.,"observatory":38.,"camp":27.,
	"redheart":46.,"whisper":39.,"bluff":39.,"drowned":46.}
const WIND_NAMES:=["Ленты и воздушные потоки","Потоки действуют без лент","Ветер выключен"]
var terrain:Node3D
var player:CharacterBody3D
var flight_pose:Node3D
var sites:Node3D
var forest:Node3D
var riverbank:Node3D
var sward:Node3D
var lightscape:Node3D
var soundscape:Node3D
var wind_mode:=0
var high_quality:=true
var quality_level:=2
const QUALITY_NAMES:=["Экономный","Сбалансированный","Высокий"]
var _volume:=preload("res://sky_volume.gd").new()
var _wind:Node3D
var muted:=false
var gain:=.8
var env:Environment
var atmosphere:ShaderMaterial
var sun:DirectionalLight3D
var fill:DirectionalLight3D
var coat:Array[StandardMaterial3D]=[]
var rain:MultiMeshInstance3D
var weather_index:=0
var conditions:Dictionary=WEATHER.PRESETS[0]
var _from_weather:Dictionary
var _blend:=1.
var _transition:=BLEND_SECONDS
var cycling:=false
var _next_sky:=0.
var _flash:=0.
var _relief:=preload("res://relief.gd").new()
var photo:CanvasLayer
var chart:Control
var hud:Control
var locations:Array
var waypoint:=""
var _last_hint:=""
var show_ui:=true
var layer:CanvasLayer
var discovered:Dictionary={}
var started_at:=0

func _ready() -> void:
	started_at = Time.get_ticks_msec()
	_setup_weather()
	terrain = _spawn_script("res://terrain.gd","Terrain")
	if terrain == null:
		push_error("Missing terrain.gd")
		return
	sites = _spawn_script("res://landmarks.gd","Landmarks")
	if sites==null or not sites.has_method("landmarks"):
		push_error("Missing landmarks.gd")
		return
	locations=sites.call("landmarks")
	riverbank=_spawn_script("res://riverbank.gd","Riverbank")
	_relief.start(terrain)
	forest=_spawn_script("res://forest.gd","Forest")
	sward=_spawn_script("res://sward.gd","Silvergrass")
	_spawn_script("res://ravines.gd","Ravines")
	_spawn_script("res://roosts.gd","Roosts")
	lightscape=_spawn_script("res://lightscape.gd","Lightscape")
	if forest==null or lightscape==null:
		push_error("Missing forest or atmospheric layers")
		return
	var start_position: Vector3=locations[0].position+Vector3.UP*0.02
	player = _spawn_script("res://controller.gd","Player",start_position) as CharacterBody3D
	if player == null:
		push_error("Missing controller.gd")
		return
	# Terrain interactions follow the interpolated visual pose, not the next
	# physics tick. One tick of lead is a whole wingspan during a steep dive.
	flight_pose=player.get_node("Visuals")
	_wind=player.get_node("Wind")
	_volume.build(player.call("get_camera"),atmosphere)
	_spawn_script("res://slipstream.gd","Slipstream")
	_spawn_script("res://homeward.gd","Homeward")
	process_priority=10
	_sync_flight_pose()
	_plumage()
	_setup_rain()
	_setup_paint()
	_setup_hud()
	soundscape=_spawn_script("res://soundscape.gd","Soundscape")
	if soundscape==null:
		push_error("Missing soundscape.gd")
		return
	if soundscape.has_signal("storm_flash"):
		soundscape.connect("storm_flash",_storm_light)
	var options:=OS.get_cmdline_user_args()
	for i in WEATHER.PRESETS.size():
		if ("--"+str(WEATHER.PRESETS[i].key)) in options:
			weather_index=i
	conditions=WEATHER.PRESETS[weather_index]
	select_quality(0 if "--eco" in options else (1 if "--balanced" in options else 2))
	set_wind_mode(0 if "--ribbons" in options else 1)
	soundscape.call("set_volume",gain)
	set_muted("--mute" in options)
	if "--tour" in options:
		player.call("set_tour",true)
	elif "--cinema" in options:
		player.call("set_cinema",true)
	if "--cycle" in options:
		set_cycle(true)
	if "--clean" in options:
		show_ui=false
		layer.hide()
	_apply_weather()
	print("WORLD_READY modules=",get_child_count()," ms=",Time.get_ticks_msec()-started_at)

func _spawn_script(path: String, node_name: String, pos: Vector3 = Vector3.ZERO) -> Node3D:
	if not ResourceLoader.exists(path):
		return null
	var script: GDScript = load(path) as GDScript
	if script == null or not script.can_instantiate():
		return null
	var obj := script.new() as Node3D
	if obj == null:
		return null
	obj.name = node_name
	obj.position = pos
	add_child(obj)
	return obj

func _setup_weather() -> void:
	var node := WorldEnvironment.new()
	node.name = "SkyAndMist"
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = Sky.new()
	env.sky.process_mode = Sky.PROCESS_MODE_REALTIME
	env.sky.radiance_size = Sky.RADIANCE_SIZE_256
	atmosphere = ShaderMaterial.new()
	atmosphere.shader = SKY_SHADER
	env.sky.sky_material = atmosphere
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.fog_enabled = true
	env.fog_aerial_perspective = 0.0
	env.fog_sky_affect = 0.0
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_white = 1.72
	# Restrict halo to high luminance; the five local emissive materials
	# keep their own soft edge on the Compatibility path, even without bloom.
	env.glow_blend_mode=Environment.GLOW_BLEND_MODE_SCREEN
	env.glow_hdr_threshold=.926
	env.glow_hdr_scale=.30
	env.glow_bloom=.006
	env.adjustment_enabled=true
	env.adjustment_brightness=1.0
	env.adjustment_contrast=1.025
	env.adjustment_saturation=1.025
	node.environment = env
	add_child(node)
	sun = DirectionalLight3D.new()
	sun.name = "RakingLight"
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_max_distance = 530
	sun.directional_shadow_split_1=.033
	sun.directional_shadow_split_2=.17
	sun.directional_shadow_split_3=.428
	sun.directional_shadow_fade_start=.87
	sun.shadow_blur=1.14
	sun.shadow_bias=.046
	sun.shadow_normal_bias=.93
	add_child(sun)
	# A sky bounce limited to plumage. No duplicate shadows on the ground.
	fill=DirectionalLight3D.new()
	fill.name="SkyBounce"
	fill.light_cull_mask=FEATHER_LAYER
	fill.light_specular=.13
	fill.shadow_enabled=false
	fill.sky_mode=DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	add_child(fill)

func _plumage() -> void:
	# Keep the torso's markings, the original eye glints and all native
	# skin weights. Apply the same painted finish to each paired tract.
	var atlas:=preload("res://assets/player/plume_atlas.png")
	var transmission:=preload("res://assets/player/plume_transmission.png")
	var gouache:=preload("res://assets/player/gouache.gdshader")
	var cache:Dictionary={}
	for node:Node in player.find_children("*","MeshInstance3D",true,false):
		var mi:=node as MeshInstance3D
		if mi.mesh==null or mi.skin==null:
			continue
		mi.layers|=FEATHER_LAYER
		var tract:=str(mi.name).get_slice(" |",0)
		for i in mi.mesh.get_surface_count():
			var base:=mi.get_active_material(i) as StandardMaterial3D
			if base==null or not (base.resource_name.begins_with("Mantle") or base.resource_name.begins_with("Charcoal") or base.resource_name.begins_with("Slate")):
				continue
			var mapped:=base.resource_name.begins_with("Mantle")
			var group:="body"
			if mapped and tract in ["02","04","04b","11","14"]:
				group="coverts"
			elif mapped and tract in ["03","03b","06"]:
				group="flight"
			elif mapped and tract=="05":
				group="underwing"
			elif tract=="02" and base.resource_name.begins_with("Charcoal"):
				group="lining"
			var key:=str(base.get_instance_id())+group
			if not cache.has(key):
				var m:=base.duplicate(false) as StandardMaterial3D
				m.rim_enabled=true
				m.rim=.105
				m.rim_tint=.63
				m.metallic_specular=.18
				m.roughness=maxf(m.roughness,.81)
				if mapped and m.normal_enabled:
					m.normal_scale=.46
				if mapped and group!="body":
					m.albedo_texture=atlas
				match group:
					"coverts":
						m.albedo_color*=Color(.772,.916,1.,1.)
						m.rim=.16
					"flight":
						# Only thin, exposed vane tips pass warm light. This is
						# a directional lighting response, never self-emission.
						m.backlight=Color.BLACK
						m.backlight_texture=transmission
						m.backlight_enabled=true
						m.roughness=.81
						m.rim=.145
					"underwing":
						m.rim=.137
					"lining":
						m.albedo_color=Color8(38,48,77)
				var brush:=ShaderMaterial.new()
				brush.shader=gouache
				if mapped:
					brush.set_shader_parameter("skin_map",m.albedo_texture)
				brush.set_shader_parameter("mapped",mapped)
				brush.set_shader_parameter("vane",group=="flight" or group=="underwing")
				brush.set_shader_parameter("covert",group=="coverts")
				brush.set_shader_parameter("hood",not mapped and group=="body")
				brush.set_shader_parameter("lining",group=="lining")
				m.next_pass=brush
				if mapped and group!="body":
					player.call("bind_feather_material",m,1.0 if group=="flight" else .64)
				cache[key]=m
				coat.append(m)
			mi.set_surface_override_material(i,cache[key])

func _setup_rain() -> void:
	var material:=ShaderMaterial.new()
	material.shader=RAIN_SHADER
	var quad:=QuadMesh.new()
	quad.size=Vector2.ONE
	quad.material=material
	var drops:=MultiMesh.new()
	drops.transform_format=MultiMesh.TRANSFORM_3D
	drops.use_custom_data=true
	drops.mesh=quad
	drops.instance_count=1400
	var rng:=RandomNumberGenerator.new()
	rng.seed=12043
	for i in drops.instance_count:
		drops.set_instance_transform(i,Transform3D.IDENTITY)
		drops.set_instance_custom_data(i,Color(rng.randf(),rng.randf(),rng.randf(),rng.randf()))
	rain=MultiMeshInstance3D.new()
	rain.name="WindborneRain"
	rain.multimesh=drops
	rain.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rain.custom_aabb=AABB(Vector3.ONE*(-23.0),Vector3.ONE*46.0)
	var camera:=player.call("get_camera") as Camera3D
	camera.add_child(rain)

func set_quality(high:bool) -> void:
	select_quality(2 if high else 0)

func select_quality(level:int) -> void:
	quality_level=clampi(level,0,2)
	var high:=quality_level>0
	high_quality=high
	_volume.quality(quality_level)
	sward.call("set_quality",quality_level)
	env.glow_enabled=quality_level==2
	get_viewport().msaa_3d=[Viewport.MSAA_DISABLED,Viewport.MSAA_2X,Viewport.MSAA_4X][quality_level]
	get_viewport().scaling_3d_scale=[.75,.9,1.][quality_level]
	get_viewport().mesh_lod_threshold=[2.5,1.5,1.][quality_level]
	sun.directional_shadow_mode=DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS if high else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_blend_splits=high
	sun.directional_shadow_split_1=.033 if high else .26
	sun.directional_shadow_max_distance=[170.,330.,550.][quality_level]
	RenderingServer.directional_shadow_atlas_set_size([2048,3072,4096][quality_level],true)
	fill.visible=high
	for feather in coat:
		feather.rim_enabled=high
		if feather.backlight_texture!=null:
			feather.backlight_enabled=high
		feather.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC if high else BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	sun.shadow_blur=2.1 if high else 1.1
	rain.multimesh.visible_instance_count=[480,900,-1][quality_level]
	RenderingServer.global_shader_parameter_set("world_quality",[0.,.68,1.][quality_level])
	for obj in [terrain,forest,lightscape,riverbank]:
		if obj.has_method("set_quality"):
			obj.call("set_quality",high)

func set_wind_mode(index:int) -> void:
	wind_mode=posmod(index,3)
	player.call("set_wind_enabled",wind_mode!=2)
	player.call("set_wind_visible",wind_mode==0)
	chart.set("wind_mode",wind_mode)


func set_muted(value:bool) -> void:
	muted=value
	if soundscape!=null:
		soundscape.call("set_muted",value)

func set_cycle(enabled:bool) -> void:
	cycling=enabled
	if enabled:
		var cue:Vector2=SKY_CUES[SKY_ORDER.find(weather_index)]
		# Resume mid-blend without shortening the settled shot.
		_next_sky=cue.x-cue.y+(1.-_blend)*_transition
	else:
		# Stop scheduling weather without accelerating the current blend.
		_next_sky=0.

func _sky_clock(dt:float) -> void:
	_next_sky-=dt
	if _next_sky<=0.:
		var step:=(SKY_ORDER.find(weather_index)+1)%SKY_ORDER.size()
		var cue:Vector2=SKY_CUES[step]
		_next_sky+=cue.x
		choose_weather(SKY_ORDER[step],cue.y)

func choose_weather(index:int,seconds:float=BLEND_SECONDS) -> void:
	# Restart at the current colour, not at the last target, on repeated F2.
	_from_weather=conditions
	weather_index=posmod(index,WEATHER.PRESETS.size())
	_transition=maxf(seconds,.02)
	_blend=0.0

func _apply_weather() -> void:
	var c:=conditions
	var ray:=Vector3(c.ray).normalized()
	sun.look_at_from_position(Vector3.ZERO,-ray,Vector3.UP)
	sun.light_color=c.sun
	sun.light_energy=c.sun_power
	fill.look_at_from_position(Vector3.ZERO,Vector3(ray.x,-.52,ray.z).normalized(),Vector3.UP)
	fill.light_color=Color("#b2daed").lerp(Color("#b3bdec"),c.dusk).lerp(Color("#8bb8f9"),c.night)
	fill.light_energy=.226+.137*c.dusk+.112*c.storm+.132*c.night
	env.fog_light_color=c.fog
	env.fog_light_energy=c.fog_power
	env.fog_density=c.density
	env.fog_height=c.fog_height
	env.fog_height_density=c.height_density
	env.fog_sky_affect=0.
	env.glow_intensity=c.bloom
	env.ambient_light_color=c.ambient
	env.ambient_light_energy=c.ambient_power
	env.tonemap_exposure=1.035+.082*c.night+.018*c.dusk
	env.adjustment_saturation=.996-.06*c.night+.015*c.dusk-.044*c.storm
	rain.visible=c.storm>.008
	RenderingServer.global_shader_parameter_set("world_sun_dir",ray)
	lightscape.call("set_weather",c)
	player.call("set_weather",c)
	soundscape.call("set_weather",c)
	atmosphere.set_shader_parameter("sun_ray",ray)
	for key in ["horizon","zenith","cloud_dark","cloud_lit","glow","cover","storm","night","dusk"]:
		atmosphere.set_shader_parameter(key,c[key])
	if sites.has_method("set_storm"):
		sites.call("set_storm",c.storm+.83*c.night+.42*c.dusk)
	for key in ["storm","night","dusk"]:
		RenderingServer.global_shader_parameter_set("world_"+key,c[key])

func _storm_light() -> void:
	# One diffuse glimmer inside a cloud, never a full-frame white flash.
	if float(conditions.storm)>.55:
		_flash=.88

func _exit_tree() -> void:
	_volume.dispose()
	_relief.finish()
	for key in ["world_storm","world_night","world_dusk","world_underwater"]:
		RenderingServer.global_shader_parameter_set(key,0.0)
	RenderingServer.global_shader_parameter_set("world_quality",1.0)
	RenderingServer.global_shader_parameter_set("world_sun_dir",Vector3(-.56,.64,-.52))
	RenderingServer.global_shader_parameter_set("world_bird_pos",Vector3(0.,-100.,0.))
	RenderingServer.global_shader_parameter_set("world_bird_dir",Vector3.ZERO)

func _sync_flight_pose() -> void:
	var focus:=flight_pose.to_global(Vector3(0.,.111,0.))
	var course:=Vector3(player.velocity.x,0.,player.velocity.z)
	var direction:=course.normalized() if course.length_squared()>36. else Vector3.ZERO
	RenderingServer.global_shader_parameter_set("world_bird_pos",focus)
	RenderingServer.global_shader_parameter_set("world_bird_dir",direction)
	if terrain.has_method("track_ripples"):
		terrain.call("track_ripples",focus,player.velocity,get_process_delta_time())

func _input(event:InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo or hud==null:
		return
	var key:int=event.physical_keycode if event.physical_keycode else event.keycode
	_utility(key)

func _utility(key:int) -> void:
	match key:
		KEY_F1:
			show_ui=not show_ui
			layer.visible=show_ui
		KEY_T:
			set_cycle(not cycling)
			_notice(("Цикл неба включён   ·   ← остановить" if hud.pad else "Время идёт   ·   T остановить цикл") if cycling else "Цикл неба выключен",2.1)
		KEY_F2:
			set_cycle(false)
			choose_weather(weather_index+1)
			_notice(WEATHER.PRESETS[weather_index].name,2.1)
		KEY_F3:
			set_wind_mode(wind_mode+1)
			_notice(WIND_NAMES[wind_mode],2.65)
		KEY_F4:
			select_quality((quality_level+1)%3)
			_notice("Графика  ·  "+QUALITY_NAMES[quality_level],2.4)
		KEY_H:
			if not show_ui:
				layer.show()
				show_ui=true
				hud.set("show_help",true)
			else:
				hud.set("show_help",not bool(hud.get("show_help")))
		KEY_V:
			set_muted(not muted)
			_notice("Звук выключен" if muted else "Звук включён",1.85)
		KEY_MINUS,KEY_EQUAL,KEY_PLUS,KEY_KP_ADD,KEY_KP_SUBTRACT:
			var step:=(-.1 if key in [KEY_MINUS,KEY_KP_SUBTRACT] else .1)
			gain=clampf(snappedf(gain+step,.1),0.,1.)
			soundscape.call("set_volume",gain)
			if muted and gain>0.:
				set_muted(false)
			_notice("Звук  ·  %d %%"%roundi(100.*gain),1.85)

func _setup_paint() -> void:
	var canvas:=CanvasLayer.new()
	canvas.layer=-1
	canvas.name="Gouache"
	add_child(canvas)
	var paper:=ColorRect.new()
	paper.mouse_filter=Control.MOUSE_FILTER_IGNORE
	paper.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var brush:=ShaderMaterial.new()
	brush.shader=preload("res://shaders/gouache.gdshader")
	paper.material=brush
	canvas.add_child(paper)

func _setup_hud() -> void:
	layer=CanvasLayer.new()
	layer.name="Instruments"
	add_child(layer)
	hud=INSTRUMENTS.new()
	layer.add_child(hud)
	var map_layer:=CanvasLayer.new()
	map_layer.name="Atlas"
	map_layer.layer=2
	add_child(map_layer)
	chart=ATLAS.new()
	map_layer.add_child(chart)
	var sheet:=_relief.finish()
	_relief.add_canopy(self)
	chart.call("setup",terrain,player,locations,discovered,sheet)
	chart.connect("waypoint_changed",func(id:String):waypoint=id)
	player.call("setup_pad",self,chart,hud)
	photo=PORTRAIT.new()
	photo.name="Portrait"
	add_child(photo)
	photo.call("setup",player,layer)

func _notice(title:String,duration:float) -> void:
	if hud!=null:
		hud.call("notice",title,duration)

func _process(delta:float) -> void:
	if cycling:
		_sky_clock(delta)
	if _blend<1.:
		_blend=minf(1.,_blend+delta/_transition)
		var dest:Dictionary=WEATHER.PRESETS[weather_index]
		conditions=dest if _blend==1. else WEATHER.blend(_from_weather,dest,smoothstep(0.,1.,_blend))
		_apply_weather()
	if _flash>0.:
		_flash=maxf(0.,_flash-delta)
		var pulse:float=sin(PI*_flash/.88)
		atmosphere.set_shader_parameter("lightning",pulse*pulse*float(conditions.storm))
	if player==null or hud==null:
		return
	var gust:Vector3=_wind.call("prevailing_wind",_wind.get("_seconds"),conditions.storm)
	RenderingServer.global_shader_parameter_set("world_gust",gust)
	_volume.advance(delta,gust)
	_sync_flight_pose()
	var status:Dictionary=player.call("get_status")
	_volume.focus(delta,status.mode=="perched",flight_pose.global_position+Vector3.UP*.13)
	if status.hint!=_last_hint:
		_last_hint=status.hint
		if not _last_hint.is_empty():
			_notice(_last_hint,2.4)
	var info:=_check_route(player.global_position)
	hud.call("update_flight",delta,status,info)

func _check_route(pp:Vector3) -> Dictionary:
	var q:=Vector2(pp.x,pp.z)
	var distance:=INF
	var nearest:Dictionary={}
	for landmark:Dictionary in locations:
		var pos:Vector3=landmark.position
		var gap:=Vector2(pos.x,pos.z).distance_to(q)
		var tag:=str(landmark.id)
		var low_enough:bool=pp.y-pos.y<113. and pp.y>pos.y-15.
		if tag=="drowned":
			low_enough=pp.y>=12. and pp.y<39.
		if gap<=float(RADIUS.get(tag,32.)) and low_enough and not discovered.has(tag):
			discovered[tag]=true
			if discovered.size()==locations.size():
				_notice(str(landmark.name)+"   ·   Все места открыты",4.7)
			elif tag!="lookout":
				_notice("Открыто  ·  "+str(landmark.name),3.7)
		if tag==waypoint:
			distance=gap
			nearest=landmark
	var info:={"distance":0.,"bearing":0.,"target":"","seen":discovered.size(),"count":locations.size(),
		"weather":str(WEATHER.PRESETS[weather_index].name),"cycling":cycling}
	if not nearest.is_empty():
		var diff:Vector3=nearest.position-pp
		info.target=str(nearest.name)
		info.bearing=atan2(diff.x,-diff.z)
		info.distance=distance
	return info
