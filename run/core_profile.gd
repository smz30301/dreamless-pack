extends RefCounted

const Catalog = preload("res://run/core_demo_catalog.gd")
const Economy = preload("res://run/core_economy.gd")
const Inventory = preload("res://run/core_inventory.gd")
const Loot = preload("res://run/core_loot.gd")
const Specials = preload("res://run/core_special_catalog.gd")


static func empty() -> Dictionary:
	return {"memory": 0, "ledger": {}, "history": {}, "unlocks": [], "banked": {},
		"bosses": [], "dogs": {}, "successes": 0, "failures": 0}


static func for_departure(previous: Dictionary) -> Dictionary:
	var run: Dictionary = previous.get("run", {})
	if not run.has("demo"):
		return empty()
	if run.status == "ended":
		return run.profile.duplicate(true)
	var discarded := previous.duplicate(true)
	var outcome := "defeat" if run.status == "failed" else "abandoned"
	if discarded.has("settlement"):
		discarded.run.demo.battles.append(discarded.settlement.duplicate(true))
	finish(discarded, outcome)
	return discarded.run.profile


static func finish(data: Dictionary, outcome: String) -> String:
	var run: Dictionary = data.run
	var profile: Dictionary = run.profile
	if profile.history.has(run.id):
		return "这趟冒险已结算。"
	var survived := outcome in ["victory", "retreated"]
	var memory_before: int = profile.memory
	var retained: Array = data.backpack.duplicate(true) if survived else Inventory.empty()
	var collected: Array[String] = []
	var unlocked: Array[String] = []
	var amounts: Dictionary = Catalog.content().memory
	if survived:
		Economy.change(data, "memory", "return/" + outcome, "章节终局", outcome, int(amounts[outcome]))
		for boss: String in run.demo.bosses:
			if boss not in profile.bosses:
				Economy.change(data, "memory", "first/" + boss, boss, "首次击败", int(amounts.first_boss))
				profile.bosses.append(boss)
		for i in retained.size():
			var item: Dictionary = retained[i]
			var id: String = item.get("id", "")
			if not Loot.COLLECTIBLES.has(id):
				continue
			collected.append(id)
			var unlock: String = Loot.COLLECTIBLES[id].get("unlock", "")
			var banked: int = int(profile.banked.get(id, 0))
			if not unlock.is_empty():
				var bonus: int = int(amounts.rare_first if banked == 0 else amounts.rare_duplicate)
				Economy.change(data, "memory", "bank/%d/%s" % [i, id], id, "稀有收藏入库", bonus)
				if unlock not in profile.unlocks:
					profile.unlocks.append(unlock)
					unlocked.append(unlock)
			profile.banked[id] = banked + 1
	var spent_echoes: int = run.echoes
	if spent_echoes > 0:
		Economy.change(data, "echoes", "close", "章节终局", "局内余额清退", -spent_echoes)
	var valid: bool = not run.demo.battles.is_empty()
	if valid:
		for id: String in run.demo.resting_at_start:
			if not run.demo.participants.has(id) and profile.dogs.get(id, {}).get("life") == "ALIVE":
				profile.dogs[id].rest = maxi(0, int(profile.dogs[id].rest) - 1)
	for i in data.departure.size():
		var member: Dictionary = data.departure[i]
		var key := Specials.role(member.id)
		if run.demo.special.has(member.id) and key.is_empty():
			continue
		var dead: bool = run.fallen.has(member.id)
		profile.dogs[member.id] = {"name": member.name, "life": "DEAD" if dead else "ALIVE",
			"rest": 1 if valid and not dead else 0, "receipt": run.id}
		if survived and not key.is_empty() and not dead:
			if not profile.has("specials"):
				profile.specials = []
			if member.id not in profile.specials:
				profile.specials.append(member.id)
	profile.successes = int(profile.successes) + int(survived)
	profile.failures = int(profile.failures) + int(outcome == "defeat")
	var summary := {"id": run.id, "seed": run.seed, "chapter": run.demo.chapter, "outcome": outcome,
		"battles": run.demo.battles.size(), "time": int(Time.get_unix_time_from_system()), "pack": retained,
		"memory": int(profile.memory) - memory_before, "collectibles": collected, "unlocks": unlocked,
		"echoes_lost": spent_echoes, "progress": {"victory": 100, "retreated": 50}.get(outcome, 0)}
	profile.history[run.id] = summary
	run.demo.final = summary.duplicate(true)
	run.status = "ended"
	data.backpack = Inventory.empty()
	data.erase("settlement")
	return ""


static func unlock(data: Dictionary, id: String) -> String:
	var spec: Dictionary = Catalog.content().unlocks
	if id not in spec.memory_skill or id in data.run.profile.unlocks:
		return "此内容已解锁或不可购买。"
	var error := Economy.change(data, "memory", "unlock/" + id, id, "局外技能池解锁", -int(spec.cost))
	if not error.is_empty():
		return error
	data.run.profile.unlocks.append(id)
	return ""
