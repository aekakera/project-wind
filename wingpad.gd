extends Node
## Opt-in controller input. A button or axis bump on a second device cannot
## take a tour over. Do not edit the project-wide keyboard InputMap or issue
## synthetic keystrokes: each pilot has independent, frame-local commands.
const LAND := 1
const WIDE := 2
const CAMERA := 4
const TOUR := 8
const CENTRE := 16

var device := -1
var turn := 0.0
var lift := 0.0
var throttle := 0.0
var look := Vector2.ZERO
var zoom := 0.0
var sprint := false
var _host: Node
var _chart: Control
var _hud: Control
var _keys := 0
var _held := {}
var _shoulders := 0
var _axes := PackedFloat32Array([0.,0.,0.,0.,0.,0.])
var _blocked := 0
var _focused := true

func setup(host: Node, chart: Control, hud: Control) -> void:
	_host = host
	_chart = chart
	_hud = hud
	process_mode = Node.PROCESS_MODE_ALWAYS
	_hud.set("pad_available", not Input.get_connected_joypads().is_empty())
	Input.joy_connection_changed.connect(_connection)
	_chart.connect("pointer_or_key", _hints.bind(false))

func _exit_tree() -> void:
	if Input.joy_connection_changed.is_connected(_connection):
		Input.joy_connection_changed.disconnect(_connection)

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_focused = false
		quiet()
		_held.clear()
	elif what == NOTIFICATION_APPLICATION_FOCUS_IN:
		_focused = true

func _connection(id: int, connected: bool) -> void:
	if not connected and id == device:
		quiet()
		_held.clear()
		_blocked = 0
		device = -1
		_hints(false)
	if is_instance_valid(_hud):
		_hud.set("pad_available", not Input.get_connected_joypads().is_empty())

func _hints(value: bool) -> void:
	if is_instance_valid(_hud) and bool(_hud.get("pad")) != value:
		_hud.set("pad", value)
		_hud.queue_redraw()
	if is_instance_valid(_chart) and bool(_chart.get("pad")) != value:
		_chart.set("pad", value)
		_chart.queue_redraw()

func quiet() -> void:
	# Return an engaged stick or trigger to centre after opening the map.
	# Closing the map must not be interpreted as a fresh turn or dive.
	for k in _axes.size():
		if _axes[k] != 0.:
			_blocked |= 1 << k
		_axes[k] = 0.
	_keys = 0
	_shoulders = 0
	turn = 0.
	lift = 0.
	throttle = 0.
	sprint = false
	look = Vector2.ZERO
	zoom = 0.

func consume() -> int:
	var result := _keys
	_keys = 0
	return result

func steers() -> bool:
	return turn != 0. or lift != 0. or throttle != 0.

func _axis(index: int, raw: float) -> void:
	if index < 0 or index >= _axes.size() or not is_finite(raw):
		return
	var trigger := index == JOY_AXIS_TRIGGER_LEFT or index == JOY_AXIS_TRIGGER_RIGHT
	var dead := .10 if trigger else .18
	var scale := clampf(((raw if trigger else absf(raw)) - dead) / (1. - dead), 0., 1.)
	# Wake a little farther out than we release, so a noisy trigger
	# cannot continually restart the wing stroke on the dead-zone edge.
	var active := scale > (.008 if _axes[index] != 0. else .080)
	var value := signf(raw) * scale * (.43 + .57 * scale) if active else 0.
	var bit := 1 << index
	if scale <= .008:
		_blocked &= ~bit
	elif get_tree().paused or not _focused:
		_blocked |= bit
	if get_tree().paused or not _focused or (_blocked & bit) != 0:
		return
	_axes[index] = value
	turn = _axes[JOY_AXIS_LEFT_X]
	lift = -_axes[JOY_AXIS_LEFT_Y]
	look = Vector2(_axes[JOY_AXIS_RIGHT_X], _axes[JOY_AXIS_RIGHT_Y]).limit_length()
	# A grazing brake finger does not cancel full throttle in one tick.
	# Full brake always wins, even with both triggers held.
	throttle = lerpf(_axes[JOY_AXIS_TRIGGER_RIGHT], -1., _axes[JOY_AXIS_TRIGGER_LEFT])
	sprint = throttle > (.64 if sprint else .74)
	if absf(value) > .04:
		_hints(true)

func _map(button: int) -> void:
	match button:
		JOY_BUTTON_START, JOY_BUTTON_B:
			_chart.call("_toggle")
		JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_LEFT:
			_chart.call("move_focus",-1)
		JOY_BUTTON_DPAD_DOWN, JOY_BUTTON_DPAD_RIGHT:
			_chart.call("move_focus",1)
		JOY_BUTTON_X:
			_chart.call("_select",-1)
		JOY_BUTTON_A:
			var target := int(_chart.get("_hover"))
			if target >= 0:
				_chart.call("_select",target)
				_chart.call("_toggle")
			elif target == -2:
				_chart.call("_route")
		JOY_BUTTON_Y:
			_chart.call("_route")

func _shoulder(button: int, down: bool) -> void:
	var bit := 1 if button == JOY_BUTTON_LEFT_SHOULDER else 2
	if down:
		_shoulders |= bit
	else:
		_shoulders &= ~bit
	zoom = float((_shoulders & 1) != 0) - float((_shoulders & 2) != 0)

func _button(button: int) -> void:
	if _chart.visible:
		_map(button)
		return
	if get_tree().paused:
		return
	match button:
		JOY_BUTTON_A: _keys |= LAND
		JOY_BUTTON_B: _keys |= WIDE
		JOY_BUTTON_X: _keys |= CAMERA
		JOY_BUTTON_Y: _keys |= TOUR
		JOY_BUTTON_RIGHT_STICK: _keys |= CENTRE
		JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER:
			_shoulder(button, true)
		JOY_BUTTON_START:
			quiet()
			_chart.call("_toggle")
			_chart.call("move_focus",0)
		JOY_BUTTON_BACK: _host.call("_utility",KEY_H)
		JOY_BUTTON_DPAD_UP: _host.call("_utility",KEY_F1)
		JOY_BUTTON_DPAD_RIGHT: _host.call("_utility",KEY_F2)
		JOY_BUTTON_DPAD_DOWN: _host.call("_utility",KEY_F4)
		JOY_BUTTON_DPAD_LEFT: _host.call("_utility",KEY_T)

func _input(event: InputEvent) -> void:
	if not is_instance_valid(_chart):
		return
	if not (event is InputEventJoypadMotion or event is InputEventJoypadButton):
		return
	if device < 0 and _focused and event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_START:
		device = event.device
	if device < 0 or event.device != device:
		return
	if event is InputEventJoypadMotion:
		_axis(event.axis, event.axis_value)
	else:
		var b := int(event.button_index)
		if not event.pressed:
			_held.erase(b)
			if b == JOY_BUTTON_LEFT_SHOULDER or b == JOY_BUTTON_RIGHT_SHOULDER:
				_shoulder(b, false)
		elif _focused and not _held.has(b):
			_held[b] = true
			_hints(true)
			_button(b)
	get_viewport().set_input_as_handled()

func hints() -> bool:
	return is_instance_valid(_hud) and bool(_hud.get("pad"))
