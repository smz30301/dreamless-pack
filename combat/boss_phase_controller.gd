extends RefCounted

var current_phase: int = 1
var max_phase: int = 2
var phase_hp_ratio: float = 0.5
var trigger_state: Dictionary = {}
var defeated: bool = false


func _init(config: Dictionary = {}) -> void:
	max_phase = int(config.get("max_phase", 2))
	phase_hp_ratio = float(config.get("phase_hp_ratio", 0.5))


func update(hp: int, max_hp: int) -> bool:
	if defeated or hp <= 0 or max_hp <= 0 or current_phase >= max_phase: return false
	if float(hp) / max_hp > phase_hp_ratio or trigger_state.has("HALF_HP"): return false
	trigger_state["HALF_HP"] = {"hp": hp, "max_hp": max_hp}
	current_phase += 1
	return true


func export_data() -> Dictionary:
	return {"current_phase": current_phase, "max_phase": max_phase, "trigger_state": trigger_state.duplicate(true), "defeated": defeated}
