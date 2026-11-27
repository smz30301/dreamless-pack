extends RefCounted

const Record = preload("res://meta/persistent_dog_record.gd")
const Normal = preload("res://characters/normal_character_catalog.gd")
const MAX_SEED: int = 9007199254740991
const TERMINAL: Array[String] = ["VICTORY", "RETREATED", "DEFEAT", "ABANDONED"]
const INITIAL_BREEDS: Array[String] = ["DOG_A", "DOG_A", "DOG_B", "DOG_B"]


static func ensure_initialized(kennel: Dictionary, profile_namespace: String = "") -> String:
	if kennel.get("individuals_initialized", false): return ""
	if str(kennel.get("profile_namespace", "")).is_empty():
		kennel.profile_namespace = profile_namespace if not profile_namespace.is_empty() else Crypto.new().generate_random_bytes(16).hex_encode()
	for breed: String in INITIAL_BREEDS:
		var error := _create_new(kennel, breed, "INITIAL")
		if not error.is_empty(): return error
	kennel.individuals_initialized = true
	return ""


static func get_dog(kennel: Dictionary, id: String) -> Dictionary:
	return kennel.get("persistent_dogs", {}).get(id, {}).duplicate(true)


static func eligible_ids(kennel: Dictionary) -> Array[String]:
	var result: Array[String] = []
	for id: String in kennel.get("persistent_dogs", {}):
		if deployment_error(kennel, id).is_empty(): result.append(id)
	result.sort()
	return result


static func deployment_error(kennel: Dictionary, id: String = "", current_token: String = "") -> String:
	var dog: Dictionary = kennel if id.is_empty() and kennel.has("persistent_dog_id") else kennel.get("persistent_dogs", {}).get(id, {})
	if dog.is_empty(): return "该小狗的永久档案不存在。"
	if dog.life_status == "DEAD": return "该小狗已经永久死亡，不能再次出战。"
	if dog.life_status == "MISSING": return "该小狗已经失踪，需要通过冒险中的线索找回。"
	if not dog.active_run_token.is_empty() and dog.active_run_token != current_token: return "该小狗正在另一场冒险中。"
	if dog.rest_adventures_remaining > 0: return "该小狗需要休息一场其他有效冒险；等待现实时间不会缩短恢复期。"
	return ""


static func availability(dog: Dictionary) -> String:
	if dog.get("life_status") == "DEAD": return "永久死亡"
	if dog.get("life_status") == "MISSING": return "失踪"
	if not str(dog.get("active_run_token", "")).is_empty(): return "冒险中"
	return "恢复中" if int(dog.get("rest_adventures_remaining", 0)) > 0 else "待命"


static func rename(kennel: Dictionary, id: String, display_name: String) -> String:
	if not kennel.persistent_dogs.has(id): return "小狗档案不存在。"
	var name_value := display_name.strip_edges()
	if name_value.is_empty() or name_value.length() > 40 or name_value.contains("\n") or name_value.contains("\r"): return "名字须为1至40个字符，且不能换行。"
	if not kennel.persistent_dogs[id].active_run_token.is_empty(): return "请在这只小狗返回犬舍后改名。"
	kennel.persistent_dogs[id].display_name = name_value
	return ""


static func ensure_minimum_departure(kennel: Dictionary, _receipt: String = "") -> String:
	var error := ensure_initialized(kennel)
	if not error.is_empty(): return error
	if eligible_ids(kennel).size() >= 2: return ""
	for dog: Dictionary in kennel.persistent_dogs.values():
		if not dog.active_run_token.is_empty(): return "当前仍有进行中的冒险，请先继续或合法结束该冒险。"
	var deficit: int = 2 - eligible_ids(kennel).size()
	var sequence: int = int(kennel.shelter_sequence)
	var receipt := "SHELTER:%s:%d" % [kennel.profile_namespace, sequence]
	if kennel.individual_receipts.has(receipt): return "收容凭证状态不一致；请保留存档并重试。"
	for index: int in deficit:
		error = _create_new(kennel, "DOG_A" if (sequence + index) % 2 == 0 else "DOG_B", "SHELTER")
		if not error.is_empty(): return error
	kennel.shelter_sequence += 1
	kennel.individual_receipts[receipt] = {"kind": "SHELTER", "dog_id": "", "run_token": "", "source_id": str(deficit)}
	return ""


static func begin_run(kennel: Dictionary, token: String, initial_ids: Array, run_id: String = "") -> String:
	if token.is_empty() or initial_ids.size() != 2 or initial_ids[0] == initial_ids[1]: return "冒险必须选择两只不同的永久小狗。"
	if kennel.individual_runs.has(token):
		var existing: Dictionary = kennel.individual_runs[token]
		if existing.settled: return "该冒险已经完成永久归档。"
		for id: Variant in initial_ids:
			if not existing.participants.has(id): return "冒险初始成员与永久凭证不一致。"
		return ""
	for id: Variant in initial_ids:
		if not id is String: return "永久小狗身份格式无效。"
		var error := deployment_error(kennel, id)
		if not error.is_empty(): return error
	var resting: Array[String] = []
	for id: String in kennel.persistent_dogs:
		var dog: Dictionary = kennel.persistent_dogs[id]
		if dog.life_status == "ALIVE" and dog.active_run_token.is_empty() and dog.rest_adventures_remaining > 0: resting.append(id)
	resting.sort()
	kennel.individual_runs[token] = {"run_id": run_id, "participants": initial_ids.duplicate(), "resting_at_start": resting,
		"member_ids": {}, "settled": false, "outcome": "IN_PROGRESS", "valid_adventure": false}
	for id: String in initial_ids: kennel.persistent_dogs[id].active_run_token = token
	return ""


static func legacy_member_id(_profile_namespace: String, token: String, member_id: String) -> String:
	return "DOG_LEGACY_" + (token + "|" + member_id).sha256_text().substr(0, 32)


static func restore_error(kennel: Dictionary, token: String, snapshot: Dictionary, battle: Dictionary = {}) -> String:
	var run := _run_values(snapshot)
	if run.is_empty() or token.is_empty(): return "永久个体恢复数据缺少合法冒险。"
	var seen: Dictionary = {}
	var dead := _battle_dead_ids(battle)
	var ledger: Dictionary = kennel.individual_runs.get(token, {})
	if ledger.get("settled", false) and run.get("run_outcome") == "IN_PROGRESS": return "该冒险已经完成永久归档，不能恢复旧进度。"
	for member: Dictionary in run.party_members:
		var id: String = str(member.get("persistent_dog_id", ""))
		if id.is_empty() or seen.has(id): return "冒险成员的永久ID为空或重复。"
		seen[id] = true
		var record: Variant = member.get("persistent_dog_snapshot", {})
		if not record is Dictionary: return "永久个体快照必须是字典。"
		var error := Record.validate(record)
		if not error.is_empty(): return error
		if record.persistent_dog_id != id or record.breed_template_id != member.template_id or record.base_stats != member.stats_snapshot: return "冒险成员与永久属性快照不一致。"
		if not kennel.persistent_dogs.has(id):
			if not _new_member_proven(kennel, token, run, member): return "冒险引用了未正式拥有、也未完成招募的小狗。"
			continue
		var dog: Dictionary = kennel.persistent_dogs[id]
		if not _same_identity(dog, record): return "小狗的永久身份或出生属性与犬舍不一致。"
		var is_dead: bool = not member.get("is_alive", true) or dead.has(member.run_member_id)
		if dog.life_status == "DEAD" and not is_dead: return "永久死亡记录优先，不能将这只小狗恢复为存活。"
		if dog.life_status == "MISSING" and member.get("departure_reason", "") != dog.missing_reason: return "失踪记录与旧冒险检查点不一致，不能将失踪伙伴恢复为活动成员。"
		if dog.life_status == "ALIVE" and not dog.active_run_token.is_empty() and dog.active_run_token != token: return "该永久个体已经参加另一场冒险。"
		if ledger.is_empty() and dog.life_status == "ALIVE" and dog.rest_adventures_remaining > 0: return "旧检查点不能绕过这只小狗的恢复期。"
	if not ledger.is_empty():
		for id: String in ledger.participants:
			if not seen.has(id): return "检查点缺少已经登记的冒险成员，不能回滚招募或离队事实。"
	return ""


static func apply_run_checkpoint(kennel: Dictionary, token: String, snapshot: Dictionary, battle: Dictionary = {}) -> String:
	var run := _run_values(snapshot)
	var error := restore_error(kennel, token, snapshot, battle)
	if not error.is_empty(): return error
	for member: Dictionary in run.party_members:
		var id: String = member.persistent_dog_id
		if not kennel.persistent_dogs.has(id):
			kennel.persistent_dogs[id] = member.persistent_dog_snapshot.duplicate(true)
			_add_breed(kennel, member.template_id)
	if not kennel.individual_runs.has(token):
		var initial: Array[String] = []
		for member: Dictionary in run.party_members:
			if member.get("source", "INITIAL") == "INITIAL" and initial.size() < 2: initial.append(member.persistent_dog_id)
		if initial.size() != 2: return "永久冒险凭证缺少两个初始成员。"
		error = begin_run(kennel, token, initial, str(run.get("run_id", "")))
		if not error.is_empty(): return error
	var ledger: Dictionary = kennel.individual_runs[token]
	if ledger.settled: return ""
	ledger.run_id = str(run.get("run_id", ledger.run_id))
	var dead := _battle_dead_ids(battle)
	var chapter: int = _chapter(run)
	var battle_id: String = str(run.get("current_node_id", ""))
	for member: Dictionary in run.party_members:
		var id: String = member.persistent_dog_id
		var member_id: String = member.run_member_id
		if ledger.member_ids.has(member_id) and ledger.member_ids[member_id] != id: return "Run成员与永久身份映射不可更改。"
		ledger.member_ids[member_id] = id
		if not ledger.participants.has(id): ledger.participants.append(id)
		var dog: Dictionary = kennel.persistent_dogs[id]
		if dog.life_status == "ALIVE": dog.active_run_token = token
		if not member.get("is_alive", true) or dead.has(member_id):
			var facts := _death_facts(run, member_id, chapter, battle_id)
			error = mark_dead(kennel, id, _event(token, run, member, facts.chapter, facts.battle_id, facts.reason, "DEAD"))
		elif member.get("departure_reason", "") in ["DISMISSED", "FLED"]:
			var facts := _missing_facts(run, member, chapter, battle_id)
			error = mark_missing(kennel, id, _event(token, run, member, facts.chapter, facts.battle_id, member.departure_reason, "MISSING"))
		if not error.is_empty(): return error
	for completed: Dictionary in run.get("completed_battles", []):
		if not _legal_battle(completed): continue
		var node: String = str(completed.get("node_id", ""))
		if node.is_empty(): continue
		for participant: Dictionary in completed.get("party_states", []):
			var member_id: String = str(participant.get("run_member_id", ""))
			if ledger.member_ids.has(member_id):
				error = observe(kennel, ledger.member_ids[member_id], "BATTLE:%s:%s:%s" % [token, node, member_id])
				if not error.is_empty(): return error
	for action: Dictionary in run.get("rest_history", []):
		if action.get("type") == "REST" and action.get("option_id") == "OBSERVE_COMPANION":
			var member_id: String = str(action.get("run_member_id", ""))
			if ledger.member_ids.has(member_id):
				error = observe(kennel, ledger.member_ids[member_id], "CAMP:%s:%s:%s" % [token, action.get("node_id", ""), member_id])
				if not error.is_empty(): return error
	for action: Dictionary in run.get("event_history", []):
		var recovery: Dictionary = action.get("missing_recovery", {})
		if recovery.is_empty(): continue
		if action.get("choice_id", action.get("option_id", "")) != "FIND_MISSING": return "找回记录缺少真实事件选择。"
		var expected: String = "FIND:%s:%s" % [token, action.get("node_id", "")]
		if recovery.get("receipt_id") != expected: return "找回事件凭证与冒险节点不一致。"
		error = recover_missing(kennel, str(recovery.get("persistent_dog_id", "")), str(recovery.get("missing_receipt_id", "")), expected, token)
		if not error.is_empty(): return error
	return ""


static func observe(kennel: Dictionary, id: String, receipt: String) -> String:
	if receipt.is_empty() or not kennel.persistent_dogs.has(id): return "观察事件缺少永久身份或凭证。"
	var dog: Dictionary = kennel.persistent_dogs[id]
	if dog.observation_receipts.has(receipt): return ""
	reveal_one(dog, receipt)
	return ""


static func reveal_one(dog: Dictionary, receipt: String) -> bool:
	if receipt.is_empty() or dog.observation_receipts.has(receipt) or dog.reveal_mask == 3: return false
	dog.observation_receipts.append(receipt)
	var first: int = Record.REVEAL_SPELL if seed_for("REVEAL", dog.persistent_dog_id) % 2 == 0 else Record.REVEAL_COMPOSURE
	var second: int = Record.REVEAL_COMPOSURE if first == Record.REVEAL_SPELL else Record.REVEAL_SPELL
	dog.reveal_mask |= first if (dog.reveal_mask & first) == 0 else second
	dog.reveal_progress = 2 if dog.reveal_mask == 3 else 1
	return true


static func mark_dead(kennel: Dictionary, id: String, event: Dictionary) -> String:
	if not kennel.persistent_dogs.has(id): return "死亡事件引用不存在的小狗。"
	if event.get("persistent_dog_id") != id: return "死亡事件与永久个体身份不一致。"
	var dog: Dictionary = kennel.persistent_dogs[id]
	if dog.life_status == "DEAD": return "" if dog.death_record.receipt_id == event.receipt_id else "死亡档案已有不同凭证，不能覆盖。"
	if dog.life_status == "MISSING": return "不能在普通死亡事务中覆盖已经失踪的个体。"
	dog.life_status = "DEAD"
	dog.active_run_token = ""
	dog.rest_adventures_remaining = 0
	dog.missing_reason = ""
	dog.death_record = event.duplicate(true)
	dog.history.deaths += 1
	_record_receipt(kennel, event.receipt_id, "DEAD", id, event.run_token, event.battle_id)
	return ""


static func mark_missing(kennel: Dictionary, id: String, event: Dictionary) -> String:
	if not kennel.persistent_dogs.has(id) or event.reason not in ["DISMISSED", "FLED"]: return "失踪事件身份或原因无效。"
	if event.get("persistent_dog_id") != id: return "失踪事件与永久个体身份不一致。"
	var dog: Dictionary = kennel.persistent_dogs[id]
	if dog.life_status == "DEAD": return "永久死亡个体不能进入失踪或找回流程。"
	if dog.life_status == "MISSING": return "" if dog.missing_record.receipt_id == event.receipt_id else "失踪档案已有不同凭证，不能覆盖。"
	dog.life_status = "MISSING"
	dog.active_run_token = ""
	dog.rest_adventures_remaining = 0
	dog.missing_reason = event.reason
	dog.missing_record = event.duplicate(true)
	dog.missing_record["recovered"] = false
	dog.missing_record["recovery_receipt_id"] = ""
	dog.history["dismissed" if event.reason == "DISMISSED" else "fled"] += 1
	_record_receipt(kennel, event.receipt_id, "MISSING", id, event.run_token, event.battle_id)
	return ""


static func recover_missing(kennel: Dictionary, id: String, missing_receipt: String, recovery_receipt: String, token: String = "") -> String:
	if not kennel.persistent_dogs.has(id) or recovery_receipt.is_empty(): return "找回事件缺少永久身份或凭证。"
	var dog: Dictionary = kennel.persistent_dogs[id]
	if kennel.individual_receipts.has(recovery_receipt):
		var receipt: Dictionary = kennel.individual_receipts[recovery_receipt]
		return "" if receipt.kind == "RECOVER" and receipt.dog_id == id and receipt.source_id == missing_receipt else "找回凭证与个体不一致。"
	if dog.life_status == "DEAD": return "永久死亡的小狗不能找回或复活。"
	if dog.life_status != "MISSING" or dog.missing_record.receipt_id != missing_receipt: return "找回事件与当前失踪记录不一致。"
	dog.life_status = "ALIVE"
	dog.missing_reason = ""
	dog.active_run_token = ""
	dog.rest_adventures_remaining = 1
	dog.missing_record.recovered = true
	dog.missing_record.recovery_receipt_id = recovery_receipt
	_record_receipt(kennel, recovery_receipt, "RECOVER", id, token, missing_receipt)
	return ""


static func finish_run(kennel: Dictionary, token: String, snapshot: Dictionary) -> String:
	var run := _run_values(snapshot)
	if run.get("run_outcome") not in TERMINAL or not str(run.get("configuration_error", "")).is_empty(): return "冒险尚未合法结束，不能结算永久个体。"
	if kennel.individual_runs.get(token, {}).get("settled", false): return ""
	var error := apply_run_checkpoint(kennel, token, snapshot)
	if not error.is_empty(): return error
	var ledger: Dictionary = kennel.individual_runs[token]
	var valid := valid_adventure(run)
	var zero_battle_abandon: bool = run.run_outcome == "ABANDONED" and run.get("completed_battles", []).is_empty()
	if valid:
		for id: String in ledger.resting_at_start:
			if ledger.participants.has(id) or not kennel.persistent_dogs.has(id): continue
			var dog: Dictionary = kennel.persistent_dogs[id]
			if dog.life_status == "ALIVE" and dog.active_run_token.is_empty(): dog.rest_adventures_remaining = maxi(0, dog.rest_adventures_remaining - 1)
	for member: Dictionary in run.party_members:
		var id: String = member.persistent_dog_id
		var dog: Dictionary = kennel.persistent_dogs[id]
		var returned: bool = dog.life_status == "ALIVE" and member.get("is_alive", false) and member.get("departure_reason", "").is_empty()
		if returned:
			dog.active_run_token = ""
			dog.rest_adventures_remaining = 0 if zero_battle_abandon else 1
		dog.last_participated_run_id = token
		var metrics: Dictionary = run.get("run_diagnostics", {}).get("member_metrics", {}).get(member.run_member_id, {})
		var battles: int = maxi(0, int(metrics.get("battles_participated", member.get("battles_participated", 0))))
		var victories := 0
		var bosses := 0
		for result: Dictionary in run.get("completed_battles", []):
			if not result.get("party_states", []).any(func(row: Dictionary) -> bool: return row.get("run_member_id") == member.run_member_id): continue
			if result.get("result_type") == "VICTORY": victories += 1
			if result.get("room_type") == 8: bosses += 1
		var kills: int = _member_kills(run, member.run_member_id)
		dog.history.runs += 1
		dog.history.battles += battles
		dog.history.victories += victories
		dog.history.kills += kills
		dog.history.boss_battles += bosses
		for key: String in ["damage_dealt", "damage_taken", "healing_done"]: dog.history[key] += maxi(0, int(metrics.get(key, 0)))
		dog.adventure_history.append({"receipt_id": "RUN:%s:%s" % [token, id], "run_token": token, "run_id": str(run.get("run_id", "")),
			"run_member_id": member.run_member_id, "outcome": run.run_outcome, "valid_adventure": valid, "battles": battles,
			"kills": kills, "boss_battles": bosses, "chapter": _chapter(run), "returned": returned, "departure_reason": str(member.get("departure_reason", "")),
			"display_name": dog.display_name, "base_stats": dog.base_stats.duplicate(true)})
	ledger.settled = true
	ledger.outcome = run.run_outcome
	ledger.valid_adventure = valid
	_record_receipt(kennel, "FINISH:" + token, "FINISH", "", token, str(run.get("run_id", "")))
	return ""


static func valid_adventure(snapshot: Dictionary) -> bool:
	var run := _run_values(snapshot)
	if run.get("run_outcome") not in TERMINAL or not str(run.get("configuration_error", "")).is_empty(): return false
	return run.get("completed_battles", []).any(func(battle: Dictionary) -> bool: return _legal_battle(battle))


static func seed_for(domain: String, identity: String) -> int:
	return (domain + "|" + identity).sha256_text().substr(0, 13).hex_to_int()


static func _create_new(kennel: Dictionary, breed: String, source: String) -> String:
	var sequence: int = int(kennel.individual_sequence)
	var identity: String = "%s|%d" % [kennel.profile_namespace, sequence]
	var id: String = "DOG_" + identity.sha256_text().substr(0, 32)
	if kennel.persistent_dogs.has(id): return "永久小狗身份发生冲突，未重新抽取。"
	var dog: Dictionary = Record.create(breed, id, seed_for("STATS", identity), seed_for("VISUAL", identity), "%s%d" % ["伙伴" if source == "INITIAL" else "收容伙伴", sequence + 1])
	var error := Record.validate(dog)
	if not error.is_empty(): return error
	kennel.persistent_dogs[id] = dog
	kennel.individual_sequence += 1
	_add_breed(kennel, breed)
	return ""


static func _add_breed(kennel: Dictionary, breed: String) -> void:
	if not kennel.owned_characters.has(breed): kennel.owned_characters.append(breed)
	if not kennel.discovered_characters.has(breed): kennel.discovered_characters.append(breed)


static func _new_member_proven(kennel: Dictionary, token: String, run: Dictionary, member: Dictionary) -> bool:
	var dog: Dictionary = member.persistent_dog_snapshot
	if dog.generation_version == 0 and dog.persistent_dog_id == legacy_member_id(str(kennel.profile_namespace), token, member.run_member_id): return true
	for receipt: Dictionary in run.get("recruitment_history", []):
		if receipt.get("type") not in ["RECRUIT", "REPLACE"] or receipt.get("run_member_id") != member.run_member_id: continue
		var candidate: Dictionary = receipt.get("candidate", {})
		var offered: Dictionary = candidate.get("persistent_dog", {})
		if not offered.is_empty() and _same_identity(dog, offered): return true
	return false


static func _same_identity(first: Dictionary, second: Dictionary) -> bool:
	for key: String in ["persistent_dog_id", "breed_template_id", "generation_seed", "generation_version", "generation_config_version", "base_stats", "visual_seed"]:
		if first.get(key) != second.get(key): return false
	return true


static func _run_values(snapshot: Dictionary) -> Dictionary:
	if snapshot.get("run") is Dictionary:
		var values := _run_values(snapshot.run)
		if snapshot.get("controller") is Dictionary:
			values["abandoned_battle_snapshot"] = snapshot.controller.get("abandoned_battle_snapshot", {}).duplicate(true)
		return values
	if snapshot.get("state") is Dictionary and snapshot.get("members") is Array:
		var values: Dictionary = snapshot.state.duplicate(true)
		values["party_members"] = snapshot.members.duplicate(true)
		if snapshot.get("campaign", {}).get("state") is Dictionary:
			var chapter: int = int(snapshot.campaign.state.get("current_chapter", 1))
			values["individual_chapter"] = chapter
			var chapters: Dictionary = snapshot.campaign.get("chapters", {})
			var current_graph: Dictionary = chapters.get(str(chapter), {}).get("graph", {}).get("state", {})
			if current_graph.has("current_node_id"): values["current_node_id"] = current_graph.current_node_id
			values["individual_node_chapters"] = {}
			for key: String in chapters:
				for node: String in chapters[key].get("graph", {}).get("nodes", {}): values.individual_node_chapters[node] = int(key)
		return values
	return snapshot if snapshot.get("party_members") is Array else {}


static func _chapter(run: Dictionary) -> int:
	if run.get("individual_chapter") is int: return clampi(run.individual_chapter, 1, 4)
	return clampi(int(run.get("campaign", {}).get("current_chapter", 1)), 1, 4)


static func _battle_dead_ids(battle: Dictionary) -> Dictionary:
	var result: Dictionary = {}
	for unit: Dictionary in battle.get("units", []):
		if unit.get("kind") == "PLAYER" and unit.get("state", {}).get("hp", 1) == 0: result[unit.id] = true
	return result


static func _death_facts(run: Dictionary, member_id: String, chapter: int, node: String) -> Dictionary:
	for death: Dictionary in run.get("death_history", []):
		if death.get("run_member_id") == member_id:
			var occurrence: String = str(death.get("node_id", node))
			return {"chapter": int(death.get("chapter", death.get("chapter_index", _node_chapter(run, occurrence, chapter)))), "battle_id": occurrence, "reason": str(death.get("reason", "DAMAGE"))}
	return {"chapter": chapter, "battle_id": node, "reason": "DAMAGE"}


static func _missing_facts(run: Dictionary, member: Dictionary, chapter: int, node: String) -> Dictionary:
	for flee: Dictionary in run.get("flee_history", []):
		if flee.get("run_member_id") == member.run_member_id: return {"chapter": int(flee.get("chapter", chapter)), "battle_id": str(flee.get("node_id", node))}
	for history: String in ["recruitment_history", "rest_history"]:
		for entry: Dictionary in run.get(history, []):
			if entry.get("dismissed_member_id") == member.run_member_id:
				var occurrence: String = str(entry.get("node_id", node))
				return {"chapter": int(entry.get("chapter", _node_chapter(run, occurrence, chapter))), "battle_id": occurrence}
	return {"chapter": chapter, "battle_id": node}


static func _node_chapter(run: Dictionary, node: String, fallback: int) -> int:
	return int(run.get("individual_node_chapters", {}).get(node, run.get("campaign_rooms", {}).get(node, {}).get("preview_data", {}).get("chapter_index", fallback)))


static func _event(token: String, run: Dictionary, member: Dictionary, chapter: int, node: String, reason: String, kind: String) -> Dictionary:
	var dog: Dictionary = member.persistent_dog_snapshot
	return {"receipt_id": "%s:%s:%s:%s" % [kind, token, node, member.run_member_id], "persistent_dog_id": dog.persistent_dog_id, "run_token": token,
		"run_id": str(run.get("run_id", "")), "run_member_id": member.run_member_id, "chapter": clampi(chapter, 1, 4),
		"battle_id": node, "reason": reason, "display_name": member.get("display_name", dog.display_name), "base_stats": dog.base_stats.duplicate(true)}


static func _legal_battle(battle: Dictionary) -> bool:
	return battle.get("result_type") in ["VICTORY", "DEFEAT"] and str(battle.get("configuration_error", "")).is_empty() and not str(battle.get("encounter_id", "")).is_empty() and battle.get("party_states") is Array and not battle.party_states.is_empty()


static func _record_receipt(kennel: Dictionary, receipt: String, kind: String, id: String, token: String, source: String) -> void:
	kennel.individual_receipts[receipt] = {"kind": kind, "dog_id": id, "run_token": token, "source_id": source}


static func _member_kills(run: Dictionary, member_id: String) -> int:
	var kills := 0
	var results: Array = run.get("completed_battles", []).duplicate()
	var partial: Dictionary = run.get("abandoned_battle_snapshot", {})
	if not partial.is_empty(): results.append(partial)
	for result: Dictionary in results:
		var pending: Dictionary = {}
		var credited: Dictionary = {}
		for event: Dictionary in result.get("combat_diagnostics_snapshot", {}).get("events", []):
			if event.get("kind") == "DEATH" and event.get("unit", {}).get("team") == "enemy" and event.get("reason") != "DEBUG_CLEAR":
				pending[str(event.unit.id)] = true
				continue
			if event.get("kind") != "EFFECT" or event.get("unit", {}).get("id") != member_id or event.get("effect") != 0 or int(event.get("actual", 0)) <= 0: continue
			var target: String = str(event.get("target", ""))
			if pending.has(target) and not credited.has(target): credited[target] = true; kills += 1
	return kills
