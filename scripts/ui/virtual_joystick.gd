extends Control
class_name MobileVirtualJoystick

signal axis_changed(axis: Vector2, active: bool)

var _touch_index := -1
var _axis := Vector2.ZERO
var _mouse_held := false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed and _touch_index == -1:
			_touch_index = event.index
			_update_axis(event.position)
		elif not event.pressed and event.index == _touch_index:
			_release_stick()
	elif event is InputEventScreenDrag and event.index == _touch_index:
		_update_axis(event.position)
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_mouse_held = event.pressed
		if _mouse_held:
			_update_axis(get_local_mouse_position())
		else:
			_release_stick()
	elif event is InputEventMouseMotion and _mouse_held:
		_update_axis(get_local_mouse_position())


func _update_axis(pointer: Vector2) -> void:
	var radius := minf(size.x, size.y) * 0.42
	var center := size * 0.5
	_axis = ((pointer - center) / maxf(radius, 1.0)).limit_length(1.0)
	if _axis.length() < 0.08:
		_axis = Vector2.ZERO
	axis_changed.emit(_axis, true)
	queue_redraw()


func _release_stick() -> void:
	_touch_index = -1
	_mouse_held = false
	_axis = Vector2.ZERO
	axis_changed.emit(_axis, false)
	queue_redraw()


func _draw() -> void:
	var center := size * 0.5
	var radius := minf(size.x, size.y) * 0.42
	draw_circle(center, radius, Color(0.035, 0.07, 0.08, 0.48))
	draw_arc(center, radius, 0.0, TAU, 48, Color(0.75, 0.85, 0.82, 0.72), 2.0)
	draw_circle(center + _axis * radius, radius * 0.34, Color(0.83, 0.91, 0.87, 0.7))

