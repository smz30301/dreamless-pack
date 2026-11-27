extends Node

const CardUI = preload("res://ui/card_ui.gd")
const DRAW_DURATION: float = 0.18
const DRAW_STAGGER: float = 0.04
const PLAY_DURATION: float = 0.22
const DISCARD_DURATION: float = 0.20
const SHUFFLE_DURATION: float = 0.30

var active_proxies: Array[Control] = []
var flight_history: Array[Dictionary] = []
var draw_pile_icon: PanelContainer
var discard_pile_icon: PanelContainer
var _hand: Node
var _queue: Node
var _deck: Node
var _layer: CanvasLayer
var _proxies_by_event: Dictionary = {}
var _shuffling: bool = false
var _stopped: bool = false


func setup(hand: Node, queue: Node, deck: Node) -> void:
	_hand = hand
	_queue = queue
	_deck = deck
	_hand.configure_presentation(queue.settings)
	for kind: String in ["CARD_DRAW", "CARD_PLAY", "CARD_DISCARD", "DECK_SHUFFLE"]:
		_queue.register_runner(kind, _run_card_event, _finish_card_event)
	_queue.register_resetter(reset_visuals)
	_deck.presentation_event.connect(_on_deck_event)
	_layer = CanvasLayer.new()
	_layer.layer = 30
	add_child(_layer)
	draw_pile_icon = _make_pile("抽", Vector2(14.0, 18.0))
	discard_pile_icon = _make_pile("弃", Vector2(14.0, 18.0))
	_sync_piles()


func active_proxy_count() -> int:
	return active_proxies.size()


func _on_deck_event(snapshot: Dictionary) -> void:
	if _stopped or not is_instance_valid(_queue):
		return
	var event: Dictionary = snapshot.duplicate(true)
	var kind: String = String(event.kind)
	var instance_id: int = int(event.instance_id)
	var previous: Dictionary = _hand.presentation_snapshot(instance_id)
	_hand.sync_cards(_deck)
	_hand.update_counters(_deck)
	_sync_piles()
	if kind == "CARD_DRAW":
		event["from_center"] = _hand.pile_anchor(true)
		event["to_center"] = _hand.get_card_target_center(instance_id)
		event["from_scale"] = Vector2.ONE * 0.22
		var button: Button = _hand.get_card_button(instance_id)
		if not bool(event.get("batch_follower", false)):
			var batch: Array = []
			var source_batch: Array = snapshot.get("draw_batch", [snapshot])
			for raw: Dictionary in source_batch:
				var entry: Dictionary = raw.duplicate(true)
				entry["from_center"] = _hand.pile_anchor(true)
				entry["to_center"] = _hand.get_card_target_center(int(entry.instance_id))
				entry["from_scale"] = Vector2.ONE * 0.22
				entry["animation_sequence"] = int(event.sequence)
				batch.append(entry)
				button = _hand.get_card_button(int(entry.instance_id))
				if button != null:
					button.set_presentation_hidden(true)
			event["draw_batch"] = batch
	elif kind in ["CARD_PLAY", "CARD_DISCARD"]:
		event["from_center"] = previous.get("center", _hand.get_card_target_center(instance_id))
		event["to_center"] = _hand.pile_anchor(false)
		event["from_scale"] = previous.get("scale", Vector2.ONE)
	else:
		event["draw_center"] = _hand.pile_anchor(true)
		event["discard_center"] = _hand.pile_anchor(false)
	_queue.enqueue(event)


func _run_card_event(event: Dictionary, owner: Node) -> Tween:
	if _stopped:
		return null
	if String(event.kind) == "DECK_SHUFFLE":
		return _run_shuffle(event, owner)
	if String(event.kind) == "CARD_DRAW":
		return null if bool(event.get("batch_follower", false)) else _run_draw_batch(event, owner)
	var proxy: PanelContainer = _make_card_proxy(event)
	var start: Vector2 = event.from_center
	var destination: Vector2 = event.to_center
	proxy.position = start - proxy.size * 0.5
	proxy.scale = event.from_scale
	var seconds: float = owner.duration(PLAY_DURATION if event.kind == "CARD_PLAY" else DISCARD_DURATION)
	_record_flight(event, start, destination, seconds)
	var tween: Tween = owner.create_tween()
	tween.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	var lift_seconds: float = seconds * 0.22
	tween.tween_property(proxy, "position", proxy.position - Vector2(0.0, 18.0), lift_seconds)
	tween.parallel().tween_property(proxy, "scale", proxy.scale * 1.03, lift_seconds)
	tween.tween_property(proxy, "position", destination - proxy.size * 0.5, seconds - lift_seconds).set_ease(Tween.EASE_IN)
	tween.parallel().tween_property(proxy, "scale", Vector2.ONE * 0.16, seconds - lift_seconds)
	tween.parallel().tween_property(proxy, "modulate:a", 0.0, seconds - lift_seconds)
	return tween


func _run_draw_batch(event: Dictionary, owner: Node) -> Tween:
	var batch: Array = event.draw_batch
	var seconds: float = owner.duration(DRAW_DURATION)
	var stagger: float = owner.duration(DRAW_STAGGER)
	var tween: Tween = owner.create_tween().set_parallel(true)
	tween.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	for index: int in range(batch.size()):
		var entry: Dictionary = batch[index]
		var proxy: PanelContainer = _make_card_proxy(entry)
		var start: Vector2 = entry.from_center
		var destination: Vector2 = entry.to_center
		proxy.position = start - proxy.size * 0.5
		proxy.scale = entry.from_scale
		tween.tween_property(proxy, "position", destination - proxy.size * 0.5, seconds).set_delay(stagger * index)
		tween.tween_property(proxy, "scale", Vector2.ONE, seconds).set_delay(stagger * index)
		_record_flight(entry, start, destination, seconds, stagger * index)
	return tween


func _run_shuffle(event: Dictionary, owner: Node) -> Tween:
	_shuffling = true
	draw_pile_icon.hide()
	discard_pile_icon.hide()
	var draw: Vector2 = event.draw_center
	var discard: Vector2 = event.discard_center
	var midpoint: Vector2 = (draw + discard) * 0.5 - Vector2(0.0, 12.0)
	var first: PanelContainer = _make_pile("抽", Vector2(24.0, 34.0))
	var second: PanelContainer = _make_pile("弃", Vector2(24.0, 34.0))
	_register_proxy(event, first)
	_register_proxy(event, second)
	first.position = draw - first.size * 0.5
	second.position = discard - second.size * 0.5
	var seconds: float = owner.duration(SHUFFLE_DURATION)
	_record_flight(event, discard, draw, seconds)
	var tween: Tween = owner.create_tween().set_parallel(true)
	tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.tween_property(first, "position", midpoint - first.size * 0.5 - Vector2(7.0, 0.0), seconds * 0.5)
	tween.tween_property(second, "position", midpoint - second.size * 0.5 + Vector2(7.0, 0.0), seconds * 0.5)
	tween.tween_property(first, "rotation", -0.18, seconds * 0.5)
	tween.tween_property(second, "rotation", 0.18, seconds * 0.5)
	tween.chain().tween_property(first, "position", draw - first.size * 0.5, seconds * 0.5)
	tween.parallel().tween_property(second, "position", discard - second.size * 0.5, seconds * 0.5)
	tween.parallel().tween_property(first, "rotation", 0.0, seconds * 0.5)
	tween.parallel().tween_property(second, "rotation", 0.0, seconds * 0.5)
	return tween


func _make_card_proxy(event: Dictionary) -> PanelContainer:
	var proxy: PanelContainer = PanelContainer.new()
	proxy.theme = _hand.theme
	proxy.mouse_filter = Control.MOUSE_FILTER_IGNORE
	proxy.size = CardUI.CARD_SIZE
	proxy.pivot_offset = proxy.size * 0.5
	proxy.add_theme_stylebox_override("panel", _proxy_style(Color("334958")))
	_layer.add_child(proxy)
	var margin: MarginContainer = MarginContainer.new()
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for edge: String in ["left", "top", "right", "bottom"]:
		margin.add_theme_constant_override("margin_" + edge, 6)
	proxy.add_child(margin)
	var column: VBoxContainer = VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_child(column)
	var title: Label = Label.new()
	title.text = String(event.display_name)
	title.add_theme_font_size_override("font_size", 16)
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(title)
	var cost: Label = Label.new()
	cost.text = "%d 行动点" % int(event.ap_cost)
	cost.add_theme_font_size_override("font_size", 13)
	cost.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(cost)
	var description: Label = Label.new()
	description.text = String(event.description)
	description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	description.max_lines_visible = 2
	description.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	description.add_theme_font_size_override("font_size", 12)
	description.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(description)
	_register_proxy(event, proxy)
	return proxy


func _make_pile(label: String, dimensions: Vector2) -> PanelContainer:
	var icon: PanelContainer = PanelContainer.new()
	icon.theme = _hand.theme
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.size = dimensions
	icon.pivot_offset = dimensions * 0.5
	icon.add_theme_stylebox_override("panel", _proxy_style(Color("344c59")))
	_layer.add_child(icon)
	var title: Label = Label.new()
	title.text = label
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 10)
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.add_child(title)
	return icon


func _proxy_style(tint: Color) -> StyleBoxFlat:
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = tint
	style.border_color = Color("86bec7")
	style.set_border_width_all(1)
	style.set_corner_radius_all(3)
	return style


func _register_proxy(event: Dictionary, proxy: Control) -> void:
	var sequence: int = int(event.get("animation_sequence", event.sequence))
	if not _proxies_by_event.has(sequence):
		_proxies_by_event[sequence] = []
	_proxies_by_event[sequence].append(proxy)
	active_proxies.append(proxy)


func _finish_card_event(event: Dictionary) -> void:
	var sequence: int = int(event.sequence)
	var proxies: Array = _proxies_by_event.get(sequence, [])
	for value: Variant in proxies:
		var proxy: Control = value
		active_proxies.erase(proxy)
		if is_instance_valid(proxy):
			proxy.hide()
			proxy.queue_free()
	_proxies_by_event.erase(sequence)
	if String(event.kind) == "CARD_DRAW" and is_instance_valid(_hand):
		var batch: Array = event.get("draw_batch", [event])
		for entry: Dictionary in batch:
			var button: Button = _hand.get_card_button(int(entry.instance_id))
			if button != null:
				button.set_presentation_hidden(false)
	if String(event.kind) == "DECK_SHUFFLE":
		_shuffling = false
		_sync_piles()


func _record_flight(event: Dictionary, start: Vector2, destination: Vector2, seconds: float, delay: float = 0.0) -> void:
	var sample: Dictionary = {"kind": event.kind, "instance_id": int(event.instance_id), "from": start, "to": destination, "duration": seconds, "delay": delay}
	sample.make_read_only()
	flight_history.append(sample)


func _process(_delta: float) -> void:
	if not _stopped and not _shuffling:
		_sync_piles()


func _sync_piles() -> void:
	if not is_instance_valid(_hand) or not is_instance_valid(draw_pile_icon):
		return
	draw_pile_icon.position = _hand.pile_anchor(true) - draw_pile_icon.size * 0.5
	discard_pile_icon.position = _hand.pile_anchor(false) - discard_pile_icon.size * 0.5
	draw_pile_icon.rotation = -0.04
	discard_pile_icon.rotation = 0.04
	draw_pile_icon.scale = Vector2.ONE
	discard_pile_icon.scale = Vector2.ONE
	draw_pile_icon.visible = not _shuffling and not _stopped
	discard_pile_icon.visible = not _shuffling and not _stopped


func reset_visuals() -> void:
	for proxy: Control in active_proxies:
		if is_instance_valid(proxy):
			proxy.hide()
			proxy.queue_free()
	active_proxies.clear()
	_proxies_by_event.clear()
	_shuffling = false
	if is_instance_valid(_hand):
		_hand.reset_presentation()
	_sync_piles()


func shutdown() -> void:
	if _stopped:
		return
	_stopped = true
	if is_instance_valid(_deck) and _deck.presentation_event.is_connected(_on_deck_event):
		_deck.presentation_event.disconnect(_on_deck_event)
	reset_visuals()
	if is_instance_valid(_hand):
		_hand.stop_presentation()
	if is_instance_valid(draw_pile_icon):
		draw_pile_icon.hide()
	if is_instance_valid(discard_pile_icon):
		discard_pile_icon.hide()
	set_process(false)


func _exit_tree() -> void:
	shutdown()
