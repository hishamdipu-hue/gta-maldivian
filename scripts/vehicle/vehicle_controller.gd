extends CharacterBody3D
class_name VehicleController

@export_enum("taxi", "sedan", "pickup", "scooter", "motorcycle", "dhoni", "speedboat", "police") var vehicle_type := "taxi"
@export var max_speed := 25.0
@export var acceleration := 14.0
@export var brake_force := 24.0
@export var steering_rate := 1.45

var driver: Node
var player_driven := false
var route: Array[Vector3] = []
var route_index := 0
var _speed := 0.0
var _visual: Node3D
var _headlights: Array[MeshInstance3D] = []
var _brake_lights: Array[MeshInstance3D] = []
var _headlights_enabled := false
var _mobile_axis := Vector2.ZERO
var _mobile_active := false
var _mobile_brake := false
var _pursuit_target: Node3D
var _emergency_phase := 0.0
var _water_bob := 0.0
var _police_contact_cooldown := 0.0


func _ready() -> void:
	add_to_group("drivable_vehicle")
	add_to_group("traffic_vehicle")
	_build_collision()
	_build_vehicle_visual()


func _physics_process(delta: float) -> void:
	var axis := _get_driver_axis() if player_driven else _get_ai_axis(delta)
	var throttle := -axis.y
	var braking := player_driven and (_mobile_brake or Input.is_action_pressed("vehicle_brake"))
	var target_speed := throttle * max_speed
	if braking:
		target_speed = 0.0
	var rate := brake_force if braking or absf(target_speed) < absf(_speed) else acceleration
	_speed = move_toward(_speed, target_speed, rate * delta)

	if absf(_speed) > 0.2:
		var speed_factor := clampf(absf(_speed) / max_speed, 0.18, 1.0)
		var reverse_factor := -1.0 if _speed < 0.0 else 1.0
		rotation.y -= axis.x * steering_rate * speed_factor * reverse_factor * delta
	var forward := -global_basis.z
	velocity.x = forward.x * _speed
	velocity.z = forward.z * _speed
	if vehicle_type in ["dhoni", "speedboat"]:
		_water_bob += delta
		velocity.y = 0.0
		position.y = 0.35 + sin(_water_bob * 1.25) * 0.06
	else:
		velocity.y -= 9.8 * delta
	move_and_slide()
	_emergency_phase += delta
	_police_contact_cooldown = maxf(_police_contact_cooldown - delta, 0.0)
	_update_lights(braking)
	_check_pedestrian_impacts()
	_check_police_contact()


func set_player_driven(enabled: bool) -> void:
	player_driven = enabled
	if enabled:
		route.clear()


func set_mobile_controls(axis: Vector2, active: bool) -> void:
	_mobile_axis = axis
	_mobile_active = active


func set_mobile_brake(pressed: bool) -> void:
	_mobile_brake = pressed


func set_route(points: Array[Vector3]) -> void:
	route = points
	route_index = 0
	player_driven = false


func set_pursuit_target(value: Node3D) -> void:
	_pursuit_target = value
	route.clear()
	player_driven = false


func apply_damage(amount: float) -> void:
	if is_instance_valid(driver) and driver.has_method("apply_damage"):
		driver.call("apply_damage", amount)


func toggle_headlights() -> void:
	_headlights_enabled = not _headlights_enabled
	for light_mesh in _headlights:
		light_mesh.visible = _headlights_enabled


func _get_driver_axis() -> Vector2:
	if _mobile_active:
		return _mobile_axis
	return Input.get_vector("steer_left", "steer_right", "accelerate", "reverse")


func _get_ai_axis(delta: float) -> Vector2:
	if is_instance_valid(_pursuit_target):
		var chase_target := _pursuit_target
		var occupied_vehicle = chase_target.get("current_vehicle")
		if occupied_vehicle is Node3D:
			chase_target = occupied_vehicle
		var chase_offset := chase_target.global_position - global_position
		chase_offset.y = 0.0
		if chase_offset.length() < 5.0:
			return Vector2.ZERO
		var chase_yaw := atan2(-chase_offset.x, -chase_offset.z)
		var chase_angle := wrapf(chase_yaw - rotation.y, -PI, PI)
		return Vector2(clampf(chase_angle * 1.65, -1.0, 1.0), -1.0)
	if route.is_empty():
		return Vector2.ZERO
	var target := route[route_index]
	var offset := target - global_position
	offset.y = 0.0
	if offset.length() < 8.0:
		route_index = (route_index + 1) % route.size()
		target = route[route_index]
		offset = target - global_position
		offset.y = 0.0
	var desired_yaw := atan2(-offset.x, -offset.z)
	var angle := wrapf(desired_yaw - rotation.y, -PI, PI)
	return Vector2(clampf(angle * 1.4, -1.0, 1.0), -1.0)


func _build_collision() -> void:
	var collision := get_node_or_null("CollisionShape3D") as CollisionShape3D
	if collision == null:
		collision = CollisionShape3D.new()
		collision.name = "CollisionShape3D"
		add_child(collision)
	var shape := BoxShape3D.new()
	if vehicle_type in ["scooter", "motorcycle"]:
		shape.size = Vector3(0.9, 1.1, 1.8)
	elif vehicle_type in ["dhoni", "speedboat"]:
		shape.size = Vector3(1.8, 0.8, 4.8)
	else:
		shape.size = Vector3(1.95, 1.25, 4.1)
	collision.shape = shape
	collision.position.y = 0.65 if vehicle_type in ["dhoni", "speedboat"] else 0.62


func _build_vehicle_visual() -> void:
	_visual = Node3D.new()
	_visual.name = "OriginalVehicleMesh"
	add_child(_visual)
	if vehicle_type in ["scooter", "motorcycle"]:
		_build_two_wheeler()
	elif vehicle_type in ["dhoni", "speedboat"]:
		_build_boat()
	else:
		_build_car()


func _build_car() -> void:
	var paint_color := Color(0.8, 0.67, 0.09) if vehicle_type == "taxi" else Color(0.18, 0.39, 0.42)
	if vehicle_type == "pickup":
		paint_color = Color(0.72, 0.7, 0.61)
	elif vehicle_type == "police":
		paint_color = Color(0.82, 0.84, 0.8)
	var paint := _material(paint_color, 0.34, 0.15)
	var glass := _material(Color(0.045, 0.12, 0.15), 0.18, 0.24)
	var rubber := _material(Color(0.035, 0.04, 0.042), 0.92)
	var chrome := _material(Color(0.54, 0.58, 0.56), 0.28, 0.55)

	_add_box(_visual, Vector3(0.0, 0.63, 0.0), Vector3(1.78, 0.56, 3.75), paint)
	_add_box(_visual, Vector3(0.0, 0.94, -1.14), Vector3(1.68, 0.14, 1.28), paint)
	_add_box(_visual, Vector3(0.0, 0.92, 1.43), Vector3(1.7, 0.16, 0.72), paint)
	_build_cabin(paint, glass)
	_add_box(_visual, Vector3(0.0, 0.4, -1.91), Vector3(1.68, 0.18, 0.16), chrome)
	_add_box(_visual, Vector3(0.0, 0.39, 1.91), Vector3(1.68, 0.18, 0.16), chrome)
	_add_box(_visual, Vector3(0.0, 0.55, -1.94), Vector3(0.72, 0.16, 0.025), _material(Color(0.08, 0.09, 0.09)))

	for side in [-1.0, 1.0]:
		for axle_z in [-1.25, 1.25]:
			_add_wheel(Vector3(side * 0.91, 0.43, axle_z), rubber, chrome)
		for door_z in [-0.34, 0.68]:
			_add_box(_visual, Vector3(side * 0.9, 0.73, door_z), Vector3(0.04, 0.025, 0.14), chrome)
		_add_box(_visual, Vector3(side * 0.93, 0.77, 0.06), Vector3(0.035, 0.34, 0.018), _material(Color(0.12, 0.16, 0.17)))

	for side in [-1.0, 1.0]:
		var headlight := _add_box(_visual, Vector3(side * 0.56, 0.68, -1.91), Vector3(0.42, 0.2, 0.045), _material(Color(0.92, 0.83, 0.55), 0.15, 0.1))
		headlight.visible = false
		_headlights.append(headlight)
		var brake_light := _add_box(_visual, Vector3(side * 0.58, 0.68, 1.83), Vector3(0.36, 0.2, 0.05), _material(Color(0.72, 0.035, 0.02), 0.2))
		_brake_lights.append(brake_light)

	if vehicle_type == "taxi":
		_add_box(_visual, Vector3(0.0, 1.53, 0.04), Vector3(0.56, 0.16, 0.32), _material(Color(0.91, 0.85, 0.46), 0.3))
	elif vehicle_type == "police":
		_add_box(_visual, Vector3(0.0, 1.53, 0.04), Vector3(0.82, 0.12, 0.24), _material(Color(0.035, 0.1, 0.42), 0.25))
		_add_box(_visual, Vector3(-0.25, 1.64, 0.04), Vector3(0.24, 0.1, 0.2), _material(Color(0.07, 0.22, 1.0), 0.18))
		_add_box(_visual, Vector3(0.25, 1.64, 0.04), Vector3(0.24, 0.1, 0.2), _material(Color(1.0, 0.025, 0.015), 0.18))
		_add_box(_visual, Vector3(0.0, 0.73, 0.05), Vector3(0.04, 0.045, 2.0), _material(Color(0.025, 0.13, 0.43), 0.25))
	elif vehicle_type == "pickup":
		_add_box(_visual, Vector3(0.0, 1.0, 1.35), Vector3(1.48, 0.08, 0.62), chrome)
		for side in [-1.0, 1.0]:
			_add_box(_visual, Vector3(side * 0.72, 1.21, 1.35), Vector3(0.08, 0.38, 0.66), paint)


func _build_cabin(paint: Material, glass: Material) -> void:
	var cabin := SurfaceTool.new()
	cabin.begin(Mesh.PRIMITIVE_TRIANGLES)
	cabin.set_material(paint)
	var front_bottom := Vector3(0.78, 0.99, -0.62)
	var rear_bottom := Vector3(0.76, 0.99, 1.08)
	var front_top := Vector3(0.62, 1.49, -0.3)
	var rear_top := Vector3(0.62, 1.49, 0.76)
	_add_quad(cabin, Vector3(-front_bottom.x, front_bottom.y, front_bottom.z), front_bottom, front_top, Vector3(-front_top.x, front_top.y, front_top.z))
	_add_quad(cabin, Vector3(-rear_bottom.x, rear_bottom.y, rear_bottom.z), rear_bottom, rear_top, Vector3(-rear_top.x, rear_top.y, rear_top.z))
	_add_quad(cabin, front_top, rear_top, Vector3(-rear_top.x, rear_top.y, rear_top.z), Vector3(-front_top.x, front_top.y, front_top.z))
	_add_quad(cabin, front_bottom, rear_bottom, rear_top, front_top)
	_add_quad(cabin, Vector3(-rear_bottom.x, rear_bottom.y, rear_bottom.z), Vector3(-front_bottom.x, front_bottom.y, front_bottom.z), Vector3(-front_top.x, front_top.y, front_top.z), Vector3(-rear_top.x, rear_top.y, rear_top.z))
	cabin.generate_normals()
	var cabin_mesh := cabin.commit()
	cabin_mesh.surface_set_material(0, paint)
	var cabin_instance := MeshInstance3D.new()
	cabin_instance.mesh = cabin_mesh
	_visual.add_child(cabin_instance)

	_add_box(_visual, Vector3(0.0, 1.25, -0.56), Vector3(1.12, 0.36, 0.035), glass)
	_add_box(_visual, Vector3(0.0, 1.25, 0.99), Vector3(1.08, 0.34, 0.035), glass)
	for side in [-1.0, 1.0]:
		_add_box(_visual, Vector3(side * 0.79, 1.25, 0.2), Vector3(0.035, 0.34, 0.9), glass)


func _build_two_wheeler() -> void:
	var paint := _material(Color(0.72, 0.12, 0.055), 0.32, 0.12)
	var rubber := _material(Color(0.03, 0.035, 0.038), 0.9)
	var metal := _material(Color(0.52, 0.57, 0.56), 0.3, 0.4)
	_add_wheel(Vector3(0.0, 0.38, -0.58), rubber, metal, 0.34)
	_add_wheel(Vector3(0.0, 0.38, 0.62), rubber, metal, 0.34)
	_add_box(_visual, Vector3(0.0, 0.75, 0.08), Vector3(0.3, 0.4, 0.55), paint)
	_add_box(_visual, Vector3(0.0, 0.98, 0.22), Vector3(0.34, 0.12, 0.52), _material(Color(0.12, 0.1, 0.08)))
	_add_box(_visual, Vector3(0.0, 1.03, -0.55), Vector3(0.55, 0.045, 0.05), metal)
	_add_box(_visual, Vector3(0.0, 1.05, -0.78), Vector3(0.2, 0.17, 0.1), _material(Color(0.95, 0.84, 0.54)))
	_add_box(_visual, Vector3(0.0, 0.82, 0.6), Vector3(0.36, 0.14, 0.28), paint)


func _build_boat() -> void:
	var hull_material := _material(Color(0.22, 0.18, 0.14), 0.6)
	var deck_material := _material(Color(0.48, 0.35, 0.22), 0.7)
	var hull := SurfaceTool.new()
	hull.begin(Mesh.PRIMITIVE_TRIANGLES)
	hull.set_material(hull_material)
	var bow := Vector3(0.0, 0.28, -2.5)
	var stern_left := Vector3(-0.78, 0.15, 1.7)
	var stern_right := Vector3(0.78, 0.15, 1.7)
	var mid_left := Vector3(-0.9, 0.43, 0.65)
	var mid_right := Vector3(0.9, 0.43, 0.65)
	var bow_left := Vector3(-0.48, 0.52, -1.55)
	var bow_right := Vector3(0.48, 0.52, -1.55)
	_add_quad(hull, stern_left, mid_left, bow_left, bow)
	_add_quad(hull, stern_right, bow, bow_right, mid_right)
	_add_quad(hull, stern_left, bow, stern_right, bow)
	hull.generate_normals()
	var hull_mesh := hull.commit()
	hull_mesh.surface_set_material(0, hull_material)
	var hull_instance := MeshInstance3D.new()
	hull_instance.mesh = hull_mesh
	_visual.add_child(hull_instance)
	_add_box(_visual, Vector3(0.0, 0.55, 0.25), Vector3(1.2, 0.12, 2.5), deck_material)
	if vehicle_type == "dhoni":
		_add_box(_visual, Vector3(0.0, 0.92, 0.42), Vector3(0.8, 0.62, 0.8), _material(Color(0.85, 0.82, 0.7)))
		_add_box(_visual, Vector3(0.0, 1.27, 0.42), Vector3(0.86, 0.06, 0.84), deck_material)
	else:
		_add_box(_visual, Vector3(0.0, 0.88, 0.3), Vector3(0.72, 0.36, 0.62), _material(Color(0.8, 0.82, 0.78)))
		_add_box(_visual, Vector3(0.0, 0.56, 1.55), Vector3(0.12, 0.12, 0.76), _material(Color(0.5, 0.53, 0.52)))


func _add_wheel(location: Vector3, rubber: Material, hub: Material, radius: float = 0.38) -> void:
	var wheel := MeshInstance3D.new()
	var wheel_mesh := CylinderMesh.new()
	wheel_mesh.top_radius = radius
	wheel_mesh.bottom_radius = radius
	wheel_mesh.height = 0.22
	wheel_mesh.radial_segments = 16
	wheel.mesh = wheel_mesh
	wheel.position = location
	wheel.rotation.z = PI * 0.5
	wheel.material_override = rubber
	_visual.add_child(wheel)
	var rim := MeshInstance3D.new()
	var rim_mesh := CylinderMesh.new()
	rim_mesh.top_radius = radius * 0.46
	rim_mesh.bottom_radius = radius * 0.46
	rim_mesh.height = 0.235
	rim_mesh.radial_segments = 12
	rim.mesh = rim_mesh
	rim.position = location
	rim.rotation.z = PI * 0.5
	rim.material_override = hub
	_visual.add_child(rim)


func _add_box(parent: Node3D, location: Vector3, size: Vector3, material: Material) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	instance.mesh = mesh
	instance.position = location
	instance.material_override = material
	parent.add_child(instance)
	return instance


func _add_quad(surface: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	surface.add_vertex(a)
	surface.add_vertex(b)
	surface.add_vertex(c)
	surface.add_vertex(a)
	surface.add_vertex(c)
	surface.add_vertex(d)


func _update_lights(braking: bool) -> void:
	for brake_light in _brake_lights:
		var material := brake_light.material_override as StandardMaterial3D
		if material != null:
			material.albedo_color = Color(1.0, 0.025, 0.01) if braking else Color(0.38, 0.04, 0.025)
	if vehicle_type == "police":
		var phase := int(_emergency_phase * 8.0) % 2
		for light_index in _headlights.size():
			var material := _headlights[light_index].material_override as StandardMaterial3D
			if material != null:
				material.albedo_color = Color(0.08, 0.24, 1.0) if phase == 0 else Color(1.0, 0.035, 0.02)
			_headlights[light_index].visible = true


func _check_pedestrian_impacts() -> void:
	for index in get_slide_collision_count():
		var collider := get_slide_collision(index).get_collider()
		if collider is Node and collider.is_in_group("pedestrian") and absf(_speed) > 4.0:
			collider.call("take_hit")
			WantedSystem.report_crime(1)
			_speed *= 0.6


func _check_police_contact() -> void:
	if vehicle_type != "police" or not is_instance_valid(_pursuit_target):
		return
	var target := _pursuit_target
	var occupied_vehicle = target.get("current_vehicle")
	if occupied_vehicle is Node3D:
		target = occupied_vehicle
	if global_position.distance_to(target.global_position) < 2.5 and _police_contact_cooldown == 0.0 and target.has_method("apply_damage"):
		target.call("apply_damage", 4.0)
		_police_contact_cooldown = 1.0


func _material(color: Color, roughness: float = 0.7, metallic: float = 0.0) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = roughness
	material.metallic = metallic
	return material
