extends RefCounted

# Stage13A first-pass test parameters; no enemy or formal character balance changes.
const INITIAL_FOOD: int = 12
const INITIAL_CURRENCY: int = 0
const FOOD_PER_MEMBER: int = 1
const VICTORY_FOOD: int = 2
const VICTORY_CURRENCY: int = 3
const HUNGER_GAIN: int = 1
const FED_HUNGER_RECOVERY: int = 1
const HUNGER_STRESS: int = 2
const MAX_STRESS: int = 6
const CAMP_FOOD: int = 4
const HEAL_FRACTION: float = 0.35
const CALM_STRESS: int = 3
const SHOP_PRODUCTS: Array[Dictionary] = [
	{"id": "FOOD_PACK", "title": "口粮包", "price": 2, "stock": 2, "food": 4},
	{"id": "MEDICAL", "title": "基础医疗", "price": 3, "stock": 1, "heal_fraction": HEAL_FRACTION},
	{"id": "CALM", "title": "安神服务", "price": 2, "stock": 1, "calm": CALM_STRESS},
]
