extends RefCounted

const VERSION: int = 2
const LEGACY_VERSION: int = 1
const Dog = preload("res://meta/persistent_dog_record.gd")
const MAX_NUMBER: int = 9007199254740991
const HISTORY_KEYS: Array[String] = ["runs", "battles", "damage_dealt", "damage_taken", "healing_done", "victories", "deaths", "dismissed"]
var data: Dictionary = defaults()
var validation_error: String = ""


static func defaults(individual_mode: bool = false) -> Dictionary:
	var result: Dictionary = {"kennel_version": VERSION if individual_mode else LEGACY_VERSION, "initialized": false, "members": [], "owned_characters": [],
		"discovered_characters": [], "unlocked_characters": [], "character_history": {},
		"processed_runs": {}, "processed_recruitments": {}}
	if individual_mode:
		result.merge({"individuals_initialized": false, "profile_namespace": "", "individual_sequence": 0,
			"shelter_sequence": 0, "persistent_dogs": {}, "individual_receipts": {}, "individual_runs": {}})
	return result


static func empty_history() -> Dictionary:
	var result: Dictionary = {}
	for key: String in HISTORY_KEYS: result[key] = 0
	return result


func import_data(raw: Variant) -> bool:
	validation_error = "犬舍数据格式无效。"
	if not raw is Dictionary or not _plain(raw): return false
	var candidate: Dictionary = raw.duplicate(true)
	var individual_mode: bool = candidate.get("kennel_version", LEGACY_VERSION) == VERSION
	var template: Dictionary = defaults(individual_mode)
	if individual_mode:
		for key: Variant in candidate:
			if not template.has(key): return false
		for key: String in template:
			if not candidate.has(key): return false
	for key: String in template:
		if not candidate.has(key): candidate[key] = template[key]
	if candidate.kennel_version not in [LEGACY_VERSION, VERSION]:
		validation_error = "犬舍存档版本不受支持；原文件已保留，禁止覆盖。"
		return false
	if not candidate.initialized is bool or not candidate.members is Array: return false
	for key: String in ["owned_characters", "discovered_characters", "unlocked_characters"]:
		if not _ids(candidate[key]): return false
	for id: String in candidate.owned_characters:
		if not candidate.discovered_characters.has(id): return false
	if not candidate.character_history is Dictionary or not candidate.processed_runs is Dictionary or not candidate.processed_recruitments is Dictionary: return false
	for id: Variant in candidate.character_history:
		if not id is String or id.is_empty() or not candidate.character_history[id] is Dictionary: return false
		var row: Dictionary = candidate.character_history[id]
		for key: String in HISTORY_KEYS:
			if not row.has(key): row[key] = 0
		if not valid_history(row): return false
	for token: Variant in candidate.processed_runs:
		if not token is String or token.is_empty(): return false
		var receipt: Variant = candidate.processed_runs[token]
		if not receipt is Dictionary or not receipt.get("run_id") is String or receipt.get("run_outcome") not in ["VICTORY", "RETREATED", "DEFEAT", "ABANDONED"] or not receipt.get("debug_assisted") is bool or not receipt.get("history") is Dictionary: return false
		for id: Variant in receipt.history:
			if not id is String or id.is_empty() or not valid_history(receipt.history[id]): return false
	for token: Variant in candidate.processed_recruitments:
		if not token is String or token.is_empty() or not candidate.processed_recruitments[token] is Dictionary: return false
		for node: Variant in candidate.processed_recruitments[token]:
			if not node is String or node.is_empty() or not candidate.processed_recruitments[token][node] is String or candidate.processed_recruitments[token][node].is_empty(): return false
	if individual_mode:
		var error := validate_individuals(candidate)
		if not error.is_empty(): validation_error = error; return false
	data = candidate
	validation_error = ""
	return true


static func validate_individuals(kennel: Dictionary) -> String:
	if not kennel.individuals_initialized is bool or not kennel.profile_namespace is String or kennel.profile_namespace.length() > 128: return "永久犬舍初始化标记或身份域无效。"
	for key: String in ["individual_sequence", "shelter_sequence"]:
		if not number(kennel[key]): return "永久犬舍序号无效。"
	for key: String in ["persistent_dogs", "individual_receipts", "individual_runs"]:
		if not kennel[key] is Dictionary: return "永久犬舍索引格式无效。"
	if kennel.individuals_initialized and kennel.profile_namespace.is_empty(): return "永久犬舍缺少稳定身份域。"
	if not kennel.individuals_initialized and not kennel.persistent_dogs.is_empty(): return "未初始化犬舍不能包含永久个体。"
	for id: Variant in kennel.persistent_dogs:
		if not id is String: return "永久小狗索引必须是字符串。"
		var error := Dog.validate(kennel.persistent_dogs[id])
		if not error.is_empty(): return error
		if kennel.persistent_dogs[id].persistent_dog_id != id: return "永久小狗索引与ID不一致。"
	for id: Variant in kennel.individual_receipts:
		if not id is String or id.is_empty(): return "永久个体事件凭证无效。"
		var receipt: Variant = kennel.individual_receipts[id]
		if not receipt is Dictionary or receipt.size() != 4: return "永久个体事件凭证字段无效。"
		for key: String in ["kind", "dog_id", "run_token", "source_id"]:
			if not receipt.get(key) is String: return "永久个体事件凭证类型无效。"
		if receipt.kind not in ["SHELTER", "DEAD", "MISSING", "RECOVER", "FINISH", "MIGRATION"]: return "未知永久个体事件类型。"
		if not receipt.dog_id.is_empty() and not kennel.persistent_dogs.has(receipt.dog_id): return "永久事件引用不存在的个体。"
	for token: Variant in kennel.individual_runs:
		if not token is String or token.is_empty(): return "永久冒险凭证无效。"
		var run: Variant = kennel.individual_runs[token]
		if not run is Dictionary or run.size() != 7: return "永久冒险凭证字段无效。"
		if not run.get("run_id") is String or not run.get("member_ids") is Dictionary or not run.get("settled") is bool or not run.get("outcome") is String or not run.get("valid_adventure") is bool: return "永久冒险凭证类型无效。"
		if not _ids(run.get("participants")) or not _ids(run.get("resting_at_start")): return "永久冒险参与/休息名单无效。"
		if run.outcome not in ["IN_PROGRESS", "VICTORY", "RETREATED", "DEFEAT", "ABANDONED"] or run.settled != (run.outcome != "IN_PROGRESS"): return "永久冒险终局状态不一致。"
		if run.valid_adventure and not run.settled: return "未结束冒险不能提供恢复进度。"
		for id: String in run.participants + run.resting_at_start:
			if not kennel.persistent_dogs.has(id): return "永久冒险引用不存在的个体。"
		for member_id: Variant in run.member_ids:
			if not member_id is String or member_id.is_empty() or not run.member_ids[member_id] is String or not run.participants.has(run.member_ids[member_id]): return "冒险成员永久身份映射无效。"
	for dog: Dictionary in kennel.persistent_dogs.values():
		if dog.active_run_token.is_empty(): continue
		var run: Dictionary = kennel.individual_runs.get(dog.active_run_token, {})
		if run.is_empty() or run.settled or not run.participants.has(dog.persistent_dog_id): return "小狗的活动冒险与永久凭证不一致。"
	return ""


func export_data() -> Dictionary:
	return data.duplicate(true)


static func valid_history(row: Variant) -> bool:
	if not row is Dictionary: return false
	for key: String in HISTORY_KEYS:
		if not number(row.get(key)): return false
	if row.has("fled") and not number(row.fled): return false
	return true


static func number(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and value >= 0 and value <= MAX_NUMBER and float(value) == floor(float(value))


static func _ids(values: Variant) -> bool:
	if not values is Array: return false
	var seen: Dictionary = {}
	for id: Variant in values:
		if not id is String or id.is_empty() or seen.has(id): return false
		seen[id] = true
	return true


static func _plain(value: Variant) -> bool:
	if value is Dictionary:
		for key: Variant in value:
			if not key is String or not _plain(value[key]): return false
		return true
	if value is Array:
		for item: Variant in value:
			if not _plain(item): return false
		return true
	return value == null or value is String or value is bool or value is int or (value is float and is_finite(value))

