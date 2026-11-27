extends RefCounted

const Generator = preload("res://characters/normal_stat_generator.gd")
const Record = preload("res://meta/persistent_dog_record.gd")
const EVENTS_PER_OPPORTUNITY: int = 1


static func decorate(state: RefCounted, plan: Dictionary) -> void:
	if not state.uses_individuals(): return
	var missing: Dictionary = state.content_snapshot().get("missing_dogs", {})
	var recovered: Dictionary = {}
	for event: Dictionary in state.event_history:
		var row: Dictionary = event.get("missing_recovery", {})
		if not row.is_empty(): recovered[row.persistent_dog_id] = true
	var ids: Array = []
	for id: String in missing:
		if not recovered.has(id) and missing[id].life_status == "MISSING" and Record.validate(missing[id]).is_empty(): ids.append(id)
	if ids.is_empty(): return
	ids.sort()
	var rng := RandomNumberGenerator.new()
	rng.seed = Generator.derive_seed(state.run_seed, "MISSING_FIND:" + state.individual_run_token + ":" + plan.node_id)
	var id: String = ids[rng.randi_range(0, ids.size() - 1)]
	var dog: Dictionary = missing[id]
	plan["missing_dog_id"] = id
	plan["missing_receipt_id"] = dog.missing_record.receipt_id
	plan.choices.append({"id": "FIND_MISSING", "title": "寻找失踪伙伴", "description": "循着足迹寻找%s；找回原个体后送回犬舍，需休整一场有效冒险。不会加入本次队伍，也不会重抽属性。" % dog.display_name,
		"food_result": 0, "currency_result": 0, "stress_result": 0})


static func receipt(state: RefCounted, plan: Dictionary) -> Dictionary:
	if not plan.has("missing_dog_id") or not state.uses_individuals(): return {}
	var dog: Dictionary = state.content_snapshot().get("missing_dogs", {}).get(plan.missing_dog_id, {})
	if dog.is_empty() or dog.life_status != "MISSING" or dog.missing_record.receipt_id != plan.missing_receipt_id: return {}
	return {"persistent_dog_id": dog.persistent_dog_id, "missing_receipt_id": plan.missing_receipt_id,
		"receipt_id": "FIND:" + state.individual_run_token + ":" + plan.node_id}
