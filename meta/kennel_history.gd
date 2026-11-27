extends RefCounted

const State = preload("res://meta/kennel_state.gd")
const Normal = preload("res://characters/normal_character_catalog.gd")
const Plain = preload("res://run/battle_result_data.gd")


static func calculate(snapshot: Dictionary) -> Dictionary:
	if not Plain.is_plain(snapshot) or snapshot.get("run_outcome") not in ["VICTORY", "RETREATED", "DEFEAT", "ABANDONED"] or not str(snapshot.get("configuration_error", "")).is_empty(): return {}
	if not snapshot.get("party_members") is Array or snapshot.party_members.is_empty() or not snapshot.get("run_diagnostics") is Dictionary: return {}
	var metrics: Variant = snapshot.run_diagnostics.get("member_metrics")
	if not metrics is Dictionary: return {}
	if not snapshot.get("completed_battles", []) is Array: return {}
	var result: Dictionary = {}
	var members: Dictionary = {}
	for entry: Variant in snapshot.party_members:
		if not entry is Dictionary: return {}
		var id: String = str(entry.get("run_member_id", ""))
		var template: String = str(entry.get("template_id", ""))
		if id.is_empty() or members.has(id) or not Normal.CHARACTERS.has(template): return {}
		members[id] = template
		if not result.has(template): result[template] = State.empty_history()
		var row: Dictionary = result[template]
		var values: Variant = metrics.get(id, {})
		if not values is Dictionary: return {}
		row.runs = 1
		for pair: Array in [["battles", "battles_participated"], ["damage_dealt", "damage_dealt"], ["damage_taken", "damage_taken"], ["healing_done", "healing_done"]]:
			var amount: Variant = values.get(pair[1], 0)
			if not State.number(amount): return {}
			row[pair[0]] += int(amount)
		if entry.get("is_alive", true) == false: row.deaths += 1
		if entry.get("departure_reason", "") == "DISMISSED": row.dismissed += 1
		if entry.get("departure_reason", "") == "FLED": row["fled"] = int(row.get("fled", 0)) + 1
	for battle: Variant in snapshot.get("completed_battles", []):
		if not battle is Dictionary: return {}
		if battle.get("result_type") != "VICTORY": continue
		if not battle.get("party_states", []) is Array: return {}
		var seen: Dictionary = {}
		for participant: Variant in battle.get("party_states", []):
			if not participant is Dictionary: return {}
			var id: String = str(participant.get("run_member_id", ""))
			if members.has(id) and not seen.has(id):
				result[members[id]].victories += 1
				seen[id] = true
	for row: Dictionary in result.values():
		if not State.valid_history(row): return {}
	return result

