extends RefCounted

const Kennel = preload("res://meta/kennel_state.gd")
const Research = preload("res://meta/skill_research_state.gd")
const Builds = preload("res://meta/meta_build_state.gd")
const Content = preload("res://meta/meta_content_research_state.gd")

const VERSION: int = 2
const LEGACY_VERSION: int = 1
const IndividualMigration = preload("res://meta/persistent_dog_migration.gd")
const MAX_NUMBER: int = 9007199254740991
const STAT_KEYS: Array[String] = ["total_runs", "victories", "defeats", "retreats", "abandoned", "battles_started", "battles_completed", "battles_won", "enemies_defeated", "dogs_recruited", "dogs_dismissed", "max_party_size", "rooms_visited", "events_seen", "shops_used", "shop_purchases", "highest_floor", "food_gained", "food_consumed", "currency_gained", "debug_assisted_runs"]
const MAX_STATS: Array[String] = ["highest_floor", "max_party_size"]
var data: Dictionary
var validation_error: String = ""
var individual_mode: bool = false
var migration_context: String = ""


func _init(use_individuals: bool = false) -> void:
	individual_mode = use_individuals
	data = defaults(individual_mode)


static func defaults(use_individuals: bool = false) -> Dictionary:
	var statistics: Dictionary = {}
	for key: String in STAT_KEYS: statistics[key] = 0
	return {"meta_version": VERSION if use_individuals else LEGACY_VERSION, "revision": 0, "currency": {"research_points": 0}, "statistics": statistics,
		"unlocked_content": {"skills": [], "traits": [], "characters": []}, "kennel_data": Kennel.defaults(use_individuals),
		"settings": {}, "pending_rewards": {}, "claimed_runs": {}, "skill_research": Research.defaults(), "build_data": Builds.defaults(), "content_research": Content.defaults()}


func import_data(raw: Variant) -> bool:
	validation_error = "永久数据格式无效。"
	if not raw is Dictionary or not _plain(raw): return false
	var candidate: Dictionary = _normalized(raw)
	if candidate.get("meta_version", -1) not in [LEGACY_VERSION, VERSION]:
		validation_error = "存档版本不受支持；原文件已保留，禁止覆盖。"
		return false
	individual_mode = individual_mode or candidate.meta_version == VERSION
	if individual_mode and candidate.meta_version == LEGACY_VERSION:
		candidate = IndividualMigration.upgrade_meta(candidate, migration_context)
		if candidate.meta_version != VERSION:
			validation_error = "旧永久数据无法安全迁移；原文件应保留。"
			return false
	if not candidate.has("skill_research"): candidate["skill_research"] = Research.defaults("LEGACY")
	if not candidate.has("content_research"): candidate["content_research"] = Content.defaults("LEGACY")
	_merge_defaults(candidate, defaults(individual_mode))
	if not _number(candidate.revision): return false
	if not candidate.currency is Dictionary or not _number(candidate.currency.get("research_points")): return false
	if not candidate.statistics is Dictionary: return false
	for key: String in STAT_KEYS:
		if not _number(candidate.statistics.get(key)): return false
	if not candidate.unlocked_content is Dictionary or not candidate.kennel_data is Dictionary or not candidate.settings is Dictionary: return false
	for key: String in ["skills", "traits", "characters"]:
		if not candidate.unlocked_content.get(key) is Array: return false
		for id: Variant in candidate.unlocked_content[key]:
			if not id is String: return false
	var research_error: String = Research.validate(candidate.skill_research, candidate.unlocked_content.skills)
	var build_error: String = Builds.validate(candidate.build_data)
	if not build_error.is_empty():
		validation_error = build_error
		return false
	var content_error: String = Content.validate(candidate.content_research, candidate.unlocked_content)
	if not content_error.is_empty():
		validation_error = content_error
		return false
	if not research_error.is_empty():
		validation_error = research_error
		return false
	if not candidate.kennel_data.get("members") is Array: return false
	var kennel := Kennel.new()
	if not kennel.import_data(candidate.kennel_data):
		validation_error = kennel.validation_error
		return false
	candidate.kennel_data = kennel.export_data()
	if not candidate.pending_rewards is Dictionary or not candidate.claimed_runs is Dictionary: return false
	for ledger: Dictionary in [candidate.pending_rewards, candidate.claimed_runs]:
		for token: String in ledger:
			if not _valid_reward(token, ledger[token]): return false
	for token: String in candidate.pending_rewards:
		if candidate.claimed_runs.has(token): return false
	data = candidate
	validation_error = ""
	return true


func export_data() -> Dictionary:
	return data.duplicate(true)


static func _valid_reward(token: String, value: Variant) -> bool:
	if token.is_empty() or not value is Dictionary: return false
	if value.get("run_token") != token or value.get("run_outcome") not in ["VICTORY", "RETREATED", "DEFEAT", "ABANDONED"]: return false
	for key: String in ["research_points", "base_points", "reward_percent", "rules_version"]:
		if not _number(value.get(key)): return false
	if not value.get("run_id") is String or not value.get("run_seed") is int: return false
	if value.has("claimed_at_unix") and not _number(value.claimed_at_unix): return false
	if not value.get("debug_assisted") is bool or not value.get("breakdown") is Dictionary or not value.get("statistics") is Dictionary: return false
	for key: String in ["battles", "enemies", "events", "recruitment", "victory"]:
		if not _number(value.breakdown.get(key)): return false
	for key: String in STAT_KEYS:
		if not _number(value.statistics.get(key)): return false
	for amount: Variant in value.breakdown.values():
		if not _number(amount): return false
	return true


static func _number(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and value >= 0 and value <= MAX_NUMBER and float(value) == floor(float(value))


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


static func _normalized(value: Variant) -> Variant:
	if value is Dictionary:
		var result: Dictionary = {}
		for key: String in value: result[key] = _normalized(value[key])
		return result
	if value is Array:
		var result: Array = []
		for item: Variant in value: result.append(_normalized(item))
		return result
	if value is float and abs(value) <= MAX_NUMBER and value == floor(value): return int(value)
	return value


static func _merge_defaults(target: Dictionary, template: Dictionary) -> void:
	for key: String in template:
		if not target.has(key): target[key] = template[key].duplicate(true) if template[key] is Dictionary or template[key] is Array else template[key]
		elif target[key] is Dictionary and template[key] is Dictionary: _merge_defaults(target[key], template[key])
