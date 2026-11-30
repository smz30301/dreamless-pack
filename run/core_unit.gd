extends "res://scripts/test_unit.gd"

const CoreStatus = preload("res://run/core_status.gd")
const Resolve = preload("res://run/core_resolve.gd")
signal core_panic

const STRESS_MAX: int = 200
const STRESS_BREAK: int = 100
const STRESS_SHAKEN: int = 50
const STRESS_RECOVERY: int = 67
const LOW_HP_STRESS: int = 5
const RESOLVE_TURNS: int = 9999

var enemy: bool = false
var panic_slot: int = -1
var encounter_seed: int = 0
var template_id := ""
var special_id := ""
var low_hp_percent := 30
var relic_damage := false
var relic_guard := false
var relic_climb := false
var relic_calm := false
var relic_anchor := false
var relic_anchor_used := false
var relic_damage_used := false
var quick_climb := false
var lone := false
var auxiliary := ""
var owner_slot := -1
# 本场战斗的美德 / 崩溃状态。空字符串表示尚未判定。
var resolve_state := ""
var resolve_id := ""
var resolve_triggered := false
var resolve_override := ""
var resolve_override_id := ""
var mental_death := false


func _ready() -> void:
	# 核心战役使用 200 点硬上限：100 触发美德/崩溃判定，200 精神崩溃而死。
	max_stress = STRESS_MAX
	reset_core_status()
	super()


func reset_core_status() -> void:
	var state := CoreStatus.new()
	if get_parent().has_meta("p3_runtime"):
		state.bleeding_damage = int(get_parent().get_meta("p3_runtime").rules.bleeding)
	statuses = state


func get_trait() -> Resource:
	return null


func visual_snapshot() -> Dictionary:
	if enemy:
		return {"shape": "ENEMY", "marker": marker, "selected": selected, "acting": acting}
	return super()


func preview_stress(amount: int, _context: Dictionary = {}) -> Dictionary:
	var raw: int = maxi(0, amount) if is_alive() and not enemy and auxiliary.is_empty() else 0
	var final_amount := resisted_stress(raw)
	var result := preview_stress_value(stress, final_amount, false)
	result["raw_amount"] = raw
	result["resistance"] = raw - final_amount
	result["resolve"] = not resolve_triggered and int(result.after) >= STRESS_BREAK
	result["resolve_ready"] = result.resolve
	return result


static func preview_stress_value(before: int, amount: int, panicked: bool = false) -> Dictionary:
	var start := clampi(before, 0, STRESS_MAX)
	var added := 0 if panicked else maxi(0, amount)
	var after := mini(STRESS_MAX, start + added)
	return {"before": start, "after": after, "amount": added, "applied": after - start,
		"panic": false, "resolve": start < STRESS_BREAK and after >= STRESS_BREAK,
		"death": after >= STRESS_MAX}


static func roll_panic_slot(seed_value: int, order_index: int, turns: int) -> int:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value + order_index * 100003 + turns
	return rng.randi_range(0, 2)


func resisted_stress(raw: int) -> int:
	if raw <= 0:
		return 0
	var percent := stress_resist_percent()
	if percent == 0:
		return raw
	return maxi(1, ceili(raw * (100.0 - float(percent)) / 100.0))


func stress_resist_percent() -> int:
	return int(Resolve.definition(resolve_id).get("stress_resist", 0))


func resolve_attack_bonus() -> int:
	return int(Resolve.definition(resolve_id).get("attack", 0))


func resolve_label() -> String:
	if resolve_id.is_empty():
		return ""
	return "%s·%s" % ["美德" if resolve_state == "virtue" else "崩溃", Resolve.name(resolve_id)]


func resolve_rule() -> String:
	return Resolve.rule(resolve_id)


func add_stress(amount: int, source_id: String = "", _context: Dictionary = {}) -> Dictionary:
	var result := preview_stress(amount if auxiliary.is_empty() else 0)
	var before := stress
	var added := int(result.applied)
	stress = int(result.after)
	result["resolve"] = false
	result["resolve_state"] = ""
	result["resolve_id"] = ""
	result["panic"] = false
	if not resolve_triggered and stress >= STRESS_BREAK:
		resolve_triggered = true
		_resolve_mental(source_id)
		result["resolve"] = true
		result["resolve_state"] = resolve_state
		result["resolve_id"] = resolve_id
		result["panic"] = resolve_state == "affliction"
	if is_alive() and stress >= STRESS_MAX:
		mental_death = true
		result["death"] = true
		take_damage(maxi(1, hp))
	result["before"] = before
	result["after"] = stress
	result["applied"] = added
	result["resolve_recovery"] = stress - before - added
	return result


func _resolve_mental(source_id: String) -> void:
	var choice: Dictionary
	if resolve_override in ["virtue", "affliction"]:
		var pool: Array = Resolve.pool(resolve_override)
		var chosen := resolve_override_id
		if chosen.is_empty() or Resolve.definition(chosen).is_empty():
			chosen = String(pool[0].id) if not pool.is_empty() else ""
		choice = {"state": resolve_override, "id": chosen, "roll": 0}
	else:
		choice = Resolve.roll(encounter_seed, stable_order, statuses.own_turns_started)
	resolve_state = String(choice.state)
	resolve_id = String(choice.id)
	statuses.apply(resolve_state, source_id, RESOLVE_TURNS)
	var definition := Resolve.definition(resolve_id)
	var morale := int(definition.get("team_calm", 0))
	if resolve_state == "virtue":
		stress = mini(stress, Resolve.virtue_recovery())
		if morale > 0:
			_team_pressure(-morale)
	else:
		if morale < 0:
			_team_pressure(-morale)
		core_panic.emit()


func _team_pressure(delta: int) -> void:
	if delta == 0:
		return
	var parent := get_parent()
	var value: Variant = parent.get("arena_units") if parent != null else null
	var actors: Array = value if value is Array else []
	if actors.is_empty() and parent != null:
		for child: Node in parent.get_children():
			if child.has_method("add_stress") and child.has_method("is_alive"):
				actors.append(child)
	for ally: Node in actors:
		if ally == self or not is_instance_valid(ally) or not ally.is_alive():
			continue
		if ally.get("enemy") == true:
			continue
		if delta > 0:
			ally.add_stress(delta, "morale")
		else:
			ally.remove_stress(-delta)


func remove_stress(amount: int) -> Dictionary:
	return super(amount)


func begin_core_turn() -> void:
	statuses.begin_turn()
	if statuses.has("rooted") and statuses.entries["rooted"].source_id == String(name):
		statuses.remove("rooted")
	if statuses.has("bleeding"):
		take_damage(int(statuses.get("bleeding_damage")))
	if not is_alive():
		return
	if resolve_state == "affliction" and resolve_id == "fearful":
		add_stress(3, "affliction")
		if not is_alive():
			return
	if resolve_state == "virtue" and resolve_id == "tenacious":
		heal(2)
	if not enemy and hp * 100 < max_hp * low_hp_percent:
		add_stress(LOW_HP_STRESS, "low_hp")
		if not is_alive():
			return
	ap = maxi(0, max_ap - (1 if statuses.has("panicked") or (resolve_state == "affliction" and resolve_id == "hysterical") else 0))
	for id: String in skill_cooldowns:
		skill_cooldowns[id] = maxi(0, int(skill_cooldowns[id]) - 1)
	action_memory.reset_all()


func end_core_turn() -> void:
	if statuses.has("panicked") and statuses.own_turns_started >= int(statuses.entries["panicked"].expires_after):
		statuses.remove("panicked")
		panic_slot = -1
		stress = mini(stress, STRESS_RECOVERY)
	statuses.end_turn()


func core_healing_cap() -> int:
	return maxi(1, max_hp - int(special_id == "DECOY"))


func core_accepts_support(source: Node) -> bool:
	if resolve_state == "affliction" and resolve_id == "selfish" and source != self and source.get("enemy") != true:
		return false
	return special_id != "LONER" or source == self or source.get("enemy") == true


func heal(amount: int) -> int:
	return super(mini(amount, maxi(0, core_healing_cap() - hp)))


func core_guard_value() -> int:
	var p3: Variant = get_parent().get_meta("p3_runtime") if get_parent().has_meta("p3_runtime") else null
	var value: int = int(statuses.guard_power) * (1 if p3 == null else int(p3.rules.guard))
	if resolve_state == "virtue" and resolve_id == "stalwart":
		value += 2
	return value


func core_consume_guard() -> void:
	if relic_guard and int(statuses.guard_power) > 1 and not str(statuses.entries.get("guard", {}).get("source_id", "")).begins_with("G02/"):
		statuses.guard_power = 1
	else:
		statuses.remove("guard")


func core_hit_perk(target_vulnerable: bool) -> bool:
	return relic_damage and not relic_damage_used and target_vulnerable
