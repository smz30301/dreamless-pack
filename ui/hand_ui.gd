extends PanelContainer

const CardInstance = preload("res://cards/card_instance.gd")
const CardUI = preload("res://ui/card_ui.gd")
const DeckManager = preload("res://cards/deck_manager.gd")
signal card_clicked(card: CardInstance)

var counters: Label
var cards_row: HBoxContainer
var animation_settings: RefCounted
var _buttons_by_id: Dictionary[int, Button] = {}
var _draw_count: int = 0
var _presentation_stopped: bool = false


func _ready() -> void:
	var margin: MarginContainer = MarginContainer.new()
	for edge: String in ["left", "top", "right", "bottom"]:
		margin.add_theme_constant_override("margin_" + edge, 8)
	add_child(margin)
	var column: VBoxContainer = VBoxContainer.new()
	column.add_theme_constant_override("separation", 22)
	margin.add_child(column)
	counters = Label.new()
	counters.add_theme_font_size_override("font_size", 15)
	column.add_child(counters)
	cards_row = HBoxContainer.new()
	cards_row.add_theme_constant_override("separation", 8)
	column.add_child(cards_row)


func refresh(deck: DeckManager, _player_turn: bool, _actor: Node2D, selected: CardInstance, presentation: Dictionary = {}) -> void:
	update_counters(deck)
	sync_cards(deck)
	for index: int in range(deck.hand.size()):
		var card: CardInstance = deck.hand[index]
		var info: Dictionary = presentation.get(card.instance_id, {"enabled": false, "status": "暂不可用", "cost": str(card.data.ap_cost)})
		cards_row.get_child(index).configure(card, info.enabled, selected == card, info.status, info.cost, _actor)


func sync_cards(deck: DeckManager) -> void:
	var remaining: Dictionary[int, bool] = {}
	for card: CardInstance in deck.hand:
		remaining[card.instance_id] = true
	for instance_id: int in _buttons_by_id.keys():
		if remaining.has(instance_id):
			continue
		var removed: Button = _buttons_by_id[instance_id]
		_buttons_by_id.erase(instance_id)
		cards_row.remove_child(removed)
		removed.queue_free()
	for index: int in range(deck.hand.size()):
		var card: CardInstance = deck.hand[index]
		var button: Button = _buttons_by_id.get(card.instance_id)
		if button == null:
			button = CardUI.new()
			cards_row.add_child(button)
			button.configure_presentation(animation_settings)
			button.configure(card, false, false, "暂不可用")
			if _presentation_stopped:
				button.stop_presentation()
			button.pressed.connect(func() -> void: card_clicked.emit(button.card))
			_buttons_by_id[card.instance_id] = button
		if cards_row.get_child(index) != button:
			cards_row.move_child(button, index)
	_settle_layout(self)


func _settle_layout(node: Node) -> void:
	# Capture card-flight geometry after the containers have positioned their slots.
	if node is Container:
		node.notification(Container.NOTIFICATION_SORT_CHILDREN)
	for child: Node in node.get_children():
		_settle_layout(child)


func configure_presentation(settings: RefCounted) -> void:
	animation_settings = settings
	for button: Button in _buttons_by_id.values():
		button.configure_presentation(settings)


func update_counters(deck: DeckManager) -> void:
	_draw_count = deck.draw_pile.size()
	counters.text = "     抽牌堆：%d     弃牌堆：%d    手牌：%d / %d" % [_draw_count, deck.discard_pile.size(), deck.hand.size(), deck.MAX_HAND_SIZE]


func get_card_button(instance_id: int) -> Button:
	return _buttons_by_id.get(instance_id)


func get_card_target_center(instance_id: int) -> Vector2:
	var button: Button = get_card_button(instance_id)
	if button == null:
		return cards_row.get_global_rect().get_center()
	var index: int = button.get_index()
	var separation: float = float(cards_row.get_theme_constant("separation"))
	return cards_row.global_position + Vector2(float(index) * (CardUI.CARD_SIZE.x + separation), 0.0) + CardUI.CARD_SIZE * 0.5


func presentation_snapshot(instance_id: int) -> Dictionary:
	var button: Button = get_card_button(instance_id)
	if button == null:
		return {}
	return {
		"center": button.visual_root.get_global_rect().get_center(),
		"scale": button.visual_root.scale, "size": button.visual_root.size,
		"rotation": button.visual_root.rotation,
	}


func pile_anchor(draw: bool) -> Vector2:
	var prefix: String = "" if draw else "     抽牌堆：%d " % _draw_count
	var font: Font = counters.get_theme_font("font")
	var font_size: int = counters.get_theme_font_size("font_size")
	var prefix_width: float = font.get_string_size(prefix, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	return counters.global_position + Vector2(prefix_width + 8.0, counters.size.y * 0.5)


func reset_presentation() -> void:
	for button: Button in _buttons_by_id.values():
		if is_instance_valid(button):
			button.reset_presentation()


func stop_presentation() -> void:
	_presentation_stopped = true
	for button: Button in _buttons_by_id.values():
		if is_instance_valid(button):
			button.stop_presentation()


func _exit_tree() -> void:
	stop_presentation()
