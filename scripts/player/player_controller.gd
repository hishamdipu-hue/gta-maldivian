extends CharacterBody3D
class_name PlayerController

const WALK_SPEED := 5.2
const SPRINT_SPEED := 8.2
const JUMP_VELOCITY := 4.8
const LOOK_SENSITIVITY := 0.0024

var current_vehicle: Node3D
var _camera_pivot: Node3D
var _camera: Camera3D
var _visual: Node3D
var _left_leg: Node3D
var _right_leg: Node3D
var _left_arm: Node3D
var _right_arm: Node3D
var _mobile_move := Vector2.ZERO
var _mobile_active := false
var _mobile_sprint := false
var _mobile_brake := false
var _walk_phase := 0.0
var _health := 100.0


func _ready() -> void:
	add_to_group("player")
	_build_visual()
	_build_camera()


func _physics_process(delta: float) -> void:
	if current_vehicle != null:
		return

	var axis := _mobile_move if _mobile_active else Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var forward := -_camera_pivot.global_basis.z
	var right := _camera_pivot.global_basis.x
	var direction := (right * axis.x + forward * -axis.y)
	direction.y = 0.0
	direction = direction.normalized()

	var speed := SPRINT_SPEED if Input.is_action_pressed("sprint") or _mobile_sprint else WALK_SPEED
	velocity.x = direction.x * speed
	velocity.z = direction.z * speed
	if not is_on_floor():
		velocity.y -= float(ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)) * delta
	elif Input.is_action_just_pressed("jump"):
		velocity.y = JUMP_VELOCITY
	move_and_slide()
	_update_animation(delta, direction.length(), speed)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		apply_look(event.relative)
	if event.is_action_pressed("interact"):
		interact()
	if event.is_action_pressed("sprint"):
		_visual.scale.y = 0.96
	if event.is_action_released("sprint"):
		_visual.scale.y = 1.0


func apply_look(delta_pixels: Vector2) -> void:
	_camera_pivot.rotation.y -= delta_pixels.x * LOOK_SENSITIVITY
	_camera_pivot.rotation.x = clampf(
		_camera_pivot.rotation.x - delta_pixels.y * LOOK_SENSITIVITY,
		deg_to_rad(-45.0),
		deg_to_rad(30.0)
	)


func set_mobile_move(axis: Vector2, active: bool) -> void:
	_mobile_move = axis
	_mobile_active = active
	if current_vehicle != null:
		current_vehicle.call("set_mobile_controls", axis, active)


func set_mobile_sprint(pressed: bool) -> void:
	_mobile_sprint = pressed


func set_mobile_vehicle_brake(pressed: bool) -> void:
	_mobile_brake = pressed
	if current_vehicle != null:
		current_vehicle.call("set_mobile_brake", pressed)


func enter_vehicle(vehicle: Node3D) -> void:
	if current_vehicle != null or not is_instance_valid(vehicle):
		return
	current_vehicle = vehicle
	_visual.visible = false
	$CollisionShape3D.set_deferred("disabled", true)
	set_physics_process(false)
	_camera_pivot.reparent(vehicle, false)
	_camera_pivot.position = Vector3(0.0, 2.5, 0.0)
	_camera_pivot.rotation = Vector3.ZERO
	vehicle.set("driver", self)
	vehicle.call("set_player_driven", true)
	vehicle.call("set_mobile_controls", _mobile_move, _mobile_active)
	vehicle.call("set_mobile_brake", _mobile_brake)


func exit_vehicle() -> void:
	if current_vehicle == null:
		return
	var vehicle := current_vehicle
	vehicle.call("set_player_driven", false)
	vehicle.set("driver", null)
	current_vehicle = null
	_camera_pivot.reparent(self, false)
	_camera_pivot.position = Vector3(0.0, 1.48, 0.0)
	_camera_pivot.rotation = Vector3.ZERO
	global_position = vehicle.global_position + vehicle.global_basis.x * 2.2 + Vector3.UP * 0.5
	_visual.visible = true
	$CollisionShape3D.set_deferred("disabled", false)
	set_physics_process(true)


func interact() -> void:
	if current_vehicle != null:
		exit_vehicle()
		return

	var nearest: Node3D
	var nearest_distance := 5.0
	for candidate in get_tree().get_nodes_in_group("drivable_vehicle"):
		if not candidate is Node3D:
			continue
		var distance := global_position.distance_to(candidate.global_position)
		if distance < nearest_distance:
			nearest = candidate
			nearest_distance = distance
	if nearest != null:
		enter_vehicle(nearest)
		return

	if global_position.distance_to(MissionManager.get_target_position()) < 7.0:
		MissionManager.complete_current()


func apply_damage(amount: float) -> void:
	_health = maxf(_health - amount, 0.0)
	if _health <= 0.0:
		_health = 100.0
		if current_vehicle != null:
			exit_vehicle()
		global_position = Vector3(15.0, 0.15, 30.0)
		WantedSystem.clear_wanted()


func _build_camera() -> void:
	_camera_pivot = Node3D.new()
	_camera_pivot.name = "CameraPivot"
	_camera_pivot.position = Vector3(0.0, 1.48, 0.0)
	add_child(_camera_pivot)

	var spring_arm := SpringArm3D.new()
	spring_arm.spring_length = 5.4
	spring_arm.margin = 0.25
	spring_arm.collision_mask = 1
	_camera_pivot.add_child(spring_arm)

	_camera = Camera3D.new()
	_camera.current = true
	_camera.fov = 72.0
	spring_arm.add_child(_camera)
	_camera.position.z = 0.35


func _build_visual() -> void:
	_visual = Node3D.new()
	_visual.name = "OriginalLowPolyCharacter"
	add_child(_visual)

	var shirt := _material(Color(0.08, 0.37, 0.38))
	var shorts := _material(Color(0.16, 0.2, 0.23))
	var skin := _material(Color(0.58, 0.37, 0.24))
	var hair := _material(Color(0.07, 0.055, 0.045))
	var shoes := _material(Color(0.1, 0.09, 0.08))

	_add_capsule(_visual, Vector3(0.0, 1.12, 0.0), 0.37, 0.76, shirt)
	_add_capsule(_visual, Vector3(0.0, 1.72, 0.0), 0.22, 0.42, skin)
	_add_sphere(_visual, Vector3(0.0, 1.76, -0.025), Vector3(1.0, 1.05, 1.0), hair)

	_left_leg = _add_limb(Vector3(-0.15, 0.7, 0.0), 0.12, 0.67, shorts, shoes)
	_right_leg = _add_limb(Vector3(0.15, 0.7, 0.0), 0.12, 0.67, shorts, shoes)
	_left_arm = _add_arm(Vector3(-0.42, 1.28, 0.0), skin, shirt)
	_right_arm = _add_arm(Vector3(0.42, 1.28, 0.0), skin, shirt)

	var belt := MeshInstance3D.new()
	var belt_mesh := CylinderMesh.new()
	belt_mesh.top_radius = 0.34
	belt_mesh.bottom_radius = 0.34
	belt_mesh.height = 0.08
	belt_mesh.radial_segments = 12
	belt.mesh = belt_mesh
	belt.position.y = 0.82
	belt.material_override = _material(Color(0.12, 0.13, 0.12))
	_visual.add_child(belt)


func _update_animation(delta: float, amount: float, speed: float) -> void:
	if amount > 0.05:
		_walk_phase += delta * (9.5 if speed == SPRINT_SPEED else 6.5)
	else:
		_walk_phase = lerpf(_walk_phase, 0.0, delta * 4.0)
	var swing := sin(_walk_phase) * 0.48 * amount
	_left_leg.rotation.x = swing
	_right_leg.rotation.x = -swing
	_left_arm.rotation.x = -swing * 0.65
	_right_arm.rotation.x = swing * 0.65
	if amount > 0.05:
		_visual.rotation.y = lerp_angle(_visual.rotation.y, atan2(-velocity.x, -velocity.z), delta * 10.0)


func _add_capsule(parent: Node3D, location: Vector3, radius: float, height: float, material: Material) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	var mesh := CapsuleMesh.new()
	mesh.radius = radius
	mesh.height = height
	mesh.radial_segments = 12
	mesh.rings = 5
	instance.mesh = mesh
	instance.position = location
	instance.material_override = material
	parent.add_child(instance)
	return instance


func _add_sphere(parent: Node3D, location: Vector3, scale: Vector3, material: Material) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = 0.2
	mesh.height = 0.4
	mesh.radial_segments = 12
	mesh.rings = 6
	instance.mesh = mesh
	instance.position = location
	instance.scale = scale
	instance.material_override = material
	parent.add_child(instance)
	return instance


func _add_limb(location: Vector3, radius: float, length: float, material: Material, shoe_material: Material) -> Node3D:
	var pivot := Node3D.new()
	pivot.position = location
	_visual.add_child(pivot)
	var limb := MeshInstance3D.new()
	var mesh := CapsuleMesh.new()
	mesh.radius = radius
	mesh.height = length
	mesh.radial_segments = 8
	mesh.rings = 4
	limb.mesh = mesh
	limb.position.y = -length * 0.4
	limb.material_override = material
	pivot.add_child(limb)
	var foot := MeshInstance3D.new()
	var foot_mesh := SphereMesh.new()
	foot_mesh.radius = radius * 1.35
	foot_mesh.height = radius * 2.2
	foot.mesh = foot_mesh
	foot.position = Vector3(0.0, -length * 0.88, -0.04)
	foot.material_override = shoe_material
	pivot.add_child(foot)
	return pivot


func _add_arm(location: Vector3, skin: Material, sleeve: Material) -> Node3D:
	var pivot := Node3D.new()
	pivot.position = location
	_visual.add_child(pivot)
	var upper := MeshInstance3D.new()
	var upper_mesh := CapsuleMesh.new()
	upper_mesh.radius = 0.105
	upper_mesh.height = 0.42
	upper_mesh.radial_segments = 8
	upper_mesh.rings = 4
	upper.mesh = upper_mesh
	upper.position.y = -0.18
	upper.material_override = sleeve
	pivot.add_child(upper)
	var forearm := MeshInstance3D.new()
	var forearm_mesh := CapsuleMesh.new()
	forearm_mesh.radius = 0.075
	forearm_mesh.height = 0.38
	forearm_mesh.radial_segments = 8
	forearm_mesh.rings = 4
	forearm.mesh = forearm_mesh
	forearm.position.y = -0.48
	forearm.material_override = skin
	pivot.add_child(forearm)
	return pivot


func _material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.82
	return material
