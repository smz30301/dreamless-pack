extends RefCounted

const Record = preload("res://meta/persistent_dog_record.gd")
const Normal = preload("res://characters/normal_character_catalog.gd")
const STATES: Dictionary = {"READY": "可出战", "RESTING": "休整中", "IN_RUN": "冒险中", "MISSING": "失踪", "DEAD": "已阵亡"}


static func record(data: Dictionary) -> Dictionary:
	return data.get("persistent_dog_snapshot", data.get("persistent_dog", {}))


static func hidden_value(data: Dictionary, key: String, fallback: Variant = 0) -> String:
	var dog: Dictionary = record(data)
	if dog.is_empty(): return str(data.get("stats_snapshot", {}).get(key, fallback))
	return str(Record.visible_stats(dog).get(key, "?"))


static func attributes(dog: Dictionary) -> String:
	if dog.is_empty(): return "个体档案不可用。"
	var stats: Dictionary = Record.visible_stats(dog)
	return "生命 %s · 攻击 %s · 敏捷 %s\n法术 %s · 沉着 %s\n行动点 %s · 移动 %s · 普攻距离 %s" % [stats.max_hp, stats.attack_power, stats.agility, stats.spell_power, stats.composure, stats.max_ap, stats.move_range, stats.attack_range]


static func status(dog: Dictionary) -> String:
	if dog.get("life_status") == "ALIVE":
		if not str(dog.get("active_run_token", "")).is_empty(): return "冒险中"
		return "休整中" if dog.get("rest_adventures_remaining", 0) > 0 else "可出战"
	return str(STATES.get(dog.get("life_status", ""), "状态无效"))


static func description(dog: Dictionary) -> String:
	var values: Dictionary = Record.fuzzy_description(dog)
	return "%s；%s。" % [values.spell_power, values.composure]
