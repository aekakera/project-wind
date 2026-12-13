extends CanvasLayer
## Optional live composition aid. It borrows the actual camera, never takes
## another pose, writes a file or changes the global clock. While the bird
## is paused, ambient wind/water shaders keep their own natural motion.

var active := false
var _returning := false
var _focused := true
var _bird: CharacterBody3D
var _camera: Camera3D
var _hud: CanvasLayer
var _pad: Node
var _card: Control
var _hint_time := 0.
var _hint_pad := false
var _pin := false
var _show_ui := true
var _drag := false
var _held := {}
var _look := Vector2.ZERO
var _pedal := Vector2.ZERO

# Everything below lives only inside the paused scene.
var _home: Transform3D
var _local: Transform3D
var _lens := 0.
var _centre := Vector3.ZERO
var _radius := 0.
var _heading := Vector2.ZERO
var _bias := Basis.IDENTITY
var _wish := Vector2.ZERO
var _spin := Vector2.ZERO
var _wanted_fov := 0.
var _mix := 0.
var _moving := false
var _requested_exit := false
var _departure := Vector2.ZERO
var _depart_fov := 0.
var _depart_mix := 0.
var _elapsed := 0.
var _duration := 0.
var _free := false
var _clear := PhysicsShapeQueryParameters3D.new()
var _globe := SphereShape3D.new()
var _boxes: Array[AABB] = []
var _used := PackedByteArray()
var _corners := PackedVector3Array()
var _excess := 0.

func setup(player: CharacterBody3D, ui: CanvasLayer) -> void:
	_bird = player
	_camera = player.call("get_camera")
	_hud = ui
	_pad = player.get_node("FlightPad")
	process_mode = Node.PROCESS_MODE_ALWAYS
	# Release after the cockpit and sky have observed this last paused
	# frame. Otherwise just the sky can advance one tick before the bird.
	process_priority = 20
	set_process(false)
	layer = 3
	_clear.shape = _globe
	_clear.collision_mask = 1
	_card = Control.new()
	_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_card)
	_card.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_card.draw.connect(_draw_help)
	_card.hide()

# Cache a box for the rest coordinates attached to each bone. Every skinned
# vertex is a convex combination of those transformed boxes. A camera
# frustum containing the corners therefore also contains the feather tips.
# No calls to the graphics driver or readback of a rendered image.
func _bind(rig: Skeleton3D) -> void:
	_boxes.resize(rig.get_bone_count())
	_used.resize(rig.get_bone_count())
	for part: MeshInstance3D in rig.find_children("*", "MeshInstance3D"):
		var skin := part.skin
		if skin == null or part.mesh == null:
			continue
		var bones := PackedInt32Array()
		var rest: Array[Transform3D] = []
		for i in skin.get_bind_count():
			var joint := skin.get_bind_bone(i)
			if joint < 0:
				joint = rig.find_bone(skin.get_bind_name(i))
			bones.append(joint)
			rest.append(skin.get_bind_pose(i))
		for surface in part.mesh.get_surface_count():
			var arrays := part.mesh.surface_get_arrays(surface)
			if arrays.is_empty() or arrays[Mesh.ARRAY_WEIGHTS] == null:
				continue
			var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var slots: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
			var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
			var stride := floori(float(slots.size()) / maxi(1, vertices.size()))
			for i in vertices.size():
				var v := vertices[i]
				for k in range(i * stride, (i + 1) * stride):
					if weights[k] <= 0.:
						continue
					var joint := bones[slots[k]]
					if joint < 0:
						continue
					var point := rest[slots[k]] * v
					if not _used[joint]:
						_boxes[joint] = AABB(point, Vector3.ZERO)
						_used[joint] = 1
					else:
						_boxes[joint] = _boxes[joint].expand(point)

func _capture_pose() -> void:
	var sk: Skeleton3D = _bird.get("_rig")
	if _boxes.is_empty():
		_bind(sk)
	_corners.clear()
	var local := sk.global_transform
	local.origin -= _centre
	for b in _boxes.size():
		if not _used[b]:
			continue
		var m := local * sk.get_bone_global_pose(b)
		for j in 8:
			_corners.append(m * _boxes[b].get_endpoint(j))

func _frame(look: Basis, arm: Vector3) -> float:
	var size := get_viewport().get_visible_rect().size
	var inv := size.y / maxf(1., size.x)
	var world := look.transposed()
	var extent := .022
	for point in _corners:
		var q: Vector3 = world * (point - arm)
		var chord := maxf(absf(q.x) * inv, absf(q.y)) / maxf(.01, -q.z)
		extent = maxf(extent, chord)
	return rad_to_deg(2. * atan(extent / .89))

func _polar(delta: Vector2) -> Basis:
	return Basis.from_euler(Vector3(-_heading.y - delta.y, _heading.x + delta.x, 0.))

func _room() -> void:
	# In open sky there is nothing to sweep. Near banks and stone, test
	# not only the requested eye, but also its entire route back home.
	_globe.radius = _radius + .25
	_clear.transform = Transform3D(Basis.IDENTITY, _centre)
	_free = _bird.get_world_3d().direct_space_state.intersect_shape(_clear, 1).is_empty()
	_globe.radius = .165
	var shore := 13. + _radius
	for fall: Vector4 in _bird.FALLS:
		var delta := Vector2(_centre.x - fall.x, _centre.z - fall.y)
		if absf(delta.x) < _radius + 2.4 * fall.w + 3. and absf(delta.y) < _radius + 60.:
			shore = maxf(shore, fall.z + _radius + 1.)
	_free = _free and _centre.y > shore

func _open(delta: Vector2) -> bool:
	if _free or delta.is_zero_approx():
		return true
	var space := _bird.get_world_3d().direct_space_state
	var span := maxi(1, ceili(delta.length() * _radius / .15))
	for i in range(span, 0, -1):
		var angle := delta * (float(i) / span)
		var base := _polar(angle)
		var eye := _centre + base.z * _radius
		if eye.y < float(_bird.call("_flight_floor", eye)) + .205:
			return false
		_clear.transform = Transform3D(Basis.IDENTITY, eye - base.z * _camera.near)
		if not space.intersect_shape(_clear, 1).is_empty():
			return false
		if not _bird.call("_ray", _centre, eye).is_empty():
			return false
	return true

func _enter(pad: bool) -> void:
	if active or get_tree().paused or not _focused:
		return
	_local = _camera.transform
	_home = _camera.global_transform
	_lens = _camera.fov
	_centre = (_bird.get("_stage") as Node3D).to_global(_bird.ANCHOR)
	var arm := _home.origin - _centre
	_radius = arm.length()
	if _radius < .64:
		return
	_heading = Vector2(atan2(arm.x, arm.z), asin(clampf(arm.y / _radius, -1., 1.)))
	_bias = (_polar(Vector2.ZERO).inverse() * _home.basis).orthonormalized()
	_capture_pose()
	_room()
	_excess = maxf(0., _frame(_home.basis, arm) - _lens)
	_wanted_fov = _lens
	_wish = Vector2.ZERO
	_spin = Vector2.ZERO
	_mix = 0.
	_moving = false
	_returning = false
	_show_ui = _hud.visible
	_hud.hide()
	_hint_pad = pad
	_hint_time = 4.2 if _show_ui else 0.
	_pin = false
	_card.visible = _hint_time > 0.
	_card.modulate.a = 1.
	_card.queue_redraw()
	active = true
	_relax()
	get_tree().paused = true
	set_process(true)

func _relax() -> void:
	_held.clear()
	_drag = false
	_look = Vector2.ZERO
	_pedal = Vector2.ZERO

func _homeward(exit: bool) -> void:
	_relax()
	_returning = true
	_requested_exit = exit
	_departure = _spin
	_depart_fov = _camera.fov
	_depart_mix = _mix
	_elapsed = 0.
	_duration = maxf(.34, maxf(_spin.length() / 1.94, absf(_depart_fov - _lens) / 39.)) if _moving else 0.
	if exit:
		_card.hide()

func _resume() -> void:
	if _returning:
		_requested_exit = true
		_card.hide()
	else:
		_homeward(true)

func _at_home() -> void:
	if not _requested_exit:
		_camera.transform = _local
		_camera.fov = _lens
	_wanted_fov = _lens
	_wish = Vector2.ZERO
	_spin = Vector2.ZERO
	_mix = 0.
	_moving = false
	_returning = false
	if _requested_exit:
		_leave()

func _leave() -> void:
	if not active:
		return
	active = false
	set_process(false)
	_card.hide()
	if is_instance_valid(_camera) and _camera.is_inside_tree():
		_camera.transform = _local
		_camera.fov = _lens
	if is_instance_valid(_hud):
		_hud.visible = _show_ui
	if get_tree() != null:
		get_tree().paused = false

func _exit_tree() -> void:
	_leave()

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_focused = false
		_relax()
		_wish = _spin
	elif what == NOTIFICATION_APPLICATION_FOCUS_IN:
		_focused = true

func _orbit(delta: Vector2) -> void:
	if delta.is_zero_approx():
		return
	_moving = true
	_wish.x = wrapf(_wish.x + delta.x, -PI, PI)
	_wish.y = clampf(_wish.y + delta.y, -1.32 - _heading.y, 1.32 - _heading.y)

func _zoom(by: float) -> void:
	if is_zero_approx(by):
		return
	_moving = true
	if by > 0.:
		_wanted_fov = maxf(_camera.fov, _wanted_fov)
	_wanted_fov = clampf(_wanted_fov * exp(by), 4., 78.)

func _apply_frame(fov: float) -> void:
	var base := _polar(_spin)
	var arm := base.z * _radius
	var centred := smoothstep(0., 1., _mix)
	var rot := base * _bias.slerp(Basis.IDENTITY, centred)
	var floor_fov := _frame(rot, arm) - _excess * pow(1. - centred, 5.)
	_camera.global_transform = Transform3D(rot, _centre + arm)
	_camera.fov = maxf(fov, floor_fov)

func _process(dt: float) -> void:
	if not active or not _focused:
		return
	if get_tree() == null or not get_tree().paused:
		_leave()
		return
	dt = minf(dt, .065)
	if _card.visible and not _pin:
		_hint_time = maxf(0., _hint_time - dt)
		_card.modulate.a = smoothstep(0., .6, _hint_time)
		if _hint_time <= 0.:
			_card.hide()
	if _returning:
		_elapsed += dt
		if _elapsed >= _duration:
			_at_home()
			return
		var back := 1. - smoothstep(0., 1., _elapsed / _duration)
		_spin = _departure * back
		_mix = _depart_mix * back
		_apply_frame(lerpf(_lens, _depart_fov, back))
		return
	if _pad.get("device") == -1:
		_look = Vector2.ZERO
		_pedal = Vector2.ZERO
		if _hint_pad:
			_hint_pad = false
			_card.queue_redraw()
	var input := _look + Vector2(float(_held.has(KEY_LEFT)) - float(_held.has(KEY_RIGHT)), float(_held.has(KEY_DOWN)) - float(_held.has(KEY_UP)))
	_orbit(input.limit_length() * Vector2(1.72, 1.28) * dt)
	var pressure := _pedal.x - _pedal.y + float(_held.has(KEY_PAGEDOWN)) - float(_held.has(KEY_PAGEUP))
	_zoom(dt * 1.18 * pressure)
	if not _moving:
		return
	_mix = minf(1., _mix + dt * 4.1)
	var step := Vector2(angle_difference(_spin.x, _wish.x), _wish.y - _spin.y)
	var follow := 1. - exp(-dt * 14.)
	step = (step * follow).limit_length(dt * 2.42)
	if step.length_squared() > .00000000001:
		var trial := _spin + step
		trial.x = wrapf(trial.x, -PI, PI)
		if _open(trial):
			_spin = trial
		elif _open(Vector2(trial.x, _spin.y)):
			_spin.x = trial.x
			_wish.y = _spin.y
		elif _open(Vector2(_spin.x, trial.y)):
			_spin.y = trial.y
			_wish.x = _spin.x
		else:
			_wish = _spin
	var rate := clampf(1.53 * _camera.fov, 18., 62.)
	var next := lerpf(_camera.fov, _wanted_fov, follow)
	_apply_frame(move_toward(_camera.fov, next, dt * rate))

func _toggle_guide(pad: bool) -> void:
	_hint_pad = pad
	_card.visible = not _card.visible
	_pin = _card.visible
	_card.modulate.a = 1.
	_card.queue_redraw()

func _input(event: InputEvent) -> void:
	var key := 0
	if event is InputEventKey:
		key = event.physical_keycode if event.physical_keycode else event.keycode
	var pad := (event is InputEventJoypadButton or event is InputEventJoypadMotion) and _pad != null and event.device >= 0 and event.device == int(_pad.get("device"))
	if not active:
		if not _focused or get_tree().paused:
			return
		var enter_key: bool = key == KEY_F and event.pressed and not event.echo and not event.ctrl_pressed and not event.alt_pressed and not event.meta_pressed
		var enter_pad: bool = pad and event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_LEFT_STICK
		if enter_key or enter_pad:
			_enter(enter_pad)
			get_viewport().set_input_as_handled()
		return
	# The flight pad still sees axes and releases in order to debounce
	# held controls while paused. Never send a stick into the flight loop.
	if event is InputEventJoypadButton and event.button_index == JOY_BUTTON_START and int(_pad.get("device")) < 0:
		# Allow explicit handover after disconnect, but do not open the atlas.
		return
	if not (event is InputEventJoypadMotion or (event is InputEventJoypadButton and not event.pressed)):
		get_viewport().set_input_as_handled()
	if not _focused:
		return
	if event is InputEventKey:
		if event.echo:
			return
		if not event.pressed:
			_held.erase(key)
			return
		if key == KEY_ESCAPE or key == KEY_F:
			_resume()
		elif not _returning:
			match key:
				KEY_HOME: _homeward(false)
				KEY_F1, KEY_H: _toggle_guide(false)
				KEY_UP, KEY_DOWN, KEY_LEFT, KEY_RIGHT, KEY_PAGEUP, KEY_PAGEDOWN: _held[key] = true
	elif not _returning and event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT:
			_drag = event.pressed
		elif event.pressed:
			if event.button_index == MOUSE_BUTTON_WHEEL_UP:
				_zoom(-.135)
			elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
				_zoom(.135)
	elif not _returning and event is InputEventMouseMotion and _drag:
		_orbit(Vector2(-event.relative.x, event.relative.y) * .0049)
	elif pad and event is InputEventJoypadButton and event.pressed and event.button_index in [JOY_BUTTON_LEFT_STICK, JOY_BUTTON_B]:
		_resume()
	elif pad and not _returning:
		if event is InputEventJoypadButton:
			match event.button_index:
				JOY_BUTTON_RIGHT_STICK:
					if event.pressed:
						_homeward(false)
				JOY_BUTTON_DPAD_UP:
					if event.pressed:
						_toggle_guide(true)
				JOY_BUTTON_LEFT_SHOULDER: _pedal.x = float(event.pressed)
				JOY_BUTTON_RIGHT_SHOULDER: _pedal.y = float(event.pressed)
		elif event is InputEventJoypadMotion:
			var value := signf(event.axis_value) * smoothstep(.18, 1., absf(event.axis_value))
			if event.axis == JOY_AXIS_RIGHT_X:
				_look.x = -value
			if event.axis == JOY_AXIS_RIGHT_Y:
				_look.y = value

func _draw_help() -> void:
	var f := ThemeDB.fallback_font
	var ratio := minf(_card.size.x / 1280., _card.size.y / 720.)
	var message := "ФОТО   /   ЛКМ или стрелки   ·   Колесо   зум   ·   Home   сброс   ·   F1   подсказка   ·   F   вернуться"
	if _hint_pad:
		message = "ФОТО   /   Правый стик   ·   LB / RB   зум   ·   R3   сброс   ·   ↑   подсказка   ·   B   вернуться"
	var width := f.get_string_size(message, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x
	var size := Vector2(width + 48., 46.)
	var at := Vector2((_card.size.x / maxf(ratio, .001) - size.x) * .5, _card.size.y / maxf(ratio, .001) - 87.).round()
	_card.draw_set_transform(Vector2.ZERO, 0., Vector2.ONE * ratio)
	_card.draw_rect(Rect2(at, size), Color(.03, .105, .15, .89))
	_card.draw_rect(Rect2(at, Vector2(3., size.y)), Color("#ffda92"))
	_card.draw_string(f, at + Vector2(24, 29), message, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color("#f5f2e7"))
