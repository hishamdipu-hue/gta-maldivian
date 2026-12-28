extends Node

signal wanted_changed(stars: int)

var stars := 0
var player: Node3D
var _decay_remaining := 0.0


func report_crime(amount: int = 1) -> void:
	stars = clampi(stars + maxi(amount, 1), 0, 5)
	_decay_remaining = 55.0
	wanted_changed.emit(stars)


func clear_wanted() -> void:
	if stars == 0:
		return
	stars = 0
	_decay_remaining = 0.0
	wanted_changed.emit(stars)


func get_stars_text() -> String:
	if stars == 0:
		return "NONE"
	var icons := ""
	for index in stars:
		icons += "* "
	return "[" + icons.strip_edges() + "]"


func _process(delta: float) -> void:
	if stars <= 0:
		return
	if is_instance_valid(player):
		var active_actor := player
		var occupied_vehicle = player.get("current_vehicle")
		if occupied_vehicle is Node3D:
			active_actor = occupied_vehicle
		for officer in get_tree().get_nodes_in_group("police"):
			if is_instance_valid(officer) and officer.global_position.distance_to(active_actor.global_position) < 28.0:
				_decay_remaining = maxf(_decay_remaining, 3.0)
				return
	_decay_remaining -= delta
	if _decay_remaining <= 0.0:
		stars -= 1
		_decay_remaining = 35.0
		wanted_changed.emit(stars)
