extends RefCounted

const Balance = preload("res://data/balance/balance_data_service.gd")

const CharacterData = preload("res://characters/character_data.gd")
const ProfileData = preload("res://characters/special/special_character_profile_data.gd")
const Resolver = preload("res://characters/special/special_rule_resolver.gd")
static var CHARACTERS: Dictionary = Balance.apply_catalog("characters", {
	"HEAVY_MASTIFF": preload("res://characters/special/data/heavy_mastiff.tres"),
	"KILLER_HOUND": preload("res://characters/special/data/killer_hound.tres"),
})


static func get_character(id: String) -> CharacterData:
	return CHARACTERS.get(id) as CharacterData


static func get_profile(id: String) -> ProfileData:
	var definition := get_character(id)
	return definition.special_profile as ProfileData if definition != null else null


static func validate_all() -> String:
	for id: String in CHARACTERS:
		var definition := get_character(id)
		if definition == null or definition.character_id != id:
			return "特殊角色目录 ID 与定义不一致：" + id
		var error := Resolver.validate_character(definition)
		if not error.is_empty():
			return id + "：" + error
	return ""
