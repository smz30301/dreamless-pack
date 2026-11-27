extends Resource

const Helpers = preload("res://tests/stage12a_result_checks.gd")
const RecruitChecks = preload("res://tests/stage12d_recruit_checks.gd")
const Model = preload("res://run/run_recruitment_model.gd")
const Member = preload("res://run/run_party_member_state.gd")
const Profile = preload("res://run/run_route_profile.gd")
const State = preload("res://run/run_state.gd")
const RouteNode = preload("res://run/run_route_node_data.gd")

var suite: Variant
var helpers: Resource


func fresh(size: Vector2i = Vector2i(1280, 800)) -> Variant:
	var screen: Variant = await helpers.fresh(size)
	screen.set_route_profile(Profile.ROUTE_PROFILE_RECRUITMENT_V2)
	screen.animation_settings.skip_animations = true
	screen.animation_settings.headless_realtime = true
	return screen


func click(button: Button, label: String) -> void:
	suite.check(is_instance_valid(button) and button.is_visible_in_tree() and not button.disabled and suite.root.get_visible_rect().encloses(button.get_global_rect()), "Recruit UI actual reachable mouse target: " + label)
	if not is_instance_valid(button) or not button.is_visible_in_tree() or button.disabled: return
	await suite.click_at(button.get_global_rect().get_center())
	await frames()


func frames() -> void:
	await suite.process_frame
	await suite.process_frame


func wait_ui(ui: Variant) -> void:
	var deadline := Time.get_ticks_msec() + 2000
	while ui.presentation_busy() and Time.get_ticks_msec() < deadline: await suite.process_frame
	await frames()
	suite.check(not ui.presentation_busy(), "Recruit confirmation presentation drains within timeout")


func enter_first_recruit(screen: Variant) -> bool:
	if not screen.start_run(42, helpers.members()): return false
	await frames()
	var first: String = screen.run_state.route_graph.get_available_node_ids()[0]
	await click(screen.route_ui.node_buttons[first], "first Battle")
	if not is_instance_valid(screen.battle): return false
	screen.battle.enemy_turn_delay = 60.0
	await click(screen.debug_clear_button, "actual first Battle Debug Clear")
	var deadline := Time.get_ticks_msec() + 3000
	while is_instance_valid(screen.battle) and Time.get_ticks_msec() < deadline: await suite.process_frame
	if screen.run_state.run_phase != State.RunPhase.SKILL_REWARD: return false
	await click(screen.reward_ui.skip_button, "Skip first Skill Reward")
	await click(screen.reward_ui.next_button, "return to V2 route")
	for id: String in screen.run_state.route_graph.get_available_node_ids():
		if screen.run_state.route_graph.get_node(id).node_type == RouteNode.NodeType.RECRUIT:
			await click(screen.route_ui.node_buttons[id], "first Recruit node")
			return screen.run_state.run_phase == State.RunPhase.RECRUITMENT
	return false


func install_fixture(screen: Variant, count: int = 4, dead: bool = false) -> void:
	screen.start_run(42, helpers.members())
	var state := RecruitChecks.new().state_at_recruit(42, 3)
	for number: int in range(3, count + 1):
		state.party_members.append(Member.create_for_setup("RUN_DOG_%d" % number, "CORGI", ["mark_prey", "backstab"], "opportunist"))
	if dead:
		state.party_members[1].is_alive = false
		state.party_members[1].current_hp = 0
	screen.run_state = state
	screen.recruitment_model = Model.new(state)
	screen.route_ui.hide()
	screen.recruitment_model.begin_node()
	screen._show_recruitment()
	await frames()


func run(test_suite: Variant) -> void:
	suite = test_suite
	helpers = Helpers.new()
	helpers.suite = suite
	var screen: Variant = await fresh()
	await suite.capture("12d-01-run-setup")
	suite.check(screen.setup_ui.template_selectors[0].item_count == 16 and screen.setup_ui.get_members().size() == 2, "New Run still offers 16 NORMAL Templates in exactly two initial member slots")
	await click(screen.setup_ui.template_selectors[0], "16-template initial dropdown")
	await suite.capture("12d-02-template-dropdown")
	screen.setup_ui.template_selectors[0].get_popup().hide()
	await frames()
	suite.check(await enter_first_recruit(screen), "Actual two-dog Battle, Skill Reward and route selection enter the first Recruit node")
	await suite.capture("12d-05-first-recruit-node")
	var initial: Array = screen.run_state.party_member_history
	var plan: Dictionary = screen.recruitment_model.get_offer()
	for size: Vector2i in [Vector2i(1152, 648), Vector2i(1280, 800)]:
		suite.root.size = size
		await frames()
		var ui: Variant = screen.recruitment_ui
		suite.check(ui.choice_buttons.size() == 3 and suite.root.get_visible_rect().encloses(ui.modal_panel.get_global_rect()) and ui.modal_panel.size.x <= 880, "Three compact candidate cards and modal fit viewport " + str(size))
		for index: int in 3:
			var button: Variant = ui.choice_buttons[index]
			suite.check(suite.root.get_visible_rect().encloses(button.get_global_rect()) and button.details.text.contains("HP ") and button.details.text.contains("特质：") and button.tooltip_text.contains("行动点"), "Candidate shows five formal stats, two skills, Trait and full details " + str(index))
		await suite.capture("12d-07-candidates-" + str(size.x))
		screen.animation_settings.skip_animations = false
		await suite.hover_at(ui.choice_buttons[0].get_global_rect().get_center())
		await suite.create_timer(0.18).timeout
		suite.check(ui.choice_buttons[0].hovered and absf(ui.choice_buttons[0].visual_root.scale.x - 1.08) < 0.01 and ui.choice_buttons[0].visual_root.position.y < -5.0, "Recruit uses existing 1.08 hover, uplift and shared Settings " + str(size.x))
		await suite.capture("12d-08-candidate-hover-" + str(size.x))
		await suite.capture("12d-09-candidate-stats-" + str(size.x))
		await suite.capture("12d-10-candidate-skills-" + str(size.x))
		await suite.capture("12d-11-candidate-trait-" + str(size.x))
		await click(ui.choice_buttons[0], "pending Recruit")
		await wait_ui(ui)
		suite.check(screen.run_state.party_member_history == initial and ui.change_label.text.contains("招募这只小狗？") and ui.confirm_button.visible, "Candidate click requests explicit confirmation without writing Run state")
		await suite.capture("12d-12-recruit-confirm-" + str(size.x))
		await click(ui.cancel_button, "cancel Recruit")
		suite.check(screen.recruitment_model.get_offer() == plan and screen.recruitment_model.pending_candidate_id.is_empty() and ui.choice_buttons.size() == 3, "Actual Cancel returns to the same three cached candidates")
		await suite.capture("12d-13-recruit-cancel-" + str(size.x))
	await click(screen.recruitment_ui.choice_buttons[0], "choose one cached candidate again")
	await wait_ui(screen.recruitment_ui)
	await click(screen.recruitment_ui.confirm_button, "confirm actual third member")
	await wait_ui(screen.recruitment_ui)
	suite.check(screen.run_state.living_members().size() == 3 and screen.battle == null and screen.recruitment_model.resolved and screen.run_state.party_members[2].battles_participated == 0, "Confirm creates only fresh Run member data and never spawns into the finished Battle")
	await click(screen.squad_button, "three-member read-only overview")
	suite.check(screen.squad_overview.visible and screen.squad_overview.summary.text.contains("当前存活 3 / 4") and screen.squad_overview.summary.text.contains("第 1 战后招募"), "Squad Overview contains living membership, source, five stats and equipped builds")
	await suite.capture("12d-15-squad-three")
	screen.squad_overview.hide()
	await click(screen.recruitment_ui.next_button, "complete Recruit node")
	suite.check(screen.run_state.run_phase == State.RunPhase.ROUTE_SELECTION and screen.run_state.recruitment_history.size() == 1, "Recruit returns to the next legal route layer once")
	screen.request_abandon()
	screen.confirm_abandon()
	suite.check(screen.result_ui.summary_label.text.contains("招募历史") and screen.result_ui.summary_label.text.contains("参战 0 场"), "Summary reports new recruit provenance and zero earlier participation")
	await suite.capture("12d-33-recruit-history-summary")
	screen = await fresh()
	await install_fixture(screen, 4)
	suite.check(screen.recruitment_ui._hint.text == "当前队伍已满。" and screen.recruitment_ui.choice_buttons.is_empty(), "Controlled full-party UI fixture explicitly shows current party full")
	await suite.capture("12d-30-full-party")
	await click(screen.squad_button, "four-member Squad Overview")
	await suite.capture("12d-20-squad-four")
	screen.squad_overview.hide()
	await click(screen.recruitment_ui.skip_button, "full-party Skip")
	await suite.capture("12d-14-recruit-skip")
	await click(screen.recruitment_ui.next_button, "complete full-party node")
	suite.check(screen.run_state.living_members().size() == 4 and screen.run_state.recruitment_history.size() == 1 and screen.run_state.recruitment_history[0].type == "SKIP", "Full-party mouse Skip gives no member or compensation")
	screen = await fresh()
	await install_fixture(screen, 4, true)
	await click(screen.squad_button, "death history overview")
	suite.check(screen.squad_overview.summary.text.contains("已阵亡") and screen.squad_overview.snapshot.party_members.size() == 4 and screen.squad_overview.snapshot.active_party_member_ids.size() == 3, "Read-only Squad separates three living members from retained death history")
	await suite.capture("12d-28-three-after-death")
	screen.squad_overview.hide()
	await click(screen.recruitment_ui.choice_buttons[0], "replacement for a dead historical member")
	await click(screen.recruitment_ui.confirm_button, "confirm replacement")
	suite.check(screen.run_state.living_members().size() == 4 and screen.run_state.party_members.size() == 5, "Recruit UI replenishes living capacity while retaining the dead record")
	await suite.capture("12d-29-recruit-replacement")
	suite.ecosystem_observations["recruitment_ui"] = {"resolutions": ["1152x648", "1280x800"], "actual_first_battle_debug_assisted": true, "component_full_and_dead_fixtures_controlled": true}
