extends "res://meta/research_run_controller.gd"

const BuildService = preload("res://meta/meta_build_service.gd")
const ContentResearch = preload("res://meta/meta_content_research_service.gd")
const EditorScene = preload("res://scenes/build_editor.tscn")
var builds: BuildService
var content_research: ContentResearch
var build_editor: Control
var build_selector: OptionButton
var build_button: Button
var _return_to_editor: bool = false


func _ready() -> void:
	super._ready()
	content_research = ContentResearch.new(meta.store)
	content_research.open()
	builds = BuildService.new(meta.store)
	builds.open()
	skill_lab.set_content_service(content_research)
	skill_lab.closed.connect(_lab_return)
	lab_button.text = "研究中心"
	lab_summary_button.text = "研究中心"
	build_editor = EditorScene.instantiate()
	build_editor.builds = builds
	add_child(build_editor)
	build_editor.hide()
	build_editor.closed.connect(_refresh_build_setup)
	build_editor.research_requested.connect(func() -> void: _return_to_editor = true; open_skill_lab())
	kennel_ui.build_button.show()
	kennel_ui.build_requested.connect(open_build_editor)
	var row: Node = setup_ui.seed_input.get_parent()
	build_selector = OptionButton.new()
	build_selector.fit_to_longest_item = false
	build_selector.custom_minimum_size = Vector2(200, 44)
	build_selector.tooltip_text = "选择开局预设；下方显示最终装备。"
	row.add_child(build_selector)
	build_selector.item_selected.connect(_select_build)
	build_button = Button.new()
	build_button.text = "编辑构筑"
	build_button.custom_minimum_size.y = 44
	row.add_child(build_button)
	build_button.pressed.connect(open_build_editor.bind(""))
	setup_ui.quick_start_button.hide()
	_refresh_build_setup()


func open_build_editor(template_id: String = "") -> void:
	if not setup_ui.visible and not _is_finished(): return
	if not template_id.is_empty() and not ownership.owns(template_id) and not meta.store.state.data.kennel_data.get("persistent_dogs", {}).has(template_id): return
	kennel_ui.hide()
	skill_lab.hide()
	meta_panel.hide()
	move_child(build_editor, get_child_count() - 1)
	build_editor.present(template_id)


func open_skill_lab() -> void:
	if is_instance_valid(build_editor): build_editor.hide()
	super.open_skill_lab()


func _lab_return() -> void:
	if _return_to_editor:
		_return_to_editor = false
		build_editor.resume_from_research()
	else: _refresh_build_setup()


func _select_build(index: int) -> void:
	var id: String = str(build_selector.get_item_metadata(index))
	if not builds.select_preset(id):
		setup_ui.error_label.text = builds.error_message
		setup_ui.start_button.disabled = true
		return
	_refresh_build_setup()


func _refresh_build_setup() -> void:
	if not is_instance_valid(build_selector) or not setup_ui.visible: return
	if uses_individual_system() and not ownership.ensure_departure_roster():
		setup_ui.error_label.text = ownership.error_message
		setup_ui.start_button.disabled = true
		return
	if not content_research.open() or not builds.open():
		setup_ui.error_label.text = content_research.error_message + "\n" + builds.error_message
		setup_ui.start_button.disabled = true
		return
	setup_ui.set_available_traits(content_research.unlocked_ids("traits"))
	build_selector.clear()
	var selected: int = -1
	for row: Dictionary in builds.list_presets():
		build_selector.add_item(str(row.data.get("display_name", row.id)) + (" · 需修复" if not row.errors.is_empty() else ""))
		build_selector.set_item_metadata(build_selector.item_count - 1, row.id)
		if row.id == builds.selected_id(): selected = build_selector.item_count - 1
	if selected >= 0: build_selector.select(selected)
	else:
		build_selector.add_item("请选择或创建预设")
		build_selector.set_item_metadata(build_selector.item_count - 1, "")
		build_selector.select(build_selector.item_count - 1)
	var errors: Array[String] = builds.validate(builds.selected_id())
	if errors.is_empty():
		var entries: Array = []
		for member: RefCounted in BuildService.Preset.members(builds.get_preset(builds.selected_id()), meta.store.state.data.kennel_data.get("persistent_dogs", {})): entries.append(member.export_data())
		setup_ui.restore_setup(int(setup_ui.seed_input.value), entries)
	for item: OptionButton in setup_ui.template_selectors: item.disabled = true
	for slot: Array in setup_ui.skill_selectors:
		for item: OptionButton in slot: item.disabled = true
	for item: OptionButton in setup_ui.trait_selectors: item.disabled = true
	setup_ui.start_button.disabled = not errors.is_empty()
	setup_ui.error_label.text = "最终开局配置已显示。共享牌库 12 张；修改请进入构筑编辑。" if errors.is_empty() else "无法开始：" + "\n".join(errors.slice(0, 2))
	setup_ui.catalog_hint_label.text = "当前 Build：%s · 技能 %d / 36 · 特质 %d / 16 · 基础卡 %d / 9" % [builds.get_preset(builds.selected_id()).get("display_name", "未选择"), content_research.unlocked_ids("skills").size(), content_research.unlocked_ids("traits").size(), content_research.unlocked_ids("cards").size()]


func prepare_run(seed_value: int, members: Array) -> bool:
	if not content_research.open() or not builds.open():
		validation_error = content_research.error_message + "\n" + builds.error_message
		setup_ui.error_label.text = validation_error
		return false
	var errors: Array[String] = builds.validate(builds.selected_id())
	if not errors.is_empty():
		validation_error = "\n".join(errors)
		setup_ui.error_label.text = validation_error
		return false
	var preset: Dictionary = builds.get_preset(builds.selected_id())
	var initial: Array = BuildService.Preset.members(preset, meta.store.state.data.kennel_data.get("persistent_dogs", {}))
	if members.size() != initial.size(): validation_error = "组队预览与预设不一致，请重新应用。"; return false
	for slot: int in initial.size():
		if not members[slot] is Member or members[slot].persistent_dog_id != initial[slot].persistent_dog_id or members[slot].template_id != initial[slot].template_id or members[slot].active_skill_ids != initial[slot].active_skill_ids or members[slot].trait_id != initial[slot].trait_id:
			validation_error = "组队预览与预设不一致，请重新应用。"
			setup_ui.error_label.text = validation_error
			return false
	content_access_snapshot = BuildService.Validation.permissions(meta.store.state.data)
	content_access_snapshot["build"] = preset.duplicate(true)
	if content_access_snapshot.has("individual_dogs"):
		var roster: Dictionary = content_access_snapshot.individual_dogs
		content_access_snapshot["missing_dogs"] = {}
		for id: String in roster:
			if roster[id].life_status == "MISSING": content_access_snapshot.missing_dogs[id] = roster[id].duplicate(true)
		content_access_snapshot.individual_dogs = {}
		for member: RefCounted in initial: content_access_snapshot.individual_dogs[member.persistent_dog_id] = roster[member.persistent_dog_id].duplicate(true)
	if not super.prepare_run(seed_value, initial): return false
	build_editor.hide()
	return true


func _return_to_setup(seed_value: int) -> bool:
	var success: bool = super._return_to_setup(seed_value)
	if success: _refresh_build_setup()
	return success
