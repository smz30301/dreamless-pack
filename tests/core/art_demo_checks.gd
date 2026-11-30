extends "res://tests/core/map_fixture.gd"

const Art = preload("res://presentation/demo_art.gd")
const Loot = preload("res://run/core_loot.gd")
const Status = preload("res://run/core_status.gd")
const ENEMY_COMPARISONS := [
	["ecology_01", "EC01", "EC04"],
	["ecology_03", "EC02", "EC06"],
	["ecology_04", "EC08", "EC13"],
	["ecology_04", "EN02", "EN11"],
	["folded_theatre", "EC19"],
	["brain_chamber_circuit", "B03"],
]

var captures := OS.get_environment("DOGDUNGEON_ART_CAPTURES")


func run() -> void:
	open_app(true, true, true, true)
	app.show_team()
	var ids := app.setup_ui.departure.eligible_ids()
	var second: String = ids[1]
	var dogs: Dictionary = app.setup_ui.departure.kennel.persistent_dogs
	for id: String in ids:
		if dogs[id].breed_template_id != dogs[ids[0]].breed_template_id:
			second = id
			break
	var pair := [ids[0], second]
	check(dogs[pair[0]].breed_template_id != dogs[pair[1]].breed_template_id, "正式组队夹具使用两种初始犬")
	for window: Vector2i in [Vector2i(1280,720), Vector2i(960,540)]:
		root.size = window
		app.show_home()
		await _layout_settle()
		_audit("标题", window)
		await capture("01-title-%d" % window.x)
		app.show_team()
		for slot in 2:
			var dropdown: OptionButton = app.setup_ui.find_child("Dog%d" % (slot + 1), true, false)
			app.setup_ui._select(dropdown, pair[slot])
			dropdown.item_selected.emit(dropdown.selected)
		await _layout_settle()
		_audit("组队", window)
		await capture("02-team-%d" % window.x)
		var started := Adventure.create(2235, party([]), {}, {}, true, true, true)
		var choice := Adventure.apply(started, "starting", {"id": "R06"})
		check(choice.error.is_empty(), "生成正式路线预览")
		if choice.error.is_empty():
			app._show_adventure(choice.payload)
			await _layout_settle()
			_audit("路线", window)
			await capture("03-route-%d" % window.x)
			app.adventure_view._open("pack")
			await _layout_settle()
			_audit("背包", window)
			await capture("04-pack-%d" % window.x)
	root.size = Vector2i(1280, 720)
	app.show_home()
	await _layout_settle()

	var foes: Array = Catalog.arenas().enemies.keys() + Catalog.Ecology.data().enemies.keys()
	foes.append_array(Catalog.Ecology.data().summons.keys())
	check(foes.size() == 62 and _count_shapes("enemies", foes) == foes.size(), "62 张正式敌方贴图均有独立剪影")
	for id: String in foes:
		var sprite := Art.texture("enemies", id)
		var bounds := Rect2i() if sprite == null else Art.bounds(sprite)
		check(sprite != null and sprite.get_size() == Vector2(96, 96) and bounds.end.y == 84
			and bounds.position.x > 0 and bounds.position.y > 0 and bounds.end.x < 96,
			"敌方 %s 可在正式战斗中加载，透明边缘与脚底锚点正确" % id)
	check(Art.texture("enemies", "rock") != null and Art.texture("enemies", "bone") != null, "友方召唤物贴图可加载")
	var core_skills: Array = []
	for entry: String in DirAccess.get_files_at("res://skills/data"):
		if entry.ends_with(".tres"):
			core_skills.append(entry.get_basename())
	var base_skills := core_skills.filter(func(id: String) -> bool: return id not in ["ground_slam_test", "line_attack_test"])
	check(base_skills.size() == 36 and _count_shapes("icons", base_skills) == 36, "36 个正式基础技能轮廓各不相同")
	var skill_ids: Array = core_skills + Specials.roster().skills.keys()
	var skill_shapes := _count_shapes("icons", skill_ids)
	check(skill_shapes == skill_ids.size(), "%d 个技能的轮廓各不相同" % skill_ids.size())
	var icons: Array = Catalog.content().relics.keys() + Catalog.content().shop.keys()
	icons.append_array(Loot.CONSUMABLE_LIMITS.keys() + Loot.COLLECTIBLES.keys() + Status.CORE_DEFINITIONS.keys())
	icons.append_array(["battle", "elite", "event", "shop", "boss", "boundary", "camp", "chest", "start"])
	check(icons.all(func(id: String) -> bool: return Art.icon(id) != null), "道具、遗物、商店、状态和路线节点均可取图")
	for badges in [["R10", "guard"], ["R06", "E02"], ["S10", "E04"]]:
		check(_count_shapes("icons", badges) == 2, "%s / %s 跨类别图标轮廓不同" % badges)
	for direction: String in ["front", "right", "back", "left"]:
		var frames: Array[Texture2D] = []
		for id: String in pair:
			var layers := Art.dog_layers(id, dogs[id].breed_template_id, direction, 0)
			for layer in layers:
				if layer != null and layer.resource_path.begins_with(Art.ROOT + "dogs/"):
					frames.append(layer)
		check(frames.size() == 2 and _shape(frames[0]) != _shape(frames[1]),
			"%s 正式初始双犬轮廓不同" % direction)
		for id: String in pair:
			var stable := true
			for frame in 4:
				var layers := Art.dog_layers(id, dogs[id].breed_template_id, direction, frame)
				var bottom := 0
				var collar := false
				for layer in layers:
					if layer == null:
						stable = false
						continue
					bottom = maxi(bottom, Art.bounds(layer).end.y)
					collar = collar or layer.resource_path.get_file().begins_with("collar_")
				stable = stable and collar and bottom == 52
			check(stable, "%s %s 四帧装备齐全且脚底固定" % [dogs[id].breed_template_id, direction])
	for breed in ["corgi", "retriever"]:
		for direction in ["front", "right", "back", "left"]:
			var body: Texture2D = Art.texture("dogs", "%s_gold_%s_0" % [breed, direction])
			var suffix: String = "_" + direction + ("_retriever" if breed == "retriever" else "")
			for item in ["lantern", "hood", "pack", "collar"]:
				var part: Texture2D = Art.texture("parts", item + suffix)
				check(_overlaps(body, part) and Art.bounds(part).end.y < 52,
					"%s %s %s 与犬体相接且高于脚底" % [breed, direction, item])
			for coat: String in Art.COATS:
				var feet: Array[int] = []
				for frame in 4:
					var sprite := Art.texture("dogs", "%s_%s_%s_%d" % [breed, coat, direction, frame])
					feet.append(sprite.get_image().get_used_rect().end.y if sprite != null and sprite.get_size() == Vector2(64,64) else -1)
				check(feet == [52, 52, 52, 52], "%s %s %s 脚底一致" % [breed, coat, direction])

	catalog()
	for window: Vector2i in [Vector2i(1280,720), Vector2i(960,540)]:
		root.size = window
		await process_frame
		for index in range(1,9):
			var map := "M%02d" % index
			for layout in 3:
				await _check_map(map, layout, window)
		for comparison in ENEMY_COMPARISONS:
			await _check_enemy_group(comparison[0], comparison.slice(1), window)
	finish()


func _layout_settle() -> void:
	await process_frame
	await process_frame


func _audit(tag: String, window: Vector2i) -> void:
	var issues: Array[String] = []
	_walk_layout(app, app.get_viewport_rect().size, issues, false)
	var detail := "0 处" if issues.is_empty() else "%d 处：%s" % [issues.size(), " | ".join(PackedStringArray(issues.slice(0, 4)))]
	check(issues.is_empty(), "%s %d×%d 布局在视口内且文字不裁切（%s）" % [tag, window.x, window.y, detail])
	if tag == "组队":
		var hint := _find_label(app, "已选 ")
		check(hint != null and hint.text.begins_with("已选 2 / 4 只"),
			"%d×%d 组队页已选计数与实际选择一致" % [window.x, window.y])


func _walk_layout(node: Node, viewport_size: Vector2, issues: Array[String], in_scroll: bool) -> void:
	for child: Node in node.get_children():
		if not child is Control:
			continue
		var control := child as Control
		if not control.is_visible_in_tree() or control.size.x < 1.0 or control.size.y < 1.0:
			continue
		var fullscreen := control == app.cover or control == app.scrim or control == app.background
		if not in_scroll and not fullscreen and not control is ScrollContainer:
			var rect := control.get_global_rect()
			if rect.position.x < -1.0 or rect.position.y < -1.0 or rect.end.x > viewport_size.x + 1.0 or rect.end.y > viewport_size.y + 1.0:
				issues.append("%s(%s) 超出视口" % [control.name, control.get_class()])
		if control is Label and not String(control.text).is_empty():
			var label := control as Label
			var font := label.get_theme_font("font")
			var font_size := label.get_theme_font_size("font_size")
			if label.autowrap_mode == TextServer.AUTOWRAP_OFF:
				var wanted := font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
				if wanted > label.size.x + 1.0:
					issues.append("文字超宽 %s %.0f>%.0f" % [label.name, wanted, label.size.x])
			elif label.get_line_count() * label.get_line_height(0) > label.size.y + 2.0:
				issues.append("文字超高 %s" % label.name)
		elif control is Button:
			var button := control as Button
			var wanted := button.get_theme_font("font").get_string_size(button.text, HORIZONTAL_ALIGNMENT_LEFT, -1,
				button.get_theme_font_size("font_size")).x + 24.0
			if button is OptionButton:
				wanted += 34.0
			if button.icon != null:
				wanted += button.icon.get_width() + 8.0
			if wanted > button.size.x + 1.0:
				issues.append("按钮文字超宽 %s %.0f>%.0f" % [button.name, wanted, button.size.x])
		_walk_layout(control, viewport_size, issues, in_scroll or control is ScrollContainer)


func _find_label(node: Node, prefix: String) -> Label:
	for child: Node in node.get_children():
		if child is Label and child.is_visible_in_tree() and String(child.text).begins_with(prefix):
			return child
		var found := _find_label(child, prefix)
		if found != null:
			return found
	return null


func _count_shapes(group: String, ids: Array) -> int:
	var unique := {}
	for id: String in ids:
		var sprite := Art.texture(group, id)
		if sprite != null:
			unique[_shape(sprite)] = true
	return unique.size()


func _shape(sprite: Texture2D) -> String:
	var image := sprite.get_image()
	var area := image.get_used_rect()
	var bits := PackedByteArray()
	for y in range(area.position.y, area.end.y):
		for x in range(area.position.x, area.end.x):
			bits.append(int(image.get_pixel(x, y).a > 0.5))
	return str(area.size) + bits.hex_encode()


func _overlaps(body: Texture2D, part: Texture2D) -> bool:
	if body == null or part == null or body.get_size() != part.get_size():
		return false
	var body_image := body.get_image()
	var part_image := part.get_image()
	var area := part_image.get_used_rect()
	for y in range(area.position.y, area.end.y):
		for x in range(area.position.x, area.end.x):
			if minf(body_image.get_pixel(x, y).a, part_image.get_pixel(x, y).a) > 0.5:
				return true
	return false


func _check_map(map: String, layout: int, window: Vector2i) -> void:
	var key := "%s:%d" % [map, layout]
	var battle := open_map(key)
	await process_frame
	check(battle != null, key + " 正式战斗入口")
	if battle == null:
		return
	var board := app.battle_view.board
	var misses: Array[Vector2i] = []
	var visible := true
	for at: Vector2i in board.grid.cells:
		var point := board.grid.position + board.surface(at) * board.grid.scale
		if board._target_at(point) != at:
			misses.append(at)
		var pane := Rect2(Vector2.ZERO, board.size)
		visible = visible and pane.has_point(point - Vector2(26,43)) and pane.has_point(point + Vector2(26,30))
	check(misses.is_empty(), "%s %s 六角中心命中 %s" % [key, window, str(misses)])
	check(visible and board.grid.scale.x > 0.0, "%s %s 缩放后完整显示棋盘" % [key, window])
	for actor in battle.actors:
		var drawn: Vector2 = actor.position + actor.visual_root.position
		check(drawn == board.surface(actor.hex_coordinate), key + " 单位脚底与格顶对齐")
	if map in ["M01", "M05"]:
		var art: Sprite2D = board.battlefield_art
		check(art.texture != null, key + " 已载入重绘底板")
		if art.texture != null:
			var rect := art.get_rect()
			rect = Transform2D(0.0, board.grid.scale, 0.0, board.grid.position + art.position * board.grid.scale) * rect
			check(Rect2(Vector2.ZERO, board.size).encloses(rect), key + " 完整显示围墙和底板")
	if layout == 0:
		await capture("%s-%d" % [map, window.x])
		if map == "M01":
			var shown: Array[Texture2D] = []
			for button in app.battle_view.skill_buttons:
				shown.append(button.icon)
			check(not shown.has(null) and shown[0] != shown[1] and shown[1] != shown[2] and shown[2] != shown[0],
				"%s Q/W/E 战斗栏显示三个不同技能图标" % window)
		if map in ["M01", "M05"]:
			await _check_battlefield_actions(map, window, battle)
		if map == "M08" and window.x == 960:
			await _check_large_room_fit(board)
		if map == "M05" and window.x == 960:
			app.battle_view._open_backpack()
			await capture("05-battle-pack")


func _click_board(board: Control, at: Vector2i) -> void:
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.position = board.grid.position + board.surface(at) * board.grid.scale
	click.pressed = true
	board._gui_input(click)


func _press(key: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = key
	event.pressed = true
	app.battle_view._input(event)


func _check_large_room_fit(board: Control) -> void:
	var preview := OS.get_environment("DOGDUNGEON_BATTLEFIELD_FIT_PREVIEW")
	if preview.is_empty():
		return
	var image := Image.load_from_file(preview)
	check(image != null, "M08 960×540 读取临时围墙底板")
	if image == null:
		return
	board.battlefield_art.texture = ImageTexture.create_from_image(image)
	board._sync_art()
	var rect: Rect2 = board.battlefield_art.get_rect()
	rect = Transform2D(0.0, board.grid.scale, 0.0, board.grid.position + board.battlefield_art.position * board.grid.scale) * rect
	check(Rect2(Vector2.ZERO, board.size).encloses(rect),
		"M08 960×540 扩边、后墙和前沿完整显示 %s / %s" % [str(rect), str(board.size)])
	await capture("M08-960-fit-preview")


func _check_battlefield_actions(map: String, window: Vector2i, battle: Battle) -> void:
	var view := app.battle_view
	var board := view.board
	var cells: Array = board.grid.cells.values()
	var active := battle.active()
	if active == null:
		check(false, map + " 行动提示测试需要当前行动者")
		return
	var prefix := "%s-%d" % [map, window.x]
	check(cells.all(func(cell: Node2D) -> bool: return not cell.reachable and not cell.attackable and not cell.skill_target), prefix + " 待机无战术格")
	await capture(prefix + "-idle")
	var hover := Maps.point([3, 3] if map == "M05" else [2, 2])
	var motion := InputEventMouseMotion.new()
	motion.position = board.grid.position + board.surface(hover) * board.grid.scale
	board._gui_input(motion)
	check(board.cursor_visible and board.cursor == hover and cells.all(func(cell: Node2D) -> bool:
		return not cell.reachable and not cell.attackable and not cell.skill_target), prefix + " 悬停命中且保持行动范围隐藏")
	await capture(prefix + "-hover")
	_click_board(board, active.hex_coordinate)
	var action_point := active.ap
	var movement: Array = cells.filter(func(cell: Node2D) -> bool: return cell.reachable)
	check(not movement.is_empty() and active.ap == action_point and board.action_mode == Battle.Action.MOVE
		and cells.all(func(cell: Node2D) -> bool:
			var legal: bool = cell.coordinate != active.hex_coordinate and battle.action_reason(Battle.Action.MOVE, cell.coordinate).is_empty()
			return not cell.attackable and not cell.skill_target and cell.reachable == legal),
		prefix + " 点角色显示合法移动范围且不消耗 AP")
	await capture(prefix + "-move")
	var foe := battle.enemy_units[0]
	var approach := adjacent(battle, active.hex_coordinate)
	check(approach != Battle.INVALID_HEX and place(battle, foe, approach), prefix + " 加入技能与普攻的近战测试目标")
	_press(KEY_ESCAPE)
	var badge: Vector2 = board.surface(foe.hex_coordinate) + foe.visual_root.demo_badge_at
	motion.position = board.grid.position + badge * board.grid.scale
	board._gui_input(motion)
	check(board.tooltip_text.contains("%d/%d" % [foe.hp, foe.max_hp])
		and board.tooltip_text.contains(board.intents[foe.name].text), prefix + " 敌方头顶悬停显示血量与实际意图")
	var inspect := InputEventMouseButton.new()
	inspect.button_index = MOUSE_BUTTON_LEFT
	inspect.position = motion.position
	inspect.pressed = true
	board._gui_input(inspect)
	check(view.overlay != null and active.ap == action_point and view.overlay.find_children("*", "Label", true, false).any(
		func(label: Node) -> bool: return label.text.contains("下一步") and label.text.contains("攻击 %d" % foe.attack_power)),
		prefix + " 点击敌人查看属性与下一步且不消耗 AP")
	await process_frame
	var geometry := (view.overlay.get_child(0) as Control).get_rect()
	check(Rect2(Vector2.ZERO, board.size).encloses(geometry) and geometry.get_center().distance_to(board.size / 2.0) < 2.0,
		prefix + " 敌方详情居中且完整可见")
	await capture(prefix + "-enemy-details")
	_press(KEY_ESCAPE)
	_press(KEY_2)
	check(board.action_mode == Battle.Action.ATTACK and board.grid.cells[foe.hex_coordinate].attackable and cells.all(func(cell: Node2D) -> bool:
		return not cell.reachable and not cell.skill_target and cell.attackable == battle.action_reason(Battle.Action.ATTACK, cell.coordinate).is_empty()), prefix + " 2 仅显示合法普攻目标")
	for slot in 3:
		_press([KEY_Q, KEY_W, KEY_E][slot])
		check(board.selected_slot == slot and cells.all(func(cell: Node2D) -> bool:
			return cell.skill_target == not battle.skill_targets(slot, cell.coordinate).is_empty() and not cell.reachable and not cell.attackable),
			prefix + " %s 仅显示当前技能目标" % ["Q", "W", "E"][slot])
	_press(KEY_ESCAPE)
	check(board.action_mode == -1 and board.selected_slot == -1 and cells.all(func(cell: Node2D) -> bool:
		return not cell.reachable and not cell.attackable and not cell.skill_target), prefix + " Esc 清除全部战术格")
	if not movement.is_empty():
		_press(KEY_1)
		var reachable := cells.filter(func(cell: Node2D) -> bool: return cell.reachable)
		if reachable.is_empty():
			check(false, prefix + " 测试部署后存在可达格")
			return
		var destination: Vector2i = reachable[0].coordinate
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.position = board.grid.position + board.surface(destination) * board.grid.scale
		click.pressed = true
		board._gui_input(click)
		check(active.hex_coordinate == destination and board.action_mode == -1 and cells.all(func(cell: Node2D) -> bool:
			return not cell.reachable and not cell.attackable and not cell.skill_target), prefix + " 点击移动确认后战术格收起")
	var front := Maps.point([5, 5] if map == "M05" else [4, 5])
	var behind := Maps.point([4, 3])
	var wall: Node2D = board.stone_props[Maps.point([5, 4] if map == "M05" else [4, 4])]
	var rear_unit := battle.player_units[0]
	var front_unit := battle.player_units[1]
	var staged := place(battle, rear_unit, behind) and place(battle, front_unit, front)
	board.cursor_visible = false
	board.cursor = front
	view.refresh()
	check(staged and rear_unit.visual_root.z_index < wall.z_index and front_unit.visual_root.z_index > wall.z_index and
		rear_unit.position + rear_unit.visual_root.position == board.surface(behind) and
		front_unit.position + front_unit.visual_root.position == board.surface(front), prefix + " 墙前后单位按 Y 遮挡且脚底对齐")
	if map == "M05":
		var levels := [[4, 1], [5, 1], [6, 1]]
		for index in levels.size():
			var tile := Maps.point(levels[index])
			var unraised: float = roundf(board.grid.hex_to_pixel(tile).y * Art.Y_RATIO)
			check(unraised - board.surface(tile).y == (index + 1) * Art.TERRACE_RISER,
				prefix + " 第 %d 层阶台投影与底板一致" % (index + 1))
	await capture(prefix + "-occlusion")
	if map == "M05":
		await _check_west_stair(battle, prefix)


func _check_west_stair(battle: Battle, prefix: String) -> void:
	var view := app.battle_view
	var board := view.board
	var foot := Maps.point([3, 2])
	var landing := Maps.point([4, 2])
	var top := Maps.point([5, 2])
	var ramp := [foot, landing, top]
	check(ramp.map(func(at: Vector2i) -> int: return board.grid.elevation(at)) == [0, 1, 2] and
		landing in board.grid.get_hex_neighbors(foot) and top in board.grid.get_hex_neighbors(landing),
		prefix + " 西坡两段连续连接地面和两级阶台")
	var below := battle.player_units[0]
	var above := battle.player_units[1]
	var deployed := place(battle, below, foot) and place(battle, above, top)
	view.refresh()
	check(deployed and board.surface(foot).y - board.surface(top).y == 2 * Art.TERRACE_RISER and
		below.position + below.visual_root.position == board.surface(foot) and
		above.position + above.visual_root.position == board.surface(top) and
		below.visual_root.z_index > above.visual_root.z_index, prefix + " 西坡上下两犬脚底与 Y 遮挡一致")
	await capture(prefix + "-west-stairs")


func _check_enemy_group(encounter_id: String, enemies: Array, window: Vector2i) -> void:
	var view := Controller.BattleView.new()
	var config := Catalog.encounter(encounter_id)
	config.enemies = enemies
	config.link = ""
	config.relics = []
	config.special = {}
	config.upgrades = {}
	config.debt = 0
	config.p4 = {}
	if not Catalog.is_fixed_map(config.map):
		config.p5 = Maps.profile(config.map, 2235)
	view.demo_config = config
	view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	app._page().add_child(view)
	var members := party([])
	var breeds := members.map(func(member: Dictionary) -> String: return member.breed)
	var error := view.start(app.roster, breeds, 2235, {}, members)
	var key := "-".join(PackedStringArray(enemies))
	check(error.is_empty(), key + " 同屏夹具进入正式战斗界面")
	if not error.is_empty():
		return
	await process_frame
	var deployed := view.battle.enemy_units.filter(func(enemy: Unit) -> bool: return enemy.is_visible_in_tree())
	var shown := deployed.map(func(enemy: Unit) -> String: return enemy.template_id)
	check(shown == enemies and _count_shapes("enemies", shown) == enemies.size(),
		"%s %s 可在棋盘上识别各自剪影" % [key, window])
	await capture("enemies-%s-%d" % [key, window.x])


func capture(label: String) -> void:
	if captures.is_empty() or DisplayServer.get_name() == "headless":
		return
	await process_frame
	RenderingServer.force_draw(false)
	var image := root.get_texture().get_image()
	check(image != null and image.save_png(captures.path_join(label + ".png")) == OK, "实机截图 " + label)
