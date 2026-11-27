extends Resource

var suite: Variant


func run(test_suite: Variant) -> void:
	suite = test_suite
	var settings: RefCounted = load("res://presentation/animation_settings.gd").new()
	settings.headless_realtime = true
	suite.check(is_equal_approx(settings.duration(0.4), 0.4), "Animation settings default to 1x")
	for speed: float in [1.0, 2.0, 4.0]:
		settings.speed = speed
		suite.check(is_equal_approx(settings.duration(0.4), 0.4 / speed), "Animation speed scales duration only: " + str(speed))
	settings.speed = 1.0
	var queue: Node = load("res://presentation/battle_presentation_queue.gd").new()
	queue.settings = settings
	queue.record_event_history = true
	suite.root.add_child(queue)
	var probe := Node2D.new()
	queue.add_child(probe)
	queue.register_runner("PROBE", func(event: Dictionary, owner: Node) -> Tween:
		var tween := owner.create_tween()
		tween.tween_property(probe, "position:x", float(event.target), owner.duration(0.6))
		return tween,
		func(event: Dictionary) -> void: probe.position.x = float(event.target))
	var original := {"kind": "PROBE", "target": 100.0, "nested": {"value": 1}}
	suite.check(queue.enqueue(original) and queue.is_busy(), "Queue locks synchronously on enqueue")
	original.nested.value = 99
	for sample_frame: int in range(30):
		await suite.process_frame
		if probe.position.x > 0.0: break
	suite.ecosystem_observations["foundation_probe"] = {"x": probe.position.x, "busy": queue.is_busy(), "tweens": queue.active_tween_count(), "duration": settings.duration(0.6)}
	suite.check(probe.position.x > 0.0 and probe.position.x < 100.0, "Real Tween has an observable intermediate position")
	await queue.drain()
	suite.check(is_equal_approx(probe.position.x, 100.0) and not queue.is_busy(), "Normal completion restores final state and unlocks")
	suite.check(queue.event_history[0].nested.value == 1 and queue.event_history[0].is_read_only(), "Queue owns an immutable deep snapshot")
	queue.enqueue({"kind": "PROBE", "target": 200.0})
	queue.enqueue({"kind": "PROBE", "target": 300.0})
	await suite.create_timer(0.03).timeout
	queue.skip_all()
	suite.check(is_equal_approx(probe.position.x, 300.0) and not queue.is_busy() and queue.active_tween_count() == 0, "Skip completes active and pending events and kills Tweens")
	queue.enqueue({"kind": "PROBE", "target": 400.0})
	await suite.process_frame
	var generation: int = queue.generation
	queue.cancel_all()
	suite.check(not queue.is_busy() and queue.pending_count() == 0 and queue.active_tween_count() == 0 and not queue.is_generation_current(generation), "Cancel invalidates callbacks and empties queue")
	await suite.process_frame
	queue.free()
	await suite.reset_battle()
	suite.battle.animation_settings.skip_animations = true
	var before := snapshot(suite.battle)
	var actor: Node2D = suite.battle.current_acting_unit
	var ap: int = actor.ap
	suite.battle.handle_hex_click(actor.hex_coordinate)
	var destinations: Array = suite.battle.grid.get_movement_range(actor.hex_coordinate, actor.move_range_per_ap)
	suite.check(not destinations.is_empty(), "Animation-off fixture has a legal move")
	if not destinations.is_empty():
		suite.battle.handle_hex_click(destinations[0])
		suite.check(actor.ap == ap - 1 and actor.position.is_equal_approx(suite.battle.grid.hex_to_pixel(actor.hex_coordinate)), "Animation-off movement preserves AP and authoritative center")
	var lock_queue: Node = suite.battle.presentation
	suite.battle.animation_settings.skip_animations = false
	suite.battle.animation_settings.headless_realtime = true
	lock_queue.register_runner("LOCK_PROBE", func(_event: Dictionary, owner: Node) -> Tween:
		var tween := owner.create_tween()
		tween.tween_interval(owner.duration(0.6))
		return tween)
	var locked_before := snapshot(suite.battle)
	lock_queue.enqueue({"kind": "LOCK_PROBE"})
	suite.battle.handle_hex_click(actor.hex_coordinate)
	suite.battle._on_end_turn_pressed()
	if not suite.battle.deck.hand.is_empty(): suite.battle.select_card(suite.battle.deck.hand[0])
	if not actor.get_active_skills().is_empty(): suite.battle.select_skill(actor.get_active_skills()[0])
	suite.check(snapshot(suite.battle) == locked_before, "Moving, card, skill and End Turn entry points reject animation-locked input")
	lock_queue.skip_all()
	suite.check(suite.battle._can_player_act(), "Skip releases the shared input lock")
	suite.check(before.initiative_rng == snapshot(suite.battle).initiative_rng and before.deck_rng == snapshot(suite.battle).deck_rng, "Presentation consumes no Initiative or Deck RNG")
	lock_queue.enqueue({"kind": "LOCK_PROBE"})
	suite.battle.shutdown()
	suite.check(not lock_queue.is_busy() and lock_queue.active_tween_count() == 0, "Battle shutdown cancels animations and unlocks")
	suite.battle.free()
	suite.battle = null
	await suite.process_frame
	suite.ecosystem_observations["foundation"] = {"real_tween_intermediate_observed": true, "speeds_checked": [1, 2, 4], "skip_and_cancel_checked": true}


static func snapshot(battle: Node) -> Dictionary:
	var units: Array = []
	for actor: Node2D in battle.player_units + battle.enemy_units:
		units.append({"name": String(actor.name), "hex": actor.hex_coordinate, "hp": actor.hp, "ap": actor.ap if actor.get("ap") != null else 0, "stress": actor.stress if actor.get("stress") != null else 0, "status": actor.statuses.entries.duplicate(true), "cooldowns": actor.skill_cooldowns.duplicate(true) if actor.get("skill_cooldowns") != null else actor.ability_cooldowns.duplicate(true)})
	var piles: Array = []
	for pile: Array in [battle.deck.draw_pile, battle.deck.hand, battle.deck.discard_pile]:
		var ids: Array = []
		for card: RefCounted in pile: ids.append(card.instance_id)
		piles.append(ids)
	var occupied: Array = []
	for hex: Vector2i in battle.grid.cells:
		if battle.grid.is_occupied(hex): occupied.append(hex)
	var order: Array = []
	for entry: RefCounted in battle.initiative_queue: order.append([String(entry.unit.name), entry.hidden_roll, entry.completed])
	return {"units": units, "piles": piles, "occupied": occupied, "order": order, "state": battle.battle_state, "turn": battle.turn_serial, "initiative_rng": battle._initiative_rng.state, "deck_rng": battle.deck._rng.state}
