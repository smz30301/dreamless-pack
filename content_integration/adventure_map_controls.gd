extends VBoxContainer

const Content = preload("res://content_integration/battle_content.gd")

var status: Label
var target: OptionButton
var operate: Button
var floor: OptionButton
var _battle: Node
var _queued: bool = false


func _ready() -> void:
	status = Label.new()
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(status)
	var actions := HFlowContainer.new()
	add_child(actions)
	target = OptionButton.new()
	target.accessibility_name = "地图机关"
	target.fit_to_longest_item = false
	target.custom_minimum_size.x = 220
	actions.add_child(target)
	target.item_selected.connect(func(_index: int) -> void: _refresh())
	operate = Button.new()
	operate.text = "操作机关（1 AP）"
	actions.add_child(operate)
	operate.pressed.connect(_operate)
	floor = OptionButton.new()
	floor.accessibility_name = "棋盘楼层"
	actions.add_child(floor)
	floor.item_selected.connect(_view_floor)
	hide()


func bind_battle(battle: Node) -> void:
	_battle = battle
	if not is_instance_valid(battle) or not battle.encounter_predeployed:
		hide()
		return
	var definition: Resource = battle.grid.blueprint
	target.clear()
	for item: Dictionary in Content.interactions(definition):
		target.add_item(item.label)
		target.set_item_metadata(target.item_count - 1, item.id)
	target.visible = target.item_count > 0
	operate.visible = target.visible
	floor.clear()
	floor.add_item("所有楼层")
	var maximum := 0
	for cell: Dictionary in definition.cells_info.values(): maximum = maxi(maximum, cell.floor)
	for index: int in range(maximum + 1): floor.add_item("第 %d 层" % index)
	floor.select(battle.grid.active_floor + 1)
	floor.visible = maximum > 0
	battle.combat_event.connect(func(_event: Dictionary) -> void: _queue_refresh())
	battle.presentation.busy_changed.connect(func(_busy: bool) -> void: _queue_refresh())
	show()
	_refresh()


func _view_floor(index: int) -> void:
	if not is_instance_valid(_battle): return
	_battle.grid.active_floor = index - 1
	_battle.grid.update_projection()


func _operate() -> void:
	if is_instance_valid(_battle): Content.operate(_battle, str(target.get_selected_metadata()))
	_queue_refresh()


func _queue_refresh() -> void:
	if _queued: return
	_queued = true
	_refresh.call_deferred()


func _refresh() -> void:
	_queued = false
	if not is_instance_valid(_battle): return
	var runtime: RefCounted = _battle.get_meta("lab_mechanism", null)
	if runtime == null or runtime.grid == null: return
	status.text = "%s\n%s" % [_battle.grid.blueprint.objective_text, runtime.status_text.replace("\n", " · ")]
	operate.disabled = not Content.can_operate(_battle, str(target.get_selected_metadata()))
