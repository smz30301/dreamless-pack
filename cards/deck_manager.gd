extends Node

signal presentation_event(event: Dictionary)

const CardData = preload("res://cards/card_data.gd")
const Scaling = preload("res://combat/combat_scaling_calculator.gd")
const CardInstance = preload("res://cards/card_instance.gd")
const MAX_HAND_SIZE: int = 5
const STRIKE = preload("res://cards/data/strike.tres")
const DASH = preload("res://cards/data/dash.tres")
const STEP = preload("res://cards/data/tactical_step.tres")
const SHOVE = preload("res://cards/data/shove.tres")
const AID = preload("res://cards/data/first_aid.tres")

@export var starting_deck: Array[CardData] = [STRIKE, STRIKE, STRIKE, DASH, DASH, STEP, STEP, SHOVE, SHOVE, AID]
## -1 randomizes a local generator; a nonnegative seed makes test draws repeatable.
@export var shuffle_seed: int = -1

var draw_pile: Array[CardInstance] = []
var hand: Array[CardInstance] = []
var discard_pile: Array[CardInstance] = []
var total_cards: int = 0
var _all_cards: Array[CardInstance] = []
var _rng := RandomNumberGenerator.new()
var _presentation_serial: int = 0
var _collecting_draw_events: bool = false
var _draw_events: Array[Dictionary] = []


func initialize_deck() -> void:
	draw_pile.clear()
	hand.clear()
	discard_pile.clear()
	_all_cards.clear()
	_presentation_serial = 0
	_collecting_draw_events = false
	_draw_events.clear()
	if shuffle_seed < 0:
		_rng.randomize()
	else:
		_rng.seed = shuffle_seed
	for definition in starting_deck:
		assert(definition != null, "Starting deck contains a missing card definition.")
		var card := CardInstance.new(_all_cards.size() + 1, definition)
		_all_cards.append(card)
		draw_pile.append(card)
	total_cards = _all_cards.size()
	shuffle_deck()
	assert(validate_deck_integrity(), "Deck integrity failed after initialization.")


func shuffle_deck() -> void:
	for index in range(draw_pile.size() - 1, 0, -1):
		var other := _rng.randi_range(0, index)
		var card := draw_pile[index]
		draw_pile[index] = draw_pile[other]
		draw_pile[other] = card


func configure_opening(hand_ids: Array[String], next_draw_ids: Array[String]) -> bool:
	# 只重排现有实体牌；顺序为下一张先抽，不复制或生成额外卡牌。
	if hand_ids.size() > MAX_HAND_SIZE or not hand.is_empty() or not discard_pile.is_empty():
		return false
	var pool: Array[CardInstance] = draw_pile.duplicate()
	var chosen: Array[CardInstance] = []
	for id in hand_ids + next_draw_ids:
		var found: CardInstance = null
		for card in pool:
			if card.data.id == id:
				found = card
				break
		if found == null:
			return false
		pool.erase(found)
		chosen.append(found)
	hand.assign(chosen.slice(0, hand_ids.size()))
	var ordered: Array[CardInstance] = []
	ordered.assign(chosen.slice(hand_ids.size()))
	ordered.reverse()
	draw_pile.assign(pool)
	draw_pile.append_array(ordered)
	assert(validate_deck_integrity(), "Deck integrity failed after opening setup")
	return true


func draw_card() -> CardInstance:
	if hand.size() >= MAX_HAND_SIZE:
		return null
	if draw_pile.is_empty():
		reshuffle_discard_into_draw()
	if draw_pile.is_empty():
		return null
	var card: CardInstance = draw_pile.pop_back()
	hand.append(card)
	assert(validate_deck_integrity(), "Deck integrity failed after draw.")
	_emit_presentation("CARD_DRAW", card, hand.size() - 1)
	return card


func draw_cards(count: int) -> void:
	_collecting_draw_events = true
	for index in range(maxi(0, count)):
		if draw_card() == null:
			break
	_collecting_draw_events = false
	_emit_draw_batch()


func discard_card(card: CardInstance, reason: String = "DISCARD") -> bool:
	if not hand.has(card):
		return false
	var hand_index: int = hand.find(card)
	hand.erase(card)
	discard_pile.append(card)
	assert(validate_deck_integrity(), "Deck integrity failed after discard.")
	_emit_presentation("CARD_PLAY" if reason == "PLAY" else "CARD_DISCARD", card, hand_index)
	return true


func discard_hand() -> void:
	for card: CardInstance in hand.duplicate():
		discard_card(card)


func reshuffle_discard_into_draw() -> void:
	if not draw_pile.is_empty() or discard_pile.is_empty():
		return
	draw_pile.append_array(discard_pile)
	discard_pile.clear()
	shuffle_deck()
	assert(validate_deck_integrity(), "Deck integrity failed after reshuffle.")
	_emit_presentation("DECK_SHUFFLE")


func _emit_presentation(kind: String, card: CardInstance = null, hand_index: int = -1) -> void:
	var description_source: Node2D = get_parent().get_node_or_null("HexGrid") as Node2D if get_parent() != null else null
	_presentation_serial += 1
	var hand_ids: Array[int] = []
	var draw_ids: Array[int] = []
	for entry: CardInstance in hand:
		hand_ids.append(entry.instance_id)
	for entry: CardInstance in draw_pile:
		draw_ids.append(entry.instance_id)
	hand_ids.make_read_only()
	draw_ids.make_read_only()
	var snapshot: Dictionary = {
		"kind": kind, "sequence": _presentation_serial,
		"instance_id": card.instance_id if card != null else 0,
		"card_id": card.data.id if card != null else "",
		"display_name": card.data.display_name if card != null else "洗牌",
		"description": Scaling.description_text(card.data, description_source) if card != null else "",
		"ap_cost": card.data.ap_cost if card != null else 0,
		"hand_index": hand_index, "hand_instance_ids": hand_ids,
		"draw_instance_ids": draw_ids, "draw_count": draw_pile.size(),
		"discard_count": discard_pile.size(), "hand_count": hand.size(),
	}
	snapshot.make_read_only()
	if _collecting_draw_events:
		_draw_events.append(snapshot)
	else:
		presentation_event.emit(snapshot)


func _emit_draw_batch() -> void:
	var events: Array[Dictionary] = _draw_events.duplicate()
	_draw_events.clear()
	var index: int = 0
	while index < events.size():
		if events[index].kind != "CARD_DRAW":
			presentation_event.emit(events[index])
			index += 1
			continue
		var group: Array[Dictionary] = []
		while index < events.size() and events[index].kind == "CARD_DRAW":
			group.append(events[index])
			index += 1
		group.make_read_only()
		for group_index: int in range(group.size()):
			var event: Dictionary = group[group_index].duplicate(true)
			event["draw_batch"] = group
			event["batch_follower"] = group_index > 0
			event.make_read_only()
			presentation_event.emit(event)


func validate_deck_integrity() -> bool:
	var cards: Array[CardInstance] = []
	cards.append_array(draw_pile)
	cards.append_array(hand)
	cards.append_array(discard_pile)
	if cards.size() != total_cards or _all_cards.size() != total_cards:
		return false
	var seen: Dictionary[int, bool] = {}
	for card in cards:
		if card == null or not _all_cards.has(card) or card.data == null or seen.has(card.instance_id):
			return false
		seen[card.instance_id] = true
	return true
