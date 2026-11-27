extends "res://tests/stage12a_result_checks.gd"

const Reward12A = preload("res://run/run_reward_model.gd")
const Catalog12A = preload("res://skills/skill_catalog.gd")
const Skill12A = preload("res://skills/skill_data.gd")
const Planner12A = preload("res://skills/skill_offer_planner.gd")
const Synergy12A = preload("res://skills/skill_synergy.gd")
const Resolver12A = preload("res://combat/combat_effect_resolver.gd")
const Effect12A = preload("res://combat/combat_effect_data.gd")
const OfferMode12C = preload("res://run/reward_offer_mode.gd")


func run(test_suite: Variant) -> void:
	suite = test_suite
	observations = {"controlled_combat_fixture": true}
	var before: Dictionary = suite.definitions_snapshot_12a()
	model_checks()
	pool_and_role_checks()
	await reward_ui_evolution_checks()
	await single_survivor_reward_checks()
	await combat_rng_checks()
	suite.check(suite.definitions_snapshot_12a() == before, "Reward planning, Add, Replace, Skip and real casts preserve all shared definitions")
	suite.ecosystem_observations["skill_reward"] = observations


func reward_state(seed_value: int = 42, mode: int = OfferMode12C.Mode.RANDOM_THREE) -> State:
	var state := State.new(seed_value, "", mode, preload("res://run/run_route_profile.gd").ROUTE_PROFILE_V1)
	state.party_members = members()
	state.run_phase = State.RunPhase.SKILL_REWARD
	return state


func definitions(ids: Array) -> Array:
	var values: Array = []
	for id: String in ids:
		var skill := Catalog12A.get_skill(id)
		if skill != null:
			values.append(skill)
	return values


func model_checks() -> void:
	var state := reward_state()
	var pool: Array = Catalog12A.SKILLS.values()
	var pool_before: Array = pool.duplicate()
	var model := Reward12A.new(state, pool)
	var before: Dictionary = state.export_data()
	suite.check(model.begin_reward() and model.recipient_id.is_empty() and not model.resolved and model.reward_generation_count == 0 and model.choose_skill("backstab") == Reward12A.SelectionResult.INVALID and state.export_data() == before, "Two living members require manual recipient and skill selection without automatic rewards")
	suite.check(model.select_member("RUN_DOG_1"), "A living Run member can be selected for its own reward")
	var first: Dictionary = model.get_offer("RUN_DOG_1")
	for repeat: int in 20:
		model.get_offer("RUN_DOG_1")
	suite.check(first.ids.size() == 3 and first.seed == Seeds.reward_seed(42, 0, "RUN_DOG_1", 0) and model.get_offer("RUN_DOG_1") == first and model.reward_generation_count == 1 and model.offers_cache.size() == 1 and state.export_data() == before, "Repeated recipient offer reads reuse the one cached seed and do not reroll or mutate Run state")
	suite.check(model.select_member("RUN_DOG_2"), "The second living recipient can be inspected")
	var second: Dictionary = model.get_offer("RUN_DOG_2")
	suite.check(second.seed == Seeds.reward_seed(42, 0, "RUN_DOG_2", 1) and model.select_member("RUN_DOG_1") and model.get_offer("RUN_DOG_1") == first and model.reward_generation_count == 2, "Switching recipients retains each cached offer and increments generation only for a new cache entry")
	var returned: Dictionary = model.get_offer("RUN_DOG_1")
	returned.ids.clear()
	returned.slots[0].reason = "changed exported copy"
	suite.check(model.get_offer("RUN_DOG_1") == first, "Caller mutation cannot poison cached offer values")
	var replay := Reward12A.new(reward_state(), pool)
	suite.check(replay.begin_reward() and replay.select_member("RUN_DOG_1") and replay.get_offer("RUN_DOG_1") == first and pool == pool_before and model.candidate_pool == pool_before, "Same seed, room, member and Build replay the exact plan without mutating the externally supplied pool")
	suite.check(model.choose_skill("bodyguard") == Reward12A.SelectionResult.INVALID and model.choose_skill("ground_slam_test") == Reward12A.SelectionResult.INVALID and model.choose_skill("unknown_skill") == Reward12A.SelectionResult.INVALID and state.export_data() == before, "Equipped, testing and unknown skills cannot be selected outside the cached offer")
	var chosen: String = first.ids[0]
	suite.check(model.choose_skill(chosen) == Reward12A.SelectionResult.ADDED and model.resolved and state.party_members[0].active_skill_ids == ["bodyguard", "battering_ram", chosen] and state.party_members[0].skills_acquired == 1 and state.party_members[0].skills_replaced == 0 and state.party_members[1].active_skill_ids == ["mark_prey", "rescue_step", ""], "Choosing a legal reward fills only the recipient's first empty slot")
	suite.check(model.last_change.type == "ADD" and model.last_change.slot_index == 2 and model.last_change.skill_id == chosen and model.last_change.build_before == ["bodyguard", "battering_ram", ""] and model.last_change.build_after == state.party_members[0].active_skill_ids and model.last_change.direct_edges_after == Synergy12A.get_direct_edges(definitions(state.party_members[0].active_skill_ids)) and state.selected_rewards == [model.last_change], "Add history records the actual before/after Build and metadata-derived direct synergy edges")
	var committed: Dictionary = state.export_data()
	suite.check(not model.skip() and not model.confirm_replacement(0) and model.choose_skill(chosen) == Reward12A.SelectionResult.INVALID and not model.select_member("RUN_DOG_2") and state.export_data() == committed, "A resolved reward cannot grant another selection, replacement or skip")
	model.last_change.build_after[0] = "mutated change copy"
	suite.check(state.selected_rewards[0].build_after[0] == "bodyguard" and Result.is_plain(state.selected_rewards), "Reward history stores plain independent values without live Runtime or Resource references")
	var full_state := reward_state()
	full_state.party_members[0].active_skill_ids = ["mark_prey", "backstab", "hamstring"]
	var full := Reward12A.new(full_state, pool)
	full.begin_reward()
	full.select_member("RUN_DOG_1")
	var full_offer: Dictionary = full.get_offer("RUN_DOG_1")
	var full_before: Dictionary = full_state.export_data()
	var replacement: String = full_offer.ids[0]
	suite.check(full.choose_skill(replacement) == Reward12A.SelectionResult.NEEDS_REPLACEMENT and full.pending_skill_id == replacement and not full.resolved and full_state.export_data() == full_before, "A full three-skill Build waits for replacement confirmation without changing its loadout")
	suite.check(not full.confirm_replacement(-1) and not full.confirm_replacement(3) and not full.select_member("RUN_DOG_2") and full_state.export_data() == full_before, "Invalid replacement slots and recipient switching cannot change a pending replacement")
	full.cancel_replacement()
	suite.check(full.pending_skill_id.is_empty() and full.get_offer("RUN_DOG_1") == full_offer and full.reward_generation_count == 1 and full_state.export_data() == full_before, "Cancel returns to the exact cached offer with no Build or generation changes")
	full.choose_skill(replacement)
	suite.check(full.confirm_replacement(1) and full_state.party_members[0].active_skill_ids == ["mark_prey", replacement, "hamstring"] and not full_state.party_members[0].active_skill_ids.has("backstab") and full_state.party_members[0].skills_acquired == 1 and full_state.party_members[0].skills_replaced == 1, "Confirmed Slot 2 replacement removes its old skill and occupies the same slot")
	suite.check(full.last_change.replaced_skill_id == "backstab" and full.last_change.slot_index == 1 and full.last_change.direct_edges_before == Synergy12A.get_direct_edges(definitions(["mark_prey", "backstab", "hamstring"])) and full.last_change.direct_edges_after == Synergy12A.get_direct_edges(definitions(full_state.party_members[0].active_skill_ids)), "Replacement history retains the exact old skill and real before/after synergy edges")
	var skipped_state := reward_state()
	var skipped := Reward12A.new(skipped_state, pool)
	skipped.begin_reward()
	skipped.select_member("RUN_DOG_1")
	var skipped_member: Dictionary = skipped_state.party_members[0].export_data()
	suite.check(skipped.skip() and skipped.resolved and skipped.last_change.type == "SKIP", "Skip resolves the reward manually")
	skipped_member.skills_skipped += 1
	suite.check(skipped_state.party_members[0].export_data() == skipped_member and skipped.last_change.build_before == skipped.last_change.build_after and skipped.last_change.direct_edges_before == skipped.last_change.direct_edges_after and skipped_state.current_room_index == 0 and skipped_state.run_phase == State.RunPhase.SKILL_REWARD, "Skip changes only its recorded skip count, adds no compensation and waits for explicit next-room input")
	for phase: int in State.RunPhase.values():
		if phase == State.RunPhase.SKILL_REWARD:
			continue
		var wrong_state := reward_state()
		wrong_state.run_phase = phase as State.RunPhase
		var wrong := Reward12A.new(wrong_state, pool)
		var unchanged: Dictionary = wrong_state.export_data()
		suite.check(not wrong.begin_reward() and not wrong.select_member("RUN_DOG_1") and wrong.get_offer("RUN_DOG_1").is_empty() and not wrong.skip() and wrong_state.export_data() == unchanged, "Reward operations reject the wrong Run phase: " + str(phase))
	observations["cache"] = {"first_seed": first.seed, "first_offer": first.ids, "second_seed": second.seed, "generation_count_after_switches": model.reward_generation_count}


func pool_and_role_checks() -> void:
	var state := reward_state()
	var other_member_pool: Array = definitions(["mark_prey", "rescue_step", "binding_curse"])
	var shared := Reward12A.new(state, other_member_pool)
	shared.begin_reward()
	shared.select_member("RUN_DOG_1")
	suite.check(shared.get_offer("RUN_DOG_1").ids.has("mark_prey") and shared.get_offer("RUN_DOG_1").ids.has("rescue_step"), "A recipient may receive skills currently equipped by its teammate")
	var special := Skill12A.new()
	special.id = "binding_curse"
	special.availability_scope = Skill12A.AvailabilityScope.SPECIAL_FIXED
	var testing := Skill12A.new()
	testing.id = "backstab"
	testing.availability_scope = Skill12A.AvailabilityScope.TEST_ONLY
	var sandbox := Skill12A.new()
	sandbox.id = "arcane_bolt"
	sandbox.sandbox_only = true
	var dirty: Array = Catalog12A.SKILLS.values() + Catalog12A.TEST_SKILLS.values() + [special, testing, sandbox, null, Resource.new(), "unknown_skill", "bodyguard"]
	var dirty_before: Array = dirty.duplicate()
	var filtered := Reward12A.new(reward_state(), dirty)
	filtered.begin_reward()
	filtered.select_member("RUN_DOG_1")
	var offer: Dictionary = filtered.get_offer("RUN_DOG_1")
	suite.check(offer.legal_candidate_count == Catalog12A.SKILLS.size() - 2 and offer.ids.size() == 3 and offer.ids.all(func(id: String) -> bool: return Catalog12A.is_equippable(Catalog12A.get_skill(id)) and not state.party_members[0].active_skill_ids.has(id)) and dirty == dirty_before and int(offer.rejected_counts.scope) >= 5, "Formal reward filtering rejects testing, special, sandbox, invalid, duplicate and recipient-equipped candidates without mutating the pool")
	var empty := Reward12A.new(reward_state(), [special, testing, sandbox, null, "unknown_skill"])
	empty.begin_reward()
	empty.select_member("RUN_DOG_1")
	suite.check(empty.get_offer("RUN_DOG_1").ids.is_empty() and empty.get_offer("RUN_DOG_1").insufficient_candidates and empty.choose_skill("backstab") == Reward12A.SelectionResult.INVALID and empty.skip(), "An invalid-only injected pool does not silently refill from the catalog and can be skipped")
	var builds: Array[Array] = [["bodyguard", "shield_bash", ""], ["mark_prey", "backstab", ""]]
	var complement_sets: Array[Array] = []
	for build: Array in builds:
		var build_state := reward_state(42, OfferMode12C.Mode.SMART_SYNERGY)
		build_state.party_members[0].active_skill_ids.assign(build)
		var build_model := Reward12A.new(build_state, Catalog12A.SKILLS.values())
		build_model.begin_reward()
		build_model.select_member("RUN_DOG_1")
		var plan: Dictionary = build_model.get_offer("RUN_DOG_1")
		var complements: Array = []
		for skill: Skill12A in Catalog12A.SKILLS.values():
			if not build.has(skill.id) and Synergy12A.is_complement(skill, definitions(build)):
				complements.append(skill.id)
		complement_sets.append(complements)
		suite.check(plan.build_skill_ids.size() == 2 and plan.complement_available_count == complements.size() and plan.slots[0].selected_role == "COMPLEMENT" and complements.has(plan.slots[0].skill_id) and not plan.slots[0].matching_pairs.is_empty(), "Complement derives from the current recipient Build's actual setup/payoff metadata: " + str(build))
		for slot: Dictionary in plan.slots:
			var candidate := Catalog12A.get_skill(slot.skill_id)
			var truthful: bool = not slot.matching_pairs.is_empty() if slot.selected_role == "COMPLEMENT" else (not slot.shared_packages.is_empty() and not slot.introduced_tags.is_empty() if slot.selected_role == "BRIDGE" else true)
			suite.check(truthful and candidate != null and not slot.reason.is_empty(), "Each reward role retains truthful metadata and a nonempty explanation: " + slot.selected_role)
	suite.check(complement_sets[0] != complement_sets[1], "Changing the current Build changes its legal Complement set under the same seed")
	var fallback_state := reward_state(42, OfferMode12C.Mode.SMART_SYNERGY)
	fallback_state.party_members[0].active_skill_ids = ["bodyguard", "brace", ""]
	var fallback_pool: Array = []
	for skill: Skill12A in Catalog12A.SKILLS.values():
		if not fallback_state.party_members[0].active_skill_ids.has(skill.id) and skill.skill_family != Skill12A.SkillFamily.DEFENSE and not Synergy12A.is_complement(skill, definitions(fallback_state.party_members[0].active_skill_ids)) and not Synergy12A.is_bridge(skill, definitions(fallback_state.party_members[0].active_skill_ids)):
			fallback_pool.append(skill)
	var fallback := Reward12A.new(fallback_state, fallback_pool)
	fallback.begin_reward()
	fallback.select_member("RUN_DOG_1")
	var fallback_offer: Dictionary = fallback.get_offer("RUN_DOG_1")
	suite.check(fallback_pool.size() >= 3 and fallback_offer.ids.size() == 3 and fallback_offer.complement_available_count == 0 and fallback_offer.bridge_available_count == 0 and fallback_offer.slots[0].requested_role == "COMPLEMENT" and fallback_offer.slots[0].selected_role == "DIVERSITY" and fallback_offer.slots[0].matching_pairs.is_empty(), "Absent Complement and Bridge are explicitly reported as the actual Diversity fallback")
	observations["filtering"] = {"legal_candidates": offer.legal_candidate_count, "rejected_counts": offer.rejected_counts, "fallback_requested": fallback_offer.slots[0].requested_role, "fallback_selected": fallback_offer.slots[0].selected_role}


func evolution_party() -> Array[Member]:
	return [Member.create_for_setup("RUN_DOG_1", "DOG_A", ["mark_prey", "backstab"]), Member.create_for_setup("RUN_DOG_2", "DOG_B", ["bodyguard", "battering_ram"])]


func evolution_seed() -> int:
	var pool: Array = Catalog12A.SKILLS.values()
	for seed_value: int in 4096:
		var first: Dictionary = Planner12A.plan(pool, ["mark_prey", "backstab", ""], Seeds.reward_seed(seed_value, 0, "RUN_DOG_1", 0))
		if not first.ids.has("hamstring") or first.slots[0].selected_role != "COMPLEMENT" or first.slots[1].selected_role != "BRIDGE":
			continue
		var second: Dictionary = Planner12A.plan(pool, ["mark_prey", "backstab", "hamstring"], Seeds.reward_seed(seed_value, 1, "RUN_DOG_1", 2))
		if second.ids.has("binding_curse"):
			return seed_value
	return -1


func find_button(buttons: Array, metadata_key: String, value: Variant) -> Button:
	for button: Button in buttons:
		if button.get_meta(metadata_key, null) == value:
			return button
	return null


func click_button(button: Button, label: String) -> void:
	suite.check(button != null and button.is_visible_in_tree() and not button.disabled, "Real reward control is reachable: " + label)
	if button != null and button.is_visible_in_tree() and not button.disabled:
		await suite.click_at(button.get_global_rect().get_center())
		await suite.process_frame


func click_skill_button(screen: Controller, skill_id: String) -> void:
	var battle: Battle = screen.battle
	var slot: int = battle.current_acting_unit.loadout.active_skill_ids.find(skill_id)
	if slot < 0:
		suite.check(false, "Next Battle has the actual requested skill slot: " + skill_id)
		return
	battle._update_ui()
	await suite.process_frame
	var button: Button = battle.skill_ui.buttons[slot]
	var point: Vector2 = button.get_global_rect().get_center()
	await suite.click_at(screen.battle_container.get_global_transform() * point)
	suite.check(battle.selected_skill == Catalog12A.get_skill(skill_id), "Actual next-Battle skill button selects its formal resource: " + skill_id)


func relocate_enemy_adjacent(battle: Battle, actor: Player) -> Node2D:
	var enemy: Node2D = battle.enemy_units[0]
	for coordinate: Vector2i in battle.grid.get_hex_neighbors(actor.hex_coordinate):
		if not battle.grid.is_blocked(coordinate) and not battle.grid.is_hazard(coordinate):
			battle.grid.set_occupied(enemy.hex_coordinate, false)
			enemy.hex_coordinate = coordinate
			enemy.position = battle.grid.hex_to_pixel(coordinate)
			battle.grid.set_occupied(coordinate, true)
			battle.refresh_enemy_intents()
			return enemy
	suite.check(false, "Controlled cast fixture has an empty adjacent enemy cell")
	return enemy


func finish_to_reward(screen: Controller) -> void:
	var battle: Battle = screen.battle
	for enemy: Node2D in battle.enemy_units.duplicate():
		enemy.take_damage(enemy.hp)
	await suite.process_frame
	await suite.process_frame
	suite.battle = null
	suite.check(not is_instance_valid(battle) and screen.battle == null and screen.run_state.run_phase == State.RunPhase.SKILL_REWARD and screen.reward_ui.visible and not screen.reward_model.resolved, "Actual nonfinal victory releases Battle and opens an unresolved reward")


func reward_ui_evolution_checks() -> void:
	var seed_value := evolution_seed()
	suite.check(seed_value >= 0, "A deterministic official-pool seed supplies Hamstring Add and Binding Curse replacement fixtures")
	if seed_value < 0:
		return
	var screen := await fresh()
	suite.check(screen.set_reward_offer_mode(OfferMode12C.Mode.SMART_SYNERGY), "Legacy Build-evolution fixture explicitly enables SMART_SYNERGY")
	suite.check(start_battle_fixture(screen, seed_value, evolution_party()), "Build evolution enters a real two-member Run with Mark Prey and Backstab")
	await bind_battle(screen)
	await finish_to_reward(screen)
	var ui: Variant = screen.reward_ui
	suite.check(ui.offer_buttons.is_empty() and ui.next_button.disabled and screen.reward_model.recipient_id.is_empty() and not screen.advance_room(), "Reward starts at recipient choice and blocks next Battle until resolved")
	await suite.capture("12a-07-reward-recipient")
	await click_button(find_button(ui.recipient_buttons, "run_member_id", "RUN_DOG_1"), "recipient A")
	var offer: Dictionary = screen.reward_model.get_offer("RUN_DOG_1")
	suite.check(ui.offer_buttons.size() == 3 and ui.offer_labels.size() == 3 and offer.ids.has("hamstring") and screen.run_state.party_members[0].active_skill_ids == ["mark_prey", "backstab", ""], "Actual recipient click displays three manual skill choices without modifying its Build")
	for index: int in offer.slots.size():
		var slot: Dictionary = offer.slots[index]
		var text: String = ui.offer_labels[index].text
		var tooltip: String = ui.offer_buttons[index].tooltip_text
		var definition := Catalog12A.get_skill(slot.skill_id)
		suite.check(ui.offer_buttons[index].text.contains(definition.display_name) and text.contains(definition.description) and text.contains("行动点") and text.contains("冷却") and text.contains("范围") and tooltip.contains(slot.selected_role) and tooltip.contains("Setup") and tooltip.contains("Payoff") and tooltip.contains("Package"), "Compact Skill card keeps cost and effect visible while its tooltip preserves formal tags and actual Smart role: " + slot.skill_id)
	await suite.capture("12a-08-complement-reward")
	await suite.capture("12a-09-bridge-reward")
	await suite.capture("12a-10-wildcard-reward")
	await click_button(find_button(ui.recipient_buttons, "run_member_id", "RUN_DOG_2"), "recipient B")
	await click_button(find_button(ui.recipient_buttons, "run_member_id", "RUN_DOG_1"), "cached recipient A")
	suite.check(screen.reward_model.get_offer("RUN_DOG_1") == offer and screen.reward_model.reward_generation_count == 2, "Actual recipient buttons switch back to the original cached options")
	await click_button(find_button(ui.offer_buttons, "skill_id", "hamstring"), "Add Hamstring")
	suite.check(screen.reward_model.resolved and screen.run_state.run_phase == State.RunPhase.SKILL_REWARD and screen.run_state.party_members[0].active_skill_ids == ["mark_prey", "backstab", "hamstring"] and not ui.next_button.disabled and ui.change_label.visible, "Actual reward click adds Hamstring to Slot 3 and waits on the change screen")
	await suite.capture("12a-11-skill-add")
	await suite.capture("12a-28-build-change-summary")
	await click_button(ui.next_button, "next Battle after Add")
	suite.check(finish_route_fixture(screen), "Explicit reward Next follows a selected Utility Skip and selected next Battle")
	var battle: Battle = await bind_battle(screen)
	if battle == null:
		return
	var actor: Player = battle.player_units[0]
	var enemy: Node2D = relocate_enemy_adjacent(battle, actor)
	suite.check(actor.loadout.active_skill_ids == ["mark_prey", "backstab", "hamstring"] and not ui.visible and battle.skill_ui.buttons[2].text.contains(Catalog12A.get_skill("hamstring").display_name), "Next real Battle uses the evolved three-skill Build in its actual skill HUD")
	await click_skill_button(screen, "mark_prey")
	await click_hex(screen, enemy.hex_coordinate)
	suite.check(enemy.statuses.has("vulnerable") and actor.ap == actor.max_ap - 1, "Real Mark Prey provides the Vulnerable setup for the newly rewarded Hamstring")
	var hp_before: int = enemy.hp
	var expected: int = Resolver12A.effect_preview(actor, enemy, Catalog12A.get_skill("hamstring").effects[0]).final
	await click_skill_button(screen, "hamstring")
	await suite.capture("12a-12-next-battle-new-skill")
	await click_hex(screen, enemy.hex_coordinate)
	suite.check(enemy.hp == maxi(0, hp_before - expected) and enemy.statuses.has("rooted") and actor.ap == actor.max_ap - 2 and actor.skill_cooldowns.get("hamstring") == Catalog12A.get_skill("hamstring").cooldown and actor.action_memory.used_active_skill_this_turn, "Rewarded Hamstring truly resolves formal scaling, Vulnerable damage and its existing conditional Rooted effect with AP/CD/Memory")
	await finish_to_reward(screen)
	await click_button(find_button(ui.recipient_buttons, "run_member_id", "RUN_DOG_1"), "full recipient A")
	var full_offer: Dictionary = screen.reward_model.get_offer("RUN_DOG_1")
	var before: Dictionary = screen.run_state.export_data()
	suite.check(full_offer.ids.has("binding_curse") and screen.reward_model.reward_generation_count == 3 and screen.run_state.party_members[0].active_skill_ids.size() == 3, "The next reward plans against the full evolved Build with the next generation seed")
	await suite.capture("12a-17-three-skill-full")
	await click_button(find_button(ui.offer_buttons, "skill_id", "binding_curse"), "choose replacement skill")
	suite.check(screen.reward_model.pending_skill_id == "binding_curse" and not screen.reward_model.resolved and ui.replacement_buttons.size() == 3 and ui.confirm_button.disabled and screen.run_state.export_data() == before, "Actual full-slot reward opens replacement UI and waits for a slot plus confirmation")
	await suite.capture("12a-18-replace-ui")
	await click_button(ui.cancel_button, "cancel replacement")
	suite.check(screen.reward_model.pending_skill_id.is_empty() and screen.reward_model.get_offer("RUN_DOG_1") == full_offer and screen.reward_model.reward_generation_count == 3 and screen.run_state.export_data() == before, "Actual Cancel returns the same cached offers without changing the full Build")
	await click_button(find_button(ui.offer_buttons, "skill_id", "binding_curse"), "choose replacement again")
	await click_button(find_button(ui.replacement_buttons, "slot_index", 1), "choose old Slot 2")
	suite.check(not ui.confirm_button.disabled and screen.run_state.export_data() == before and not screen.reward_model.resolved, "Selecting an old skill alone does not commit the replacement")
	await click_button(ui.confirm_button, "confirm Slot 2 replacement")
	suite.check(screen.reward_model.resolved and screen.run_state.party_members[0].active_skill_ids == ["mark_prey", "binding_curse", "hamstring"] and screen.reward_model.last_change.replaced_skill_id == "backstab", "Actual confirmation replaces only old Slot 2 and shows the new Build")
	await suite.capture("12a-19-replaced-build")
	await click_button(ui.next_button, "next Battle after replacement")
	suite.check(finish_route_fixture(screen), "Explicit reward Next follows a selected Utility Skip and selected next Battle")
	battle = await bind_battle(screen)
	if battle == null:
		return
	actor = battle.player_units[0]
	enemy = relocate_enemy_adjacent(battle, actor)
	suite.check(actor.loadout.active_skill_ids == ["mark_prey", "binding_curse", "hamstring"] and not battle.skill_unavailable_reason(Catalog12A.get_skill("backstab")).is_empty() and battle.skill_unavailable_reason(Catalog12A.get_skill("binding_curse")).is_empty(), "Next Battle owns the new Slot 2 and rejects the removed Backstab")
	await click_skill_button(screen, "binding_curse")
	await click_hex(screen, enemy.hex_coordinate)
	suite.check(enemy.statuses.has("rooted") and actor.ap == actor.max_ap - 1 and actor.skill_cooldowns.get("binding_curse") == Catalog12A.get_skill("binding_curse").cooldown and actor.action_memory.used_active_skill_this_turn, "Replacement skill truly casts through the existing resolver and pays AP/CD while recording Memory")
	await finish_to_reward(screen)
	await click_button(find_button(ui.recipient_buttons, "run_member_id", "RUN_DOG_1"), "skip recipient A")
	var unchanged_member: Dictionary = screen.run_state.party_members[0].export_data()
	await click_button(ui.skip_button, "skip reward")
	unchanged_member.skills_skipped += 1
	suite.check(screen.reward_model.resolved and screen.reward_model.last_change.type == "SKIP" and screen.run_state.party_members[0].export_data() == unchanged_member and screen.run_state.run_phase == State.RunPhase.SKILL_REWARD and screen.battle == null, "Actual Skip preserves Build, HP, Stress and other counters, grants no compensation and waits for Next")
	await suite.capture("12a-20-skip-reward")
	observations["evolution"] = {"run_seed": seed_value, "added_skill": "hamstring", "added_skill_real_cast": true, "replaced_slot_index": 1, "removed_skill": "backstab", "replacement_skill": "binding_curse", "replacement_real_cast": true, "selected_rewards": screen.run_state.selected_rewards.duplicate(true)}


func single_survivor_reward_checks() -> void:
	var screen := await fresh()
	suite.check(start_battle_fixture(screen, 42, members()), "Single-survivor reward fixture enters a real Run")
	var battle := await bind_battle(screen)
	if battle == null:
		return
	battle.player_units[0].take_damage(battle.player_units[0].hp)
	await finish_to_reward(screen)
	var ui: Variant = screen.reward_ui
	var dead_button := find_button(ui.recipient_buttons, "run_member_id", "RUN_DOG_1")
	var before: Dictionary = screen.run_state.export_data()
	suite.check(dead_button != null and dead_button.disabled and screen.reward_model.recipient_id == "RUN_DOG_2" and screen.reward_model.reward_generation_count == 1 and ui.offer_buttons.size() == 3 and not screen.reward_model.resolved and screen.run_state.party_members[1].active_skill_ids[2].is_empty(), "A single survivor is automatically the recipient while dead member selection is disabled and the skill remains manual")
	suite.check(not screen.select_reward_member("RUN_DOG_1") and screen.reward_model.get_offer("RUN_DOG_1").is_empty() and screen.run_state.export_data() == before, "A dead member cannot receive or generate a reward through Controller or model APIs")


func battle_random_snapshot(battle: Battle) -> Dictionary:
	var queue: Array = []
	for entry: Initiative in battle.initiative_queue:
		queue.append([String(entry.unit.name), entry.hidden_roll, entry.initiative_score, entry.stable_order])
	var hand: Array = []
	var draw: Array = []
	for card: RefCounted in battle.deck.hand:
		hand.append([card.instance_id, card.data.id])
	for card: RefCounted in battle.deck.draw_pile:
		draw.append([card.instance_id, card.data.id])
	var enemies: Array = []
	for enemy: Node2D in battle.enemy_units:
		enemies.append({"id": String(enemy.name), "hex": [enemy.hex_coordinate.x, enemy.hex_coordinate.y], "intent": Result.copy_plain(battle._intent_data(enemy.intent))})
	return {"queue": queue, "hand": hand, "draw": draw, "enemies": enemies, "encounter_id": battle.encounter_data.encounter_id}


func next_battle_after_planner(extra_reads: bool) -> Dictionary:
	var screen := await fresh()
	suite.check(start_battle_fixture(screen, 42, members()), "Combat RNG isolation fixture starts its actual Run")
	await bind_battle(screen)
	await finish_to_reward(screen)
	screen.select_reward_member("RUN_DOG_1")
	if extra_reads:
		for repeat: int in 30:
			screen.reward_model.get_offer("RUN_DOG_1")
			Planner12A.plan(Catalog12A.SKILLS.values(), screen.run_state.party_members[0].active_skill_ids, repeat)
		screen.select_reward_member("RUN_DOG_2")
		screen.select_reward_member("RUN_DOG_1")
	suite.check(screen.skip_reward() and advance_battle_fixture(screen), "Unchanged Build advances after its explicit skipped reward")
	var battle: Battle = screen.battle
	if battle == null:
		return {}
	battle.enemy_turn_delay = 60.0
	return battle_random_snapshot(battle)


func combat_rng_checks() -> void:
	var ordinary: Dictionary = await next_battle_after_planner(false)
	var extra: Dictionary = await next_battle_after_planner(true)
	suite.check(not ordinary.is_empty() and extra == ordinary, "Extra cached reads, recipient switches and Planner calls cannot change the next Battle's encounter, Initiative dice, deck order or initial enemy intentions")
	observations["combat_rng_isolation"] = {"same_next_battle": extra == ordinary, "next_encounter_id": ordinary.get("encounter_id", ""), "initiative": ordinary.get("queue", []), "hand": ordinary.get("hand", [])}
