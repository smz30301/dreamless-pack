extends RefCounted

const Kennel = preload("res://meta/kennel_state.gd")
const Record = preload("res://meta/persistent_dog_record.gd")
const Service = preload("res://meta/persistent_dog_service.gd")
const Normal = preload("res://characters/normal_character_catalog.gd")


static func upgrade_meta(raw: Dictionary, source_identity: String = "") -> Dictionary:
	if raw.get("meta_version", -1) != 1: return raw.duplicate(true)
	var result: Dictionary = raw.duplicate(true)
	var previous: Variant = result.get("kennel_data", {})
	if not previous is Dictionary or previous.get("kennel_version", 1) != 1: return result
	var kennel: Dictionary = Kennel.defaults(true)
	for key: String in previous:
		if kennel.has(key): kennel[key] = previous[key].duplicate(true) if previous[key] is Dictionary or previous[key] is Array else previous[key]
	kennel.kennel_version = 2
	kennel.profile_namespace = source_identity if not source_identity.is_empty() else ("UNPERSISTED_LEGACY_META1|" + JSON.stringify(raw, "", true)).sha256_text().substr(0, 32)
	var owned: Variant = kennel.owned_characters
	if not owned is Array: return result
	for breed: Variant in owned:
		if not breed is String or not Normal.CHARACTERS.has(breed): continue
		var id: String = "DOG_MIGRATED_" + (kennel.profile_namespace + "|" + breed).sha256_text().substr(0, 32)
		var template := Normal.get_character(breed)
		var stats: Dictionary = Record.Generator.birth_profile(breed, 1).stats.duplicate(true)
		kennel.persistent_dogs[id] = Record.create(breed, id, Service.seed_for("LEGACY", id), Service.seed_for("VISUAL", id), template.display_name, stats)
		kennel.individual_sequence += 1
	kennel.individuals_initialized = not kennel.persistent_dogs.is_empty()
	if kennel.individuals_initialized:
		for breed: String in ["DOG_A", "DOG_B"]:
			var count: int = kennel.persistent_dogs.values().filter(func(dog: Dictionary) -> bool: return dog.breed_template_id == breed).size()
			while count < 2:
				var identity: String = "%s|MIGRATION_STARTER|%s|%d" % [kennel.profile_namespace, breed, count]
				var id: String = "DOG_" + identity.sha256_text().substr(0, 32)
				kennel.persistent_dogs[id] = Record.create(breed, id, Service.seed_for("STATS", identity), Service.seed_for("VISUAL", identity), "伙伴%d" % (kennel.individual_sequence + 1))
				kennel.individual_sequence += 1
				if not kennel.owned_characters.has(breed): kennel.owned_characters.append(breed)
				if not kennel.discovered_characters.has(breed): kennel.discovered_characters.append(breed)
				count += 1
	kennel.individual_receipts["MIGRATION:1:2"] = {"kind": "MIGRATION", "dog_id": "", "run_token": "", "source_id": "META1"}
	result.meta_version = 2
	result["kennel_data"] = kennel
	return result
