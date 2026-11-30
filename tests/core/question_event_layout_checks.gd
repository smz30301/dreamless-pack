extends "res://tests/core/art_demo_checks.gd"


func run() -> void:
	open_app(true, true, true, true)
	var started := Adventure.create(2235, party([]), {}, {}, true, true, true)
	var opening := Adventure.apply(started, "starting", {"id": "R06"})
	check(opening.error.is_empty(), "事件面板夹具进入正式路线")
	if not opening.error.is_empty():
		finish()
		return
	var definitions: Dictionary = Catalog.content().events
	for window: Vector2i in [Vector2i(960, 540), Vector2i(1280, 720)]:
		root.size = window
		for event_id: String in definitions:
			var state: Dictionary = opening.payload.duplicate(true)
			var graph: Dictionary = Route.current(state.run.demo)
			var node_id: String = Route.first_kind(graph, "event")
			state.run.demo.active = node_id
			state.run.status = "event"
			state.run.echoes = 100
			graph.nodes[node_id].content = event_id
			app._show_adventure(state)
			await _layout_settle()
			_audit(event_id, window)
			var panel := app.adventure_view
			var row := panel.content.get_child(1) as HBoxContainer
			check(row.get_child_count() == 2 and panel.find_children("*", "CheckButton", true, false).is_empty(),
				event_id + " 同时摆出两张卡且没有确认开关")
			var labels := row.find_children("*", "Label", true, false)
			check(labels.size() == 2 and labels.all(func(label: Label) -> bool:
				var forbidden := ["条件：", "代价：", "收益：", "提示：", "期望"]
				return label.text.begins_with("付出 · ") and label.text.contains("\n得到 · ") \
					and not forbidden.any(func(word: String) -> bool: return word in label.text)),
				event_id + " 卡内只显示付出和所得")
			if event_id in ["G05", "G09", "CH3_01"]:
				await capture("event-%s-%d" % [event_id, window.x])
			if event_id == "G09":
				check(labels[0].text.contains("胜利得 24 残响"), "G09 显示当前普通战与额外奖励之和")
			if event_id == "G02":
				var visible_options := row.get_child(1).find_children("*", "OptionButton", true, false).filter(
					func(option: OptionButton) -> bool: return option.is_visible_in_tree())
				check(visible_options.size() == 2, "G02 B 显示两个目标选择")
			if event_id == "G05":
				var actions := []
				panel.action_requested.disconnect(app._adventure_action.bind(panel))
				panel.action_requested.connect(func(action: String, args: Dictionary) -> void: actions.append([action, args]))
				var button: Button = row.get_child(0).get_child(0).get_child(-1)
				check(not button.disabled, "残响足够时可直接选择开柜")
				button.pressed.emit()
				check(actions.size() == 1 and actions[0][0] == "event"
					and Adventure.apply(state, "event", actions[0][1]).error.is_empty(), "点击选项直接结算，无第二次确认")
	finish()
