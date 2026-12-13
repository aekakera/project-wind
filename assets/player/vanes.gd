extends RefCounted
## Add a tapered, faceted rachis to the dorsal side of each flight feather.
## Build once from the actual UV seams and skin. Each station copies all
## four native joint influences, including at the flexible carpal transition.

var _vertices := PackedVector3Array()
var _normals := PackedVector3Array()
var _colors := PackedColorArray()
var _bones := PackedInt32Array()
var _weights := PackedFloat32Array()
var _indices := PackedInt32Array()

func build(rig: Skeleton3D) -> void:
	var skin: Skin
	for node: MeshInstance3D in rig.find_children("*", "MeshInstance3D", true, false):
		var tract := str(node.name).get_slice(" |", 0)
		if tract not in ["03", "04", "06"]:
			continue
		if skin == null:
			skin = node.skin
		_tract(node, skin, tract)
	if _vertices.is_empty():
		return
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _vertices
	arrays[Mesh.ARRAY_NORMAL] = _normals
	arrays[Mesh.ARRAY_COLOR] = _colors
	arrays[Mesh.ARRAY_BONES] = _bones
	arrays[Mesh.ARRAY_WEIGHTS] = _weights
	arrays[Mesh.ARRAY_INDEX] = _indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var keratin := StandardMaterial3D.new()
	keratin.resource_name = "Rachis · satin"
	keratin.vertex_color_use_as_albedo = true
	keratin.cull_mode = BaseMaterial3D.CULL_DISABLED
	keratin.roughness = .62
	keratin.metallic_specular = .31
	mesh.surface_set_material(0, keratin)
	var shafts := MeshInstance3D.new()
	shafts.name = "15 | Rachides"
	shafts.mesh = mesh
	shafts.skin = skin
	shafts.skeleton = NodePath("..")
	shafts.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shafts.extra_cull_margin = .65
	rig.add_child(shafts)

func _tract(node: MeshInstance3D, skin: Skin, tract: String) -> void:
	var data := node.mesh.surface_get_arrays(0)
	var v: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
	var uv: PackedVector2Array = data[Mesh.ARRAY_TEX_UV]
	var indices: PackedInt32Array = data[Mesh.ARRAY_INDEX]
	var bones: PackedInt32Array = data[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = data[Mesh.ARRAY_WEIGHTS]
	if bones.size() != v.size() * 4 or uv.size() != v.size():
		return
	var remap := PackedInt32Array()
	for j in node.skin.get_bind_count():
		var joint := node.skin.get_bind_name(j)
		var dst := -1
		for k in skin.get_bind_count():
			if joint == skin.get_bind_name(k):
				dst = k
				break
		remap.append(dst)
	if remap.has(-1):
		return
	# Imported vertices can be reordered. Trace only the centre edges of
	# the eight UV columns. Exclude the mirrored barred undersides.
	var centre := PackedByteArray()
	centre.resize(v.size())
	var row := .75 if tract == "06" else .50
	for i in uv.size():
		var u := fposmod(uv[i].x * 8., 1.)
		if absf(u - .5) < .003 and uv[i].y > row and uv[i].y < row + .25:
			if tract != "06" or uv[i].x < .875:
				centre[i] = 1
	var links := {}
	for index in range(0, indices.size(), 3):
		for j in 3:
			var a := indices[index + j]
			var b := indices[index + (j + 1) % 3]
			if centre[a] and centre[b] and uv[b].y > uv[a].y:
				links[a] = b
	var stations := {}
	for a: int in links:
		var b: int = links[a]
		var axis := (v[b] - v[a]).normalized()
		var lateral := axis.cross(Vector3.UP).normalized()
		for i: int in [a, b]:
			if stations.has(i):
				continue
			stations[i] = _vertices.size()
			var t := clampf((uv[i].y - row) * 4., 0., 1.)
			var radius := (.00068 if tract == "04" else .00101) * (1. - .92 * t)
			var tint := Color(.16, .15, .137) if tract == "06" else Color(.103, .119, .151)
			tint *= lerpf(.84, .43, t)
			for lane: float in [-1., 0., 1.]:
				var crown := 1. - absf(lane)
				var p := v[i] + lateral * lane * radius
				_vertices.append(p + Vector3.UP * radius * (.14 + .48 * crown))
				_normals.append((Vector3.UP + lateral * lane * .66).normalized())
				_colors.append(tint * (.68 + .57 * crown))
				for k in range(i * 4, i * 4 + 4):
					_bones.append(remap[bones[k]])
					_weights.append(weights[k])
		var start: int = stations[a]
		var end: int = stations[b]
		for j in 2:
			var l := start + j
			var r := end + j
			_indices.append_array(PackedInt32Array([l, r, r+1, l, r+1, l+1]))
