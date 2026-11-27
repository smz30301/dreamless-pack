extends RefCounted

const Config = preload("res://run/run_survival_config.gd")

var food: int = Config.INITIAL_FOOD
var currency: int = Config.INITIAL_CURRENCY
var food_gained_total: int = Config.INITIAL_FOOD
var food_consumed_total: int = 0
var shortage_count: int = 0
var food_history: Array[Dictionary] = []
var currency_gains: Array[Dictionary] = []
var currency_expenses: Array[Dictionary] = []
var movement_history: Array[Dictionary] = []
var receipts: Dictionary = {}


func valid() -> bool:
	return food >= 0 and currency >= 0 and food_gained_total >= 0 and food_consumed_total >= 0 and shortage_count >= 0


func can_grant(receipt_id: String, food_amount: int, currency_amount: int) -> bool:
	return valid() and not receipt_id.is_empty() and not receipts.has(receipt_id) and food_amount >= 0 and currency_amount >= 0


func grant(receipt_id: String, source: String, food_amount: int, currency_amount: int) -> bool:
	if not can_grant(receipt_id, food_amount, currency_amount): return false
	var row := {"receipt_id": receipt_id, "source": source, "food_before": food, "food_after": food + food_amount, "currency_before": currency, "currency_after": currency + currency_amount}
	food += food_amount
	currency += currency_amount
	food_gained_total += food_amount
	receipts[receipt_id] = true
	if food_amount > 0: food_history.append(row.duplicate(true))
	if currency_amount > 0: currency_gains.append(row.duplicate(true))
	return true


func commit_move(row: Dictionary) -> bool:
	if not valid() or receipts.has(row.receipt_id) or food != row.food_before or row.food_after < 0: return false
	food = row.food_after
	food_consumed_total += int(row.food_before) - int(row.food_after)
	shortage_count += 1 if row.shortage else 0
	movement_history.append(row.duplicate(true))
	receipts[row.receipt_id] = true
	return true


func can_purchase(receipt_id: String, price: int, food_amount: int) -> bool:
	return valid() and not receipt_id.is_empty() and not receipts.has(receipt_id) and price > 0 and currency >= price and food_amount >= 0


func purchase(receipt_id: String, source: String, price: int, food_amount: int) -> bool:
	if not can_purchase(receipt_id, price, food_amount): return false
	var row := {"receipt_id": receipt_id, "source": source, "price": price,
		"food_before": food, "food_after": food + food_amount, "currency_before": currency, "currency_after": currency - price}
	food += food_amount
	currency -= price
	food_gained_total += food_amount
	currency_expenses.append(row.duplicate(true))
	if food_amount > 0: food_history.append(row.duplicate(true))
	receipts[receipt_id] = true
	return true


func can_spend(receipt_id: String, food_cost: int, currency_cost: int) -> bool:
	return valid() and not receipt_id.is_empty() and not receipts.has(receipt_id) and food_cost >= 0 and currency_cost >= 0 and food >= food_cost and currency >= currency_cost


func spend(receipt_id: String, source: String, food_cost: int, currency_cost: int) -> bool:
	if not can_spend(receipt_id, food_cost, currency_cost): return false
	var row := {"receipt_id": receipt_id, "source": source, "price": currency_cost, "food_before": food, "food_after": food - food_cost, "currency_before": currency, "currency_after": currency - currency_cost}
	food -= food_cost
	currency -= currency_cost
	food_consumed_total += food_cost
	if food_cost > 0: food_history.append(row.duplicate(true))
	if currency_cost > 0: currency_expenses.append(row.duplicate(true))
	receipts[receipt_id] = true
	return true


func rollback_move(row: Dictionary) -> void:
	if movement_history.is_empty() or movement_history.back() != row: return
	food = row.food_before
	food_consumed_total -= int(row.food_before) - int(row.food_after)
	shortage_count -= 1 if row.shortage else 0
	movement_history.pop_back()
	receipts.erase(row.receipt_id)


func export_data() -> Dictionary:
	return {"food": food, "currency": currency, "food_gained_total": food_gained_total,
		"food_consumed_total": food_consumed_total, "shortage_count": shortage_count,
		"food_history": food_history.duplicate(true), "currency_gains": currency_gains.duplicate(true),
		"currency_expenses": currency_expenses.duplicate(true), "movement_history": movement_history.duplicate(true), "receipts": receipts.duplicate(true)}
