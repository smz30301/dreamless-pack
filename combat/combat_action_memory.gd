extends RefCounted
## 实际行动才记录；每个单位拥有自己的实例。

var active_move_hexes_this_turn: int = 0
var used_card_this_turn: bool = false
var used_active_skill_this_turn: bool = false
var last_active_skill_family: int = -1
var forced_move_events_this_round: int = 0
var forced_move_source_ids_this_round: Array[String] = []


func reset_own_turn() -> void:
	active_move_hexes_this_turn = 0
	used_card_this_turn = false
	used_active_skill_this_turn = false
	last_active_skill_family = -1


func reset_round() -> void:
	forced_move_events_this_round = 0
	forced_move_source_ids_this_round.clear()


func reset_all() -> void:
	reset_own_turn()
	reset_round()


func record_active_move(hexes: int) -> void:
	active_move_hexes_this_turn += maxi(0, hexes)


func record_card() -> void:
	used_card_this_turn = true


func record_active_skill(family: int) -> void:
	used_active_skill_this_turn = true
	last_active_skill_family = family


func record_forced_move(source_id: String) -> void:
	forced_move_events_this_round += 1
	forced_move_source_ids_this_round.append(source_id)


func snapshot() -> Dictionary:
	return {
		"active_move_hexes_this_turn": active_move_hexes_this_turn,
		"used_card_this_turn": used_card_this_turn,
		"used_active_skill_this_turn": used_active_skill_this_turn,
		"last_active_skill_family": last_active_skill_family,
		"forced_move_events_this_round": forced_move_events_this_round,
		"forced_move_source_ids_this_round": forced_move_source_ids_this_round.duplicate(),
	}
