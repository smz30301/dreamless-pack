extends Resource

const Catalog = preload("res://skills/skill_catalog.gd")
const SkillData = preload("res://skills/skill_data.gd")
const TraitCatalog = preload("res://traits/trait_catalog.gd")
const TraitData = preload("res://traits/trait_data.gd")
const SpecialProfile = preload("res://characters/special/special_character_profile_data.gd")
const ACTIVE_SKILL_CAPACITY: int = 3
const TRAIT_CAPACITY: int = 1

@export var active_skill_ids: Array[String] = ["", "", ""]
@export var trait_id: String = ""


func validate(kind: int, profile: Resource = null) -> String:
	var traits: Array[String] = []
	if not trait_id.is_empty():
		traits.append(trait_id)
	return validate_loadout(kind, active_skill_ids, traits, profile)


static func validate_loadout(kind: int, skill_ids: Array[String], trait_ids: Array[String], profile: Resource = null) -> String:
	if kind == 1:
		return _validate_special(skill_ids, trait_ids, profile)
	if kind != 0:
		return "未知角色类型。"
	if skill_ids.size() > ACTIVE_SKILL_CAPACITY:
		return "主动技能槽最多为 3 个。"
	if trait_ids.size() > TRAIT_CAPACITY:
		return "特质槽最多为 1 个。"
	var equipped: Dictionary = {}
	for id: String in skill_ids:
		if id.is_empty():
			continue
		var skill := Catalog.get_skill(id)
		if skill == null:
			return "未知技能：" + id
		if not Catalog.is_equippable(skill):
			return "技能不可装备：" + id
		if equipped.has(id):
			return "技能不能重复装备：" + id
		equipped[id] = true
	for id: String in trait_ids:
		if id.is_empty():
			continue
		var trait_definition := TraitCatalog.get_trait(id)
		if trait_definition == null or not TraitCatalog.is_equippable(trait_definition):
			return "未知或不可装备的特质：" + id
	return ""


static func _validate_special(skill_ids: Array[String], trait_ids: Array[String], profile: Resource) -> String:
	if not profile is SpecialProfile:
		return "特殊角色必须提供固定 Profile。"
	var configured := profile as SpecialProfile
	var error := configured.validate()
	if not error.is_empty():
		return error
	if skill_ids != configured.fixed_skill_ids:
		return "特殊角色主动技能必须与固定配置完全一致。"
	var fixed_traits: Array[String] = []
	if not configured.fixed_trait_id.is_empty():
		fixed_traits.append(configured.fixed_trait_id)
	if trait_ids != fixed_traits:
		return "特殊角色特质必须与固定配置完全一致。"
	for id: String in configured.fixed_skill_ids:
		var skill := Catalog.get_skill(id)
		if skill == null:
			return "未知固定技能：" + id
		if skill.availability_scope not in [SkillData.AvailabilityScope.NORMAL_LIBRARY, SkillData.AvailabilityScope.SPECIAL_FIXED] or skill.sandbox_only:
			return "固定技能不可使用测试技能：" + id
	if not configured.fixed_trait_id.is_empty():
		var trait_definition := TraitCatalog.get_trait(configured.fixed_trait_id)
		if trait_definition == null:
			return "未知固定特质：" + configured.fixed_trait_id
		if trait_definition.availability_scope not in [TraitData.AvailabilityScope.NORMAL_LIBRARY, TraitData.AvailabilityScope.SPECIAL_FIXED]:
			return "固定特质不可使用测试特质：" + configured.fixed_trait_id
	return ""
