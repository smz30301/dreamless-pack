extends RefCounted

const Cards = preload("res://cards/card_catalog.gd")
const StartingRules = preload("res://cards/starting_deck_rules.gd")

var initial_card_ids: Array[String] = []
var card_definition_ids: Array[String] = []
var cards_acquired: Array[String] = []
var max_copy_per_card: int = 3
var _configured_initial: Array[String] = []
var _allowed_cards: Array[String] = []
var _uses_build: bool = false


func _init() -> void:
	initial_card_ids.assign(Cards.initial_deck_ids())
	card_definition_ids.assign(initial_card_ids)


func count_card(id: String) -> int:
	return card_definition_ids.count(id)


func configure_initial(ids: Array[String], allowed: Array[String]) -> bool:
	if _uses_build or not cards_acquired.is_empty() or card_definition_ids != Cards.initial_deck_ids() or not StartingRules.validate(ids, allowed).is_empty(): return false
	_uses_build = true
	_configured_initial = ids.duplicate()
	_allowed_cards = allowed.duplicate()
	initial_card_ids = ids.duplicate()
	card_definition_ids = ids.duplicate()
	return true


func can_add_card(id: String) -> bool:
	return Cards.is_playable(Cards.get_card(id)) and (not _uses_build or _allowed_cards.has(id)) and count_card(id) < max_copy_per_card and validate().is_empty()


func add_card(id: String) -> bool:
	if not can_add_card(id):
		return false
	card_definition_ids.append(id)
	cards_acquired.append(id)
	return true


func validate() -> String:
	if _uses_build:
		if initial_card_ids != _configured_initial or max_copy_per_card != StartingRules.MAX_COPIES or not StartingRules.validate(initial_card_ids, _allowed_cards).is_empty(): return "Build 初始牌库快照无效或已被更改。"
	elif initial_card_ids.is_empty() or initial_card_ids != Cards.initial_deck_ids():
		return "Run 初始牌库必须来自当前战斗场景的正式牌定义。"
	if card_definition_ids.is_empty() or max_copy_per_card < 1:
		return "Run 牌库不能为空，单卡数量上限必须大于零。"
	var counts: Dictionary = {}
	for id: String in card_definition_ids:
		if _uses_build and not _allowed_cards.has(id): return "Run 牌库包含本局尚未解锁卡牌：" + id
		if not Cards.is_playable(Cards.get_card(id)):
			return "Run 牌库包含未知或测试卡牌：" + id
		counts[id] = int(counts.get(id, 0)) + 1
		if counts[id] > max_copy_per_card:
			return "Run 单张卡牌不能超过 %d 份：%s" % [max_copy_per_card, id]
	var expected: Array[String] = initial_card_ids.duplicate()
	for id: String in cards_acquired:
		if not Cards.is_playable(Cards.get_card(id)):
			return "Run 加卡记录包含未知或测试卡牌：" + id
		expected.append(id)
	var current: Array[String] = card_definition_ids.duplicate()
	expected.sort()
	current.sort()
	if current != expected:
		return "Run 当前牌库与初始牌库及加卡记录不一致。"
	return ""


func export_data() -> Dictionary:
	return {
		"initial_card_ids": initial_card_ids.duplicate(),
		"card_definition_ids": card_definition_ids.duplicate(),
		"cards_acquired": cards_acquired.duplicate(),
		"max_copy_per_card": max_copy_per_card,
	}
