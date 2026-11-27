extends RefCounted

const Encounters = preload("res://encounters/encounter_manager.gd")
const Definition = preload("res://combat/boss_encounter_definition.gd")


static func prepare(encounter_id: String, battlefield_id: String, mechanic: Dictionary) -> Resource:
	if not Definition.validate(mechanic).is_empty(): return null
	for original: Resource in Encounters.ENCOUNTERS:
		if original.encounter_id != encounter_id: continue
		var encounter: Resource = original.duplicate(true)
		encounter.battlefield_id = battlefield_id
		if not mechanic.is_empty() and not encounter.enemy_spawns.any(func(spawn: Resource) -> bool: return spawn.enemy_type == mechanic.carrier_id): return null
		return encounter
	return null
