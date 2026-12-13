extends SceneTree
## Native R3 occlusion bake for the final terrain and tree transforms.
## godot --headless --path . --script res://assets/terrain/source/bake_contact.gd
const W:=1760
const H:=1024
const STEP:=1.375
var _shade:=PackedByteArray()

func _initialize() -> void:
	_bake.call_deferred()

func _stamp(p:Vector3,radius:float,weight:float) -> void:
	var cx:=(p.x+704.)/STEP-.5
	var cz:=(p.z+704.)/STEP-.5
	var r:=radius/STEP
	for j in range(maxi(0,ceili(cz-r)),mini(H,floori(cz+r)+1)):
		for i in range(maxi(0,ceili(cx-r)),mini(W,floori(cx+r)+1)):
			var d2:=((i-cx)*(i-cx)+(j-cz)*(j-cz))/(r*r)
			if d2<1.:
				var falloff:=(1.-d2)*(1.-d2)
				var k:=i+j*W
				_shade[k]=roundi(_shade[k]*(1.-weight*falloff))

func _bake() -> void:
	var world:=preload("res://world.tscn").instantiate()
	root.add_child(world)
	var heights:PackedFloat32Array=world.get_node("Terrain").get("_atlas")
	var bytes:=PackedByteArray()
	bytes.resize(881*513)
	for j in 513:
		for i in 881:
			var k:=i+j*881
			var h:=heights[k*4]
			var occlusion:=0.
			for r in [2,6,16]:
				var dx:=heights[4*(maxi(0,i-r)+j*881)]+heights[4*(mini(i+r,880)+j*881)]-h*2.
				var dz:=heights[4*(i+maxi(0,j-r)*881)]+heights[4*(i+mini(j+r,512)*881)]-h*2.
				occlusion+=clampf((maxf(.0,dx)+maxf(.0,dz))/(r*2.75),0.,1.5)
			bytes[k]=roundi(255.*exp(-.19*occlusion))
	var field:=Image.create_from_data(881,513,false,Image.FORMAT_R8,bytes)
	field.resize(W,H,Image.INTERPOLATE_BILINEAR)
	_shade=field.get_data()
	var trees:=0
	for batch in world.find_children("*","MultiMeshInstance3D",true,false):
		var id:=str(batch.name).get_slice("_",0)
		var plant:=id in ["Fir","Beech","Silver","Juniper","Umbrella"]
		if not plant and id not in ["Shale","Basalt","Windfall","Heath","Rift"]:
			continue
		if not batch.multimesh.has_meta("qa_transform"):
			continue
		for pose:Transform3D in batch.multimesh.get_meta("qa_transform"):
			var p:=pose.origin
			var scale_x:=pose.basis.x.length()
			if plant:
				trees+=1
				_stamp(p,6.6*minf(1.34,scale_x),.492)
				_stamp(p,2.45*minf(1.57,scale_x),.78)
			else:
				_stamp(p,2.26*scale_x,.62)
	print("CONTACT trees=",trees)
	var image:=Image.create_from_data(W,H,false,Image.FORMAT_R8,_shade)
	world.free()
	quit(ResourceSaver.save(image,"res://assets/terrain/contact.res",ResourceSaver.FLAG_COMPRESS))
