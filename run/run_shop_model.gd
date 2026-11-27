extends RefCounted

const State = preload("res://run/run_state.gd")
const Room = preload("res://run/run_route_node_data.gd")
const Injuries = preload("res://run/run_injury_state.gd")
const Config = preload("res://run/run_survival_config.gd")
const AdventureEconomy = preload("res://content_integration/adventure_economy.gd")
const Seeds = preload("res://run/run_seed.gd")

var state: State
var node_id: String = ""
var recipient_id: String = ""
var pending: Dictionary = {}
var resolved: bool = false
var last_change: Dictionary = {}


func _init(run_state: State) -> void:
	state = run_state


func _current_node() -> RefCounted:
	if state == null or state.run_phase != State.RunPhase.REST_NODE or state.route_graph == null or not State.RouteProfile.uses_dungeon(state.route_profile): return null
	var node := state.route_graph.get_node(state.current_node_id)
	return node if node != null and node.node_type == Room.NodeType.SHOP else null


func begin_node() -> bool:
	var node := _current_node()
	if node == null or state.living_members().is_empty(): return false
	if node_id != node.node_id:
		node_id = node.node_id
		recipient_id = ""
		pending = {}
		resolved = false
		last_change = {}
	if not state.shop_inventories.has(node_id):
		var inventory: Dictionary = {}
		for product: Dictionary in definitions(): inventory[product.id] = product.stock
		state.shop_inventories[node_id] = inventory
	for visit: Dictionary in state.shop_visit_history:
		if visit.node_id == node_id:
			resolved = true
			last_change = visit.duplicate(true)
	return true


func _eligible() -> bool:
	var node := _current_node()
	return node != null and node.node_id == node_id and not resolved and not state.living_members().is_empty() and state.shop_inventories.has(node_id) and not state.shop_visit_history.any(func(row: Dictionary) -> bool: return row.node_id == node_id)


func definitions() -> Array[Dictionary]:
	var products: Array[Dictionary] = AdventureEconomy.PRODUCTS if state.uses_integration_adventure() else Config.SHOP_PRODUCTS
	var result: Array[Dictionary] = products.duplicate(true)
	if state.survival_rules_version >= 1: result.append(Injuries.SHOP_TREATMENT.duplicate(true))
	return result


func get_products() -> Array[Dictionary]:
	var products: Array[Dictionary] = []
	for definition: Dictionary in definitions():
		var product := definition.duplicate(true)
		product.stock = int(state.shop_inventories.get(node_id, {}).get(product.id, 0))
		if product.get("offer_card", false):
			var seed: int = Seeds.campaign_domain_seed("SHOP_CARD", state.run_seed, state.campaign.current_chapter, node_id)
			product["card_id"] = AdventureEconomy.card_for(state.run_deck_state, seed) if product.stock > 0 else ""
		products.append(product)
	return products


func get_recipient() -> RefCounted:
	for member: RefCounted in state.living_members():
		if member.run_member_id == recipient_id: return member
	return null


func select_member(id: String) -> bool:
	if not _eligible() or not pending.is_empty() or not state.active_party_member_ids.has(id): return false
	recipient_id = id
	return true


func quote(id: String) -> Dictionary:
	if not _eligible(): return {}
	var product: Dictionary = {}
	for row: Dictionary in get_products():
		if row.id == id: product = row
	if product.is_empty() or product.stock <= 0: return {}
	if product.get("offer_card", false) and String(product.card_id).is_empty(): return {}
	var receipt_id := "SHOP:%s:%s:%d" % [node_id, id, _purchase_count(id)]
	var food_amount: int = int(product.get("food", 0))
	if not state.supply.can_purchase(receipt_id, product.price, food_amount): return {}
	var member := get_recipient()
	var care: bool = product.get("treat_injury", false)
	var targeted: bool = product.has("heal_fraction") or product.has("calm") or care
	var hp_before: int = 0
	var hp_after: int = 0
	var stress_before: int = 0
	var stress_after: int = 0
	if targeted:
		if member == null: return {}
		hp_before = member.current_hp
		stress_before = member.current_stress
		if hp_before > int(member.stats_snapshot.max_hp) or stress_before < 0 or stress_before > Config.MAX_STRESS: return {}
		hp_after = mini(member.stats_snapshot.max_hp, hp_before + ceili(float(member.stats_snapshot.max_hp) * float(product.get("heal_fraction", 0.0))))
		stress_after = maxi(0, stress_before - int(product.get("calm", 0)))
		if care and Injuries.active(member).is_empty(): return {}
		if not care and hp_after == hp_before and stress_after == stress_before: return {}
	var transaction := {"type": "PURCHASE", "receipt_id": receipt_id, "node_id": node_id, "layer_index": _current_node().layer_index,
		"product_id": id, "product_title": product.title, "price": product.price, "stock_before": product.stock, "stock_after": int(product.stock) - 1,
		"run_member_id": member.run_member_id if targeted else "", "display_name": member.display_name if targeted else "共享补给",
		"member_snapshot": member.export_data() if targeted else {},
		"food_before": state.supply.food, "food_after": state.supply.food + food_amount,
		"currency_before": state.supply.currency, "currency_after": state.supply.currency - int(product.price),
		"hp_before": hp_before, "hp_after": hp_after, "stress_before": stress_before, "stress_after": stress_after}
	if care: transaction["injury_id"] = Injuries.active(member).injury_id
	if product.get("offer_card", false): transaction["card_id"] = product.card_id
	return transaction


func choose_product(id: String) -> bool:
	if not pending.is_empty(): return false
	var transaction := quote(id)
	if transaction.is_empty(): return false
	pending = transaction
	return true


func cancel() -> bool:
	if pending.is_empty(): return false
	pending = {}
	return true


func confirm() -> bool:
	if pending.is_empty() or quote(pending.product_id) != pending: return false
	var transaction := pending.duplicate(true)
	if not state.supply.purchase(transaction.receipt_id, "SHOP_" + String(transaction.product_id), transaction.price, int(transaction.food_after) - int(transaction.food_before)): return false
	if transaction.has("card_id"): state.run_deck_state.add_card(transaction.card_id)
	if not String(transaction.run_member_id).is_empty():
		var member := get_recipient()
		member.current_hp = transaction.hp_after
		member.current_stress = transaction.stress_after
		if transaction.has("injury_id"):
			transaction["injury_change"] = Injuries.treat(member, transaction.receipt_id)
	state.shop_inventories[node_id][transaction.product_id] = transaction.stock_after
	state.shop_purchase_history.append(transaction.duplicate(true))
	last_change = transaction
	pending = {}
	return true


func close() -> bool:
	if not _eligible() or not pending.is_empty(): return false
	var purchases: Array[Dictionary] = []
	for row: Dictionary in state.shop_purchase_history:
		if row.node_id == node_id: purchases.append(row.duplicate(true))
	last_change = {"type": "SHOP_CLOSE", "node_id": node_id, "layer_index": _current_node().layer_index, "purchases": purchases, "stock_remaining": state.shop_inventories[node_id].duplicate(true)}
	state.shop_visit_history.append(last_change.duplicate(true))
	resolved = true
	return true


func _purchase_count(id: String) -> int:
	return state.shop_purchase_history.filter(func(row: Dictionary) -> bool: return row.node_id == node_id and row.product_id == id).size()
