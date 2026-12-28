extends Node

signal mission_changed(title: String, index: int, total: int, cash: int)
signal mission_completed(title: String, reward: int)

const MISSIONS := [
	{"title": "Deliver the market parcel", "target": Vector3(-420.0, 0.0, -52.0), "reward": 250},
	{"title": "Pick up a passenger at the ferry", "target": Vector3(830.0, 0.0, 8.0), "reward": 400},
	{"title": "Reach the harbor lookout", "target": Vector3(700.0, 0.0, 210.0), "reward": 550}
]

var current_index := 0
var cash := 0


func get_target_position() -> Vector3:
	if current_index >= MISSIONS.size():
		return Vector3.ZERO
	return MISSIONS[current_index]["target"]


func get_current_title() -> String:
	if current_index >= MISSIONS.size():
		return "All contracts complete"
	return MISSIONS[current_index]["title"]


func complete_current() -> void:
	if current_index >= MISSIONS.size():
		return
	var mission: Dictionary = MISSIONS[current_index]
	var title := str(mission["title"])
	var reward := int(mission["reward"])
	cash += reward
	current_index += 1
	mission_completed.emit(title, reward)
	mission_changed.emit(get_current_title(), current_index, MISSIONS.size(), cash)


func set_progress(index: int, saved_cash: int) -> void:
	current_index = clampi(index, 0, MISSIONS.size())
	cash = maxi(saved_cash, 0)
	mission_changed.emit(get_current_title(), current_index, MISSIONS.size(), cash)


func _ready() -> void:
	mission_changed.emit(get_current_title(), current_index, MISSIONS.size(), cash)
