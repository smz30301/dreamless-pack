extends Resource

const Helpers = preload("res://tests/stage12a_result_checks.gd")
const RandomChecks = preload("res://tests/stage12c_random_checks.gd")
const CardChecks = preload("res://tests/stage12b_cards_checks.gd")
const State = preload("res://run/run_state.gd")
const SkillModel = preload("res://run/run_reward_model.gd")
const CardModel = preload("res://run/run_card_reward_model.gd")
const TraitModel = preload("res://run/run_trait_reward_model.gd")
const Diagnostics = preload("res://run/run_diagnostics.gd")
const Skills = preload("res://skills/skill_catalog.gd")
const Cards = preload("res://cards/card_catalog.gd")
const Traits = preload("res://traits/trait_catalog.gd")
const Mode = preload("res://run/reward_offer_mode.gd")

var suite: Variant
var helpers: Resource
var random: Resource
var cards: Resource
var observations: Dictionary = {}


func run(test_suite: Variant) -> void:
	suite = test_suite
	helpers = Helpers.new()
	helpers.suite = suite
	random = RandomChecks.new()
	random.suite = suite
	random.helpers = helpers
	cards = CardChecks.new()
	cards.suite = suite
	cards.helpers = helpers
	await skill_add_checks()
	await skill_replacement_checks()
	await card_add_checks()
	await trait_checks()
	await small_offer_checks()
	await lifecycle_checks()
	suite.ecosystem_observations["compact_rewards"] = observations.duplicate(true)
	await suite.process_frame
	cleanup()
	await suite.process_frame


func screen_fixture(kind: String, pool: Variant = null, full: bool = false) -> Variant:
	await suite.process_frame
	var screen: Variant = await helpers.fresh()
	screen.animation_settings.headless_realtime = true
	screen.animation_settings.skip_animations = false
	screen.animation_settings.speed = 1.0
	screen.setup_ui.hide()
	screen.run_diagnostics = Diagnostics.new()
	if kind == "skill":
		screen.run_state = random.skill_state()
		if full: screen.run_state.party_members[0].active_skill_ids.assign(["mark_prey", "backstab", "hamstring"])
		var candidates: Array = ["shared_burden", "repulsion_pulse", "fortifying_hymn"] if pool == null else pool
		screen.reward_model = SkillModel.new(screen.run_state, candidates)
		screen._show_reward()
		await frames()
		record_initial_layout(screen.reward_ui, "skill-" + str(full))
		await click(find_button(screen.reward_ui.recipient_buttons, "run_member_id", "RUN_DOG_1"), "select Skill recipient")
	elif kind == "card":
		screen.run_state = random.card_state()
		screen.card_reward_model = CardModel.new(screen.run_state, pool)
		suite.check(screen.card_reward_model.begin_node(), "Compact Card fixture selects an actual valid route node")
		screen.node_ui.show_card_offer(screen.card_reward_model.get_offer(), screen.run_state.run_deck_state)
		await frames()
	else:
		screen.run_state = random.trait_state(Mode.Mode.RANDOM_THREE)
		if full: screen.run_state.party_members[0].trait_id = "thick_fur"
		screen.trait_reward_model = TraitModel.new(screen.run_state, pool)
		suite.check(screen.trait_reward_model.begin_node(), "Compact Trait fixture selects an actual valid route node")
		screen._show_trait_reward()
		await frames()
		await click(screen.node_ui.member_buttons["RUN_DOG_1"], "select Trait recipient")
	await frames()
	return screen


func skill_add_checks() -> void:
	var screen: Variant = await screen_fixture("skill")
	var ui: Variant = screen.reward_ui
	var plan: Dictionary = screen.reward_model.get_offer("RUN_DOG_1")
	for size: Vector2i in [Vector2i(1152, 648), Vector2i(1280, 800)]:
		await layout(ui, "skill", size)
		await suite.capture("12c-26-skill-three-choices-" + str(size.x))
		if size.x == 1152: await hover_checks(ui, ui.offer_buttons[0], "skill-1152", "12c-27-skill-hover-middle-1152")
	var before: Dictionary = screen.run_state.export_data()
	var button: Button = ui.offer_buttons[0]
	await hover_checks(ui, button, "skill", "12c-27-skill-hover-middle")
	suite.check(screen.run_state.export_data() == before and screen.reward_model.get_offer("RUN_DOG_1") == plan, "Skill Hover, rapid pointer changes and Tooltip leave Run state and the cached candidates unchanged")
	await actual_tooltip(button, "12c-28-skill-actual-tooltip")
	var id: String = button.get_meta("skill_id")
	var saved: Array[Button] = []
	saved.assign(ui.offer_buttons)
	await click(button, "gain one Skill")
	suite.check(screen.reward_model.resolved and screen.run_state.party_members[0].active_skill_ids[2] == id and screen.run_state.selected_rewards.size() == 1 and screen.run_state.run_phase == State.RunPhase.SKILL_REWARD, "Actual Skill click commits ADD immediately and leaves the reward phase for its presentation")
	push_click(button.get_global_rect().get_center())
	var middle: Dictionary = await confirmation_middle(ui, saved)
	suite.check(not middle.is_empty() and screen.run_state.selected_rewards.size() == 1 and screen.reward_model.choose_skill(id) == SkillModel.SelectionResult.INVALID, "Skill confirmation has a real selected-card and other-card fade frame and rejects repeated grants")
	await suite.capture("12c-29-skill-gain-confirm-middle")
	await settled(ui)
	suite.check(ui.change_label.visible and not ui.next_button.disabled and screen.run_state.run_phase == State.RunPhase.SKILL_REWARD, "The 0.15-second Skill confirmation finishes once on the confirmed result view")
	await suite.capture("12c-29b-skill-gain-result")
	observations["skill_add"] = {"id": id, "plan": plan, "confirmation": middle}


func skill_replacement_checks() -> void:
	var screen: Variant = await screen_fixture("skill", null, true)
	var ui: Variant = screen.reward_ui
	var plan: Dictionary = screen.reward_model.get_offer("RUN_DOG_1")
	var before: Dictionary = screen.run_state.export_data()
	var id: String = ui.offer_buttons[0].get_meta("skill_id")
	await click(ui.offer_buttons[0], "open pending Skill replacement")
	suite.check(screen.reward_model.pending_skill_id == id and screen.run_state.export_data() == before and not screen.reward_model.resolved, "A full Skill Build opens pending replacement without a business grant")
	await settled(ui)
	suite.check(ui._replacement_new_label.text.contains("尚未获得") and ui._replacement_column.visible and not ui.cancel_button.disabled, "Pending Skill feedback ends on an explicit not-acquired replacement step with Cancel available")
	for size: Vector2i in [Vector2i(1152, 648), Vector2i(1280, 800)]:
		await replacement_layout(ui, size)
		await suite.capture("12c-30-skill-replacement-pending-" + str(size.x))
	await suite.capture("12c-30-skill-replacement-pending")
	var pending_generation: int = ui.generation
	ui.hide()
	screen._show_reward()
	await settled(ui)
	suite.check(ui.visible and ui._replacement_column.visible and not ui.cancel_button.disabled and screen.reward_model.pending_skill_id == id and screen.run_state.export_data() == before and screen.reward_model.get_offer("RUN_DOG_1") == plan and ui.generation > pending_generation, "Public reward reopen restores pending replacement and the original cached candidates without granting or replaying business")
	await click(ui.cancel_button, "cancel pending Skill replacement")
	suite.check(screen.reward_model.get_offer("RUN_DOG_1") == plan and screen.run_state.export_data() == before and screen.reward_model.pending_skill_id.is_empty() and not ui.presentation_busy(), "Actual replacement Cancel restores the same cached offer without grant, reroll or confirmation animation")
	await suite.capture("12c-30b-skill-replacement-cancel")
	await click(find_button(ui.offer_buttons, "skill_id", id), "retry same Skill replacement")
	await settled(ui)
	await click(ui.replacement_buttons[1], "choose the second old Skill slot")
	await click(ui.confirm_button, "confirm one Skill replacement")
	suite.check(screen.reward_model.resolved and screen.run_state.party_members[0].active_skill_ids[1] == id and screen.run_state.selected_rewards.size() == 1 and screen.run_state.selected_rewards[0].type == "REPLACE", "Actual Confirm replaces exactly the chosen Skill slot once")
	suite.check(ui.presentation_busy(), "Confirmed Skill replacement receives its own 0.15-second visual feedback")
	await suite.capture("12c-31-skill-replacement-confirm")
	await settled(ui)
	suite.check(ui.change_label.visible and not ui.next_button.disabled and screen.run_state.run_phase == State.RunPhase.SKILL_REWARD, "Skill replacement completion waits for explicit route return")
	var committed: Dictionary = screen.run_state.export_data()
	ui.hide()
	screen._show_reward()
	await settled(ui)
	suite.check(ui.change_label.visible and not ui.next_button.disabled and screen.reward_model.resolved and screen.run_state.export_data() == committed and screen.run_state.selected_rewards.size() == 1, "Public reward reopen restores an already-confirmed result without a second business grant")
	observations["skill_replacement"] = {"chosen": id, "change": screen.reward_model.last_change.duplicate(true), "cancel_reused_plan": true}


func card_add_checks() -> void:
	var pool: Array = ["strike", "dash", "first_aid"]
	var screen: Variant = await screen_fixture("card", pool)
	var ui: Variant = screen.node_ui
	for size: Vector2i in [Vector2i(1152, 648), Vector2i(1280, 800)]:
		await layout(ui, "card", size)
		await suite.capture("12c-32-card-three-choices-" + str(size.x))
		if size.x == 1152: await hover_checks(ui, ui.choice_buttons[0], "card-1152", "12c-32b-card-hover-middle-1152")
	var button: Button = find_button(ui.choice_buttons, "choice_id", "strike")
	await hover_checks(ui, button, "card", "12c-32b-card-hover-middle")
	await actual_tooltip(button, "12c-32c-card-actual-tooltip")
	var saved: Array[Button] = []
	saved.assign(ui.choice_buttons)
	await click(button, "gain third physical Strike definition")
	suite.check(screen.run_state.run_deck_state.card_definition_ids.size() == 13 and screen.run_state.card_reward_history.size() == 1 and screen.run_state.run_phase == State.RunPhase.CARD_REWARD, "Actual Card ADD commits twelve-to-thirteen immediately without advancing its route node")
	push_click(button.get_global_rect().get_center())
	var middle: Dictionary = await confirmation_middle(ui, saved)
	suite.check(not middle.is_empty() and screen.run_state.card_reward_history.size() == 1 and not screen.choose_reward_card("strike"), "Card gain confirmation shows an intermediate fade while duplicate input grants no second definition")
	await suite.capture("12c-33-card-gain-confirm-middle")
	await settled(ui)
	suite.check(ui.change_label.text.contains("12") and ui.change_label.text.contains("13") and not ui.next_button.disabled, "Card confirmation ends on its actual twelve-to-thirteen result")
	await suite.capture("12c-33b-card-deck12-to13-result")
	await click(ui.next_button, "return to route after Card gain")
	var route: Variant = screen.route_ui
	var node_id: String = screen.run_state.route_graph.get_available_node_ids()[0]
	await click(route.node_buttons[node_id], "select the next actual Battle")
	var battle: Variant = await helpers.bind_battle(screen)
	suite.check(battle != null and battle.animation_settings == screen.animation_settings and battle.deck.total_cards == 13 and battle.deck.validate_deck_integrity(), "The next Battle shares animation settings and instantiates thirteen real physical cards")
	if battle == null: return
	await battle.presentation.drain()
	var acquired: Variant = cards.ensure_drawn(battle.deck, "strike", 13)
	await battle.presentation.drain()
	suite.check(acquired != null and acquired.instance_id == 13 and battle.deck.hand.has(acquired), "The acquired thirteenth physical Card enters the next actual hand through DeckManager")
	if acquired == null: return
	var actor: Variant = battle.current_acting_unit
	var target: Node2D = battle.enemy_units[0]
	for coordinate: Vector2i in battle.grid.get_hex_neighbors(actor.hex_coordinate):
		if battle.grid.cells.has(coordinate) and not battle.grid.is_blocked(coordinate) and not battle.grid.is_hazard(coordinate):
			battle._move_actor(target, coordinate)
			break
	battle._resolve_battlefield_change()
	var hp: int = target.hp
	var ap: int = actor.ap
	suite.check(await cards.click_hand_card(screen, acquired), "Real input selects the exact acquired physical CardInstance")
	await helpers.click_hex(screen, target.hex_coordinate)
	suite.check(target.hp == hp - 4 and actor.ap == ap - 1 and battle.deck.discard_pile.has(acquired) and not battle.deck.hand.has(acquired) and battle.deck.total_cards == 13 and battle.deck.validate_deck_integrity(), "Real target input plays that acquired Card for four HP, one AP and one physical discard")
	await battle.presentation.drain()
	await suite.capture("12c-34-next-battle-thirteenth-card-played")
	observations["card_add"] = {"confirmation": middle, "deck_count": battle.deck.total_cards, "acquired_physical_id": acquired.instance_id, "actual_damage": hp - target.hp}


func trait_checks() -> void:
	for replacing: bool in [false, true]:
		var pool: Array = ["momentum", "tactical_relay", "arcane_conduit"]
		var screen: Variant = await screen_fixture("trait", pool, replacing)
		var ui: Variant = screen.node_ui
		var plan: Dictionary = screen.trait_reward_model.get_offer()
		for size: Vector2i in [Vector2i(1152, 648), Vector2i(1280, 800)]:
			await layout(ui, "trait", size)
			await suite.capture("12c-35-trait-" + ("replace-" if replacing else "add-") + str(size.x))
			if size.x == 1152: await hover_checks(ui, ui.choice_buttons[0], "trait-1152-" + str(replacing), "12c-35b-trait-hover-1152-" + str(replacing))
		var button: Button = ui.choice_buttons[0]
		var id: String = button.get_meta("choice_id")
		var before: Dictionary = screen.run_state.export_data()
		await hover_checks(ui, button, "trait", "12c-35b-trait-hover-" + str(replacing))
		await actual_tooltip(button, "12c-35c-trait-actual-tooltip-" + str(replacing))
		await click(button, "choose real Trait")
		if replacing:
			suite.check(screen.run_state.export_data() == before and screen.trait_reward_model.pending_trait_id == id and not screen.trait_reward_model.resolved, "Trait replacement remains ungranted before its explicit confirmation")
			await settled(ui)
			suite.check(ui.change_label.visible and ui.change_label.text.contains("确认替换") and not ui.cancel_button.disabled, "Pending Trait feedback ends on an explicit replacement confirmation with Cancel available")
			await click(ui.cancel_button, "cancel Trait replacement")
			suite.check(screen.trait_reward_model.get_offer() == plan and screen.run_state.export_data() == before and not ui.presentation_busy(), "Trait Cancel preserves its original strategy offer and does not play a gain effect")
			await click(find_button(ui.choice_buttons, "choice_id", id), "retry original Trait candidate")
			await settled(ui)
			await click(ui.confirm_button, "confirm one Trait replacement")
		suite.check(screen.trait_reward_model.resolved and screen.run_state.party_members[0].trait_id == id and screen.run_state.trait_reward_history.size() == 1 and screen.run_state.run_phase == State.RunPhase.TRAIT_REWARD and ui.presentation_busy(), "Actual Trait Add or Replace commits once and remains in its node during confirmation")
		await suite.capture("12c-36-trait-confirm-" + str(replacing))
		await settled(ui)
		suite.check(ui.change_label.visible and not ui.next_button.disabled and not screen.confirm_trait_replacement(), "Trait result completes once with no repeated replacement")
		observations["trait_replace" if replacing else "trait_add"] = {"plan": plan, "change": screen.trait_reward_model.last_change.duplicate(true)}


func small_offer_checks() -> void:
	var rows: Array[Dictionary] = []
	for kind: String in ["skill", "card"]:
		for count: int in range(3):
			var pool: Array = (["mend", "pounce"] if kind == "skill" else ["strike", "dash"]).slice(0, count)
			var screen: Variant = await screen_fixture(kind, pool)
			var ui: Variant = screen.reward_ui if kind == "skill" else screen.node_ui
			var choices: Array = ui.offer_buttons if kind == "skill" else ui.choice_buttons
			var before: Dictionary = screen.run_state.export_data()
			suite.check(choices.size() == count and not ui.skip_button.disabled and not ui.presentation_busy(), "Zero, one or two legal reward choices remain honest and can be skipped: " + kind + "/" + str(count))
			await suite.capture("12c-36b-" + kind + "-" + str(count) + "-choices")
			await click(ui.skip_button, "Skip sparse " + kind + " reward")
			suite.check(not ui.presentation_busy() and not ui.next_button.disabled, "Skip sparse reward creates no gain animation: " + kind + "/" + str(count))
			if kind == "skill":
				suite.check(screen.reward_model.last_change.get("type", "") == "SKIP" and screen.run_state.party_members[0].active_skill_ids == before.party_members[0].active_skill_ids, "Skill Skip adds no replacement or compensation")
			else:
				suite.check(screen.card_reward_model.last_change.get("type", "") == "SKIP" and screen.run_state.run_deck_state.card_definition_ids.size() == 12, "Card Skip adds no physical definition or compensation")
			rows.append({"kind": kind, "choices": count, "gain_effect": false})
	observations["sparse_offers"] = rows


func lifecycle_checks() -> void:
	var rows: Array[Dictionary] = []
	for mode: String in ["hide", "remove", "skip", "speed2", "speed4"]:
		var screen: Variant = await screen_fixture("skill")
		var ui: Variant = screen.reward_ui
		var button: Button = ui.offer_buttons[0]
		await suite.hover_at(button.get_global_rect().get_center())
		if mode == "speed2": screen.animation_settings.speed = 2.0
		elif mode == "speed4": screen.animation_settings.speed = 4.0
		await click(button, "lifecycle committed Skill gain")
		var committed: Dictionary = screen.run_state.export_data()
		if mode == "hide": ui.hide()
		elif mode == "remove": screen.remove_child(ui)
		elif mode == "skip": screen.animation_settings.skip_animations = true
		else: await settled(ui)
		if mode in ["hide", "remove", "skip"]:
			await suite.process_frame
			screen.animation_settings.speed = 4.0
			screen.animation_settings.skip_animations = false
			await suite.process_frame
			suite.check(not ui.presentation_busy() and ui.active_tween_count() == 0 and screen.run_state.export_data() == committed, "Hide, exit or Skip cleans active reward callbacks without replay or repeated grant: " + mode)
		else:
			suite.check(ui.animation_settings == screen.animation_settings and screen.run_state.export_data() == committed and ui.active_tween_count() == 0, "2x and 4x reward completion uses shared settings and preserves one committed grant: " + mode)
		rows.append({"mode": mode, "active_tweens": ui.active_tween_count(), "presentation_busy": ui.presentation_busy()})
		if mode == "remove":
			ui.free()
			screen.reward_ui = null
	observations["lifecycle"] = rows


func layout(ui: Variant, kind: String, size: Vector2i) -> void:
	suite.root.size = size
	await frames()
	if OS.get_cmdline_user_args().has("--capture"): await RenderingServer.frame_post_draw
	var panel: Rect2 = ui.modal_panel.get_global_rect()
	suite.check(panel.size.x <= 900.1 and panel.size.y <= size.y * 0.75 + 1.0 and suite.root.get_visible_rect().encloses(panel), "Compact reward modal fits at most 900px and 75 percent of its viewport: " + kind + "/" + str(size))
	var choices: Array = ui.offer_buttons if kind.begins_with("skill") else ui.choice_buttons
	suite.check(choices.size() == 3, "Three real reward cards remain simultaneously visible: " + kind)
	for button: Button in choices:
		var face: Control = button.visual_root
		var details: RichTextLabel = button.details
		var id: String = button.get_meta("skill_id" if kind == "skill" else "choice_id")
		var definition: Resource = Skills.get_skill(id) if kind == "skill" else (Cards.get_card(id) if kind == "card" else Traits.get_trait(id))
		var visible_text: String = details.text
		if not observations.has("geometry"): observations["geometry"] = []
		observations.geometry.append({"kind": kind, "size": str(size), "id": id, "panel": str(panel), "button": str(button.get_global_rect()), "face": str(face.get_global_rect()), "details": str(details.get_global_rect()), "content_height": details.get_content_height(), "available_height": details.size.y})
		suite.check(button.is_visible_in_tree() and panel.encloses(button.get_global_rect()) and ui.scroll.get_global_rect().encloses(face.get_global_rect()) and face.get_global_rect().encloses(details.get_global_rect()) and details.get_content_height() <= details.size.y + 1.0, "Every full long-Chinese description fits the real card without horizontal or vertical cropping: " + kind + "/" + id)
		suite.check(visible_text.contains(definition.description) and button.text.contains(definition.display_name) and button.tooltip_text.contains(definition.description) and not visible_text.contains(String.chr(0xfffd)), "Card face and actual tooltip retain the exact formal Chinese name and description: " + kind + "/" + id)
		if kind in ["skill", "card"]:
			suite.check(visible_text.contains("行动点") and visible_text.contains(str(definition.ap_cost)) and not visible_text.contains("COMPLEMENT") and not visible_text.contains("BRIDGE") and not visible_text.contains("WILDCARD") and not visible_text.contains("推荐原因"), "Random reward faces show cost and mechanics without fabricated synergy roles or recommendation reasons: " + kind + "/" + id)
			if kind == "skill": suite.check(visible_text.contains("冷却") and visible_text.contains("范围"), "Compact Skill card retains necessary cooldown and range")


func record_initial_layout(ui: Variant, kind: String) -> void:
	if not observations.has("initial_layout"): observations["initial_layout"] = []
	var controls: Array[Dictionary] = []
	for child: Node in ui.modal_panel.get_children():
		if child is Control:
			controls.append({"name": child.name, "rect": str(child.get_global_rect()), "minimum": str(child.get_combined_minimum_size())})
	var members: Array[Dictionary] = []
	for button: Button in ui.recipient_buttons:
		members.append({"name": button.name, "rect": str(button.get_global_rect()), "minimum": str(button.get_combined_minimum_size())})
	observations.initial_layout.append({"kind": kind, "ui_rect": str(ui.get_global_rect()), "modal": str(ui.modal_panel.get_global_rect()), "modal_minimum": str(ui.modal_panel.get_combined_minimum_size()), "children": controls, "members": members, "skip": str(ui.skip_button.get_global_rect())})


func replacement_layout(ui: Variant, size: Vector2i) -> void:
	suite.root.size = size
	await frames()
	if OS.get_cmdline_user_args().has("--capture"): await RenderingServer.frame_post_draw
	var panel: Rect2 = ui.modal_panel.get_global_rect()
	var clipped_area: Rect2 = ui.scroll.get_global_rect()
	suite.check(panel.size.x <= 900.1 and panel.size.y <= size.y * 0.75 + 1.0 and suite.root.get_visible_rect().encloses(panel), "Pending replacement retains the compact modal at both window sizes: " + str(size))
	suite.check(ui.replacement_buttons.size() == 3 and ui._replacement_column.visible, "All three real old Skill slots are shown together in pending replacement")
	for button: Button in ui.replacement_buttons:
		var face: Control = button.visual_root
		var details: RichTextLabel = button.details
		if not observations.has("replacement_geometry"): observations["replacement_geometry"] = []
		observations.replacement_geometry.append({"size": str(size), "panel": str(panel), "scroll": str(clipped_area), "slot": button.get_meta("slot_index"), "button": str(button.get_global_rect()), "face": str(face.get_global_rect()), "details": str(details.get_global_rect()), "content_height": details.get_content_height(), "available_height": details.size.y})
		suite.check(clipped_area.encloses(button.get_global_rect()) and clipped_area.encloses(face.get_global_rect()) and face.get_global_rect().encloses(details.get_global_rect()) and details.get_content_height() <= details.size.y + 1.0, "The complete old Skill card and description fit inside the actual Scroll viewport without cropping: " + button.name + "/" + str(size))
	suite.check(panel.encloses(ui.cancel_button.get_global_rect()) and panel.encloses(ui.confirm_button.get_global_rect()) and not ui.cancel_button.disabled, "Pending replacement footer actions remain fully visible outside the scroll body")


func hover_checks(ui: Variant, button: Button, kind: String, screenshot: String) -> void:
	var root_rect: Rect2 = button.get_global_rect()
	var base_z: int = button.z_index
	var middle := false
	var captured := false
	await suite.hover_at(root_rect.get_center())
	var deadline: int = Time.get_ticks_msec() + 3000
	while Time.get_ticks_msec() < deadline:
		push_hover(root_rect.get_center())
		var scale_value: float = button.visual_root.scale.x
		middle = middle or (scale_value > 1.001 and scale_value < 1.079)
		if not captured and scale_value > 1.02 and scale_value < 1.079:
			await suite.capture(screenshot)
			captured = true
		if is_equal_approx(scale_value, 1.08) and is_equal_approx(button.visual_root.position.y, -6.0): break
		await suite.process_frame
	suite.check(middle and is_equal_approx(button.visual_root.scale.x, 1.08) and is_equal_approx(button.visual_root.position.y, -6.0) and button.get_global_rect() == root_rect and button.z_index > base_z and ui.scroll.get_global_rect().encloses(button.visual_root.get_global_rect()), "Actual reward Hover interpolates to 1.08 and minus six inside the Scroll viewport with raised z-order and stable layout root: " + kind)
	var choices: Array = ui.offer_buttons if kind.begins_with("skill") else ui.choice_buttons
	for index: int in 8:
		var target: Button = choices[index % choices.size()]
		push_hover(target.get_global_rect().get_center())
		await suite.process_frame
	await suite.hover_at(Vector2(8, 8))
	await until(func() -> bool:
		for candidate: Button in choices:
			if not candidate.visual_root.scale.is_equal_approx(Vector2.ONE) or not candidate.visual_root.position.is_equal_approx(Vector2.ZERO) or candidate.interaction_tween_count() != 0: return false
		return true, "Rapid hover and actual mouse leave restore every reward surface: " + kind)
	suite.check(button.get_global_rect() == root_rect and button.z_index == base_z, "Mouse leave preserves the original reward layout root and z-order: " + kind)


func actual_tooltip(button: Button, screenshot: String) -> void:
	await suite.hover_at(button.get_global_rect().get_center())
	var deadline: int = Time.get_ticks_msec() + 2500
	var found := false
	while Time.get_ticks_msec() < deadline:
		found = tooltip_visible(suite.root, button.tooltip_text)
		if found: break
		await suite.process_frame
	if OS.get_cmdline_user_args().has("--capture"):
		suite.check(found, "Real mouse hover creates the engine Tooltip popup with the complete reward details")
		if found:
			var label: Label = tooltip_label(suite.root, button.tooltip_text)
			var panel: PanelContainer = label.get_parent() as PanelContainer
			var frame: StyleBoxFlat = panel.get_theme_stylebox("panel") as StyleBoxFlat if panel != null else null
			var foreground: Color = label.get_theme_color("font_color")
			var background: Color = frame.bg_color if frame != null else Color.TRANSPARENT
			var contrast: float = (foreground.srgb_to_linear().get_luminance() + 0.05) / (background.srgb_to_linear().get_luminance() + 0.05)
			suite.check(panel != null and frame != null and background.a >= 0.99 and label.size.x <= 561.0 and label.size.y + 1.0 >= label.get_combined_minimum_size().y and label.autowrap_mode == TextServer.AUTOWRAP_WORD_SMART and contrast >= 4.5, "The real Tooltip wraps within 560 logical pixels, retains all text and has an opaque readable background")
			if not observations.has("tooltips"): observations["tooltips"] = []
			observations.tooltips.append({"name": button.text, "label_size": str(label.size), "minimum": str(label.get_combined_minimum_size()), "panel": str(panel.get_global_rect()) if panel != null else "missing", "background_alpha": background.a, "contrast": contrast, "popup_position": str(label.get_window().position), "popup_size": str(label.get_window().size)})
		await suite.capture(screenshot)
	else:
		suite.check(not button.tooltip_text.is_empty(), "Headless reward Tooltip retains its full source details")
	await suite.hover_at(Vector2(8, 8))


func tooltip_visible(node: Node, expected: String) -> bool:
	return tooltip_label(node, expected) != null


func tooltip_label(node: Node, expected: String) -> Label:
	if node is Label and node.is_visible_in_tree() and node.text == expected: return node
	for child: Node in node.get_children(true):
		var result: Label = tooltip_label(child, expected)
		if result != null: return result
	return null


func confirmation_middle(ui: Variant, buttons: Array[Button]) -> Dictionary:
	var deadline: int = Time.get_ticks_msec() + 3000
	while ui.presentation_busy() and Time.get_ticks_msec() < deadline:
		var confirming := false
		var faded := false
		var selected_scale: float = 1.0
		var alphas: Array[float] = []
		for button: Button in buttons:
			if not is_instance_valid(button): continue
			confirming = confirming or button.confirming
			if button.confirming: selected_scale = button.visual_root.scale.x
			var alpha: float = button.visual_root.modulate.a
			alphas.append(alpha)
			faded = faded or (alpha > 0.0 and alpha < 0.98)
		if confirming and faded and selected_scale > 1.001 and selected_scale < 1.081:
			return {"alphas": alphas, "selected_scale": selected_scale, "active_tweens": ui.active_tween_count()}
		await suite.process_frame
	return {}


func settled(ui: Variant) -> void:
	await until(func() -> bool: return not ui.presentation_busy() and ui.active_tween_count() == 0, "Reward confirmation finishes and leaves no active Tween")
	await frames()


func until(predicate: Callable, label: String) -> bool:
	var deadline: int = Time.get_ticks_msec() + 4000
	while not predicate.call() and Time.get_ticks_msec() < deadline: await suite.process_frame
	var passed: bool = predicate.call()
	suite.check(passed, label)
	return passed


func click(button: Button, label: String) -> void:
	await frames()
	var valid: bool = is_instance_valid(button) and button.is_visible_in_tree() and not button.disabled and suite.root.get_visible_rect().encloses(button.get_global_rect())
	if not valid:
		if not observations.has("invalid_input_targets"): observations["invalid_input_targets"] = []
		observations.invalid_input_targets.append({"label": label, "rect": str(button.get_global_rect()) if is_instance_valid(button) else "invalid", "visible": button.is_visible_in_tree() if is_instance_valid(button) else false, "disabled": button.disabled if is_instance_valid(button) else true, "viewport": str(suite.root.get_visible_rect())})
	suite.check(valid, "Actual reward input targets a visible enabled button: " + label)
	if is_instance_valid(button) and button.is_visible_in_tree() and not button.disabled: await suite.click_at(button.get_global_rect().get_center())


func find_button(buttons: Array, key: String, id: String) -> Button:
	for button: Button in buttons:
		if button.get_meta(key, "") == id: return button
	return null


func push_click(position: Vector2) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = position
		event.global_position = position
		event.pressed = pressed
		suite.root.push_input(event, true)


func push_hover(position: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.position = position
	event.global_position = position
	suite.root.push_input(event, true)


func frames() -> void:
	await suite.process_frame
	await suite.process_frame


func cleanup() -> void:
	if is_instance_valid(suite.run_screen):
		suite.run_screen.shutdown()
		suite.run_screen.free()
	suite.run_screen = null
	suite.battle = null
