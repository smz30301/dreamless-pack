extends RefCounted

const Balance = preload("res://data/balance/balance_data_service.gd")

const CharacterData = preload("res://characters/character_data.gd")
static var CHARACTERS: Dictionary = Balance.apply_catalog("characters", {
	"DOG_A": preload("res://characters/data/dog_a.tres"),
	"DOG_B": preload("res://characters/data/dog_b.tres"),
	"TIANYUAN_HOUND": preload("res://characters/data/tianyuan_hound.tres"),
	"GERMAN_SHEPHERD": preload("res://characters/data/german_shepherd.tres"),
	"BORDER_COLLIE": preload("res://characters/data/border_collie.tres"),
	"GREYHOUND": preload("res://characters/data/greyhound.tres"),
	"LABRADOR": preload("res://characters/data/labrador.tres"),
	"GOLDEN_RETRIEVER": preload("res://characters/data/golden_retriever.tres"),
	"CORGI": preload("res://characters/data/corgi.tres"),
	"POODLE": preload("res://characters/data/poodle.tres"),
	"HUSKY": preload("res://characters/data/husky.tres"),
	"BEAGLE": preload("res://characters/data/beagle.tres"),
	"JACK_RUSSELL": preload("res://characters/data/jack_russell.tres"),
	"SHIBA": preload("res://characters/data/shiba.tres"),
	"SCHNAUZER": preload("res://characters/data/schnauzer.tres"),
	"DOBERMAN": preload("res://characters/data/doberman.tres"),
})


static func get_character(id: String) -> CharacterData:
	return CHARACTERS.get(id) as CharacterData


static func get_characters() -> Array[CharacterData]:
	var definitions: Array[CharacterData] = []
	for id: String in CHARACTERS:
		definitions.append(get_character(id))
	return definitions


static func validate_all() -> String:
	for id: String in CHARACTERS:
		var definition := get_character(id)
		if definition == null or definition.character_id != id:
			return "普通角色目录 ID 与模板不一致：" + id
		if definition.character_kind != CharacterData.CharacterKind.NORMAL or definition.special_profile != null:
			return "普通角色目录不能包含特殊角色：" + id
		if definition.display_name.strip_edges().is_empty() or definition.marker.strip_edges().is_empty():
			return "普通角色模板必须有犬种显示名和标记：" + id
		if definition.stats == null or definition.default_loadout == null:
			return "普通角色模板缺少属性或默认配置：" + id
		var stats := definition.stats
		if stats.max_hp < 1 or stats.attack_power < 0 or stats.agility < 0 or stats.spell_power < 0 or stats.composure < 0:
			return "普通角色模板属性无效：" + id
		if definition.max_ap < 1 or definition.move_range < 0 or definition.attack_range < 1 or definition.attack_ap_cost < 1:
			return "普通角色模板行动参数无效：" + id
		var error := definition.default_loadout.validate(definition.character_kind)
		if not error.is_empty():
			return id + "：" + error
		if id not in ["DOG_A", "DOG_B"] and (definition.default_loadout.active_skill_ids != ["", "", ""] or not definition.default_loadout.trait_id.is_empty()):
			return "新增普通角色模板必须使用三个空技能槽且无特质：" + id
	return ""

