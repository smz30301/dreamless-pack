extends RefCounted

const TraitData = preload("res://traits/trait_data.gd")
const TRAITS: Dictionary = {
	"thick_fur": preload("res://traits/data/thick_fur.tres"),
	"steady_nerves": preload("res://traits/data/steady_nerves.tres"),
	"predator_instinct": preload("res://traits/data/predator_instinct.tres"),
	"field_medic": preload("res://traits/data/field_medic.tres"),
	"arcane_conduit": preload("res://traits/data/arcane_conduit.tres"),
	"tenacious": preload("res://traits/data/tenacious.tres"),
	"quick_footwork": preload("res://traits/data/quick_footwork.tres"),
	"guardian_instinct": preload("res://traits/data/guardian_instinct.tres"),
	"pack_hunter": preload("res://traits/data/pack_hunter.tres"),
	"momentum": preload("res://traits/data/momentum.tres"),
	"opportunist": preload("res://traits/data/opportunist.tres"),
	"tactical_relay": preload("res://traits/data/tactical_relay.tres"),
	"empathic_heart": preload("res://traits/data/empathic_heart.tres"),
	"anchor_stance": preload("res://traits/data/anchor_stance.tres"),
	"second_wind": preload("res://traits/data/second_wind.tres"),
	"steady_aim": preload("res://traits/data/steady_aim.tres"),
}
static var SPECIAL_TRAITS: Dictionary = {
	"blood_scent": preload("res://traits/data/blood_scent.tres"),
}


static func get_trait(id: String) -> TraitData:
	if TRAITS.has(id):
		return TRAITS.get(id) as TraitData
	return SPECIAL_TRAITS.get(id) as TraitData


static func is_equippable(trait_definition: TraitData) -> bool:
	return trait_definition != null and trait_definition.availability_scope == TraitData.AvailabilityScope.NORMAL_LIBRARY and TRAITS.get(trait_definition.trait_id) == trait_definition


static func get_traits_by_scope(scope: int) -> Array[TraitData]:
	var result: Array[TraitData] = []
	for definitions: Dictionary in [TRAITS, SPECIAL_TRAITS]:
		for trait_definition: TraitData in definitions.values():
			if trait_definition.availability_scope == scope:
				result.append(trait_definition)
	return result


static func register_special_trait(trait_definition: TraitData) -> String:
	if trait_definition == null or trait_definition.trait_id.strip_edges().is_empty():
		return "特殊特质必须有非空 ID。"
	if trait_definition.availability_scope != TraitData.AvailabilityScope.SPECIAL_FIXED:
		return "特殊特质登记必须使用 SPECIAL_FIXED。"
	var existing := get_trait(trait_definition.trait_id)
	if existing != null and existing != trait_definition:
		return "特质 ID 已存在：" + trait_definition.trait_id
	SPECIAL_TRAITS[trait_definition.trait_id] = trait_definition
	return ""
