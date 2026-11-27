extends RefCounted

const Catalog = preload("res://characters/normal_character_catalog.gd")
const Generator = preload("res://characters/normal_stat_generator.gd")
const Stats = preload("res://characters/character_stats_data.gd")
const SCHEMA_VERSION: int = 1
const REVEAL_SPELL: int = 1
const REVEAL_COMPOSURE: int = 2
const MAX_NUMBER: int = 9007199254740991
const FIELDS: Array[String] = ["schema_version", "persistent_dog_id", "breed_template_id", "display_name",
	"generation_seed", "generation_version", "generation_config_version", "base_stats", "visual_seed",
	"reveal_mask", "reveal_progress", "observation_receipts", "life_status", "missing_reason",
	"active_run_token", "rest_adventures_remaining", "last_participated_run_id", "adventure_history",
	"history", "death_record", "missing_record"]
const HISTORY_KEYS: Array[String] = ["runs", "battles", "damage_dealt", "damage_taken", "healing_done",
	"victories", "deaths", "dismissed", "fled", "kills", "boss_battles"]
const EVENT_FIELDS: Array[String] = ["receipt_id", "persistent_dog_id", "run_token", "run_id", "run_member_id", "chapter",
	"battle_id", "reason", "display_name", "base_stats"]
const ADVENTURE_FIELDS: Array[String] = ["receipt_id", "run_token", "run_id", "run_member_id", "outcome",
	"valid_adventure", "battles", "kills", "boss_battles", "chapter", "returned", "departure_reason", "display_name", "base_stats"]


static func create(breed_id: String, persistent_id: String, generation_seed: int, visual_seed: int = -1,
	display_name: String = "", legacy_stats: Dictionary = {}) -> Dictionary:
	if not Catalog.CHARACTERS.has(breed_id) or not _identifier(persistent_id) or not _number(generation_seed): return {}
	var stats: Dictionary = Generator.generate(breed_id, generation_seed) if legacy_stats.is_empty() else legacy_stats.duplicate(true)
	if not Generator.validate_stats(stats, Generator.current_version() if legacy_stats.is_empty() else 1).is_empty(): return {}
	var definition: Resource = Catalog.get_character(breed_id)
	var name_value: String = display_name.strip_edges()
	if name_value.is_empty(): name_value = "%s·%04X" % [definition.display_name, Generator.derive_seed(generation_seed, "DOG_NAME:" + breed_id) % 65536]
	var appearance: int = Generator.derive_seed(generation_seed, "DOG_APPEARANCE:" + breed_id) if visual_seed == -1 else visual_seed
	var row: Dictionary = {"schema_version": SCHEMA_VERSION, "persistent_dog_id": persistent_id,
		"breed_template_id": breed_id, "display_name": name_value, "generation_seed": generation_seed,
		"generation_version": Generator.ALGORITHM_VERSION if legacy_stats.is_empty() else 0,
		"generation_config_version": Generator.current_version() if legacy_stats.is_empty() else 1, "base_stats": stats, "visual_seed": appearance,
		"reveal_mask": 0, "reveal_progress": 0, "observation_receipts": [], "life_status": "ALIVE",
		"missing_reason": "", "active_run_token": "", "rest_adventures_remaining": 0,
		"last_participated_run_id": "", "adventure_history": [], "history": empty_history(),
		"death_record": {}, "missing_record": {}}
	return row if validate(row).is_empty() else {}


static func empty_history() -> Dictionary:
	var result: Dictionary = {}
	for key: String in HISTORY_KEYS: result[key] = 0
	return result


static func validate(row: Dictionary) -> String:
	if not _shape(row, FIELDS): return "永久小狗字段缺失或包含未知字段。"
	if row.schema_version != SCHEMA_VERSION or not row.schema_version is int: return "永久小狗版本不受支持。"
	if not _identifier(row.persistent_dog_id) or not row.breed_template_id is String or not Catalog.CHARACTERS.has(row.breed_template_id): return "永久小狗身份或犬种无效。"
	if row.persistent_dog_id == row.breed_template_id: return "永久个体ID不能使用犬种ID。"
	if not _name(row.display_name): return "小狗名字必须是1至64个有效字符。"
	if not _number(row.generation_seed) or not _number(row.visual_seed): return "小狗生成Seed或外观Seed无效。"
	if not row.generation_version is int or row.generation_version not in [0, Generator.ALGORITHM_VERSION] or not row.generation_config_version is int or not Generator.supports_version(row.generation_config_version): return "小狗属性生成版本不受支持。"
	if not row.base_stats is Dictionary or not Generator.validate_stats(row.base_stats, row.generation_config_version).is_empty(): return "小狗五项真实属性无效。"
	if row.generation_version == Generator.ALGORITHM_VERSION and Generator.generate(row.breed_template_id, row.generation_seed, row.generation_config_version) != row.base_stats: return "小狗属性与生成Seed或配置不一致。"
	if row.generation_version == 0:
		var original: Dictionary = Generator.birth_profile(row.breed_template_id, 1)
		for key: String in Generator.STAT_KEYS:
			if row.base_stats[key] != int(original.stats[key]): return "旧属性迁移必须准确保留原正式模板的五项属性。"
	if not row.reveal_mask is int or row.reveal_mask < 0 or row.reveal_mask > 3: return "属性揭示掩码无效。"
	var revealed: int = (1 if (row.reveal_mask & REVEAL_SPELL) != 0 else 0) + (1 if (row.reveal_mask & REVEAL_COMPOSURE) != 0 else 0)
	if not row.reveal_progress is int or row.reveal_progress != revealed: return "属性了解进度与已揭示项不一致。"
	if not _receipts(row.observation_receipts): return "属性了解凭证无效或重复。"
	if not row.life_status is String or row.life_status not in ["ALIVE", "MISSING", "DEAD"]: return "永久小狗生存状态无效。"
	if not row.active_run_token is String or row.active_run_token.length() > 512 or not row.last_participated_run_id is String or row.last_participated_run_id.length() > 512: return "小狗冒险身份无效。"
	if not row.rest_adventures_remaining is int or row.rest_adventures_remaining not in [0, 1]: return "小狗恢复期无效。"
	if not row.missing_reason is String or row.missing_reason not in ["", "DISMISSED", "FLED"]: return "小狗失踪原因无效。"
	if not row.history is Dictionary or not _shape(row.history, HISTORY_KEYS): return "小狗历史统计字段无效。"
	for key: String in HISTORY_KEYS:
		if not _number(row.history[key]): return "小狗历史统计类型或范围无效：" + key
	if not row.adventure_history is Array: return "小狗冒险记录无效。"
	var receipts: Dictionary = {}
	for event: Variant in row.adventure_history:
		if not event is Dictionary or not _adventure(event): return "小狗冒险记录字段无效。"
		if event.base_stats != row.base_stats: return "冒险历史不能改变小狗出生时的真实属性。"
		if receipts.has(event.receipt_id): return "小狗冒险记录凭证重复。"
		receipts[event.receipt_id] = true
	if not row.death_record is Dictionary or not row.missing_record is Dictionary: return "小狗死亡或失踪记录无效。"
	if not row.death_record.is_empty() and not _event(row.death_record): return "小狗死亡记录字段无效。"
	if not row.missing_record.is_empty() and not _missing(row.missing_record): return "小狗失踪记录字段无效。"
	if not row.death_record.is_empty() and row.death_record.persistent_dog_id != row.persistent_dog_id: return "死亡档案与永久个体身份不一致。"
	if not row.missing_record.is_empty() and row.missing_record.persistent_dog_id != row.persistent_dog_id: return "失踪档案与永久个体身份不一致。"
	if not row.death_record.is_empty() and row.death_record.base_stats != row.base_stats: return "死亡档案与永久基础属性不一致。"
	if not row.missing_record.is_empty() and row.missing_record.base_stats != row.base_stats: return "失踪档案与永久基础属性不一致。"
	if row.life_status == "DEAD":
		if row.death_record.is_empty() or not row.missing_reason.is_empty() or row.rest_adventures_remaining != 0: return "永久死亡状态必须保留真实记录且不可恢复出战。"
	elif not row.death_record.is_empty(): return "已归档死亡事实不能覆盖为存活或失踪。"
	if row.life_status == "MISSING":
		if row.missing_reason.is_empty() or row.missing_record.is_empty() or row.missing_record.recovered or row.missing_record.reason != row.missing_reason or row.rest_adventures_remaining != 0: return "失踪状态与失踪记录不一致。"
	elif not row.missing_reason.is_empty(): return "非失踪个体不能保留当前失踪原因。"
	if row.life_status == "ALIVE" and not row.missing_record.is_empty() and not row.missing_record.recovered: return "未经合法找回不能将失踪个体标记为存活。"
	if row.life_status != "ALIVE" and not row.active_run_token.is_empty(): return "死亡或失踪个体不能占用活动出战身份。"
	if row.rest_adventures_remaining > 0 and not row.active_run_token.is_empty(): return "恢复期个体不能占用活动出战身份。"
	return ""


static func character(row: Dictionary) -> Resource:
	if not validate(row).is_empty(): return null
	var definition: Resource = Catalog.get_character(row.breed_template_id).duplicate(true)
	definition.stats = Stats.new()
	for key: String in Generator.STAT_KEYS: definition.stats.set(key, int(row.base_stats[key]))
	var birth: Dictionary = Generator.birth_profile(row.breed_template_id, row.generation_config_version)
	for key: String in ["move_range", "attack_range", "max_ap", "attack_ap_cost"]:
		definition.set(key, int(birth[key]))
	definition.display_name = row.display_name
	return definition


static func visible_stats(row: Dictionary) -> Dictionary:
	if not validate(row).is_empty(): return {}
	var result: Dictionary = row.base_stats.duplicate(true)
	if (row.reveal_mask & REVEAL_SPELL) == 0: result.spell_power = "?"
	if (row.reveal_mask & REVEAL_COMPOSURE) == 0: result.composure = "?"
	var definition: Dictionary = Generator.birth_profile(row.breed_template_id, row.generation_config_version)
	for key: String in ["move_range", "attack_range", "max_ap", "attack_ap_cost"]: result[key] = int(definition[key])
	return result


static func fuzzy_description(row: Dictionary) -> Dictionary:
	if not validate(row).is_empty(): return {}
	var spell: int = int(row.base_stats.spell_power)
	var calm: int = int(row.base_stats.composure)
	return {"spell_power": "法术能力较弱" if spell <= 2 else "法术能力一般" if spell <= 5 else "似乎很有法术天赋",
		"composure": "比较容易紧张" if calm <= 2 else "情绪较稳定" if calm <= 4 else "面对压力相当从容"}


static func _shape(row: Dictionary, fields: Array[String]) -> bool:
	if row.size() != fields.size(): return false
	for key: String in fields:
		if not row.has(key): return false
	return true


static func _number(value: Variant) -> bool:
	return value is int and value >= 0 and value <= MAX_NUMBER


static func _identifier(value: Variant) -> bool:
	if not value is String or value.is_empty() or value.length() > 512 or value != value.strip_edges(): return false
	for index: int in value.length():
		if value.unicode_at(index) < 32: return false
	return true


static func _name(value: Variant) -> bool:
	if not value is String or value.strip_edges().is_empty() or value.length() > 64 or value != value.strip_edges(): return false
	for index: int in value.length():
		if value.unicode_at(index) < 32: return false
	return true


static func _receipts(value: Variant) -> bool:
	if not value is Array: return false
	var seen: Dictionary = {}
	for receipt: Variant in value:
		if not _identifier(receipt) or seen.has(receipt): return false
		seen[receipt] = true
	return true


static func _event(event: Dictionary) -> bool:
	if not _shape(event, EVENT_FIELDS): return false
	for key: String in ["receipt_id", "persistent_dog_id", "run_token", "run_id", "run_member_id", "battle_id", "reason"]:
		if not _identifier(event[key]): return false
	return event.chapter is int and event.chapter >= 1 and event.chapter <= 4 and _name(event.display_name) and event.base_stats is Dictionary and Generator.validate_stats_any(event.base_stats).is_empty()


static func _missing(event: Dictionary) -> bool:
	var fields: Array[String] = EVENT_FIELDS.duplicate()
	fields.append_array(["recovered", "recovery_receipt_id"])
	if not _shape(event, fields): return false
	var base: Dictionary = event.duplicate(true)
	base.erase("recovered")
	base.erase("recovery_receipt_id")
	if not _event(base) or event.reason not in ["DISMISSED", "FLED"] or not event.recovered is bool or not event.recovery_receipt_id is String: return false
	return _identifier(event.recovery_receipt_id) if event.recovered else event.recovery_receipt_id.is_empty()


static func _adventure(event: Dictionary) -> bool:
	if not _shape(event, ADVENTURE_FIELDS): return false
	for key: String in ["receipt_id", "run_token", "run_id", "run_member_id"]:
		if not _identifier(event[key]): return false
	for key: String in ["battles", "kills", "boss_battles"]:
		if not _number(event[key]): return false
	if event.outcome not in ["VICTORY", "RETREATED", "DEFEAT", "ABANDONED"] or not event.outcome is String or not event.valid_adventure is bool or not event.returned is bool: return false
	if not event.departure_reason is String or event.departure_reason not in ["", "DISMISSED", "FLED", "DEAD"]: return false
	return event.chapter is int and event.chapter >= 1 and event.chapter <= 4 and _name(event.display_name) and event.base_stats is Dictionary and Generator.validate_stats_any(event.base_stats).is_empty()
