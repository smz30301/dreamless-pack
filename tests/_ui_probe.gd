extends SceneTree

const Scene = preload("res://scenes/core_campaign.tscn")
const Adventure = preload("res://run/core_adventure.gd")
const Setup = preload("res://run/core_setup_ui.gd")
const CanvasScript = preload("res://run/core_route_canvas.gd")
const KITS := [["heavy_blow", "bodyguard", "cleave"], ["arcane_bolt", "mend", "brace"]]


func _initialize() -> void:
	call_deferred("probe")


func probe() -> void:
	var app = Scene.instantiate()
	app.demo_enabled = true
	root.add_child(app)
	await process_frame
	var setup := Setup.Departure.new()
	setup.open()
	var result := setup.build_members(setup.eligible_ids().slice(0, 2), KITS)
	var data: Dictionary = Adventure.create(2235, result.members, {}, {})
	data = Adventure.apply(data, "starting", {"id": data.run.demo.starting[0]}).payload
	app._show_adventure(data)
	await process_frame
	await process_frame
	var view = app.adventure_view
	print("VIEW ", view != null, " current=", view.current_view)
	var canvas = _find_canvas(view)
	print("CANVAS ", canvas != null)
	if canvas == null:
		quit(1)
		return
	print("SIZE ", canvas.size, " min=", canvas.custom_minimum_size, " floors=", canvas.graph.columns.size())
	print("NODES ", canvas.nodes.size(), " reach=", canvas.reach)
	var texts := 0
	for child in canvas.get_children():
		if child is Button and not child.text.is_empty():
			texts += 1
	print("TEXT_BUTTONS ", texts, " LEGACY ", canvas.legacy)
	var bad := 0
	for id: String in canvas.nodes:
		var node = canvas.nodes[id]
		var rect := Rect2(node.position, node.size)
		if rect.position.x < 0 or rect.position.y < 0 or rect.end.x > canvas.size.x + 1 or rect.end.y > canvas.size.y + 1:
			bad += 1
	print("OUT_OF_BOUNDS ", bad)
	var scroll = canvas.get_parent()
	print("SCROLL ", scroll is ScrollContainer, " height=", scroll.size.y, " scroll=", scroll.scroll_vertical)
	quit(0)


func _find_canvas(node: Node) -> Control:
	for child: Node in node.get_children():
		if child is Control and child.get_script() == CanvasScript:
			return child
		var found := _find_canvas(child)
		if found != null:
			return found
	return null
