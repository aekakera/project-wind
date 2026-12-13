extends RefCounted
## A shared, tileable density field for the high deck and the mist below it.
## Bake once. The Compatibility renderer then uses filtered 3D texture reads.
var _field := ImageTexture3D.new()
var _air := ShaderMaterial.new()
var _pass := MeshInstance3D.new()
var _portrait:MeshInstance3D
var _focus:ShaderMaterial
var _level:=2
var _iris:=0.
var _sky:ShaderMaterial
var _drift := Vector2.ZERO

func build(camera:Camera3D, sky:ShaderMaterial) -> void:
	_sky=sky
	if DisplayServer.get_name()=="headless":
		return
	var noise:=FastNoiseLite.new()
	noise.seed=7841
	noise.frequency=.066
	noise.noise_type=FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.fractal_octaves=5
	noise.fractal_gain=.53
	var layers:=noise.get_seamless_image_3d(80,80,80,false,.2)
	var err:=_field.create(layers[0].get_format(),80,80,80,false,layers)
	if err!=OK:
		push_warning("Cloud field unavailable; using cirrus only")
		return
	_air.shader=preload("res://shaders/valley_air.gdshader")
	_air.render_priority=93
	for m:ShaderMaterial in [_sky,_air]:
		m.set_shader_parameter("density_field",_field)
	var film:=QuadMesh.new()
	film.size=Vector2(2,2)
	film.material=_air
	_pass.name="SunlitAir"
	_pass.mesh=film
	_pass.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_pass.extra_cull_margin=16384.
	_pass.position.z=-.5
	camera.add_child(_pass)
	_portrait=MeshInstance3D.new()
	_portrait.mesh=film
	_portrait.name="PerchLens"
	_focus=ShaderMaterial.new()
	_focus.shader=preload("res://shaders/portrait_focus.gdshader")
	_focus.render_priority=-122
	_portrait.material_override=_focus
	_portrait.extra_cull_margin=16384.
	_portrait.position.z=-.5
	_portrait.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_portrait.hide()
	camera.add_child(_portrait)

func quality(level:int) -> void:
	_level=level
	if not _pass.is_inside_tree():
		return
	_pass.visible=level>0
	_air.set_shader_parameter("steps",14 if level==2 else 7)
	_sky.set_shader_parameter("steps",20 if level==2 else (11 if level==1 else 0))

func advance(dt:float, gust:Vector3) -> void:
	if not _pass.is_inside_tree():
		return
	_drift+=Vector2(gust.x,gust.z)*dt
	_sky.set_shader_parameter("drift_m",_drift)
	_air.set_shader_parameter("drift_m",_drift)
	RenderingServer.global_shader_parameter_set("wind_travel",_drift)

func focus(dt:float,roosting:bool,at:Vector3)->void:
	if not is_instance_valid(_portrait):return
	_iris=move_toward(_iris,1. if roosting and _level==2 else 0.,dt*1.7)
	_portrait.visible=_iris>.001
	if _portrait.visible:
		_focus.set_shader_parameter("strength",_iris)
		_focus.set_shader_parameter("focus_m",_portrait.get_parent().global_position.distance_to(at))

func dispose() -> void:
	if is_instance_valid(_pass) and not _pass.is_inside_tree():
		_pass.free()
