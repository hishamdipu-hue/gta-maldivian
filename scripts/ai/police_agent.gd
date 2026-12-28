extends CharacterBody3D
class_name PoliceAgent

var target: Node3D
var _visual: Node3D
var _damage_cooldown := 0.0


func _ready() -> void:
	add_to_group("police")
	_build_visual()


func _physics_process(delta: float) -> void:
	_damage_cooldown = maxf(_damage_cooldown - delta, 0.0)
	if not is_instance_valid(target):
		return
	var chase_target := target
	var occupied_vehicle = target.get("current_vehicle")
	if occupied_vehicle is Node3D:
		chase_target = occupied_vehicle
	var offset := chase_target.global_position - global_position
	offset.y = 0.0
	var direction := offset.normalized()
	velocity.x = direction.x * 4.8
	velocity.z = direction.z * 4.8
	if not is_on_floor():
		velocity.y -= 9.8 * delta
	move_and_slide()
	if direction.length() > 0.05:
		rotation.y = lerp_angle(rotation.y, atan2(-direction.x, -direction.z), delta * 5.0)
	if offset.length() < 2.2 and _damage_cooldown == 0.0 and chase_target.has_method("apply_damage"):
		chase_target.call("apply_damage", 8.0)
		_damage_cooldown = 1.25


func set_pursuit_target(value: Node3D) -> void:
	target = value


func _build_visual() -> void:
	_visual = Node3D.new()
	add_child(_visual)
	_add_capsule(Vector3(0.0, 1.05, 0.0), 0.34, 0.76, Color(0.035, 0.08, 0.15))
	_add_sphere(Vector3(0.0, 1.68, 0.0), 0.2, Color(0.38, 0.25, 0.18))
	_add_capsule(Vector3(0.0, 1.48, 0.0), 0.22, 0.12, Color(0.03, 0.055, 0.08))
	_add_box(Vector3(0.0, 1.05, -0.22), Vector3(0.2, 0.1, 0.035), Color(0.8, 0.035, 0.02))


func _add_capsule(position: Vector3, radius: float, height: float, color: Color) -> void:
	var mesh_instance := MeshInstance3D.new()
	var mesh := CapsuleMesh.new()
	mesh.radius = radius
	mesh.height = height
	mesh.radial_segments = 10
	mesh.rings = 4
	mesh_instance.mesh = mesh
	mesh_instance.position = position
	mesh_instance.material_override = _material(color)
	_visual.add_child(mesh_instance)


func _add_sphere(position: Vector3, radius: float, color: Color) -> void:
	var mesh_instance := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = 10
	mesh.rings = 5
	mesh_instance.mesh = mesh
	mesh_instance.position = position
	mesh_instance.material_override = _material(color)
	_visual.add_child(mesh_instance)


func _add_box(position: Vector3, size: Vector3, color: Color) -> void:
	var mesh_instance := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh_instance.mesh = mesh
	mesh_instance.position = position
	mesh_instance.material_override = _material(color)
	_visual.add_child(mesh_instance)


func _material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.8
	return material
