extends SceneTree
## Run from the project directory with --headless --fixed-fps 60
## --script res://tests/branch.gd. Exercise real controls and the live skin.

var world
var bird
var roosts
var checks := 0
var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, label: String) -> void:
	checks += 1
	failures += int(not ok)
	print("PASS " if ok else "FAIL ", label)

func _input_key(key: int, down: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = key
	event.keycode = key
	event.pressed = down
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func _tap(key: int) -> void:
	_input_key(key, true)
	for i in 2:
		await process_frame
	_input_key(key, false)
	for i in 2:
		await process_frame

func _feet(marker: Node3D) -> Vector2:
	var gap := Vector2(INF, INF)
	var rig: Skeleton3D = bird._rig
	for node: MeshInstance3D in rig.find_children("*", "MeshInstance3D", true, false):
		if not str(node.name).begins_with("10 |"):
			continue
		var poses: Array[Transform3D] = []
		for i in node.skin.get_bind_count():
			var j := rig.find_bone(node.skin.get_bind_name(i))
			var pose := rig.get_bone_global_pose(j) * node.skin.get_bind_pose(i)
			poses.append(marker.global_transform.affine_inverse() * rig.global_transform * pose)
		for surface in node.mesh.get_surface_count():
			var a := node.mesh.surface_get_arrays(surface)
			var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
			var w: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]
			var b: PackedInt32Array = a[Mesh.ARRAY_BONES]
			var stride := int(w.size() / float(v.size()))
			for i in v.size():
				var p := Vector3.ZERO
				for j in range(i * stride, (i + 1) * stride):
					p += (poses[b[j]] * v[i]) * w[j]
				var side := 0 if p.x < 0. else 1
				var d := Vector2(p.y + .026, p.z).length() - .026
				gap[side] = minf(gap[side], d)
	return gap

func _run() -> void:
	world = preload("res://main.tscn").instantiate()
	root.add_child(world)
	await process_frame
	bird = world.player
	roosts = world.get_node_or_null("Roosts")
	_check(roosts != null and not roosts.sites().is_empty(), "physical landing sites")
	if not failures:
		await _flight()
	world.queue_free()
	for i in 5:
		await process_frame
	print("BRANCH checks=",checks," failures=",failures)
	quit(1 if failures else 0)

func _flight() -> void:
	var access: Dictionary = bird._best_roost()
	_check(not access.is_empty(),"branch within reach from the launch route")
	if access.is_empty():
		return
	await _tap(KEY_E)
	_check(bird._mode == "landing" and bird.get_status().perch_kind == "branch","E chooses branch")
	await _tap(KEY_E)
	_check(bird._mode == "flight" and bird._support == null,"cancel approach")
	await _tap(KEY_R)
	await _tap(KEY_E)
	var marker: Node3D = bird._support
	if marker == null:
		_check(false,"branch marker")
		return
	var rest := marker.global_position
	var blocked := 0
	var slides := 0
	for i in 1100:
		await process_frame
		if bird._mode == "perched":
			break
		slides += bird.get_slide_collision_count()
		var camera: Camera3D = bird.get_camera()
		var ray := PhysicsRayQueryParameters3D.create(camera.global_position, bird._stage.to_global(bird.ANCHOR), 1)
		if not bird.get_world_3d().direct_space_state.intersect_ray(ray).is_empty():
			blocked += 1
	_check(bird._mode == "perched" and bird._support_loaded and bird._grounded, "contact on living branch")
	_check(blocked == 0 and slides == 0, "approach and lens clear")
	if bird._mode != "perched":
		return
	_check(bird._perches.is_empty() and bird._altitude > 1., "no ground prop under branch")
	var error := 0.
	var bend := 0.
	for i in 110:
		await process_frame
		bend = maxf(bend, rest.distance_to(marker.global_position))
		var grip: Vector3 = bird._stage.to_global(Vector3(0,.002,bird.GRIP_FORWARD))
		error = maxf(error,grip.distance_to(marker.global_position))
	var feet := _feet(marker)
	print("BRANCH rest=",rest," flex=",bend," offset=",error," talons=",feet)
	_check(bend > .005 and error < .001, "grip follows bending branch")
	_check(feet.abs().x < .002 and feet.abs().y < .002,"both feet wrap the branch")
	await _tap(KEY_E)
	_check(bird._mode == "takeoff" and bird._support_loaded, "hold until takeoff stroke")
	for i in 120:
		await process_frame
		slides += bird.get_slide_collision_count()
	_check(bird._mode=="flight" and bird._support == null and slides == 0, "clear departure")
	_check(marker.global_position.distance_to(rest) < .001, "branch springs back")
