extends "res://run/campaign_run_controller.gd"

const RunStore = preload("res://run/run_save_service.gd")
const SaveSnapshot = preload("res://run/campaign_save_snapshot.gd")
const SaveFields = preload("res://run/run_save_fields.gd")
const BattleSnapshot = preload("res://run/battle_save_snapshot.gd")
const BattleRestore = preload("res://run/battle_restore_adapter.gd")
const RestoreView = preload("res://run/campaign_restore_view.gd")
const Opportunities = preload("res://run/recruitment_opportunity_model.gd")
@export var run_save_path: String = RunStore.DEFAULT_PATH
@export var autosave_enabled: bool = true
var run_store: RunStore
var save_button: Button
var continue_button: Button
var save_status: Label
var save_menu: ConfirmationDialog
var overwrite_dialog: ConfirmationDialog
var delete_dialog: ConfirmationDialog
var recover_dialog: ConfirmationDialog
var save_error: String = ""
var _last_saved: Dictionary = {}
var _autosave_elapsed: float = 0.0
var _exit_pending: bool = false
var _restoring: bool = false
var _replace_confirmed: bool = false
var _stopped_saving: bool = false
var _startup_record: Dictionary = {}
var _previous_auto_quit: bool = true
var _summary_pending: bool = false
var _manual_save_pending: bool = false
var _recruit_sync_pending: bool = false
var _individual_sync_pending: bool = false
var _last_individual_facts: Dictionary = {}


func _ready() -> void:
	super._ready()
	run_store = RunStore.new(run_save_path, uses_integration_adventure())
	_previous_auto_quit = get_tree().auto_accept_quit
	get_tree().auto_accept_quit = false
	_build_save_controls()
	refresh_continue()


func _build_save_controls() -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	setup_ui.error_label.get_parent().add_child(row)
	continue_button = Button.new()
	continue_button.text = "继续冒险"
	continue_button.custom_minimum_size = Vector2(140, 44)
	row.add_child(continue_button)
	continue_button.pressed.connect(continue_saved_run)
	var delete_button := Button.new()
	delete_button.text = "删除活动存档"
	delete_button.custom_minimum_size.y = 44
	row.add_child(delete_button)
	delete_button.pressed.connect(func() -> void: delete_dialog.popup_centered(Vector2i(440, 180)))
	save_status = Label.new()
	save_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	save_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(save_status)
	save_button = Button.new()
	save_button.text = "存档"
	add_child(save_button)
	save_button.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	save_button.offset_left = -612
	save_button.offset_right = -528
	save_button.offset_top = 4
	save_button.offset_bottom = 48
	save_button.hide()
	save_button.pressed.connect(open_save_menu)
	save_menu = _dialog("冒险存档", "保存", "返回冒险")
	save_menu.add_button("保存并退出", false, "exit")
	save_menu.confirmed.connect(func() -> void:
		if _summary_pending: _show_summary()
		else: save_checkpoint(true))
	save_menu.canceled.connect(func() -> void: _exit_pending = false)
	save_menu.custom_action.connect(func(action: StringName) -> void:
		if action == &"exit": request_save_exit())
	overwrite_dialog = _dialog("开始新冒险", "覆盖并开始", "保留存档")
	overwrite_dialog.dialog_text = "已有未结束的冒险。开始新冒险将替换继续入口，是否继续？"
	overwrite_dialog.confirmed.connect(func() -> void:
		_replace_confirmed = true
		start_run(int(setup_ui.seed_input.value), setup_ui.get_members()))
	delete_dialog = _dialog("删除活动存档", "确认删除", "保留存档")
	delete_dialog.dialog_text = "删除当前继续入口？永久研究、犬舍和构筑不会受影响。"
	delete_dialog.confirmed.connect(delete_saved_run)
	recover_dialog = _dialog("恢复上一份存档", "确认恢复", "保留现场")
	recover_dialog.dialog_text = "最新存档损坏。恢复上一份有效记录会丢失之后的进度，损坏文件将保留。"
	recover_dialog.confirmed.connect(func() -> void: continue_saved_run(true))


func _dialog(title_text: String, confirm: String, cancel: String) -> ConfirmationDialog:
	var dialog := ConfirmationDialog.new()
	dialog.title = title_text
	dialog.ok_button_text = confirm
	dialog.cancel_button_text = cancel
	add_child(dialog)
	return dialog


func refresh_continue() -> void:
	_startup_record = run_store.inspect_status()
	save_error = run_store.error_message
	continue_button.disabled = _startup_record.get("status") != "ACTIVE"
	continue_button.text = "继续冒险"
	if _startup_record.is_empty() and not run_store.read_only:
		var recoverable := run_store.inspect_status(true)
		if recoverable.get("status") == "ACTIVE" and recoverable.has("recovered_from"):
			continue_button.disabled = false
			continue_button.text = "恢复上一份存档"
	save_status.text = save_error if not save_error.is_empty() else ("有未完成的冒险" if _startup_record.get("status") == "ACTIVE" else "暂无活动冒险")


func prepare_run(seed_value: int, members: Array) -> bool:
	var previous := run_store.inspect_status()
	if previous.is_empty(): setup_ui.error_label.text = run_store.error_message; return false
	if uses_individual_system() and previous.get("status") == "ACTIVE":
		setup_ui.error_label.text = "已有活动冒险。请先继续冒险并合法撤退或放弃，永久小狗才能返回犬舍。"
		return false
	if uses_individual_system() and not ownership.ensure_departure_roster():
		setup_ui.error_label.text = ownership.error_message
		return false
	if previous.get("status") == "ACTIVE" and not _replace_confirmed:
		overwrite_dialog.popup_centered(Vector2i(460, 180))
		return false
	if not super.prepare_run(seed_value, members): _replace_confirmed = false; return false
	run_state.survival_rules_version = 3
	if uses_individual_system(): run_state.individual_run_token = meta_run_token
	_recruit_sync_pending = false
	preload("res://run/recruitment_opportunity_model.gd").decorate(run_state, meta_run_token)
	_last_saved.clear()
	_last_individual_facts.clear()
	return true


func continue_chapter() -> bool:
	if not _individual_action_ready() or not super.continue_chapter(): return false
	Opportunities.decorate(run_state, meta_run_token)
	_show_route_selection()
	return true


func enter_secret_chapter() -> bool:
	if not _individual_action_ready() or not super.enter_secret_chapter(): return false
	Opportunities.decorate(run_state, meta_run_token)
	_show_route_selection()
	return true


func _begin_opportunity() -> bool:
	var source := Opportunities.current(run_state)
	if source.is_empty() or not source.eligibility or source.completed: return false
	source.started = true
	run_state.active_recruitment_source = source.source_id
	if not run_state.transition_to(State.RunPhase.RECRUITMENT): run_state.active_recruitment_source = ""; return false
	if not recruitment_model.begin_node(): return false
	event_ui.hide(); shop_ui.hide(); node_ui.hide(); result_label.hide()
	_show_recruitment()
	return true


func choose_event(id: String) -> bool:
	if not _individual_action_ready() or not super.choose_event(id): return false
	return _begin_opportunity() if id == "INVITE_COMPANION" else true


func choose_shop_product(id: String) -> bool:
	if not _individual_action_ready(): return false
	if id == "HIRE_COMPANION":
		if shop_model == null or not shop_model._eligible() or not shop_model.pending.is_empty(): return false
		return _begin_opportunity()
	return super.choose_shop_product(id)


func finish_utility_node(details: Dictionary = {}) -> bool:
	if not _individual_action_ready(): return false
	if _recruit_sync_pending and not save_checkpoint(): return false
	if run_state != null and not run_state.active_recruitment_source.is_empty():
		if recruitment_model == null or not recruitment_model.resolved: return false
		var source: Dictionary = recruitment_model.opportunity()
		if source.is_empty(): return false
		if source.source_type in ["EVENT", "SHOP"]:
			if not run_state.transition_to(State.RunPhase.REST_NODE): return false
			run_state.active_recruitment_source = ""
			recruitment_ui.hide()
			if source.source_type == "SHOP": _show_shop(); return true
		else:
			var done := super.finish_utility_node(details)
			if done: run_state.active_recruitment_source = ""
			return done
	return super.finish_utility_node(details)


func _sync_kennel_recruitments() -> bool:
	if run_store == null: return super._sync_kennel_recruitments()
	_recruit_sync_pending = true
	if save_checkpoint(): return true
	_recruitment_sync_feedback()
	return false


func _flush_recruitment_sync() -> bool:
	if not _recruit_sync_pending: return true
	if not super._sync_kennel_recruitments():
		save_error = kennel_sync_error
		_recruitment_sync_feedback()
		return false
	_recruit_sync_pending = false
	if recruitment_model != null and recruitment_model.resolved:
		if recruitment_ui.change_label.text.begins_with("同行进度尚未完整保存"):
			recruitment_ui.show_recruit_change(recruitment_model.last_change)
		recruitment_ui.next_button.disabled = false
	return true


func _recruitment_sync_feedback() -> void:
	recruitment_ui.next_button.disabled = true
	recruitment_ui.change_label.text = "同行进度尚未完整保存；请点击存档重试。\n" + save_error
	recruitment_ui.change_label.show()


func _recruitment_restore_error(candidate: Dictionary) -> String:
	var accepted: Dictionary = {}
	for row: Dictionary in candidate.run.state.recruitment_history:
		if row.get("type") in ["RECRUIT", "REPLACE"]: accepted[row.node_id] = row.run_member_id
	var processed: Dictionary = meta.store.state.data.kennel_data.processed_recruitments.get(candidate.campaign_id, {})
	for node: String in processed:
		if accepted.get(node) != processed[node]: return "该存档早于已经归档的同行记录，不能恢复；请使用最新有效存档。"
	return ""


func _handle_special_battle_result() -> bool:
	if not run_state.is_rescue_node(run_state.route_graph.get_node(run_state.current_node_id)): return false
	var source := Opportunities.current(run_state)
	var rescue: Dictionary = last_battle_result.get("rescue_result", {})
	source.rescue_result = rescue.duplicate(true)
	if last_battle_result.result_type == "DEFEAT":
		source.completed = true
		source.recruitment_result = {"type": "RESCUE_FAILED"}
		run_state.transition_to(State.RunPhase.RUN_DEFEAT)
		_show_summary()
		return true
	if rescue.get("source_id") != source.source_id or not rescue.get("completed", false) or not rescue.get("succeeded", false):
		validation_error = "救援目标缺少守卫清除凭证。"
		run_state.transition_to(State.RunPhase.ABANDONED)
		_show_summary()
		return true
	source.eligibility = true
	if not _begin_opportunity(): validation_error = "救援完成后的同行确认无法打开。"
	return true


func checkpoint_error() -> String:
	if _stopped_saving or _restoring or run_state == null or run_state.campaign == null or meta_run_token.is_empty(): return "当前没有可保存的冒险。"
	if run_state.run_phase in [State.RunPhase.SETUP, State.RunPhase.READY, State.RunPhase.ENTERING_BATTLE, State.RunPhase.BATTLE_RESULT, State.RunPhase.ADVANCING, State.CampaignPhase.CHAPTER_TRANSITION]: return "正在切换场景，请稍候。"
	if is_instance_valid(battle): return BattleSnapshot.safe_error(battle)
	for view: Control in [route_ui, reward_ui, node_ui, recruitment_ui, ration_ui, event_ui, shop_ui]:
		if view.active_tween_count() > 0: return "演出尚未完成，请稍候。"
	return ""


func save_checkpoint(manual: bool = false) -> bool:
	save_error = checkpoint_error()
	if not save_error.is_empty():
		if manual:
			_manual_save_pending = true
			_show_save_feedback("保存请求已排队：" + save_error)
		return false
	var candidate := _capture_checkpoint()
	if candidate == _last_saved:
		if _individual_sync_pending or _last_individual_facts.is_empty():
			if not _flush_individual_sync(candidate): return false
		_manual_save_pending = false
		if not _flush_recruitment_sync(): return false
		if manual: _show_save_feedback("当前进度已保存。")
		return true
	if not run_store.save_snapshot(candidate, _replace_confirmed):
		save_error = run_store.error_message
		_set_individual_commit_blocked(true)
		_show_save_feedback(save_error)
		return false
	# Captured/decoded values are private; the Store copies its input before committing.
	_last_saved = candidate
	if not _flush_individual_sync(candidate): return false
	_manual_save_pending = false
	_replace_confirmed = false
	if not _flush_recruitment_sync(): return false
	save_button.text = "存档"
	save_button.tooltip_text = "已保存；继续入口将在下次启动时恢复此进度。"
	if manual: _show_save_feedback("冒险已保存。")
	return true


func _capture_checkpoint() -> Dictionary:
	return SaveSnapshot.capture_controller(self, BattleSnapshot.capture(battle) if is_instance_valid(battle) else {})


func _restore_checkpoint_battle(candidate: Dictionary) -> Node:
	return BattleRestore.prepare_unchecked(candidate.battle, run_state.damage_profile)


func _show_save_feedback(message: String) -> void:
	save_status.text = message
	save_button.tooltip_text = message
	save_button.text = "重试存档" if not save_error.is_empty() else "已保存"
	if save_menu.visible: save_menu.dialog_text = message


func open_save_menu() -> void:
	save_menu.dialog_text = "保存当前冒险，或保存后退出游戏。" if checkpoint_error().is_empty() else checkpoint_error()
	save_menu.popup_centered(Vector2i(460, 180))


func request_save_exit() -> void:
	_exit_pending = true
	save_menu.hide()
	if save_checkpoint(true): _leave_campaign()
	else: save_menu.dialog_text = "正在等待当前动作和演出完成后保存。\n" + save_error; save_menu.popup_centered(Vector2i(460, 180))


func _leave_campaign() -> void:
	get_tree().quit()


func delete_saved_run() -> bool:
	var record := run_store.inspect_status()
	if record.is_empty():
		var deleted := run_store.delete_corrupt(true)
		refresh_continue()
		return deleted
	if record.get("status") != "ACTIVE": refresh_continue(); return false
	if uses_individual_system():
		save_status.text = "永久个体参加中的冒险不能直接删除。请继续后合法撤退或放弃。"
		return false
	var success := run_store.delete_active(record.campaign_id, true)
	refresh_continue()
	return success


func continue_saved_run(confirmed_recovery: bool = false) -> bool:
	if not setup_ui.visible or is_instance_valid(battle): return false
	var record := run_store.inspect(confirmed_recovery)
	if record.is_empty():
		if not run_store.read_only: recover_dialog.popup_centered(Vector2i(460, 180))
		save_status.text = run_store.error_message
		return false
	if record.get("status") != "ACTIVE": return false
	if not meta.open(): save_status.text = meta.error_message; return false
	var candidate: Dictionary = record.snapshot
	if uses_individual_system():
		var individual_error: String = ownership.individual_restore_error(record.campaign_id, candidate.run, candidate.battle)
		if not individual_error.is_empty(): save_status.text = individual_error; return false
		if not _flush_individual_sync(candidate): return false
	var recruitment_error := _recruitment_restore_error(candidate)
	if not recruitment_error.is_empty(): save_status.text = recruitment_error; return false
	# Meta's immutable reward identity takes precedence over an older active checkpoint.
	if candidate.run.state.run_outcome == "IN_PROGRESS" and not meta.reward(record.campaign_id).is_empty():
		save_status.text = "该冒险已结算，不能恢复旧进度；永久奖励仍可领取。"
		run_store.close_campaign(record.campaign_id)
		return false
	if confirmed_recovery and not run_store.save_snapshot(candidate, false, true): save_status.text = run_store.error_message; return false
	_restoring = true
	generation += 1
	run_state = SaveSnapshot.restore_run_unchecked(candidate.run)
	SaveFields.apply(self, candidate.controller)
	skill_access_snapshot = run_state.skill_pool_snapshot()
	content_access_snapshot = run_state.content_snapshot()
	reward_model = RewardModel.new(run_state, reward_candidate_pool)
	card_reward_model = CardRewardModel.new(run_state)
	trait_reward_model = TraitRewardModel.new(run_state)
	recruitment_model = RecruitmentModel.new(run_state)
	rest_model = RestModel.new(run_state)
	event_model = EventModel.new(run_state)
	shop_model = ShopModel.new(run_state)
	ration_model = RationModel.new(run_state)
	for name: String in SaveFields.MODELS: SaveFields.apply(get(name), candidate.models[name])
	_recruit_sync_pending = not run_state.recruit_offer_history.is_empty()
	_flush_recruitment_sync()
	run_diagnostics = Diagnostics.new()
	run_diagnostics.data = run_state.run_diagnostics.duplicate(true)
	validation_error = ""
	if not candidate.battle.is_empty():
		battle = _restore_checkpoint_battle(candidate)
		battle.animation_settings = animation_settings
		battle.member_fled.connect(_on_member_fled)
		battle.battle_finished.connect(_on_battle_finished.bind(battle, generation))
		battle_viewport.add_child(battle)
	# Captured/decoded values are private; the Store copies its input before committing.
	_last_saved = candidate
	_pull_individual_knowledge()
	_restoring = false
	RestoreView.present(self)
	if _recruit_sync_pending: _recruitment_sync_feedback()
	return true


func _show_summary() -> void:
	# Journal the terminal state before either permanent ledger is touched.
	_refresh_run_diagnostics()
	var record: Dictionary = run_store.inspect_status() if run_store != null else {}
	var closed: bool = record.get("status") == "CLOSED" and record.get("campaign_id") == meta_run_token
	if run_store != null and not _restoring and not closed and not save_checkpoint():
		_summary_pending = true
		result_label.text = "结算检查点保存失败，点击存档重试。\n" + save_error
		result_label.show()
		return
	super._show_summary()
	_summary_pending = meta.reward(meta_run_token).is_empty() or not kennel_sync_error.is_empty()
	if run_store != null and not _summary_pending and uses_individual_system() and not meta.store.preserve_current_recovery_backup():
		_summary_pending = true
		save_error = meta.store.error_message
		_show_save_feedback(save_error)
	if run_store != null and not _summary_pending:
		_summary_pending = not run_store.close_campaign(meta_run_token)
		if _summary_pending: save_error = run_store.error_message; _show_save_feedback(save_error)


func _return_to_setup(seed_value: int) -> bool:
	if _summary_pending: _show_summary()
	if _summary_pending: return false
	if not super._return_to_setup(seed_value): return false
	_last_saved.clear()
	_last_individual_facts.clear()
	refresh_continue()
	return true


func _process(delta: float) -> void:
	super._process(delta)
	if run_store == null or _stopped_saving: return
	save_button.visible = not setup_ui.visible and (not _is_finished() or _summary_pending)
	_autosave_elapsed += delta
	if _autosave_elapsed < 0.5: return
	_autosave_elapsed = 0.0
	if (autosave_enabled or _exit_pending or _manual_save_pending or _recruit_sync_pending or _individual_sync_pending) and not _is_finished() and checkpoint_error().is_empty():
		if save_checkpoint(_manual_save_pending) and _exit_pending: _leave_campaign()


func _notification(what: int) -> void:
	if what != NOTIFICATION_WM_CLOSE_REQUEST or run_store == null: return
	if setup_ui.visible or (_is_finished() and not _summary_pending): _leave_campaign()
	else: request_save_exit()


func shutdown() -> void:
	_stopped_saving = true
	super.shutdown()


func _exit_tree() -> void:
	get_tree().auto_accept_quit = _previous_auto_quit
	super._exit_tree()


func uses_individual_system() -> bool:
	return OS.get_environment("DOGDUNGEON_LEGACY_CHARACTER_FIXTURE") != "1"


func _flush_individual_sync(snapshot: Dictionary) -> bool:
	if not uses_individual_system() or snapshot.get("campaign_id", "").is_empty(): return true
	var facts := _individual_facts(snapshot)
	if not _individual_sync_pending and facts == _last_individual_facts: return true
	_individual_sync_pending = true
	var token: String = snapshot.campaign_id
	if not ownership.individual_checkpoint(token, snapshot.run, snapshot.get("battle", {})):
		save_error = ownership.error_message
		_set_individual_commit_blocked(true)
		_show_save_feedback("永久小狗进度尚未保存；请点击存档重试。" + save_error)
		return false
	if snapshot.run.state.run_outcome != "IN_PROGRESS" and not ownership.individual_finish(token, snapshot.run):
		save_error = ownership.error_message
		_set_individual_commit_blocked(true)
		_show_save_feedback("小狗归档尚未保存；请点击存档重试。" + save_error)
		return false
	_individual_sync_pending = false
	_set_individual_commit_blocked(false)
	_pull_individual_knowledge()
	_last_individual_facts = facts
	return true


func _individual_facts(snapshot: Dictionary) -> Dictionary:
	var run: Dictionary = snapshot.run
	var facts: Dictionary = {"campaign_id": snapshot.campaign_id, "outcome": run.state.run_outcome,
		"members": [], "battle_deaths": [], "battles": [], "observations": [], "recoveries": []}
	for member: Dictionary in run.members:
		facts.members.append({"member": member.run_member_id, "dog": member.persistent_dog_id,
			"alive": member.is_alive, "departure": member.departure_reason})
	for unit: Dictionary in snapshot.get("battle", {}).get("units", []):
		if unit.get("kind") == "PLAYER" and unit.get("state", {}).get("hp", 1) == 0: facts.battle_deaths.append(unit.id)
	for completed: Dictionary in run.state.completed_battles:
		var participants: Array = []
		for member: Dictionary in completed.get("party_states", []): participants.append(member.get("run_member_id", ""))
		facts.battles.append({"node": completed.get("node_id", ""), "result": completed.get("result_type", ""),
			"encounter": completed.get("encounter_id", ""), "error": completed.get("configuration_error", ""), "participants": participants})
	for action: Dictionary in run.state.rest_history:
		if action.get("type") == "REST" and action.get("option_id") == "OBSERVE_COMPANION": facts.observations.append(action.duplicate(true))
	for action: Dictionary in run.state.event_history:
		if not action.get("missing_recovery", {}).is_empty(): facts.recoveries.append(action.duplicate(true))
	return facts


func _pull_individual_knowledge() -> void:
	if run_state == null or not run_state.uses_individuals(): return
	var dogs: Dictionary = ownership.state_data().get("persistent_dogs", {})
	for member: RefCounted in run_state.party_members:
		var dog: Dictionary = dogs.get(member.persistent_dog_id, {})
		if dog.is_empty(): continue
		for key: String in ["reveal_mask", "reveal_progress", "observation_receipts"]: member.persistent_dog_snapshot[key] = dog[key].duplicate() if dog[key] is Array else dog[key]
		if is_instance_valid(battle):
			for unit: Node in battle.player_units:
				if String(unit.name) == member.run_member_id: unit.set_meta("persistent_dog_snapshot", member.persistent_dog_snapshot.duplicate(true))


func _individual_action_ready() -> bool:
	if not uses_individual_system() or run_state == null: return true
	if not checkpoint_error().is_empty(): return not _individual_sync_pending
	return save_checkpoint()


func select_route_node(node_id: String) -> bool:
	return super.select_route_node(node_id) if _individual_action_ready() else false


func advance_room() -> bool:
	return super.advance_room() if _individual_action_ready() else false


func confirm_rations() -> bool:
	return super.confirm_rations() if _individual_action_ready() else false


func confirm_shop_purchase() -> bool:
	return super.confirm_shop_purchase() if _individual_action_ready() else false


func confirm_recruitment() -> bool:
	if not _individual_action_ready() or not super.confirm_recruitment(): return false
	return save_checkpoint() if uses_individual_system() else true


func choose_rest_option(id: String) -> bool:
	if not _individual_action_ready() or not super.choose_rest_option(id): return false
	return save_checkpoint() if uses_individual_system() else true


func enter_battle() -> bool:
	if _individual_sync_pending: return false
	if not super.enter_battle(): return false
	if run_state.is_rescue_node(run_state.route_graph.get_node(run_state.current_node_id)):
		var template: Resource = preload("res://characters/normal_character_catalog.gd").get_character(battle.rescue_context.template_id)
		run_header.text = "第%d章 · 救援目标：击败全部守卫\n被困：%s（尚未入队）· 食物%d" % [run_state.campaign.current_chapter, template.display_name, run_state.supply.food]
	return true


func _set_individual_commit_blocked(blocked: bool) -> void:
	if not uses_individual_system(): return
	_individual_sync_pending = blocked
	if is_instance_valid(battle):
		battle.set_meta("individual_commit_blocked", blocked)
		battle._update_ui()
