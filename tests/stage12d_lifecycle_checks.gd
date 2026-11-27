extends "res://tests/stage12c_lifecycle_checks.gd"

const Profile12D = preload("res://run/run_route_profile.gd")


func run(test_suite: Variant) -> void:
	suite = test_suite
	helpers = Helpers.new()
	helpers.suite = suite
	integration = Integration.new()
	integration.suite = suite
	counts.merge({"recruit_entries": 0, "recruit_exits": 0, "recruits_confirmed": 0, "recruit_cancels": 0, "three_four_creations": 0, "three_four_releases": 0, "full_runs": 0})
	var screen: Variant = await helpers.fresh()
	screen.set_route_profile(Profile12D.ROUTE_PROFILE_RECRUITMENT_V2)
	screen.animation_settings.skip_animations = true
	screen.animation_settings.headless_realtime = true
	var controller_ref: WeakRef = weakref(screen)
	await death_route_checks(screen)
	if suite.failures > 0: return
	for cycle: int in 50:
		suite.check(screen.start_run(42, helpers.members()), "V2 lifecycle starts with the original two members " + str(cycle + 1))
		for room: int in 4:
			await choose_route(screen, RouteNode.NodeType.BATTLE)
			var battle: Variant = await helpers.bind_battle(screen)
			if battle == null:
				suite.check(false, "V2 lifecycle requires an actual Battle")
				return
			await battle.presentation.drain()
			await frames()
			var size: int = mini(4, room + 2)
			var entered: bool = battle.player_units.size() == size and battle.battle_finished.get_connections().size() == 1 and battle.animation_settings == screen.animation_settings
			suite.check(entered, "Actual V2 entrant count follows 2,3,4,4 and owns one Controller listener")
			if entered:
				counts.battle_creations += 1
				if size >= 3: counts.three_four_creations += 1
			check_entrant_state(screen, battle)
			if cycle == 0:
				battle.player_units[0].take_damage(1)
				battle.player_units[0].add_stress(1, "controlled_persistence_fixture")
				await battle.presentation.drain()
				if room == 0: await suite.capture("12d-03-initial-two-dogs")
				if room == 2:
					await suite.capture("12d-21-four-battle-spawn")
					await suite.capture("12d-22-four-initiative")
					await suite.capture("12d-31-four-debug-clear-ready")
			var releases: int = counts.battle_releases
			await clear_battle(screen)
			if size >= 3 and counts.battle_releases == releases + 1: counts.three_four_releases += 1
			if room == 3: break
			if cycle == 0 and room == 2: await four_skill_reward(screen)
			else: await skip_reward(screen, true)
			if room < 2:
				await choose_route(screen, RouteNode.NodeType.RECRUIT)
				await recruit(screen, cycle == 0 and room == 1)
			else:
				await choose_route(screen, RouteNode.NodeType.TRAIT_REWARD)
				if cycle == 0: await four_trait_reward(screen)
				else: await skip_reward(screen, false)
		var finished: bool = screen.run_state.run_phase == State.RunPhase.RUN_VICTORY and screen.run_state.completed_battles.size() == 4 and screen.run_state.living_members().size() == 4 and screen.run_state.recruitment_history.size() == 2 and screen.run_state.debug_clear_count == 4
		suite.check(finished, "Four actual V2 Battles and both confirmed Recruit nodes reach Debug Assisted Victory")
		if finished: counts.full_runs += 1
		var participation: Array[int] = []
		for index: int in screen.run_state.party_members.size(): participation.append(screen.run_state.party_members[index].battles_participated)
		suite.check(participation == [4, 4, 3, 2] and screen.run_state.recruitment_history[0].after_battle == 1 and screen.run_state.recruitment_history[1].after_battle == 2, "Participation starts at actual recruitment and excludes all earlier Battles")
		if cycle == 0:
			await suite.capture("12d-32-run-victory")
			await suite.capture("12d-33-full-recruit-history-summary")
		if not await restart_12d(screen): return
		if cycle in [9, 24, 49]: await sample_setup(screen, cycle + 1)
		if (cycle + 1) % 5 == 0: print("LIFECYCLE_12D_PROGRESS: runs=%d recruit=%d/%d battles=%d/%d three_four=%d/%d restarts=%d" % [counts.full_runs, counts.recruit_entries, counts.recruit_exits, counts.battle_creations, counts.battle_releases, counts.three_four_creations, counts.three_four_releases, counts.restarts])
	suite.check(counts.full_runs == 50 and counts.recruit_entries == 100 and counts.recruit_exits == 100 and counts.recruits_confirmed == 100 and counts.recruit_cancels == 100 and counts.battle_creations == 200 and counts.battle_releases == 200 and counts.three_four_creations == 150 and counts.three_four_releases == 150 and counts.debug_clears == 200 and counts.restarts == 50, "Actual successful completion counters meet every Stage12D lifecycle minimum")
	screen.shutdown()
	screen.free()
	suite.run_screen = null
	suite.battle = null
	await frames()
	suite.check(controller_ref.get_ref() == null and int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)) == 0 and suite.get_processed_tweens().is_empty(), "V2 Controller, all recruited runtime and every Tween release without orphan nodes")
	suite.ecosystem_observations["recruitment_lifecycle"] = {"debug_assisted": true, "natural_play_samples": 0, "counts": counts.duplicate(true), "same_setup_samples": samples.duplicate(true), "first_run_hp_stress_changes_controlled": true}


func recruit(screen: Variant, capture_second: bool) -> void:
	var ui: Variant = screen.recruitment_ui
	var model_ref: WeakRef = weakref(screen.recruitment_model)
	var before: int = screen.run_state.living_members().size()
	var plan: Dictionary = screen.recruitment_model.get_offer()
	var entered: bool = screen.run_state.run_phase == State.RunPhase.RECRUITMENT and ui.visible and ui.choice_buttons.size() == 3 and plan.candidates.size() == 3 and screen.battle == null
	suite.check(entered, "Actual Recruit Node opens its three cached candidates with no Battle runtime")
	if entered: counts.recruit_entries += 1
	if capture_second: await suite.capture("12d-19-second-recruit-node")
	await click(ui.choice_buttons[0], "choose cached Recruit candidate")
	await click(ui.cancel_button, "cancel pending Recruit")
	var cancelled: bool = screen.recruitment_model.get_offer() == plan and screen.run_state.living_members().size() == before and screen.recruitment_model.pending_candidate_id.is_empty()
	suite.check(cancelled, "Actual Recruit Cancel preserves both cached candidates and party")
	if cancelled: counts.recruit_cancels += 1
	await click(ui.choice_buttons[0], "choose the same Recruit again")
	await click(ui.confirm_button, "confirm exactly one fresh member")
	var confirmed: bool = screen.recruitment_model.resolved and screen.run_state.living_members().size() == before + 1 and screen.battle == null and not screen.confirm_recruitment()
	suite.check(confirmed, "Actual confirmation commits a fresh member once and rejects repeated confirmation")
	if confirmed: counts.recruits_confirmed += 1
	await click(ui.next_button, "complete the actual Recruit route node")
	await frames()
	var exited: bool = screen.run_state.run_phase == State.RunPhase.ROUTE_SELECTION and not ui.visible and not ui.presentation_busy() and ui.active_tween_count() == 0 and screen.route_ui.active_proxy_count() == 0 and model_ref.get_ref() == screen.recruitment_model
	suite.check(exited, "Recruit Node returns to route with zero confirmation Tween, proxy or input lock")
	if entered and confirmed and exited: counts.recruit_exits += 1


func four_skill_reward(screen: Variant) -> void:
	var ui: Variant = screen.reward_ui
	suite.check(ui.recipient_buttons.size() == 4, "Skill Reward exposes all four independent living recipients")
	await suite.capture("12d-26-four-skill-recipients")
	for index: int in 4:
		await click(ui.recipient_buttons[index], "actual Skill recipient " + str(index + 1))
		suite.check(screen.reward_model.recipient_id == screen.run_state.party_members[index].run_member_id and ui.offer_buttons.size() == 3, "Each of four Skill recipients receives its own cached three-card offer")
	var id: String = String(ui.offer_buttons[0].get_meta("skill_id"))
	var first_build: Array = screen.run_state.party_members[0].active_skill_ids.duplicate()
	await click(ui.offer_buttons[0], "give a third skill to the fourth member")
	suite.check(screen.reward_model.resolved and screen.run_state.party_members[3].active_skill_ids[2] == id and screen.run_state.party_members[0].active_skill_ids == first_build, "Fourth member alone receives the real Skill Reward")
	await click(ui.next_button, "return from resolved four-member Skill Reward")


func four_trait_reward(screen: Variant) -> void:
	var ui: Variant = screen.node_ui
	suite.check(ui.member_buttons.size() == 4, "Trait Reward exposes all four independent living recipients")
	await suite.capture("12d-27-four-trait-recipients")
	for member: RefCounted in screen.run_state.party_members:
		await click(ui.member_buttons[member.run_member_id], "actual Trait recipient " + member.run_member_id)
		suite.check(screen.trait_reward_model.recipient_id == member.run_member_id and ui.choice_buttons.size() == 3, "Each of four Trait recipients receives its own legal cached offer")
	var first_trait: String = screen.run_state.party_members[0].trait_id
	var id: String = String(ui.choice_buttons[0].get_meta("choice_id"))
	await click(ui.choice_buttons[0], "choose fourth member's Trait replacement")
	await click(ui.confirm_button, "confirm fourth member's Trait replacement")
	suite.check(screen.trait_reward_model.resolved and screen.run_state.party_members[3].trait_id == id and screen.run_state.party_members[0].trait_id == first_trait, "Fourth member alone receives the confirmed Trait Reward")
	await click(ui.next_button, "complete the Trait node")


func check_entrant_state(screen: Variant, battle: Variant) -> void:
	for actor: Node2D in battle.player_units:
		var member: RefCounted = screen.run_state.party_members.filter(func(value: RefCounted) -> bool: return value.run_member_id == String(actor.name))[0]
		suite.check(member != null and actor.hp == member.current_hp and actor.stress == member.current_stress and actor.loadout.active_skill_ids == member.active_skill_ids and actor.loadout.trait_id == member.trait_id, "Each new Battle restores the correct member HP, Stress, skills and Trait by ID")


func restart_12d(screen: Variant) -> bool:
	var old_model: WeakRef = weakref(screen.recruitment_model)
	var old_generator: WeakRef = weakref(screen.recruitment_model.generator)
	var old_members: Array[WeakRef] = []
	for index: int in screen.run_state.party_members.size(): old_members.append(weakref(screen.run_state.party_members[index]))
	var before: int = counts.restarts
	await restart(screen)
	var valid: bool = old_model.get_ref() == null and old_generator.get_ref() == null and old_members.all(func(value: WeakRef) -> bool: return value.get_ref() == null) and screen.run_state.party_members.size() == 2 and screen.run_state.recruitment_history.is_empty() and screen.run_state.recruit_offer_history.is_empty() and screen.run_state.death_history.is_empty() and screen.recruitment_model.offers_cache.is_empty() and screen.run_state.route_profile == Profile12D.ROUTE_PROFILE_RECRUITMENT_V2
	suite.check(valid, "Same-seed restart releases recruited states and generator while restoring two initial members, empty caches and V2")
	if not valid: print("RESTART_12D_PROBE: model_freed=%s generator_freed=%s members_freed=%s" % [old_model.get_ref() == null, old_generator.get_ref() == null, old_members.map(func(value: WeakRef) -> bool: return value.get_ref() == null)])
	return valid and counts.restarts == before + 1


func death_route_checks(screen: Variant) -> void:
	suite.check(screen.start_run(42, helpers.members()), "Death route fixture starts a real two-member V2 Run")
	await choose_route(screen, RouteNode.NodeType.BATTLE)
	await helpers.bind_battle(screen)
	await integration.finish_controlled_battle(screen, "12d_death_route_first")
	await skip_reward(screen, true)
	await choose_route(screen, RouteNode.NodeType.RECRUIT)
	await confirm_route_recruit(screen)
	await choose_route(screen, RouteNode.NodeType.BATTLE)
	var battle: Variant = await helpers.bind_battle(screen)
	await battle.presentation.drain()
	var dead_id: String = String(battle.player_units[2].name)
	battle.player_units[2].take_damage(battle.player_units[2].hp)
	await battle.presentation.drain()
	await integration.finish_controlled_battle(screen, "12d_death_route_second")
	suite.check(screen.run_state.living_members().size() == 2 and screen.run_state.party_members.size() == 3 and screen.run_state.death_history.size() == 1 and screen.reward_ui.recipient_buttons.filter(func(button: Button) -> bool: return not button.disabled).size() == 2, "Dead recruit remains historical and cannot receive the actual next Skill Reward")
	await skip_reward(screen, true)
	await choose_route(screen, RouteNode.NodeType.RECRUIT)
	await confirm_route_recruit(screen)
	var new_id: String = screen.run_state.party_members.back().run_member_id
	suite.check(new_id != dead_id and screen.run_state.living_members().size() == 3 and screen.run_state.party_members.size() == 4 and screen.run_state.death_history.size() == 1, "Second actual Recruit node fills the lost living slot with a new member ID and retains death history")
	await suite.capture("12d-29-route-death-replacement")
	await choose_route(screen, RouteNode.NodeType.BATTLE)
	battle = await helpers.bind_battle(screen)
	await battle.presentation.drain()
	suite.check(battle.player_units.size() == 3 and battle.player_units.any(func(actor: Node2D) -> bool: return String(actor.name) == new_id) and not battle.player_units.any(func(actor: Node2D) -> bool: return String(actor.name) == dead_id), "Replacement appears only in the next actual Battle and the dead recruit never respawns")
	var old: WeakRef = weakref(battle)
	for actor: Node2D in battle.player_units.duplicate(): actor.take_damage(actor.hp)
	await integration.wait_until(func() -> bool: return screen.battle == null and old.get_ref() == null, "Actual all-dead terminal result releases its Battle")
	suite.battle = null
	suite.check(screen.run_state.run_phase == State.RunPhase.RUN_DEFEAT and screen.run_state.living_members().is_empty() and screen.run_state.death_history.size() == 4 and not screen.confirm_recruitment() and not screen.skip_recruitment(), "All living members dead ends the Run without revival or a recruitment escape")
	suite.ecosystem_observations["death_replacement_route"] = {"controlled_lethal_damage": true, "ordinary_victories": 2, "recruits": 2, "battles_created_and_released": 3, "dead_member_id": dead_id, "replacement_member_id": new_id, "final_historical_deaths": screen.run_state.death_history.size()}
	suite.check(screen.restart_same_seed(), "Death route restarts through the production same-seed boundary")
	await frames()
	counts.reward_entries = 0
	counts.reward_exits = 0


func confirm_route_recruit(screen: Variant) -> void:
	var ui: Variant = screen.recruitment_ui
	await click(ui.choice_buttons[0], "choose actual replacement-route recruit")
	await click(ui.confirm_button, "confirm actual replacement-route recruit")
	await click(ui.next_button, "complete actual replacement-route recruitment")
	await frames()
