extends Control

const Roster = preload("res://run/core_roster.gd")
const BattleView = preload("res://run/core_battle_view.gd")
const Save = preload("res://run/core_save.gd")
const Setup = preload("res://run/core_setup_ui.gd")
const Flow = preload("res://run/core_settlement.gd")
const SettlementView = preload("res://run/core_settlement_view.gd")
const Adventure = preload("res://run/core_adventure.gd")
const AdventureView = preload("res://run/core_adventure_view.gd")
const Catalog = preload("res://run/core_demo_catalog.gd")
const Resolve = preload("res://run/core_resolve.gd")
const Art = preload("res://presentation/demo_art.gd")
const UiKit = preload("res://presentation/ui_kit.gd")
const LAB := "res://scenes/prototype_battlefield_lab.tscn"
const SANDBOX := "res://scenes/enemy_sandbox.tscn"

var roster := Roster.new()
var screen: VBoxContainer
var battle_view: BattleView
var restore_data: Dictionary = {}
var load_error := ""
var setup_ui: Setup
var background: ColorRect
var cover := TextureRect.new()
var scrim := TextureRect.new()
var setup_theme: Theme
var confirmation: ColorRect
var prior_focus: Control
var pending_start := false
var pending_seed := 0
var pending_ids: Array = []
var pending_kits: Array = []
var run: Dictionary
var revision := ""
var settlement_data: Dictionary
var pending_result: Dictionary
var settlement_view: SettlementView
var adventure_view: AdventureView
var adventure_data: Dictionary
var demo_enabled := true
var p3_enabled := true
var ecology_enabled := true
var spatial_enabled := true


func _ready() -> void:
	get_tree().auto_accept_quit = false
	setup_theme = Art.skin()
	theme = setup_theme
	background = ColorRect.new()
	background.color = Art.BACKGROUND
	background.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(background)
	background.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	cover.texture = Art.texture("scenery", "gate")
	cover.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	cover.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	cover.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	cover.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(cover)
	cover.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var wash := Gradient.new()
	wash.colors = PackedColorArray([Color(0.02, 0.016, 0.024, 0.72),
		Color(0.02, 0.016, 0.024, 0.28), Color(0.02, 0.016, 0.024, 0.20),
		Color(0.02, 0.016, 0.024, 0.80)])
	wash.offsets = PackedFloat32Array([0.0, 0.30, 0.62, 1.0])
	var wash_texture := GradientTexture2D.new()
	wash_texture.gradient = wash
	wash_texture.width = 8
	wash_texture.height = 512
	wash_texture.fill_from = Vector2.ZERO
	wash_texture.fill_to = Vector2.DOWN
	scrim.texture = wash_texture
	scrim.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	scrim.stretch_mode = TextureRect.STRETCH_SCALE
	scrim.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(scrim)
	scrim.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	load_error = roster.load_definitions()
	if demo_enabled and load_error.is_empty():
		load_error = Catalog.validate()
	if demo_enabled and load_error.is_empty():
		load_error = Resolve.validate()
	if demo_enabled and ecology_enabled and load_error.is_empty():
		load_error = Catalog.Ecology.validate(Catalog.arenas())
	if demo_enabled and ecology_enabled and spatial_enabled and load_error.is_empty():
		load_error = Catalog.Maps.validate(Catalog.arenas().maps)
	show_home()


func _page(opening: bool = false) -> VBoxContainer:
	battle_view = null
	setup_ui = null
	settlement_view = null
	adventure_view = null
	cover.hide()
	scrim.hide()
	if is_instance_valid(screen):
		var old := screen.get_parent()
		remove_child(old)
		old.queue_free()
	var margin := MarginContainer.new()
	for side in ["left", "top", "right", "bottom"]:
		var inset := (UiKit.PAGE_MARGIN_X if side in ["left", "right"] else UiKit.PAGE_MARGIN_Y) if opening else 20
		margin.add_theme_constant_override("margin_" + side, inset)
	add_child(margin)
	margin.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	screen = VBoxContainer.new()
	if opening:
		screen.theme = setup_theme
	screen.add_theme_constant_override("separation", 12)
	margin.add_child(screen)
	return screen


func _headline(value: String, subtitle: String = "") -> void:
	var line := UiKit.heading(screen, value, UiKit.TYPE_H2)
	line.add_theme_color_override("font_color", Art.CREAM)
	if not subtitle.is_empty():
		UiKit.muted(screen, subtitle)


func _button(parent: Control, label: String, callback: Callable, kind: String = "secondary") -> Button:
	var button := Button.new()
	button.name = label.replace(" ", "_")
	button.text = label
	button.custom_minimum_size.y = UiKit.CONTROL_HEIGHT
	button.pressed.connect(callback)
	UiKit.style_button(button, kind)
	parent.add_child(button)
	return button


func show_home(notice: String = "") -> void:
	_page(true)
	cover.show()
	scrim.show()

	var viewport := get_viewport_rect().size
	var top_air := Control.new()
	top_air.custom_minimum_size.y = maxf(40.0, viewport.y * 0.09)
	top_air.mouse_filter = MOUSE_FILTER_IGNORE
	screen.add_child(top_air)

	var center_row := HBoxContainer.new()
	center_row.alignment = BoxContainer.ALIGNMENT_CENTER
	center_row.size_flags_horizontal = SIZE_EXPAND_FILL
	screen.add_child(center_row)
	var column := VBoxContainer.new()
	column.custom_minimum_size.x = minf(520.0, viewport.x - UiKit.PAGE_MARGIN_X * 2)
	column.add_theme_constant_override("separation", 0)
	center_row.add_child(column)

	var game_title := String(ProjectSettings.get_setting("application/config/name")).split(" / ", false)
	var title := UiKit.heading(column, game_title[0], 64 if viewport.y >= 640.0 else 54)
	title.name = "GameTitle"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_color_override("font_shadow_color", Color(0.10, 0.05, 0.04, 0.9))
	title.add_theme_constant_override("shadow_offset_y", 4)
	var english := UiKit.heading(column, game_title[1], 24 if viewport.y >= 640.0 else 20)
	english.name = "EnglishGameTitle"
	english.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	var saved := Save.read()
	restore_data = saved.payload
	for message: String in [load_error, saved.error, notice]:
		if not message.is_empty():
			push_warning(message)
	UiKit.spacer(column, 26)
	var menu := VBoxContainer.new()
	menu.custom_minimum_size.x = minf(360.0, column.custom_minimum_size.x)
	menu.size_flags_horizontal = SIZE_SHRINK_CENTER
	menu.add_theme_constant_override("separation", 10)
	column.add_child(menu)
	var first: Button
	if not restore_data.is_empty() and load_error.is_empty():
		first = _button(menu, "继续核心战役", _resume, "primary")
		_button(menu, "新游戏", show_team, "ghost")
	else:
		first = _button(menu, "新游戏", show_team, "primary")
	first.disabled = not load_error.is_empty()
	if demo_enabled and restore_data.get("run", {}).has("profile"):
		_button(menu, "冒险档案", _open_profile, "ghost")
	var quit := _button(menu, "退出游戏", _quit, "ghost")
	for button: Node in menu.get_children():
		if button is Button:
			button.alignment = HORIZONTAL_ALIGNMENT_CENTER

	if not first.disabled:
		first.grab_focus()

func show_team() -> void:
	_page(true)
	setup_ui = Setup.new()
	setup_ui.departure.p3_enabled = p3_enabled and demo_enabled
	setup_ui.roster = roster
	setup_ui.size_flags_vertical = SIZE_EXPAND_FILL
	setup_ui.return_requested.connect(show_home)
	setup_ui.launch_requested.connect(_request_new_run)
	screen.add_child(setup_ui)


func _request_new_run(seed_value: int, ids: Array, kits: Array) -> void:
	pending_seed = seed_value
	pending_ids = ids
	pending_kits = kits
	if FileAccess.file_exists(Save.PATH):
		pending_start = true
		_ask("开始新的核心战役", "开始后将替换现有核心战役进度。", true)
	else:
		_launch_departure()


func _launch_departure() -> void:
	var latest := Setup.Departure.new()
	latest.p3_enabled = p3_enabled and demo_enabled
	var error := latest.open()
	if not error.is_empty():
		setup_ui.display_error(error)
		return
	var result := latest.build_members(pending_ids, pending_kits)
	if not String(result.error).is_empty():
		setup_ui.display_error(result.error)
		return
	var breeds: Array = result.members.map(func(member: Dictionary) -> String: return member.breed)
	if not demo_enabled:
		_start(breeds, pending_seed, {}, result.members)
		return
	var saved := Save.read()
	if not String(saved.error).is_empty():
		setup_ui.display_error(saved.error)
		return
	revision = saved.revision
	var candidate := Adventure.create(pending_seed, result.members, Save.fallen_dogs(saved.payload), saved.payload,
		p3_enabled, ecology_enabled, spatial_enabled)
	if candidate.is_empty():
		setup_ui.display_error("无法为该 Seed 生成符合规则的路线，请更换 Seed。")
		return
	if _persist(candidate) != OK:
		setup_ui.display_error("无法保存新冒险。")
		return
	_show_adventure(candidate)


func _resume() -> void:
	var saved := Save.read()
	if not String(saved.error).is_empty() or saved.payload.is_empty():
		show_home(saved.error)
		return
	revision = saved.revision
	if saved.payload.has("settlement"):
		settlement_data = saved.payload
		_show_settlement(settlement_data)
	elif saved.payload.get("run", {}).has("demo"):
		_dispatch(saved.payload)
	else:
		_start(saved.payload.team, int(saved.payload.seed), saved.payload)


func _dispatch(data: Dictionary, panel: String = "", sku: String = "") -> void:
	match data.run.status:
		"battle_pending": _start(data.team, int(data.seed), {}, data.departure, data, data)
		"battle": _start(data.team, int(data.seed), data, [], {}, data)
		_: _show_adventure(data, panel, sku)


func _show_adventure(data: Dictionary, panel: String = "", sku: String = "") -> void:
	_page(true)
	adventure_data = data
	adventure_view = AdventureView.new()
	adventure_view.inspected_sku = sku
	adventure_view.size_flags_vertical = SIZE_EXPAND_FILL
	adventure_view.action_requested.connect(_adventure_action.bind(adventure_view))
	screen.add_child(adventure_view)
	adventure_view.render(data, panel)


func _open_profile() -> void:
	var saved := Save.read()
	if saved.payload.get("run", {}).has("profile"):
		revision = saved.revision
		_show_adventure(saved.payload, "profile")


func _adventure_action(action: String, args: Dictionary, source: AdventureView) -> void:
	if source != adventure_view:
		return
	if action == "home":
		show_home()
		return
	var response := Adventure.apply(adventure_data, action, args)
	if not String(response.error).is_empty():
		source.display_error(response.error)
		return
	if _persist(response.payload) != OK:
		source.display_error("存档写入失败，本次选择尚未生效。")
		return
	_dispatch(response.payload, source.current_view, source.inspected_sku)


func _start(ids: Array, battle_seed: int, saved: Dictionary = {}, members: Array = [], carry: Dictionary = {},
		demo_data: Dictionary = {}) -> void:
	var legacy := not saved.is_empty() and not saved.has("run")
	if not demo_data.is_empty():
		run = demo_data.run.duplicate(true)
		run.status = "battle"
	elif not carry.is_empty():
		run = Flow.next_battle(carry)
	elif saved.has("run"):
		run = saved.run.duplicate(true)
	else:
		var latest := Save.read()
		if not String(latest.error).is_empty():
			show_home(latest.error)
			return
		revision = latest.revision
		run = Flow.new_run(battle_seed, Save.fallen_dogs(latest.payload))
		if legacy:
			run.encounter.started_at = null
	var tactical := saved.duplicate()
	tactical.erase("run")
	pending_result = {}
	settlement_data = {}
	_page()
	battle_view = BattleView.new()
	if not demo_data.is_empty():
		battle_view.demo_config = Adventure.battle_config(demo_data)
		battle_view.run_seed = int(demo_data.run.seed)
	battle_view.size_flags_vertical = SIZE_EXPAND_FILL
	screen.add_child(battle_view)
	battle_view.battle.finished.connect(_finish_battle)
	var error := battle_view.start(roster, ids, battle_seed, tactical, members, run.encounter, carry)
	if not error.is_empty():
		show_home(error)
		return
	battle_view.return_requested.connect(_return_from_battle)
	battle_view.progress_changed.connect(_progress)
	if legacy and not battle_view.battle.outcome.is_empty():
		_finish_battle(battle_view.battle.result_record(true))
	elif battle_view.battle.outcome.is_empty() and (saved.is_empty() or legacy):
		_progress(battle_view.battle.snapshot())


func _progress(snapshot: Dictionary) -> void:
	var error := _persist(Flow.battle_payload(snapshot, run, battle_view.battle.context))
	battle_view.save_message.visible = error != OK
	if error != OK:
		battle_view.save_message.text = "无法保存进度（%d）。返回前可再次尝试。" % error


func _persist(candidate: Dictionary) -> Error:
	var receipt := Save.store(candidate, revision)
	var error: Error = receipt.error
	if error == OK:
		revision = receipt.revision
		run = candidate.run
	return error


func _finish_battle(result: Dictionary) -> void:
	if result.id != run.encounter.id or run.status != "battle" or not pending_result.is_empty():
		return
	if result.outcome == "victory" and not result.legacy_terminal and run.has("demo"):
		var route: Dictionary = run.demo.routes[str(run.demo.chapter)]
		var active: Dictionary = route.nodes.get(run.demo.active, {})
		if active.get("content", "") == "G09" and active.has("event_encounter"):
			result.sources.append({"id": "event_g09", "label": "牵引绳额外奖励", "condition": "赢得事件战斗",
				"item": "", "kind": "echoes", "amount": Catalog.G09_BONUS_ECHOES})
	pending_result = Flow.battle_payload(battle_view.battle.snapshot(), run, battle_view.battle.context)
	Flow.begin(pending_result, result)
	_save_result()
	_present_result.call_deferred(result.id)


func _save_result() -> Error:
	var error := _persist(pending_result)
	if error == OK:
		settlement_data = pending_result
		pending_result = {}
	return error


func _present_result(id: String) -> void:
	var view := battle_view
	if is_instance_valid(view) and view.board.feedback.playing:
		await view.playback_finished
		if battle_view != view:
			return
	var data := settlement_data if pending_result.is_empty() else pending_result
	if data.get("settlement", {}).get("id") == id:
		_show_settlement(data)


func _show_settlement(data: Dictionary, selected_reward: String = "") -> void:
	_page(true)
	settlement_view = SettlementView.new()
	settlement_view.size_flags_vertical = SIZE_EXPAND_FILL
	settlement_view.action_requested.connect(_settlement_action.bind(settlement_view))
	screen.add_child(settlement_view)
	var needs_save := not pending_result.is_empty()
	settlement_view.render(data, selected_reward, needs_save)
	if needs_save:
		settlement_view.display_error("结算尚未写入存档，请重试保存。")


func _settlement_action(action: String, args: Dictionary, source: SettlementView) -> void:
	if source != settlement_view:
		return
	if action == "retry":
		if not pending_result.is_empty() and _save_result() == OK:
			_show_settlement(settlement_data)
		else:
			source.display_error("仍无法保存，请检查存档目录或关闭另一游戏窗口后重试。")
		return
	if not pending_result.is_empty():
		return
	if action == "home":
		show_home()
		return
	if action == "next":
		if settlement_data.settlement.step == "adventure":
			var carry := settlement_data
			_start(carry.team, int(carry.seed), {}, carry.get("departure", []), carry)
		return
	var result := Flow.apply(settlement_data, action, args)
	if not String(result.error).is_empty():
		source.display_error(result.error)
		return
	var demo_end: bool = result.payload.run.has("demo") and (action == "adventure" or (action == "complete" and result.payload.outcome == "defeat"))
	if demo_end:
		var close_error := Adventure.close_battle(result.payload)
		if not close_error.is_empty():
			source.display_error(close_error)
			return
	var error := _persist(result.payload)
	if error != OK:
		source.display_error("保存失败（%d），本次选择尚未生效。" % error)
		return
	settlement_data = result.payload
	if demo_end:
		_show_adventure(settlement_data)
	elif action == "complete" and settlement_data.outcome == "defeat":
		show_home()
	else:
		_show_settlement(settlement_data, args.get("id", ""))


func _return_from_battle() -> void:
	if not is_instance_valid(battle_view):
		return
	pending_start = false
	_ask("返回主界面", "将保存当前战斗，下次可从这一回合继续。")


func _ask(title: String, explanation: String, focus_cancel: bool = false) -> void:
	if confirmation != null:
		return
	prior_focus = get_viewport().gui_get_focus_owner()
	if is_instance_valid(battle_view):
		battle_view.set_process_input(false)
	if is_instance_valid(setup_ui):
		setup_ui.set_process_unhandled_key_input(false)
	confirmation = ColorRect.new()
	confirmation.z_index = 20
	confirmation.color = Color(0.08, 0.06, 0.08, 0.80)
	confirmation.z_index = 620
	add_child(confirmation)
	confirmation.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var center := CenterContainer.new()
	confirmation.add_child(center)
	center.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	var style := UiKit.flat(UiKit.PANEL, Art.GOLD, 0, 0)
	style.set_content_margin_all(18)
	panel.add_theme_stylebox_override("panel", style)
	center.add_child(panel)
	var box := VBoxContainer.new()
	box.custom_minimum_size.x = 360
	box.add_theme_constant_override("separation", 14)
	panel.add_child(box)
	var heading := Label.new()
	heading.text = title
	heading.add_theme_font_size_override("font_size", 22)
	heading.add_theme_font_override("font", UiKit.bold_font())
	box.add_child(heading)
	var content := Label.new()
	content.text = explanation
	box.add_child(content)
	var row := HBoxContainer.new()
	box.add_child(row)
	var accept := _button(row, "确认", _confirm)
	var cancel := _button(row, "取消", _dismiss)
	for button: Button in [accept, cancel]:
		button.size_flags_horizontal = SIZE_EXPAND_FILL
	var accept_to_cancel := accept.get_path_to(cancel)
	var cancel_to_accept := cancel.get_path_to(accept)
	accept.focus_next = accept_to_cancel
	accept.focus_previous = accept_to_cancel
	cancel.focus_next = cancel_to_accept
	cancel.focus_previous = cancel_to_accept
	(cancel if focus_cancel else accept).grab_focus()


func _dismiss() -> void:
	if confirmation == null:
		return
	confirmation.hide()
	confirmation.queue_free()
	confirmation = null
	if is_instance_valid(battle_view):
		battle_view.set_process_input(true)
	if is_instance_valid(setup_ui):
		setup_ui.set_process_unhandled_key_input(true)
	if is_instance_valid(prior_focus):
		prior_focus.grab_focus()


func _unhandled_key_input(event: InputEvent) -> void:
	if confirmation != null and event.is_action_pressed("ui_cancel"):
		_dismiss()
		get_viewport().set_input_as_handled()


func _confirm() -> void:
	_dismiss()
	if pending_start:
		pending_start = false
		_launch_departure()
	elif is_instance_valid(battle_view):
		var error := _save_active_battle()
		if error == OK:
			show_home()
		else:
			battle_view.save_message.show()
			battle_view.save_message.text = "保存失败（%d），当前战斗仍可操作。" % error


func show_tools() -> void:
	_page()
	_headline("开发工具")
	_button(screen, "Battlefield Lab", _open_tool.bind(LAB)).grab_focus()
	_button(screen, "Enemy Sandbox", _open_tool.bind(SANDBOX))
	_button(screen, "返回主界面", show_home)


func _open_tool(path: String) -> void:
	var packed := load(path) as PackedScene
	if packed == null:
		show_home("开发工具无法加载。")
		return
	_page()
	_button(screen, "返回开发工具", show_tools).grab_focus()
	var container := Control.new()
	container.size_flags_vertical = SIZE_EXPAND_FILL
	container.clip_contents = true
	screen.add_child(container)
	var tool := packed.instantiate()
	container.add_child(tool)
	if tool is Control:
		tool.set_anchors_and_offsets_preset(PRESET_FULL_RECT)


func _quit() -> void:
	if not pending_result.is_empty() and _save_result() != OK:
		if is_instance_valid(settlement_view):
			settlement_view.display_error("结算尚未保存。请检查存档目录，保留当前窗口重试。")
		return
	if is_instance_valid(battle_view) and _save_active_battle() != OK:
		battle_view.save_message.show()
		battle_view.save_message.text = "保存失败。请保留当前窗口并检查存档目录。"
		return
	get_tree().quit()


func _save_active_battle() -> Error:
	if not battle_view.battle.outcome.is_empty():
		return OK
	return _persist(Flow.battle_payload(battle_view.battle.snapshot(), run, battle_view.battle.context))


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and is_inside_tree():
		_quit()
