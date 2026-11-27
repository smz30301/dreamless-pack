extends RefCounted

const Existing = preload("res://run/run_survival_config.gd")
const Cards = preload("res://cards/card_catalog.gd")
const INITIAL_FOOD: int = Existing.INITIAL_FOOD
const INITIAL_CURRENCY: int = Existing.INITIAL_CURRENCY
const FOOD_PER_MEMBER: int = Existing.FOOD_PER_MEMBER
const WIN_BUDGET := {
	1: {"food": 2, "currency": 3},
	2: {"food": 2, "currency": 3},
	3: {"food": 2, "currency": 3},
	4: {"food": 2, "currency": 3},
}
const PRODUCTS: Array[Dictionary] = [
	{"id": "FOOD_PACK", "title": "口粮包", "price": 2, "stock": 2, "food": 4},
	{"id": "MEDICAL", "title": "基础医疗", "price": 3, "stock": 1, "heal_fraction": 0.35},
	{"id": "CALM", "title": "安神服务", "price": 2, "stock": 1, "calm": 3},
	{"id": "CARD_TRAINING", "title": "队伍战术训练", "price": 4, "stock": 1, "offer_card": true},
]
const CAMP_FORAGE: int = Existing.CAMP_FOOD
const CAMP_HEAL: float = Existing.HEAL_FRACTION
const CAMP_CALM: int = Existing.CALM_STRESS
const CAMP_TRAINING_FOOD: int = 3


static func card_for(deck: RefCounted, seed_value: int) -> String:
	var candidates: Array[String] = []
	for card: Resource in Cards.get_cards():
		if deck.can_add_card(card.id): candidates.append(card.id)
	candidates.sort()
	if candidates.is_empty(): return ""
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	return candidates[rng.randi_range(0, candidates.size() - 1)]
