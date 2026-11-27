extends "res://meta/build_run_controller.gd"

const ChapterUI = preload("res://run/chapter_clear_ui.gd")
const Progression = preload("res://run/chapter_progression_service.gd")
var chapter_ui: ChapterUI
var sample_kind: String = "PLAYER_SESSION"


func _ready() -> void:
	super._ready()
	set_route_profile(RouteProfile.ROUTE_PROFILE_CAMPAIGN_V4)
	chapter_ui = ChapterUI.new()
	add_child(chapter_ui)
	chapter_ui.continue_requested.connect(continue_chapter)
	chapter_ui.finish_requested.connect(finish_campaign)
	chapter_ui.secret_requested.connect(enter_secret_chapter)
	setup_ui.catalog_hint_label.text += "\n完整冒险：标准三章；每章六个房间、两场普通战斗与一个必经Boss。隐藏第四章需发现线索后自主选择。"


func enter_battle() -> bool:
	var success := super.enter_battle()
	if success and run_state.campaign != null:
		var node: RefCounted = run_state.route_graph.get_node(run_state.current_node_id)
		run_header.text = "第 %d 章 · %s · 第 %d 场战斗\n食物 %d · 货币 %d · 种子 %d" % [run_state.campaign.current_chapter, node.display_name, run_state.current_room_index + 1, run_state.supply.food, run_state.supply.currency, run_state.run_seed]
	return success


func _handle_committed_battle() -> bool:
	if run_state.campaign == null or run_state.living_members().is_empty(): return false
	if last_battle_result.get("mechanic_result", {}).get("kind") != "BOSS": return false
	_refresh_run_diagnostics()
	if not Progression.complete_chapter(run_state):
		validation_error = "章节Boss完成记录无效，无法继续。"
		run_state.transition_to(State.RunPhase.ABANDONED)
		_show_summary()
		return true
	if run_state.campaign.current_chapter < 3:
		_show_chapter_clear()
	elif run_state.campaign.current_chapter == 3 and run_state.campaign.secret_eligible():
		Progression.offer_secret(run_state)
		_show_chapter_clear()
	else:
		finish_campaign()
	return true


func _show_chapter_clear() -> void:
	reward_background.hide()
	result_label.hide()
	abandon_button.hide()
	retreat_button.hide()
	debug_clear_button.hide()
	chapter_ui.present(run_state)


func continue_chapter() -> bool:
	if is_instance_valid(battle) or not Progression.continue_chapter(run_state): return false
	chapter_ui.hide()
	_show_route_selection()
	return true


func enter_secret_chapter() -> bool:
	if is_instance_valid(battle) or not Progression.enter_secret(run_state): return false
	chapter_ui.hide()
	_show_route_selection()
	return true


func finish_campaign() -> bool:
	if is_instance_valid(battle) or not Progression.finish(run_state): return false
	chapter_ui.hide()
	_show_summary()
	return true


func _show_route_selection() -> void:
	if chapter_ui != null: chapter_ui.hide()
	super._show_route_selection()


func _show_summary() -> void:
	if chapter_ui != null: chapter_ui.hide()
	super._show_summary()


func summary_data() -> Dictionary:
	var data := super.summary_data()
	if run_state != null and run_state.campaign != null:
		data["sample_kind"] = "DEBUG_ASSISTED" if run_state.debug_assisted else sample_kind
	return data
