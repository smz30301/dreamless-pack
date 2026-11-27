extends RefCounted

const Loot = preload("res://run/core_loot.gd")
const Result = preload("res://run/core_battle_result.gd")
const Economy = preload("res://run/core_economy.gd")
const Relics = preload("res://run/core_relics.gd")
const Progression = preload("res://run/core_progression.gd")
const Adventure = preload("res://run/core_adventure.gd")
static func new_run(seed_value: int, fallen: Dictionary) -> Dictionary:
	var id := Result.run_id()
	return {"id": id, "seed": seed_value, "index": 1, "echoes": 0, "status": "battle",
		"fallen": fallen.duplicate(), "encounter": Result.begin(id, 1, seed_value), "last_settlement": {}}


static func next_battle(data: Dictionary) -> Dictionary:
	var run: Dictionary = data.run.duplicate(true)
	run.index = int(run.index) + 1
	run.status = "battle"
	run.last_settlement = data.settlement.duplicate(true)
	run.encounter = Result.begin(run.id, run.index, run.seed, int(data.settlement.recovery.get("ap_target", -1)))
	return run


static func battle_payload(snapshot: Dictionary, run: Dictionary, context: Dictionary) -> Dictionary:
	var progress := run.duplicate(true)
	progress.encounter = context.duplicate(true)
	if progress.has("demo"):
		progress.demo.pending_ap = -1
		progress.demo.scout = false
		progress.demo.pending_effects = {}
	var members: Array = snapshot.get("departure", [])
	for i in members.size():
		var id: String = members[i].id
		if snapshot.units[i].hp == 0 and not progress.fallen.has(id):
			progress.fallen[id] = context.id
			if progress.has("demo"):
				Relics.disable_owner(progress.demo.relics, id)
				if not progress.demo.special.has(id) or progress.demo.has("p3"):
					progress.profile.dogs[id] = {"name": members[i].name, "life": "DEAD", "rest": 0, "receipt": context.id}
	snapshot.run = progress
	return snapshot


static func begin(data: Dictionary, result: Dictionary) -> void:
	var rewards: Array[Dictionary] = []
	var victory: bool = result.outcome == "victory"
	if victory and not result.legacy_terminal:
		for source: Dictionary in result.sources:
			var kind: String = source.get("kind", "echoes")
			var amount := int(source.get("amount", Loot.ORDINARY_VICTORY_ECHOES))
			if kind not in ["relic", "lesson"] and not source.item.is_empty():
				kind = "collectible" if Loot.COLLECTIBLES.has(source.item) else "consumable"
				amount = 1
			rewards.append({"id": "%s/%s" % [result.id, source.id], "source": source.id, "kind": kind,
				"item": source.item, "amount": amount, "state": "pending", "slot": -1})
	if not victory:
		data.backpack = [{}, {}, {}, {}, {}, {}, {}, {}, {}]
		if data.run.has("demo"):
			if data.run.echoes > 0:
				Economy.change(data, "echoes", "loss/" + result.id, result.encounter_id, "战败全损", -int(data.run.echoes))
		else:
			data.run.echoes = 0
	data.run.status = "settlement" if victory else "failed"
	# 美德/崩溃只持续本场战斗，不带入下一场。
	for row: Variant in data.units:
		if row is Dictionary:
			if row.get("statuses") is Dictionary:
				row.statuses.erase("virtue")
				row.statuses.erase("affliction")
			row.erase("resolve")
	data.settlement = {"id": result.id, "step": "result", "result": result.duplicate(true),
		"rewards": rewards, "recovery": {}}

	if data.run.has("demo"):
		prepare_relic_rewards(data)


static func prepare_relic_rewards(data: Dictionary) -> void:
	var state: Dictionary = data.settlement
	for reward: Dictionary in state.rewards:
		if reward.kind != "relic" or reward.state != "pending" or reward.has("options"):
			continue
		var options := Relics.reward_options(data, reward.item, "%d/%s" % [data.run.index, reward.source])
		if options.size() == 2:
			reward.options = options
			continue
		# Old settlements can still contain a fixed drop that the party can no longer use.
		var amount := 50 if data.run.demo.relics.size() >= 13 else 35
		reward.merge({"kind": "echoes", "item": "", "amount": amount}, true)
		for source: Dictionary in state.result.sources:
			if source.id == reward.source:
				source.merge({"kind": "echoes", "item": "", "amount": amount}, true)
				break


static func apply(data: Dictionary, action: String, args: Dictionary = {}) -> Dictionary:
	var candidate := data.duplicate(true)
	var settlement: Dictionary = candidate.settlement
	var step: String = settlement.step
	var victory: bool = settlement.result.outcome == "victory"
	match action:
		"rewards":
			if step == "result" and victory:
				settlement.step = "rewards"
				return _success(candidate)
		"claim", "discard":
			if step == "rewards":
				return _reward(candidate, args, action == "discard")
		"complete":
			if step == "result" and not victory:
				settlement.step = "complete"
				return _success(candidate)
		"adventure":
			if step == "rewards" and settlement.rewards.any(func(row: Dictionary) -> bool: return row.state == "pending"):
				return _failure("请先领取奖励或确认放弃物品。")
			if victory and step in ["rewards", "complete"]:
				settlement.step = "adventure"
				candidate.run.status = "adventure"
				return _success(candidate)
	return _failure("当前结算步骤无法重复执行此操作。")


static func _reward(data: Dictionary, args: Dictionary, discard: bool) -> Dictionary:
	for reward: Dictionary in data.settlement.rewards:
		if reward.id != args.get("id", ""):
			continue
		if reward.state != "pending":
			return _failure("该奖励已经处理。")
		if reward.kind == "echoes":
			if discard:
				return _failure("残响可直接领取。")
			if data.run.has("demo"):
				var error := Economy.change(data, "echoes", "reward/" + reward.id, reward.source, "结算领取", int(reward.amount))
				if not error.is_empty():
					return _failure(error)
			else:
				data.run.echoes = int(data.run.echoes) + int(reward.amount)
		elif reward.kind == "relic":
			if discard:
				return _failure("精英或首领的遗物可直接领取。")
			var options: Array = reward.get("options", [reward.item])
			var selected: String = args.get("relic", "")
			if selected not in options:
				return _failure("请选择本场提供的遗物。")
			var error := Relics.grant(data, selected, reward.id, int(args.get("target", -1)))
			if not error.is_empty():
				return _failure(error)
			reward.item = selected
		elif reward.kind == "lesson":
			if not discard:
				var lesson: Array = Adventure.node(data).lesson
				var error := Progression.learn(data, lesson, "boss", int(args.get("target", -1)),
					int(args.get("slot", -1)), args.get("skill", ""))
				if not error.is_empty():
					return _failure(error)
		elif not discard:
			var slot := Loot.available_slot(data.backpack, reward.item)
			if slot < 0:
				slot = int(args.get("replace", -1))
			if slot < 0 or slot >= data.backpack.size():
				return _failure("背包已满，请选择替换格或放弃。")
			Loot.put_one(data.backpack, reward.item, slot)
			reward.slot = slot
		reward.state = "discarded" if discard else "claimed"
		return _success(data)
	return _failure("此奖励已失效。")


static func _success(data: Dictionary) -> Dictionary:
	return {"error": "", "payload": data}


static func _failure(error: String) -> Dictionary:
	return {"error": error, "payload": {}}
