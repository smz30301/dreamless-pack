extends "res://tests/stage14b_save_contract_checks.gd"

const Dogs = preload("res://meta/persistent_dog_service.gd")
const DogRecord = preload("res://meta/persistent_dog_record.gd")
const Kennel = preload("res://meta/kennel_state.gd")


func _run() -> void:
	_initial_contract()
	_observation_contract()
	_death_contract()
	_missing_contract()
	_rotation_contract()
	_zero_battle_abandon_contract()
	_recruitment_contract()
	_shelter_contract()
	_terminal_boundary_contract()
	check(int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)) == 0, "Pure lifecycle checks leave no orphan nodes")
	_finish()


func _fresh(profile_key: String) -> Dictionary:
	var kennel: Dictionary = Kennel.defaults(true)
	check(Dogs.ensure_initialized(kennel, profile_key).is_empty(), "Four permanent starters initialize: " + profile_key)
	check(Kennel.validate_individuals(kennel).is_empty(), "New individual kennel passes strict validation")
	return kennel


func _members(kennel: Dictionary, ids: Array) -> Array:
	var members: Array = []
	for index: int in ids.size():
		var dog: Dictionary = kennel.persistent_dogs[ids[index]]
		members.append({"run_member_id": "RUN_DOG_%d" % (index + 1), "template_id": dog.breed_template_id,
			"display_name": dog.display_name, "persistent_dog_id": dog.persistent_dog_id, "persistent_dog_snapshot": dog.duplicate(true),
			"stats_snapshot": dog.base_stats.duplicate(true), "is_alive": true, "is_active": true, "current_hp": dog.base_stats.max_hp,
			"departure_reason": "", "source": "INITIAL", "battles_participated": 0})
	return members


func _run_data(members: Array, token: String, terminal: String = "IN_PROGRESS", completed: bool = false) -> Dictionary:
	var state: Dictionary = {"run_id": "RUN_42", "run_outcome": terminal, "completed_battles": [],
		"run_diagnostics": {"member_metrics": {}}, "recruitment_history": [], "death_history": [], "flee_history": [], "rest_history": [], "event_history": []}
	if completed:
		var party: Array = []
		for member: Dictionary in members:
			party.append({"run_member_id": member.run_member_id})
			state.run_diagnostics.member_metrics[member.run_member_id] = {"battles_participated": 1, "damage_dealt": 4, "damage_taken": 1, "healing_done": 0}
		state.completed_battles.append({"result_type": "VICTORY", "configuration_error": "", "encounter_id": "CONTROLLED_LIFECYCLE_FACTS",
			"node_id": "C1_N1", "chapter_index": 1, "room_type": 0, "party_states": party})
	return {"campaign_id": token, "run": {"state": state, "members": members.duplicate(true), "campaign": {"state": {"current_chapter": 1},
		"chapters": {"1": {"graph": {"state": {"current_node_id": "C1_N1"}, "nodes": {"C1_N1": {}}}}}}}}


func _initial_contract() -> void:
	var kennel := _fresh("INITIAL_TEST")
	check(kennel.persistent_dogs.size() == 4 and Dogs.eligible_ids(kennel).size() == 4, "New profile owns exactly four ready individuals")
	for breed: String in ["DOG_A", "DOG_B"]:
		check(kennel.persistent_dogs.values().filter(func(dog: Dictionary) -> bool: return dog.breed_template_id == breed).size() == 2, "Initial roster owns two distinct individuals of " + breed)
	var before: Dictionary = kennel.duplicate(true)
	check(Dogs.ensure_initialized(kennel, "DIFFERENT_REOPEN").is_empty() and kennel == before, "Reopening initialization does not reroll IDs or stats")
	var ids: Array = Dogs.eligible_ids(kennel)
	check(not Dogs.begin_run(kennel, "DUPLICATE", [ids[0], ids[0]]).is_empty(), "One individual cannot occupy both initial slots")
	check(Dogs.begin_run(kennel, "FIRST", ids.slice(0, 2)).is_empty(), "Two distinct ready individuals can start")
	check(Dogs.deployment_error(kennel, ids[0]).contains("另一场"), "Active identity is unavailable to another run")
	check(not Dogs.rename(kennel, ids[0], "冒险中改名").is_empty(), "Name changes cannot alter an active adventure snapshot")
	check(Dogs.rename(kennel, ids[2], "同名伙伴").is_empty() and Dogs.rename(kennel, ids[3], "同名伙伴").is_empty(), "Display names may repeat while permanent IDs stay distinct")


func _observation_contract() -> void:
	var kennel := _fresh("OBSERVATION")
	var ids: Array = Dogs.eligible_ids(kennel).slice(0, 2)
	var members := _members(kennel, ids)
	check(Dogs.begin_run(kennel, "OBSERVE", ids).is_empty(), "Observation adventure starts")
	var data := _run_data(members, "OBSERVE", "IN_PROGRESS", true)
	check(Dogs.apply_run_checkpoint(kennel, "OBSERVE", data).is_empty(), "Completed real-battle receipt updates observation")
	var dog: Dictionary = kennel.persistent_dogs[ids[0]]
	check(dog.reveal_progress == 1 and dog.reveal_mask in [1, 2], "First unique battle reveals exactly one hidden stat")
	var first_mask: int = dog.reveal_mask
	check(Dogs.apply_run_checkpoint(kennel, "OBSERVE", data).is_empty() and dog.reveal_mask == first_mask and dog.observation_receipts.size() == 1, "Repeated checkpoint and Summary cannot duplicate the same battle observation")
	data.run.state.rest_history.append({"type": "REST", "node_id": "C1_CAMP", "option_id": "OBSERVE_COMPANION", "run_member_id": "RUN_DOG_1"})
	check(Dogs.apply_run_checkpoint(kennel, "OBSERVE", data).is_empty() and dog.reveal_mask == 3 and dog.reveal_progress == 2, "Real camp action reveals the remaining stat without changing true values")
	var before := dog.duplicate(true)
	check(Dogs.apply_run_checkpoint(kennel, "OBSERVE", data).is_empty() and dog == before, "Repeated camp receipt is idempotent")
	check(not Dogs.reveal_one(dog, "CAMP:OBSERVE:ANOTHER_CAMP:RUN_DOG_1") and dog == before, "A fully known individual cannot consume another new observation receipt or reroll attributes")
	var other: Dictionary = kennel.persistent_dogs[ids[1]]
	var second: Dictionary = data.run.state.completed_battles[0].duplicate(true)
	second.node_id = "C1_N2"
	data.run.state.completed_battles.append(second)
	check(Dogs.apply_run_checkpoint(kennel, "OBSERVE", data).is_empty() and other.reveal_progress == 2, "Second unique battle reveals the second hidden stat")
	check(kennel.persistent_dogs[Dogs.eligible_ids(kennel)[0]].reveal_progress == 0, "Dogs that never joined the battle gain no observation")
	check(Kennel.validate_individuals(kennel).is_empty(), "Observation and active membership remain schema-valid")


func _death_contract() -> void:
	var kennel := _fresh("DEATH")
	var ids: Array = Dogs.eligible_ids(kennel).slice(0, 2)
	var members := _members(kennel, ids)
	Dogs.begin_run(kennel, "DEATH_TOKEN", ids)
	var data := _run_data(members, "DEATH_TOKEN")
	var battle: Dictionary = {"units": [{"id": "RUN_DOG_1", "kind": "PLAYER", "state": {"hp": 0}}]}
	check(Dogs.apply_run_checkpoint(kennel, "DEATH_TOKEN", data, battle).is_empty(), "Stable battle death archives even before RunMember HP is settled")
	var dog: Dictionary = kennel.persistent_dogs[ids[0]]
	check(dog.life_status == "DEAD" and dog.history.deaths == 1 and dog.death_record.battle_id == "C1_N1" and dog.death_record.persistent_dog_id == ids[0], "Death records keep actual occurrence and permanent identity and count exactly once")
	var committed_death: Dictionary = kennel.duplicate(true)
	check(Dogs.mark_dead(kennel, ids[0], dog.death_record.duplicate(true)).is_empty() and kennel == committed_death, "Exact death receipt replay preserves every permanent value")
	var foreign_death: Dictionary = dog.death_record.duplicate(true)
	foreign_death.persistent_dog_id = ids[1]
	check(not Dogs.mark_dead(kennel, ids[0], foreign_death).is_empty() and kennel == committed_death, "Death transaction rejects a mismatched permanent identity before mutation")
	var conflicting_death: Dictionary = dog.death_record.duplicate(true)
	conflicting_death.receipt_id += ":CONFLICT"
	check(not Dogs.mark_dead(kennel, ids[0], conflicting_death).is_empty() and kennel == committed_death, "A different death receipt cannot overwrite the original tombstone")
	var false_missing: Dictionary = dog.death_record.duplicate(true)
	false_missing.reason = "FLED"
	check(not Dogs.mark_missing(kennel, ids[0], false_missing).is_empty() and kennel == committed_death, "A permanent death cannot be overwritten as a missing departure")
	check(not Dogs.restore_error(kennel, "DEATH_TOKEN", data).is_empty(), "Earlier living checkpoint cannot overwrite permanent death")
	check(Dogs.restore_error(kennel, "DEATH_TOKEN", data, battle).is_empty(), "Exact stable death snapshot remains recoverable")
	data.run.members[0].is_alive = false
	data.run.members[0].current_hp = 0
	data.run.state.death_history.append({"run_member_id": "RUN_DOG_1", "node_id": "C1_N1", "chapter": 1})
	data.run.campaign.state.current_chapter = 2
	data.run.campaign.chapters["2"] = {"graph": {"state": {"current_node_id": "C2_N2"}, "nodes": {"C2_N2": {}}}}
	check(Dogs.apply_run_checkpoint(kennel, "DEATH_TOKEN", data).is_empty() and dog.history.deaths == 1 and dog.death_record.battle_id == "C1_N1", "Later chapter checkpoint reuses the original death receipt")
	data.run.state.run_outcome = "DEFEAT"
	check(Dogs.finish_run(kennel, "DEATH_TOKEN", data).is_empty() and dog.history.deaths == 1, "Final archive never increments an already committed death")
	var settled := kennel.duplicate(true)
	check(Dogs.finish_run(kennel, "DEATH_TOKEN", data).is_empty() and settled == kennel, "Repeated terminal archive cannot produce a second tombstone")
	check(not Dogs.deployment_error(kennel, ids[0]).is_empty() and not Dogs.recover_missing(kennel, ids[0], "DEAD", "FAKE_FIND").is_empty(), "Dead individual cannot deploy, recover, or revive")
	check(Kennel.validate_individuals(kennel).is_empty(), "Permanent death archive is schema-valid")


func _missing_contract() -> void:
	for reason: String in ["DISMISSED", "FLED"]:
		var kennel := _fresh("MISSING_" + reason)
		var all_ids: Array = Dogs.eligible_ids(kennel)
		var ids: Array = all_ids.slice(0, 2)
		var members := _members(kennel, ids)
		Dogs.begin_run(kennel, "MISS_" + reason, ids)
		var data := _run_data(members, "MISS_" + reason, "RETREATED", true)
		data.run.members[0].departure_reason = reason
		data.run.members[0].is_active = false
		if reason == "FLED": data.run.state.flee_history.append({"run_member_id": "RUN_DOG_1", "node_id": "C1_N1", "chapter": 1})
		else: data.run.state.recruitment_history.append({"type": "REPLACE", "dismissed_member_id": "RUN_DOG_1", "node_id": "C1_N1"})
		check(Dogs.finish_run(kennel, "MISS_" + reason, data).is_empty(), "Departure archives through terminal transaction: " + reason)
		var dog: Dictionary = kennel.persistent_dogs[ids[0]]
		check(dog.life_status == "MISSING" and dog.missing_reason == reason and dog.history.deaths == 0 and dog.missing_record.persistent_dog_id == ids[0], "Missing reason and permanent identity stay distinct from death: " + reason)
		var original: Dictionary = dog.duplicate(true)
		var committed_missing: Dictionary = kennel.duplicate(true)
		check(Dogs.mark_missing(kennel, ids[0], dog.missing_record.duplicate(true)).is_empty() and kennel == committed_missing, "Exact missing receipt replay preserves every permanent value: " + reason)
		var foreign_missing: Dictionary = dog.missing_record.duplicate(true)
		foreign_missing.persistent_dog_id = ids[1]
		check(not Dogs.mark_missing(kennel, ids[0], foreign_missing).is_empty() and kennel == committed_missing, "Missing transaction rejects a mismatched permanent identity before mutation: " + reason)
		var conflicting_missing: Dictionary = dog.missing_record.duplicate(true)
		conflicting_missing.receipt_id += ":CONFLICT"
		check(not Dogs.mark_missing(kennel, ids[0], conflicting_missing).is_empty() and kennel == committed_missing, "A later missing receipt cannot replace the existing departure: " + reason)
		check(not Dogs.mark_dead(kennel, ids[0], conflicting_missing).is_empty() and kennel == committed_missing, "Missing identity cannot be overwritten by an unrelated death transaction: " + reason)
		check(not Dogs.recover_missing(kennel, ids[0], "WRONG_MISSING_RECEIPT", "WRONG_RECOVERY").is_empty() and kennel == committed_missing, "Recovery requires the current exact missing occurrence: " + reason)
		var recovery_ids: Array = all_ids.slice(2, 4)
		Dogs.begin_run(kennel, "FIND_" + reason, recovery_ids)
		var find := _run_data(_members(kennel, recovery_ids), "FIND_" + reason, "RETREATED", true)
		find.run.state.event_history.append({"node_id": "C1_EVENT", "choice_id": "FIND_MISSING", "missing_recovery": {"persistent_dog_id": dog.persistent_dog_id,
			"missing_receipt_id": dog.missing_record.receipt_id, "receipt_id": "FIND:FIND_%s:C1_EVENT" % reason}})
		check(Dogs.apply_run_checkpoint(kennel, "FIND_" + reason, find).is_empty(), "Real event receipt recovers the exact missing identity")
		check(dog.life_status == "ALIVE" and dog.rest_adventures_remaining == 1 and dog.persistent_dog_id == original.persistent_dog_id and dog.base_stats == original.base_stats and dog.visual_seed == original.visual_seed, "Recovery retains identity, attributes and appearance and requires recovery")
		check(Dogs.finish_run(kennel, "FIND_" + reason, find).is_empty() and dog.rest_adventures_remaining == 1, "Current finding adventure cannot immediately consume newly assigned recovery")
		var after: Dictionary = kennel.duplicate(true)
		check(Dogs.apply_run_checkpoint(kennel, "FIND_" + reason, find).is_empty() and after == kennel, "Repeated recovery checkpoint cannot duplicate ownership")
		check(Dogs.recover_missing(kennel, ids[0], original.missing_record.receipt_id, "FIND:FIND_%s:C1_EVENT" % reason, "FIND_" + reason).is_empty() and kennel == after, "Exact recovered-event receipt cannot reset the new rest or mutate identity: " + reason)
		check(not Dogs.recover_missing(kennel, ids[1], original.missing_record.receipt_id, "FIND:FIND_%s:C1_EVENT" % reason, "FIND_" + reason).is_empty() and kennel == after, "Recovery receipt cannot be reused for a different individual: " + reason)
		check(Kennel.validate_individuals(kennel).is_empty(), "Recovered individual and old missing record remain valid")


func _rotation_contract() -> void:
	var kennel := _fresh("ROTATION")
	var ids: Array = Dogs.eligible_ids(kennel)
	for cycle: int in 10:
		var selected: Array = ids.slice(0, 2) if cycle % 2 == 0 else ids.slice(2, 4)
		var token: String = "SAME_SEED_DISTINCT_TOKEN_%d" % cycle
		check(Dogs.begin_run(kennel, token, selected).is_empty(), "Ten-run rotation eligibility holds for cycle %d" % cycle)
		var data := _run_data(_members(kennel, selected), token, "RETREATED", true)
		check(Dogs.finish_run(kennel, token, data).is_empty(), "Actual completed-battle receipt plus terminal outcome settles cycle %d" % cycle)
		check(selected.all(func(id: String) -> bool: return kennel.persistent_dogs[id].rest_adventures_remaining == 1), "Current participants always rest after cycle %d" % cycle)
		check(Dogs.eligible_ids(kennel).size() == 2, "Other group becomes eligible after exactly one valid adventure")
		var before := kennel.duplicate(true)
		check(Dogs.finish_run(kennel, token, data).is_empty() and before == kennel, "Duplicate Summary grants no extra rest progress in cycle %d" % cycle)
		check(Kennel.validate_individuals(kennel).is_empty(), "Rotating roster validates in cycle %d" % cycle)
	check(kennel.individual_runs.size() == 10 and kennel.persistent_dogs[ids[0]].history.runs == 5, "Same seed uses unique campaign receipts and five distinct appearances per dog")
	var ready: Array = Dogs.eligible_ids(kennel)
	var resting: Array = ids.filter(func(id: String) -> bool: return kennel.persistent_dogs[id].rest_adventures_remaining == 1)
	Dogs.begin_run(kennel, "NO_BATTLE_ABANDON", ready)
	var abandoned := _run_data(_members(kennel, ready), "NO_BATTLE_ABANDON", "ABANDONED", false)
	check(not Dogs.valid_adventure(abandoned) and Dogs.finish_run(kennel, "NO_BATTLE_ABANDON", abandoned).is_empty(), "Zero-battle abandonment returns participants but is not a recovery adventure")
	check(ready.all(func(id: String) -> bool: return kennel.persistent_dogs[id].rest_adventures_remaining == 0 and kennel.persistent_dogs[id].active_run_token.is_empty()), "Zero-battle ABANDONED returns ordinary survivors without assigning a new recovery period")
	check(resting.all(func(id: String) -> bool: return kennel.persistent_dogs[id].rest_adventures_remaining == 1), "Zero-battle abandonment never advances other dogs' recovery")


func _zero_battle_abandon_contract() -> void:
	var kennel := _fresh("ZERO_BATTLE_ABANDON")
	var ids: Array = Dogs.eligible_ids(kennel)
	var selected: Array = ids.slice(0, 2)
	var resting: Array = ids.slice(2, 4)
	for id: String in resting: kennel.persistent_dogs[id].rest_adventures_remaining = 1
	var births: Dictionary = kennel.persistent_dogs.duplicate(true)
	var sequence: int = kennel.individual_sequence
	for cycle: int in 20:
		var token: String = "ZERO_BATTLE_ABANDON_%d" % cycle
		check(Dogs.begin_run(kennel, token, selected).is_empty(), "The same ready pair can begin a new zero-completion abandonment fixture: %d" % cycle)
		var data := _run_data(_members(kennel, selected), token, "ABANDONED")
		check(not Dogs.valid_adventure(data) and Dogs.finish_run(kennel, token, data).is_empty() and not kennel.individual_runs[token].valid_adventure, "Zero-completion abandonment remains invalid as another dog's recovery adventure: %d" % cycle)
		check(selected.all(func(id: String) -> bool: return kennel.persistent_dogs[id].life_status == "ALIVE" and kennel.persistent_dogs[id].active_run_token.is_empty() and kennel.persistent_dogs[id].rest_adventures_remaining == 0), "Ordinary zero-completion abandonment never places the current pair into new recovery: %d" % cycle)
		check(resting.all(func(id: String) -> bool: return kennel.persistent_dogs[id].rest_adventures_remaining == 1), "Existing nonparticipants retain their original required effective adventure: %d" % cycle)
		check(Dogs.ensure_minimum_departure(kennel).is_empty() and kennel.persistent_dogs.size() == 4 and kennel.individual_sequence == sequence and kennel.shelter_sequence == 0, "Repeated zero-completion abandonment cannot turn four dogs into an accumulating shelter roster: %d" % cycle)
		check(ids.all(func(id: String) -> bool: return kennel.persistent_dogs[id].base_stats == births[id].base_stats and kennel.persistent_dogs[id].generation_seed == births[id].generation_seed and kennel.persistent_dogs[id].visual_seed == births[id].visual_seed and kennel.persistent_dogs[id].reveal_mask == births[id].reveal_mask), "Repeated early abandonment preserves every original identity, birth attribute, seed and reveal state: %d" % cycle)
		var settled: Dictionary = kennel.duplicate(true)
		check(Dogs.finish_run(kennel, token, data).is_empty() and kennel == settled and Kennel.validate_individuals(kennel).is_empty(), "Repeated terminal archive leaves zero-completion history and all recovery states unchanged: %d" % cycle)
	var completed_token: String = "ABANDON_AFTER_COMPLETED_BATTLE"
	check(Dogs.begin_run(kennel, completed_token, selected).is_empty(), "A later fixture begins with the unchanged ready pair")
	var completed := _run_data(_members(kennel, selected), completed_token, "ABANDONED", true)
	check(Dogs.valid_adventure(completed) and Dogs.finish_run(kennel, completed_token, completed).is_empty(), "Abandonment after an actual completed-Battle receipt retains the normal valid-adventure policy")
	check(selected.all(func(id: String) -> bool: return kennel.persistent_dogs[id].rest_adventures_remaining == 1) and resting.all(func(id: String) -> bool: return kennel.persistent_dogs[id].rest_adventures_remaining == 0), "Completed-Battle abandonment rests current survivors and advances only the frozen other pair")
	var retreat_token: String = "ZERO_BATTLE_RETREATED"
	check(Dogs.begin_run(kennel, retreat_token, resting).is_empty(), "The recovered other pair starts a separate no-Battle retreat fixture")
	var retreat := _run_data(_members(kennel, resting), retreat_token, "RETREATED")
	check(Dogs.finish_run(kennel, retreat_token, retreat).is_empty() and resting.all(func(id: String) -> bool: return kennel.persistent_dogs[id].rest_adventures_remaining == 1), "The exception is limited to ABANDONED and does not change another legal terminal outcome")
	var lost := _fresh("ZERO_BATTLE_LOSS")
	var lost_ids: Array = Dogs.eligible_ids(lost)
	check(Dogs.begin_run(lost, "ZERO_BATTLE_LOSS", lost_ids.slice(0, 2)).is_empty(), "Zero-completion loss fixture reserves distinct permanent individuals")
	var losses := _run_data(_members(lost, lost_ids.slice(0, 2)), "ZERO_BATTLE_LOSS", "ABANDONED")
	losses.run.members[0].is_alive = false
	losses.run.members[0].current_hp = 0
	losses.run.state.death_history.append({"run_member_id": "RUN_DOG_1", "node_id": "C1_N1", "chapter": 1})
	losses.run.members[1].is_active = false
	losses.run.members[1].departure_reason = "FLED"
	losses.run.state.flee_history.append({"run_member_id": "RUN_DOG_2", "node_id": "C1_N1", "chapter": 1})
	check(Dogs.finish_run(lost, "ZERO_BATTLE_LOSS", losses).is_empty() and lost.persistent_dogs[lost_ids[0]].life_status == "DEAD" and lost.persistent_dogs[lost_ids[1]].life_status == "MISSING", "Zero-completion abandonment still permanently commits a real death and a distinct flee")
	check(lost.persistent_dogs[lost_ids[0]].history.deaths == 1 and lost.persistent_dogs[lost_ids[1]].history.fled == 1 and Kennel.validate_individuals(lost).is_empty(), "The narrow rest exception never changes death, missing receipts or their once-only counts")


func _recruitment_contract() -> void:
	var kennel := _fresh("RECRUITMENT")
	var ids: Array = Dogs.eligible_ids(kennel).slice(0, 2)
	Dogs.begin_run(kennel, "RECRUIT_TOKEN", ids)
	var members := _members(kennel, ids)
	var candidate: Dictionary = DogRecord.create("DOG_A", "CANDIDATE_PERMANENT", 1234, 5678, "中途伙伴")
	var incoming: Dictionary = _members({"persistent_dogs": {candidate.persistent_dog_id: candidate}}, [candidate.persistent_dog_id])[0]
	incoming.run_member_id = "RUN_DOG_3"
	incoming.source = "EVENT"
	members.append(incoming)
	var data := _run_data(members, "RECRUIT_TOKEN", "RETREATED", true)
	check(not Dogs.restore_error(kennel, "RECRUIT_TOKEN", data).is_empty() and not kennel.persistent_dogs.has(candidate.persistent_dog_id), "Merely viewing a candidate never creates permanent ownership")
	data.run.state.recruitment_history.append({"type": "RECRUIT", "node_id": "C1_EVENT", "run_member_id": "RUN_DOG_3", "candidate": {"persistent_dog": candidate}})
	check(Dogs.finish_run(kennel, "RECRUIT_TOKEN", data).is_empty(), "Confirmed original recruitment history creates exactly one permanent individual")
	check(kennel.persistent_dogs.size() == 5 and kennel.persistent_dogs[candidate.persistent_dog_id].rest_adventures_remaining == 1, "Mid-run recruited dog enters participants and must rest")
	var previous := kennel.duplicate(true)
	check(Dogs.finish_run(kennel, "RECRUIT_TOKEN", data).is_empty() and previous == kennel, "Repeated recruit and terminal receipts do not copy permanent dogs")


func _shelter_contract() -> void:
	var kennel := _fresh("SHELTER")
	var ids: Array = Dogs.eligible_ids(kennel)
	for id: String in ids:
		kennel.persistent_dogs[id].rest_adventures_remaining = 1
	check(Dogs.ensure_minimum_departure(kennel).is_empty() and Dogs.eligible_ids(kennel).size() == 2 and kennel.persistent_dogs.size() == 6, "Minimum legal shelter adds exactly the two missing ready dogs")
	var before := kennel.duplicate(true)
	for repeat: int in 100:
		check(Dogs.ensure_minimum_departure(kennel).is_empty() and before == kennel, "Repeated kennel opening cannot reroll or accumulate shelter dogs %d" % repeat)
	check(kennel.individual_receipts.size() == 1 and Kennel.validate_individuals(kennel).is_empty(), "One shelter transaction has one persisted receipt")


func _terminal_boundary_contract() -> void:
	for rejected: String in ["IN_PROGRESS", "UNKNOWN_TERMINAL", "CONFIGURATION_ERROR"]:
		var kennel := _fresh("TERMINAL_BOUNDARY_" + rejected)
		var all_ids: Array = Dogs.eligible_ids(kennel)
		var selected: Array = all_ids.slice(0, 2)
		for id: String in all_ids.slice(2, 4): kennel.persistent_dogs[id].rest_adventures_remaining = 1
		var token: String = "TERMINAL_BOUNDARY_" + rejected
		check(Dogs.begin_run(kennel, token, selected).is_empty(), "Terminal-boundary fixture reserves actual permanent participants: " + rejected)
		var data := _run_data(_members(kennel, selected), token, "RETREATED" if rejected == "CONFIGURATION_ERROR" else rejected, true)
		if rejected == "CONFIGURATION_ERROR": data.run.state.configuration_error = "CONTROLLED_INVALID_CONFIGURATION"
		var before := kennel.duplicate(true)
		check(not Dogs.valid_adventure(data) and not Dogs.finish_run(kennel, token, data).is_empty() and kennel == before, "In-progress, unknown or invalid-config archive cannot settle or advance recovery: " + rejected)
	var kennel := _fresh("SETTLED_OLD_CHECKPOINT")
	var selected: Array = Dogs.eligible_ids(kennel).slice(0, 2)
	var token: String = "SETTLED_OLD_CHECKPOINT"
	check(Dogs.begin_run(kennel, token, selected).is_empty(), "Settled-checkpoint fixture starts once")
	var active := _run_data(_members(kennel, selected), token)
	var completed := _run_data(_members(kennel, selected), token, "RETREATED", true)
	check(Dogs.finish_run(kennel, token, completed).is_empty(), "One legal terminal archive commits the fixture")
	var settled := kennel.duplicate(true)
	check(not Dogs.restore_error(kennel, token, active).is_empty() and not Dogs.apply_run_checkpoint(kennel, token, active).is_empty() and kennel == settled, "An old in-progress checkpoint cannot reopen a permanently settled adventure")
	check(not Dogs.begin_run(kennel, token, selected).is_empty() and kennel == settled, "A settled token cannot reserve the same individuals for another adventure")
	check(Dogs.finish_run(kennel, token, completed).is_empty() and kennel == settled, "Terminal replay leaves recovery, observation and adventure history unchanged")
	check(Kennel.validate_individuals(kennel).is_empty(), "Terminal boundary rejects preserve a strictly valid permanent kennel")


func _finish() -> void:
	if not report_path.is_empty():
		DirAccess.make_dir_recursive_absolute(report_path.get_base_dir())
		var file := FileAccess.open(report_path, FileAccess.WRITE)
		file.store_string(JSON.stringify({"passed": failures.is_empty(), "checks": checks, "failures": failures,
			"evidence_kind": "PURE_VALUE_LIFECYCLE_SERVICE_CONTRACTS; BATTLE_FACTS_ARE_CONTROLLED_INPUTS"}, "\t"))
		file.close()
	print("RESULT: %d checks, %d failures" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)
