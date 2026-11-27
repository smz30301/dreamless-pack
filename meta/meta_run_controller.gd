extends "res://run/run_controller.gd"

const MetaService = preload("res://meta/meta_service.gd")
const MetaPanel = preload("res://meta/meta_reward_panel.gd")
@export var meta_save_path: String = "user://meta_state.json"
var meta: MetaService
var meta_panel: MetaPanel
var meta_summary_button: Button
var meta_pending_button: Button
var meta_status_label: Label
var meta_run_token: String = ""


func _ready() -> void:
	super._ready()
	meta = MetaService.new(meta_save_path, uses_individual_system())
	meta.open()
	retreat_confirmation.dialog_text = "确认结束探索并带着当前队伍撤退？结果记为 RETREATED；结算后可领取基础研究奖励的50%（向下取整）。"
	meta_summary_button = Button.new()
	meta_summary_button.custom_minimum_size.y = 44
	var summary_actions := result_ui.restart_button.get_parent()
	summary_actions.add_child(meta_summary_button)
	summary_actions.move_child(meta_summary_button, 0)
	meta_summary_button.pressed.connect(open_meta_reward)
	var meta_row := HBoxContainer.new()
	meta_row.add_theme_constant_override("separation", 12)
	var footer := setup_ui.error_label.get_parent()
	footer.add_child(meta_row)
	footer.move_child(meta_row, 0)
	meta_status_label = Label.new()
	meta_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	meta_status_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	meta_row.add_child(meta_status_label)
	meta_pending_button = Button.new()
	meta_pending_button.custom_minimum_size.y = 44
	meta_row.add_child(meta_pending_button)
	meta_pending_button.pressed.connect(open_pending_reward)
	meta_panel = MetaPanel.new()
	add_child(meta_panel)
	meta_panel.confirm_requested.connect(claim_meta_reward)
	_refresh_meta_status()


func prepare_run(seed_value: int, members: Array) -> bool:
	if not super.prepare_run(seed_value, members): return false
	meta_run_token = MetaService.new_run_token()
	meta_panel.hide()
	return true


func _show_summary() -> void:
	super._show_summary()
	if not meta_run_token.is_empty(): meta.stage_reward(meta_run_token, summary_data())
	_refresh_meta_status()
	# Keep the compact overlay above every inherited Run control.
	move_child(meta_panel, get_child_count() - 1)


func open_meta_reward() -> void:
	var record := meta.reward(meta_run_token)
	if record.is_empty() and not meta_run_token.is_empty():
		meta.stage_reward(meta_run_token, summary_data())
		record = meta.reward(meta_run_token)
	_refresh_meta_status()
	if record.is_empty():
		meta_summary_button.text = "奖励保存失败，点击重试"
		meta_summary_button.tooltip_text = meta.error_message
		return
	meta_panel.present(record, meta.research_points(), meta.is_claimed(meta_run_token), meta.error_message)


func open_pending_reward() -> void:
	var pending := meta.pending_tokens()
	if pending.is_empty(): return
	var token: String = str(pending[0])
	meta_panel.present(meta.reward(token), meta.research_points(), false)


func claim_meta_reward(token: String) -> bool:
	var success := meta.claim(token)
	var message := "已领取并保存；本次奖励不会重复发放。" if success else meta.error_message
	meta_panel.present(meta.reward(token), meta.research_points(), meta.is_claimed(token), message)
	_refresh_meta_status()
	return success


func _return_to_setup(seed_value: int) -> bool:
	if not meta_run_token.is_empty() and _is_finished() and meta.reward(meta_run_token).is_empty():
		if not meta.stage_reward(meta_run_token, summary_data()):
			_refresh_meta_status()
			return false
	if not super._return_to_setup(seed_value): return false
	meta_run_token = ""
	meta_panel.hide()
	_refresh_meta_status()
	return true


func _refresh_meta_status() -> void:
	meta_status_label.text = "永久研究点：%d · 仅积累，暂不可消费" % meta.research_points()
	if not meta.error_message.is_empty(): meta_status_label.text += "\n" + meta.error_message
	elif not meta.startup_message.is_empty(): meta_status_label.tooltip_text = meta.startup_message
	meta_pending_button.text = "领取待结算奖励（%d）" % meta.pending_tokens().size()
	meta_pending_button.visible = not meta.pending_tokens().is_empty()
	var record := meta.reward(meta_run_token)
	meta_summary_button.text = "查看永久奖励（已领取）" if meta.is_claimed(meta_run_token) else ("领取永久奖励 +%d" % int(record.research_points) if not record.is_empty() else "永久奖励保存失败，点击重试")
	meta_summary_button.tooltip_text = meta.error_message


func uses_individual_system() -> bool:
	return false
