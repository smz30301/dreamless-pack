extends VBoxContainer

signal action_requested(action: String, args: Dictionary)

const Adventure = preload("res://run/core_adventure.gd")
const Special = preload("res://run/core_special_adventure.gd")
const Specials = preload("res://run/core_special_catalog.gd")
const Catalog = preload("res://run/core_demo_catalog.gd")
const Route = preload("res://run/core_route.gd")
const Canvas = preload("res://run/core_route_canvas.gd")
const Loot = preload("res://run/core_loot.gd")
const Recruitment = preload("res://run/core_recruitment.gd")
const Inventory = preload("res://run/core_inventory.gd")
const RelicChoice = preload("res://run/core_relic_choice_view.gd")
const Relics = preload("res://run/core_relics.gd")
const Shop = preload("res://run/core_shop.gd")
const Profile = preload("res://run/core_profile.gd")
const Progression = preload("res://run/core_progression.gd")
const Questions = preload("res://run/core_question_events.gd")
const Status = preload("res://run/core_status.gd")
const Art = preload("res://presentation/demo_art.gd")
const UiKit = preload("res://presentation/ui_kit.gd")
const MUTED := Art.MUTED
const ACCENT := Art.GOLD
const WARNING := Art.WARNING

var data: Dictionary
var demo: Dictionary
var content: VBoxContainer
var footer: HBoxContainer
var feedback: Label
var relic_choice: RelicChoice
var current_view := ""
var inspected_sku := ""
var node_cta: Button
var node_cta_id := ""
var route_fixed := false


func render(state: Dictionary, panel: String = "") -> void:
	data = state
	demo = data.run.demo
	_open(panel)


func _open(panel: String = "") -> void:
	current_view = panel
	for node: Node in get_children():
		remove_child(node)
		node.queue_free()
	add_theme_constant_override("separation", 9)
	relic_choice = null
	var stage: String = data.run.status
	if stage == "starting" and panel.is_empty():
		relic_choice = RelicChoice.new()
		add_child(relic_choice)
		relic_choice.chosen.connect(func(id: String, _target: int) -> void: _send("starting", {"id": id}))
		relic_choice.render(data, demo.starting)
		return
	var heading: String = {"starting": "选择起始遗物", "route": "冒险路线", "shop": "章节商店", "event": "事件",
		"camp": "营地", "chest": "宝箱", "boundary": "章末撤离", "ended": "冒险结算"}.get(stage, "")
	if not panel.is_empty():
		heading = {"pack": "九格背包", "relics": "已持有遗物", "profile": "核心冒险档案"}[panel]
	var header := HBoxContainer.new()
	header.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(header)
	var title_col := VBoxContainer.new()
	title_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_col.add_theme_constant_override("separation", 1)
	header.add_child(title_col)
	var context := "核心战役" if panel == "profile" else "第 %d 章 · %s" % [demo.chapter, Route.current(demo).name]
	UiKit.kicker(title_col, context)
	UiKit.heading(title_col, heading, UiKit.TYPE_H2)
	if panel != "profile" and stage != "ended":
		var chips := HBoxContainer.new()
		chips.alignment = BoxContainer.ALIGNMENT_END
		chips.add_theme_constant_override("separation", 8)
		header.add_child(chips)
		UiKit.pill(chips, "Seed %d" % data.run.seed, UiKit.MUTED)
		UiKit.pill(chips, "残响 %d" % data.run.echoes, UiKit.GOLD)
		UiKit.pill(chips, "背包 %d / 9" % _occupied(), UiKit.CREAM)
	var rule := ColorRect.new()
	rule.color = Color("4a3a35")
	rule.custom_minimum_size.y = 1
	add_child(rule)
	route_fixed = stage == "route" and panel.is_empty()
	node_cta = null
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED if route_fixed else ScrollContainer.SCROLL_MODE_AUTO
	scroll.size_flags_vertical = SIZE_EXPAND_FILL
	scroll.follow_focus = true
	add_child(scroll)
	content = VBoxContainer.new()
	content.size_flags_horizontal = SIZE_EXPAND_FILL
	if route_fixed:
		content.size_flags_vertical = SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation", 9)
	scroll.add_child(content)
	feedback = _label(self, "", 15, WARNING)
	feedback.hide()
	footer = HBoxContainer.new()
	footer.add_theme_constant_override("separation", 8)
	add_child(footer)
	match panel:
		"pack": _pack()
		"relics": _relics()
		"profile": _profile()
		_:
			match stage:
				"route": _route()
				"shop": _shop()
				"event": _event()
				"camp": _camp()
				"chest": _chest()
				"boundary": _boundary()
				"ended": _ended()
	if panel in ["pack", "relics"]:
		_button(footer, "返回当前页面", _open.bind(""))
	elif panel == "profile":
		_button(footer, "返回主界面", _send.bind("home"))
	else:
		if stage in Adventure.EXPLORE:
			_button(footer, "背包", _open.bind("pack"))
			_button(footer, "遗物", _open.bind("relics"))
		_button(footer, "返回主界面", _send.bind("home"))
	if get_viewport().gui_get_focus_owner() == null:
		for control: Node in find_children("*", "Button", true, false):
			if not control.disabled and control.is_visible_in_tree():
				control.grab_focus()
				break


func display_error(error: String) -> void:
	if relic_choice != null:
		relic_choice.display_error(error)
		return
	feedback.text = error
	feedback.visible = not error.is_empty()


func _route() -> void:
	UiKit.label(content, _team_line(), UiKit.TYPE_SMALL, UiKit.MUTED)
	var current: Dictionary = Route.current(demo).nodes.get(demo.current, {})
	var status_row := HBoxContainer.new()
	status_row.add_theme_constant_override("separation", 8)
	content.add_child(status_row)
	UiKit.pill(status_row, "当前位置 · " + ("章节入口" if current.is_empty() else Route.describe(current)), UiKit.CREAM)
	var spread := Route.difficulty(Route.current(demo))
	if int(spread.get("count", 0)) > 0:
		UiKit.pill(status_row, "难度 %+d ~ %+d" % [spread.min, spread.max], UiKit.GOLD)
		UiKit.pill(status_row, "%d 条可达路线" % int(spread.count), UiKit.MUTED)
	if not demo.notice.is_empty():
		UiKit.label(content, demo.notice, UiKit.TYPE_SMALL, UiKit.WARNING)
	var split := HBoxContainer.new()
	split.size_flags_vertical = SIZE_EXPAND_FILL
	split.add_theme_constant_override("separation", 12)
	content.add_child(split)
	var map_scroll := ScrollContainer.new()
	map_scroll.size_flags_horizontal = SIZE_EXPAND_FILL
	map_scroll.size_flags_vertical = SIZE_EXPAND_FILL
	map_scroll.custom_minimum_size = Vector2(500, 300)
	map_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	map_scroll.follow_focus = true
	var map_frame := PanelContainer.new()
	map_frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	map_frame.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var frame_style := UiKit.flat(UiKit.PANEL_SUNK, UiKit.BORDER, 0, 0)
	frame_style.set_content_margin_all(6)
	map_frame.add_theme_stylebox_override("panel", frame_style)
	split.add_child(map_frame)
	map_frame.add_child(map_scroll)
	var canvas := Canvas.new()
	canvas.size_flags_horizontal = SIZE_EXPAND_FILL
	map_scroll.add_child(canvas)
	canvas.configure(demo)
	var side := VBoxContainer.new()
	side.custom_minimum_size.x = 350
	side.size_flags_vertical = SIZE_EXPAND_FILL
	side.add_theme_constant_override("separation", 9)
	split.add_child(side)
	var detail_scroll := ScrollContainer.new()
	detail_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	detail_scroll.size_flags_vertical = SIZE_EXPAND_FILL
	detail_scroll.follow_focus = true
	side.add_child(detail_scroll)
	var detail := _panel(detail_scroll, "下一节点")
	canvas.inspected.connect(_node_detail.bind(detail))
	node_cta = _button(side, "进入节点", func() -> void: _send("enter", {"id": node_cta_id}))
	node_cta.theme_type_variation = "PrimaryButton"
	var reach := Route.reachable(demo)
	if not reach.is_empty():
		_node_detail(reach[0], detail)
	if demo.has("p3"):
		var carter := Special.carter(data)
		if not carter.is_empty():
			var names := PackedStringArray()
			var seen := {}
			var lookahead: Array = reach.duplicate()
			var nodes: Dictionary = Route.current(demo).nodes
			for depth in (2 if demo.p3.growth.get(carter) == 1 else 1):
				var next: Array = []
				for id: String in lookahead:
					for child: String in nodes[id].next:
						if seen.has(child):
							continue
						seen[child] = true
						var item: Dictionary = nodes[child]
						var name_text := Route.describe(item)
						if item.has("recruit"):
							name_text += " · " + String(Specials.roster().roles[item.recruit].name)
						names.append(name_text)
						next.append(child)
				lookahead = next
			if not names.is_empty():
				_label(side, "卡特勘察 · " + "、".join(names), 15, ACCENT)
	if Route.entry_kind(current) == "shop":
		_button(footer, "重返本章商店", _send.bind("reopen_shop"))


func _node_detail(id: String, detail: VBoxContainer) -> void:
	_clear(detail)
	var node: Dictionary = Route.current(demo).nodes[id]
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	detail.add_child(head)
	var badge := TextureRect.new()
	badge.texture = Art.icon(node.kind)
	badge.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	badge.custom_minimum_size = Vector2(28, 28)
	badge.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	head.add_child(badge)
	var node_title := UiKit.heading(head, Route.describe(node), 24)
	node_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var tags := HBoxContainer.new()
	tags.add_theme_constant_override("separation", 6)
	detail.add_child(tags)
	UiKit.pill(tags, Route.NAMES[node.kind], UiKit.GOLD)
	if node.kind in Route.WEIGHTS and int(Route.WEIGHTS[node.kind]) != 0:
		UiKit.pill(tags, "难度 %+d" % int(Route.WEIGHTS[node.kind]), UiKit.MUTED)
	if node.kind == "chest":
		UiKit.label(detail, "开启可获得 %d 残响。" % node.reward, UiKit.TYPE_SMALL, UiKit.MUTED)
	if node.kind == "camp":
		UiKit.label(detail, "路线补给点：包扎、安抚或处理流血。每处营地每章只能休整一次。", UiKit.TYPE_SMALL, UiKit.MUTED)
	if node.kind == "event" and str(node.content).begins_with("E") and node.get("sub", "") == "battle":
		UiKit.pill(tags, "可能转入战斗", UiKit.WARNING)
	elif node.kind == "event" and str(node.content).begins_with("E") and node.get("sub", "") == "shop":
		UiKit.pill(tags, "可能通向商店", UiKit.WARNING)
	var encounter := Catalog.encounter(node.content)
	if not encounter.is_empty():
		if demo.has("p5") and not Catalog.is_fixed_map(encounter.map):
			var spatial := Catalog.Maps.profile(encounter.map, int(node.seed))
			var map_data: Dictionary = Catalog.Maps.data().maps[encounter.map]
			var variant: Dictionary = map_data.variants[spatial.layout]
			UiKit.section_label(detail, "战场")
			_label(detail, "%s · %s\n%s" % [map_data.shape, variant.name, variant.note], 15, ACCENT)
		var enemies: Array = encounter.enemies.map(func(enemy: String) -> String: return Catalog.enemy_spec(enemy)[0])
		var threat := 0
		for enemy: String in encounter.enemies:
			threat += int(Catalog.enemy_spec(enemy)[7])
		var map := Catalog.battle_map(encounter.map)
		UiKit.section_label(detail, "敌情")
		var enemy_row := HBoxContainer.new()
		enemy_row.add_theme_constant_override("separation", 6)
		detail.add_child(enemy_row)
		UiKit.pill(enemy_row, "威胁 %d" % threat, UiKit.DANGER)
		UiKit.pill(enemy_row, "%d 名敌人" % encounter.enemies.size(), UiKit.MUTED)
		_label(detail, "%s\n%s" % ["、".join(enemies), map.description], 15, MUTED)
		if demo.has("p4"):
			var ecology: Dictionary = Catalog.Ecology.data().maps.get(encounter.map, {})
			if not ecology.is_empty():
				UiKit.section_label(detail, "生态")
				_label(detail, "%s · %s" % [ecology.theme, ecology.tactics], 15, MUTED)
			if not String(encounter.get("link", "")).is_empty():
				var relation: Dictionary = Catalog.Ecology.data().relations[encounter.link]
				_label(detail, "协同 %s · %s" % [relation.name, relation.counter], 15, ACCENT)
			UiKit.section_label(detail, "应对")
			for enemy: String in encounter.enemies:
				var card := Catalog.Ecology.enemy(enemy)
				if card.has("counter"):
					_label(detail, "%s · %s" % [card.name, card.counter], 15, MUTED)
		if demo.scout:
			_label(detail, "侧道侦察 · 敌人部署 %s" % str(map.enemies.slice(0, enemies.size())), 15, ACCENT)
	elif node.kind == "event":
		UiKit.section_label(detail, "事件")
		_label(detail, Special.event_definition(data, node).story if str(node.content).begins_with("E") else "进入后查看事件。")
	node_cta_id = id
	if is_instance_valid(node_cta):
		node_cta.text = "进入 " + Route.describe(node)
		node_cta.icon = Art.icon(node.kind)
		node_cta.disabled = false
	if demo.has("p3") and node.kind == "battle" and Special.rerolls_left(data) > 0:
		var args := {"id": id}
		var button := _button(detail, "卡特免费重选 · 本章剩余 %d 次" % Special.rerolls_left(data), _send.bind("reroll", args))
		button.theme_type_variation = "GhostButton"
		_preview_action(button, _label(detail, "", 14, MUTED), "reroll", args)


func _pack() -> void:
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 14)
	content.add_child(columns)
	var left := _panel(columns, "背包格")
	var detail := _panel(columns, "物品详情")
	var slots := GridContainer.new()
	slots.columns = 3
	left.add_child(slots)
	for i in data.backpack.size():
		var row: Dictionary = data.backpack[i]
		var label := "%d  空" % (i + 1)
		if not row.is_empty():
			label = "%s\n%d/%d" % [Loot.item_name(row.id), row.count, Loot.stack_limit(row.id)]
		var button := _button(slots, label, _item_detail.bind(detail, i))
		button.custom_minimum_size = Vector2(118, 56)
		button.disabled = row.is_empty()
		if not row.is_empty():
			button.icon = Art.icon(row.id)
			button.tooltip_text = Loot.item_description(row.id, int(Specials.balance().healing_floor) if demo.has("p3") else 2)
	for i in data.backpack.size():
		if not data.backpack[i].is_empty():
			_item_detail(detail, i)
			return
	_label(detail, "当前背包为空。", 16, MUTED)


func _item_detail(detail: VBoxContainer, index: int) -> void:
	_clear(detail)
	var id: String = data.backpack[index].id
	var collectible: bool = Loot.COLLECTIBLES.has(id)
	_label(detail, Loot.item_name(id) + (" · 收藏品" if collectible else " · 消耗品"), 21, ACCENT)
	_label(detail, Loot.item_description(id, int(Specials.balance().healing_floor) if demo.has("p3") else 2))
	if not collectible:
		var target := _targets(detail)
		var effect := OptionButton.new()
		if id == "cleanser":
			detail.add_child(effect)
			for state: String in Inventory.CLEANSE:
				effect.add_item(Status.CORE_DEFINITIONS[state])
				effect.set_item_metadata(effect.item_count - 1, state)
		else:
			effect.free()
			effect = null
		var use_args := func() -> Dictionary:
			return {"slot": index, "target": target.get_selected_id(), "cleanse": _meta(effect) if effect != null else ""}
		var use_button := _button(detail, "确认使用一件", func() -> void: _send("use_item", use_args.call()))
		var use_notice := _label(detail, "", 14, MUTED)
		var update_use := func(_index: int = 0) -> void:
			_preview_action(use_button, use_notice, "use_item", use_args.call())
		target.item_selected.connect(update_use)
		if effect != null:
			effect.item_selected.connect(update_use)
		update_use.call()
	var move := _pack_slots(detail, "选择目标格", index)
	var transfer := _button(detail, "移动 / 合并 / 交换", func() -> void:
		_send("move_item", {"slot": index, "target": move.get_selected_id()}))
	transfer.disabled = true
	move.item_selected.connect(func(_index: int) -> void: transfer.disabled = move.get_selected_id() == 9)
	var confirm := CheckButton.new()
	confirm.text = "确认丢弃一件"
	detail.add_child(confirm)
	var discard := _button(detail, "丢弃", func() -> void: _send("discard_item", {"slot": index, "confirmed": confirm.button_pressed}))
	discard.disabled = true
	confirm.toggled.connect(func(value: bool) -> void: discard.disabled = not value)
	if data.run.status == "shop" and Loot.COLLECTIBLE_SALE.has(id):
		_button(detail, "出售 · +%d 残响" % Loot.COLLECTIBLE_SALE[id], _send.bind("sell", {"slot": index}))


func _relics() -> void:
	if demo.relics.is_empty():
		_label(content, "当前没有遗物。")
	for relic: Dictionary in demo.relics:
		var row := Relics.definition(relic.id)
		var line := "%s · %s · %s" % [row[0], row[1], row[2]]
		if relic.disabled:
			line += " · 已失效"
		elif not String(relic.owner).is_empty():
			for member: Dictionary in data.departure:
				if member.id == relic.owner:
					line += " · " + member.name
		var panel := _panel(content, line, relic.id)
		_label(panel, row[5], 16, WARNING if row[2] == "诅咒" else MUTED)


func _shop() -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 9)
	content.add_child(row)
	var detail := _panel(content, "购买详情", "shop")
	var stock: Dictionary = demo.shops[demo.active]
	var first := ""
	for id: String in stock.merchants:
		var merchant: Dictionary = Catalog.content().merchants[id]
		var column := _panel(row, merchant.name, {"provision": "ration", "tutor": "book", "smith": "S09", "scavenger": "start"}.get(id, "shop"))
		for sku: String in merchant.stock:
			var spec: Array = Catalog.content().shop[sku]
			var sold: bool = stock.stock[sku] == 0
			var headline := "%s  ·  %s" % [spec[0], "售完" if sold else "%d 残响" % Shop.price(data, sku)]
			var button := _button(column, headline, _shop_detail.bind(detail, sku))
			button.icon = Art.icon(sku)
			button.disabled = sold
			if (first.is_empty() or sku == inspected_sku) and not sold:
				first = sku
	if not first.is_empty():
		_shop_detail(detail, first)
	_button(footer, "返回路线", _send.bind("leave"))


func _shop_detail(detail: VBoxContainer, id: String) -> void:
	inspected_sku = id
	_clear(detail)
	var spec: Array = Catalog.content().shop[id]
	_label(detail, spec[0], 21, ACCENT)
	var shop: Dictionary = demo.shops[demo.active]
	var type: String = spec[2]
	if type == "relic":
		_label(detail, Relics.definition(shop.relics[id])[5], 16, MUTED)
	elif type in ["item", "heal", "calm"]:
		_label(detail, {"item": "占一格或加入已有堆叠。", "heal": "回复目标 50% 最大生命（向上取整）。",
			"calm": "目标压力降低最多 15。"}[type])
	var target := _targets(detail)
	target.visible = type not in ["item"] and (type != "relic" or Relics.definition(shop.relics[id])[1] == "赋能")
	var slot := OptionButton.new()
	if type in ["lesson", "upgrade"]:
		detail.add_child(slot)
		for i in ([1, 2] if type == "lesson" else [0, 1, 2]):
			slot.add_item("技能槽 " + "QWE"[i], i)
	else:
		slot.free()
		slot = null
	var skills := OptionButton.new()
	if type == "lesson":
		detail.add_child(skills)
	else:
		skills.free()
		skills = null
	var extra := _label(detail, "", 15, MUTED)
	var purchase := _button(detail, "确认购买", func() -> void:
		_send("buy", {"id": id, "target": target.get_selected_id(), "slot": slot.get_selected_id() if slot != null else -1,
			"skill": _meta(skills) if skills != null else "", "confirmed": true}))
	var update := func(_unused: int = 0) -> void:
		var index := target.get_selected_id()
		var position := slot.get_selected_id() if slot != null else -1
		var text := "%d 残响" % Shop.price(data, id, index)
		if skills != null:
			skills.clear()
			for skill_id: String in Progression.offers(data, shop.lesson, spec[3], index, position):
				skills.add_item(Progression.skill(skill_id).display_name)
				skills.set_item_metadata(skills.item_count - 1, skill_id)
			if skills.item_count > 0:
				skills.select(0)
			else:
				text += " · 当前槽位的合法候选不足三项"
			if index >= 0 and position >= 0:
				text += " · 替换 " + Progression.skill(data.departure[index].skills[position]).display_name
		elif type == "upgrade" and index >= 0 and position >= 0:
			var skill_id: String = data.departure[index].skills[position]
			text += " · %s · %s" % [Progression.skill(skill_id).display_name, Progression.upgrade_text(spec[3], skill_id)]
		var check := data.duplicate(true)
		var reason := Shop.buy(check, {"id": id, "target": index, "slot": position,
			"skill": _meta(skills) if skills != null else "", "confirmed": true})
		extra.text = text + ("\n" + reason if not reason.is_empty() else "")
		purchase.disabled = not reason.is_empty()
	target.item_selected.connect(update)
	if slot != null:
		slot.item_selected.connect(update)
	update.call()


func _event() -> void:
	var node := Adventure.node(data)
	var event := Special.event_definition(data, node)
	var legend := _panel(content, event.name, String(node.get("content", "event")))
	_label(legend, event.story, 16, MUTED)
	var detail := _panel(content, "选择与代价")
	var row := HBoxContainer.new()
	content.add_child(row)
	content.move_child(row, 1)
	for i in event.choices.size():
		_button(row, event.choices[i][0], _event_detail.bind(detail, event.choices[i], i))
	_event_detail(detail, event.choices[0], 0)
	_button(footer, "离开事件", _send.bind("event", {"choice": -1}))


func _event_detail(panel: VBoxContainer, spec: Array, index: int) -> void:
	_clear(panel)
	_label(panel, spec[0], 21, ACCENT)
	_label(panel, spec[1])
	var event_id: String = Adventure.node(data).content
	if event_id == "G09" and index == 0:
		var offered := Questions._g09_candidate(data, Adventure.node(data))
		if not offered.is_empty():
			var formation := Catalog.encounter(offered)
			_label(panel, "普通威胁 · %d 名敌人 · 胜利 20 残响起，战场掉落另计。" % formation.enemies.size(), 16, ACCENT)
	var target := _targets(panel)
	var question: bool = spec[2] == "question"
	var no_target := event_id in ["G01", "G05", "G09", "G10", "CH1_04"] or (event_id == "CH3_01" and index == 1) or (event_id == "CH3_04" and index == 0) or (event_id == "CH2_03" and index == 0)
	target.visible = (question and not no_target) or spec[2] in ["scout", "bloody_relic", "chain", "mirror"] or spec[3] == "MAGNET"
	var target2 := _targets(panel)
	target2.visible = question and ((event_id in ["G02", "G07", "G08", "CH2_05", "CH3_04"] and index == 1) or (event_id == "CH3_05" and index == 0))
	if event_id == "G02" and index == 1 and target2.item_count > 1:
		target2.select(1)
	var skill_slot := OptionButton.new()
	panel.add_child(skill_slot)
	skill_slot.visible = question and ((event_id in ["G03", "G08"] and index == 0) or event_id == "CH2_04")
	for i in [0, 1, 2]: skill_slot.add_item("技能槽 %d" % i, i)
	var category := OptionButton.new()
	panel.add_child(category)
	category.visible = question and event_id == "G03" and index == 0
	for key in ["offense", "response", "synergy"]:
		category.add_item({"offense": "进攻", "response": "应对", "synergy": "配合"}[key])
		category.set_item_metadata(category.item_count - 1, key)
	var seats := OptionButton.new()
	panel.add_child(seats)
	seats.visible = spec[2] in ["recruit", "p3_recruit"] or (question and event_id == "CH3_01" and index == 0)
	var recruits := seats.visible
	if recruits and Recruitment.valid_slot(data, data.departure.size()):
		seats.add_item("加入空位 %d" % (data.departure.size() + 1), data.departure.size())
	for i in data.departure.size():
		seats.add_item("席位 %d · %s" % [i + 1, data.departure[i].name], i)
	var replacement := _pack_slots(panel, "保留现有格", -1)
	var item_option := question and event_id in ["G01", "G09", "G10", "CH1_01", "CH1_03", "CH1_04", "CH1_05", "CH2_03", "CH2_05"]
	replacement.visible = spec[2] in ["buy_cleanser", "chain", "mirror"] and _occupied() >= 9 or item_option
	var replacement2 := _pack_slots(panel, "保留第二格", -1)
	replacement2.visible = question and index == 0 and event_id in ["G01", "G10", "CH1_05", "CH2_05"]
	var acceptance := CheckButton.new()
	acceptance.text = "确认所选存活队员离队失踪" if seats.visible else ("确认替换背包物品与代价" if item_option else "确认风险和代价")
	var needs_confirmation: bool = spec[2] == "curse" or item_option or (question and index == 0 and event_id in ["G05", "G09", "CH3_02"])
	panel.add_child(acceptance)
	var arguments := func() -> Dictionary:
		return {"choice": index, "target": target.get_selected_id(), "target2": target2.get_selected_id(),
			"skill_slot": skill_slot.get_selected_id(), "category": _meta(category),
			"member": seats.get_selected_id(), "replace": replacement.get_selected_id(),
			"replace2": replacement2.get_selected_id(), "confirmed": acceptance.button_pressed}
	var confirm := _button(panel, "确认 " + spec[0], func() -> void: _send("event", arguments.call()))
	var reason := _label(panel, "", 14, MUTED)
	var update := func(_unused: Variant = null) -> void:
		acceptance.visible = needs_confirmation or (recruits and Inventory.living(data, seats.get_selected_id()))
		_preview_action(confirm, reason, "event", arguments.call())
	target.item_selected.connect(update)
	target2.item_selected.connect(update)
	skill_slot.item_selected.connect(update)
	category.item_selected.connect(update)
	seats.item_selected.connect(update)
	replacement.item_selected.connect(update)
	replacement2.item_selected.connect(update)
	acceptance.toggled.connect(update)
	update.call()


func _chest() -> void:
	var panel := _panel(content, "封存的残响", "chest")
	_label(panel, "开启后获得 %d 残响。" % Adventure.node(data).reward, 17, ACCENT)
	_button(panel, "开启宝箱", _send.bind("chest"))


func _camp() -> void:
	_label(content, _team_line(), 17, MUTED)
	var artwork := TextureRect.new()
	artwork.texture = Art.texture("scenery", "camp")
	artwork.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	artwork.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	artwork.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	artwork.custom_minimum_size.y = 94
	content.add_child(artwork)
	var panel := _panel(content, "一次休整", "camp")
	if demo.camp_receipts.has(demo.active):
		_label(panel, "已休整。仍可整理背包。", 17, ACCENT)
	else:
		var target := _targets(panel)
		var choices := {"bandage": "包扎 · 生命 +35% · 压力 +5", "soothe": "安抚 · 压力 −15 · 次战首次自身回合 −1 AP",
			"treat": "处理流血 · 消耗一份绷带 · 生命 +%d" % (int(Specials.balance().healing_floor) if demo.has("p3") else 2)}
		for id: String in choices:
			var arguments := func() -> Dictionary: return {"choice": id, "target": target.get_selected_id()}
			var button := _button(panel, choices[id], func() -> void: _send("camp", arguments.call()))
			var reason := _label(panel, "", 14, MUTED)
			var update := func(_unused: int = 0) -> void: _preview_action(button, reason, "camp", arguments.call())
			target.item_selected.connect(update)
			update.call()
	if demo.has("p3"):
		for i in data.departure.size():
			var member: Dictionary = data.departure[i]
			var role := Specials.role(member.id)
			if role.is_empty() or int(data.units[i].hp) == 0:
				continue
			var training := _panel(content, member.name + " · 专精")
			var growth: Array = Specials.roster().roles[role].growth
			var tier: int = int(demo.p3.growth.get(member.id, 0))
			if tier > 0:
				_label(training, "已选择 " + String(growth[tier - 1]), 16, ACCENT)
			else:
				for option in [1, 2]:
					var args := {"target": i, "option": option}
					var button := _button(training, "%s · %d 残响" % [growth[option - 1], Specials.balance().specialize_cost],
						_send.bind("specialize", args))
					var additions: Dictionary = Specials.balance().growth_stats[role][option - 1]
					for stat: String in additions:
						button.tooltip_text = "%s +%d（本局战斗）" % [Specials.Formula.NAMES[stat], additions[stat]]
					_preview_action(button, _label(training, "", 14, MUTED), "specialize", args)
			if role == "ROCK_TAMER" and int(demo.p3.partners.get(member.id, {}).get("hp", 1)) == 0:
				var args := {"target": i}
				var button := _button(training, "恢复岩伴 · %d 残响" % Specials.balance().pet_recover_cost, _send.bind("restore_partner", args))
				_preview_action(button, _label(training, "", 14, MUTED), "restore_partner", args)
	_button(footer, "离开营地", _send.bind("leave"))


func _boundary() -> void:
	var final_chapter := Route.final_chapter(demo)
	var preview := data.duplicate(true)
	Profile.finish(preview, "victory" if final_chapter else "retreated")
	var end: Dictionary = preview.run.demo.final
	var panel := _panel(content, "预计带出", "boundary")
	_label(panel, _pack_summary(data.backpack))
	_label(panel, "解锁进度 %d%%   ·   记忆 +%d   ·   本局残响 %d 将清空" %
		[end.progress, end.memory, end.echoes_lost], 16, ACCENT)
	_label(panel, "出战的存活队员休整一局。阵亡和失踪记录保留。", 16, MUTED)
	if not demo.notice.is_empty():
		_label(panel, demo.notice, 16, WARNING)
	if not demo.debt_default and not demo.chapter_relief.has(str(demo.chapter)):
		var treatment := _panel(content, "章末恢复 · 可选择一项")
		for choice: String in ["heal", "calm"]:
			var args := {"choice": choice}
			var caption := "队伍生命 +30% · 受益队员压力 +5" if choice == "heal" else "队伍压力 −15"
			var button := _button(treatment, caption, _send.bind("chapter_relief", args))
			_preview_action(button, _label(treatment, "", 14, MUTED), "chapter_relief", args)
	if not final_chapter:
		_label(content, "继续将保留目前队伍与物资，下一章失败会使携带物丢失。", 16, WARNING)
		_button(footer, "继续第%s章" % ["二", "三"][int(demo.chapter) - 1], _send.bind("continue"))
	_button(footer, "确认完成冒险" if final_chapter else "确认撤离并结算", _send.bind("extract"))


func _ended() -> void:
	var end: Dictionary = demo.final
	var panel := _panel(content, {"victory": "通关", "retreated": "成功撤离", "defeat": "队伍覆灭", "abandoned": "冒险结束"}[end.outcome],
		"boss" if end.outcome == "defeat" else "boundary")
	_label(panel, "完成 %d 场战斗 · 解锁进度 %d%% · 记忆 +%d" % [end.battles, end.progress, end.memory], 18, ACCENT)
	_label(panel, "本次带出  " + _pack_summary(end.pack))
	_label(panel, "当前记忆 %d" % data.run.profile.memory, 17, MUTED)
	_label(panel, _team_line(), 16, MUTED)
	_button(footer, "查看冒险档案", _open.bind("profile"))


func _profile() -> void:
	var record: Dictionary = data.run.profile
	var panel := _panel(content, "记忆 %d  ·  成功 %d  ·  失败 %d" % [record.memory, record.successes, record.failures])
	for id: String in record.get("specials", []):
		var dog: Dictionary = record.dogs.get(id, {})
		var state: String = {"ALIVE": "可出战", "DEAD": "阵亡", "MISSING": "失踪"}.get(dog.get("life"), "未归返")
		if int(dog.get("rest", 0)) > 0:
			state = "休整中"
		_label(panel, "%s · %s" % [dog.get("name", id), state], 15, MUTED)
	_label(panel, "收藏入库  " + ("暂无" if record.banked.is_empty() else "、".join(
		record.banked.keys().map(func(id: String) -> String: return Loot.item_name(id) + " ×%d" % record.banked[id]))))
	if not record.history.is_empty():
		var history := _panel(content, "历史冒险")
		var entries: Array = record.history.values()
		entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.time > b.time)
		for entry: Dictionary in entries.slice(0, 12):
			var name: String = {"victory": "通关", "retreated": "撤离", "defeat": "失败", "abandoned": "结束"}[entry.outcome]
			_label(history, "%s · Seed %d · %d 场战斗 · 记忆 +%d" % [name, entry.seed, entry.battles, entry.memory], 15, MUTED)
	var choices := _panel(content, "后续冒险的技能池解锁")
	var cost := int(Catalog.content().unlocks.cost)
	for id: String in Catalog.content().unlocks.memory_skill:
		var unlocked: bool = id in record.unlocks
		var button := _button(choices, "%s · %s" % [Progression.skill(id).display_name,
			"已解锁" if unlocked else "%d 记忆" % cost], _send.bind("unlock", {"id": id}))
		button.disabled = unlocked or record.memory < cost or data.run.status != "ended"
		if not unlocked and record.memory < cost:
			button.tooltip_text = "还需 %d 记忆" % (cost - record.memory)


func _team_line() -> String:
	var names := PackedStringArray()
	for i in data.departure.size():
		names.append("%s  %d/%d HP  压力 %d/200" % [data.departure[i].name, data.units[i].hp, data.departure[i].stats.max_hp, data.units[i].stress])
	return "    ·    ".join(names)


func _pack_summary(pack: Array) -> String:
	var result := PackedStringArray()
	for row: Dictionary in pack:
		if not row.is_empty():
			result.append("%s ×%d" % [Loot.item_name(row.id), row.count])
	return "、".join(result) if not result.is_empty() else "空"


func _occupied() -> int:
	return data.backpack.filter(func(row: Dictionary) -> bool: return not row.is_empty()).size()


func _targets(parent: Control) -> OptionButton:
	var selector := OptionButton.new()
	for i in data.departure.size():
		if Inventory.living(data, i):
			selector.add_item("%s · %d HP · 压力 %d" % [data.departure[i].name, data.units[i].hp, data.units[i].stress], i)
	parent.add_child(selector)
	return selector


func _pack_slots(parent: Control, title: String, skip: int) -> OptionButton:
	var selector := OptionButton.new()
	selector.add_item(title, 9)
	for i in data.backpack.size():
		if i != skip:
			var item: Dictionary = data.backpack[i]
			selector.add_item("第 %d 格 · %s" % [i + 1, "空" if item.is_empty() else Loot.item_name(item.id)], i)
	parent.add_child(selector)
	return selector


func _meta(selector: OptionButton) -> String:
	return str(selector.get_selected_metadata()) if selector.selected >= 0 else ""


func _panel(parent: Control, title: String, icon_id: String = "") -> VBoxContainer:
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = SIZE_EXPAND_FILL
	var style := UiKit.flat(UiKit.PANEL, UiKit.BORDER, 0, 0)
	style.set_content_margin_all(16)
	panel.add_theme_stylebox_override("panel", style)
	parent.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	panel.add_child(column)
	if not title.is_empty():
		var header := HBoxContainer.new()
		header.add_theme_constant_override("separation", 8)
		column.add_child(header)
		if not icon_id.is_empty():
			var badge := TextureRect.new()
			badge.texture = Art.icon(icon_id)
			badge.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			badge.custom_minimum_size = Vector2(22, 22)
			badge.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
			header.add_child(badge)
		var heading := UiKit.heading(header, title, 20)
		heading.size_flags_horizontal = SIZE_EXPAND_FILL
		UiKit.rule(column, Color("4a3a35"))
	return column


func _label(parent: Control, value: String, font_size: int = 16, color: Color = Art.CREAM) -> Label:
	var label := Label.new()
	label.text = value
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_shadow_color", Color(0.05, 0.03, 0.04, 0.5))
	label.add_theme_constant_override("shadow_offset_x", 1)
	label.add_theme_constant_override("shadow_offset_y", 1)
	label.add_theme_constant_override("line_spacing", 3)
	parent.add_child(label)
	return label


func _button(parent: Control, value: String, callback: Callable) -> Button:
	var button := Button.new()
	button.text = value
	button.custom_minimum_size.y = 42
	button.pressed.connect(callback)
	parent.add_child(button)
	return button


func _clear(panel: Node) -> void:
	for child: Node in panel.get_children():
		panel.remove_child(child)
		child.queue_free()


func _preview_action(button: Button, detail: Label, action: String, args: Dictionary) -> void:
	var reason: String = Adventure.apply(data, action, args).error
	button.disabled = not reason.is_empty()
	button.tooltip_text = reason
	detail.text = reason
	detail.visible = not reason.is_empty()


func _unhandled_key_input(event: InputEvent) -> void:
	if current_view in ["pack", "relics"] and event.is_action_pressed("ui_cancel"):
		_open()
		get_viewport().set_input_as_handled()


func _send(action: String, args: Dictionary = {}) -> void:
	action_requested.emit(action, args)
