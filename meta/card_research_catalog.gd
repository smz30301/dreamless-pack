extends RefCounted

const Catalog = preload("res://cards/card_catalog.gd")


static func ids() -> Array[String]:
	var result: Array[String] = []
	for id: String in Catalog.CARDS:
		if Catalog.is_playable(Catalog.CARDS[id]): result.append(id)
	result.sort()
	return result


static func initial_ids() -> Array[String]:
	var result: Array[String] = []
	for id: String in Catalog.initial_deck_ids():
		if not result.has(id): result.append(id)
	result.sort()
	return result
