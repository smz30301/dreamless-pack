extends Control

const State = preload("res://run/run_state.gd")
const Member = preload("res://run/run_party_member_state.gd")
const SetupUI = preload("res://run/run_setup_ui.gd")
const SetupData = preload("res://run/battle_setup_data.gd")
const Adapter = preload("res://run/run_battle_adapter.gd")
const Battle = preload("res://scripts/battle_test.gd")
const Result = preload("res://run/battle_result_data.gd")
const Persistence = preload("res://run/run_persistence.gd")
const RewardModel = preload("res://run/run_reward_model.gd")
const RewardUI = preload("res://run/run_reward_ui.gd")
const Skills = preload("res://skills/skill_catalog.gd")
const ResultUI = preload("res://run/run_result_ui.gd")
const Diagnostics = preload("res://run/run_diagnostics.gd")
const CardRewardModel = preload("res://run/run_card_reward_model.gd")
const NodeUI = preload("res://run/run_node_ui.gd")
const TraitRewardModel = preload("res://run/run_trait_reward_model.gd")
const RestModel = preload("res://run/run_rest_model.gd")
const RouteUI = preload("res://run/run_route_ui.gd")
const OfferMode = preload("res://run/reward_offer_mode.gd")
const AnimationSettings = preload("res://presentation/animation_settings.gd")
const RouteProfile = preload("res://run/run_route_profile.gd")
const RecruitmentModel = preload("res://run/run_recruitment_model.gd")
const RecruitmentUI = preload("res://run/run_recruitment_ui.gd")
const SquadOverview = preload("res://run/run_squad_overview.gd")
const DungeonMapView = preload("res://run/dungeon_map_view.gd")
const RouteNode = preload("res://run/run_route_node_data.gd")
const RationModel = preload("res://run/run_ration_model.gd")
const RationUI = preload("res://run/run_ration_ui.gd")
const EventModel = preload("res://run/run_event_model.gd")
const EventUI = preload("res://run/run_event_ui.gd")
const ShopModel = preload("res://run/run_shop_model.gd")
const ShopUI = preload("res://run/run_shop_ui.gd")

@export var debug_tools_enabled: bool = false

var run_state: State
var setup_ui: SetupUI
var validation_error: String = ""
var battle: Battle
var battle_viewport: SubViewport
var battle_container: Control
var battle_render_container: SubViewportContainer
var _battle_render_sync_pending: bool = false
var run_header: Label
var battle_frame: VBoxContainer
var result_label: Label
var last_battle_result: Dictionary = {}
var generation: int = 0
var reward_candidate_pool: Array = Skills.SKILLS.values()
var skill_access_snapshot: Variant = null
var content_access_snapshot: Dictionary = {}
const SkillCharacter = preload("res://characters/character_data.gd")
var reward_model: RewardModel
var reward_ui: RewardUI
var result_ui: ResultUI
var abandon_button: Button
var abandon_confirmation: ConfirmationDialog
var retreat_button: Button
var retreat_confirmation: ConfirmationDialog
var _retreat_pending: bool = false
var starting_party: Array[Dictionary] = []
var abandoned_battle_snapshot: Dictionary = {}
var _abandon_pending: bool = false
var _previous_embed_subwindows: bool = false
var run_diagnostics: Diagnostics
var started_entries: Array[Dictionary] = []
var debug_clear_button: Button
var card_reward_model: CardRewardModel
var node_ui: NodeUI
var trait_reward_model: TraitRewardModel
var rest_model: RestModel
var route_ui: RouteUI
var animation_settings := AnimationSettings.new()
var reward_background: TextureRect
var _reward_offer_mode: OfferMode.Mode = OfferMode.Mode.RANDOM_THREE
var _route_profile: int = RouteProfile.ROUTE_PROFILE_DUNGEON_V3
var recruitment_model: RecruitmentModel
var recruitment_ui: RecruitmentUI
var squad_overview: SquadOverview
var squad_button: Button
var ration_model: RationModel
var ration_ui: RationUI
var _pending_route_selection: Dictionary = {}
var event_model: EventModel
var event_ui: EventUI
var shop_model: ShopModel
var shop_ui: ShopUI
var reward_offer_mode: OfferMode.Mode:
	get:
		return _reward_offer_mode


func _ready() -> void:
	_previous_embed_subwindows = get_viewport().gui_embed_subwindows
	get_viewport().gui_embed_subwindows = true
	setup_ui = SetupUI.new()
	add_child(setup_ui)
	setup_ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	setup_ui.start_requested.connect(start_run)
	theme = setup_ui.theme
	battle_frame = VBoxContainer.new()
	add_child(battle_frame)
	battle_frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	run_header = Label.new()
	run_header.custom_minimum_size.y = 52
	battle_frame.add_child(run_header)
	debug_clear_button = Button.new()
	debug_clear_button.text = "调试：一键清场"
	debug_clear_button.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	debug_clear_button.offset_left = -348
	debug_clear_button.offset_right = -184
	debug_clear_button.offset_top = 4
	debug_clear_button.offset_bottom = 48
	add_child(debug_clear_button)
	debug_clear_button.pressed.connect(func() -> void:
		if not _abandon_pending and is_instance_valid(battle): battle.debug_clear_battle())
	debug_clear_button.hide()
	battle_container = Control.new()
	battle_container.mouse_filter = Control.MOUSE_FILTER_PASS
	battle_container.size_flags_vertical = Control.SIZE_EXPAND_FILL
	battle_frame.add_child(battle_container)
	battle_render_container = SubViewportContainer.new()
	battle_render_container.stretch = true
	battle_container.add_child(battle_render_container)
	battle_viewport = SubViewport.new()
	battle_viewport.size = Vector2i(1280, 768)
	battle_viewport.handle_input_locally = true
	battle_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	battle_render_container.add_child(battle_viewport)
	battle_container.resized.connect(_queue_battle_render_sync)
	get_viewport().size_changed.connect(_queue_battle_render_sync)
	_queue_battle_render_sync()
	battle_frame.hide()
	result_label = Label.new()
	result_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	result_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	result_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	result_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(result_label)
	result_label.hide()
	reward_background = TextureRect.new()
	reward_background.name = "RewardEnvironmentSnapshot"
	reward_background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	reward_background.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	reward_background.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	reward_background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(reward_background)
	reward_background.hide()
	reward_ui = RewardUI.new()
	add_child(reward_ui)
	reward_ui.configure_presentation(animation_settings)
	reward_ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	reward_ui.member_selected.connect(select_reward_member)
	reward_ui.skill_selected.connect(choose_reward_skill)
	reward_ui.replacement_confirmed.connect(confirm_reward_replacement)
	reward_ui.replacement_cancelled.connect(cancel_reward_replacement)
	reward_ui.skip_requested.connect(skip_reward)
	reward_ui.next_requested.connect(advance_room)
	reward_ui.hide()
	result_ui = ResultUI.new()
	add_child(result_ui)
	result_ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	result_ui.restart_same_seed_requested.connect(restart_same_seed)
	result_ui.new_run_requested.connect(new_run)
	result_ui.hide()
	route_ui = DungeonMapView.new()
	route_ui.name = "RunRouteUI"
	add_child(route_ui)
	route_ui.configure_presentation(animation_settings)
	route_ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	route_ui.node_selected.connect(select_route_node)
	route_ui.hide()
	node_ui = NodeUI.new()
	node_ui.name = "RunNodeUI"
	add_child(node_ui)
	node_ui.configure_presentation(animation_settings)
	node_ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	node_ui.choice_selected.connect(_on_node_choice_selected)
	node_ui.member_selected.connect(_on_node_member_selected)
	node_ui.skip_requested.connect(_on_node_skip_requested)
	node_ui.confirm_requested.connect(confirm_trait_replacement)
	node_ui.cancel_requested.connect(cancel_trait_replacement)
	node_ui.next_requested.connect(finish_utility_node)
	node_ui.hide()
	recruitment_ui = RecruitmentUI.new()
	recruitment_ui.name = "RunRecruitmentUI"
	add_child(recruitment_ui)
	recruitment_ui.configure_presentation(animation_settings)
	recruitment_ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	recruitment_ui.choice_selected.connect(select_recruit_candidate)
	recruitment_ui.member_selected.connect(select_dismissed_member)
	recruitment_ui.reselect_member_requested.connect(reselect_dismissed_member)
	recruitment_ui.confirm_requested.connect(confirm_recruitment)
	recruitment_ui.cancel_requested.connect(cancel_recruitment)
	recruitment_ui.skip_requested.connect(skip_recruitment)
	recruitment_ui.next_requested.connect(finish_utility_node)
	recruitment_ui.hide()
	ration_ui = RationUI.new()
	ration_ui.name = "RunRationUI"
	add_child(ration_ui)
	ration_ui.configure_presentation(animation_settings)
	ration_ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ration_ui.member_selected.connect(select_ration_member)
	ration_ui.confirm_requested.connect(confirm_rations)
	ration_ui.cancel_requested.connect(cancel_rations)
	ration_ui.hide()
	event_ui = EventUI.new()
	event_ui.name = "RunEventUI"
	add_child(event_ui)
	event_ui.configure_presentation(animation_settings)
	event_ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	event_ui.choice_selected.connect(choose_event)
	event_ui.member_selected.connect(select_event_member)
	event_ui.skip_requested.connect(skip_event)
	event_ui.next_requested.connect(finish_utility_node)
	event_ui.hide()
	shop_ui = ShopUI.new()
	shop_ui.name = "RunShopUI"
	add_child(shop_ui)
	shop_ui.configure_presentation(animation_settings)
	shop_ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shop_ui.choice_selected.connect(choose_shop_product)
	shop_ui.member_selected.connect(select_shop_member)
	shop_ui.confirm_requested.connect(confirm_shop_purchase)
	shop_ui.cancel_requested.connect(cancel_shop_purchase)
	shop_ui.next_requested.connect(_show_shop)
	shop_ui.skip_requested.connect(finish_utility_node)
	shop_ui.hide()
	squad_overview = SquadOverview.new()
	add_child(squad_overview)
	squad_button = Button.new()
	squad_button.text = "队伍概览"
	squad_button.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	squad_button.offset_left = -348
	squad_button.offset_right = -184
	squad_button.offset_top = 4
	squad_button.offset_bottom = 48
	add_child(squad_button)
	squad_button.pressed.connect(show_squad_overview)
	squad_button.hide()
	abandon_button = Button.new()
	abandon_button.text = "放弃本次 Run"
	abandon_button.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	abandon_button.offset_left = -172
	abandon_button.offset_right = -16
	abandon_button.offset_top = 4
	abandon_button.offset_bottom = 48
	add_child(abandon_button)
	abandon_button.pressed.connect(request_abandon)
	abandon_button.hide()
	abandon_confirmation = ConfirmationDialog.new()
	abandon_confirmation.title = "放弃本次 Run"
	abandon_confirmation.dialog_text = "结束当前 Run 并查看结算？本次构筑将不再继续，没有局外退出惩罚。"
	abandon_confirmation.ok_button_text = "确认放弃"
	abandon_confirmation.cancel_button_text = "继续本次 Run"
	abandon_confirmation.confirmed.connect(confirm_abandon)
	abandon_confirmation.canceled.connect(_cancel_abandon)
	add_child(abandon_confirmation)
	retreat_button = Button.new()
	retreat_button.text = "主动撤退"
	retreat_button.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	retreat_button.offset_left = -520
	retreat_button.offset_right = -360
	retreat_button.offset_top = 4
	retreat_button.offset_bottom = 48
	add_child(retreat_button)
	retreat_button.pressed.connect(request_retreat)
	retreat_button.hide()
	retreat_confirmation = ConfirmationDialog.new()
	retreat_confirmation.title = "主动撤退"
	retreat_confirmation.dialog_text = "确认结束探索并带着当前队伍撤退？结果记为 RETREATED；不会继续战斗，也不产生局外收益。"
	retreat_confirmation.ok_button_text = "确认撤退"
	retreat_confirmation.cancel_button_text = "继续探索"
	retreat_confirmation.confirmed.connect(confirm_retreat)
	retreat_confirmation.canceled.connect(cancel_retreat)
	add_child(retreat_confirmation)


func _queue_battle_render_sync() -> void:
	if _battle_render_sync_pending: return
	_battle_render_sync_pending = true
	_sync_battle_render_size.call_deferred()


func _sync_battle_render_size() -> void:
	_battle_render_sync_pending = false
	if not is_inside_tree() or not is_instance_valid(battle_container) or not is_instance_valid(battle_render_container) or not is_instance_valid(battle_viewport): return
	var logical_size := Vector2i(battle_container.size)
	if logical_size.x < 2 or logical_size.y < 2: return
	var stretch: Transform2D = get_viewport().get_stretch_transform()
	var density := Vector2(stretch.x.length(), stretch.y.length())
	var pixels := Vector2i(maxi(2, ceili(logical_size.x * density.x)), maxi(2, ceili(logical_size.y * density.y)))
	# Keep Battle coordinates logical while drawing its texture at window pixel density.
	var layout_size := _battle_layout_size(logical_size)
	if battle_viewport.size_2d_override != layout_size:
		battle_viewport.size_2d_override = layout_size
	if not battle_viewport.size_2d_override_stretch:
		battle_viewport.size_2d_override_stretch = true
	if battle_render_container.size != Vector2(pixels):
		battle_render_container.size = Vector2(pixels)
	var display_scale: Vector2 = Vector2(logical_size) / Vector2(pixels)
	if not battle_render_container.scale.is_equal_approx(display_scale):
		battle_render_container.scale = display_scale


func _battle_layout_size(display_size: Vector2i) -> Vector2i:
	return display_size


func start_run(seed_value: int, members: Array) -> bool:
	if not prepare_run(seed_value, members): return false
	return begin_route_selection()


func set_reward_offer_mode(mode: int) -> bool:
	if not OfferMode.is_valid(mode) or is_instance_valid(battle): return false
	if run_state != null and run_state.run_phase != State.RunPhase.SETUP: return false
	_reward_offer_mode = mode as OfferMode.Mode
	return true


func set_route_profile(profile: int) -> bool:
	if not RouteProfile.is_valid(profile) or is_instance_valid(battle): return false
	if run_state != null and run_state.run_phase != State.RunPhase.SETUP: return false
	_route_profile = profile
	return true


func prepare_run(seed_value: int, members: Array) -> bool:
	if run_state != null and run_state.run_phase not in [State.RunPhase.SETUP, State.RunPhase.READY]:
		return false
	if is_instance_valid(battle):
		validation_error = "当前战斗尚未结束。"
		return false
	var candidate := State.new(seed_value, "", _reward_offer_mode, _route_profile)
	if skill_access_snapshot != null and not candidate.set_skill_pool_snapshot(skill_access_snapshot):
		validation_error = "本局技能权限快照无效。"
		return false
	if not content_access_snapshot.is_empty() and not candidate.set_content_snapshot(content_access_snapshot):
		validation_error = "本局构筑或内容权限快照无效。"
		return false
	for member: Variant in members:
		if not member is Member:
			validation_error = "队伍成员数据无效。"
			return false
		if skill_access_snapshot != null and member.character_kind == SkillCharacter.CharacterKind.NORMAL:
			for id: String in member.active_skill_ids:
				if not id.is_empty() and not skill_access_snapshot.has(id):
					validation_error = "初始队伍包含尚未研究的技能。"
					return false
		candidate.party_members.append(member)
	validation_error = candidate.initialize_route_graph(uses_integration_adventure())
	if not validation_error.is_empty(): return false
	validation_error = candidate.validate_setup()
	if not validation_error.is_empty():
		return false
	if not candidate.transition_to(State.RunPhase.READY):
		return false
	run_state = candidate
	reward_model = RewardModel.new(run_state, reward_candidate_pool)
	card_reward_model = CardRewardModel.new(run_state)
	trait_reward_model = TraitRewardModel.new(run_state)
	rest_model = RestModel.new(run_state)
	recruitment_model = RecruitmentModel.new(run_state)
	ration_model = RationModel.new(run_state)
	event_model = EventModel.new(run_state)
	shop_model = ShopModel.new(run_state)
	run_diagnostics = Diagnostics.new()
	started_entries.clear()
	generation += 1
	last_battle_result.clear()
	abandoned_battle_snapshot.clear()
	starting_party.clear()
	for member: Member in run_state.party_members: starting_party.append(member.export_data())
	validation_error = ""
	_cancel_abandon()
	_refresh_run_diagnostics()
	setup_ui.error_label.text = "队伍准备就绪。"
	return true


func uses_integration_adventure() -> bool:
	return false


func _prepare_battle(setup: SetupData) -> Dictionary:
	return Adapter.prepare(setup)


func enter_battle() -> bool:
	if run_state == null or is_instance_valid(battle) or run_state.run_phase != State.RunPhase.ENTERING_BATTLE or run_state.current_encounter_id().is_empty(): return false
	var setup: SetupData = SetupData.from_state(run_state) as SetupData
	setup.debug_tools_enabled = debug_tools_enabled
	var prepared := _prepare_battle(setup)
	validation_error = prepared.error
	if not validation_error.is_empty():
		setup_ui.error_label.text = validation_error
		run_state.transition_to(State.RunPhase.ABANDONED)
		_show_summary()
		return false
	battle = prepared.battle as Battle
	battle.animation_settings = animation_settings
	reward_background.hide()
	battle.member_fled.connect(_on_member_fled)
	battle.battle_finished.connect(_on_battle_finished.bind(battle, generation))
	setup_ui.hide()
	result_label.hide()
	reward_ui.hide()
	node_ui.hide()
	recruitment_ui.hide()
	squad_overview.hide()
	route_ui.hide()
	result_ui.hide()
	abandon_button.show()
	debug_clear_button.show()
	battle_frame.show()
	run_header.text = " 第 %d / 4 场 · 分支路线 · 存活 %d / %d · 种子 %d" % [run_state.current_room_index + 1, run_state.living_members().size(), run_state.party_members.size(), run_state.run_seed]
	if run_state.route_profile == RouteProfile.ROUTE_PROFILE_DUNGEON_V3:
		run_header.text += " · 食物 %d · 货币 %d" % [run_state.supply.food, run_state.supply.currency]
	battle_viewport.add_child(battle)
	if run_state.run_phase == State.RunPhase.ENTERING_BATTLE and validation_error.is_empty():
		run_state.transition_to(State.RunPhase.IN_BATTLE)
	if validation_error.is_empty() and battle._run_initialized_ready:
		var ids: Array[String] = []
		for member: Member in run_state.living_members(): ids.append(member.run_member_id)
		started_entries.append({"room_index": run_state.current_room_index, "encounter_id": setup.encounter_id, "run_member_ids": ids})
		_refresh_run_diagnostics()
	return validation_error.is_empty()


func _handle_special_battle_result() -> bool:
	return false


func _on_member_fled(member_id: String, hp: int, stress: int) -> void:
	if run_state != null: run_state.record_flee(member_id, hp, stress)


func _on_battle_finished(result: RefCounted, source: Node, expected_generation: int) -> void:
	if not result is Result or not is_instance_valid(source) or source != battle or expected_generation != generation or run_state == null or run_state.run_phase not in [State.RunPhase.ENTERING_BATTLE, State.RunPhase.IN_BATTLE]: return
	last_battle_result = (result as Result).export_data()
	if not String(last_battle_result.configuration_error).is_empty():
		validation_error = last_battle_result.configuration_error
		run_state.transition_to(State.RunPhase.ABANDONED)
		result_label.text = "战斗配置错误：" + validation_error
	else:
		if run_state.run_phase == State.RunPhase.ENTERING_BATTLE:
			run_state.transition_to(State.RunPhase.IN_BATTLE)
		run_state.transition_to(State.RunPhase.BATTLE_RESULT)
		result_label.text = "第 %d 场战斗：%s\n已捕获独立结算数据。" % [run_state.current_room_index + 1, "胜利" if last_battle_result.result_type == "VICTORY" else "失败"]
	_release_finished_battle.call_deferred(source.get_instance_id(), expected_generation)


func _release_finished_battle(source_id: int, expected_generation: int) -> void:
	if not is_inside_tree() or not is_instance_valid(battle) or not battle.is_inside_tree() or source_id != battle.get_instance_id() or expected_generation != generation: return
	if battle.presentation_busy():
		await battle.presentation.drain()
		await get_tree().process_frame
		if not is_inside_tree() or not is_instance_valid(battle) or not battle.is_inside_tree() or source_id != battle.get_instance_id() or expected_generation != generation: return
	_capture_reward_background(battle_viewport)
	_release_battle()
	battle_frame.hide()
	result_label.show()
	if String(last_battle_result.configuration_error).is_empty():
		validation_error = Persistence.apply_result(run_state, last_battle_result)
		if not validation_error.is_empty():
			run_state.transition_to(State.RunPhase.ABANDONED)
			result_label.text = "结算配置错误：" + validation_error
			_show_summary()
			return
		if _handle_special_battle_result(): return
		if not run_state.complete_route_node({"result_type": last_battle_result.result_type, "round_count": last_battle_result.round_count}):
			validation_error = "战斗节点完成记录无效。"
			run_state.transition_to(State.RunPhase.ABANDONED)
			_show_summary()
			return
		if _handle_committed_battle(): return
		if run_state.living_members().is_empty():
			run_state.transition_to(State.RunPhase.RUN_DEFEAT)
			result_label.text = "冒险失败\n没有仍在场的可行动成员。"
			_show_summary()
		elif not run_state.has_skill_reward():
			run_state.transition_to(State.RunPhase.RUN_VICTORY)
			result_label.text = "短 Run 胜利\n完成全部四场战斗。"
			_show_summary()
		else:
			run_state.transition_to(State.RunPhase.SKILL_REWARD)
			_show_reward()
	else:
		_show_summary()


func _handle_committed_battle() -> bool:
	return false


func set_reward_candidate_pool(pool: Array) -> bool:
	if is_instance_valid(battle) or (run_state != null and run_state.run_phase not in [State.RunPhase.SETUP, State.RunPhase.READY]): return false
	if reward_model != null and not reward_model.offer_history.is_empty(): return false
	reward_candidate_pool = pool.duplicate()
	if reward_model != null: reward_model.candidate_pool = pool.duplicate()
	return true


func _show_reward() -> void:
	if not reward_model.begin_reward(): return
	_refresh_run_diagnostics()
	result_label.hide()
	reward_ui.show()
	if reward_model.resolved:
		reward_ui.show_change(reward_model.last_change)
		return
	reward_ui.show_members(run_state.party_members)
	if reward_model.get_recipient() != null:
		reward_ui.show_offer(reward_model.get_recipient(), reward_model.get_offer(reward_model.recipient_id))
		if not reward_model.pending_skill_id.is_empty():
			reward_ui.show_replacement(reward_model.get_recipient(), reward_model.pending_skill_id)


func select_reward_member(member_id: String) -> bool:
	if _abandon_pending or reward_model == null or not reward_model.select_member(member_id): return false
	_refresh_run_diagnostics()
	reward_ui.show_offer(reward_model.get_recipient(), reward_model.get_offer(member_id))
	return true


func choose_reward_skill(skill_id: String) -> int:
	if _abandon_pending or reward_model == null: return RewardModel.SelectionResult.INVALID
	var result := reward_model.choose_skill(skill_id)
	_refresh_run_diagnostics()
	if result == RewardModel.SelectionResult.ADDED:
		reward_ui.show_change(reward_model.last_change)
	elif result == RewardModel.SelectionResult.NEEDS_REPLACEMENT:
		reward_ui.show_replacement(reward_model.get_recipient(), skill_id)
	return result


func confirm_reward_replacement(slot_index: int) -> bool:
	if _abandon_pending or reward_model == null or not reward_model.confirm_replacement(slot_index): return false
	_refresh_run_diagnostics()
	reward_ui.show_change(reward_model.last_change)
	return true


func cancel_reward_replacement() -> void:
	if _abandon_pending or reward_model == null or reward_model.pending_skill_id.is_empty(): return
	reward_model.cancel_replacement()
	reward_ui.show_offer(reward_model.get_recipient(), reward_model.get_offer(reward_model.recipient_id))


func advance_room() -> bool:
	if _abandon_pending or run_state == null or run_state.run_phase != State.RunPhase.SKILL_REWARD or reward_model == null or not reward_model.resolved or is_instance_valid(battle): return false
	return begin_route_selection()


func begin_route_selection() -> bool:
	if _abandon_pending or run_state == null or is_instance_valid(battle) or run_state.route_graph == null: return false
	if run_state.run_phase == State.RunPhase.SKILL_REWARD and (reward_model == null or not reward_model.resolved): return false
	if run_state.run_phase not in [State.RunPhase.READY, State.RunPhase.SKILL_REWARD]: return false
	if not run_state.transition_to(State.RunPhase.ROUTE_SELECTION): return false
	_show_route_selection()
	return true


func _show_route_selection() -> void:
	reward_background.hide()
	setup_ui.hide()
	battle_frame.hide()
	reward_ui.hide()
	node_ui.hide()
	recruitment_ui.hide()
	ration_ui.hide()
	event_ui.hide()
	shop_ui.hide()
	result_ui.hide()
	debug_clear_button.hide()
	abandon_button.show()
	result_label.hide()
	route_ui.show_route(run_state)
	_refresh_run_diagnostics()


func select_route_node(node_id: String) -> bool:
	if run_state == null or is_instance_valid(battle) or _abandon_pending or _retreat_pending or (ration_model != null and ration_model.pending()): return false
	if run_state.living_members().is_empty():
		validation_error = "没有存活的在队成员，无法进入房间。"
		return false
	var selection: Dictionary = route_ui.capture_selection(node_id)
	if ration_model != null and ration_model.begin(node_id):
		_pending_route_selection = selection
		ration_ui.show_rations(run_state, ration_model)
		return true
	if not run_state.select_route_node(node_id): return false
	return _open_selected_room(selection)


func select_ration_member(id: String) -> bool:
	if _abandon_pending or ration_model == null or not ration_model.toggle_member(id): return false
	ration_ui.show_rations(run_state, ration_model)
	return true


func confirm_rations() -> bool:
	if _abandon_pending or is_instance_valid(battle) or ration_model == null or not ration_model.confirm(): return false
	var selection := _pending_route_selection.duplicate(true)
	_pending_route_selection = {}
	ration_ui.hide()
	return _open_selected_room(selection)


func cancel_rations() -> bool:
	if _abandon_pending or ration_model == null or not ration_model.cancel(): return false
	_pending_route_selection = {}
	_show_route_selection()
	return true


func _open_selected_room(selection: Dictionary) -> bool:
	route_ui.play_selection(selection)
	if run_state.run_phase in [State.RunPhase.CARD_REWARD, State.RunPhase.TRAIT_REWARD, State.RunPhase.REST_NODE, State.RunPhase.RECRUITMENT]:
		_capture_reward_background(get_viewport())
	route_ui.hide()
	if run_state.run_phase == State.RunPhase.ENTERING_BATTLE: return enter_battle()
	if run_state.run_phase == State.RunPhase.RECRUITMENT:
		if not recruitment_model.begin_node(): return false
		result_label.hide()
		_show_recruitment()
		return true
	if run_state.run_phase == State.RunPhase.CARD_REWARD:
		if not card_reward_model.begin_node(): return false
		result_label.hide()
		node_ui.show_card_offer(card_reward_model.get_offer(), run_state.run_deck_state)
		_refresh_run_diagnostics()
		return true
	if run_state.run_phase == State.RunPhase.TRAIT_REWARD:
		if not trait_reward_model.begin_node(): return false
		result_label.hide()
		_show_trait_reward()
		return true
	if run_state.run_phase == State.RunPhase.REST_NODE:
		var current: RouteNode = run_state.route_graph.get_node(run_state.current_node_id)
		if current.node_type == RouteNode.NodeType.EVENT:
			if not event_model.begin_node(): return false
			_show_event()
			return true
		if current.node_type == RouteNode.NodeType.SHOP:
			if not shop_model.begin_node(): return false
			_show_shop()
			return true
		if not rest_model.begin_node(): return false
		result_label.hide()
		_show_rest_node()
		return true
	return false


func finish_utility_node(details: Dictionary = {}) -> bool:
	if _abandon_pending or run_state == null or is_instance_valid(battle) or run_state.run_phase not in [State.RunPhase.REST_NODE, State.RunPhase.CARD_REWARD, State.RunPhase.TRAIT_REWARD, State.RunPhase.RECRUITMENT]: return false
	if run_state.run_phase == State.RunPhase.RECRUITMENT:
		if recruitment_model == null or not recruitment_model.resolved or recruitment_model.node_id != run_state.current_node_id: return false
		details = recruitment_model.last_change.duplicate(true)
	if run_state.run_phase == State.RunPhase.CARD_REWARD:
		if card_reward_model == null or not card_reward_model.resolved or card_reward_model.node_id != run_state.current_node_id: return false
		details = card_reward_model.last_change.duplicate(true)
	if run_state.run_phase == State.RunPhase.TRAIT_REWARD:
		if trait_reward_model == null or not trait_reward_model.resolved or trait_reward_model.node_id != run_state.current_node_id: return false
		details = trait_reward_model.last_change.duplicate(true)
	if run_state.run_phase == State.RunPhase.REST_NODE:
		var current: RouteNode = run_state.route_graph.get_node(run_state.current_node_id)
		if current.node_type == RouteNode.NodeType.EVENT:
			if event_model == null or not event_model.resolved or event_model.node_id != run_state.current_node_id: return false
			details = event_model.last_change.duplicate(true)
		elif current.node_type == RouteNode.NodeType.SHOP:
			if shop_model == null or shop_model.node_id != run_state.current_node_id: return false
			if not shop_model.resolved and not shop_model.close(): return false
			details = shop_model.last_change.duplicate(true)
		else:
			if rest_model == null or not rest_model.resolved or rest_model.node_id != run_state.current_node_id: return false
			details = rest_model.last_change.duplicate(true)
	if not run_state.complete_route_node(details): return false
	if not run_state.transition_to(State.RunPhase.ROUTE_SELECTION): return false
	_show_route_selection()
	return true


func _show_event() -> void:
	if event_model.resolved: event_ui.show_event_result(event_model.last_change)
	else: event_ui.show_event(run_state, event_model)
	_refresh_run_diagnostics()


func select_event_member(id: String) -> bool:
	if _abandon_pending or event_model == null or not event_model.select_member(id): return false
	_show_event()
	return true


func choose_event(id: String) -> bool:
	if _abandon_pending or event_model == null or not event_model.choose(id): return false
	_show_event()
	return true


func skip_event() -> bool:
	if _abandon_pending or event_model == null or not event_model.skip(): return false
	_show_event()
	return true


func _show_shop() -> void:
	if shop_model == null or shop_model.resolved or not shop_model.pending.is_empty(): return
	shop_ui.show_shop(run_state, shop_model)
	_refresh_run_diagnostics()


func select_shop_member(id: String) -> bool:
	if _abandon_pending or shop_model == null or not shop_model.select_member(id): return false
	_show_shop()
	return true


func choose_shop_product(id: String) -> bool:
	if _abandon_pending or shop_model == null or not shop_model.choose_product(id): return false
	shop_ui.show_purchase_confirmation(shop_model.pending)
	return true


func confirm_shop_purchase() -> bool:
	if _abandon_pending or shop_model == null or not shop_model.confirm(): return false
	shop_ui.show_purchase_result(shop_model.last_change)
	_refresh_run_diagnostics()
	return true


func cancel_shop_purchase() -> bool:
	if _abandon_pending or shop_model == null or not shop_model.cancel(): return false
	_show_shop()
	return true


func choose_reward_card(card_id: String) -> bool:
	if _abandon_pending or card_reward_model == null or not card_reward_model.choose_card(card_id): return false
	var change: Dictionary = card_reward_model.last_change
	node_ui.show_change("获得共享卡牌：%s\n牌库：%d → %d 张\n下一场战斗使用更新后的牌库。" % [change.display_name, change.deck_size_before, change.deck_size_after], card_id, true)
	_refresh_run_diagnostics()
	return true


func _show_recruitment() -> void:
	recruitment_ui.opportunity_context = preload("res://run/recruitment_opportunity_model.gd").context(run_state)
	if recruitment_model.resolved: recruitment_ui.show_recruit_change(recruitment_model.last_change)
	else: recruitment_ui.show_offer(recruitment_model.get_offer(), run_state.living_members().size(), recruitment_model.replacement_enabled())
	_refresh_run_diagnostics()


func select_recruit_candidate(id: String) -> bool:
	if _abandon_pending or is_instance_valid(battle) or recruitment_model == null or not recruitment_model.choose_candidate(id): return false
	for candidate: Dictionary in recruitment_model.get_offer().get("candidates", []):
		if candidate.candidate_id == id:
			if not run_state.has_recruit_capacity(): recruitment_ui.show_dismissal_selection(candidate, run_state.living_members())
			else: recruitment_ui.show_pending(candidate)
	return true


func select_dismissed_member(id: String) -> bool:
	if _abandon_pending or is_instance_valid(battle) or recruitment_model == null or not recruitment_model.choose_dismissed_member(id): return false
	for candidate: Dictionary in recruitment_model.get_offer().get("candidates", []):
		if candidate.candidate_id == recruitment_model.pending_candidate_id:
			for member: RefCounted in run_state.living_members():
				if member.run_member_id == id: recruitment_ui.show_replacement(candidate, member)
	return true


func reselect_dismissed_member() -> bool:
	if _abandon_pending or recruitment_model == null or not recruitment_model.reselect_dismissed_member(): return false
	for candidate: Dictionary in recruitment_model.get_offer().get("candidates", []):
		if candidate.candidate_id == recruitment_model.pending_candidate_id: recruitment_ui.show_dismissal_selection(candidate, run_state.living_members())
	return true


func confirm_recruitment() -> bool:
	if _abandon_pending or is_instance_valid(battle) or recruitment_model == null or not recruitment_model.confirm(): return false
	_show_recruitment()
	return true


func cancel_recruitment() -> bool:
	if _abandon_pending or recruitment_model == null or not recruitment_model.cancel(): return false
	_show_recruitment()
	return true


func skip_recruitment() -> bool:
	if _abandon_pending or recruitment_model == null or not recruitment_model.skip(): return false
	_show_recruitment()
	return true


func show_squad_overview() -> bool:
	if _abandon_pending or _retreat_pending or _is_finished() or run_state == null or is_instance_valid(battle) or run_state.run_phase not in [State.RunPhase.ROUTE_SELECTION, State.RunPhase.SKILL_REWARD, State.RunPhase.REST_NODE, State.RunPhase.CARD_REWARD, State.RunPhase.TRAIT_REWARD, State.RunPhase.RECRUITMENT]: return false
	squad_overview.show_squad(run_state.export_data())
	return true


func skip_card_reward() -> bool:
	if _abandon_pending or card_reward_model == null or not card_reward_model.skip(): return false
	node_ui.show_change("跳过卡牌奖励 · 无补偿\n共享牌库保持 %d 张。" % run_state.run_deck_state.card_definition_ids.size())
	_refresh_run_diagnostics()
	return true


func _on_node_choice_selected(id: String) -> void:
	if run_state == null: return
	match run_state.run_phase:
		State.RunPhase.CARD_REWARD: choose_reward_card(id)
		State.RunPhase.TRAIT_REWARD: choose_reward_trait(id)
		State.RunPhase.REST_NODE: choose_rest_option(id)


func _on_node_member_selected(id: String) -> void:
	if run_state == null: return
	match run_state.run_phase:
		State.RunPhase.TRAIT_REWARD: select_trait_reward_member(id)
		State.RunPhase.REST_NODE: select_rest_member(id)


func _on_node_skip_requested() -> void:
	if run_state == null: return
	match run_state.run_phase:
		State.RunPhase.CARD_REWARD: skip_card_reward()
		State.RunPhase.TRAIT_REWARD: skip_trait_reward()
		State.RunPhase.REST_NODE: skip_rest_node()


func _show_trait_reward() -> void:
	node_ui.show_trait_offer(run_state.party_members, trait_reward_model.get_recipient(), trait_reward_model.get_offer())
	_refresh_run_diagnostics()


func select_trait_reward_member(id: String) -> bool:
	if _abandon_pending or trait_reward_model == null or not trait_reward_model.select_member(id): return false
	_show_trait_reward()
	return true


func choose_reward_trait(id: String) -> int:
	if _abandon_pending or trait_reward_model == null: return TraitRewardModel.SelectionResult.INVALID
	var result := trait_reward_model.choose_trait(id)
	if result == TraitRewardModel.SelectionResult.ADDED: node_ui.show_trait_change(trait_reward_model.last_change)
	elif result == TraitRewardModel.SelectionResult.NEEDS_REPLACEMENT: node_ui.show_trait_confirmation(trait_reward_model.get_recipient(), id)
	_refresh_run_diagnostics()
	return result


func confirm_trait_replacement() -> bool:
	if _abandon_pending or trait_reward_model == null or not trait_reward_model.confirm_replacement(): return false
	node_ui.show_trait_change(trait_reward_model.last_change)
	_refresh_run_diagnostics()
	return true


func cancel_trait_replacement() -> void:
	if _abandon_pending or trait_reward_model == null: return
	trait_reward_model.cancel_replacement()
	if run_state.run_phase == State.RunPhase.TRAIT_REWARD and not trait_reward_model.resolved: _show_trait_reward()


func skip_trait_reward() -> bool:
	if _abandon_pending or trait_reward_model == null or not trait_reward_model.skip(): return false
	node_ui.show_trait_change(trait_reward_model.last_change)
	_refresh_run_diagnostics()
	return true


func _show_rest_node() -> void:
	node_ui.show_rest(run_state.party_members, rest_model.get_recipient(), rest_model.get_options(), RouteProfile.uses_dungeon(run_state.route_profile))
	_refresh_run_diagnostics()


func select_rest_member(id: String) -> bool:
	if _abandon_pending or rest_model == null or not rest_model.select_member(id): return false
	_show_rest_node()
	return true


func choose_rest_option(id: String) -> bool:
	if _abandon_pending or rest_model == null or not rest_model.choose_option(id): return false
	node_ui.show_rest_change(rest_model.last_change)
	_refresh_run_diagnostics()
	return true


func skip_rest_node() -> bool:
	if _abandon_pending or rest_model == null or not rest_model.skip(): return false
	node_ui.show_rest_change(rest_model.last_change)
	_refresh_run_diagnostics()
	return true


func skip_reward() -> bool:
	if _abandon_pending or reward_model == null or not reward_model.skip(): return false
	_refresh_run_diagnostics()
	reward_ui.show_change(reward_model.last_change)
	return true


func request_abandon() -> bool:
	if _retreat_pending or _is_finished(): return false
	if run_state == null or run_state.run_phase not in [State.RunPhase.READY, State.RunPhase.IN_BATTLE, State.RunPhase.SKILL_REWARD, State.RunPhase.ROUTE_SELECTION, State.RunPhase.REST_NODE, State.RunPhase.CARD_REWARD, State.RunPhase.TRAIT_REWARD, State.RunPhase.RECRUITMENT]: return false
	_abandon_pending = true
	abandon_confirmation.popup_centered(Vector2i(560, 180))
	return true


func request_retreat() -> bool:
	if run_state == null or not run_state.can_retreat() or _abandon_pending or _retreat_pending or is_instance_valid(battle) or not is_instance_valid(route_ui) or route_ui.active_tween_count() > 0 or (ration_model != null and ration_model.pending()): return false
	_retreat_pending = true
	retreat_confirmation.popup_centered(Vector2i(560, 200))
	return true


func cancel_retreat() -> void:
	_retreat_pending = false
	if is_instance_valid(retreat_confirmation): retreat_confirmation.hide()


func confirm_retreat() -> bool:
	if not _retreat_pending or run_state == null or is_instance_valid(battle) or not run_state.retreat(): return false
	generation += 1
	_show_summary()
	return true


func _cancel_abandon() -> void:
	_abandon_pending = false
	if is_instance_valid(abandon_confirmation): abandon_confirmation.hide()


func confirm_abandon() -> bool:
	if not _abandon_pending or run_state == null or not run_state.can_transition_to(State.RunPhase.ABANDONED): return false
	if is_instance_valid(battle):
		abandoned_battle_snapshot = battle.capture_run_progress()
		abandoned_battle_snapshot["room_index"] = run_state.current_room_index
		for row: Dictionary in abandoned_battle_snapshot.party_states:
			for member: Member in run_state.party_members:
				if member.run_member_id == row.run_member_id:
					member.current_hp = row.current_hp
					member.current_stress = row.current_stress
					member.is_alive = row.is_alive
	generation += 1
	_release_battle()
	run_state.transition_to(State.RunPhase.ABANDONED)
	_show_summary()
	return true


func summary_data() -> Dictionary:
	if run_state == null: return {}
	_refresh_run_diagnostics()
	var data := run_state.export_data()
	data["configuration_error"] = validation_error
	data["abandoned_battle_snapshot"] = abandoned_battle_snapshot.duplicate(true)
	data["starting_party"] = starting_party.duplicate(true)
	return Result.copy_plain(data)


func _refresh_run_diagnostics() -> void:
	if run_state == null or run_diagnostics == null: return
	var history: Array = reward_model.offer_history if reward_model != null else []
	run_state.run_diagnostics = run_diagnostics.rebuild(run_state, history, started_entries, abandoned_battle_snapshot)
	for member: Member in run_state.party_members:
		var metrics: Dictionary = run_state.run_diagnostics.get("member_metrics", {}).get(member.run_member_id, {})
		member.damage_taken_total = int(metrics.get("damage_taken", 0))
		member.stress_received_total = int(metrics.get("stress_received", 0))
		member.battles_participated = int(metrics.get("battles_participated", 0))


func _show_summary() -> void:
	_cancel_abandon()
	cancel_retreat()
	retreat_button.hide()
	if ration_model != null: ration_model.cancel()
	_pending_route_selection = {}
	ration_ui.hide()
	event_ui.hide()
	shop_ui.hide()
	reward_background.hide()
	setup_ui.hide()
	battle_frame.hide()
	reward_ui.hide()
	node_ui.hide()
	recruitment_ui.hide()
	squad_overview.hide()
	route_ui.hide()
	result_label.hide()
	abandon_button.hide()
	debug_clear_button.hide()
	result_ui.show_summary(summary_data())
	result_ui.show()


func restart_same_seed() -> bool:
	return _return_to_setup(run_state.run_seed) if _is_finished() else false


func new_run() -> bool:
	if not _is_finished(): return false
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var seed_value := rng.randi_range(0, 2147483646)
	if seed_value == run_state.run_seed: seed_value = (seed_value + 1) % 2147483647
	return _return_to_setup(seed_value)


func _is_finished() -> bool:
	return run_state != null and (run_state.run_outcome == "RETREATED" or run_state.run_phase in [State.RunPhase.RUN_VICTORY, State.RunPhase.RUN_DEFEAT, State.RunPhase.ABANDONED])


func _return_to_setup(seed_value: int) -> bool:
	cancel_retreat()
	retreat_button.hide()
	reward_background.hide()
	generation += 1
	_release_battle()
	_cancel_abandon()
	setup_ui.restore_setup(seed_value, starting_party)
	run_state = State.new(seed_value, "", _reward_offer_mode, _route_profile)
	if skill_access_snapshot != null: run_state.set_skill_pool_snapshot(skill_access_snapshot)
	run_state.party_members = setup_ui.get_members()
	validation_error = run_state.initialize_route_graph()
	if not validation_error.is_empty():
		setup_ui.error_label.text = validation_error
		setup_ui.show()
		result_ui.hide()
		return false
	reward_model = RewardModel.new(run_state, reward_candidate_pool)
	card_reward_model = CardRewardModel.new(run_state)
	trait_reward_model = TraitRewardModel.new(run_state)
	rest_model = RestModel.new(run_state)
	recruitment_model = RecruitmentModel.new(run_state)
	ration_model = RationModel.new(run_state)
	event_model = EventModel.new(run_state)
	shop_model = ShopModel.new(run_state)
	_pending_route_selection = {}
	run_diagnostics = Diagnostics.new()
	started_entries.clear()
	last_battle_result.clear()
	abandoned_battle_snapshot.clear()
	validation_error = ""
	_refresh_run_diagnostics()
	result_ui.hide()
	reward_ui.hide()
	node_ui.hide()
	recruitment_ui.hide()
	ration_ui.hide()
	event_ui.hide()
	shop_ui.hide()
	squad_overview.hide()
	route_ui.hide()
	battle_frame.hide()
	result_label.hide()
	abandon_button.hide()
	debug_clear_button.hide()
	setup_ui.show()
	return true


func _capture_reward_background(source: Viewport) -> void:
	if DisplayServer.get_name() == "headless": return
	var captured: Image = source.get_texture().get_image()
	if captured == null or captured.is_empty(): return
	reward_background.texture = ImageTexture.create_from_image(captured)
	reward_background.show()


func _release_battle() -> void:
	if not is_instance_valid(battle): return
	for connection: Dictionary in battle.battle_finished.get_connections():
		if connection.callable.get_object() == self: battle.battle_finished.disconnect(connection.callable)
	battle.shutdown()
	battle.get_parent().remove_child(battle)
	battle.free()
	battle = null


func shutdown() -> void:
	generation += 1
	cancel_retreat()
	_cancel_abandon()
	_release_battle()
	if is_instance_valid(reward_ui): reward_ui.shutdown()
	if is_instance_valid(node_ui): node_ui.shutdown()
	if is_instance_valid(route_ui): route_ui.shutdown()
	if is_instance_valid(recruitment_ui): recruitment_ui.shutdown()
	if is_instance_valid(ration_ui): ration_ui.shutdown()
	if is_instance_valid(event_ui): event_ui.shutdown()
	if is_instance_valid(shop_ui): shop_ui.shutdown()
	if ration_model != null: ration_model.cancel()
	if is_instance_valid(squad_overview): squad_overview.hide()
	reward_background.texture = null
	reward_background.hide()
	set_process_input(false)
	set_process_unhandled_input(false)


func _exit_tree() -> void:
	generation += 1
	if is_instance_valid(reward_ui): reward_ui.shutdown()
	if is_instance_valid(node_ui): node_ui.shutdown()
	if is_instance_valid(route_ui): route_ui.shutdown()
	if is_instance_valid(recruitment_ui): recruitment_ui.shutdown()
	if is_instance_valid(ration_ui): ration_ui.shutdown()
	if is_instance_valid(event_ui): event_ui.shutdown()
	if is_instance_valid(shop_ui): shop_ui.shutdown()
	get_viewport().gui_embed_subwindows = _previous_embed_subwindows


func _process(_delta: float) -> void:
	if debug_clear_button == null: return
	squad_button.visible = run_state != null and not is_instance_valid(battle) and run_state.run_phase in [State.RunPhase.ROUTE_SELECTION, State.RunPhase.SKILL_REWARD, State.RunPhase.REST_NODE, State.RunPhase.CARD_REWARD, State.RunPhase.TRAIT_REWARD, State.RunPhase.RECRUITMENT]
	squad_button.disabled = _abandon_pending or _retreat_pending
	retreat_button.visible = run_state != null and run_state.can_retreat() and not is_instance_valid(battle)
	retreat_button.disabled = _retreat_pending or _abandon_pending or not is_instance_valid(route_ui) or route_ui.active_tween_count() > 0
	if _is_finished(): squad_button.hide()
	var active := is_instance_valid(battle) and run_state != null and run_state.run_phase == State.RunPhase.IN_BATTLE and battle.debug_tools_enabled
	debug_clear_button.visible = active
	debug_clear_button.disabled = not active or _abandon_pending or battle.debug_clear_pending or battle.debug_clear_used
