extends "res://meta/meta_run_controller.gd"

const Ownership = preload("res://meta/character_ownership_manager.gd")
const KennelScene = preload("res://scenes/kennel.tscn")
var ownership: Ownership
var kennel_ui: Control
var kennel_button: Button
var kennel_summary_button: Button
var kennel_status: RichTextLabel
var kennel_sync_error: String = ""


func _ready() -> void:
	super._ready()
	ownership = Ownership.new(meta.store)
	ownership.open()
	kennel_button = _kennel_button(meta_status_label.get_parent())
	kennel_summary_button = _kennel_button(meta_summary_button.get_parent())
	kennel_status = RichTextLabel.new()
	kennel_status.custom_minimum_size.y = 46
	setup_ui.error_label.get_parent().add_child(kennel_status)
	kennel_status.mouse_filter = Control.MOUSE_FILTER_IGNORE
	kennel_ui = KennelScene.instantiate()
	kennel_ui.ownership = ownership
	add_child(kennel_ui)
	kennel_ui.hide()
	kennel_ui.closed.connect(_refresh_kennel)
	kennel_ui.retry_button.pressed.connect(retry_kennel_save)
	_refresh_kennel()


func _kennel_button(parent: Node) -> Button:
	var button := Button.new()
	button.text = "犬舍"
	button.custom_minimum_size = Vector2(110, 44)
	parent.add_child(button)
	button.pressed.connect(open_kennel)
	return button


func _refresh_kennel() -> void:
	setup_ui.set_available_templates(ownership.available_characters())
	var message: String = kennel_sync_error if not kennel_sync_error.is_empty() else ownership.error_message
	kennel_status.text = message
	kennel_status.visible = not message.is_empty()
	kennel_summary_button.text = "犬舍" if message.is_empty() else "犬舍保存失败，重试"
	kennel_summary_button.tooltip_text = message


func open_kennel() -> void:
	if not setup_ui.visible and not _is_finished(): return
	if _is_finished(): _sync_kennel_end()
	_refresh_kennel()
	move_child(kennel_ui, get_child_count() - 1)
	kennel_ui.present()
	_display_kennel_error()


func retry_kennel_save() -> void:
	_sync_kennel_end()
	_refresh_kennel()
	kennel_ui.refresh()
	_display_kennel_error()


func _display_kennel_error() -> void:
	if kennel_sync_error.is_empty(): return
	kennel_ui.status_label.text = "犬舍历史尚未保存；可点击重试。\n" + kennel_sync_error
	kennel_ui.status_label.add_theme_color_override("default_color", Color(1, 0.7, 0.6))
	kennel_ui.retry_button.show()


func prepare_run(seed_value: int, members: Array) -> bool:
	if not ownership.open():
		_refresh_kennel()
		return false
	for member: Variant in members:
		if not member is Member or not ownership.owns(member.template_id):
			validation_error = "初始队伍只能使用犬舍已拥有的普通角色。"
			setup_ui.error_label.text = validation_error
			return false
	return super.prepare_run(seed_value, members)


func _show_recruitment() -> void:
	super._show_recruitment()
	_sync_kennel_recruitments()
	_refresh_kennel()


func finish_utility_node(details: Dictionary = {}) -> bool:
	if run_state != null and run_state.run_phase == State.RunPhase.RECRUITMENT and not _sync_kennel_recruitments():
		_refresh_kennel()
		return false
	return super.finish_utility_node(details)


func _sync_kennel_recruitments() -> bool:
	var success: bool = ownership.sync_recruitments(meta_run_token, summary_data())
	kennel_sync_error = "" if success else ownership.error_message
	if not success:
		recruitment_ui.change_label.text = "犬舍同步尚未保存；点击继续可重试。\n" + kennel_sync_error
		recruitment_ui.change_label.show()
	return success


func _show_summary() -> void:
	super._show_summary()
	_sync_kennel_end()
	_refresh_kennel()


func _sync_kennel_end() -> bool:
	if meta_run_token.is_empty() or not _is_finished(): return true
	if not validation_error.is_empty(): return true
	var success: bool = ownership.commit_run(meta_run_token, summary_data())
	kennel_sync_error = "" if success else ownership.error_message
	return success


func _return_to_setup(seed_value: int) -> bool:
	if not _sync_kennel_end():
		_refresh_kennel()
		return false
	if not super._return_to_setup(seed_value): return false
	kennel_ui.hide()
	_refresh_kennel()
	return true

