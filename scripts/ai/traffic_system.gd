extends Node3D
class_name TrafficSystem

const VehicleScene = preload("res://scenes/vehicle.tscn")
const PedestrianScene = preload("res://scenes/pedestrian.tscn")
const PoliceScene = preload("res://scenes/police.tscn")

var _police_units: Array[Node3D] = []
var _traffic_vehicles: Array[Node3D] = []
var _pedestrians: Array[Node3D] = []


func _ready() -> void:
	WantedSystem.wanted_changed.connect(_on_wanted_changed)
	_spawn_traffic()
	_spawn_pedestrians()
	_on_wanted_changed(WantedSystem.stars)


func _spawn_traffic() -> void:
	var types := ["taxi", "scooter", "sedan", "pickup", "motorcycle", "taxi"]
	var starts := [
		Vector3(-690, 0.2, -200), Vector3(-470, 0.2, 100), Vector3(-230, 0.2, -100),
		Vector3(20, 0.2, 200), Vector3(250, 0.2, -200), Vector3(500, 0.2, 100)
	]
	var loop_route: Array[Vector3] = [
		Vector3(-820, 0.0, -50), Vector3(-500, 0.0, -35),
		Vector3(-160, 0.0, -25), Vector3(180, 0.0, -18),
		Vector3(520, 0.0, -10), Vector3(820, 0.0, 0),
		Vector3(500, 0.0, 26), Vector3(160, 0.0, 18),
		Vector3(-180, 0.0, 10), Vector3(-520, 0.0, 0)
	]
	for index in starts.size():
		var vehicle := VehicleScene.instantiate() as VehicleController
		vehicle.vehicle_type = types[index]
		vehicle.max_speed = 10.0 if vehicle.vehicle_type in ["scooter", "motorcycle"] else 13.0
		add_child(vehicle)
		vehicle.global_position = starts[index]
		vehicle.set_route(loop_route)
		_traffic_vehicles.append(vehicle)

	var harbor_route: Array[Vector3] = [
		Vector3(900.0, 0.35, -130.0),
		Vector3(1110.0, 0.35, -80.0),
		Vector3(1150.0, 0.35, 120.0),
		Vector3(960.0, 0.35, 170.0)
	]
	for boat_index in 2:
		var boat := VehicleScene.instantiate() as VehicleController
		boat.vehicle_type = "dhoni" if boat_index == 0 else "speedboat"
		boat.max_speed = 8.0 if boat_index == 0 else 15.0
		add_child(boat)
		boat.global_position = Vector3(1010.0 + float(boat_index) * 26.0, 0.35, -20.0 + float(boat_index) * 34.0)
		boat.set_route(harbor_route)
		_traffic_vehicles.append(boat)


func _spawn_pedestrians() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 1904
	for index in 22:
		var pedestrian := PedestrianScene.instantiate() as PedestrianAgent
		add_child(pedestrian)
		pedestrian.global_position = Vector3(
			rng.randf_range(-720.0, 720.0),
			0.1,
			rng.randf_range(-250.0, 250.0)
		)
		_pedestrians.append(pedestrian)


func _on_wanted_changed(stars: int) -> void:
	while _police_units.size() < stars * 2:
		var previous_count := _police_units.size()
		_spawn_police()
		if _police_units.size() == previous_count:
			break
	while _police_units.size() > stars * 2:
		var officer: Node3D = _police_units.pop_back() as Node3D
		if is_instance_valid(officer):
			officer.queue_free()


func _spawn_police() -> void:
	var target: Node3D = WantedSystem.player as Node3D
	if not is_instance_valid(target):
		return
	var police_car := VehicleScene.instantiate() as VehicleController
	police_car.vehicle_type = "police"
	police_car.max_speed = 29.0
	add_child(police_car)
	var car_angle := randf() * TAU
	police_car.global_position = target.global_position + Vector3(cos(car_angle), 0.2, sin(car_angle)) * 38.0
	police_car.set_pursuit_target(target)
	_police_units.append(police_car)

	var officer := PoliceScene.instantiate() as PoliceAgent
	add_child(officer)
	var angle := randf() * TAU
	officer.global_position = target.global_position + Vector3(cos(angle), 0.2, sin(angle)) * 32.0
	officer.set_pursuit_target(target)
	_police_units.append(officer)
