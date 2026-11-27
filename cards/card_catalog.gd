extends RefCounted

const Balance = preload("res://data/balance/balance_data_service.gd")

const CardData = preload("res://cards/card_data.gd")
static var CARDS: Dictionary = Balance.apply_catalog("cards", {
	"strike": preload("res://cards/data/strike.tres"),
	"dash": preload("res://cards/data/dash.tres"),
	"tactical_step": preload("res://cards/data/tactical_step.tres"),
	"shove": preload("res://cards/data/shove.tres"),
	"first_aid": preload("res://cards/data/first_aid.tres"),
	"heavy_bite": preload("res://cards/data/heavy_bite.tres"),
	"stand_firm": preload("res://cards/data/stand_firm.tres"),
	"quick_shot": preload("res://cards/data/quick_shot.tres"),
	"distracting_bark": preload("res://cards/data/distracting_bark.tres"),
})


static func get_card(id: String) -> CardData:
	return CARDS.get(id) as CardData


static func is_playable(definition: CardData) -> bool:
	return definition != null and CARDS.get(definition.id) == definition


static func get_cards() -> Array[CardData]:
	var definitions: Array[CardData] = []
	for id: String in CARDS:
		definitions.append(get_card(id))
	return definitions


static func initial_deck_ids() -> Array[String]:
	var ids: Array[String] = []
	# 在调用时读取场景属性，避免 State 脚本加载时循环预载 Battle，也不创建临时节点。
	var scene: PackedScene = load("res://scenes/battle_test.tscn") as PackedScene
	if scene == null:
		return ids
	var state: SceneState = scene.get_state()
	for node_index: int in state.get_node_count():
		if state.get_node_name(node_index) != &"DeckManager":
			continue
		for property_index: int in state.get_node_property_count(node_index):
			if state.get_node_property_name(node_index, property_index) != &"starting_deck":
				continue
			var definitions: Variant = state.get_node_property_value(node_index, property_index)
			if not definitions is Array:
				return ids
			for definition: Variant in definitions:
				if not definition is CardData or not is_playable(definition):
					ids.clear()
					return ids
				ids.append(definition.id)
			return ids
	return ids
