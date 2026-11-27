extends "res://tests/normal_individual_survival_checks.gd"

const Room = preload("res://run/run_route_node_data.gd")
const KennelData = preload("res://meta/kennel_state.gd")
var ui_observations: Dictionary = {"scope": "CONTROLLED_UI_ROSTER_AND_REAL_CAMP_FIND_INPUT", "geometry": [], "rejected_saves": [], "screenshots": []}
var _ui_execution: String = ""


func _run() -> void:
	root.size = Vector2i(1152, 648)
	_ui_execution = ("headless" if DisplayServer.get_name() == "headless" else "visual") + "-" + str(Time.get_ticks_usec())
	await _new_sandbox("ui-five-states")
	await _kennel_states()
	await _new_sandbox("ui-shelter")
	await _shelter_ui()
	await _new_sandbox("ui-formal-shelter")
	await _formal_shelter_ui()
	await _new_sandbox("ui-camp")
	await _camp_ui()
	await _new_sandbox("ui-find")
	await _find_ui()
	if is_instance_valid(screen): screen.shutdown(); screen.free(); screen = null
	await process_frame
	check(int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)) == 0, "Individual UI and strict-room fixtures release all scene nodes")
	var result: Dictionary = {"passed": failures.is_empty(), "checks": checks, "failures": failures, "observations": ui_observations}
	var file := FileAccess.open(report_path, FileAccess.WRITE)
	if file != null: file.store_string(JSON.stringify(result, "\t", false)); file.close()
	print(JSON.stringify({"passed": failures.is_empty(), "checks": checks, "failures": failures}))
	quit(0 if failures.is_empty() else 1)


func _new_sandbox(label: String) -> void:
	await super._new_sandbox("isolated-ui/" + _ui_execution + "/" + label)


func _kennel_states() -> void:
	var data: Dictionary = screen.meta.store.state.export_data()
	var kennel: Dictionary = data.kennel_data
	for index: int in 24:
		var id: String = "UI_DOG_%02d" % index
		kennel.persistent_dogs[id] = DogRecord.create("DOG_A" if index % 2 == 0 else "DOG_B", id, 7000 + index, 8000 + index, "档案伙伴%02d" % index)
	kennel.persistent_dogs.UI_DOG_01.rest_adventures_remaining = 1
	check(Dogs.begin_run(kennel, "UI_ACTIVE_RUN", ["UI_DOG_02", "UI_DOG_03"], "RUN_UI_SOURCE").is_empty(), "Controlled UI fixture uses an actual active individual ledger")
	check(Dogs.mark_missing(kennel, "UI_DOG_04", _source_event(kennel.persistent_dogs.UI_DOG_04, "DISMISSED", "UI_MISSING")).is_empty(), "Controlled UI fixture creates a valid missing source receipt")
	check(Dogs.mark_dead(kennel, "UI_DOG_05", _source_event(kennel.persistent_dogs.UI_DOG_05, "DAMAGE", "UI_DEATH")).is_empty(), "Controlled UI fixture creates a valid permanent death receipt")
	kennel.persistent_dogs.UI_DOG_00.display_name = "长名字伙伴".repeat(8)
	for index: int in 20:
		var outcome: String = ["VICTORY", "RETREATED", "ABANDONED"][index % 3]
		kennel.persistent_dogs.UI_DOG_00.adventure_history.append(_adventure(kennel.persistent_dogs.UI_DOG_00, index, outcome, ""))
	kennel.persistent_dogs.UI_DOG_00.history.runs = 20
	kennel.persistent_dogs.UI_DOG_00.history.battles = 20
	kennel.persistent_dogs.UI_DOG_04.adventure_history.append(_adventure(kennel.persistent_dogs.UI_DOG_04, 20, "RETREATED", "DISMISSED"))
	kennel.persistent_dogs.UI_DOG_05.adventure_history.append(_adventure(kennel.persistent_dogs.UI_DOG_05, 21, "DEFEAT", "DEAD"))
	for id: String in ["UI_DOG_04", "UI_DOG_05"]:
		kennel.persistent_dogs[id].history.runs = 1
		kennel.persistent_dogs[id].history.battles = 1
	check(KennelData.validate_individuals(kennel).is_empty() and screen.meta.store.save_data(data), "Controlled five-state roster passes strict Meta persistence")
	screen.open_kennel()
	await _settle()
	var ui: Control = screen.kennel_ui
	check(ui.status_label.text.contains("暂无收容记录"), "A roster without shelter receipts does not claim a new or previous grant")
	var states: Dictionary = {"READY": "UI_DOG_00", "RESTING": "UI_DOG_01", "IN_RUN": "UI_DOG_02", "MISSING": "UI_DOG_04", "DEAD": "UI_DOG_05"}
	for state: String in states:
		await _select_individual(states[state])
		check(ui.heading.text.contains(DogView.STATES[state]), "Kennel displays the correct permanent availability: " + state)
		check(ui.details.text.contains("法术 ?") and ui.details.text.contains("沉着 ?"), "Both hidden real attributes remain question marks in " + state)
		check(ui.details.text.contains("属性 Seed " + str(kennel.persistent_dogs[states[state]].generation_seed)) and ui.details.text.contains("共同完成战斗") and ui.details.text.contains("营地观察占用一次主要行动"), "Individual UI shows generation Seed and real unknown-potential learning rules")
		check(ui.build_button.disabled == (state != "READY"), "Build action reflects permanent deployment eligibility: " + state)
		check(ui.dog_rename_button.disabled == (state == "IN_RUN") and ui.dog_name_input.editable == (state != "IN_RUN"), "Name editor reflects the active-adventure restriction: " + state)
		check(ui.get_global_rect().encloses(ui.heading.get_global_rect()), "A long permanent display name wraps inside the existing kennel panel")
		if state == "MISSING": check(ui.details.text.contains("失踪来源：第2章") and ui.details.text.contains("C2_L4_N1") and ui.details.text.contains("RUN_UI_SOURCE") and ui.details.text.contains("替换后失踪"), "Missing archive shows its real chapter, room and adventure source")
		if state == "DEAD": check(ui.details.text.contains("永久阵亡：第2章") and ui.details.text.contains("C2_L4_N1") and ui.details.text.contains("DAMAGE") and ui.details.text.contains("失败 · 实参战 1 场"), "Permanent death archive shows its actual source and reason")
		await _capture_ui("kennel-" + state.to_lower(), [ui.back_button, ui.build_button, ui.dog_rename_button])
		if state in ["MISSING", "DEAD"]:
			await _capture_ui("kennel-" + state.to_lower() + "-source", [ui.back_button, ui.build_button], true)
	ui.individual_filter.select(0)
	ui.refresh()
	await _settle()
	var before: float = ui.character_list.get_v_scroll_bar().value
	ui.character_list.grab_focus()
	await _key(KEY_END)
	check(ui.character_list.get_selected_items()[0] == ui.character_list.item_count - 1 and ui.character_list.get_v_scroll_bar().value > before, "Actual End key scrolls the long individual and breed list to its last item")
	await _capture_ui("kennel-list-scrolled", [ui.back_button, ui.build_button])
	await _select_individual("UI_DOG_00")
	await _settle()
	check(ui.details.text.contains("UI_HISTORY_00") and ui.details.text.contains("UI_HISTORY_19") and ui.details.text.contains("胜利") and ui.details.text.contains("撤离") and ui.details.text.contains("放弃") and ui.details.text.contains("已归队"), "All validated controlled Run history entries and localized results render in the actual archive")
	var bar: VScrollBar = ui.details.get_v_scroll_bar()
	check(bar.max_value > bar.page, "Long individual detail uses its real RichTextLabel vertical scrollbar")
	var old_scroll: float = bar.value
	await _wheel(ui.details.get_global_rect().get_center(), 120)
	check(bar.value > old_scroll and bar.value + bar.page >= bar.max_value - 2, "Real mouse-wheel input reaches the long archive bottom")
	ui_observations["detail_scroll"] = {"before": old_scroll, "after": bar.value, "page": bar.page, "maximum": bar.max_value}
	await _capture_ui("kennel-detail-scrolled", [ui.back_button, ui.build_button, ui.dog_rename_button], true)
	ui_observations["five_states"] = states
	ui_observations["roster_kind"] = "CONTROLLED_VALIDATED_UI_FIXTURE; NO GAMEPLAY_OUTCOME_CLAIM"
	await _click(ui.back_button, "close actual kennel")


func _adventure(dog: Dictionary, index: int, outcome: String, departure: String) -> Dictionary:
	return {"receipt_id": "UI_ADVENTURE_" + str(index), "run_token": "UI_HISTORY_TOKEN_" + str(index) if departure.is_empty() else "UI_SOURCE", "run_id": "UI_HISTORY_%02d" % index if departure.is_empty() else "RUN_UI_SOURCE", "run_member_id": "SOURCE_MEMBER",
		"outcome": outcome, "valid_adventure": outcome != "ABANDONED", "battles": 1, "kills": 0, "boss_battles": 0,
		"chapter": 2, "returned": departure.is_empty(), "departure_reason": departure, "display_name": dog.display_name, "base_stats": dog.base_stats.duplicate(true)}


func _shelter_ui() -> void:
	var data: Dictionary = screen.meta.store.state.export_data()
	var kennel: Dictionary = data.kennel_data
	var ids: Array = kennel.persistent_dogs.keys()
	for index: int in 3: kennel.persistent_dogs[ids[index]].rest_adventures_remaining = 1
	check(Dogs.eligible_ids(kennel).size() == 1 and Dogs.ensure_minimum_departure(kennel).is_empty(), "Real shelter service adds only the one missing ready individual")
	check(kennel.persistent_dogs.size() == 5 and kennel.shelter_sequence == 1 and screen.meta.store.save_data(data), "One shelter service transaction persists its actual receipt")
	screen.open_kennel()
	await _settle()
	var ui: Control = screen.kennel_ui
	check(ui.status_label.text.contains("最近收容记录：第1次补入1只") and ui.status_label.text.contains("不足两只时仅补足差额") and ui.status_label.text.contains("重复打开不重复领取"), "Player shelter message derives from the actual last receipt and states the real minimum rule")
	var before: Dictionary = screen.meta.state_data()
	ui.present()
	ui.present()
	check(screen.meta.state_data() == before and screen.ownership.state_data().persistent_dogs.size() == 5, "Repeated kennel opening displays the receipt without issuing another dog")
	await _capture_ui("kennel-shelter-receipt", [ui.back_button, ui.build_button, ui.dog_rename_button])
	ui_observations["shelter"] = {"sequence": kennel.shelter_sequence, "roster_size": kennel.persistent_dogs.size(), "status_text": ui.status_label.text, "source": "ACTUAL_SERVICE_ON_CONTROLLED_ONE_READY_ROSTER"}
	await _click(ui.back_button, "close shelter kennel")


func _formal_shelter_ui() -> void:
	var data: Dictionary = screen.meta.store.state.export_data()
	var original: Dictionary = data.kennel_data.persistent_dogs.duplicate(true)
	for dog: Dictionary in data.kennel_data.persistent_dogs.values(): dog.rest_adventures_remaining = 1
	check(screen.meta.store.save_data(data) and Dogs.eligible_ids(screen.ownership.state_data()).is_empty(), "All four initial individuals are really persisted as resting before formal Setup refresh")
	screen._refresh_build_setup()
	await _settle()
	var after: Dictionary = screen.ownership.state_data()
	var new_ids: Array = after.persistent_dogs.keys().filter(func(id: String) -> bool: return not original.has(id))
	check(after.persistent_dogs.size() == 6 and new_ids.size() == 2 and Dogs.eligible_ids(after).size() == 2 and after.shelter_sequence == 1, "Actual formal Setup entry issues exactly the two missing ready individuals")
	for id: String in original:
		check(after.persistent_dogs[id].base_stats == original[id].base_stats and after.persistent_dogs[id].generation_seed == original[id].generation_seed and after.persistent_dogs[id].rest_adventures_remaining == 1, "Formal minimum shelter does not reroll or accelerate an original resting individual")
	var permanent: Dictionary = screen.meta.state_data()
	for repeat: int in 100:
		screen.open_kennel()
		screen.kennel_ui.close()
		screen._refresh_build_setup()
		await process_frame
		check(screen.meta.state_data() == permanent, "Actual repeated kennel and Build refresh cannot issue or reroll any individual: " + str(repeat + 1))
	await _reopen()
	await _settle()
	check(screen.meta.state_data() == permanent and screen.ownership.state_data().persistent_dogs.size() == 6, "Fresh formal scene reads the exact same six individuals and shelter receipt from disk")
	for id: String in new_ids:
		check(screen.ownership.state_data().persistent_dogs[id] == after.persistent_dogs[id], "New shelter ID, generation attributes, name, visual seed and status persist across fresh scene reopen")
	screen.open_kennel()
	await _select_individual(new_ids[0])
	check(screen.kennel_ui.status_label.text.contains("最近收容记录：第1次补入2只"), "Official shelter UI reports the real two-dog receipt rather than another grant")
	await _capture_ui("kennel-formal-shelter-persisted", [screen.kennel_ui.back_button, screen.kennel_ui.build_button, screen.kennel_ui.dog_rename_button])
	ui_observations["formal_shelter"] = {"original_ids": original.keys(), "new_ids": new_ids, "kennel_refreshes": 100, "build_refreshes": 100,
		"fresh_scene_reopens": 1, "roster_size": after.persistent_dogs.size(), "shelter_sequence": after.shelter_sequence, "dogs": after.persistent_dogs.duplicate(true), "source": "ACTUAL_META_WRITE_SETUP_REFRESH_AND_FRESH_SCENE_DISK_READ"}
	await _click(screen.kennel_ui.back_button, "close official persisted shelter kennel")


func _source_event(dog: Dictionary, reason: String, receipt: String) -> Dictionary:
	return {"receipt_id": receipt, "persistent_dog_id": dog.persistent_dog_id, "run_token": "UI_SOURCE", "run_id": "RUN_UI_SOURCE", "run_member_id": "SOURCE_MEMBER",
		"chapter": 2, "battle_id": "C2_L4_N1", "reason": reason, "display_name": dog.display_name, "base_stats": dog.base_stats.duplicate(true)}


func _select_individual(id: String) -> void:
	var ui: Control = screen.kennel_ui
	ui.individual_filter.select(0)
	ui.selected_id = id
	ui.refresh()
	await _settle()
	check(ui.selected_id == id, "Actual kennel keeps selected permanent ID: " + id)


func _camp_ui() -> void:
	if not _select_available_build(): return
	check(screen.start_run(4242, screen.setup_ui.get_members()), "UI camp starts a formal individual Campaign")
	var route: Array[String] = _route_to_kind(Room.NodeType.REST)
	check(not route.is_empty(), "UI observation uses a real connected Camp")
	if route.is_empty() or not await _walk(route, route.back()): return
	var member: RefCounted = screen.run_state.living_members()[0]
	var id: String = member.persistent_dog_id
	await _click(screen.node_ui.member_buttons[member.run_member_id], "select actual Camp observer")
	await _settle()
	var ui: Control = screen.node_ui
	check(ui._hint.text.contains("观察未知潜力"), "Camp header includes the observation action")
	check(ui.choice_buttons.size() == 5, "Camp presents all five mutually exclusive main actions")
	await _capture_ui("camp-options-top", [ui.skip_button, ui.next_button])
	var observe: Button = _choice(ui, "OBSERVE_COMPANION")
	await _ensure_choice(ui, observe)
	check(ui.scroll.get_v_scroll_bar().value > 0, "Observation is reached through the actual Camp ScrollContainer")
	await _capture_ui("camp-observe-scrolled", [observe, ui.skip_button, ui.next_button])
	var before: Dictionary = {"hp": member.current_hp, "stress": member.current_stress, "stats": member.stats_snapshot.duplicate(true), "injuries": member.injuries.duplicate(true), "supply": screen.run_state.supply.export_data(), "dog": member.persistent_dog_snapshot.duplicate(true)}
	await _click(observe, "actual Observe Companion")
	await _settle()
	check(screen.rest_model.resolved and member.persistent_dog_snapshot.reveal_progress == 2, "Real Camp button reveals the remaining fixed potential")
	check(member.current_hp == before.hp and member.current_stress == before.stress and member.stats_snapshot == before.stats and member.injuries == before.injuries and screen.run_state.supply.export_data() == before.supply, "UI observation grants no healing, calm, injury care, resource or reroll")
	check(not screen.choose_rest_option("FORAGE") and not screen.choose_rest_option("OBSERVE_COMPANION"), "Actual UI observation consumes the exclusive Camp action")
	check(screen.save_checkpoint(), "Real observed Camp checkpoint validates and commits: " + screen.save_error)
	await _capture_ui("camp-observed-result", [ui.next_button])
	var saved: Dictionary = screen.run_store.inspect().snapshot
	check(Validator.validate(saved).is_empty(), "Unmodified real observed Camp save validates")
	_camp_rejections(saved)
	var permanent: Dictionary = screen.meta.state_data()
	await _reopen()
	check(screen.continue_saved_run(), "Actual Camp UI restores from disk without replay: " + screen.save_status.text)
	await _settle()
	check(screen.meta.state_data() == permanent and not screen.choose_rest_option("OBSERVE_COMPANION"), "Camp restore cannot reveal or award twice")
	ui_observations["camp"] = {"node_id": route.back(), "persistent_dog_id": id, "before": before, "change": screen.rest_model.last_change.duplicate(true), "source": "DEBUG_ASSISTED_REAL_ROUTE_THEN_NATIVE_MOUSE_ACTION"}


func _camp_rejections(saved: Dictionary) -> void:
	for field: String in ["persistent_dog_id", "receipt_id", "reveal_mask"]:
		_reject(saved, "Camp observation missing " + field, func(value: Dictionary) -> void: value.run.state.rest_history.back().attribute_observation.erase(field))
	_reject(saved, "Camp observation unknown field", func(value: Dictionary) -> void: value.run.state.rest_history.back().attribute_observation["future"] = true)
	_reject(saved, "Camp observation wrong mask type", func(value: Dictionary) -> void: value.run.state.rest_history.back().attribute_observation.reveal_mask = "3")
	_reject(saved, "Camp observation wrong persistent identity", func(value: Dictionary) -> void: value.run.state.rest_history.back().attribute_observation.persistent_dog_id = "OTHER")
	_reject(saved, "Camp observation wrong global receipt", func(value: Dictionary) -> void: value.run.state.rest_history.back().attribute_observation.receipt_id = "CAMP:OTHER")
	_reject(saved, "Camp observation attached to Forage", func(value: Dictionary) -> void: value.run.state.rest_history.back().option_id = "FORAGE")
	_reject(saved, "Camp observation missing payload", func(value: Dictionary) -> void: value.run.state.rest_history.back().erase("attribute_observation"))
	_reject(saved, "Camp observation invalid reveal mask", func(value: Dictionary) -> void: value.run.state.rest_history.back().attribute_observation.reveal_mask = 0)
	_reject(saved, "Camp observation fake food", func(value: Dictionary) -> void: value.run.state.rest_history.back().food_gained = 1)
	_reject(saved, "Camp observation fake healing in member row", func(value: Dictionary) -> void: value.run.state.rest_history.back().member_changes[0].hp_after += 1)
	_reject(saved, "Camp observation duplicate node action", func(value: Dictionary) -> void: value.run.state.rest_history.append(value.run.state.rest_history.back().duplicate(true)))
	_reject(saved, "Camp observation from a Trait room", func(value: Dictionary) -> void:
		var node: String = value.run.state.rest_history.back().node_id
		value.run.campaign.chapters["1"].graph.nodes[node].node_type = Room.NodeType.TRAIT_REWARD)
	_reject(saved, "Camp observation unknown Run field", func(value: Dictionary) -> void: value.run.state["individual_future"] = true)
	_reject(saved, "Camp observation missing Run token", func(value: Dictionary) -> void: value.run.state.erase("individual_run_token"))
	_reject(saved, "Camp observation unknown member field", func(value: Dictionary) -> void: value.run.members[0]["individual_future"] = true)
	_reject(saved, "Camp observation missing persistent snapshot", func(value: Dictionary) -> void: value.run.members[0].erase("persistent_dog_snapshot"))
	_reject(saved, "Camp action unknown top-level field", func(value: Dictionary) -> void: value.run.state.rest_history.back()["future"] = true)
	_reject(saved, "Camp action wrongly typed resource counter", func(value: Dictionary) -> void: value.run.state.rest_history.back().food_before = float(value.run.state.rest_history.back().food_before))
	_reject(saved, "Camp result model missing observation", func(value: Dictionary) -> void: value.models.rest_model.last_change.erase("attribute_observation"))
	_reject(saved, "Camp result model reopened as unresolved", func(value: Dictionary) -> void: value.models.rest_model.resolved = false)


func _find_ui() -> void:
	var data: Dictionary = screen.meta.store.state.export_data()
	var original: Dictionary = DogRecord.create("DOG_B", "UI_FIND_ORIGINAL", 9941, 9942, "找回伙伴")
	data.kennel_data.persistent_dogs[original.persistent_dog_id] = original
	check(Dogs.mark_missing(data.kennel_data, original.persistent_dog_id, _source_event(original, "FLED", "UI_FIND_MISSING")).is_empty() and screen.meta.store.save_data(data), "A validated frozen missing individual is persisted before the real Campaign")
	if not _select_available_build(): return
	check(screen.start_run(4242, screen.setup_ui.get_members()), "UI Find starts with other ready individuals")
	var route: Array[String] = _route_to_kind(Room.NodeType.EVENT)
	check(not route.is_empty(), "UI Find uses a genuine connected Event")
	if route.is_empty() or not await _walk(route, route.back()): return
	var ui: Control = screen.event_ui
	var find: Button = _choice(ui, "FIND_MISSING")
	check(is_instance_valid(find) and find.details.text.contains("不会加入本次队伍"), "Frozen Find candidate explains kennel return without current party recruitment")
	if not is_instance_valid(find): return
	await _ensure_choice(ui, find)
	await _capture_ui("event-find-original", [find, ui.skip_button, ui.next_button])
	check(screen.save_checkpoint(), "Pending original Find candidate saves without reroll: " + screen.save_error)
	var pending: Dictionary = screen.run_store.inspect().snapshot
	check(Validator.validate(pending).is_empty(), "Unmodified pending fixed Find candidate validates")
	_find_rejections(pending, false)
	var plan: Dictionary = screen.event_model.get_offer()
	await _reopen()
	check(screen.continue_saved_run(), "Pending Find restores from an actual fresh Controller")
	await _settle()
	check(screen.event_model.get_offer() == plan, "Restored Find retains exactly the original individual, seed and choices")
	ui = screen.event_ui
	find = _choice(ui, "FIND_MISSING")
	await _ensure_choice(ui, find)
	var party_before: Array = screen.run_state.party_members.map(func(member: RefCounted) -> String: return member.persistent_dog_id)
	await _click(find, "actual Find Missing Companion")
	await _settle()
	check(screen.event_model.resolved and not screen.choose_event("FIND_MISSING"), "Actual Find button commits once")
	check(screen.save_checkpoint(), "Actual Find result saves through strict event identity checks: " + screen.save_error)
	var recovered: Dictionary = screen.ownership.state_data().persistent_dogs[original.persistent_dog_id]
	check(recovered.life_status == "ALIVE" and recovered.rest_adventures_remaining == 1 and recovered.active_run_token.is_empty() and recovered.missing_record.recovered, "Original found individual returns to kennel resting")
	for key: String in ["persistent_dog_id", "base_stats", "generation_seed", "visual_seed", "display_name", "reveal_mask"]:
		check(recovered[key] == original[key], "Find UI never rerolls original permanent field: " + key)
	check(screen.run_state.party_members.map(func(member: RefCounted) -> String: return member.persistent_dog_id) == party_before and not party_before.has(original.persistent_dog_id), "Found dog is absent from the unchanged current party")
	check(ui.change_label.text.contains("当前队伍保持不变") and ui.change_label.text.contains("犬舍"), "Find result describes the actual permanent return")
	await _capture_ui("event-find-result", [ui.next_button])
	var saved: Dictionary = screen.run_store.inspect().snapshot
	check(Validator.validate(saved).is_empty(), "Unmodified real Find receipt validates")
	_find_rejections(saved, true)
	var permanent: Dictionary = screen.meta.state_data()
	await _reopen()
	check(screen.continue_saved_run(), "Resolved Find reopens without replay")
	await _settle()
	check(screen.meta.state_data() == permanent and not screen.choose_event("FIND_MISSING"), "Repeated Find restore cannot award another identity or rest transaction")
	ui_observations["find"] = {"node_id": route.back(), "original": original, "recovered": recovered, "party_ids": party_before, "plan": plan, "source": "CONTROLLED_PREEXISTING_MISSING_RECORD_THEN_REAL_EVENT_AND_NATIVE_MOUSE_ACTION"}
	check(screen.finish_utility_node() and screen.request_retreat() and screen.confirm_retreat(), "The recovery Campaign exits through the real room and retreat flow")
	await _settle()
	check(screen.restart_same_seed(), "The ended recovery Campaign returns to actual Setup")
	screen.open_kennel()
	await _select_individual(original.persistent_dog_id)
	check(screen.kennel_ui.heading.text.contains("休整中") and screen.kennel_ui.details.text.contains("找回原个体") and screen.ownership.state_data().persistent_dogs[original.persistent_dog_id].rest_adventures_remaining == 1, "The actually found original appears in the real kennel with its source and unconsumed compulsory rest")
	await _capture_ui("kennel-found-original", [screen.kennel_ui.back_button, screen.kennel_ui.build_button, screen.kennel_ui.dog_rename_button])
	await _capture_ui("kennel-found-original-source", [screen.kennel_ui.back_button, screen.kennel_ui.build_button], true)


func _find_rejections(saved: Dictionary, resolved: bool) -> void:
	var node: String = saved.models.event_model.node_id
	_reject(saved, "Find missing fixed persistent identity", func(value: Dictionary) -> void: value.models.event_model.offers_cache[node].erase("missing_dog_id"))
	_reject(saved, "Find missing source receipt", func(value: Dictionary) -> void: value.models.event_model.offers_cache[node].erase("missing_receipt_id"))
	_reject(saved, "Find wrong source receipt", func(value: Dictionary) -> void: value.models.event_model.offers_cache[node].missing_receipt_id = "OTHER")
	_reject(saved, "Find cache and immutable event history mismatch", func(value: Dictionary) -> void: value.models.event_model.offers_cache[node].seed += 1)
	_reject(saved, "Find candidate belongs to non-Event room", func(value: Dictionary) -> void: value.run.campaign.chapters["1"].graph.nodes[node].node_type = Room.NodeType.REST)
	_reject(saved, "Find candidate unknown effect", func(value: Dictionary) -> void:
		for choice: Dictionary in value.models.event_model.offers_cache[node].choices:
			if choice.id == "FIND_MISSING": choice["heal_fraction"] = 1.0)
	_reject(saved, "Find candidate grants food", func(value: Dictionary) -> void:
		for choice: Dictionary in value.models.event_model.offers_cache[node].choices:
			if choice.id == "FIND_MISSING": choice.food_result = 1)
	if not resolved: return
	for field: String in ["persistent_dog_id", "missing_receipt_id", "receipt_id"]:
		_reject(saved, "Find receipt missing " + field, func(value: Dictionary) -> void: value.run.state.event_history.back().missing_recovery.erase(field))
	_reject(saved, "Find receipt unknown field", func(value: Dictionary) -> void: value.run.state.event_history.back().missing_recovery["future"] = true)
	_reject(saved, "Find receipt wrong persistent identity", func(value: Dictionary) -> void: value.run.state.event_history.back().missing_recovery.persistent_dog_id = "OTHER")
	_reject(saved, "Find receipt wrong global event identity", func(value: Dictionary) -> void: value.run.state.event_history.back().missing_recovery.receipt_id = "FIND:OTHER")
	_reject(saved, "Find result missing receipt", func(value: Dictionary) -> void: value.run.state.event_history.back().erase("missing_recovery"))
	_reject(saved, "Find result wrong choice", func(value: Dictionary) -> void: value.run.state.event_history.back().choice_id = "SKIP")
	_reject(saved, "Find result wrong event id", func(value: Dictionary) -> void: value.run.state.event_history.back().event_id = "OTHER")
	_reject(saved, "Find result wrong event seed", func(value: Dictionary) -> void: value.run.state.event_history.back().event_seed += 1)
	_reject(saved, "Find result grants currency", func(value: Dictionary) -> void: value.run.state.event_history.back().currency_after += 1)
	_reject(saved, "Find result heals a current member", func(value: Dictionary) -> void: value.run.state.event_history.back().member_changes[0].hp_after += 1)
	_reject(saved, "Find result duplicate permanent recovery", func(value: Dictionary) -> void: value.run.state.event_history.append(value.run.state.event_history.back().duplicate(true)))
	_reject(saved, "Find action unknown top-level field", func(value: Dictionary) -> void: value.run.state.event_history.back()["future"] = true)
	_reject(saved, "Find action wrongly typed resource counter", func(value: Dictionary) -> void: value.run.state.event_history.back().food_before = float(value.run.state.event_history.back().food_before))
	_reject(saved, "Find result model missing recovery", func(value: Dictionary) -> void: value.models.event_model.last_change.erase("missing_recovery"))
	_reject(saved, "Find result model reopened as unresolved", func(value: Dictionary) -> void: value.models.event_model.resolved = false)


func _reject(original: Dictionary, label: String, mutate: Callable) -> void:
	var changed: Dictionary = original.duplicate(true)
	mutate.call(changed)
	var error: String = Validator.validate(changed)
	check(not error.is_empty(), "Strict save rejects " + label)
	ui_observations.rejected_saves.append({"case": label, "rejection": error})
	check(Validator.validate(original).is_empty(), "Rejecting a tampered copy preserves the valid original: " + label)


func _choice(ui: Control, id: String) -> Button:
	for button: Button in ui.choice_buttons:
		if button.get_meta("choice_id", "") == id: return button
	return null


func _ensure_choice(ui: Control, button: Button) -> void:
	check(is_instance_valid(button), "Expected real choice exists before scroll")
	if not is_instance_valid(button): return
	ui.scroll.ensure_control_visible(button)
	await _settle()
	check(ui.scroll.get_global_rect().encloses(button.get_global_rect()), "Scrolled choice is wholly inside its real clipping area")


func _capture_ui(label: String, buttons: Array, scroll_details_to_end: bool = false) -> void:
	for dimensions: Vector2i in [Vector2i(1152, 648), Vector2i(1280, 800)]:
		root.size = dimensions
		await _settle()
		if scroll_details_to_end:
			var bar: VScrollBar = screen.kennel_ui.details.get_v_scroll_bar()
			bar.value = bar.max_value
			await _settle()
		for button: Button in buttons:
			if is_instance_valid(button) and button.get_parent() != null:
				var ui: Control = screen.event_ui if screen.event_ui.is_ancestor_of(button) else screen.node_ui
				if ui.scroll.is_ancestor_of(button): await _ensure_choice(ui, button)
			var bounds: Rect2 = button.get_global_rect()
			check(button.is_visible_in_tree() and root.get_visible_rect().encloses(bounds), "UI button fits viewport without clipping: %s / %s" % [label, dimensions])
			ui_observations.geometry.append({"screen": label, "window": str(dimensions), "text": button.text, "button": str(bounds), "disabled": button.disabled})
		if DisplayServer.get_name() != "headless":
			RenderingServer.force_draw()
			var captured: Image = root.get_texture().get_image()
			var path: String = report_path.get_base_dir().path_join("%s-%dx%d.png" % [label, dimensions.x, dimensions.y])
			check(captured.get_size() == dimensions and captured.save_png(path) == OK, "Actual native UI screenshot saves at its requested dimensions")
			ui_observations.screenshots.append(path)


func _click(button: Button, label: String) -> void:
	check(is_instance_valid(button) and button.is_visible_in_tree() and not button.disabled and root.get_visible_rect().encloses(button.get_global_rect()), "Real native UI input reaches enabled visible button: " + label)
	if not is_instance_valid(button) or button.disabled: return
	var point: Vector2 = button.get_global_rect().get_center()
	await _hover(point)
	var hovered: Control = root.gui_get_hovered_control()
	check(hovered == button or button.is_ancestor_of(hovered), "Actual mouse target is unobstructed: " + label)
	for pressed: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = point
		event.global_position = point
		event.pressed = pressed
		root.push_input(event, true)
	await _settle()


func _hover(point: Vector2) -> void:
	if DisplayServer.get_name() != "headless": Input.warp_mouse(point)
	var event := InputEventMouseMotion.new()
	event.position = point
	event.global_position = point
	root.push_input(event, true)
	await process_frame
	root.push_input(event, true)


func _key(code: Key) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.pressed = pressed
		root.push_input(event, true)
	await _settle()


func _wheel(point: Vector2, count: int) -> void:
	await _hover(point)
	for index: int in count:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_WHEEL_DOWN
		event.position = point
		event.global_position = point
		event.pressed = true
		root.push_input(event, true)
		await process_frame
	await _settle()
