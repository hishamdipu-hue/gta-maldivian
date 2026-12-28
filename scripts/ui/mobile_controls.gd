extends CanvasLayer
class_name MobileControls

signal move_changed(axis: Vector2, active: bool)
signal look_changed(delta_pixels: Vector2)
signal sprint_changed(pressed: bool)
signal brake_changed(pressed: bool)
signal interact_pressed
signal lights_pressed
signal save_pressed

var _mission_label: Label
var _status_label: Label
var _camera_touch := -1


func _ready() -> void:
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(root)

	var camera_zone := Control.new()
	camera_zone.anchor_left = 0.4
	camera_zone.anchor_right = 1.0
	camera_zone.anchor_bottom = 1.0
	camera_zone.mouse_filter = Control.MOUSE_FILTER_PASS
	camera_zone.gui_input.connect(_on_camera_input)
	root.add_child(camera_zone)

	var joystick := MobileVirtualJoystick.new()
	joystick.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	joystick.position = Vector2(38, -246)
	joystick.size = Vector2(205, 205)
	joystick.axis_changed.connect(_on_axis_changed)
	root.add_child(joystick)

	_mission_label = Label.new()
	_mission_label.position = Vector2(28, 24)
	_mission_label.add_theme_font_size_override("font_size", 24)
	_mission_label.add_theme_color_override("font_color", Color(0.98, 0.91, 0.72))
	root.add_child(_mission_label)

	_status_label = Label.new()
	_status_label.anchor_left = 1.0
	_status_label.anchor_right = 1.0
	_status_label.offset_left = -350
	_status_label.offset_right = -24
	_status_label.offset_top = 24
	_status_label.add_theme_font_size_override("font_size", 24)
	_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	root.add_child(_status_label)

	var sprint_button := _make_button(root, "RUN", Vector2(-182, -276), Vector2(-42, -220))
	sprint_button.button_down.connect(func(): sprint_changed.emit(true))
	sprint_button.button_up.connect(func(): sprint_changed.emit(false))
	var brake_button := _make_button(root, "BRAKE", Vector2(-360, -276), Vector2(-220, -220))
	brake_button.button_down.connect(func(): brake_changed.emit(true))
	brake_button.button_up.connect(func(): brake_changed.emit(false))
	var action_button := _make_button(root, "ENTER / EXIT", Vector2(-210, -202), Vector2(-42, -136))
	action_button.pressed.connect(func(): interact_pressed.emit())
	var lights_button := _make_button(root, "LIGHTS", Vector2(-360, -202), Vector2(-220, -136))
	lights_button.pressed.connect(func(): lights_pressed.emit())
	var save_button := _make_button(root, "SAVE", Vector2(-360, -126), Vector2(-220, -68))
	save_button.pressed.connect(func(): save_pressed.emit())


func set_mission_status(title: String, index: int, total: int, cash: int, message: String = "") -> void:
	if is_instance_valid(_mission_label):
		_mission_label.text = "%s  [%d/%d]\n%s" % [title, mini(index + 1, total), total, message]
	if is_instance_valid(_status_label):
		_status_label.text = "WANTED %s     MVR %d" % [WantedSystem.get_stars_text(), cash]


func set_status_message(message: String) -> void:
	if is_instance_valid(_mission_label):
		var title := MissionManager.get_current_title()
		_mission_label.text = "%s  [%d/%d]\n%s" % [
			title,
			mini(MissionManager.current_index + 1, MissionManager.MISSIONS.size()),
			MissionManager.MISSIONS.size(),
			message
		]
	if is_instance_valid(_status_label):
		_status_label.text = "WANTED %s     MVR %d" % [WantedSystem.get_stars_text(), MissionManager.cash]


func _make_button(parent: Control, title: String, top_left: Vector2, bottom_right: Vector2) -> Button:
	var button := Button.new()
	button.text = title
	button.anchor_left = 1.0
	button.anchor_right = 1.0
	button.anchor_top = 1.0
	button.anchor_bottom = 1.0
	button.offset_left = top_left.x
	button.offset_top = top_left.y
	button.offset_right = bottom_right.x
	button.offset_bottom = bottom_right.y
	button.add_theme_font_size_override("font_size", 17)
	button.add_theme_color_override("font_color", Color(0.97, 0.95, 0.85))
	button.add_theme_stylebox_override("normal", _button_style(Color(0.07, 0.13, 0.15, 0.82)))
	button.add_theme_stylebox_override("pressed", _button_style(Color(0.16, 0.3, 0.29, 0.92)))
	parent.add_child(button)
	return button


func _button_style(color: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.border_color = Color(0.72, 0.82, 0.75, 0.78)
	style.set_border_width_all(1)
	style.set_corner_radius_all(12)
	style.content_margin_left = 8
	style.content_margin_right = 8
	return style


func _on_axis_changed(axis: Vector2, active: bool) -> void:
	move_changed.emit(axis, active)


func _on_camera_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed and _camera_touch == -1:
			_camera_touch = event.index
		elif not event.pressed and event.index == _camera_touch:
			_camera_touch = -1
	elif event is InputEventScreenDrag and event.index == _camera_touch:
		look_changed.emit(event.relative)
