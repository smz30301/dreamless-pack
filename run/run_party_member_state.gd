extends RefCounted
class_name RunPartyMemberState

const Character = preload("res://characters/character_data.gd")
const NormalCatalog = preload("res://characters/normal_character_catalog.gd")
const DogRecord = preload("res://meta/persistent_dog_record.gd")
const Loadout = preload("res://characters/character_loadout.gd")

var run_member_id: String = ""
var template_id: String = ""
var display_name: String = ""
var character_kind: Character.CharacterKind = Character.CharacterKind.NORMAL
var persistent_dog_id: String = ""
var persistent_dog_snapshot: Dictionary = {}
var is_alive: bool = true
var is_active: bool = true
var departure_reason: String = ""
var dismissed_floor: int = -1
var hunger: int = 0
var current_hp: int = 0
var current_stress: int = 0
var mental_state: String:
	get: return preload("res://combat/mental_state_model.gd").state(current_stress)
var active_skill_ids: Array[String] = ["", "", ""]
var trait_id: String = ""
var battles_survived: int = 0
var skills_acquired: int = 0
var skills_replaced: int = 0
var skills_skipped: int = 0
var damage_taken_total: int = 0
var stress_received_total: int = 0
var source: String = "INITIAL"
var source_node_id: String = ""
var joined_after_battle: int = 0
var battles_participated: int = 0
var stats_snapshot: Dictionary = {}
var injuries: Array[Dictionary] = []
var injury_battle_ids: Array[String] = []
var injury_history: Array[Dictionary] = []


static func validate_setup(member_id: String, character_id: String, skill_ids: Array[String], starting_trait: String = "", stat_preset_id: String = "") -> String:
	if member_id.strip_edges().is_empty():
		return "Run 成员必须有独立且非空的 ID。"
	if not stat_preset_id.is_empty():
		return "Run 初始队伍不可使用 Sandbox 属性预设。"
	var definition := NormalCatalog.get_character(character_id)
	if definition == null or definition.character_kind != Character.CharacterKind.NORMAL:
		return "Run 初始队伍只允许正式 NORMAL 角色模板。"
	if skill_ids.filter(func(id: String) -> bool: return not id.is_empty()).size() != 2:
		return "Run 开始时每个成员必须恰好装备两个主动技能。"
	var traits: Array[String] = []
	if not starting_trait.is_empty():
		traits.append(starting_trait)
	return Loadout.validate_loadout(Character.CharacterKind.NORMAL, skill_ids, traits)


static func create_for_setup(member_id: String, character_id: String, skill_ids: Array[String], starting_trait: String = "", stat_preset_id: String = "") -> RunPartyMemberState:
	if not validate_setup(member_id, character_id, skill_ids, starting_trait, stat_preset_id).is_empty():
		return null
	var definition := NormalCatalog.get_character(character_id)
	var member := new()
	member.run_member_id = member_id
	member.template_id = character_id
	member.display_name = definition.display_name
	member.character_kind = definition.character_kind
	member.current_hp = definition.stats.max_hp
	member.stats_snapshot = {
		"max_hp": definition.stats.max_hp, "attack_power": definition.stats.attack_power,
		"agility": definition.stats.agility, "spell_power": definition.stats.spell_power,
		"composure": definition.stats.composure,
	}
	member.trait_id = starting_trait
	member.active_skill_ids.clear()
	for id: String in skill_ids:
		if not id.is_empty():
			member.active_skill_ids.append(id)
	member.active_skill_ids.append("")
	return member


static func create_from_persistent(member_id: String, dog: Dictionary, skill_ids: Array[String], starting_trait: String = "") -> RunPartyMemberState:
	if not DogRecord.validate(dog).is_empty() or dog.life_status != "ALIVE" or int(dog.rest_adventures_remaining) > 0 or not dog.active_run_token.is_empty():
		return null
	var member := create_for_setup(member_id, dog.breed_template_id, skill_ids, starting_trait)
	if member == null: return null
	member.persistent_dog_id = dog.persistent_dog_id
	member.persistent_dog_snapshot = dog.duplicate(true)
	member.display_name = dog.display_name
	member.stats_snapshot = dog.base_stats.duplicate(true)
	member.current_hp = int(dog.base_stats.max_hp)
	return member


func character_definition() -> Resource:
	return DogRecord.character(persistent_dog_snapshot) if not persistent_dog_snapshot.is_empty() else NormalCatalog.get_character(template_id)


func validate_individual() -> String:
	if persistent_dog_id.is_empty():
		if not persistent_dog_snapshot.is_empty(): return "无永久身份的旧成员不能携带个体快照。"
		var definition: Resource = NormalCatalog.get_character(template_id)
		if definition == null: return "旧模板成员的犬种无效。"
		var fixed: Dictionary = {}
		for key: String in ["max_hp", "attack_power", "agility", "spell_power", "composure"]: fixed[key] = int(definition.stats.get(key))
		return "旧模板测试不能改变原属性。" if stats_snapshot != fixed else ""
	var error := DogRecord.validate(persistent_dog_snapshot)
	if not error.is_empty(): return error
	if persistent_dog_id != persistent_dog_snapshot.persistent_dog_id or template_id != persistent_dog_snapshot.breed_template_id:
		return "Run 成员与永久个体身份不一致。"
	if stats_snapshot != persistent_dog_snapshot.base_stats or display_name != persistent_dog_snapshot.display_name:
		return "Run 成员不可改变永久名字或基础属性快照。"
	return ""


func export_data() -> Dictionary:
	return {
		"run_member_id": run_member_id,
		"template_id": template_id,
		"display_name": display_name,
		"character_kind": character_kind,
		"persistent_dog_id": persistent_dog_id, "persistent_dog_snapshot": persistent_dog_snapshot.duplicate(true),
		"is_alive": is_alive,
		"is_active": is_active, "departure_reason": departure_reason,
		"dismissed_floor": dismissed_floor, "hunger": hunger,
		"current_hp": current_hp,
		"current_stress": current_stress,
		"active_skill_ids": active_skill_ids.duplicate(),
		"trait_id": trait_id,
		"battles_survived": battles_survived,
		"skills_acquired": skills_acquired,
		"skills_replaced": skills_replaced,
		"skills_skipped": skills_skipped,
		"damage_taken_total": damage_taken_total,
		"stress_received_total": stress_received_total,
		"source": source, "source_node_id": source_node_id,
		"joined_after_battle": joined_after_battle, "battles_participated": battles_participated,
		"stats_snapshot": stats_snapshot.duplicate(true),
		"injuries": injuries.duplicate(true), "injury_battle_ids": injury_battle_ids.duplicate(), "injury_history": injury_history.duplicate(true),
	}
