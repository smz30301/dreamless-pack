extends Resource

const Movement = preload("res://tests/stage12c_movement_checks.gd")
const Effect = preload("res://combat/combat_effect_data.gd")

var suite: Variant
var movement: Resource
var observations: Dictionary = {}
var active_event: Dictionary = {}
var started: Array[String] = []
var completed: Array[String] = []


func run(test_suite: Variant) -> void:
	suite = test_suite
	movement = Movement.new()
	movement.suite = suite
	await acting_and_selection()
	await actual_damage()
	await zero_damage()
	await actual_healing()
	await mental_feedback()
	await ordered_landings()
	await cleanup_checks()
	suite.ecosystem_observations["unit_feedback"] = observations.duplicate(true)
	await suite.process_frame
	movement.cleanup()
	await suite.process_frame


func fresh(players: Array[Vector2i] = [Vector2i(2, 2), Vector2i(2, 3)], enemies: Array[Vector2i] = [Vector2i(3, 2), Vector2i(8, 0), Vector2i(8, 6)]) -> void:
	await movement.fresh(players, enemies)
	active_event = {}
	started.clear()
	completed.clear()
	suite.battle.presentation.event_started.connect(func(event: Dictionary) -> void:
		active_event = event
		started.append(String(event.kind)))
	suite.battle.presentation.event_completed.connect(func(event: Dictionary) -> void:
		completed.append(String(event.kind)))
	suite.check(suite.battle.feedback_animator != null, "Real Battle installs the shared hit, heal and death adapter")


func acting_and_selection() -> void:
	await fresh()
	var battle: Node = suite.battle
	var owner: Node2D = suite.dogs[0]
	var visual: Node2D = owner.visual_root
	suite.check(visual.animation_settings == battle.animation_settings and battle.skill_ui.animation_settings == battle.animation_settings, "Acting emphasis, skill interaction and the queue share the same animation settings")
	var before: Dictionary = movement.runtime_state()
	var samples: Array[Dictionary] = []
	var deadline: int = Time.get_ticks_msec() + 2000
	var minimum := INF
	var maximum := -INF
	var alpha_min := INF
	var alpha_max := -INF
	while Time.get_ticks_msec() < deadline:
		minimum = minf(minimum, visual.ring_radius)
		maximum = maxf(maximum, visual.ring_radius)
		alpha_min = minf(alpha_min, visual.ring_alpha)
		alpha_max = maxf(alpha_max, visual.ring_alpha)
		samples.append({"phase": visual.acting_phase, "radius": visual.ring_radius, "alpha": visual.ring_alpha})
		if samples.size() >= 8 and maximum - minimum > 0.15 and alpha_max - alpha_min > 0.02: break
		await suite.process_frame
	suite.check(samples.size() >= 8 and maximum - minimum > 0.15 and alpha_max - alpha_min > 0.02 and samples.back().phase != samples.front().phase, "The actual acting ring breathes through intermediate radius, alpha and phase values")
	suite.check(movement.runtime_state() == before and battle.movement_range.is_empty() and battle.attack_targets.is_empty() and battle._can_player_act(), "Passive acting emphasis neither opens movement ranges nor blocks or changes business state")
	await suite.capture("12c-21-acting-ring-breath")
	movement.equip("guard_breaker")
	await movement.select_skill()
	var button: Button = battle.skill_ui.buttons[0]
	await until(func() -> bool: return is_equal_approx(battle.skill_ui.selection_strength(0), 1.0), "Actual skill selection reaches its complete highlight")
	var selected: Dictionary = movement.runtime_state()
	await suite.hover_at(Vector2(8, 8))
	suite.check(battle.selected_skill != null and button.get_meta("presentation_selected", false) and is_equal_approx(battle.skill_ui.selection_strength(0), 1.0) and movement.runtime_state() == selected, "A selected real skill remains highlighted after mouse leave without paying AP")
	await suite.capture("12c-21b-selected-skill-persistent")
	var cancel_start: int = Time.get_ticks_usec()
	await suite.cancel_input(false)
	var cancel_samples: Array[float] = []
	var intermediate := false
	deadline = Time.get_ticks_msec() + 3000
	while Time.get_ticks_msec() < deadline:
		var value: float = battle.skill_ui.selection_strength(0)
		cancel_samples.append(value)
		intermediate = intermediate or (value > 0.001 and value < 0.999)
		if is_zero_approx(value) and battle.skill_ui.interaction_tween_count() == 0: break
		await suite.process_frame
	var elapsed: float = float(Time.get_ticks_usec() - cancel_start) / 1000000.0
	suite.check(battle.selected_skill == null and not button.get_meta("presentation_selected", false) and intermediate and is_zero_approx(battle.skill_ui.selection_strength(0)), "Real Escape smoothly cancels the persistent skill highlight")
	suite.check(absf(elapsed - battle.animation_settings.duration(0.12)) < 0.12 and movement.runtime_state() == selected, "Skill cancellation follows the 0.12-second duration without changing AP, cooldowns or RNG")
	await suite.capture("12c-21c-skill-cancel-restored")
	await movement.select_skill()
	owner.ap = 0
	battle._update_ui()
	suite.check(button.disabled and not button.get_meta("presentation_selected", false) and is_zero_approx(battle.skill_ui.selection_strength(0)), "A newly disabled selected skill immediately loses its presentation highlight")
	var speed_samples: Array[Dictionary] = [{"speed": 1.0, "cancel_seconds": elapsed}]
	owner.ap = 3
	for speed: float in [2.0, 4.0]:
		battle.animation_settings.speed = speed
		battle._update_ui()
		await movement.select_skill()
		await until(func() -> bool: return is_equal_approx(battle.skill_ui.selection_strength(0), 1.0), "Selected skill respects the shared speed setting: " + str(speed))
		cancel_start = Time.get_ticks_usec()
		await suite.cancel_input(false)
		await until(func() -> bool: return is_zero_approx(battle.skill_ui.selection_strength(0)) and battle.skill_ui.interaction_tween_count() == 0, "Skill cancel completes at the shared speed: " + str(speed))
		var speed_elapsed: float = float(Time.get_ticks_usec() - cancel_start) / 1000000.0
		suite.check(absf(speed_elapsed - 0.12 / speed) < 0.08 and visual.animation_settings.speed == speed, "The same 2x or 4x setting scales skill cancellation and acting emphasis: " + str(speed))
		speed_samples.append({"speed": speed, "cancel_seconds": speed_elapsed})
	battle.animation_settings.speed = 1.0
	battle.animation_settings.skip_animations = true
	await suite.process_frame
	suite.check(is_zero_approx(visual.acting_phase) and is_equal_approx(visual.ring_radius, 26.0) and is_equal_approx(visual.ring_alpha, 1.0), "Skip restores the acting ring baseline and stops its phase")
	battle.animation_settings.skip_animations = false
	await suite.process_frame
	await suite.process_frame
	suite.check(visual.acting_phase > 0.0, "Returning from Skip resumes the actual acting emphasis")
	observations["acting_and_selection"] = {"ring_samples": samples, "radius_range": [minimum, maximum], "alpha_range": [alpha_min, alpha_max], "cancel_samples": cancel_samples, "cancel_seconds": elapsed, "speed_cancellations": speed_samples}


func actual_damage() -> void:
	var rows: Array[Dictionary] = []
	for action: String in ["basic", "card", "skill"]:
		await fresh()
		var battle: Node = suite.battle
		var owner: Node2D = suite.dogs[0]
		var target: Node2D = suite.enemies[0]
		target.max_hp = 100
		target.hp = 100
		var rng: Array = movement.rng_state()
		var hp: int = target.hp
		var ap: int = owner.ap
		if action == "basic":
			await movement.click_hex(owner.hex_coordinate)
		elif action == "card":
			await card_selection("strike")
		else:
			movement.equip("guard_breaker")
			await movement.select_skill()
		await movement.click_hex(target.hex_coordinate)
		var loss: int = hp - target.hp
		var hits: Array = events("UNIT_HIT")
		suite.check(loss > 0 and owner.ap == ap - 1 and hits.size() == 1 and hits[0].actual == loss and hits[0].unit_id == String(target.name), "Real attack, card or skill produces one hit for precisely its actual HP loss: " + action)
		suite.check(hits[0].is_read_only() and hits[0].units.is_read_only() and hits[0].units[0].is_read_only(), "Hit presentation retains a deeply immutable unit and actual-damage snapshot: " + action)
		var committed: Dictionary = movement.runtime_state()
		movement.push_click(battle.grid.to_global(battle.grid.hex_to_pixel(target.hex_coordinate)))
		battle._on_end_turn_pressed()
		suite.check(movement.runtime_state() == committed and not battle._can_player_act(), "Real repeated input cannot resubmit an active hit: " + action)
		var middle: Dictionary = await feedback_middle(target, "UNIT_HIT")
		suite.check(not middle.is_empty() and float(middle.get("offset_length", 0.0)) > 0.25 and red(middle.get("color", Color.WHITE)), "Positive actual HP damage shows a real red flash and retreat: " + action)
		await suite.capture({"basic": "12c-19-basic-attack-hit", "card": "12c-19b-card-hit", "skill": "12c-19c-skill-hit"}[action])
		await battle.presentation.drain()
		suite.check(neutral(target) and feedback_empty() and battle._can_player_act() and movement.rng_state() == rng, "Hit completion restores color, center, leases and input without consuming RNG: " + action)
		rows.append({"action": action, "actual_hp_loss": loss, "hit": hits[0], "middle": middle})
	observations["actual_damage"] = rows


func zero_damage() -> void:
	var rows: Array[Dictionary] = []
	for mode: String in ["raw_zero", "guard_zero", "actual_guarded_attack"]:
		await fresh()
		var owner: Node2D = suite.dogs[0]
		var target: Node2D = suite.enemies[0]
		var hp: int = target.hp
		var result: Dictionary = {}
		if mode == "actual_guarded_attack":
			owner.attack_damage = 1
			target.statuses.apply("guard")
			await movement.click_hex(owner.hex_coordinate)
			await movement.click_hex(target.hex_coordinate)
			suite.check(owner.ap == 2, "A legal zero-HP guarded attack still pays its actual action cost")
		else:
			if mode == "guard_zero": target.statuses.apply("guard")
			result = movement.resolve(owner, target, Effect.make(Effect.Type.DAMAGE, 0 if mode == "raw_zero" else 1))
		suite.check(target.hp == hp and events("UNIT_HIT").is_empty() and not suite.battle.presentation.is_busy() and feedback_empty() and neutral(target), "Zero actual HP loss creates no red flash, retreat or fake hit event: " + mode)
		rows.append({"mode": mode, "actual_loss": hp - target.hp, "result": result})
	observations["zero_damage"] = rows


func actual_healing() -> void:
	var rows: Array[Dictionary] = []
	for action: String in ["card", "skill", "full_card", "full_skill", "full_resolver"]:
		await fresh()
		var battle: Node = suite.battle
		var target: Node2D = suite.dogs[1]
		var full: bool = action.begins_with("full")
		if not full: target.hp = target.max_hp - 1
		var hp: int = target.hp
		var before: Dictionary = movement.runtime_state()
		if action == "full_resolver":
			movement.resolve(suite.dogs[0], target, Effect.make(Effect.Type.HEAL, 4))
		else:
			if action.ends_with("card"):
				await card_selection("first_aid")
			else:
				movement.equip("mend")
				await movement.select_skill()
			await movement.click_hex(target.hex_coordinate)
		var gain: int = target.hp - hp
		if full:
			suite.check(gain == 0 and events("UNIT_HEAL").is_empty() and not battle.presentation.is_busy() and neutral(target), "A full-HP illegal or ineffective heal never creates green HP feedback: " + action)
			suite.check(movement.runtime_state() == before, "Rejected or ineffective full-HP healing does not change runtime state: " + action)
		else:
			var heals: Array = events("UNIT_HEAL")
			suite.check(gain == 1 and heals.size() == 1 and heals[0].actual == gain and heals[0].unit_id == String(target.name), "Real capped healing presents the actual one HP restored: " + action)
			var middle: Dictionary = await feedback_middle(target, "UNIT_HEAL")
			suite.check(not middle.is_empty() and green(middle.get("color", Color.WHITE)) and float(middle.get("offset_length", 0.0)) > 0.25, "Real healing exposes a green flash and upward movement: " + action)
			await suite.capture("12c-20-real-heal" if action == "skill" else "12c-20b-card-heal")
			await battle.presentation.drain()
			suite.check(neutral(target) and feedback_empty(), "Healing completion restores the unit center, color and leases: " + action)
			rows.append({"action": action, "actual_hp_gain": gain, "middle": middle, "heal": heals[0]})
	observations["actual_healing"] = rows


func mental_feedback() -> void:
	await fresh()
	var owner: Node2D = suite.dogs[0]
	var target: Node2D = suite.dogs[1]
	var hp: int = target.hp
	var added: Dictionary = movement.resolve(owner, target, Effect.make(Effect.Type.ADD_STRESS, 2))
	suite.check(target.stress == 2 and target.hp == hp and added.stress == 2 and feedback_events().is_empty() and neutral(target), "Actual Stress without HP loss produces no fake hit or healing feedback")
	movement.equip("calm_rally")
	await movement.select_skill()
	await movement.click_hex(target.hex_coordinate)
	suite.check(target.stress < 2 and target.hp == hp and feedback_events().is_empty() and not suite.battle.presentation.is_busy() and neutral(target), "Real Calm Rally removes Stress without a fake HP flash")
	observations["mental"] = {"starting_stress": 2, "final_stress": target.stress, "unchanged_hp": target.hp, "hp_presentation_events": feedback_events().size()}


func ordered_landings() -> void:
	var rows: Array[Dictionary] = []
	for scenario: String in ["pounce", "swap", "overrun"]:
		var players: Array[Vector2i] = [Vector2i(2, 2), Vector2i(2, 3)]
		var enemies: Array[Vector2i] = [Vector2i(4 if scenario == "pounce" else 3, 2), Vector2i(8, 0), Vector2i(8, 6)]
		await fresh(players, enemies)
		var battle: Node = suite.battle
		var owner: Node2D = suite.dogs[0]
		var ally: Node2D = suite.dogs[1]
		var target: Node2D = suite.enemies[0]
		owner.hp = 1
		var expected: Array[String] = []
		if scenario == "swap":
			ally.hp = 1
			movement.spike(owner.hex_coordinate)
			movement.spike(ally.hex_coordinate)
			movement.equip("interpose")
			expected.assign(["UNIT_SWAP", "UNIT_HIT", "UNIT_DEATH", "UNIT_HIT", "UNIT_DEATH"])
		else:
			movement.spike(Vector2i(3, 2))
			movement.equip(scenario)
			if scenario == "overrun": target.hp = 1
			expected.assign(["UNIT_MOVE", "UNIT_HIT", "UNIT_DEATH"] if scenario == "pounce" else ["UNIT_HIT", "UNIT_DEATH", "UNIT_MOVE", "UNIT_HIT", "UNIT_DEATH"])
		var target_hp: int = target.hp
		await movement.select_skill()
		await movement.click_hex(ally.hex_coordinate if scenario == "swap" else target.hex_coordinate)
		if scenario == "pounce": await movement.click_hex(Vector2i(3, 2))
		var order: Array = event_kinds()
		suite.check(order == expected and not owner.is_alive() and not battle.grid.is_occupied(owner.hex_coordinate), "Actual lethal landing commits death and occupancy immediately while queuing its precise movement-hit-death order: " + scenario)
		if scenario == "pounce": suite.check(target.hp == target_hp, "Lethal Pounce does not manufacture its interrupted follow-up attack")
		if scenario == "swap": suite.check(not ally.is_alive() and not battle.grid.is_occupied(ally.hex_coordinate), "Both Swap landing deaths immediately release their respective cells")
		if scenario == "overrun": suite.check(not target.is_alive() and owner.hex_coordinate == Vector2i(3, 2), "Overrun's real kill precedes its actual lethal advance")
		var surface: Node2D = battle.unit_animator.surface_for(String(owner.name))
		suite.check(not owner.visible and surface != owner.visual_root and surface.is_visible_in_tree() and battle.unit_animator.active_proxy_count() >= 1, "A logically dead unit remains visibly leased until its queued presentation completes: " + scenario)
		if scenario == "pounce":
			var names: Array[String] = [String(owner.name)]
			var moving: Dictionary = await movement.move_middle(names)
			suite.check(not moving.is_empty() and active_event.kind == "UNIT_MOVE", "Lethal Pounce still visibly traverses before its damage and death feedback")
			await suite.capture("12c-22-lethal-spike-move-before-hit")
		var hit: Dictionary = await feedback_middle(owner, "UNIT_HIT")
		suite.check(not hit.is_empty() and red(hit.get("color", Color.WHITE)), "Lethal landing reaches a real red hit frame after movement: " + scenario)
		await suite.capture("12c-22b-spike-hit-before-death" if scenario == "pounce" else "12c-22-" + scenario + "-landing-hit")
		var dying: Dictionary = await feedback_middle(owner, "UNIT_DEATH")
		suite.check(not dying.is_empty() and float(dying.get("alpha", 1.0)) > 0.0 and float(dying.get("alpha", 1.0)) < 1.0 and Vector2(dying.get("scale", Vector2.ONE)).x < 1.0, "Dead-unit presentation has a real intermediate fade and shrink: " + scenario)
		await suite.capture("12c-23-death-fade" if scenario == "pounce" else "12c-23-" + scenario + "-death")
		await battle.presentation.drain()
		suite.check(started == expected and completed == expected and feedback_empty() and not owner.visible and owner.visual_root.position == Vector2.ZERO and owner.visual_root.modulate == Color.WHITE, "All presentation events finish in order and leave no dead proxy, tint or local offset: " + scenario)
		rows.append({"scenario": scenario, "queued": order, "started": started.duplicate(), "completed": completed.duplicate(), "hit": hit, "death": dying})
	observations["ordered_landings"] = rows


func cleanup_checks() -> void:
	var rows: Array[Dictionary] = []
	for mode: String in ["skip", "cancel", "shutdown", "debug_clear"]:
		await fresh()
		var battle: Node = suite.battle
		var owner: Node2D = suite.dogs[0]
		var target: Node2D = suite.enemies[0]
		await movement.click_hex(owner.hex_coordinate)
		await movement.click_hex(target.hex_coordinate)
		var middle: Dictionary = await feedback_middle(target, "UNIT_HIT")
		suite.check(not middle.is_empty(), "Cleanup fixture starts from a genuinely active red hit: " + mode)
		var committed: Dictionary = movement.runtime_state()
		var history_size: int = battle.presentation.event_history.size()
		if mode == "skip": await suite.click_at(battle.animation_skip_control.get_global_rect().get_center())
		elif mode == "cancel": battle.presentation.cancel_all()
		elif mode == "shutdown": battle.shutdown()
		else: await suite.click_at(battle.debug_clear_button.get_global_rect().get_center())
		suite.check(feedback_empty() and neutral(target) and owner.visual_root.position == Vector2.ZERO and owner.visual_root.modulate == Color.WHITE, "Skip, cancel, shutdown and Debug Clear release all feedback leases, colors, offsets and Tweens: " + mode)
		if mode in ["skip", "cancel"]:
			suite.check(movement.runtime_state() == committed and battle._can_player_act(), "Feedback completion preserves the committed attack result and unlocks input: " + mode)
		elif mode == "shutdown":
			await suite.process_frame
			var phase: float = owner.visual_root.acting_phase
			await suite.process_frame
			suite.check(owner.visual_root.acting_phase == phase and battle.skill_ui.interaction_tween_count() == 0, "Shutdown stops ongoing acting emphasis and skill interaction callbacks")
		else:
			var added: Array = battle.presentation.event_history.slice(history_size)
			suite.check(added.filter(func(event: Dictionary) -> bool: return event.kind in ["UNIT_HIT", "UNIT_HEAL", "UNIT_DEATH"]).is_empty() and battle.battle_state == suite.Battle.BattleState.BATTLE_WON and suite.diagnostics.debug_enemies_cleared == 3, "Debug Clear preserves its zero-damage victory contract without inventing hit, healing or death animations")
			await suite.capture("12c-38-debug-clear-during-feedback")
		rows.append({"mode": mode, "new_events": battle.presentation.event_history.size() - history_size, "active_feedback": battle.feedback_animator.active_feedback_count(), "active_proxies": battle.unit_animator.active_proxy_count()})
	observations["cleanup"] = rows


func card_selection(id: String) -> void:
	var ids: Array[String] = [id]
	suite.give_hand(ids)
	await suite.process_frame
	await suite.process_frame
	await suite.click_at(suite.battle.hand_ui.cards_row.get_child(0).get_global_rect().get_center())


func events(kind: String) -> Array:
	return suite.battle.presentation.event_history.filter(func(event: Dictionary) -> bool: return event.kind == kind)


func feedback_events() -> Array:
	return suite.battle.presentation.event_history.filter(func(event: Dictionary) -> bool: return event.kind in ["UNIT_HIT", "UNIT_HEAL", "UNIT_DEATH"])


func event_kinds() -> Array:
	return suite.battle.presentation.event_history.map(func(event: Dictionary) -> String: return String(event.kind))


func feedback_empty() -> bool:
	return not suite.battle.presentation.is_busy() and suite.battle.presentation.active_tween_count() == 0 and suite.battle.feedback_animator.active_feedback_count() == 0 and suite.battle.unit_animator.active_proxy_count() == 0 and movement.paths_clear()


func neutral(actor: Node2D) -> bool:
	return movement.surface_aligned(actor) and actor.visual_root.position == Vector2.ZERO and actor.visual_root.modulate == Color.WHITE and actor.visual_root.scale == Vector2.ONE


func feedback_middle(actor: Node2D, kind: String) -> Dictionary:
	var battle: Node = suite.battle
	var deadline: int = Time.get_ticks_msec() + 5000
	while battle.presentation.is_busy() and Time.get_ticks_msec() < deadline:
		if active_event.get("kind", "") == kind and active_event.get("unit_id", "") == String(actor.name):
			var surface: Node2D = battle.unit_animator.surface_for(String(actor.name))
			var base: Vector2 = active_event.units[0].from_point
			var offset: Vector2 = surface.position - base
			var color: Color = surface.modulate
			var qualifies: bool = (red(color) and offset.length() > 0.25) if kind == "UNIT_HIT" else ((green(color) and offset.y < -0.25) if kind == "UNIT_HEAL" else (color.a > 0.05 and color.a < 0.95 and surface.scale.x < 0.99))
			if qualifies and surface.is_visible_in_tree(): return {"kind": kind, "position": surface.global_position, "offset": offset, "offset_length": offset.length(), "color": color, "alpha": color.a, "scale": surface.scale, "actual": active_event.get("actual", 0)}
		await suite.process_frame
	return {}


func red(color: Color) -> bool:
	return color.r > color.g + 0.05 and color.r > color.b + 0.05


func green(color: Color) -> bool:
	return color.g > color.r + 0.05 and color.g > color.b + 0.05


func until(predicate: Callable, label: String) -> bool:
	var deadline: int = Time.get_ticks_msec() + 3000
	while not predicate.call() and Time.get_ticks_msec() < deadline: await suite.process_frame
	var passed: bool = predicate.call()
	suite.check(passed, label)
	return passed
