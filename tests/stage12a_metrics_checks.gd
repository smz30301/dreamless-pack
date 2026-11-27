extends "res://tests/stage12a_result_checks.gd"

const Diagnostics12A = preload("res://run/run_diagnostics.gd")
const Effect12A = preload("res://combat/combat_effect_data.gd")
const Resolver12A = preload("res://combat/combat_effect_resolver.gd")
const Catalog12A = preload("res://skills/skill_catalog.gd")
const Synergy12A = preload("res://skills/skill_synergy.gd")
const Reward12A = preload("res://run/run_reward_model.gd")
const Skill12A = preload("res://skills/skill_data.gd")
const OfferMode12C = preload("res://run/reward_offer_mode.gd")
const REQUIRED_METRICS12A: Array[String] = [
	"battles_started", "battles_won", "battles_lost", "rooms_completed",
	"skills_offered_complement", "skills_offered_bridge", "skills_offered_wildcard",
	"skills_selected_complement", "skills_selected_bridge", "skills_selected_wildcard",
	"skills_replaced", "skills_skipped", "party_deaths", "single_survivor_battles",
	"total_damage", "total_damage_taken", "total_stress_received", "total_panics",
]


func run(test_suite: Variant) -> void:
	suite = test_suite
	observations = {"controlled_combat_fixture": true}
	var definitions_before: Dictionary = suite.definitions_snapshot_12a()
	synthetic_metric_checks()
	partial_metric_checks()
	fallback_metric_checks()
	await controller_partial_checks()
	suite.check(suite.definitions_snapshot_12a() == definitions_before, "Diagnostics replay and real partial-Battle metrics preserve every shared definition")
	suite.ecosystem_observations["run_metrics"] = observations


func metric_party() -> Array[Member]:
	return members("POODLE", "POODLE")


func metric_state(mode: int = OfferMode12C.Mode.RANDOM_THREE) -> State:
	var state := State.new(42, "", mode, preload("res://run/run_route_profile.gd").ROUTE_PROFILE_V1)
	state.party_members = metric_party()
	return state


func unit_metadata(id: String, team: String) -> Dictionary:
	return {"id": id, "name": id, "team": team, "enemy_type": "melee" if team == "enemy" else "", "special_id": ""}


func damage_event(source: String, team: String, target: String, actual: int) -> Dictionary:
	return {
		"kind": "EFFECT", "unit": unit_metadata(source, team), "target": target,
		"effect": Effect12A.Type.DAMAGE, "source_type": "SKILL" if team == "player" else "ENEMY",
		"success": true, "damage_kind": Resolver12A.DamageKind.DIRECT,
		"actual": actual, "final": actual, "vulnerable": 0, "weak": 0,
		"guard_consumed": false, "cover": 0, "conditional_bonus": 0,
	}


func stress_event(target: String, before: int, after: int, applied: int, panic: bool) -> Dictionary:
	return {
		"kind": "EFFECT", "unit": unit_metadata("Enemy", "enemy"), "target": target,
		"effect": Effect12A.Type.ADD_STRESS, "source_type": "ENEMY", "success": true,
		"stress_before": before, "stress_after": after, "stress_amount": applied,
		"stress_applied": applied, "panic_triggered": panic,
		"stress": {"before": before, "after": after, "amount": applied, "applied": applied, "panic": panic},
	}


func combat_snapshot(first_taken: int, second_taken: int, events: Array) -> Dictionary:
	return {
		"units": {
			"RUN_DOG_1": {"name": "第一只贵宾犬", "team": "player", "damage_taken": first_taken},
			"RUN_DOG_2": {"name": "第二只贵宾犬", "team": "player", "damage_taken": second_taken},
			"Enemy": {"name": "敌人", "team": "enemy", "damage_taken": 99},
		},
		"events": events.duplicate(true), "damage_basic": 7, "damage_cards": 5, "damage_skills": 99,
		"mental_metrics": {"stress_received": 99, "panic_trigger_count": 99},
		"terrain_metrics": {"environment_damage_taken": 2, "environment_damage_dealt": 99},
	}


func party_row(member: Member, hp: int, stress: int) -> Dictionary:
	return {
		"run_member_id": member.run_member_id, "template_id": member.template_id,
		"current_hp": hp, "current_stress": stress, "is_alive": hp > 0,
		"active_skill_ids": member.active_skill_ids.duplicate(), "trait_id": member.trait_id,
	}


func result_record(state: State, room: int, outcome: String, rounds: int, rows: Array[Dictionary], combat: Dictionary) -> Dictionary:
	var result := Result.new()
	result.result_type = outcome
	result.encounter_id = state.route_definition.encounter_id_at(room)
	result.round_count = rounds
	result.party_states.assign(rows)
	for row: Dictionary in rows:
		if row.is_alive: result.surviving_party_states.append(row.duplicate(true))
		else: result.dead_run_member_ids.append(row.run_member_id)
	result.combat_diagnostics_snapshot = combat.duplicate(true)
	return result.export_data()


func completed_fixture() -> State:
	var state := metric_state()
	var first: Member = state.party_members[0]
	var second: Member = state.party_members[1]
	var events: Array = [
		damage_event("RUN_DOG_1", "player", "Enemy", 7),
		damage_event("RUN_DOG_2", "player", "Enemy", 5),
		damage_event("RUN_DOG_1", "player", "RUN_DOG_2", 2),
		damage_event("RUN_DOG_1", "player", "Crate", 3),
		damage_event("Enemy", "enemy", "RUN_DOG_1", 5),
		damage_event("Enemy", "enemy", "RUN_DOG_2", 3),
		{"kind": "HAZARD", "unit": unit_metadata("RUN_DOG_1", "player"), "damage": 2, "damage_kind": Resolver12A.DamageKind.ENVIRONMENTAL},
		stress_event("RUN_DOG_1", 5, 3, 1, true), stress_event("RUN_DOG_2", 1, 3, 2, false),
		stress_event("Enemy", 5, 3, 1, true),
		{"kind": "BASIC_ATTACK", "unit": unit_metadata("RUN_DOG_1", "player"), "damage": 7},
		{"kind": "CARD", "unit": unit_metadata("RUN_DOG_2", "player"), "damage": 5},
		{"kind": "SKILL", "unit": unit_metadata("RUN_DOG_1", "player"), "damage": 99},
	]
	events[0]["final"] = 99
	state.completed_battles.append(result_record(state, 0, "VICTORY", 2, [party_row(first, 2, 3), party_row(second, 4, 3)], combat_snapshot(7, 5, events)))
	var next_events: Array = [
		{"kind": "EFFECT", "unit": unit_metadata("RUN_DOG_2", "player"), "target": "RUN_DOG_1", "effect": Effect12A.Type.HEAL, "source_type": "CARD", "actual": 7, "success": true},
		damage_event("RUN_DOG_1", "player", "Enemy", 4),
		damage_event("Enemy", "enemy", "RUN_DOG_1", 3), damage_event("Enemy", "enemy", "RUN_DOG_2", 4),
		stress_event("RUN_DOG_1", 3, 5, 2, false),
	]
	state.completed_battles.append(result_record(state, 1, "VICTORY", 3, [party_row(first, 6, 5), party_row(second, 0, 3)], combat_snapshot(3, 4, next_events)))
	var last_events: Array = [damage_event("RUN_DOG_1", "player", "Enemy", 1), damage_event("Enemy", "enemy", "RUN_DOG_1", 6)]
	state.completed_battles.append(result_record(state, 2, "DEFEAT", 1, [party_row(first, 0, 5)], combat_snapshot(6, 0, last_events)))
	state.current_room_index = 2
	state.run_phase = State.RunPhase.RUN_DEFEAT
	for member: Member in state.party_members:
		member.current_hp = 0
		member.is_alive = false
	first.current_stress = 5
	second.current_stress = 3
	return state


func entry_history(state: State) -> Array[Dictionary]:
	return [
		{"room_index": 0, "encounter_id": state.route_definition.encounter_id_at(0), "run_member_ids": ["RUN_DOG_1", "RUN_DOG_2"]},
		{"room_index": 1, "encounter_id": state.route_definition.encounter_id_at(1), "run_member_ids": ["RUN_DOG_1", "RUN_DOG_2"]},
		{"room_index": 2, "encounter_id": state.route_definition.encounter_id_at(2), "run_member_ids": ["RUN_DOG_1"]},
	]


func synthetic_metric_checks() -> void:
	var state := completed_fixture()
	var entries := entry_history(state)
	entries.append(entries[2].duplicate(true))
	var before: Dictionary = state.export_data()
	var entries_before := entries.duplicate(true)
	var diagnostics := Diagnostics12A.new()
	var metrics := diagnostics.rebuild(state, [], entries)
	for field: String in REQUIRED_METRICS12A:
		suite.check(metrics.has(field) and metrics[field] is int, "Run diagnostics exports the required integer metric: " + field)
	suite.check(Result.is_plain(metrics) and state.completed_battles.all(func(value: Dictionary) -> bool: return Result.is_plain(value)), "Synthetic Battle results and diagnostics retain the verified plain-data schema")
	suite.check(metrics.battles_started == 3 and metrics.single_survivor_battles == 1, "Duplicate entry records count each room once and single-survivor status follows its entry roster")
	suite.check(metrics.battles_won == 2 and metrics.battles_lost == 1 and metrics.rooms_completed == 2 and metrics.total_rounds == 6, "Two victories and one defeat produce two passed rooms and six recorded rounds")
	suite.check(metrics.total_damage == 17 and metrics.member_metrics.RUN_DOG_1.damage_dealt == 12 and metrics.member_metrics.RUN_DOG_2.damage_dealt == 5, "Only actual member-to-enemy EFFECT damage counts, excluding friendly fire, crates, overkill and action summaries")
	suite.check(metrics.total_damage_taken == 25 and metrics.member_metrics.RUN_DOG_1.damage_taken == 16 and metrics.member_metrics.RUN_DOG_2.damage_taken == 9, "Per-unit actual damage taken includes hazards once without adding the duplicate Hazard or terrain totals")
	suite.check(metrics.total_stress_received == 5 and metrics.total_panics == 1 and metrics.member_metrics.RUN_DOG_1.stress_received == 3 and metrics.member_metrics.RUN_DOG_2.stress_received == 2, "Only member targets contribute stress_applied and panic, including five-to-three panic rollover without HP-style differences")
	suite.check(metrics.party_deaths == 2 and metrics.member_metrics.size() == 2 and state.party_members[0].template_id == state.party_members[1].template_id, "Dead IDs and dead party rows count unique new deaths while equal templates retain separate member totals")
	var repeated := diagnostics.rebuild(state, [], entries)
	suite.check(repeated == metrics and state.export_data() == before and entries == entries_before, "Rebuilding identical histories is deterministic, idempotent and does not mutate Run or entry inputs")
	var caller_copy := diagnostics.export_data()
	caller_copy.member_metrics.RUN_DOG_1.damage_taken = 999
	caller_copy.metric_definitions.total_damage = "changed caller copy"
	metrics.member_metrics.RUN_DOG_2.stress_received = 999
	suite.check(diagnostics.export_data() == repeated, "Both rebuild and export return independently mutable copies of nested member metrics and definitions")
	observations["synthetic"] = repeated


func partial_metric_checks() -> void:
	var state := completed_fixture()
	state.completed_battles.pop_back()
	state.run_phase = State.RunPhase.ABANDONED
	state.party_members[0].current_hp = 3
	state.party_members[0].is_alive = true
	var partial := result_record(state, 2, "IN_PROGRESS", 4, [party_row(state.party_members[0], 3, 3)], combat_snapshot(3, 0, [damage_event("RUN_DOG_1", "player", "Enemy", 2), stress_event("RUN_DOG_1", 5, 3, 1, true)]))
	partial["room_index"] = 2
	var before: Dictionary = state.export_data()
	var partial_before := partial.duplicate(true)
	var diagnostics := Diagnostics12A.new()
	var metrics := diagnostics.rebuild(state, [], entry_history(state), partial)
	suite.check(metrics.partial_battle_included and metrics.battles_started == 3 and metrics.battles_won == 2 and metrics.battles_lost == 0 and metrics.rooms_completed == 2 and metrics.total_rounds == 9, "An abandoned partial Battle adds its rounds without adding a win, defeat or passed room")
	suite.check(metrics.total_damage == 18 and metrics.total_damage_taken == 22 and metrics.total_stress_received == 6 and metrics.total_panics == 2 and metrics.party_deaths == 1, "The one partial snapshot adds its damage and panic metrics while preserving the earlier unique death")
	suite.check(diagnostics.rebuild(state, [], entry_history(state), partial) == metrics and state.export_data() == before and partial == partial_before, "Repeated partial aggregation includes it exactly once and leaves both completed and partial inputs unchanged")
	var already_completed := state.completed_battles[1].duplicate(true)
	already_completed["room_index"] = 1
	var completed_only := diagnostics.rebuild(state, [], entry_history(state))
	suite.check(diagnostics.rebuild(state, [], entry_history(state), already_completed) == completed_only and not completed_only.partial_battle_included, "A partial snapshot for an already completed room cannot count its metrics again")
	observations["partial_replay"] = metrics


func fallback_metric_checks() -> void:
	var state := metric_state(OfferMode12C.Mode.SMART_SYNERGY)
	state.party_members[0].active_skill_ids = ["bodyguard", "brace", ""]
	state.completed_battles.append(result_record(state, 0, "VICTORY", 1, [party_row(state.party_members[0], 9, 0), party_row(state.party_members[1], 9, 0)], {}))
	state.run_phase = State.RunPhase.SKILL_REWARD
	var build: Array = [Catalog12A.get_skill("bodyguard"), Catalog12A.get_skill("brace")]
	var pool: Array = []
	for skill: Skill12A in Catalog12A.SKILLS.values():
		if not state.party_members[0].active_skill_ids.has(skill.id) and skill.skill_family != Skill12A.SkillFamily.DEFENSE and not Synergy12A.is_complement(skill, build) and not Synergy12A.is_bridge(skill, build): pool.append(skill)
	var model := Reward12A.new(state, pool)
	suite.check(model.begin_reward() and model.select_member("RUN_DOG_1"), "Actual formal metadata constructs a recipient offer with no Complement or Bridge candidates")
	var plan := model.get_offer("RUN_DOG_1")
	suite.check(plan.ids.size() == 3 and plan.slots[0].requested_role == "COMPLEMENT" and plan.slots[0].selected_role == "DIVERSITY" and plan.slots[1].selected_role == "DIVERSITY" and plan.slots[2].selected_role == "WILDCARD", "The real Planner records two actual Diversity fallbacks and one Wildcard")
	if plan.ids.size() != 3: return
	suite.check(model.choose_skill(plan.slots[0].skill_id) == Reward12A.SelectionResult.ADDED, "Selecting the actual fallback candidate records a Diversity Add through the reward model")
	var history := model.offer_history.duplicate(true)
	history.append(history[0].duplicate(true))
	state.selected_rewards.append(state.selected_rewards[0].duplicate(true))
	var before := state.export_data()
	var history_before := history.duplicate(true)
	var diagnostics := Diagnostics12A.new()
	var metrics := diagnostics.rebuild(state, history, [])
	suite.check(metrics.skills_offered_diversity == 2 and metrics.skills_offered_wildcard == 1 and metrics.skills_offered_complement == 0 and metrics.skills_offered_bridge == 0, "Cached offer duplicates count once by room, member and generation using selected_role rather than requested_role")
	suite.check(metrics.skills_selected_diversity == 1 and metrics.skills_selected_complement == 0 and metrics.skills_selected_bridge == 0 and metrics.skills_selected_wildcard == 0 and metrics.skills_replaced == 0, "Duplicate selection records count the actual Diversity choice once without claiming Complement or replacement")
	suite.check(diagnostics.rebuild(state, history, []) == metrics and state.export_data() == before and history == history_before and Result.is_plain(metrics), "Offer and reward aggregation remains deterministic, plain and read-only")
	observations["fallback"] = {"plan": plan, "metrics": metrics}


func controller_partial_checks() -> void:
	var screen := await fresh()
	suite.check(start_battle_fixture(screen, 42, metric_party()), "Real diagnostic integration starts two independent members of one formal template")
	var battle := await bind_battle(screen)
	if battle == null:
		suite.check(false, "The metrics integration owns an actual Run Battle")
		return
	suite.check(screen.started_entries.size() == 1 and screen.run_state.run_diagnostics.battles_started == 1 and screen.run_state.run_diagnostics.single_survivor_battles == 0, "Controller records one actual two-member Battle entry before combat")
	var first: Player = battle.player_units[0]
	var second: Player = battle.player_units[1]
	var enemy: Node2D = battle.enemy_units[0]
	var enemy_before: int = enemy.hp
	battle.effects.resolve(first, enemy, [Effect12A.make(Effect12A.Type.DAMAGE, 2)], Vector2i.ZERO, "SKILL")
	var actual_dealt: int = enemy_before - enemy.hp
	battle.effects.resolve(enemy, first, [Effect12A.make(Effect12A.Type.DAMAGE, 3)], Vector2i.ZERO, "ENEMY")
	suite.spike(first.hex_coordinate)
	battle.effects.resolve_landing(first, Effect12A.Type.MOVE_SELF)
	battle.effects.resolve(first, second, [Effect12A.make(Effect12A.Type.DAMAGE, 2)], Vector2i.ZERO, "SKILL")
	var object: Node2D
	for coordinate: Vector2i in battle.grid.cells:
		if not battle.grid.is_occupied(coordinate) and not battle.grid.is_blocked(coordinate) and not battle.grid.is_hazard(coordinate):
			object = suite.crate(coordinate)
			break
	suite.check(object != null, "The real metrics fixture includes a noncombatant crate target")
	if object != null: battle.effects.resolve(first, object, [Effect12A.make(Effect12A.Type.DAMAGE, 1)], Vector2i.ZERO, "SKILL")
	first.stress = 5
	battle.effects.resolve(enemy, first, [Effect12A.make(Effect12A.Type.ADD_STRESS, 2)], Vector2i.ZERO, "ENEMY")
	second.take_damage(second.hp)
	var progress := battle.capture_run_progress()
	var first_unit: Dictionary = progress.combat_diagnostics_snapshot.units.RUN_DOG_1
	var second_unit: Dictionary = progress.combat_diagnostics_snapshot.units.RUN_DOG_2
	var actual_taken: int = int(first_unit.damage_taken) + int(second_unit.damage_taken)
	suite.check(first.stress == 3 and first.statuses.has("panicked") and progress.dead_run_member_ids == ["RUN_DOG_2"], "Actual mental damage crosses five-to-three panic rollover while a teammate dies before completion")
	var receipts: Array[RefCounted] = []
	battle.battle_finished.connect(func(value: RefCounted) -> void: receipts.append(value))
	suite.check(screen.request_abandon() and screen.confirm_abandon(), "The actual Controller confirms abandonment and captures its one partial Battle")
	await suite.process_frame
	suite.battle = null
	var metrics: Dictionary = screen.summary_data().run_diagnostics
	suite.check(not is_instance_valid(battle) and screen.battle == null and receipts.is_empty() and screen.run_state.completed_battles.is_empty() and screen.run_state.run_phase == State.RunPhase.ABANDONED, "Partial capture releases Battle without emitting a completed result or granting completion")
	suite.check(metrics.partial_battle_included and metrics.battles_started == 1 and metrics.battles_won == 0 and metrics.battles_lost == 0 and metrics.rooms_completed == 0 and metrics.single_survivor_battles == 0 and metrics.party_deaths == 1, "Partial death does not retroactively change the two-member entry or award a win, loss or room")
	suite.check(actual_dealt == 2 and metrics.total_damage == actual_dealt and metrics.total_damage_taken == actual_taken and metrics.total_stress_received == 1 and metrics.total_panics == 1, "Real partial metrics count only enemy actual damage, unit damage taken once and one applied pressure before panic")
	suite.check(screen.run_state.party_members[0].damage_taken_total == first_unit.damage_taken and screen.run_state.party_members[1].damage_taken_total == second_unit.damage_taken and screen.run_state.party_members[0].stress_received_total == 1 and screen.run_state.party_members[1].stress_received_total == 0, "Controller writes separate partial damage and stress totals to equal-template members by member ID")
	var summary_before := screen.summary_data()
	suite.check(screen.summary_data() == summary_before and screen.run_state.run_diagnostics == metrics and screen.run_diagnostics.export_data() == metrics and Result.is_plain(summary_before), "Repeated final Summary queries preserve the one plain aggregate and do not replay partial metrics")
	var exported := screen.run_diagnostics.export_data()
	exported.member_metrics.RUN_DOG_1.damage_taken = 999
	suite.check(screen.run_diagnostics.export_data() == metrics and screen.run_state.run_diagnostics == metrics, "Caller mutation of the diagnostics export cannot alter Controller or Run aggregates")
	observations["partial_integration"] = {"metrics": metrics.duplicate(true), "actual_dealt": actual_dealt, "actual_taken": actual_taken, "party": screen.run_state.export_data().party_members}
	suite.check(screen.restart_same_seed() and screen.run_state.run_phase == State.RunPhase.SETUP and screen.started_entries.is_empty() and screen.abandoned_battle_snapshot.is_empty() and screen.reward_model.offer_history.is_empty(), "Restart clears entry, offer and abandoned Battle histories before a fresh Setup")
	var restarted: Dictionary = screen.run_state.run_diagnostics
	suite.check(restarted.battles_started == 0 and restarted.total_damage == 0 and restarted.total_damage_taken == 0 and restarted.total_stress_received == 0 and restarted.total_panics == 0 and restarted.party_deaths == 0 and not restarted.partial_battle_included and screen.run_state.party_members.all(func(member: Member) -> bool: return member.is_alive and member.current_stress == 0 and member.damage_taken_total == 0 and member.stress_received_total == 0), "Fresh Run resets aggregated and per-member metrics, partial flags, stress and death state")
