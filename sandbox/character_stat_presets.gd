extends RefCounted
## 构筑实验室的测试属性；不修改正式 CharacterData 或 Stats 资源。

const Stats = preload("res://characters/character_stats_data.gd")
const CharacterData = preload("res://characters/character_data.gd")
const PRESETS: Dictionary = {
	"BULWARK": preload("res://sandbox/stat_presets/bulwark.tres"),
	"HUNTER": preload("res://sandbox/stat_presets/hunter.tres"),
	"MYSTIC": preload("res://sandbox/stat_presets/mystic.tres"),
	"BALANCED": preload("res://sandbox/stat_presets/balanced.tres"),
}
const NAMES: Dictionary = {
	"BULWARK": "坚壁 · BULWARK",
	"HUNTER": "猎手 · HUNTER",
	"MYSTIC": "灵能 · MYSTIC",
	"BALANCED": "均衡 · BALANCED",
}


static func get_preset(id: String) -> Stats:
	return PRESETS.get(id) as Stats


static func validate_id(id: String) -> String:
	return "" if id.is_empty() or PRESETS.has(id) else "未知测试属性预设：" + id


static func apply_to_runtime(actor: Node2D, id: String) -> bool:
	if not is_instance_valid(actor) or not validate_id(id).is_empty():
		return false
	if id.is_empty():
		return true
	var definition := actor.get("character_data") as CharacterData
	if definition != null and definition.character_kind == CharacterData.CharacterKind.SPECIAL:
		return false
	var configured: Stats = get_preset(id)
	for field: String in ["max_hp", "attack_power", "agility", "spell_power", "composure"]:
		actor.set(field, configured.get(field))
	actor.hp = actor.max_hp
	return true
