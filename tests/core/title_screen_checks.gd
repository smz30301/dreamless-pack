extends "res://tests/core/map_fixture.gd"

## Title-page contract: centred stack, title in the upper middle, no subtitle or tagline paragraph,
## no right-hand illustration, dark corridor backdrop, and the same layout with a save.

const Art = preload("res://presentation/demo_art.gd")

var captures := OS.get_environment("DOGDUNGEON_TITLE_CAPTURES")


func run() -> void:
	open_app(true, true, true, true)
	check(app.load_error.is_empty(), "标题页载入正式数据")
	for window: Vector2i in [Vector2i(1280, 720), Vector2i(960, 540)]:
		root.size = window
		await process_frame
		app.show_home()
		await _settle()
		_audit("无存档", window)
		await capture("title-%d" % window.x)
	var initial := Adventure.create(2235, party([]), {}, {}, true, true, true)
	check(Save.commit(initial) == OK, "写入隔离测试存档")
	for window: Vector2i in [Vector2i(1280, 720), Vector2i(960, 540)]:
		root.size = window
		await process_frame
		app.show_home()
		await _settle()
		_audit("有存档", window)
		await capture("title-saved-%d" % window.x)
	finish()


func _settle() -> void:
	await process_frame
	await process_frame


func _audit(tag: String, window: Vector2i) -> void:
	var prefix := "%s %d×%d" % [tag, window.x, window.y]
	var frame := app.get_viewport_rect().size
	var title := app.find_child("GameTitle", true, false) as Label
	var english := app.find_child("EnglishGameTitle", true, false) as Label
	check(title != null and title.text == "群犬无梦" and english != null and english.text == "The Dreamless Pack", prefix + " 中英文标题存在")
	if title == null:
		return
	var title_rect := title.get_global_rect()
	check(absf(title_rect.get_center().x - frame.x * 0.5) <= 2.0, prefix + " 标题水平居中")
	check(title_rect.position.y >= frame.y * 0.06 and title_rect.position.y <= frame.y * 0.30,
		prefix + " 标题位于画面中上方（top %.0f）" % title_rect.position.y)

	var buttons: Array[Button] = []
	_collect(app, buttons)
	check(buttons.size() >= 2 and buttons.size() <= 4, prefix + " 主菜单按钮数量 %d" % buttons.size())
	if buttons.is_empty():
		return
	var width := buttons[0].size.x
	var aligned := true
	var menu_top := INF
	for button: Button in buttons:
		var rect := button.get_global_rect()
		aligned = aligned and absf(rect.get_center().x - frame.x * 0.5) <= 2.0
		aligned = aligned and absf(rect.size.x - width) <= 1.0
		menu_top = minf(menu_top, rect.position.y)
	check(aligned, prefix + " 所有按钮等宽且水平居中（宽 %.0f）" % width)
	check(title_rect.end.y < menu_top, prefix + " 标题在按钮组上方")

	var labels := app.find_children("*", "Label", true, false).filter(func(node: Node) -> bool:
		return (node as Label).is_visible_in_tree())
	check(labels.size() == 2 and title in labels and english in labels, prefix + " 可见文字只包含中英文标题")

	var rects: Array[TextureRect] = []
	_collect_textures(app, rects)
	var illustrations := rects.filter(func(node: TextureRect) -> bool:
		return node != app.cover and node != app.scrim and node.is_visible_in_tree() and node.size.x > 40.0)
	check(illustrations.is_empty(), prefix + " 右侧无插画层（仅全屏背景）")

	var image := Art.texture("scenery", "gate").get_image()
	var total := 0.0
	var count := 0
	var peak := 0.0
	for y in range(0, image.get_height(), 4):
		for x in range(0, image.get_width(), 4):
			var color := image.get_pixel(x, y)
			var value := (color.r * 0.2126 + color.g * 0.7152 + color.b * 0.0722)
			total += value
			peak = maxf(peak, value)
			count += 1
	var mean := total / maxf(1.0, float(count))
	check(mean < 0.20 and peak < 0.80, prefix + " 背景为暗色地牢过道（均值 %.3f，峰值 %.3f）" % [mean, peak])


func _collect(node: Node, result: Array[Button]) -> void:
	for child: Node in node.get_children():
		if child is Button and (child as Button).is_visible_in_tree():
			result.append(child as Button)
		_collect(child, result)


func _collect_textures(node: Node, result: Array[TextureRect]) -> void:
	for child: Node in node.get_children():
		if child is TextureRect and (child as TextureRect).is_visible_in_tree():
			result.append(child as TextureRect)
		_collect_textures(child, result)


func capture(label: String) -> void:
	if captures.is_empty() or DisplayServer.get_name() == "headless":
		return
	await process_frame
	RenderingServer.force_draw(false)
	var image := root.get_texture().get_image()
	check(image != null and image.save_png(captures.path_join(label + ".png")) == OK, "实机截图 " + label)
