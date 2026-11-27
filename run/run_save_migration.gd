extends RefCounted

const DogRecord = preload("res://meta/persistent_dog_record.gd")
const StatGenerator = preload("res://characters/normal_stat_generator.gd")


static func upgrade(snapshot: Dictionary) -> Dictionary:
	var result := _upgrade_individuals(snapshot)
	if result.get("run_save_version") == 5 and result.get("run") is Dictionary and result.run.get("state") is Dictionary:
		result.run.state["damage_profile"] = preload("res://data/balance/balance_data_service.gd").damage_profile(true).duplicate(true)
		result.run_save_version = 6
	return result


static func _upgrade_individuals(snapshot: Dictionary) -> Dictionary:
	var result: Dictionary = snapshot.duplicate(true)
	if result.get("run_save_version") not in [1, 2, 3, 4]: return result
	if not result.get("run") is Dictionary or not result.run.get("state") is Dictionary or not result.run.get("members") is Array: return result
	if result.run_save_version == 1:
		result.run.state["survival_rules_version"] = 0
		for member: Variant in result.run.members:
			if member is Dictionary: _member(member)
	result.run_save_version = 5
	if not result.run.state.has("recruit_opportunities"): result.run.state["recruit_opportunities"] = {}
	if not result.run.state.has("active_recruitment_source"): result.run.state["active_recruitment_source"] = ""
	if not result.run.state.has("flee_history"): result.run.state["flee_history"] = []
	result.run.state["individual_run_token"] = ""
	for member: Variant in result.run.members:
		if member is Dictionary and not member.has("persistent_dog_snapshot"): member["persistent_dog_snapshot"] = {}
	var battle: Variant = result.get("battle")
	if battle is Dictionary and not battle.is_empty() and battle.get("units") is Array:
		for actor: Variant in battle.units:
			if actor is Dictionary and actor.get("kind") == "PLAYER" and actor.get("state") is Dictionary:
				if not actor.state.has("mental_rules_enabled"): actor.state["mental_rules_enabled"] = false
				if not actor.state.has("fled"): actor.state["fled"] = false
		if battle.get("state") is Dictionary and not battle.state.has("rescue_context"): battle.state["rescue_context"] = {}
	var models: Variant = result.get("models")
	if models is Dictionary:
		var shop: Variant = models.get("shop_model")
		if shop is Dictionary and shop.get("pending") is Dictionary:
			var member: Variant = shop.pending.get("member_snapshot")
			if member is Dictionary and not member.is_empty():
				_member(member)
				member.erase("mental_state")
				if not member.has("persistent_dog_snapshot"): member["persistent_dog_snapshot"] = {}
	# Old regression fixtures explicitly retain the historical template contract.
	if OS.get_environment("DOGDUNGEON_LEGACY_CHARACTER_FIXTURE") == "1": return result
	_individualize(result)
	return result


static func _individualize(result: Dictionary) -> void:
	var token: String = str(result.get("campaign_id", ""))
	result.run.state.individual_run_token = token
	var member_dogs: Dictionary = {}
	var candidate_dogs: Dictionary = {}
	for member: Variant in result.run.members:
		if not member is Dictionary or not member.get("stats_snapshot") is Dictionary or not member.get("run_member_id") is String or not member.get("template_id") is String: continue
		var identity: String = "DOG_LEGACY_" + (token + "|" + member.run_member_id).sha256_text().substr(0, 32)
		var seed_value: int = StatGenerator.derive_seed(0, "LEGACY_STATS|" + token + "|" + member.run_member_id)
		var dog: Dictionary = DogRecord.create(member.template_id, identity, seed_value, -1, str(member.get("display_name", "")), member.stats_snapshot)
		if dog.is_empty(): continue
		member_dogs[member.run_member_id] = dog
	for history: Variant in result.run.state.get("recruitment_history", []):
		if history is Dictionary and history.get("candidate_id") is String and member_dogs.has(history.get("run_member_id")):
			candidate_dogs[history.candidate_id] = member_dogs[history.run_member_id]
	_rewrite(result, token, member_dogs, candidate_dogs)
	var access: Variant = result.run.state.get("_content_snapshot")
	if access is Dictionary and not access.is_empty() and access.get("build") is Dictionary:
		access["individual_dogs"] = {}
		var selected: Array = []
		for index: int in mini(2, result.run.members.size()):
			var member: Dictionary = result.run.members[index]
			var dog: Dictionary = member_dogs.get(member.get("run_member_id"), {})
			if dog.is_empty(): continue
			selected.append(dog.persistent_dog_id)
			access.individual_dogs[dog.persistent_dog_id] = dog.duplicate(true)
		access.build["schema_version"] = 2
		access.build["selected_persistent_dog_ids"] = selected
	var battle: Variant = result.get("battle")
	if battle is Dictionary and not battle.is_empty() and battle.get("units") is Array:
		battle.version = 2
		for actor: Variant in battle.units:
			if actor is Dictionary and actor.get("kind") == "PLAYER" and member_dogs.has(actor.get("id")):
				actor["persistent_dog_snapshot"] = member_dogs[actor.id].duplicate(true)
		if battle.get("state") is Dictionary:
			for entry: Variant in battle.state.get("run_initial_members", []):
				if entry is Dictionary and member_dogs.has(entry.get("run_member_id")):
					entry["persistent_dog_snapshot"] = member_dogs[entry.run_member_id].duplicate(true)
					entry["persistent_dog_id"] = member_dogs[entry.run_member_id].persistent_dog_id


static func _rewrite(value: Variant, token: String, members: Dictionary, candidates: Dictionary) -> void:
	if value is Array:
		for item: Variant in value: _rewrite(item, token, members, candidates)
	elif value is Dictionary:
		if value.get("run_member_id") is String and value.get("stats_snapshot") is Dictionary and members.has(value.run_member_id):
			value["persistent_dog_id"] = members[value.run_member_id].persistent_dog_id
			value["persistent_dog_snapshot"] = members[value.run_member_id].duplicate(true)
		if value.get("candidate_id") is String and value.get("template_id") is String and value.get("stats_snapshot") is Dictionary and value.get("recruit_seed") is int:
			var dog: Dictionary = candidates.get(value.candidate_id, {})
			if dog.is_empty():
				var identity: String = "DOG_LEGACY_CANDIDATE_" + (token + "|" + value.candidate_id).sha256_text().substr(0, 32)
				var seed_value: int = StatGenerator.derive_seed(0, "LEGACY_CANDIDATE|" + token + "|" + value.candidate_id)
				dog = DogRecord.create(value.template_id, identity, seed_value, -1, str(value.get("display_name", "")), value.stats_snapshot)
			if not dog.is_empty(): value["persistent_dog"] = dog.duplicate(true)
		for key: Variant in value.keys():
			if key not in ["persistent_dog_snapshot", "persistent_dog"]: _rewrite(value[key], token, members, candidates)


static func _member(member: Dictionary) -> void:
	for field: String in ["injuries", "injury_battle_ids", "injury_history"]:
		if not member.has(field): member[field] = []
