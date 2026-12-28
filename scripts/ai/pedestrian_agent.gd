extends CharacterBody3D
class_name PedestrianAgent

var _target := Vector3.ZERO
var _health := 30.0
var _step_timer := 0.0
var _phase := 0.0
var _visual: Node3D
var _left_leg: Node3D
var _right_leg: Node3D


func _ready() -> void:
	add_to_group("pedestrian")
	_build_visual()
	_choose_target()


func _physics_process(delta: float) -> void:
	_step_timer -= delta
	if _step_timer <= 0.0 or global_position.distance_to(_target) < 1.2:
		_choose_target()
	var offset := _target - global_position
	offset.y = 0.0
	var direction := offset.normalized()
	velocity.x = direction.x * 1.15
	velocity.z = direction.z * 1.15
	if not is_on_floor():
		velocity.y -= 9.8 * delta
	move_and_slide()
	if direction.length() > 0.05:
		rotation.y = lerp_angle(rotation.y, atan2(-direction.x, -direction.z), delta * 3.5)
		_phase += delta * 5.0
		_left_leg.rotation.x = sin(_phase) * 0.28
		_right_leg.rotation.x = -sin(_phase) * 0.28


func take_hit() -> void:
	_health -= 30.0
	if _health <= 0.0:
		queue_free()


func _choose_target() -> void:
	_step_timer = randf_range(2.0, 6.0)
	_target = global_position + Vector3(randf_range(-20.0, 20.0), 0.0, randf_range(-20.0, 20.0))


func _build_visual() -> void:
	_visual = Node3D.new()
	add_child(_visual)
	var shirt := _material(Color(randf_range(0.15, 0.55), randf_range(0.2, 0.62), randf_range(0.2, 0.58)))
	var trousers := _material(Color(0.17, 0.2, 0.22))
	var skin := _material(Color(0.52, 0.34, 0.23))
	_add_capsule(Vector3(0.0, 1.05, 0.0), 0.32, 0.73, shirt)
	_add_sphere(Vector3(0.0, 1.68, 0.0), 0.2, skin)
	_left_leg = _add_leg(Vector3(-0.13, 0.67, 0.0), trousers)
	_right_leg = _add_leg(Vector3(0.13, 0.67, 0.0), trousers)
	_add_arm(Vector3(-0.35, 1.22, 0.0), shirt, skin)
	_add_arm(Vector3(0.35, 1.22, 0.0), shirt, skin)


func _add_capsule(position: Vector3, radius: float, height: float, material: Material) -> void:
	var mesh_instance := MeshInstance3D.new()
	var mesh := CapsuleMesh.new()
	mesh.radius = radius
	mesh.height = height
	mesh.radial_segments = 10
	mesh.rings = 4
	mesh_instance.mesh = mesh
	mesh_instance.position = position
	mesh_instance.material_override = material
	_visual.add_child(mesh_instance)


func _add_sphere(position: Vector3, radius: float, material: Material) -> void:
	var mesh_instance := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = 10
	mesh.rings = 5
	mesh_instance.mesh = mesh
	mesh_instance.position = position
	mesh_instance.material_override = material
	_visual.add_child(mesh_instance)


func _add_leg(position: Vector3, material: Material) -> Node3D:
	var pivot := Node3D.new()
	pivot.position = position
	_visual.add_child(pivot)
	var mesh_instance := MeshInstance3D.new()
	var mesh := CapsuleMesh.new()
	mesh.radius = 0.11
	mesh.height = 0.62
	mesh.radial_segments = 8
	mesh.rings = 4
	mesh_instance.mesh = mesh
	mesh_instance.position.y = -0.31
	mesh_instance.material_override = material
	pivot.add_child(mesh_instance)
	return pivot


func _add_arm(position: Vector3, sleeve: Material, skin: Material) -> void:
	var mesh_instance := MeshInstance3D.new()
	var mesh := CapsuleMesh.new()
	mesh.radius = 0.085
	mesh.height = 0.55
	mesh.radial_segments = 8
	mesh.rings = 4
	mesh_instance.mesh = mesh
	mesh_instance.position = position + Vector3.DOWN * 0.17
	mesh_instance.material_override = sleeve
	_visual.add_child(mesh_instance)
	var hand := MeshInstance3D.new()
	var hand_mesh := SphereMesh.new()
	hand_mesh.radius = 0.075
	hand_mesh.height = 0.15
	hand.mesh = hand_mesh
	hand.position = position + Vector3.DOWN * 0.52
	hand.material_override = skin
	_visual.add_child(hand)


func _material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.84
	return material
