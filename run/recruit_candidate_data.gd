extends RefCounted

const Normal = preload("res://characters/normal_character_catalog.gd")
const Skills = preload("res://skills/skill_catalog.gd")
const Traits = preload("res://traits/trait_catalog.gd")
const Plain = preload("res://run/battle_result_data.gd")
const DogRecord = preload("res://meta/persistent_dog_record.gd")
const Member = preload("res://run/run_party_member_state.gd")

var persistent_dog: Dictionary = {}
var candidate_id: String = ""
var template_id: String = ""
var display_name: String = ""
var stats_snapshot: Dictionary = {}
var active_skill_ids: Array[String] = []
var trait_id: String = ""
var synergy_tags: Array[int] = []
var recruit_seed: int = 0
var build_description: String = ""
var build_diagnostics: Dictionary = {}


func export_data() -> Dictionary:
	var data := {"candidate_id": candidate_id, "template_id": template_id, "display_name": display_name,
		"stats_snapshot": stats_snapshot.duplicate(true), "active_skill_ids": active_skill_ids.duplicate(),
		"trait_id": trait_id, "synergy_tags": synergy_tags.duplicate(), "recruit_seed": recruit_seed,
		"build_description": build_description, "build_diagnostics": build_diagnostics.duplicate(true)}
	if not persistent_dog.is_empty(): data["persistent_dog"] = persistent_dog.duplicate(true)
	return data


static func validate_data(data: Dictionary) -> String:
	if not Plain.is_plain(data): return "招募候选只能包含纯值。"
	var fields := {"candidate_id": TYPE_STRING, "template_id": TYPE_STRING, "display_name": TYPE_STRING, "stats_snapshot": TYPE_DICTIONARY, "active_skill_ids": TYPE_ARRAY, "trait_id": TYPE_STRING, "synergy_tags": TYPE_ARRAY, "recruit_seed": TYPE_INT, "build_description": TYPE_STRING, "build_diagnostics": TYPE_DICTIONARY, "persistent_dog": TYPE_DICTIONARY}
	for key: Variant in data:
		if not key is String or not fields.has(key) or typeof(data[key]) != fields[key]: return "招募候选含未知字段或类型错误。"
	for key: String in ["candidate_id", "template_id", "display_name", "stats_snapshot", "active_skill_ids", "trait_id", "synergy_tags", "recruit_seed"]:
		if not data.has(key): return "招募候选缺少字段：" + key
	if not data.candidate_id is String or data.candidate_id.is_empty() or not data.template_id is String:
		return "招募候选身份无效。"
	var definition := Normal.get_character(data.template_id)
	if definition == null: return "招募候选必须使用正式普通模板。"
	if not data.display_name is String or data.display_name.is_empty(): return "招募候选名字无效。"
	var dog: Dictionary = {}
	if data.has("persistent_dog"):
		if not data.persistent_dog is Dictionary: return "招募永久个体必须为字典。"
		dog = data.persistent_dog
		var dog_error := DogRecord.validate(dog)
		if not dog_error.is_empty(): return dog_error
		if dog.breed_template_id != data.template_id or dog.display_name != data.display_name or dog.base_stats != data.stats_snapshot or dog.life_status != "ALIVE" or int(dog.rest_adventures_remaining) != 0 or not dog.active_run_token.is_empty(): return "招募个体身份、属性或生命状态无效。"
	elif data.display_name != definition.display_name: return "旧候选必须保留原模板名字。"
	if not data.active_skill_ids is Array or data.active_skill_ids.size() != 2 or not data.trait_id is String:
		return "招募候选必须有两个主动技能与一个特质。"
	var ids: Array[String] = []
	for value: Variant in data.active_skill_ids:
		if not value is String or not Skills.is_equippable(Skills.get_skill(value)): return "招募主动技能无效。"
		ids.append(value)
	if not Traits.is_equippable(Traits.get_trait(data.trait_id)): return "招募特质无效。"
	var member := Member.create_for_setup("CANDIDATE_VALIDATION", data.template_id, ids, data.trait_id)
	if member == null or not data.stats_snapshot is Dictionary or (dog.is_empty() and data.stats_snapshot != member.stats_snapshot):
		return "招募构筑或正式属性快照无效。"
	if not data.synergy_tags is Array or not data.recruit_seed is int: return "招募元数据类型无效。"
	for tag: Variant in data.synergy_tags:
		if not tag is int or not preload("res://skills/skill_synergy_tag.gd").is_valid(tag): return "招募联动标签无效。"
	return ""
