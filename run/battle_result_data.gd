extends RefCounted

var result_type: String = ""
var encounter_id: String = ""
var round_count: int = 0
var party_states: Array[Dictionary] = []
var surviving_party_states: Array[Dictionary] = []
var dead_run_member_ids: Array[String] = []
var fled_run_member_ids: Array[String] = []
var combat_diagnostics_snapshot: Dictionary = {}
var configuration_error: String = ""
var debug_assisted: bool = false
var debug_clear_used: bool = false
var debug_enemies_cleared: int = 0
var mechanic_result: Dictionary = {}
var rescue_result: Dictionary = {}


func export_data() -> Dictionary:
	var data: Dictionary = copy_plain({
		"result_type": result_type, "encounter_id": encounter_id, "round_count": round_count,
		"party_states": party_states.duplicate(true),
		"surviving_party_states": surviving_party_states.duplicate(true),
		"dead_run_member_ids": dead_run_member_ids.duplicate(),
		"combat_diagnostics_snapshot": combat_diagnostics_snapshot.duplicate(true),
		"configuration_error": configuration_error,
		"debug_assisted": debug_assisted, "debug_clear_used": debug_clear_used,
		"debug_enemies_cleared": debug_enemies_cleared,
	})
	if not fled_run_member_ids.is_empty(): data["fled_run_member_ids"] = fled_run_member_ids.duplicate()
	if not rescue_result.is_empty(): data["rescue_result"] = copy_plain(rescue_result)
	if not mechanic_result.is_empty(): data["mechanic_result"] = copy_plain(mechanic_result)
	return data


static func copy_plain(value: Variant) -> Variant:
	if value is Dictionary:
		var copied: Dictionary = {}
		for key: Variant in value: copied[copy_plain(key)] = copy_plain(value[key])
		return copied
	if value is Array:
		var copied: Array = []
		for item: Variant in value: copied.append(copy_plain(item))
		return copied
	if value is Vector2i or value is Vector2: return [value.x, value.y]
	if value is StringName: return String(value)
	return value


static func is_plain(value: Variant) -> bool:
	if value is Dictionary:
		for key: Variant in value:
			if not is_plain(key) or not is_plain(value[key]): return false
		return true
	if value is Array:
		for item: Variant in value:
			if not is_plain(item): return false
		return true
	return typeof(value) in [TYPE_NIL, TYPE_BOOL, TYPE_INT, TYPE_FLOAT, TYPE_STRING]
