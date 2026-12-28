extends Node3D

const CityScript = preload("res://scripts/world/male_city.gd")
const PlayerScene = preload("res://scenes/player.tscn")
const TrafficScript = preload("res://scripts/ai/traffic_system.gd")
const HudScene = preload("res://scenes/touch_hud.tscn")

var _player: PlayerController
var _traffic: TrafficSystem
var _hud: MobileControls
var _mission_marker: MeshInstance3D
var _marker_time := 0.0
var _save_message_time := 0.0
var _save_message := ""


func _ready() -> void:
	_setup_input_map()
	_create_environment()

	var city := CityScript.new()
	city.name = "MaleCity"
	add_child(city)

	_player = PlayerScene.instantiate() as PlayerController
	_player.position = Vector3(15.0, 0.15, 30.0)
	add_child(_player)
	WantedSystem.player = _player

	var saved := SaveManager.load_game()
	if not saved.is_empty():
		_player.global_position = saved.get("position", _player.global_position)
		MissionManager.set_progress(saved.get("mission_index", 0), saved.get("cash", 0))
		WantedSystem.stars = clampi(saved.get("wanted_stars", 0), 0, 5)

	_traffic = TrafficScript.new()
	_traffic.name = "TrafficAndPedestrians"
	add_child(_traffic)

	_create_mission_marker()
	MissionManager.mission_changed.connect(_on_mission_changed)
	MissionManager.mission_completed.connect(_on_mission_completed)
	WantedSystem.wanted_changed.connect(_on_wanted_changed)

	_hud = HudScene.instantiate() as MobileControls
	add_child(_hud)
	_hud.move_changed.connect(_player.set_mobile_move)
	_hud.look_changed.connect(_player.apply_look)
	_hud.sprint_changed.connect(_player.set_mobile_sprint)
	_hud.brake_changed.connect(_player.set_mobile_vehicle_brake)
	_hud.interact_pressed.connect(_player.interact)
	_hud.lights_pressed.connect(_toggle_vehicle_lights)
	_hud.save_pressed.connect(_save_game)
	_update_hud()
	_update_marker()


func _process(delta: float) -> void:
	_marker_time += delta
	_save_message_time = maxf(_save_message_time - delta, 0.0)
	if is_instance_valid(_mission_marker):
		_mission_marker.rotation.y += delta * 0.8
		_mission_marker.position.y = 1.25 + sin(_marker_time * 2.2) * 0.12
	var actor: Node3D = _player.current_vehicle if _player.current_vehicle != null else _player
	if MissionManager.current_index < MissionManager.MISSIONS.size():
		if actor.global_position.distance_to(MissionManager.get_target_position()) < 5.0:
			MissionManager.complete_current()
	if _save_message_time > 0.0 and is_instance_valid(_hud):
		_hud.set_status_message(_save_message)
	elif is_instance_valid(_hud):
		_update_hud()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and not OS.has_feature("mobile"):
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if event.is_action_pressed("ui_cancel"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if event.is_action_pressed("save_game"):
		_save_game()
	if event.is_action_pressed("toggle_headlights"):
		_toggle_vehicle_lights()


func _setup_input_map() -> void:
	_add_key_action("move_forward", KEY_W)
	_add_key_action("move_back", KEY_S)
	_add_key_action("move_left", KEY_A)
	_add_key_action("move_right", KEY_D)
	_add_key_action("sprint", KEY_SHIFT)
	_add_key_action("jump", KEY_SPACE)
	_add_key_action("interact", KEY_E)
	_add_key_action("accelerate", KEY_W)
	_add_key_action("reverse", KEY_S)
	_add_key_action("steer_left", KEY_A)
	_add_key_action("steer_right", KEY_D)
	_add_key_action("vehicle_brake", KEY_SPACE)
	_add_key_action("save_game", KEY_F5)
	_add_key_action("toggle_headlights", KEY_F)


func _add_key_action(action_name: String, keycode: int) -> void:
	if not InputMap.has_action(action_name):
		InputMap.add_action(action_name)
	var key_event := InputEventKey.new()
	key_event.physical_keycode = keycode
	InputMap.action_add_event(action_name, key_event)


func _create_environment() -> void:
	var world_environment := WorldEnvironment.new()
	var environment := Environment.new()
	environment.background_mode = Environment.BG_SKY
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	environment.ambient_light_energy = 0.72
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	environment.fog_enabled = true
	environment.fog_light_color = Color(0.74, 0.79, 0.76)
	environment.fog_density = 0.001
	var sky := Sky.new()
	var sky_material := ProceduralSkyMaterial.new()
	sky_material.sky_top_color = Color(0.12, 0.31, 0.46)
	sky_material.sky_horizon_color = Color(0.84, 0.57, 0.36)
	sky_material.ground_bottom_color = Color(0.12, 0.18, 0.19)
	sky_material.ground_horizon_color = Color(0.63, 0.49, 0.36)
	sky.sky_material = sky_material
	environment.sky = sky
	world_environment.environment = environment
	add_child(world_environment)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-31.0, -28.0, 0.0)
	sun.light_color = Color(1.0, 0.77, 0.56)
	sun.light_energy = 1.35
	sun.shadow_enabled = true
	add_child(sun)


func _create_mission_marker() -> void:
	_mission_marker = MeshInstance3D.new()
	var ring := TorusMesh.new()
	ring.inner_radius = 1.3
	ring.outer_radius = 1.65
	ring.rings = 12
	ring.ring_segments = 32
	_mission_marker.mesh = ring
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.98, 0.64, 0.16)
	material.emission_enabled = true
	material.emission = Color(0.98, 0.35, 0.06)
	material.emission_energy_multiplier = 1.5
	_mission_marker.material_override = material
	add_child(_mission_marker)
	_update_marker()


func _update_marker() -> void:
	if not is_instance_valid(_mission_marker):
		return
	_mission_marker.global_position = MissionManager.get_target_position() + Vector3.UP * 1.2
	_mission_marker.visible = MissionManager.current_index < MissionManager.MISSIONS.size()


func _on_mission_changed(_title: String, _index: int, _total: int, _cash: int) -> void:
	_update_marker()
	_update_hud()


func _on_mission_completed(title: String, reward: int) -> void:
	_save_message = "%s complete  +MVR %d" % [title, reward]
	_save_message_time = 4.0
	_update_hud()


func _on_wanted_changed(_stars: int) -> void:
	_update_hud()


func _update_hud() -> void:
	if is_instance_valid(_hud):
		_hud.set_mission_status(
			MissionManager.get_current_title(),
			MissionManager.current_index,
			MissionManager.MISSIONS.size(),
			MissionManager.cash,
			_save_message if _save_message_time > 0.0 else ""
		)


func _toggle_vehicle_lights() -> void:
	if _player.current_vehicle != null:
		_player.current_vehicle.call("toggle_headlights")


func _save_game() -> void:
	var result: Error = SaveManager.save_game()
	if result == OK:
		_save_message = "Progress saved"
	else:
		_save_message = "Save failed: %s" % error_string(result)
	_save_message_time = 3.0
	_update_hud()
