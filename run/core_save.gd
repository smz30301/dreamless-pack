extends RefCounted

const Roster = preload("res://run/core_roster.gd")
const Status = preload("res://run/core_status.gd")
const Resolve = preload("res://run/core_resolve.gd")
const Loot = preload("res://run/core_loot.gd")
const Demo = preload("res://run/core_demo_save.gd")
const Settlement = preload("res://run/core_settlement.gd")
const Relics = preload("res://run/core_relics.gd")
const PATH := "user://core_run_v1.json"
const FORMAT := "dogdungeon-core"
const VERSION := 1
const MAX_BYTES := 2097152


static func read() -> Dictionary:
	if not FileAccess.file_exists(PATH):
		return {"payload": {}, "error": "", "revision": ""}
	var envelope := _read_envelope()
	if envelope.has("error"):
		return {"payload": {}, "error": envelope.error}
	var json := JSON.new()
	if json.parse(envelope.body) != OK:
		return {"payload": {}, "error": "核心存档内容无法解析。"}
	var payload: Variant = json.data
	if not payload is Dictionary or not integer(payload.get("seed"), 0, 2147483647):
		return {"payload": {}, "error": "核心存档的队伍或种子无效。"}
	if payload.has("departure"):
		var error := Roster.departure_error(payload.get("team"), payload.departure)
		if not error.is_empty():
			return {"payload": {}, "error": error}
	elif not Roster.valid_team(payload.get("team")):
		return {"payload": {}, "error": "核心存档的队伍无效。"}
	var normalized: Dictionary = Roster.normalize_numbers(payload)
	if not _valid_run(normalized):
		return {"payload": {}, "error": "核心战役的结算或冒险进度无效。"}
	var state: Dictionary = normalized.get("settlement", {})
	if state.get("step") in ["recovery", "recovered"]:
		state.step = "complete"
	if not state.is_empty() and normalized.run.has("demo"):
		Settlement.prepare_relic_rewards(normalized)
	return {"payload": normalized, "error": "", "revision": envelope.sha256}


static func _read_envelope() -> Dictionary:
	var file := FileAccess.open(PATH, FileAccess.READ)
	if file == null or file.get_length() > MAX_BYTES:
		return {"error": "核心存档无法读取或大小超限。"}
	var json := JSON.new()
	if json.parse(file.get_as_text()) != OK:
		return {"error": "核心存档无法解析。"}
	var envelope: Variant = json.data
	if not envelope is Dictionary or envelope.get("format") != FORMAT or envelope.get("version") != VERSION:
		return {"error": "核心存档版本不匹配或文件损坏。"}
	if not envelope.get("body") is String or envelope.get("sha256") != envelope.body.sha256_text():
		return {"error": "核心存档校验失败。"}
	return envelope


static func revision(payload: Dictionary) -> String:
	return JSON.stringify(payload).sha256_text()


static func commit(payload: Dictionary, expected: String = "*") -> Error:
	return store(payload, expected).error


static func store(payload: Dictionary, expected: String = "*") -> Dictionary:
	var body := JSON.stringify(payload)
	var revision_id := body.sha256_text()
	var envelope := JSON.stringify({"format": FORMAT, "version": VERSION, "body": body, "sha256": revision_id})
	if envelope.to_utf8_buffer().size() > MAX_BYTES:
		return {"error": ERR_OUT_OF_MEMORY}
	var temporary := PATH + ".%d.tmp" % OS.get_process_id()
	var file := FileAccess.open(temporary, FileAccess.WRITE)
	if file == null:
		return {"error": FileAccess.get_open_error()}
	file.store_string(envelope)
	file.flush()
	var error := file.get_error()
	file.close()
	var absolute := ProjectSettings.globalize_path(temporary)
	var lease := ""
	if error == OK:
		lease = _acquire_lease()
		if lease.is_empty():
			error = ERR_BUSY
	if error == OK and expected != "*":
		var saved := _read_envelope() if FileAccess.file_exists(PATH) else {"sha256": ""}
		if saved.get("sha256") != expected:
			error = ERR_BUSY
	if error == OK:
		error = DirAccess.rename_absolute(absolute, ProjectSettings.globalize_path(PATH))
	if error != OK:
		DirAccess.remove_absolute(absolute)
	if not lease.is_empty():
		DirAccess.remove_absolute(lease)
		DirAccess.remove_absolute(lease.get_base_dir())
	return {"error": error, "revision": revision_id}


static func _acquire_lease() -> String:
	var owner := "owner-%d" % OS.get_process_id()
	var root := ProjectSettings.globalize_path(PATH) + ".lease"
	var candidate := root + "-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	if DirAccess.make_dir_absolute(candidate) != OK:
		return ""
	var marker_path := candidate.path_join(owner)
	var marker := FileAccess.open(marker_path, FileAccess.WRITE)
	if marker == null:
		DirAccess.remove_absolute(candidate)
		return ""
	marker.close()
	var result := DirAccess.rename_absolute(candidate, root)
	if result != OK and DirAccess.dir_exists_absolute(root):
		_reap_lease(root, candidate)
		result = DirAccess.rename_absolute(candidate, root)
	if result == OK:
		return root.path_join(owner)
	DirAccess.remove_absolute(marker_path)
	DirAccess.remove_absolute(candidate)
	return ""


static func _reap_lease(root: String, candidate: String) -> void:
	var markers := DirAccess.get_files_at(root)
	if markers.size() != 1 or not markers[0].begins_with("owner-"):
		return
	var pid := markers[0].trim_prefix("owner-").to_int()
	if pid <= 0 or OS.is_process_running(pid):
		return
	var claim := candidate.path_join("stale")
	if DirAccess.rename_absolute(root.path_join(markers[0]), claim) == OK:
		DirAccess.remove_absolute(root)
		DirAccess.remove_absolute(claim)


static func fallen_dogs(payload: Dictionary) -> Dictionary:
	var run: Dictionary = payload.get("run", {})
	if not run.is_empty():
		return run.fallen.duplicate()
	var fallen := {}
	var members: Array = payload.get("departure", [])
	var units: Variant = payload.get("units")
	if units is Array and units.size() >= members.size():
		for i in members.size():
			if units[i] is Dictionary and units[i].get("hp") == 0:
				fallen[members[i].id] = "pre-p2"
	return fallen


static func _valid_run(data: Dictionary) -> bool:
	if not data.has("run"):
		return not data.has("settlement")
	var run: Variant = data.run
	var keys := ["id", "seed", "index", "echoes", "status", "fallen", "encounter", "last_settlement"]
	var is_demo: bool = run is Dictionary and run.has("demo")
	if is_demo:
		keys.append_array(["demo", "profile"])
	if not exact(run, keys):
		return false
	if not run.id is String or run.id.length() != 32 or not run.id.is_valid_hex_number(false):
		return false
	if not integer(run.seed, 0, 2147483647) or not integer(run.index, 1, 1000000) or not integer(run.echoes, 0, 10000000):
		return false
	if not run.fallen is Dictionary or not run.fallen.values().all(func(id: Variant) -> bool: return id is String):
		return false
	if not run.last_settlement is Dictionary:
		return false
	if not is_demo and not run.last_settlement.is_empty():
		if run.last_settlement.get("id") != "%s:%d" % [run.id, int(run.index) - 1] or run.last_settlement.get("step") != "adventure":
			return false
	var encounter: Variant = run.encounter
	if not exact(encounter, ["id", "run_id", "seed", "started_at", "entry_hp", "used_items", "ap_penalty"]):
		return false
	if encounter.id != "%s:%d" % [run.id, int(run.index)] or encounter.run_id != run.id or encounter.seed != run.seed:
		return false
	if encounter.started_at != null and not integer(encounter.started_at, 0, 9999999999):
		return false
	if not encounter.entry_hp is Dictionary or not encounter.entry_hp.values().all(func(hp: Variant) -> bool: return integer(hp, 1, 1000000)):
		return false
	if not encounter.used_items is Dictionary or not integer(encounter.ap_penalty, -1, data.team.size() - 1):
		return false
	for item: String in encounter.used_items:
		if not Loot.CONSUMABLE_LIMITS.has(item) or not integer(encounter.used_items[item], 1, 1000000):
			return false
	if is_demo:
		return Demo.valid(data) and (not data.has("settlement") or _valid_settlement(data))
	if run.status == "battle":
		return data.get("outcome") == "" and not data.has("settlement")
	return _valid_settlement(data)


static func _valid_settlement(data: Dictionary) -> bool:
	var state: Variant = data.get("settlement")
	if not exact(state, ["id", "step", "result", "rewards", "recovery"]) or state.id != data.run.encounter.id:
		return false
	if not state.result is Dictionary or state.result.get("id") != state.id or state.result.get("run_id") != data.run.id:
		return false
	var result: Dictionary = state.result
	var is_demo: bool = data.run.has("demo")
	if result.get("outcome") != data.get("outcome") or result.get("seed") != data.seed or result.get("run_seed") != data.run.seed:
		return false
	if not (result.get("players") is Array and result.get("enemies") is Array and result.get("sources") is Array
			and result.get("used_items") is Dictionary and result.get("legacy_terminal") is bool
			and result.get("alive") is Array and result.get("fallen") is Array
			and result.get("map_id") is String and result.get("encounter_id") is String
			and integer(result.get("rounds"), 1, 1000000)):
		return false
	var party_size: int = data.team.size()
	var max_slots := party_size + (8 if is_demo else 2)
	for row: Variant in result.players + result.enemies:
		if not exact(row, ["id", "slot", "name", "hp_before", "hp", "max_hp", "max_ap", "stress", "turns", "injuries", "statuses"]):
			return false
		if not (row.id is String and row.name is String and integer(row.slot, 0, max_slots - 1) and row.statuses is Dictionary
				and row.injuries is Array and integer(row.max_hp, 1, 1000000) and integer(row.max_ap, 1, 1000000)
				and integer(row.hp, 0, int(row.max_hp)) and integer(row.stress, 0, 200) and integer(row.turns, 0, 1000000)):
			return false
	if not data.get("units") is Array or not integer(data.units.size(), party_size + (1 if is_demo else 2), max_slots) or not data.get("backpack") is Array or data.backpack.size() != 9:
		return false
	for row: Variant in data.units:
		if not row is Dictionary or not row.has_all(["hp", "stress", "turns", "statuses", "panic_slot"]):
			return false
	for slot: Variant in data.backpack:
		if not _valid_slot(slot):
			return false
	var sources := {}
	for source: Variant in result.sources:
		if not exact(source, ["id", "label", "condition", "item", "kind", "amount"] if is_demo else ["id", "label", "condition", "item"]):
			return false
		if not (source.id is String and source.label is String and source.condition is String and source.item is String) or sources.has(source.id):
			return false
		sources[source.id] = source
	if not state.rewards is Array or not state.recovery is Dictionary:
		return false
	if result.outcome == "defeat":
		return (
			data.run.status == "failed" and state.step in ["result", "complete"] and state.rewards.is_empty()
			and state.recovery.is_empty() and data.run.echoes == 0
		)
	if result.outcome != "victory" or state.step not in ["result", "rewards", "recovery", "recovered", "complete", "adventure"]:
		return false
	if data.run.status != ("adventure" if state.step == "adventure" else "settlement"):
		return false
	var seen := {}
	for reward: Variant in state.rewards:
		var keys := ["id", "source", "kind", "item", "amount", "state", "slot"]
		if reward is Dictionary and reward.has("options"):
			keys.append("options")
		if not exact(reward, keys):
			return false
		if reward.id != "%s/%s" % [state.id, reward.source] or seen.has(reward.id):
			return false
		if not sources.has(reward.source):
			return false
		if reward.has("options"):
			if not is_demo or reward.kind != "relic" or sources[reward.source].kind != "relic":
				return false
			var options: Variant = reward.options
			if not options is Array or options.size() != 2 or options[0] == options[1]:
				return false
			if not options.all(func(id: Variant) -> bool: return id is String and not Relics.definition(id).is_empty()):
				return false
			if reward.state == "discarded" or (reward.state == "claimed" and reward.item not in options):
				return false
			if reward.state == "pending" and reward.item != sources[reward.source].item:
				return false
		elif sources[reward.source].item != reward.item:
			return false
		if reward.state not in ["pending", "claimed", "discarded"] or not integer(reward.slot, -1, 8):
			return false
		if reward.state == "pending" and state.step not in ["result", "rewards"]:
			return false
		if reward.kind == "echoes":
			var amount: int = int(sources[reward.source].amount) if is_demo else Loot.ORDINARY_VICTORY_ECHOES
			if reward.item != "" or reward.amount != amount or reward.state == "discarded":
				return false
		elif not reward.item is String or reward.amount != 1:
			return false
		elif (reward.kind == "consumable" and Loot.CONSUMABLE_LIMITS.has(reward.item)) or (reward.kind == "collectible" and Loot.COLLECTIBLES.has(reward.item)):
			if reward.state == "claimed" and reward.slot < 0:
				return false
		elif is_demo and ((reward.kind == "relic" and not Relics.definition(reward.item).is_empty())
				or (reward.kind == "lesson" and reward.item == "boss_lesson")):
			pass
		else:
			return false
		seen[reward.id] = true
	if state.step in ["recovered", "complete", "adventure"] and not state.recovery.is_empty():
		return (
			exact(state.recovery, ["choice", "target", "item", "ap_target", "summary"])
			and state.recovery.choice in ["bandage", "soothe", "resupply", "skip"]
			and integer(state.recovery.ap_target, -1, party_size - 1) and state.recovery.summary is Array
			and state.recovery.summary.all(func(line: Variant) -> bool: return line is String)
		)
	return state.step != "recovered" and state.recovery.is_empty()


static func validate_battle(data: Dictionary, battle: Node) -> String:
	var keys := ["team", "seed", "round", "order", "turn_index", "outcome", "units", "backpack", "intents", "crates", "log"]
	if data.has("departure"):
		keys.append("departure")
	if data.has("arena"):
		keys.append("arena")
	if not exact(data, keys):
		return "核心战斗存档字段无效。"
	if not integer(data.round, 1, 1000000) or not data.order is Array or data.order.is_empty() or data.order.size() > battle.actors.size():
		return "轮次或行动队列长度无效。"
	if not integer(data.turn_index, 0, data.order.size()) or data.outcome not in ["", "defeat", "victory"]:
		return "行动队列索引或胜负字段无效。"
	var ordered := {}
	for index: Variant in data.order:
		if not integer(index, 0, battle.actors.size() - 1) or ordered.has(int(index)):
			return "行动队列包含无效或重复单位。"
		ordered[int(index)] = true
	if not data.units is Array or data.units.size() != battle.actors.size():
		return "单位数量无效。"
	var occupied := {}
	var live_players := 0
	var live_enemies := 0
	for i in battle.actors.size():
		var row: Variant = data.units[i]
		var unit: Node2D = battle.actors[i]
		var expected := ["id", "hex", "hp", "ap", "stress", "turns", "statuses", "panic_slot", "cooldowns", "memory"]
		if row is Dictionary and row.has("resolve"):
			expected.append("resolve")
		if not exact(row, expected) or row.id != String(unit.name):
			return "单位标识或字段无效。"
		var at := coordinate(row.hex)
		if not battle.grid.cells.has(at) or (not battle.grid.cells[at].walkable
				and (battle.arena == null or battle.arena.fixed_mechanism == null or row.hp != 0)):
			return "单位位于非法地格。"
		var ap_limit: int = maxi(4, unit.max_ap) if data.has("arena") and not unit.enemy else unit.max_ap
		if not integer(row.hp, 0, unit.max_hp) or not integer(row.ap, 0, ap_limit) or not integer(row.stress, 0, 200) or not integer(row.turns, 0, 1000000):
			return "单位生命、AP、压力或行动次数无效。"
		if not _resolve(row) or not _statuses(row) or not _cooldowns(row, battle, i) or not _memory(row.memory):
			return "状态、精神判定、技能冷却或行动记录无效。"
		if row.hp > 0:
			if occupied.has(at):
				return "单位占位重叠。"
			occupied[at] = true
			if unit.enemy:
				live_enemies += 1
			elif unit.auxiliary.is_empty():
				live_players += 1
	var rescued: bool = data.get("arena", {}).get("rescued", false)
	var outcome := "defeat" if live_players == 0 else ("victory" if live_enemies == 0 or rescued else "")
	if data.outcome != outcome or (outcome.is_empty() and data.turn_index == data.order.size()):
		return "胜负结果与单位快照不符。"
	if not data.backpack is Array or data.backpack.size() != 9:
		return "背包不是九格。"
	for slot: Variant in data.backpack:
		if not _valid_slot(slot):
			return "背包物品或数量无效。"
	if not data.crates is Array or data.crates.size() > battle.grid.objects.size():
		return "木箱存档格式无效。"
	var crates := {}
	for crate: Variant in data.crates:
		if not crate is Array or crate.size() != 3:
			return "木箱字段无效。"
		var at := coordinate(crate.slice(0, 2))
		var object: Node2D = battle.grid.get_object_at(at)
		if object == null or occupied.has(at) or crates.has(at) or not integer(crate[2], 1, object.max_hp):
			return "木箱位置或生命无效。"
		crates[at] = true
	if not data.intents is Dictionary or not data.log is Array or data.log.size() > 4 or not data.log.all(func(line: Variant) -> bool: return line is String and line.length() <= 240):
		return "意图或日志快照无效。"
	return ""


static func _valid_slot(slot: Variant) -> bool:
	return slot is Dictionary and (slot.is_empty() or (
		exact(slot, ["id", "count"]) and slot.id is String and integer(slot.count, 1, Loot.stack_limit(slot.id))
	))


static func _resolve(row: Dictionary) -> bool:
	if not row.has("resolve"):
		return true
	var value: Variant = row.resolve
	if not exact(value, ["state", "id", "triggered"]) or not (value.triggered is bool):
		return false
	if value.state not in ["", "virtue", "affliction"]:
		return false
	if not value.id is String:
		return false
	if value.state.is_empty():
		return value.id.is_empty() and not value.triggered
	return not Resolve.definition(value.id).is_empty()


static func _statuses(row: Dictionary) -> bool:
	if not integer(row.panic_slot, -1, 2) or not row.statuses is Dictionary:
		return false
	for id: Variant in row.statuses:
		if not Status.CORE_DEFINITIONS.has(id):
			return false
		var entry: Variant = row.statuses[id]
		var keys := ["expires_after", "source_id", "timed", "consumed"] if id == "panicked" else ["expires_after", "source_id", "timed"]
		if not exact(entry, keys) or not integer(entry.expires_after, 1, 1000003) or not entry.source_id is String or not entry.timed is bool:
			return false
		if id == "panicked" and entry.consumed != false:
			return false
	return row.statuses.has("panicked") == (row.panic_slot >= 0)


static func _cooldowns(row: Dictionary, battle: Node, index: int) -> bool:
	if not row.cooldowns is Dictionary:
		return false
	var allowed: Array = battle.skill_ids(index) if index < battle.team.size() else []
	for id: Variant in row.cooldowns:
		if id not in allowed or not integer(row.cooldowns[id], 0, battle.roster.skills[id].cooldown):
			return false
	return true


static func _memory(memory: Variant) -> bool:
	return (exact(memory, ["moved", "skill", "family"]) and integer(memory.moved, 0, 100)
		and memory.skill is bool and integer(memory.family, -1, 6))


static func exact(value: Variant, keys: Array) -> bool:
	return value is Dictionary and value.size() == keys.size() and keys.all(func(key: String) -> bool: return value.has(key))


static func coordinate(value: Variant) -> Vector2i:
	if value is Array and value.size() == 2 and integer(value[0], -50, 50) and integer(value[1], -50, 50):
		return Vector2i(int(value[0]), int(value[1]))
	return Vector2i(999, 999)


static func integer(value: Variant, low: int, high: int) -> bool:
	return (value is int or value is float) and is_finite(value) and value == floor(value) and value >= low and value <= high
