extends Node3D
## When an outward course closes on the rim, migratory birds arc back
## into the lee. Their path is built once on arrival, not camera-locked.
const SWIFT:=preload("res://assets/forest/swift_paths.gd")
var player:CharacterBody3D
var land:Node3D
var flight:=MultiMeshInstance3D.new()
var paint:=ShaderMaterial.new()
var elapsed:=0.
var lead:=Vector3.ZERO
var tangent:=Vector3.ZERO
var normal:=Vector3.ZERO
var sign_turn:=1.
var ready_to_cross:=true
var altitude:=0.
var route_count:=0
var _previous:=Vector3.INF

func _ready()->void:
	player=get_node("../Player")
	land=get_node("../Terrain")
	var shape:=SWIFT.new()
	var mesh:=shape._swift()
	shape.free()
	var birds:=MultiMesh.new()
	birds.transform_format=MultiMesh.TRANSFORM_3D
	birds.mesh=mesh
	birds.instance_count=13
	flight.multimesh=birds
	flight.name="ReturnFlight"
	paint.shader=preload("res://shaders/returning.gdshader")
	flight.material_override=paint
	flight.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	flight.hide()
	add_child(flight)

func _process(dt:float)->void:
	var p:=player.global_position
	var gap:float=player.call("_margin",p)
	# R, reloading the scene or entering a different sector releases the
	# formation. Never carry a flock across a discontinuity in the route.
	if p.distance_squared_to(_previous)>90.*90.:
		flight.hide()
		ready_to_cross=true
	_previous=p
	if gap>205. or (not flight.visible and gap>178.):ready_to_cross=true
	if ready_to_cross and gap<177. and player.velocity.length()>6.:
		var ahead:=Vector3(player.velocity.x,0.,player.velocity.z).normalized()
		var inward:=Vector3(maxf(0.,222.-(p.x-player.MIN_X))-maxf(0.,222.-(player.MAX_X-p.x)),0.,
			maxf(0.,222.-(p.z+player.LIMIT_Z))-maxf(0.,222.-(player.LIMIT_Z-p.z))).normalized()
		if ahead.dot(inward)<-.37:
			ready_to_cross=false
			route_count+=1
			normal=inward
			sign_turn=1. if ahead.cross(Vector3(506.,0.,0.)-p).y>=0. else -1.
			tangent=normal.cross(Vector3.UP)*sign_turn
			lead=p+ahead*78.-tangent*37.
			altitude=p.y+6.
			elapsed=0.
			flight.show()
	if not flight.visible:return
	elapsed+=dt
	if elapsed>15. or gap>308.:
		flight.hide()
		return
	paint.set_shader_parameter("clock",elapsed)
	var t:=elapsed*.157-.33
	var course:=(cos(t)*tangent+sin(t)*normal).normalized()
	var wing:=course.cross(Vector3.UP)
	var hub:=lead+(sin(t)*tangent+(1.-cos(t))*normal)*103.
	var safe:float=land.surface_at(hub.x,hub.z)+11.
	for delta:Vector3 in [wing*19.,-wing*19.,course*27.,-course*23.]:
		safe=maxf(safe,land.surface_at(hub.x+delta.x,hub.z+delta.z)+8.)
	altitude=lerpf(altitude,maxf(lead.y+5.,safe),1.-exp(-dt*2.7))
	hub.y=altitude+3.1*sin(t*3.)
	for i in flight.multimesh.instance_count:
		var offset:=float((i+1)/2)
		var side:=1. if i%2 else -1.
		var a:=t-.031*offset
		var forward:=(cos(a)*tangent+sin(a)*normal).normalized()
		var target:=hub+wing*(side*2.86*offset+sin(i+elapsed)*.54)-course*(offset*3.47+sin(i*7.7)*1.3)
		target.y=maxf(target.y+1.5*sin(elapsed*.92+i*.7),land.surface_at(target.x,target.z)+3.5)
		var pose:=Basis.looking_at(forward,Vector3.UP).rotated(forward,.29*sign_turn+.12*sin(a*8.+i))
		flight.multimesh.set_instance_transform(i,Transform3D(pose,target))
