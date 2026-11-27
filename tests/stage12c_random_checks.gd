extends Resource

const Mode = preload("res://run/reward_offer_mode.gd")
const RandomPlanner = preload("res://run/random_three_offer_planner.gd")
const State = preload("res://run/run_state.gd")
const Seeds = preload("res://run/run_seed.gd")
const Helpers = preload("res://tests/stage12a_result_checks.gd")
const SkillModel = preload("res://run/run_reward_model.gd")
const CardModel = preload("res://run/run_card_reward_model.gd")
const TraitModel = preload("res://run/run_trait_reward_model.gd")
const Skills = preload("res://skills/skill_catalog.gd")
const SkillData = preload("res://skills/skill_data.gd")
const Cards = preload("res://cards/card_catalog.gd")
const Traits = preload("res://traits/trait_catalog.gd")
const TraitData = preload("res://traits/trait_data.gd")
const SmartSkills = preload("res://skills/skill_offer_planner.gd")
const SmartCards = preload("res://cards/card_offer_planner.gd")
const SmartTraits = preload("res://traits/trait_offer_planner.gd")
const Synergy = preload("res://run/run_offer_synergy.gd")
const RouteNode = preload("res://run/run_route_node_data.gd")
const Diagnostics = preload("res://run/run_diagnostics.gd")
const Result = preload("res://run/battle_result_data.gd")
const TestCard = preload("res://cards/data/leash_test.tres")

var suite: Variant
var helpers: Resource
var observations: Dictionary = {"seed_count_per_domain": 1000, "frequency_interpretation": "Finite deterministic seed observations; occurrence counts do not prove a uniform distribution."}


func run(test_suite: Variant) -> void:
	suite = test_suite
	helpers = Helpers.new()
	helpers.suite = suite
	planner_checks()
	filter_checks()
	var skill: Dictionary = skill_model_checks()
	var card: Dictionary = card_model_checks()
	strategy_checks()
	diagnostic_checks(skill, card)
	await controller_checks()
	suite.ecosystem_observations["random_three_rewards"] = observations.duplicate(true)


func planner_checks() -> void:
	var skill_pool: Array = Skills.SKILLS.values()
	var card_pool: Array = Cards.get_cards()
	var reversed_skills: Array = skill_pool.duplicate()
	var reversed_cards: Array = card_pool.duplicate()
	reversed_skills.reverse()
	reversed_cards.reverse()
	var equipped: Array = ["bodyguard", "battering_ram", ""]
	var deck: Array = Cards.initial_deck_ids()
	var skill_frequency: Dictionary = {}
	var card_frequency: Dictionary = {}
	var skill_offers: Dictionary = {}
	var card_offers: Dictionary = {}
	var stable := true
	var ordered := true
	var legal := true
	var truthful := true
	var plain := true
	var before_skills: Array = skill_pool.duplicate()
	var before_cards: Array = card_pool.duplicate()
	for seed_value: int in 1000:
		var skill: Dictionary = RandomPlanner.plan_skills(skill_pool, equipped, seed_value)
		var card: Dictionary = RandomPlanner.plan_cards(card_pool, deck, seed_value)
		stable = stable and skill == RandomPlanner.plan_skills(skill_pool, equipped, seed_value) and card == RandomPlanner.plan_cards(card_pool, deck, seed_value)
		ordered = ordered and skill == RandomPlanner.plan_skills(reversed_skills, equipped, seed_value) and card == RandomPlanner.plan_cards(reversed_cards, deck, seed_value)
		legal = legal and distinct(skill.ids) and distinct(card.ids) and skill.ids.size() == 3 and card.ids.size() == 3 and skill.legal_candidate_count == Skills.SKILLS.size() - 2 and card.legal_candidate_count == Cards.CARDS.size()
		truthful = truthful and random_metadata(skill) and random_metadata(card)
		plain = plain and Result.is_plain(skill) and Result.is_plain(card)
		for id: String in skill.ids:
			legal = legal and Skills.is_equippable(Skills.get_skill(id)) and not equipped.has(id)
			skill_frequency[id] = int(skill_frequency.get(id, 0)) + 1
		for id: String in card.ids:
			legal = legal and Cards.is_playable(Cards.get_card(id)) and deck.count(id) < 3
			card_frequency[id] = int(card_frequency.get(id, 0)) + 1
		skill_offers["|".join(skill.ids)] = true
		card_offers["|".join(card.ids)] = true
	suite.check(stable, "Each of 1000 Skill and 1000 Card seeds exactly reproduces the complete Random plan")
	suite.check(ordered and skill_pool == before_skills and card_pool == before_cards, "Candidate input order never changes Random offers or mutates either caller-owned pool across 1000 seeds")
	suite.check(legal, "All 2000 Random plans contain three distinct formal legal choices, excluding equipped skills and capped cards")
	suite.check(truthful and plain, "Random slots carry truthful RANDOM roles, no fabricated synergy evidence, and only plain owned values")
	suite.check(skill_offers.size() > 1 and card_offers.size() > 1 and sum_counts(skill_frequency) == 3000 and sum_counts(card_frequency) == 3000, "Finite observations vary between seeds and account for every offered Skill and Card exactly once")
	seed(912605)
	var expected: Array = [randi(), randi()]
	seed(912605)
	var actual: Array = [randi()]
	RandomPlanner.plan_skills(skill_pool, equipped, 59)
	RandomPlanner.plan_cards(card_pool, deck, 59)
	RandomPlanner.sample_ids(["c", "a", "b", "b"], 59)
	actual.append(randi())
	suite.check(actual == expected, "Skill, Card and raw Random sampling use isolated local RNG without consuming the global RNG stream")
	var local := RandomNumberGenerator.new()
	local.seed = 42
	var local_before: int = local.state
	RandomPlanner.plan_skills(skill_pool, equipped, 42)
	RandomPlanner.plan_cards(card_pool, deck, 42)
	suite.check(local.state == local_before, "An independently seeded initiative or deck-style RNG retains its exact state during planning")
	var sampled: Array[String] = RandomPlanner.sample_ids(["c", "a", "b", "b"], 42, 3)
	suite.check(sampled.size() == 3 and distinct(sampled) and sampled == RandomPlanner.sample_ids(["b", "c", "a", "b"], 42, 3) and RandomPlanner.sample_ids([], 42).is_empty() and RandomPlanner.sample_ids(["x"], 42, 0).is_empty(), "Raw sampling sorts and deduplicates IDs, samples without replacement and respects empty or zero-size requests")
	observations["skill_sampling"] = {"seeds": 1000, "frequency": skill_frequency, "unique_ordered_offers": skill_offers.size(), "legal_candidates": Skills.SKILLS.size() - 2}
	observations["card_sampling"] = {"seeds": 1000, "frequency": card_frequency, "unique_ordered_offers": card_offers.size(), "legal_candidates": Cards.CARDS.size()}


func filter_checks() -> void:
	var skill_ids: Array = ["mend", "pounce", "guard_breaker"]
	var card_ids: Array = ["strike", "dash", "first_aid"]
	for count: int in range(4):
		var skill: Dictionary = RandomPlanner.plan_skills(skill_ids.slice(0, count), [], 91)
		var card: Dictionary = RandomPlanner.plan_cards(card_ids.slice(0, count), [], 91)
		suite.check(skill.ids.size() == count and card.ids.size() == count and skill.legal_candidate_count == count and card.legal_candidate_count == count and skill.insufficient_candidates == (count < 3) and card.insufficient_candidates == (count < 3), "External pools with 0, 1, 2 or 3 legal definitions return precisely their size without compensation: " + str(count))
	var fixed := SkillData.new()
	fixed.id = "UNREGISTERED_SPECIAL_FIXED"
	fixed.availability_scope = SkillData.AvailabilityScope.SPECIAL_FIXED
	var dirty_skills: Array = [Skills.get_skill("mend"), "mend", "UNKNOWN", null, Skills.get_skill("ground_slam_test"), fixed, "bodyguard", "pounce"]
	var filtered: Dictionary = RandomPlanner.plan_skills(dirty_skills, ["bodyguard", "battering_ram", ""], 3)
	suite.check(filtered.ids.size() == 2 and filtered.ids.has("mend") and filtered.ids.has("pounce") and filtered.rejected_counts.duplicate == 1 and filtered.rejected_counts.unknown == 1 and filtered.rejected_counts.invalid == 1 and filtered.rejected_counts.scope == 2 and filtered.rejected_counts.equipped == 1, "External Skill pools filter duplicate, unknown, invalid, TEST, SPECIAL and already-equipped candidates without leaking scope")
	var dirty_cards: Array = [Cards.get_card("strike"), "strike", "UNKNOWN", TestCard, null, "dash"]
	var capped: Array = ["strike", "strike", "strike"]
	var filtered_cards: Dictionary = RandomPlanner.plan_cards(dirty_cards, capped, 3, 3)
	suite.check(filtered_cards.ids == ["dash"] and filtered_cards.legal_candidate_count == 1 and filtered_cards.rejected_counts.copy_cap == 2 and filtered_cards.rejected_counts.unknown == 1 and filtered_cards.rejected_counts.test_only == 1 and filtered_cards.rejected_counts.invalid == 1, "External Card pools apply the real maximum-copy cap while excluding unknown, TEST and invalid candidates")
	var duplicated_cards: Dictionary = RandomPlanner.plan_cards(dirty_cards, [], 3)
	suite.check(duplicated_cards.ids.size() == 2 and duplicated_cards.rejected_counts.duplicate == 1 and duplicated_cards.ids.has("strike") and duplicated_cards.ids.has("dash"), "Under-cap duplicate physical or ID candidates still offer one definition each")
	var excluded_skills: Dictionary = RandomPlanner.plan_skills(["bodyguard", "battering_ram"], ["bodyguard", "battering_ram", ""], 91)
	var excluded_cards: Dictionary = RandomPlanner.plan_cards(["strike"], capped, 91)
	suite.check(excluded_skills.ids.is_empty() and excluded_cards.ids.is_empty() and excluded_skills.insufficient_candidates and excluded_cards.insufficient_candidates, "An external pool wholly filtered by equipped or cap rules stays empty")
	suite.check(RandomPlanner.plan_cards(["strike"], ["strike", "strike"], 91, 2).ids.is_empty() and RandomPlanner.plan_cards(["strike"], ["strike", "strike"], 91, 3).ids == ["strike"], "Card filtering obeys the supplied copy cap instead of hardcoding three")
	observations["external_filtering"] = {"skills": filtered, "cards": filtered_cards, "under_cap_duplicates": duplicated_cards}


func skill_state(seed_value: int = 42, mode: int = Mode.Mode.RANDOM_THREE) -> State:
	var state := State.new(seed_value, "", mode, preload("res://run/run_route_profile.gd").ROUTE_PROFILE_V1)
	state.party_members = helpers.members()
	state.run_phase = State.RunPhase.SKILL_REWARD
	return state


func card_state(seed_value: int = 42, mode: int = Mode.Mode.RANDOM_THREE) -> State:
	var state := State.new(seed_value, "", mode, preload("res://run/run_route_profile.gd").ROUTE_PROFILE_V1)
	state.party_members = helpers.members()
	if not state.initialize_route_graph().is_empty() or not state.transition_to(State.RunPhase.READY) or not state.transition_to(State.RunPhase.ROUTE_SELECTION): return state
	if not state.select_route_node(state.route_graph.get_available_node_ids()[0]): return state
	state.transition_to(State.RunPhase.IN_BATTLE)
	state.transition_to(State.RunPhase.BATTLE_RESULT)
	state.complete_route_node({"result_type": "VICTORY", "controlled_data_fixture": true})
	state.transition_to(State.RunPhase.SKILL_REWARD)
	state.transition_to(State.RunPhase.ROUTE_SELECTION)
	for id: String in state.route_graph.get_available_node_ids():
		if state.route_graph.get_node(id).node_type == RouteNode.NodeType.CARD_REWARD:
			state.select_route_node(id)
			break
	return state


func trait_state(mode: int) -> State:
	var state := card_state(42, mode)
	state.complete_route_node({"type": "SKIP", "controlled_data_fixture": true})
	state.transition_to(State.RunPhase.ROUTE_SELECTION)
	state.select_route_node(state.route_graph.get_available_node_ids()[0])
	state.transition_to(State.RunPhase.IN_BATTLE)
	state.transition_to(State.RunPhase.BATTLE_RESULT)
	state.complete_route_node({"result_type": "VICTORY", "controlled_data_fixture": true})
	state.transition_to(State.RunPhase.SKILL_REWARD)
	state.transition_to(State.RunPhase.ROUTE_SELECTION)
	for id: String in state.route_graph.get_available_node_ids():
		if state.route_graph.get_node(id).node_type == RouteNode.NodeType.TRAIT_REWARD:
			state.select_route_node(id)
			break
	return state


func skill_model_checks() -> Dictionary:
	var state := skill_state()
	var model := SkillModel.new(state, Skills.SKILLS.values())
	suite.check(model.begin_reward() and model.select_member("RUN_DOG_1"), "Random Skill model starts with a real living reward recipient")
	var first: Dictionary = model.get_offer("RUN_DOG_1")
	var expected: Dictionary = RandomPlanner.plan_skills(model.candidate_pool, state.party_members[0].active_skill_ids, Seeds.reward_seed(42, 0, "RUN_DOG_1", 0))
	suite.check(first == expected and random_metadata(first), "Default Random Skill model delegates exactly to the plain three-choice planner")
	for attempt: int in 20: model.get_offer("RUN_DOG_1")
	model.select_member("RUN_DOG_2")
	var second: Dictionary = model.get_offer("RUN_DOG_2")
	model.select_member("RUN_DOG_1")
	suite.check(model.get_offer("RUN_DOG_1") == first and second.seed == Seeds.reward_seed(42, 0, "RUN_DOG_2", 1) and model.reward_generation_count == 2 and model.offers_cache.size() == 2, "Refreshing and switching recipients reuses each room-member cache without reroll")
	var exported: Dictionary = model.get_offer("RUN_DOG_1")
	exported.ids.clear()
	exported.slots[0].selected_role = "FAKE"
	suite.check(model.get_offer("RUN_DOG_1") == first, "Exported Random Skill offers cannot mutate the live nested cache")
	var id: String = first.ids[0]
	suite.check(model.choose_skill(id) == SkillModel.SelectionResult.ADDED and model.last_change.selected_role == "RANDOM" and model.last_change.requested_role == "RANDOM", "A Random Skill claim fills one empty slot and records its actual RANDOM role")
	var committed: Dictionary = state.export_data()
	suite.check(model.choose_skill(id) == SkillModel.SelectionResult.INVALID and not model.skip() and state.export_data() == committed, "A resolved Random Skill reward rejects repeated acquisition and Skip atomically")
	var full_state := skill_state()
	full_state.party_members[0].active_skill_ids = ["mark_prey", "backstab", "hamstring"]
	var full := SkillModel.new(full_state, Skills.SKILLS.values())
	full.begin_reward()
	full.select_member("RUN_DOG_1")
	var offer: Dictionary = full.get_offer("RUN_DOG_1")
	var before: Dictionary = full_state.export_data()
	var replacement: String = offer.ids[0]
	suite.check(full.choose_skill(replacement) == SkillModel.SelectionResult.NEEDS_REPLACEMENT and not full.select_member("RUN_DOG_2") and full_state.export_data() == before, "A full Random Build waits for replacement confirmation without granting or switching recipient")
	full.cancel_replacement()
	suite.check(full.pending_skill_id.is_empty() and full.get_offer("RUN_DOG_1") == offer and full.reward_generation_count == 1 and full_state.export_data() == before, "Cancelling a replacement returns the exact cached Random offer and unchanged Build")
	full.choose_skill(replacement)
	suite.check(full.confirm_replacement(1) and full_state.party_members[0].active_skill_ids[1] == replacement and full_state.selected_rewards.size() == 1 and not full.confirm_replacement(1), "One confirmed Random replacement grants once and retains its chosen slot")
	full_state.current_room_index = 1
	suite.check(full.begin_reward() and full.select_member("RUN_DOG_1"), "The same recipient can enter a later Skill reward room")
	var next_room: Dictionary = full.get_offer("RUN_DOG_1")
	suite.check(next_room.seed == Seeds.reward_seed(42, 1, "RUN_DOG_1", 1) and full.reward_generation_count == 2 and full.offers_cache.size() == 2 and full.offers_cache["0|RUN_DOG_1"] == offer, "Skill cache scope includes room and member, generating the next room once while preserving the original room's plan")
	observations["skill_cache"] = {"first": first, "second": second, "generation_count": model.reward_generation_count, "cancelled_replacement_offer": offer}
	return {"state": state, "model": model}


func card_model_checks() -> Dictionary:
	var state := card_state()
	var model := CardModel.new(state)
	suite.check(state.run_phase == State.RunPhase.CARD_REWARD and model.begin_node(), "Random Card model enters a real selected Card route node")
	var offer: Dictionary = model.get_offer()
	var expected: Dictionary = RandomPlanner.plan_cards(model.candidate_pool, state.run_deck_state.card_definition_ids, Seeds.card_reward_seed(42, state.current_node_id, 0), state.run_deck_state.max_copy_per_card)
	suite.check(offer == expected and random_metadata(offer), "Default Random Card model delegates exactly to the plain three-choice planner")
	for attempt: int in 20: model.begin_node()
	var exported: Dictionary = model.get_offer()
	exported.ids.clear()
	exported.slots[0].selected_role = "FAKE"
	suite.check(model.get_offer() == offer and model.reward_generation_count == 1 and model.offer_history.size() == 1 and state.card_offer_history.size() == 1, "Reopening, refreshing and exported-copy mutation cannot reroll or poison a cached Card node")
	var restored := CardModel.new(state)
	suite.check(restored.begin_node() and restored.get_offer() == offer and restored.reward_generation_count == 1, "Reconstructing the Card model restores the exact node offer from plain history")
	var chosen: String = offer.ids[0]
	var before: int = state.run_deck_state.card_definition_ids.size()
	suite.check(model.choose_card(chosen) and state.run_deck_state.card_definition_ids.size() == before + 1 and model.last_change.selected_role == "RANDOM", "One Random Card claim adds exactly one persistent definition and records RANDOM")
	var committed: Dictionary = state.export_data()
	suite.check(not model.choose_card(chosen) and not model.skip() and state.export_data() == committed and restored.begin_node() and not restored.choose_card(chosen), "Repeated Random Card claim, Skip and a second stale model cannot duplicate an acquired reward")
	var after := CardModel.new(state)
	suite.check(after.begin_node() and after.resolved and after.get_offer() == offer and not after.choose_card(chosen), "Reconstruction after a claim retains the original Random node offer and its resolved state")
	var next_state := card_state()
	var next_model := CardModel.new(next_state)
	next_model.begin_node()
	var original_node: String = next_state.current_node_id
	var original_plan: Dictionary = next_model.get_offer()
	next_model.skip()
	next_state.complete_route_node(next_model.last_change)
	next_state.transition_to(State.RunPhase.ROUTE_SELECTION)
	for step: int in 6:
		if next_state.run_phase != State.RunPhase.ROUTE_SELECTION: break
		var available: Array[String] = next_state.route_graph.get_available_node_ids()
		var chosen_node: String = available[0]
		for id: String in available:
			if next_state.route_graph.get_node(id).node_type == RouteNode.NodeType.CARD_REWARD: chosen_node = id
		next_state.select_route_node(chosen_node)
		if next_state.run_phase == State.RunPhase.CARD_REWARD: break
		if next_state.run_phase == State.RunPhase.ENTERING_BATTLE:
			next_state.transition_to(State.RunPhase.IN_BATTLE)
			next_state.transition_to(State.RunPhase.BATTLE_RESULT)
			next_state.complete_route_node({"result_type": "VICTORY", "controlled_data_fixture": true})
			next_state.transition_to(State.RunPhase.SKILL_REWARD)
			next_state.transition_to(State.RunPhase.ROUTE_SELECTION)
		else:
			next_state.complete_route_node({"type": "SKIP", "controlled_data_fixture": true})
			next_state.transition_to(State.RunPhase.ROUTE_SELECTION)
	suite.check(next_state.current_node_id != original_node and next_state.run_phase == State.RunPhase.CARD_REWARD and next_model.begin_node(), "Real route transitions reach a distinct later Card node")
	var later_plan: Dictionary = next_model.get_offer()
	suite.check(next_model.reward_generation_count == 2 and next_model.offers_cache.size() == 2 and next_model.offers_cache[original_node] == original_plan and later_plan.seed == Seeds.card_reward_seed(42, next_state.current_node_id, 1), "Card cache scope includes node ID, preserving the old node and generating exactly one later-node plan")
	observations["card_cache"] = {"node_id": state.current_node_id, "offer": offer, "generation_count": model.reward_generation_count, "deck_size_before": before, "deck_size_after": state.run_deck_state.card_definition_ids.size()}
	return {"state": state, "model": model}


func strategy_checks() -> void:
	var state := skill_state(42, Mode.Mode.SMART_SYNERGY)
	var skill_model := SkillModel.new(state, Skills.SKILLS.values())
	skill_model.begin_reward()
	skill_model.select_member("RUN_DOG_1")
	var skill: Dictionary = skill_model.get_offer("RUN_DOG_1")
	suite.check(skill == SmartSkills.plan(skill_model.candidate_pool, state.party_members[0].active_skill_ids, Seeds.reward_seed(42, 0, "RUN_DOG_1", 0)), "Explicit Smart Skill mode preserves every field of the original synergy planner")
	state = card_state(42, Mode.Mode.SMART_SYNERGY)
	var card_model := CardModel.new(state)
	card_model.begin_node()
	var card: Dictionary = card_model.get_offer()
	suite.check(card == SmartCards.plan(card_model.candidate_pool, Synergy.build_context(state), Seeds.card_reward_seed(42, state.current_node_id, 0), state.run_deck_state.card_definition_ids, state.run_deck_state.max_copy_per_card), "Explicit Smart Card mode preserves every field of the original synergy planner")
	var trait_plans: Array[Dictionary] = []
	for mode: int in [Mode.Mode.RANDOM_THREE, Mode.Mode.SMART_SYNERGY]:
		state = trait_state(mode)
		var trait_model := TraitModel.new(state)
		suite.check(trait_model.begin_node() and trait_model.select_member("RUN_DOG_1"), "Trait reward remains available with either Skill/Card mode: " + str(mode))
		var trait_plan: Dictionary = trait_model.get_offer()
		var seed_value: int = Seeds.trait_reward_seed(42, state.current_node_id, "RUN_DOG_1", 0)
		suite.check(trait_plan == SmartTraits.plan(trait_model.candidate_pool, Synergy.build_context(state, "RUN_DOG_1"), seed_value, state.party_members[0].trait_id, "RUN_DOG_1"), "Trait rewards retain the original strategy and seed with either mode: " + str(mode))
		trait_plans.append(trait_plan)
	suite.check(trait_plans[0] == trait_plans[1], "Changing Skill/Card offer mode does not change the Trait reward policy")
	observations["strategy_compatibility"] = {"smart_skill": skill, "smart_card": card, "unchanged_trait": trait_plans[0]}


func diagnostic_checks(skill: Dictionary, card: Dictionary) -> void:
	var state: State = skill.state
	state.card_offer_history.assign(card.state.card_offer_history)
	state.card_reward_history.assign(card.state.card_reward_history)
	var recorder := Diagnostics.new()
	var metrics: Dictionary = recorder.rebuild(state, skill.model.offer_history, [], {})
	suite.check(metrics.skills_offered_random == 6 and metrics.skills_selected_random == 1 and metrics.cards_offered_random == 3 and metrics.cards_selected_random == 1 and metrics.cards_offered == 3 and metrics.cards_selected == 1, "Diagnostics count actual cached RANDOM offers and selected rewards in their own role")
	suite.check(metrics.skills_offered_complement == 0 and metrics.skills_offered_bridge == 0 and metrics.skills_offered_wildcard == 0 and metrics.skills_offered_diversity == 0 and metrics.skills_selected_complement == 0 and metrics.skills_selected_bridge == 0 and metrics.skills_selected_wildcard == 0 and metrics.skills_selected_diversity == 0 and metrics.cards_offered_complement == 0 and metrics.cards_offered_bridge == 0 and metrics.cards_offered_wildcard == 0 and metrics.cards_selected_complement == 0 and metrics.cards_selected_bridge == 0 and metrics.cards_selected_wildcard == 0, "Random selections are not falsely classified as successful Complement, Bridge, Wildcard or Diversity")
	var duplicated: Array = skill.model.offer_history.duplicate(true)
	duplicated.append_array(skill.model.offer_history.duplicate(true))
	suite.check(recorder.rebuild(state, duplicated, [], {}) == metrics and Result.is_plain(metrics), "Cached Random replay and duplicate offer history never inflate plain diagnostics")
	observations["diagnostics"] = metrics


func controller_checks() -> void:
	var screen: Variant = await helpers.fresh()
	suite.check(State.new(42, "", preload("res://run/reward_offer_mode.gd").Mode.RANDOM_THREE, preload("res://run/run_route_profile.gd").ROUTE_PROFILE_V1).reward_offer_mode == Mode.Mode.RANDOM_THREE and screen.reward_offer_mode == Mode.Mode.RANDOM_THREE, "RunState and the actual new Run controller default to Random Three")
	suite.check(screen.set_reward_offer_mode(Mode.Mode.SMART_SYNERGY) and not screen.set_reward_offer_mode(-1) and screen.prepare_run(42, helpers.members()) and screen.run_state.reward_offer_mode == Mode.Mode.SMART_SYNERGY, "SETUP accepts a valid explicit Smart mode and passes it into the prepared RunState")
	var before: Dictionary = screen.run_state.export_data()
	suite.check(not screen.set_reward_offer_mode(Mode.Mode.RANDOM_THREE) and screen.run_state.export_data() == before, "An active prepared Run rejects offer-mode changes without modifying its state")
	screen.run_state.run_phase = State.RunPhase.RUN_DEFEAT
	suite.check(screen.restart_same_seed() and screen.run_state.run_seed == 42 and screen.run_state.run_phase == State.RunPhase.SETUP and screen.run_state.reward_offer_mode == Mode.Mode.SMART_SYNERGY and screen.reward_offer_mode == Mode.Mode.SMART_SYNERGY, "Restarting the same seed retains the explicitly selected offer mode in controller and fresh setup state")
	suite.check(screen.set_reward_offer_mode(Mode.Mode.RANDOM_THREE) and screen.prepare_run(42, helpers.members()) and screen.run_state.reward_offer_mode == Mode.Mode.RANDOM_THREE, "A subsequent SETUP can explicitly choose Random for the next Run")
	observations["controller"] = {"default_mode": Mode.Mode.RANDOM_THREE, "restart_preserves_smart": true, "active_mode_change_rejected": true}
	await suite.process_frame
	screen.shutdown()
	screen.free()
	suite.run_screen = null
	await suite.process_frame


func random_metadata(plan: Dictionary) -> bool:
	if int(plan.get("offer_mode", -1)) != Mode.Mode.RANDOM_THREE or plan.get("synergy_evaluated", true) or int(plan.get("complement_available_count", -1)) != 0 or int(plan.get("bridge_available_count", -1)) != 0: return false
	for slot: Dictionary in plan.get("slots", []):
		if slot.get("requested_role", "") != "RANDOM" or slot.get("selected_role", "") != "RANDOM" or slot.get("fallback", true) or not String(slot.get("reason", "FAKE")).is_empty(): return false
		for field: String in ["matching_pairs", "matching_tags", "shared_packages", "introduced_tags"]:
			if not slot.get(field, ["FAKE"]).is_empty(): return false
	return true


func distinct(ids: Array) -> bool:
	var seen: Dictionary = {}
	for id: String in ids:
		if seen.has(id): return false
		seen[id] = true
	return true


func sum_counts(frequency: Dictionary) -> int:
	var total := 0
	for count: int in frequency.values(): total += count
	return total
