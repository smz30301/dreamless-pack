extends "res://run/survival_campaign_controller.gd"

signal exit_requested

const AdventureRoutes = preload("res://content_integration/adventure_routes.gd")
const ReworkedBattles = preload("res://content_integration/battle_content.gd")
const MapCheckpoint = preload("res://content_integration/map_checkpoint.gd")
const MapControls = preload("res://content_integration/adventure_map_controls.gd")
const DIRECTORY := preload("res://content_integration/save_store.gd").DIRECTORY + "/adventure"

var close_button: Button
var _dismiss_dialog: ConfirmationDialog
var _dismissed_id: String = ""
var map_controls: MapControls


func _ready() -> void:
	run_save_path = DIRECTORY + "/run"
	meta_save_path = DIRECTORY + "/kennel-meta.json"
	debug_tools_enabled = false
	super._ready()
	setup_ui.find_child("ContentIntegrationCampaign", true, false).hide()
	setup_ui.start_button.text = "开始整合冒险"
	setup_ui.catalog_hint_label.text = "内容整合战役 · 测试犬舍\n由两名伙伴出发，任选相连节点，完成三章。积累 3 条遗迹线索可探索隐藏第四章。"
	close_button = Button.new()
	close_button.text = "关闭整合冒险"
	close_button.add_theme_constant_override("outline_size", 2)
	setup_ui.add_child(close_button)
	close_button.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	close_button.offset_left = -152
	close_button.offset_right = -12
	close_button.offset_top = 5
	close_button.offset_bottom = 45
	close_button.pressed.connect(request_exit)
	_dismiss_dialog = _dialog("营地队伍管理", "确认离队", "保留队员")
	_dismiss_dialog.confirmed.connect(_confirm_camp_departure)
	map_controls = MapControls.new()
	battle_frame.add_child(map_controls)
	battle_frame.move_child(map_controls, 1)
	if not continue_button.disabled: continue_button.grab_focus()
	else: setup_ui.start_button.grab_focus()


func uses_integration_adventure() -> bool:
	return true


func refresh_continue() -> void:
	super.refresh_continue()
	if continue_button.text == "继续冒险": continue_button.text = "继续整合冒险"


func _prepare_battle(setup: SetupData) -> Dictionary:
	var selection := AdventureRoutes.current_battle(run_state)
	if selection.is_empty(): return super._prepare_battle(setup)
	return ReworkedBattles.prepare(run_state, selection, setup)


func enter_battle() -> bool:
	if not super.enter_battle(): return false
	map_controls.bind_battle(battle)
	_queue_battle_render_sync()
	return true


func continue_saved_run(confirmed_recovery: bool = false) -> bool:
	if not super.continue_saved_run(confirmed_recovery): return false
	map_controls.bind_battle(battle)
	_queue_battle_render_sync()
	return true


func _battle_layout_size(display_size: Vector2i) -> Vector2i:
	if not is_instance_valid(battle) or not battle.encounter_predeployed: return display_size
	var aspect := float(display_size.x) / display_size.y
	var height := maxf(680.0, 1160.0 / aspect)
	return Vector2i(roundi(height * aspect), roundi(height))


func checkpoint_error() -> String:
	var failure := super.checkpoint_error()
	if not failure.is_empty() or not is_instance_valid(battle) or not battle.encounter_predeployed: return failure
	return MapCheckpoint.safe_error(battle.get_meta("lab_mechanism", null))


func _capture_checkpoint() -> Dictionary:
	var candidate := super._capture_checkpoint()
	if is_instance_valid(battle) and battle.encounter_predeployed:
		candidate["map_runtime"] = MapCheckpoint.capture(battle)
	return candidate


func _restore_checkpoint_battle(candidate: Dictionary) -> Node:
	if not candidate.has("map_runtime"): return super._restore_checkpoint_battle(candidate)
	return ReworkedBattles.restore(run_state, AdventureRoutes.current_battle(run_state), candidate.battle, candidate.map_runtime)


func choose_rest_option(id: String) -> bool:
	if id != RestModel.DISMISS: return super.choose_rest_option(id)
	if rest_model == null: return false
	var recipient := rest_model.get_recipient()
	if recipient == null or not rest_model.get_options().any(func(row: Dictionary) -> bool: return row.id == id and not row.disabled):
		return false
	_dismissed_id = recipient.run_member_id
	_dismiss_dialog.dialog_text = "确定让%s离队？该小狗会在测试犬舍记为失踪。" % recipient.display_name
	_dismiss_dialog.popup_centered(Vector2i(450, 175))
	return true


func _confirm_camp_departure() -> void:
	var member := rest_model.get_recipient() if rest_model != null else null
	if member != null and member.run_member_id == _dismissed_id:
		super.choose_rest_option(RestModel.DISMISS)
	_dismissed_id = ""


func request_exit() -> void:
	if setup_ui.visible or (_is_finished() and not _summary_pending): _leave_campaign()
	else: request_save_exit()


func _leave_campaign() -> void:
	_exit_pending = false
	if exit_requested.get_connections().is_empty(): super._leave_campaign()
	else: exit_requested.emit()
