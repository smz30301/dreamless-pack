extends RefCounted

const Roster = preload("res://run/core_roster.gd")
const Kennel = preload("res://meta/kennel_state.gd")
const Individuals = preload("res://meta/persistent_dog_service.gd")
const Record = preload("res://meta/persistent_dog_record.gd")
const DogView = preload("res://meta/persistent_dog_view.gd")
const Normal = preload("res://characters/normal_character_catalog.gd")
const Research = preload("res://meta/skill_research_state.gd")
const ResearchCatalog = preload("res://meta/skill_research_catalog.gd")
const Save = preload("res://run/core_save.gd")
const Profile = preload("res://run/core_profile.gd")
const Specials = preload("res://run/core_special_catalog.gd")

const META_PATH := "user://meta_state.json"
const EMPTY_KENNEL_NAMESPACE := "core-first-departure"

var kennel := {}
var skills: Array[String] = []
var provisional := false
var fallen := {}
var core_dogs := {}
var available_specials: Array = []
var p3_enabled := true


func open() -> String:
	var meta := {}
	var saved := Save.read()
	if not String(saved.error).is_empty():
		return saved.error
	fallen = Save.fallen_dogs(saved.payload)
	var profile := Profile.for_departure(saved.payload)
	core_dogs = profile.dogs
	available_specials = profile.get("specials", []) if p3_enabled else []
	kennel = Kennel.defaults(true)
	skills.clear()
	provisional = false
	if FileAccess.file_exists(META_PATH):
		var file := FileAccess.open(META_PATH, FileAccess.READ)
		var parser := JSON.new()
		if file == null or parser.parse(file.get_as_text()) != OK or not parser.data is Dictionary:
			return "无法读取正式犬舍。原始档案已保留。"
		meta = Roster.normalize_numbers(parser.data)
		if meta.get("meta_version") != 2:
			return "当前犬舍档案需要由原犬舍入口处理，核心战役已保留原档。"
		var state := Kennel.new()
		if not state.import_data(meta.get("kennel_data")) or state.data.kennel_version != Kennel.VERSION:
			return "无法验证永久犬舍。原始档案已保留。"
		kennel = state.export_data()
	elif FileAccess.file_exists(META_PATH + ".bak"):
		return "检测到犬舍备份，请先由原犬舍入口恢复档案。"
	if not kennel.individuals_initialized:
		provisional = true
		var error := Individuals.ensure_initialized(kennel, EMPTY_KENNEL_NAMESPACE)
		if not error.is_empty():
			return error
	var research: Variant = meta.get("skill_research", Research.defaults("NEW" if meta.is_empty() else "LEGACY"))
	var unlocked: Variant = meta.get("unlocked_content", {})
	if not unlocked is Dictionary or not unlocked.get("skills", []) is Array:
		return "无法读取正式技能权限。"
	var allowed: Array = unlocked.get("skills", [])
	var research_error := Research.validate(research, allowed)
	if not research_error.is_empty():
		return research_error
	if not research.initialized:
		allowed = Roster.DUTIES.keys() if research.origin == "LEGACY" else ResearchCatalog.initial_ids()
	for id: String in Roster.DUTIES:
		if id in allowed and id not in Roster.DEFERRED:
			skills.append(id)
	skills.sort()
	return ""


func ids() -> Array[String]:
	var result: Array[String] = []
	result.assign(kennel.get("persistent_dogs", {}).keys())
	result.sort()
	result.append_array(available_specials)
	return result


func eligible_ids() -> Array[String]:
	return ids().filter(func(id: String) -> bool: return eligibility(id).is_empty())


func name_for(id: String) -> String:
	var key := Specials.role(id)
	if not key.is_empty():
		return Specials.roster().roles[key].name
	return kennel.persistent_dogs[id].display_name


func dog_details(id: String) -> String:
	var key := Specials.role(id)
	if not key.is_empty():
		var row: Dictionary = Specials.roster().roles[key]
		return "%s · %s\n生命 %d · 力量 %d · 敏捷 %d · 法术 %d · 沉着 %d\n\n%s" % [
			row.name, row.job, row.stats[0], row.stats[1], row.stats[2], row.stats[3], row.stats[4], row.intro]
	var record: Dictionary = kennel.persistent_dogs[id]
	var breed := Normal.get_character(record.breed_template_id)
	var attributes := DogView.attributes(record)
	var original_hp := int(record.base_stats.max_hp)
	var original_attack := int(record.base_stats.attack_power)
	var original_spell := int(record.base_stats.spell_power)
	attributes = attributes.replace("生命 %d · 攻击 %d" % [original_hp, original_attack],
		"生命 %d · 攻击 %d" % [Specials.normal_hp(original_hp), Specials.normal_attack(original_attack)])
	attributes = attributes.replace("法术 %d ·" % original_spell, "法术 %d ·" % Specials.normal_spell(original_spell))
	return "%s · %s\n\n%s\n\n%s" % [breed.display_name, DogView.status(record),
		attributes, DogView.description(record)]


func eligibility(id: String) -> String:
	if fallen.has(id):
		return "该小狗已在核心战役中永久死亡。"
	var record: Dictionary = core_dogs.get(id, {})
	if record.get("life") == "MISSING":
		return "该小狗已离队失踪。"
	if int(record.get("rest", 0)) > 0:
		return "该小狗仍需间隔一趟有效冒险休整。"
	if not Specials.role(id).is_empty():
		return "" if id in available_specials and record.get("life") == "ALIVE" else "尚未招募归返。"
	return Individuals.deployment_error(kennel, id)


func initial_loadout(id: String) -> Array[String]:
	var key := Specials.role(id)
	if not key.is_empty():
		if key != "CARTER" or Specials.kit(key).all(func(skill: String) -> bool: return skill in skills):
			return Specials.kit(key)
	var breed: String = kennel.persistent_dogs[id].breed_template_id if key.is_empty() else Specials.roster().roles[key].breed
	var preferred: Array = Roster.TEAMS.get(breed, Normal.get_character(breed).default_loadout.active_skill_ids)
	if Roster.meets_contract(preferred) and preferred.all(func(skill: String) -> bool: return skill in skills):
		var result: Array[String] = []
		result.assign(preferred)
		return result
	var ordered: Array[String] = []
	for skill: String in preferred + skills:
		if skill in skills and skill not in ordered:
			ordered.append(skill)
	for first: String in ordered:
		for second: String in ordered:
			for third: String in ordered:
				if Roster.meets_contract([first, second, third]):
					return [first, second, third]
	return ["", "", ""]


func fixed_loadout(id: String) -> bool:
	var key := Specials.role(id)
	return not key.is_empty() and key != "CARTER"


func valid_loadout(id: String, kit: Array) -> bool:
	if fixed_loadout(id):
		return kit == Specials.kit(Specials.role(id))
	return Roster.meets_contract(kit) and kit.all(func(skill: String) -> bool: return skill in skills)


func build_members(ids_to_use: Array, kits: Array) -> Dictionary:
	if not Roster.valid_party_size(ids_to_use.size()) or kits.size() != ids_to_use.size():
		return {"error": "请选择 2 至 4 只不同的小狗。"}
	var seen := {}
	var members: Array[Dictionary] = []
	for index in ids_to_use.size():
		if not ids_to_use[index] is String or not kits[index] is Array or seen.has(ids_to_use[index]):
			return {"error": "队员重复或配装无效。"}
		var id: String = ids_to_use[index]
		seen[id] = true
		var error := eligibility(id)
		if not error.is_empty():
			return {"error": error}
		if not valid_loadout(id, kits[index]):
			return {"error": "%s 的技能权限或三槽配装已变化，请重新确认。" % name_for(id)}
		var key := Specials.role(id)
		if not key.is_empty():
			members.append(Specials.member(key, kits[index]))
			continue
		var record: Dictionary = kennel.persistent_dogs[id]
		var dog := Record.character(record)
		if dog == null:
			return {"error": "小狗的真实出生属性无法验证。"}
		var stats: Dictionary = record.base_stats.duplicate(true)
		stats.max_hp = Specials.normal_hp(int(stats.max_hp))
		stats.attack_power = Specials.normal_attack(int(stats.attack_power))
		stats.spell_power = Specials.normal_spell(int(stats.spell_power))
		members.append({"id": id, "breed": record.breed_template_id, "name": dog.display_name,
			"stats": stats, "reveal_mask": record.reveal_mask,
			"move_range": dog.move_range, "attack_range": dog.attack_range, "skills": kits[index].duplicate()})
	return {"error": "", "members": members}
