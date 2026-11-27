extends "res://meta/kennel_run_controller.gd"

const ResearchService = preload("res://meta/skill_research_service.gd")
const LabScene = preload("res://scenes/skill_lab.tscn")
var research: ResearchService
var skill_lab: Control
var lab_button: Button
var lab_summary_button: Button


func _ready() -> void:
	super._ready()
	research = ResearchService.new(meta.store)
	research.open()
	lab_button = _lab_button(meta_status_label.get_parent())
	lab_summary_button = _lab_button(meta_summary_button.get_parent())
	skill_lab = LabScene.instantiate()
	skill_lab.research = research
	add_child(skill_lab)
	skill_lab.hide()
	skill_lab.closed.connect(_refresh_research_setup)
	skill_lab.researched.connect(func(_id: String) -> void: _refresh_research_setup())
	_refresh_research_setup()


func _lab_button(parent: Node) -> Button:
	var button := Button.new()
	button.text = "技能实验室"
	button.custom_minimum_size = Vector2(140, 44)
	parent.add_child(button)
	button.pressed.connect(open_skill_lab)
	return button


func open_skill_lab() -> void:
	if not setup_ui.visible and not _is_finished(): return
	kennel_ui.hide()
	meta_panel.hide()
	move_child(skill_lab, get_child_count() - 1)
	skill_lab.present()


func _refresh_kennel() -> void:
	super._refresh_kennel()
	if research != null: _refresh_research_setup()


func _refresh_research_setup() -> void:
	var loaded: bool = research.open()
	if setup_ui.visible:
		var available: Array[String] = []
		if loaded: available = research.unlocked_ids()
		setup_ui.set_available_skills(available)
		setup_ui.start_button.disabled = not loaded or ownership.available_characters().is_empty()
		setup_ui.quick_start_button.disabled = setup_ui.start_button.disabled
		setup_ui.catalog_hint_label.text = "初始角色来自犬舍；%d 项已研究技能可用于本局。" % research.unlocked_ids().size()
	_refresh_meta_status()


func _refresh_meta_status() -> void:
	super._refresh_meta_status()
	if research != null:
		meta_status_label.text = "永久研究点：%d · 技能研究 %d / %d" % [research.points(), research.unlocked_ids().size(), ResearchService.Catalog.ids().size()]
		if not research.error_message.is_empty(): meta_status_label.text += "\n" + research.error_message


func prepare_run(seed_value: int, members: Array) -> bool:
	if not research.open():
		_refresh_research_setup()
		return false
	skill_access_snapshot = research.unlocked_ids()
	if not super.prepare_run(seed_value, members): return false
	skill_lab.hide()
	return true


func open_meta_reward() -> void:
	super.open_meta_reward()
	_reward_copy()


func open_pending_reward() -> void:
	super.open_pending_reward()
	_reward_copy()


func claim_meta_reward(token: String) -> bool:
	var success: bool = super.claim_meta_reward(token)
	_reward_copy()
	return success


func _reward_copy() -> void:
	meta_panel.details.text = meta_panel.details.text.replace("研究点仅用于未来内容；本阶段不能消费，不影响本局属性。", "研究点可在技能实验室消费；永久解锁不增加角色属性。")
