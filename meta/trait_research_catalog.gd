extends RefCounted

const Catalog = preload("res://traits/trait_catalog.gd")
const INITIAL: Array[String] = ["thick_fur", "steady_nerves", "field_medic", "quick_footwork"]


static func ids() -> Array[String]:
	var result: Array[String] = []
	for id: String in Catalog.TRAITS:
		if Catalog.is_equippable(Catalog.TRAITS[id]): result.append(id)
	result.sort()
	return result


static func initial_ids() -> Array[String]:
	var result: Array[String] = INITIAL.duplicate()
	result.sort()
	return result
