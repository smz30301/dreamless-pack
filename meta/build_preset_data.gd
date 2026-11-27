extends RefCounted

const VERSION: int = 1
const INDIVIDUAL_VERSION: int = 2
const Cards = preload("res://cards/card_catalog.gd")
const Member = preload("res://run/run_party_member_state.gd")


static func defaults(owned: Array, skills: Array, dogs: Dictionary = {}, individual_mode: bool = false) -> Dictionary:
	var templates: Array = ["DOG_A", "DOG_B"]
	var loadouts: Array = [["bodyguard", "battering_ram", ""], ["mark_prey", "rescue_step", ""]]
	for slot: int in 2:
		if not owned.has(templates[slot]): templates[slot] = owned[0] if not owned.is_empty() else ""
		if not skills.has(loadouts[slot][0]) or not skills.has(loadouts[slot][1]):
			loadouts[slot] = [skills[0] if skills.size() > 0 else "", skills[1] if skills.size() > 1 else "", ""]
	var record: Dictionary = {"schema_version": VERSION, "build_id": "", "display_name": "基础构筑",
		"selected_character_template_ids": templates, "starting_skill_loadouts": loadouts,
		"starting_trait_config": ["", ""], "starting_deck_config": Cards.initial_deck_ids(),
		"created_at": 0, "updated_at": 0}
	if individual_mode:
		record.schema_version = INDIVIDUAL_VERSION
		record["selected_persistent_dog_ids"] = []
		var eligible: Array = []
		for id: String in dogs:
			if preload("res://meta/persistent_dog_service.gd").deployment_error(dogs[id]).is_empty(): eligible.append(id)
		var chosen: Array = []
		for slot: int in 2:
			var id: String = ""
			for value: String in eligible:
				if not chosen.has(value) and dogs[value].breed_template_id == templates[slot]: id = value; break
			if id.is_empty():
				for value: String in eligible:
					if not chosen.has(value): id = value; break
			chosen.append(id)
			record.selected_persistent_dog_ids.append(id)
			if not id.is_empty(): record.selected_character_template_ids[slot] = dogs[id].breed_template_id
	return record


static func members(preset: Dictionary, dogs: Dictionary = {}) -> Array:
	var result: Array = []
	for slot: int in 2:
		var skills: Array[String] = []
		skills.assign(preset.starting_skill_loadouts[slot])
		if preset.get("schema_version") == INDIVIDUAL_VERSION:
			var dog: Dictionary = dogs.get(preset.get("selected_persistent_dog_ids", ["", ""])[slot], {})
			if dog.is_empty(): return []
			result.append(Member.create_from_persistent("RUN_DOG_%d" % (slot + 1), dog, skills, preset.starting_trait_config[slot]))
			continue
		result.append(Member.create_for_setup("RUN_DOG_%d" % (slot + 1), preset.selected_character_template_ids[slot], skills, preset.starting_trait_config[slot]))
	return result
