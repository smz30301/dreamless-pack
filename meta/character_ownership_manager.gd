extends RefCounted

const Kennel = preload("res://meta/kennel_state.gd")
const History = preload("res://meta/kennel_history.gd")
const Store = preload("res://meta/meta_store.gd")
const Normal = preload("res://characters/normal_character_catalog.gd")
const Plain = preload("res://run/battle_result_data.gd")
const Individuals = preload("res://meta/persistent_dog_service.gd")
const INITIAL_CHARACTERS: Array[String] = ["DOG_A", "DOG_B"]
var store: Store
var error_message: String = ""


func _init(meta_store: Store) -> void:
	store = meta_store


func open() -> bool:
	error_message = ""
	if not store.load_state():
		error_message = store.error_message
		return false
	if store.state.data.kennel_data.initialized and (store.state.data.meta_version < 2 or store.state.data.kennel_data.get("individuals_initialized", false)):
		return true
	var candidate: Dictionary = store.state.export_data()
	if not candidate.kennel_data.initialized:
		for id: String in INITIAL_CHARACTERS: _add(candidate.kennel_data, id)
		candidate.kennel_data.initialized = true
	if candidate.meta_version >= 2:
		error_message = Individuals.ensure_initialized(candidate.kennel_data)
		if not error_message.is_empty(): return false
	return true if candidate == store.state.export_data() else _save(candidate)


func state_data() -> Dictionary:
	return store.state.data.kennel_data.duplicate(true)


func owns(id: String) -> bool:
	return Normal.CHARACTERS.has(id) and store.state.data.kennel_data.owned_characters.has(id)


func available_characters() -> Array[String]:
	var result: Array[String] = []
	for id: String in store.state.data.kennel_data.owned_characters:
		if Normal.CHARACTERS.has(id): result.append(id)
	result.sort()
	return result


func history(id: String) -> Dictionary:
	return store.state.data.kennel_data.character_history.get(id, Kennel.empty_history()).duplicate(true)


func get_individuals() -> Dictionary:
	return store.state.data.kennel_data.get("persistent_dogs", {}).duplicate(true)


func get_individual(id: String) -> Dictionary:
	return Individuals.get_dog(store.state.data.kennel_data, id)


func eligible_individual_ids() -> Array[String]:
	return Individuals.eligible_ids(store.state.data.kennel_data)


func rename_individual(id: String, display_name: String) -> bool:
	if not open() or store.state.data.meta_version < 2: return false
	var candidate: Dictionary = store.state.export_data()
	error_message = Individuals.rename(candidate.kennel_data, id, display_name)
	return false if not error_message.is_empty() else _save(candidate)


func ensure_departure_roster() -> bool:
	if not open(): return false
	if store.state.data.meta_version < 2: return true
	if Individuals.eligible_ids(store.state.data.kennel_data).size() >= 2: return true
	var candidate: Dictionary = store.state.export_data()
	error_message = Individuals.ensure_minimum_departure(candidate.kennel_data)
	if not error_message.is_empty(): return false
	return true if candidate == store.state.export_data() else _save(candidate)


func individual_begin(token: String, ids: Array) -> bool:
	if not open(): return false
	if store.state.data.meta_version < 2: return true
	var candidate: Dictionary = store.state.export_data()
	error_message = Individuals.begin_run(candidate.kennel_data, token, ids)
	if not error_message.is_empty(): return false
	return true if candidate == store.state.export_data() else _save(candidate)


func individual_checkpoint(token: String, run: Dictionary, battle: Dictionary = {}) -> bool:
	if not open(): return false
	if store.state.data.meta_version < 2: return true
	var candidate: Dictionary = store.state.export_data()
	error_message = Individuals.apply_run_checkpoint(candidate.kennel_data, token, run, battle)
	if not error_message.is_empty(): return false
	return true if candidate == store.state.export_data() else _save(candidate)


func individual_finish(token: String, run: Dictionary) -> bool:
	if not open(): return false
	if store.state.data.meta_version < 2: return true
	var candidate: Dictionary = store.state.export_data()
	error_message = Individuals.finish_run(candidate.kennel_data, token, run)
	if not error_message.is_empty(): return false
	return true if candidate == store.state.export_data() else _save(candidate)


func individual_restore_error(token: String, run: Dictionary, battle: Dictionary = {}) -> String:
	if not open(): return error_message
	if store.state.data.meta_version < 2: return ""
	return Individuals.restore_error(state_data(), token, run, battle)


func add_character(id: String) -> bool:
	if not Normal.CHARACTERS.has(id):
		error_message = "只能添加现有普通角色模板。"
		return false
	if not open(): return false
	if owns(id): return true
	var candidate: Dictionary = store.state.export_data()
	_add(candidate.kennel_data, id)
	return _save(candidate)


func remove_character(id: String) -> bool:
	if not open(): return false
	if not owns(id):
		error_message = "犬舍尚未拥有该角色。"
		return false
	var candidate: Dictionary = store.state.export_data()
	candidate.kennel_data.owned_characters.erase(id)
	return _save(candidate)


func sync_recruitments(token: String, snapshot: Dictionary) -> bool:
	if token.is_empty() or not Plain.is_plain(snapshot): return false
	if not open(): return false
	var candidate: Dictionary = store.state.export_data()
	var before: Dictionary = candidate.kennel_data.duplicate(true)
	if not _sync(candidate.kennel_data, token, snapshot): return false
	return true if candidate.kennel_data == before else _save(candidate)


func commit_run(token: String, snapshot: Dictionary) -> bool:
	if token.is_empty(): return false
	if not open(): return false
	if store.state.data.kennel_data.processed_runs.has(token): return true
	var increments: Dictionary = History.calculate(snapshot)
	if increments.is_empty():
		error_message = "Run 尚未结束或角色历史数据无效。"
		return false
	var candidate: Dictionary = store.state.export_data()
	var kennel: Dictionary = candidate.kennel_data
	if not _sync(kennel, token, snapshot): return false
	if candidate.meta_version >= 2:
		error_message = Individuals.finish_run(kennel, token, snapshot)
		if not error_message.is_empty(): return false
	for id: String in increments:
		if not kennel.character_history.has(id): kennel.character_history[id] = Kennel.empty_history()
		for key: String in Kennel.HISTORY_KEYS: kennel.character_history[id][key] += increments[id][key]
		if increments[id].has("fled"): kennel.character_history[id]["fled"] = int(kennel.character_history[id].get("fled", 0)) + int(increments[id].fled)
	kennel.processed_runs[token] = {"run_id": str(snapshot.get("run_id", "")), "run_outcome": snapshot.run_outcome,
		"debug_assisted": bool(snapshot.get("debug_assisted", false)), "history": increments.duplicate(true)}
	return _save(candidate)


func _sync(kennel: Dictionary, token: String, snapshot: Dictionary) -> bool:
	if not snapshot.get("recruit_offer_history", []) is Array or not snapshot.get("recruitment_history", []) is Array: return false
	for offer: Variant in snapshot.get("recruit_offer_history", []):
		if not offer is Dictionary or not offer.get("plan", {}) is Dictionary: return false
		if not offer.get("plan", {}).get("candidates", []) is Array: return false
		for row: Variant in offer.get("plan", {}).get("candidates", []):
			if not row is Dictionary: return false
			var id: String = str(row.get("template_id", ""))
			if Normal.CHARACTERS.has(id) and not kennel.discovered_characters.has(id): kennel.discovered_characters.append(id)
	for entry: Variant in snapshot.get("recruitment_history", []):
		if not entry is Dictionary: return false
		if entry.get("type") not in ["RECRUIT", "REPLACE"]: continue
		var node: String = str(entry.get("node_id", ""))
		var member: String = str(entry.get("run_member_id", ""))
		if not entry.get("candidate") is Dictionary: return false
		var id: String = str(entry.candidate.get("template_id", ""))
		if node.is_empty() or member.is_empty() or not Normal.CHARACTERS.has(id):
			error_message = "招募同步数据无效。"
			return false
		if not kennel.processed_recruitments.has(token): kennel.processed_recruitments[token] = {}
		if kennel.processed_recruitments[token].has(node): continue
		_add(kennel, id)
		kennel.processed_recruitments[token][node] = member
	return true


static func _add(kennel: Dictionary, id: String) -> void:
	if not kennel.owned_characters.has(id): kennel.owned_characters.append(id)
	if not kennel.discovered_characters.has(id): kennel.discovered_characters.append(id)
	if not kennel.character_history.has(id): kennel.character_history[id] = Kennel.empty_history()


func _save(candidate: Dictionary) -> bool:
	candidate.revision += 1
	if store.save_data(candidate):
		error_message = ""
		return true
	error_message = store.error_message
	return false

