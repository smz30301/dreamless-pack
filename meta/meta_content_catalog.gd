extends RefCounted

const Skills = preload("res://meta/skill_research_catalog.gd")
const Traits = preload("res://meta/trait_research_catalog.gd")
const Cards = preload("res://meta/card_research_catalog.gd")
const COSTS: Dictionary = {"skills": Skills.RESEARCH_COST, "traits": 12, "cards": 8}


static func ids(kind: String) -> Array[String]:
	match kind:
		"skills": return Skills.ids()
		"traits": return Traits.ids()
		"cards": return Cards.ids()
	return []


static func valid_ids(kind: String, values: Variant) -> bool:
	if not values is Array: return false
	var legal: Array[String] = ids(kind)
	var seen: Dictionary = {}
	for id: Variant in values:
		if not id is String or not legal.has(id) or seen.has(id): return false
		seen[id] = true
	return true


static func entry(kind: String, id: String, unlocked: Array = []) -> Dictionary:
	if not ids(kind).has(id): return {}
	if kind == "skills": return Skills.entry(id, unlocked)
	var definition: Resource = Traits.Catalog.get_trait(id) if kind == "traits" else Cards.Catalog.get_card(id)
	var result: Dictionary = {"id": id, "display_name": definition.display_name, "description": preload("res://combat/combat_scaling_calculator.gd").description_text(definition) if kind == "cards" else definition.description,
		"unlocked": unlocked.has(id), "research_cost": COSTS[kind], "setup_tags": definition.setup_tags.duplicate(), "payoff_tags": definition.payoff_tags.duplicate()}
	if kind == "cards": result.merge({"ap_cost": definition.ap_cost, "range": definition.range})
	return result


static func filter_pool(kind: String, pool: Array, allowed: Array) -> Array:
	var result: Array = []
	var seen: Dictionary = {}
	var legal: Array[String] = ids(kind)
	for item: Variant in pool:
		var id: String = str(item) if item is String else (str(item.trait_id) if item is Traits.Catalog.TraitData else (str(item.id) if item is Cards.Catalog.CardData else ""))
		if allowed.has(id) and legal.has(id) and not seen.has(id): seen[id] = true
	var ordered: Array = seen.keys()
	ordered.sort()
	for id: String in ordered: result.append(Traits.Catalog.get_trait(id) if kind == "traits" else Cards.Catalog.get_card(id))
	return result
