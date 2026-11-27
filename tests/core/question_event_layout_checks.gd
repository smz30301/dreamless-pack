extends "res://tests/core/art_demo_checks.gd"


func run() -> void:
	open_app(true, true, true, true)
	var started := Adventure.create(2235, party([]), {}, {}, true, true, true)
	var opening := Adventure.apply(started, "starting", {"id": "R06"})
	check(opening.error.is_empty(), "事件面板夹具进入正式路线")
	if not opening.error.is_empty():
		finish()
		return
	for window: Vector2i in [Vector2i(960, 540), Vector2i(1280, 720)]:
		root.size = window
		for event_id: String in ["G02", "G03", "G09", "CH2_05", "CH3_01", "CH3_02", "CH3_05"]:
			var state: Dictionary = opening.payload.duplicate(true)
			var graph: Dictionary = Route.current(state.run.demo)
			var node_id: String = Route.first_kind(graph, "event")
			state.run.demo.active = node_id
			state.run.status = "event"
			graph.nodes[node_id].content = event_id
			app._show_adventure(state)
			await _layout_settle()
			_audit(event_id + " A", window)
			var panel := app.adventure_view
			var labels := panel.find_children("*", "Label", true, false)
			if event_id == "G09":
				check(labels.any(func(label: Label) -> bool: return "20 残响起" in label.text),
					"G09 显示战斗总奖励")
				check(labels.all(func(label: Label) -> bool: return not "实际为文本事件" in label.text and not "G09 候选" in label.text),
					"G09 面板无内部规则文案")
			var row := panel.content.get_child(1) as HBoxContainer
			(row.get_child(1) as Button).pressed.emit()
			await _layout_settle()
			_audit(event_id + " B", window)
			if event_id == "G02":
				var visible_options := panel.find_children("*", "OptionButton", true, false).filter(
					func(option: OptionButton) -> bool: return option.is_visible_in_tree())
				check(visible_options.size() == 2, "G02 B 显示两个目标选择")
	finish()
