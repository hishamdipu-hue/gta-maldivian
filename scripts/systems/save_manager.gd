extends Node

const SAVE_PATH := "user://maldivian_progress.cfg"


func save_game() -> Error:
	var config := ConfigFile.new()
	var player := get_tree().get_first_node_in_group("player") as Node3D
	var saved_position := player.global_position if is_instance_valid(player) else Vector3.ZERO
	if is_instance_valid(player) and player.get("current_vehicle") != null:
		var vehicle = player.get("current_vehicle")
		if is_instance_valid(vehicle):
			saved_position = vehicle.global_position

	config.set_value("progress", "mission_index", MissionManager.current_index)
	config.set_value("progress", "cash", MissionManager.cash)
	config.set_value("player", "position", saved_position)
	config.set_value("world", "wanted_stars", WantedSystem.stars)
	return config.save(SAVE_PATH)


func load_game() -> Dictionary:
	var config := ConfigFile.new()
	var error := config.load(SAVE_PATH)
	if error != OK:
		return {}
	return {
		"mission_index": int(config.get_value("progress", "mission_index", 0)),
		"cash": int(config.get_value("progress", "cash", 0)),
		"position": config.get_value("player", "position", Vector3.ZERO),
		"wanted_stars": int(config.get_value("world", "wanted_stars", 0))
	}
