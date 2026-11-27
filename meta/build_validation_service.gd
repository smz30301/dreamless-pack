extends RefCounted

const Preset = preload("res://meta/build_preset_data.gd")
const Normal = preload("res://characters/normal_character_catalog.gd")
const Loadout = preload("res://characters/character_loadout.gd")
const Cards = preload("res://cards/card_catalog.gd")
const Plain = preload("res://run/battle_result_data.gd")
const DeckRules = preload("res://cards/starting_deck_rules.gd")
const STARTING_DECK_SIZE: int = DeckRules.SIZE
const MAX_CARD_COPIES: int = DeckRules.MAX_COPIES


static func permissions(meta: Dictionary) -> Dictionary:
	return _permissions(meta, true)


static func errors_for_meta(preset: Variant, meta: Dictionary) -> Array[String]:
	return errors(preset, _permissions(meta, false))


static func _permissions(meta: Dictionary, copy_individuals: bool) -> Dictionary:
	var result: Dictionary = {"skills": meta.unlocked_content.skills.duplicate(), "traits": meta.unlocked_content.traits.duplicate(),
		"cards": meta.unlocked_content.get("cards", Cards.CARDS.keys()).duplicate(),
		"characters": meta.kennel_data.owned_characters.duplicate()}
	if meta.get("meta_version", 1) >= 2:
		var dogs: Dictionary = meta.kennel_data.get("persistent_dogs", {})
		result["individual_dogs"] = dogs.duplicate(true) if copy_individuals else dogs
	return result


static func errors(preset: Variant, access: Dictionary) -> Array[String]:
	var result: Array[String] = []
	if not preset is Dictionary or not Plain.is_plain(preset): return ["预设必须是可保存的纯数据。"]
	if preset.get("schema_version") not in [Preset.VERSION, Preset.INDIVIDUAL_VERSION]: return ["预设版本不受支持，请保留原预设并创建兼容构筑。"]
	if preset.get("schema_version") == Preset.INDIVIDUAL_VERSION:
		var fields: Array = ["schema_version", "build_id", "display_name", "selected_character_template_ids", "starting_skill_loadouts", "starting_trait_config", "starting_deck_config", "created_at", "updated_at", "selected_persistent_dog_ids"]
		if preset.size() != fields.size(): return ["永久个体构筑字段缺失或包含未知字段，请保留原预设并修复。"]
		for field: String in fields:
			if not preset.has(field): return ["永久个体构筑缺少必要字段：" + field]
	if not preset.get("build_id") is String or not preset.get("display_name") is String: return ["预设名称或编号格式无效。"]
	if preset.display_name.strip_edges().is_empty() or preset.display_name.length() > 40: result.append("预设名称须为 1–40 个字符。")
	for key: String in ["created_at", "updated_at"]:
		if not preset.get(key) is int or preset[key] < 0: result.append("预设时间记录无效。")
	for key: String in ["selected_character_template_ids", "starting_skill_loadouts", "starting_trait_config"]:
		if not preset.get(key) is Array or preset[key].size() != 2: return ["初始队伍必须包含两个独立槽位：" + key]
	if access.has("individual_dogs"):
		if preset.get("schema_version") != Preset.INDIVIDUAL_VERSION or not preset.get("selected_persistent_dog_ids") is Array or preset.selected_persistent_dog_ids.size() != 2: return ["此构筑尚未绑定永久小狗，请在编辑器修复。"]
		var seen: Dictionary = {}
		for slot: int in 2:
			var id: Variant = preset.selected_persistent_dog_ids[slot]
			if not id is String or not access.individual_dogs.has(id):
				result.append("队伍槽 %d：永久小狗不存在。" % (slot + 1))
				continue
			if seen.has(id): result.append("同一只小狗不能重复出战。")
			seen[id] = true
			var dog: Dictionary = access.individual_dogs[id]
			var reason: String = preload("res://meta/persistent_dog_service.gd").deployment_error(dog)
			if not reason.is_empty(): result.append("队伍槽 %d：%s" % [slot + 1, reason])
			if dog.breed_template_id != preset.selected_character_template_ids[slot]: result.append("永久小狗与犬种记录不一致。")
	for slot: int in 2:
		var prefix: String = "队伍槽 %d：" % (slot + 1)
		var template: Variant = preset.selected_character_template_ids[slot]
		if not template is String or not Normal.CHARACTERS.has(template) or not access.get("characters", []).has(template): result.append(prefix + "角色模板不存在或犬舍尚未拥有。")
		var values: Variant = preset.starting_skill_loadouts[slot]
		if not values is Array or values.size() != Loadout.ACTIVE_SKILL_CAPACITY:
			result.append(prefix + "须保存三个槽位，前两槽装备、第三槽留空。")
			continue
		if not values.all(func(id: Variant) -> bool: return id is String):
			result.append(prefix + "技能 ID 格式无效。")
			continue
		if values[0].is_empty() or values[1].is_empty() or not values[2].is_empty(): result.append(prefix + "开局仅装备两个技能，第三槽留空。")
		var skills: Array[String] = []
		skills.assign(values)
		for id: String in skills:
			if not id.is_empty() and not access.get("skills", []).has(id): result.append(prefix + "技能未研究或无效：" + id)
		var selected_trait: Variant = preset.starting_trait_config[slot]
		if not selected_trait is String:
			result.append(prefix + "特质 ID 格式无效。")
			continue
		if not selected_trait.is_empty() and not access.get("traits", []).has(selected_trait): result.append(prefix + "特质尚未研究：" + selected_trait)
		var traits: Array[String] = []
		if not selected_trait.is_empty(): traits.append(selected_trait)
		var error: String = Loadout.validate_loadout(0, skills, traits)
		if not error.is_empty(): result.append(prefix + error)
	var deck_error: String = validate_deck(preset.get("starting_deck_config"), access.get("cards", []))
	if not deck_error.is_empty(): result.append(deck_error)
	return result


static func validate_deck(values: Variant, allowed: Array) -> String:
	return DeckRules.validate(values, allowed)
