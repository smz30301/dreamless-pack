extends Node2D

signal ecology_enemy_step

var spawn_diagnostics: Dictionary = {}

signal combat_event(event: Dictionary)
signal battle_finished(result: RefCounted)
signal loadout_restart_requested(configurations: Dictionary)
signal build_restart_requested(configurations: Dictionary, presets: Dictionary)
signal pool_build_restart_requested(configurations: Dictionary, presets: Dictionary, templates: Dictionary)

const EncounterData = preload("res://encounters/encounter_data.gd")
const EncounterManager = preload("res://encounters/encounter_manager.gd")
const EncounterControls = preload("res://ui/encounter_controls.gd")
const TargetDebugPanel = preload("res://ui/target_debug_panel.gd")
const CharacterLab = preload("res://ui/character_architecture_lab.gd")
const CharacterLoadout = preload("res://characters/character_loadout.gd")
const NormalCatalog = preload("res://characters/normal_character_catalog.gd")
const StatPresets = preload("res://sandbox/character_stat_presets.gd")
const Traits = preload("res://traits/trait_resolver.gd")
const TraitData = preload("res://traits/trait_data.gd")
const SpecialRules = preload("res://characters/special/special_rule_resolver.gd")
const SpecialRuleData = preload("res://characters/special/special_rule_data.gd")
const Priority = preload("res://enemy/target_priority_system.gd")

const EnemyAbilityResolver = preload("res://enemy/enemy_ability_resolver.gd")
const EnemyCatalog = preload("res://enemy/enemy_catalog.gd")
@onready var enemy_actions := EnemyAbilityResolver.new(self)

const BattlefieldManager = preload("res://battlefields/battlefield_manager.gd")
const Pattern = preload("res://combat/target_pattern.gd")
const HexGrid = preload("res://scripts/hex_grid.gd")
const TestUnit = preload("res://scripts/test_unit.gd")
const EnemyUnit = preload("res://scripts/enemy_unit.gd")
const EnemyIntent = preload("res://scripts/enemy_intent.gd")
const CardData = preload("res://cards/card_data.gd")
const CardInstance = preload("res://cards/card_instance.gd")
const DeckManager = preload("res://cards/deck_manager.gd")
const HandUI = preload("res://ui/hand_ui.gd")
const Effect = preload("res://combat/combat_effect_data.gd")
const StatusState = preload("res://combat/status_state.gd")
const Resolver = preload("res://combat/combat_effect_resolver.gd")
const SkillData = preload("res://skills/skill_data.gd")
const InitiativeEntry = preload("res://scripts/initiative_entry.gd")
const BattleResultData = preload("res://run/battle_result_data.gd")
const RunDiagnostics = preload("res://sandbox/combat_diagnostics.gd")
const AnimationSettings = preload("res://presentation/animation_settings.gd")
const PresentationQueue = preload("res://presentation/battle_presentation_queue.gd")
const CardAnimator = preload("res://presentation/card_animator.gd")
const UnitAnimator = preload("res://presentation/unit_animator.gd")
const CombatFeedbackAnimator = preload("res://presentation/combat_feedback_animator.gd")
const BossMechanic = preload("res://combat/boss_mechanic_adapter.gd")

@export var animations_enabled: bool = true
var animation_settings := AnimationSettings.new()
var presentation: PresentationQueue
var animation_speed_control: OptionButton
var animation_skip_control: CheckButton
var card_animator: Node
var unit_animator: Node
var feedback_animator: Node

enum BattleState { BATTLE_SETUP, ROUND_START, PLAYER_UNIT_TURN, ENEMY_UNIT_TURN, TURN_TRANSITION, BATTLE_WON, BATTLE_LOST }

@export_range(0.0, 2.0, 0.05) var enemy_turn_delay: float = 0.4
@export var battlefield_selector_enabled: bool = true
@export var use_map_spawns: bool = true
@export var debug_events: bool = true
@export var debug_tools_enabled: bool = false
@export var debug_fixed_seed: int = -1
@export var encounter_data: EncounterData
@export var encounter_sandbox: bool = false
var run_mode: bool = false
var encounter_predeployed: bool = false
var restore_snapshot: Dictionary = {}
var campaign_mechanic_config: Dictionary = {}
var boss_runtime: BossMechanic
var test_controls_enabled: bool = true
var run_initial_members: Array[Dictionary] = []
signal member_fled(member_id: String, hp: int, stress: int)
var _pending_flees: Array[String] = []
var rescue_context: Dictionary = {}
var rescue_objective: Node2D
var _run_diagnostics: RefCounted
var _run_initialized_ready: bool = false
var _run_result_emitted: bool = false
var encounter_controls: HBoxContainer
var target_debug_panel: AcceptDialog
var encounter_map_override: Resource = null
var loadout_overrides: Dictionary = {}
var stat_overrides: Dictionary = {}
var template_overrides: Dictionary = {}
var character_lab: AcceptDialog
var character_lab_button: Button
var special_lab_button: Button
var special_status_label: Label
var debug_clear_button: Button
var debug_clear_pending: bool = false
var debug_clear_used: bool = false
var debug_enemies_cleared: int = 0
var _debug_clear_in_progress: bool = false

@onready var grid: HexGrid = $HexGrid
@onready var panel: PanelContainer = $DebugUI/Panel
@onready var selected_label: Label = $DebugUI/Panel/Margin/Info/SelectedUnit
@onready var stats_label: Label = $DebugUI/Panel/Margin/Info/Stats
@onready var team_label: Label = $DebugUI/Panel/Margin/Info/Team
@onready var hex_label: Label = $DebugUI/Panel/Margin/Info/Hex
@onready var end_turn_button: Button = $DebugUI/Panel/Margin/Info/EndTurn
@onready var heading: Label = $DebugUI/Panel/Margin/Info/Heading
@onready var intent_label: Label = $DebugUI/Panel/Margin/Info/IntentScroll/EnemyIntents
@onready var action_label: Label = $DebugUI/Panel/Margin/Info/LastAction
@onready var preview_label: Label = $DebugUI/AttackPreview
@onready var deck: DeckManager = $DeckManager
@onready var hand_ui: HandUI = $DebugUI/HandUI
@onready var skill_ui: PanelContainer = $DebugUI/Skills
@onready var status_label: Label = $DebugUI/Panel/Margin/Info/Status
@onready var effects := Resolver.new(self)
@onready var order_label: Label = $DebugUI/TurnOrder

# 场景子节点顺序决定阵营列表顺序；列表仅保留存活单位。
var battlefield_selector: OptionButton
var battlefield_switch_count: int = 0
var _map_switch_pending: bool = false
var debug_skills: Array[SkillData] = []
var pattern_cells: Array[Vector2i] = []
var player_units: Array[TestUnit] = []
var enemy_units: Array[EnemyUnit] = []
var battle_state: BattleState = BattleState.BATTLE_SETUP
var selected_unit: TestUnit = null
var movement_range: Array[Vector2i] = []
var attack_targets: Array[Vector2i] = []
var reserved_hexes: Dictionary[Vector2i, EnemyUnit] = {}
var initiative_queue: Array[InitiativeEntry] = []
var round_number: int = 0
var current_turn_index: int = -1
var current_acting_unit: Node2D = null
var current_enemy_action_snapshot: EnemyIntent = null
var turn_serial: int = 0
var _initiative_rng := RandomNumberGenerator.new()
var _actions_revealed: bool = false
var last_action: String = "战斗开始。"
var hovered_hex: Vector2i = Vector2i.ZERO
var hover_active: bool = false
var _refresh_pending: bool = false
var _terrain_change_pending: bool = false
var _intent_change_cause: String = ""
var _action_in_progress: bool = false
# 可选初始状态；普通战斗保持空值，不依赖沙盒或诊断脚本。
var initial_unit_state: Dictionary = {}
var opening_hand_ids: Array[String] = []
var draw_order_ids: Array[String] = []
var _initial_ap_pending: Dictionary = {}
var _recorded_turn_end: int = -1
var _closed_round: int = 0
var selected_card: CardInstance = null
var card_targets: Array[Vector2i] = []
var selected_skill: SkillData = null
var skill_targets: Array[Vector2i] = []
var skill_target_unit: Node2D = null


func _enter_tree() -> void:
	if encounter_data == null: return
	var index := EncounterManager.battlefield_index(encounter_data)
	if encounter_map_override != null:
		get_node("HexGrid").battlefield_data = encounter_map_override
	elif index >= 0:
		get_node("HexGrid").battlefield_data = BattlefieldManager.load_map(index)


func _ready() -> void:
	if not restore_snapshot.is_empty():
		preload("res://run/battle_restore_adapter.gd").restore_ready(self, restore_snapshot)
		restore_snapshot = {}
		return
	_build_presentation()
	if run_mode:
		run_initial_members = run_initial_members.duplicate(true)
		_run_diagnostics = RunDiagnostics.new()
		combat_event.connect(_run_diagnostics.record)
		$DebugUI/Title.text = "短 Run · " + (encounter_data.display_name if encounter_data != null else "战斗")
	if encounter_sandbox: get_window().size = Vector2i(1280, 800)
	if encounter_data == null and grid.battlefield_data != null:
		for actor_name: String in grid.battlefield_data.enemy_type:
			var actor := grid.get_node_or_null(NodePath(actor_name)) as EnemyUnit
			var type_id: String = grid.battlefield_data.enemy_type[actor_name]
			if actor != null and EnemyCatalog.TYPES.has(type_id): actor.configure(EnemyCatalog.TYPES[type_id])
	if use_map_spawns and grid.battlefield_data != null:
		for actor_name: String in grid.battlefield_data.default_spawns:
			var actor := grid.get_node_or_null(NodePath(actor_name))
			if actor != null and (encounter_data == null or not actor is EnemyUnit):
				actor.hex_coordinate = grid.battlefield_data.default_spawns[actor_name]
	var active_enemies: Array = []
	if encounter_data != null and not encounter_predeployed:
		var setup: Dictionary = EncounterManager.initialize(self, encounter_data)
		if not setup.error.is_empty():
			last_action = "遭遇配置错误：" + setup.error
			_finish_battle(BattleState.BATTLE_LOST)
			return
		active_enemies = setup.enemies
	for object: Node2D in grid.objects.values():
		object.destroyed.connect(_on_object_destroyed.bind(object))
	if debug_fixed_seed >= 0 and deck.shuffle_seed < 0:
		deck.shuffle_seed = debug_fixed_seed
	deck.initialize_deck()
	if not opening_hand_ids.is_empty() or not draw_order_ids.is_empty():
		assert(deck.configure_opening(opening_hand_ids, draw_order_ids), "Invalid initial card setup")
	hand_ui.card_clicked.connect(select_card)
	skill_ui.skill_clicked.connect(select_skill)
	for child in grid.get_children():
		if child is TestUnit:
			if template_overrides.has(child.build_slot_id):
				var definition := NormalCatalog.get_character(String(template_overrides[child.build_slot_id]))
				if child.is_special_character() or definition == null:
					last_action = "普通角色模板配置无效。"
					_finish_battle(BattleState.BATTLE_LOST)
					return
				var slot_marker: String = child.marker
				child.character_data = definition
				child.marker = slot_marker
			if child.character_data == null or child.character_data.stats == null or child.character_data.default_loadout == null:
				last_action = "角色定义、属性或默认技能配置缺失。"
				_finish_battle(BattleState.BATTLE_LOST)
				return
			var configuration: Variant = loadout_overrides.get(child.build_slot_id, child.loadout)
			if not configuration is CharacterLoadout or not configuration.validate(child.character_data.character_kind, child.character_data.special_profile).is_empty():
				last_action = "角色技能配置无效。"
				_finish_battle(BattleState.BATTLE_LOST)
				return
			if child.character_data.character_kind == 1 and not SpecialRules.validate_character(child.character_data).is_empty():
				last_action = "特殊角色定义无效。"
				_finish_battle(BattleState.BATTLE_LOST)
				return
			child.loadout = configuration
			var preset_id: Variant = stat_overrides.get(child.build_slot_id, "")
			if not preset_id is String or not StatPresets.validate_id(preset_id).is_empty() or (child.character_data.character_kind == 1 and not String(preset_id).is_empty()):
				last_action = "测试属性预设无效。"
				_finish_battle(BattleState.BATTLE_LOST)
				return
			StatPresets.apply_to_runtime(child, preset_id)
			child.stable_order = player_units.size() + enemy_units.size()
			player_units.append(child)
		elif child is EnemyUnit and (encounter_data == null or encounter_predeployed or active_enemies.has(child)):
			child.stable_order = player_units.size() + enemy_units.size()
			enemy_units.append(child)
	for actor: Node2D in player_units + enemy_units:
		var initial: Dictionary = initial_unit_state.get(String(actor.name), {})
		if run_mode and actor is TestUnit:
			initial = _run_initial_state(String(actor.name))
			if initial.is_empty() or int(initial.get("current_hp", 0)) < 1 or int(initial.get("current_hp", 0)) > actor.max_hp or int(initial.get("current_stress", -1)) < 0 or int(initial.get("current_stress", -1)) > actor.max_stress:
				last_action = "Run 成员入场生命或压力配置无效。"
				_finish_battle(BattleState.BATTLE_LOST)
				return
			if initial.has("injuries"):
				actor.move_range_per_ap = preload("res://run/run_injury_state.gd").effective_move(actor.move_range_per_ap, initial.injuries)
			actor.mental_rules_enabled = initial.get("mental_rules_enabled", false)
			actor.hp = int(initial.current_hp)
			actor.stress = int(initial.current_stress)
		else:
			actor.hp = clampi(int(initial.get("hp", actor.max_hp)), 1, actor.max_hp)
			if actor is TestUnit:
				actor.stress = 0
				actor.combat_stress.add(clampi(int(initial.get("starting_stress", 0)), 0, actor.max_stress), actor.statuses)
				SpecialRules.sync_predatory_state(actor, self)
		if not run_mode and actor is TestUnit and initial.has("ap"):
			actor.ap = clampi(int(initial.ap), 0, actor.max_ap)
			_initial_ap_pending[String(actor.name)] = actor.ap
		if not run_mode or actor is EnemyUnit:
			for status_id: String in initial.get("statuses", []):
				actor.statuses.apply(status_id)
		if actor is TestUnit: actor.mental_changed.connect(_on_mental_changed.bind(actor))
		actor.died.connect(_on_unit_died.bind(actor))
		actor.damaged.connect(_on_unit_damaged.bind(actor))
		actor.healed.connect(_on_unit_healed.bind(actor))
		unit_animator.register_unit(actor)
		if not _place_initial_unit(actor):
			last_action = "配置错误：没有足够的空闲格。"
			_finish_battle(BattleState.BATTLE_LOST)
			return
	end_turn_button.pressed.connect(_on_end_turn_pressed)
	grid.battlefield_changed.connect(_request_battlefield_refresh)
	get_viewport().size_changed.connect(_layout_board)
	if get_viewport().has_signal("mouse_exited"):
		get_viewport().connect("mouse_exited", _clear_hover)
	elif get_viewport().get_parent() is SubViewportContainer:
		get_viewport().get_parent().mouse_exited.connect(_clear_hover)
	_build_battlefield_selector()
	_build_encounter_controls()
	_build_character_lab()
	_build_special_status()
	_build_debug_clear_button()
	if run_mode:
		$DebugUI/Title.hide()
		order_label.position.y = 8
		panel.offset_top = 8
	_layout_board()
	if not spawn_diagnostics.is_empty(): _emit_combat_event("DEPLOYMENT", spawn_diagnostics)
	_run_initialized_ready = true
	if not campaign_mechanic_config.is_empty():
		boss_runtime = BossMechanic.new(self, campaign_mechanic_config)
		if not boss_runtime.error_message.is_empty():
			_run_initialized_ready = false
			last_action = boss_runtime.error_message
			_finish_battle(BattleState.BATTLE_LOST)
			return
	_build_rescue_objective()
	start_battle()


func _build_rescue_objective() -> void:
	if rescue_context.is_empty() or is_instance_valid(rescue_objective): return
	if rescue_context.guard_ids.is_empty():
		for actor: Node in enemy_units: rescue_context.guard_ids.append(String(actor.name))
		var choices: Array = grid.battlefield_data.objective_cells.duplicate() if grid.battlefield_data != null else []
		choices.append_array(grid.cells.keys())
		for coordinate: Vector2i in choices:
			if not grid.is_blocked(coordinate) and not grid.is_hazard(coordinate):
				rescue_context.target_hex = coordinate
				break
	rescue_objective = preload("res://combat/rescue_objective_view.gd").new()
	rescue_objective.name = "RescuePrisoner"
	rescue_objective.position = grid.hex_to_pixel(rescue_context.target_hex)
	rescue_objective.scale = Vector2.ONE * grid.hex_size / 32.0
	rescue_objective.z_index = 2
	rescue_objective.configure(rescue_context.template_id)
	grid.add_child(rescue_objective)


func _build_presentation() -> void:
	animation_settings.skip_animations = animation_settings.skip_animations or not animations_enabled
	presentation = PresentationQueue.new()
	presentation.name = "BattlePresentationQueue"
	presentation.settings = animation_settings
	add_child(presentation)
	presentation.busy_changed.connect(_presentation_busy_changed)
	var counter_parent := hand_ui.counters.get_parent()
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	counter_parent.remove_child(hand_ui.counters)
	counter_parent.add_child(row)
	counter_parent.move_child(row, 0)
	row.add_child(hand_ui.counters)
	hand_ui.counters.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hand_ui.counters.add_theme_font_size_override("font_size", 13)
	animation_speed_control = OptionButton.new()
	animation_speed_control.name = "AnimationSpeed"
	for label: String in ["1×", "2×", "4×"]: animation_speed_control.add_item(label)
	animation_speed_control.select(AnimationSettings.SPEEDS.find(animation_settings.speed))
	animation_speed_control.tooltip_text = "动画速度；不改变战斗规则或随机结果。"
	animation_speed_control.item_selected.connect(func(index: int) -> void: animation_settings.speed = AnimationSettings.SPEEDS[index])
	row.add_child(animation_speed_control)
	animation_skip_control = CheckButton.new()
	animation_skip_control.name = "SkipAnimations"
	animation_skip_control.text = "跳过动画"
	animation_skip_control.add_theme_font_size_override("font_size", 13)
	animation_skip_control.button_pressed = animation_settings.skip_animations
	animation_skip_control.toggled.connect(func(value: bool) -> void: animation_settings.skip_animations = value)
	row.add_child(animation_skip_control)
	card_animator = CardAnimator.new()
	card_animator.name = "CardAnimator"
	add_child(card_animator)
	card_animator.setup(hand_ui, presentation, deck)
	unit_animator = UnitAnimator.new()
	unit_animator.name = "UnitAnimator"
	add_child(unit_animator)
	unit_animator.setup(grid, presentation)
	feedback_animator = CombatFeedbackAnimator.new()
	feedback_animator.name = "CombatFeedbackAnimator"
	add_child(feedback_animator)
	feedback_animator.setup(unit_animator, presentation)
	skill_ui.configure_presentation(animation_settings)


func presentation_busy() -> bool:
	return is_instance_valid(presentation) and presentation.is_busy()


func _presentation_busy_changed(_busy: bool) -> void:
	if is_inside_tree(): _refresh_presentation_ui.call_deferred()


func _refresh_presentation_ui() -> void:
	if is_inside_tree() and _run_initialized_ready: _update_ui()


func skip_animations() -> void:
	if is_instance_valid(presentation): presentation.skip_all()


func _exit_tree() -> void:
	turn_serial += 1
	battle_state = BattleState.BATTLE_SETUP
	if is_instance_valid(presentation): presentation.cancel_all()


func _build_debug_clear_button() -> void:
	debug_clear_button = Button.new()
	debug_clear_button.name = "DebugClearBattle"
	debug_clear_button.text = "调试：一键清场"
	debug_clear_button.tooltip_text = "开发工具：通过正常死亡清理结束当前战斗，不造成伤害。Run 将标记为调试辅助。"
	debug_clear_button.theme = panel.theme
	debug_clear_button.custom_minimum_size = Vector2(180, 34)
	debug_clear_button.pressed.connect(debug_clear_battle)
	$DebugUI.add_child(debug_clear_button)
	_update_debug_clear_button()


func can_debug_clear_battle() -> bool:
	return not bool(get_meta("individual_commit_blocked", false)) and debug_tools_enabled and _run_initialized_ready and not debug_clear_pending and not _debug_clear_in_progress and battle_state in [BattleState.ROUND_START, BattleState.PLAYER_UNIT_TURN, BattleState.ENEMY_UNIT_TURN, BattleState.TURN_TRANSITION] and not enemy_units.is_empty()


func debug_clear_battle() -> bool:
	if not can_debug_clear_battle():
		return false
	debug_clear_pending = true
	skip_animations()
	_update_debug_clear_button()
	if _action_in_progress or battle_state in [BattleState.ENEMY_UNIT_TURN, BattleState.TURN_TRANSITION]:
		return true
	_apply_pending_debug_clear()
	return true


func _apply_pending_debug_clear() -> bool:
	if not debug_clear_pending or _action_in_progress or _debug_clear_in_progress:
		return false
	debug_clear_pending = false
	if not debug_tools_enabled or battle_state in [BattleState.BATTLE_SETUP, BattleState.BATTLE_WON, BattleState.BATTLE_LOST]:
		_update_debug_clear_button()
		return false
	var ordered: Array[EnemyUnit] = enemy_units.duplicate()
	ordered.sort_custom(func(a: EnemyUnit, b: EnemyUnit): return a.stable_order < b.stable_order)
	_debug_clear_in_progress = true
	_action_in_progress = true
	var cleared: int = 0
	for actor: EnemyUnit in ordered:
		if is_instance_valid(actor) and actor.force_defeat_for_debug():
			cleared += 1
	_action_in_progress = false
	_debug_clear_in_progress = false
	if cleared > 0:
		debug_clear_used = true
		debug_enemies_cleared += cleared
		last_action = "调试清场：清除 %d 个敌人；未造成伤害。" % cleared
		_emit_combat_event("DEBUG_CLEAR", {"enemies_cleared": cleared})
	_resolve_battlefield_change()
	_update_debug_clear_button()
	return cleared > 0


func _update_debug_clear_button() -> void:
	if debug_clear_button == null:
		return
	debug_clear_button.visible = debug_tools_enabled and not run_mode and battle_state in [BattleState.ROUND_START, BattleState.PLAYER_UNIT_TURN, BattleState.ENEMY_UNIT_TURN, BattleState.TURN_TRANSITION]
	debug_clear_button.disabled = not can_debug_clear_battle()


func _build_battlefield_selector() -> void:
	if not test_controls_enabled or not battlefield_selector_enabled or BattlefieldManager.MAPS.size() < 2: return
	battlefield_selector = OptionButton.new()
	battlefield_selector.name = "BattlefieldSelector"
	battlefield_selector.theme = panel.theme
	battlefield_selector.position = Vector2(490,14)
	battlefield_selector.custom_minimum_size = Vector2(270,34)
	for map: Resource in BattlefieldManager.MAPS: battlefield_selector.add_item("战场：" + map.display_name)
	battlefield_selector.select(BattlefieldManager.index_of(grid.battlefield_data.battlefield_id) if grid.battlefield_data != null else 0)
	battlefield_selector.tooltip_text = "切换地图会重新开始整场战斗。"
	battlefield_selector.item_selected.connect(select_battlefield)
	$DebugUI.add_child(battlefield_selector)

func select_battlefield(index: int) -> void:
	if not test_controls_enabled or _map_switch_pending or index < 0 or index >= BattlefieldManager.MAPS.size(): return
	var map: Resource = BattlefieldManager.load_map(index)
	var error := _validate_encounter_map(encounter_data, map)
	if not error.is_empty():
		last_action = error
		_update_ui()
		return
	_map_switch_pending = true
	_restart_normal.call_deferred(map)

func _restart_normal(map: Resource, next_encounter: Resource = null, configurations: Variant = null, preset_configurations: Variant = null, template_configurations: Variant = null) -> void:
	if not test_controls_enabled: return
	var fresh: Node = load("res://scenes/battle_test.tscn").instantiate()
	fresh.get_node("HexGrid").battlefield_data = map
	fresh.encounter_map_override = map
	fresh.encounter_data = next_encounter if next_encounter != null else encounter_data
	fresh.encounter_sandbox = encounter_sandbox
	fresh.debug_fixed_seed = debug_fixed_seed
	fresh.debug_events = debug_events
	fresh.debug_tools_enabled = debug_tools_enabled
	fresh.enemy_turn_delay = enemy_turn_delay
	fresh.loadout_overrides = (loadout_overrides if configurations == null else configurations).duplicate(true)
	fresh.stat_overrides = (stat_overrides if preset_configurations == null else preset_configurations).duplicate()
	fresh.template_overrides = (template_overrides if template_configurations == null else template_configurations).duplicate()
	fresh.get_node("DeckManager").shuffle_seed = deck.shuffle_seed
	fresh.battlefield_switch_count = battlefield_switch_count + 1
	fresh.name = name
	BattlefieldManager.restart(get_parent(),self,fresh,true)


func _build_character_lab() -> void:
	if not test_controls_enabled: return
	character_lab = CharacterLab.new()
	character_lab.theme = panel.theme
	$DebugUI.add_child(character_lab)
	character_lab.loadouts_applied.connect(apply_loadouts)
	character_lab.builds_applied.connect(apply_builds)
	character_lab.pool_builds_applied.connect(apply_builds)
	character_lab.offer_generated.connect(record_skill_offers)
	character_lab_button = Button.new()
	character_lab_button.name = "CharacterConfiguration"
	character_lab_button.text = "普通角色构筑"
	character_lab_button.tooltip_text = "测试属性、配置三个技能与一个特质；应用后重新开始整场战斗。"
	character_lab_button.theme = panel.theme
	character_lab_button.anchor_left = 1.0
	character_lab_button.anchor_right = 1.0
	character_lab_button.offset_left = -350.0
	character_lab_button.offset_right = -150.0
	character_lab_button.offset_top = 14.0
	character_lab_button.offset_bottom = 48.0
	character_lab_button.visible = loadout_restart_requested.get_connections().is_empty()
	$DebugUI.add_child(character_lab_button)
	character_lab_button.pressed.connect(show_character_lab)
	special_lab_button = Button.new()
	special_lab_button.name = "SpecialCharacterLab"
	special_lab_button.text = "特殊角色实验室"
	special_lab_button.tooltip_text = "进入场景16，测试重型獒犬与血猎犬的固定能力和公开代价。"
	special_lab_button.theme = panel.theme
	special_lab_button.add_theme_font_size_override("font_size", 14)
	special_lab_button.anchor_left = 1.0
	special_lab_button.anchor_right = 1.0
	special_lab_button.offset_left = -144.0
	special_lab_button.offset_right = -16.0
	special_lab_button.offset_top = 14.0
	special_lab_button.offset_bottom = 48.0
	special_lab_button.visible = character_lab_button.visible
	$DebugUI.add_child(special_lab_button)
	special_lab_button.pressed.connect(show_special_lab)


func show_character_lab() -> void:
	if not test_controls_enabled: return
	var players: Array = grid.get_children().filter(func(actor): return actor is TestUnit)
	character_lab.open_for(players, loadout_overrides, stat_overrides, template_overrides)


func show_special_lab() -> void:
	if not test_controls_enabled or _map_switch_pending:
		return
	_map_switch_pending = true
	_open_special_lab.call_deferred()


func _open_special_lab() -> void:
	if not test_controls_enabled: return
	# 运行时加载避免 Sandbox 与 Battle 场景互相 preload。
	var sandbox_screen: Control = load("res://scenes/combat_sandbox.tscn").instantiate()
	sandbox_screen.initial_scenario_index = 15
	BattlefieldManager.restart(get_parent(), self, sandbox_screen, true)
	sandbox_screen.show_special_lab()


func apply_loadouts(configurations: Dictionary) -> bool:
	return apply_builds(configurations, {})


func apply_builds(configurations: Dictionary, presets: Dictionary, templates: Dictionary = {}) -> bool:
	if not test_controls_enabled or _map_switch_pending or _action_in_progress:
		return false
	var fresh_configurations: Dictionary = loadout_overrides.duplicate(true)
	var fresh_presets: Dictionary = stat_overrides.duplicate()
	var fresh_templates: Dictionary = template_overrides.duplicate()
	for slot_id: Variant in templates:
		var players: Array = grid.get_children().filter(func(actor): return actor is TestUnit and actor.build_slot_id == slot_id)
		var template_id: Variant = templates[slot_id]
		if not slot_id is String or not template_id is String or players.is_empty() or players[0].is_special_character() or NormalCatalog.get_character(template_id) == null:
			last_action = "普通模板只能应用到现有的普通队伍槽。"
			_update_ui()
			return false
		fresh_templates[slot_id] = template_id
	for character_id: Variant in configurations:
		if not character_id is String:
			last_action = "角色配置键必须是角色 ID。"
			_update_ui()
			return false
		var players: Array = grid.get_children().filter(func(actor): return actor is TestUnit and actor.build_slot_id == character_id)
		var configuration: Variant = configurations[character_id]
		if players.is_empty() or players[0].character_data == null or not configuration is CharacterLoadout:
			last_action = "无效的角色或技能配置。"
			_update_ui()
			return false
		var definition: Resource = NormalCatalog.get_character(fresh_templates[character_id]) if fresh_templates.has(character_id) else players[0].character_data
		var reason: String = configuration.validate(definition.character_kind, definition.special_profile)
		if not reason.is_empty():
			last_action = "技能配置无效：" + reason
			_update_ui()
			return false
		fresh_configurations[character_id] = configuration.duplicate(true)
	for character_id: Variant in presets:
		if not character_id is String:
			last_action = "测试属性配置键必须是角色 ID。"
			_update_ui()
			return false
		var players: Array = grid.get_children().filter(func(actor): return actor is TestUnit and actor.build_slot_id == character_id)
		var preset_id: Variant = presets[character_id]
		if players.is_empty() or not preset_id is String:
			last_action = "无效的角色或测试属性配置。"
			_update_ui()
			return false
		if players[0].character_data.character_kind == 1 and not String(preset_id).is_empty():
			last_action = "特殊角色使用固定属性，不能应用普通测试预设。"
			_update_ui()
			return false
		var reason: String = StatPresets.validate_id(preset_id)
		if not reason.is_empty():
			last_action = reason
			_update_ui()
			return false
		fresh_presets[character_id] = preset_id
	# 只把配置传给新战斗；当前单位的 AP、冷却与技能不会热切换。
	if not pool_build_restart_requested.get_connections().is_empty():
		_map_switch_pending = true
		pool_build_restart_requested.emit(fresh_configurations, fresh_presets, fresh_templates)
	elif not build_restart_requested.get_connections().is_empty():
		_map_switch_pending = true
		build_restart_requested.emit(fresh_configurations, fresh_presets)
	elif not loadout_restart_requested.get_connections().is_empty():
		_map_switch_pending = true
		loadout_restart_requested.emit(fresh_configurations)
	else:
		_map_switch_pending = true
		_restart_normal.call_deferred(grid.battlefield_data, null, fresh_configurations, fresh_presets, fresh_templates)
	return true


func record_skill_offers(plan: Dictionary) -> void:
	if not test_controls_enabled: return
	var metrics := {"COMPLEMENT": "offer_complement_count", "BRIDGE": "offer_bridge_count", "WILDCARD": "offer_wildcard_count"}
	for slot: Dictionary in plan.get("slots", []):
		if metrics.has(slot.get("selected_role", "")):
			_emit_combat_event("SYNERGY", {"metric": metrics[slot.selected_role], "skill": slot.skill_id, "seed": plan.seed})


func _validate_encounter_map(encounter: Resource, map: Resource) -> String:
	if encounter == null: return BattlefieldManager.validate_map(map, map.default_spawns.values())
	return EncounterManager.validate(encounter, map, [map.default_spawns["DogA"], map.default_spawns["DogB"]])

func load_encounter(encounter: Resource) -> bool:
	if not test_controls_enabled or _map_switch_pending: return false
	var index := EncounterManager.battlefield_index(encounter)
	if index < 0:
		last_action = "未知战场。"
		_update_ui()
		return false
	var map: Resource = BattlefieldManager.load_map(index)
	var error := _validate_encounter_map(encounter, map)
	if not error.is_empty():
		last_action = "遭遇配置错误：" + error
		_update_ui()
		return false
	_map_switch_pending = true
	_restart_normal.call_deferred(map, encounter)
	return true

func restart_encounter() -> void:
	if not test_controls_enabled or _map_switch_pending or encounter_data == null: return
	var index: int = BattlefieldManager.index_of(grid.battlefield_data.battlefield_id)
	select_battlefield(index)

func _build_encounter_controls() -> void:
	if not test_controls_enabled: return
	target_debug_panel = TargetDebugPanel.new()
	target_debug_panel.theme = panel.theme
	$DebugUI.add_child(target_debug_panel)
	target_debug_panel.setup(self)
	if encounter_data == null: return
	$DebugUI/Title.hide()
	order_label.position.y = 74
	encounter_controls = EncounterControls.new()
	encounter_controls.theme = panel.theme
	$DebugUI.add_child(encounter_controls)
	encounter_controls.setup(self)
	if battlefield_selector != null:
		battlefield_selector.position.x = 570
		battlefield_selector.custom_minimum_size.x = 190

func show_target_debug() -> void:
	if not test_controls_enabled: return
	target_debug_panel.refresh()
	target_debug_panel.popup_centered(Vector2i(760, 540))


func _place_initial_unit(actor: Node2D) -> bool:
	var coordinate: Vector2i = actor.hex_coordinate
	if grid.is_blocked(coordinate):
		if encounter_predeployed or (encounter_data != null and grid.battlefield_data != null and grid.battlefield_data.layout_mode != 0):
			return false
		var found := false
		for candidate: Vector2i in grid.cells:
			if not grid.is_blocked(candidate):
				coordinate = candidate
				found = true
				break
		if not found:
			push_error("Battle setup needs one free walkable hex per unit.")
			return false
		push_warning("Invalid initial hex for %s; using %s." % [actor.name, coordinate])
	actor.hex_coordinate = coordinate
	actor.position = grid.hex_to_pixel(coordinate)
	actor.scale = Vector2.ONE * grid.hex_size / 32.0
	grid.set_occupied(coordinate, true)
	return true


func _layout_board() -> void:
	stats_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	intent_label.get_parent().custom_minimum_size.y = 64.0 if player_units.any(func(actor: Node) -> bool: return actor.mental_rules_enabled) else 100.0
	var viewport_size := get_viewport_rect().size
	var reserved_height: float = 444.0 if run_mode else (504.0 if encounter_data != null else 480.0)
	var top: float = 76.0 if run_mode else (139.0 if encounter_data != null else 115.0)
	if debug_tools_enabled and not run_mode:
		if debug_clear_button != null:
			debug_clear_button.position = Vector2(24.0, top)
		top += 38.0
		reserved_height += 38.0
	var available := Vector2(maxf(100.0, viewport_size.x - 380.0), maxf(100.0, viewport_size.y - reserved_height))
	var bounds: Rect2 = grid.get_board_bounds()
	var zoom: float = minf(1.0, minf(available.x / bounds.size.x, available.y / bounds.size.y))
	grid.scale = Vector2.ONE * zoom
	for cell: Node in grid.cells.values():
		var width: float = maxf(1.5,1.1/maxf(zoom,0.01))
		if not is_equal_approx(cell.outline_width,width):
			cell.outline_width=width
			cell.queue_redraw()
	grid.position = Vector2(20.0, top) + (available - bounds.size * zoom) * 0.5 - bounds.position * zoom


func _input(event: InputEvent) -> void:
	if battle_state == BattleState.PLAYER_UNIT_TURN and (selected_card != null or selected_skill != null):
		if event.is_action_pressed("ui_cancel") or (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and event.pressed):
			if selected_skill != null:
				cancel_skill_targeting()
			else:
				cancel_card_targeting()
			get_viewport().set_input_as_handled()
			return
	if battle_state in [BattleState.PLAYER_UNIT_TURN, BattleState.ENEMY_UNIT_TURN] and event is InputEventMouseMotion:
		_update_hover(event.position)


func _update_hover(mouse: Vector2) -> void:
	hovered_hex = grid.pixel_to_hex(grid.to_local(mouse))
	hover_active = get_viewport_rect().has_point(mouse) and not panel.get_global_rect().has_point(mouse) and not hand_ui.get_global_rect().has_point(mouse) and not skill_ui.get_global_rect().has_point(mouse) and not order_label.get_global_rect().has_point(mouse) and grid.cells.has(hovered_hex)
	grid.show_hover(hovered_hex, hover_active)
	hex_label.text = "坐标：(%d, %d)" % [hovered_hex.x, hovered_hex.y] if hover_active else "坐标：—"
	if hover_active and grid.battlefield_data != null and grid.battlefield_data.layout_mode != 0 and encounter_controls != null and encounter_controls.deployment_overlay.visible:
		var offset: Vector2i = grid.battlefield_data.axial_to_offset(hovered_hex.x,hovered_hex.y)
		hex_label.text += " 列行：(%d, %d)" % [offset.x,offset.y]
	_update_pattern_preview()
	_update_attack_preview()
	_update_inspection()
	_refresh_hand_ui()


func _clear_hover() -> void:
	hover_active = false
	grid.show_hover(Vector2i.ZERO, false)
	hex_label.text = "坐标：—"
	_update_attack_preview()
	_refresh_hand_ui()


func _unhandled_input(event: InputEvent) -> void:
	if battle_state != BattleState.PLAYER_UNIT_TURN:
		return
	if event.is_action_pressed("ui_cancel"):
		_clear_selection()
		selected_unit = current_acting_unit as TestUnit
		if is_instance_valid(selected_unit):
			selected_unit.set_selected(true)
		_update_ui()
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		handle_hex_click(grid.pixel_to_hex(grid.to_local(event.position)))


func get_player_at(coordinate: Vector2i) -> TestUnit:
	for actor in player_units:
		if actor.is_alive() and actor.hex_coordinate == coordinate:
			return actor
	return null


func get_enemy_at(coordinate: Vector2i) -> EnemyUnit:
	for actor in enemy_units:
		if actor.is_alive() and actor.hex_coordinate == coordinate:
			return actor
	return null


func get_basic_target_at(coordinate: Vector2i) -> Node2D:
	var enemy := get_enemy_at(coordinate)
	if enemy != null:
		return enemy
	return grid.get_object_at(coordinate)


func _on_object_destroyed(object: Node2D) -> void:
	_emit_combat_event("TEMP_OBJECT_DESTROYED" if object.get("owner_stable_id") != null else "CRATE_DESTROYED", {"hex": object.hex_coordinate})
	_request_battlefield_refresh()


func handle_hex_click(coordinate: Vector2i) -> void:
	if presentation_busy() or battle_state != BattleState.PLAYER_UNIT_TURN:
		return
	if selected_skill != null:
		play_selected_skill(coordinate)
		return
	if selected_card != null:
		play_selected_card(coordinate)
		return
	var clicked_player := get_player_at(coordinate)
	if clicked_player != null:
		if clicked_player != current_acting_unit:
			last_action = "现在只能控制当前行动的小狗。"
			_update_ui()
			return
		_clear_selection(false)
		_actions_revealed = true
		selected_unit = clicked_player
		selected_unit.set_selected(true)
		_refresh_action_ranges()
		_update_ui()
		return
	if not _can_player_act() or not _actions_revealed:
		return
	_refresh_action_ranges()
	if actor_movement_blocked(current_acting_unit, coordinate):
		return
	var target: Node2D = get_basic_target_at(coordinate)
	var actor: TestUnit = current_acting_unit as TestUnit
	if target != null:
		if not attack_targets.has(coordinate):
			return
		_action_in_progress = true
		var previous_ap: int = actor.ap
		actor.ap -= actor.attack_ap_cost
		last_action = "%s 攻击 %s，造成 %d 点伤害。" % [actor.display_name, target.display_name, actor.attack_damage]
		_log_event("PLAYER", "%s AP %d -> %d" % [last_action, previous_ap, actor.ap])
		var resolved := effects.resolve(actor, target, [Effect.make(Effect.Type.DAMAGE, actor.attack_damage)], Vector2i.ZERO, "BASIC_ATTACK")
		last_action = "%s 攻击 %s，实际伤害 %d。" % [actor.display_name, target.display_name, resolved.damage]
		_emit_combat_event("BASIC_ATTACK", {"unit": _unit_data(actor), "target": String(target.name), "ap": actor.attack_ap_cost, "damage": resolved.damage})
		_action_in_progress = false
		_resolve_battlefield_change()
	elif actor.ap > 0 and movement_range.has(coordinate):
		_action_in_progress = true
		var previous_hex: Vector2i = actor.hex_coordinate
		var previous_ap: int = actor.ap
		var move_effect := Effect.make(Effect.Type.MOVE_SELF)
		move_effect.distance = actor.effective_move_range()
		effects.resolve(actor, actor, [move_effect], coordinate, "MOVE")
		actor.ap -= 1
		_emit_combat_event("MOVE", {"unit": _unit_data(actor), "from": previous_hex, "to": coordinate, "ap": 1})
		last_action = "%s 从 %s 移至 %s，行动点 %d → %d。" % [actor.display_name, previous_hex, coordinate, previous_ap, actor.ap]
		_log_event("PLAYER", last_action)
		_action_in_progress = false
		_resolve_battlefield_change()


func _move_actor(actor: Node2D, coordinate: Vector2i) -> void:
	var previous:Vector2i=actor.hex_coordinate
	grid.set_occupied(actor.hex_coordinate, false)
	actor.hex_coordinate = coordinate
	actor.position = grid.hex_to_pixel(coordinate)
	grid.set_occupied(coordinate, true)
	grid.Mechanisms.enter(grid, coordinate)
	if grid.has_meta("prototype_layered"):grid.prototype_moved(actor,previous)
	if enemy_actions != null: enemy_actions.ecology.on_landing(actor)


func _request_battlefield_refresh() -> void:
	if battle_state not in [BattleState.PLAYER_UNIT_TURN, BattleState.ENEMY_UNIT_TURN] or _refresh_pending:
		return
	_refresh_pending = true
	_flush_battlefield_refresh.call_deferred()


func _flush_battlefield_refresh() -> void:
	if _refresh_pending and not _action_in_progress:
		_resolve_battlefield_change()


func _resolve_battlefield_change() -> void:
	_refresh_pending = false
	_commit_pending_flees()
	if boss_runtime != null: boss_runtime.refresh_phase()
	if debug_clear_pending and not _action_in_progress and battle_state == BattleState.PLAYER_UNIT_TURN:
		_apply_pending_debug_clear()
		return
	if _check_battle_end():
		return
	if battle_state == BattleState.TURN_TRANSITION and current_acting_unit == null:
		_continue_after_flee.call_deferred(turn_serial)
		return
	if battle_state in [BattleState.PLAYER_UNIT_TURN, BattleState.ENEMY_UNIT_TURN] and (not is_instance_valid(current_acting_unit) or not current_acting_unit.is_alive()):
		end_current_unit_turn(turn_serial, "death")
		return
	refresh_enemy_intents()
	_refresh_action_ranges()
	_update_ui()


func _check_battle_end() -> bool:
	if player_units.is_empty():
		_finish_battle(BattleState.BATTLE_LOST)
		return true
	var requires_map_objective: bool = grid.has_method("lab_requires_objective") and grid.lab_requires_objective()
	if not requires_map_objective and (boss_runtime.victory_ready() if boss_runtime != null else enemy_units.is_empty()):
		_finish_battle(BattleState.BATTLE_WON)
		return true
	return battle_state == BattleState.BATTLE_WON or battle_state == BattleState.BATTLE_LOST


func refresh_enemy_intents() -> void:
	if battle_state in [BattleState.BATTLE_SETUP, BattleState.BATTLE_WON, BattleState.BATTLE_LOST]:
		return
	reserved_hexes.clear()
	for actor in get_enemy_planning_order():
		# 正在执行的敌人保持锁定；其他单位仍使用动态预览。
		if actor == current_acting_unit and current_enemy_action_snapshot != null and not initiative_queue[current_turn_index].completed:
			if current_enemy_action_snapshot.is_movement():
				reserved_hexes[current_enemy_action_snapshot.target_hex] = actor
			continue
		if actor.is_archetype():
			var old: Dictionary = _intent_data(actor.intent)
			actor.intent = enemy_actions.evaluate_intent(actor)
			if boss_runtime != null and boss_runtime.owns(actor): boss_runtime.set_telegraph(actor, actor.intent, false)
			if actor.intent.is_movement(): reserved_hexes[actor.intent.target_hex] = actor
			_emit_combat_event("INTENT", {"unit": _unit_data(actor), "old": old, "new": _intent_data(actor.intent), "terrain_change": _terrain_change_pending, "cause": _intent_change_cause})
			continue
		var priority := Priority.new(grid)
		var attack_candidates: Array = player_units.filter(func(player): return target_invalid_reason(actor, player, actor.attack_range, actor.attack_requires_los).is_empty())
		var evaluation := priority.evaluate(actor, attack_candidates if not attack_candidates.is_empty() else player_units, priority.rules_for(actor))
		var target: TestUnit = evaluation.target
		var closest: int = grid.hex_distance(actor.hex_coordinate, target.hex_coordinate) if target != null else 1000000
		var old_intent: Dictionary = _intent_data(actor.intent)
		actor.intent = null
		if target == null:
			continue
		var preview := EnemyIntent.new()
		Priority.attach(preview, evaluation)
		preview.target_unit = target
		if closest <= actor.attack_range and (not actor.attack_requires_los or grid.has_los(actor.hex_coordinate,target.hex_coordinate)):
			preview.type = EnemyIntent.Type.ATTACK
			preview.base_damage = actor.attack_damage
			preview.damage = Resolver.damage_preview(actor, target, actor.attack_damage).final
		else:
			preview.type = EnemyIntent.Type.MOVE
			preview.target_hex = actor.hex_coordinate
			var reserved: Array[Vector2i] = []
			reserved.assign(reserved_hexes.keys())
			var costs: Dictionary[Vector2i, int] = grid.get_reachable_costs(actor.hex_coordinate, 0 if actor.statuses.has("rooted") else actor.move_range, reserved)
			var candidates: Array[Vector2i] = []
			candidates.assign(costs.keys())
			var navigation: Dictionary = grid.navigation_costs(target.hex_coordinate) if grid.battlefield_data != null and grid.battlefield_data.layout_version == 2 else {}
			candidates.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
				var distance_a: int = int(navigation.get(a, 9999)) if not navigation.is_empty() else grid.hex_distance(a, target.hex_coordinate)
				var distance_b: int = int(navigation.get(b, 9999)) if not navigation.is_empty() else grid.hex_distance(b, target.hex_coordinate)
				if distance_a != distance_b:
					return distance_a < distance_b
				if costs[a] != costs[b]:
					return costs[a] < costs[b]
				if grid.is_hazard(a) != grid.is_hazard(b):
					return not grid.is_hazard(a)
				return a.x < b.x or (a.x == b.x and a.y < b.y))
			if not candidates.is_empty():
				preview.target_hex = candidates[0]
			# 预留同时阻止后续敌人穿过此目标；实际 occupancy 完全不变。
			reserved_hexes[preview.target_hex] = actor
		actor.intent = preview
		_emit_combat_event("INTENT", {"unit": _unit_data(actor), "old": old_intent, "new": _intent_data(preview), "terrain_change": _terrain_change_pending, "cause": _intent_change_cause})
		_log_event("INTENT REFRESH", _describe_intent(actor, preview))
	_terrain_change_pending = false
	_intent_change_cause = ""
	_update_threats()


func start_battle() -> void:
	if battle_state != BattleState.BATTLE_SETUP:
		return
	if debug_fixed_seed < 0:
		_initiative_rng.randomize()
	else:
		_initiative_rng.seed = debug_fixed_seed
	start_new_round()


func start_new_round() -> void:
	if _check_battle_end():
		return
	battle_state = BattleState.ROUND_START
	round_number += 1
	grid.Mechanisms.begin_round(grid, round_number)
	for player: Node2D in player_units:
		Traits.reset_round(player)
	for unit: Node2D in player_units + enemy_units: unit.action_memory.reset_round()
	_clear_selection()
	current_enemy_action_snapshot = null
	current_acting_unit = null
	build_initiative_queue()
	deck.draw_cards(deck.MAX_HAND_SIZE - deck.hand.size())
	current_turn_index = 0
	var order: Array[Dictionary] = []
	for entry in initiative_queue:
		order.append(_unit_data(entry.unit))
	_emit_combat_event("ROUND_START", {"order": order})
	_log_event("ROUND", "第 %d 轮开始" % round_number)
	refresh_enemy_intents()
	start_current_unit_turn()


func build_initiative_queue() -> void:
	if battle_state != BattleState.ROUND_START:
		return
	initiative_queue.clear()
	for actor: Node2D in player_units + enemy_units:
		if is_instance_valid(actor) and actor.is_alive():
			var entry := InitiativeEntry.new(actor, _initiative_rng.randi_range(1, 6))
			initiative_queue.append(entry)
			_log_event("INITIATIVE", "%s | SPD %d | Roll %d | Total %d" % [actor.display_name, entry.speed, entry.hidden_roll, entry.initiative_score])
	initiative_queue.sort_custom(InitiativeEntry.acts_before)
	var names := PackedStringArray()
	for entry in initiative_queue:
		names.append(entry.unit.display_name)
	_log_event("TURN ORDER", " -> ".join(names))


func start_current_unit_turn() -> void:
	if _check_battle_end():
		return
	while current_turn_index < initiative_queue.size():
		var entry := initiative_queue[current_turn_index]
		if is_instance_valid(entry.unit) and entry.unit.is_alive() and not entry.completed:
			break
		entry.completed = true
		current_turn_index += 1
	if current_turn_index >= initiative_queue.size():
		_close_round(true)
		_log_event("ROUND", "第 %d 轮结束" % round_number)
		start_new_round()
		return
	turn_serial += 1
	current_acting_unit = initiative_queue[current_turn_index].unit
	current_enemy_action_snapshot = null
	_clear_selection()
	current_acting_unit.action_memory.reset_own_turn()
	_expire_temporary_objects(String(current_acting_unit.name))
	current_acting_unit.statuses.begin_turn()
	current_acting_unit.set_acting(true)
	_log_event("TURN START", current_acting_unit.display_name)
	if current_acting_unit is TestUnit:
		battle_state = BattleState.PLAYER_UNIT_TURN
		var player := current_acting_unit as TestUnit
		if player.mental_rules_enabled and player.stress >= TestUnit.Mental.BREAKDOWN:
			_on_mental_changed("PANICKED", "BREAKDOWN", player)
			_resolve_battlefield_change()
			return
		Traits.reset_own_turn(player)
		if player.is_special_character():
			_emit_combat_event("SPECIAL_TURN", {"unit": _unit_data(player)})
			_action_in_progress = true
			SpecialRules.on_own_turn_start(player, self)
			_action_in_progress = false
			if _check_battle_end(): return
			if not player.is_alive():
				end_current_unit_turn(turn_serial, "death")
				return
		var panic_ap_lost: int
		if player.is_special_character():
			panic_ap_lost = player.refresh_ap()
			Traits.event(player, TraitData.TriggerType.TURN_START, player, player, self)
		else:
			Traits.event(player, TraitData.TriggerType.TURN_START, player, player, self)
			if player.mental_rules_enabled and player.stress >= TestUnit.Mental.PANICKED: player.statuses.apply("panicked")
			panic_ap_lost = player.refresh_ap()
		if _initial_ap_pending.has(String(player.name)):
			var initial_ap: int = _initial_ap_pending[String(player.name)]
			panic_ap_lost = mini(initial_ap, panic_ap_lost)
			player.ap = maxi(0, initial_ap - panic_ap_lost)
			_initial_ap_pending.erase(String(player.name))
		if panic_ap_lost > 0:
			_emit_combat_event("PANIC_AP_LOST", {"unit": _unit_data(player), "amount": panic_ap_lost})
		_emit_combat_event("TURN_START", {"unit": _unit_data(player), "ap": player.ap})
		selected_unit = player
		player.set_selected(true)
		last_action = "轮到 %s：点击它显示行动范围，或直接选择卡牌。" % player.display_name
		refresh_enemy_intents()
		_refresh_action_ranges()
		_update_ui()
	else:
		battle_state = BattleState.ENEMY_UNIT_TURN
		current_acting_unit.begin_ability_turn()
		if current_acting_unit.statuses.has("disrupted"):
			_emit_combat_event("SYNERGY", {"metric": "disrupted_enemy_turns", "unit": _unit_data(current_acting_unit)})
		_emit_combat_event("TURN_START", {"unit": _unit_data(current_acting_unit), "ap": 0})
		refresh_enemy_intents()
		var enemy := current_acting_unit as EnemyUnit
		current_enemy_action_snapshot = enemy.intent.snapshot()
		if boss_runtime != null and boss_runtime.owns(enemy): boss_runtime.set_telegraph(enemy, current_enemy_action_snapshot, true)
		last_action = "%s 的行动已锁定。" % enemy.display_name
		_log_event("INTENT LOCK", _describe_intent(enemy, current_enemy_action_snapshot))
		_update_ui()
		_run_enemy_unit_turn(enemy, current_enemy_action_snapshot, turn_serial)


func _run_enemy_unit_turn(actor: EnemyUnit, plan: EnemyIntent, serial: int) -> void:
	if bool(get_meta("ecology_manual_step",false)):
		await ecology_enemy_step
	else:
		await get_tree().create_timer(enemy_turn_delay).timeout
	if serial != turn_serial or battle_state != BattleState.ENEMY_UNIT_TURN or actor != current_acting_unit:
		return
	if not is_instance_valid(actor) or not actor.is_alive():
		end_current_unit_turn(serial, "resolved")
		return
	_action_in_progress = true
	_execute_enemy_intent(actor, plan)
	_action_in_progress = false
	if presentation_busy():
		await presentation.drain()
		if not is_instance_valid(presentation) or presentation.is_exiting(): return
		if serial != turn_serial or battle_state != BattleState.ENEMY_UNIT_TURN or actor != current_acting_unit: return
	if _apply_pending_debug_clear():
		return
	if _check_battle_end():
		return
	# 此敌人的下次预览属于未来轮次，不再抢占本轮待行动敌人的预留。
	initiative_queue[current_turn_index].completed = true
	_resolve_battlefield_change()
	end_current_unit_turn(serial, "resolved")


func _on_end_turn_pressed() -> void:
	if _can_player_act():
		end_current_unit_turn()


func end_current_unit_turn(expected_serial: int = -1, reason: String = "manual") -> void:
	if battle_state not in [BattleState.PLAYER_UNIT_TURN, BattleState.ENEMY_UNIT_TURN]:
		return
	if expected_serial >= 0 and expected_serial != turn_serial:
		return
	if expected_serial < 0 and not _can_player_act():
		return
	if is_instance_valid(current_acting_unit):
		Traits.event(current_acting_unit, TraitData.TriggerType.TURN_END, current_acting_unit, current_acting_unit, self)
		for status_id: String in current_acting_unit.statuses.end_turn():
			_emit_combat_event("STATUS_EXPIRED", {"unit": _unit_data(current_acting_unit), "status": status_id})
	if current_acting_unit is TestUnit:
		SpecialRules.on_own_turn_end(current_acting_unit, self)
	_record_turn_end(reason)
	battle_state = BattleState.TURN_TRANSITION
	_refresh_pending = false
	initiative_queue[current_turn_index].completed = true
	if is_instance_valid(current_acting_unit):
		_log_event("TURN END", current_acting_unit.display_name)
		current_acting_unit.set_acting(false)
	current_acting_unit = null
	current_enemy_action_snapshot = null
	_clear_selection()
	_update_ui()
	_advance_after_turn.call_deferred(turn_serial)


func _advance_after_turn(serial: int) -> void:
	if battle_state != BattleState.TURN_TRANSITION or serial != turn_serial:
		return
	if _apply_pending_debug_clear():
		return
	current_turn_index += 1
	start_current_unit_turn()


func _can_player_act() -> bool:
	return not bool(get_meta("individual_commit_blocked", false)) and not presentation_busy() and battle_state == BattleState.PLAYER_UNIT_TURN and is_instance_valid(current_acting_unit) and current_acting_unit is TestUnit and current_acting_unit.is_alive() and player_units.has(current_acting_unit)


func get_enemy_planning_order() -> Array[EnemyUnit]:
	var ordered: Array[EnemyUnit] = []
	# 先按当前轮已确定的队列排列尚未行动的敌人。
	for index in range(maxi(0, current_turn_index), initiative_queue.size()):
		var entry := initiative_queue[index]
		if not entry.completed and is_instance_valid(entry.unit) and entry.unit is EnemyUnit and entry.unit.is_alive():
			ordered.append(entry.unit)
	var later: Array[EnemyUnit] = []
	for actor in enemy_units:
		if is_instance_valid(actor) and actor.is_alive() and not ordered.has(actor):
			later.append(actor)
	later.sort_custom(func(a: EnemyUnit, b: EnemyUnit) -> bool:
		return a.speed > b.speed if a.speed != b.speed else a.stable_order < b.stable_order)
	ordered.append_array(later)
	return ordered


func has_acted(actor: Node2D) -> bool:
	for entry in initiative_queue:
		if entry.unit == actor:
			return entry.completed
	return false


func _execute_enemy_intent(actor: EnemyUnit, plan: EnemyIntent) -> void:
	if battle_state != BattleState.ENEMY_UNIT_TURN or actor != current_acting_unit or not actor.is_alive():
		return
	if not actor.is_ecology() and grid.has_meta("prototype_layered") and grid.prototype_enemy_action(actor,plan):return
	if boss_runtime != null and boss_runtime.owns(actor) and not boss_runtime.begin_action(actor, plan): return
	if actor.is_ecology() and plan.ability == null and grid.has_meta("prototype_layered") and grid.prototype_enemy_action(actor,plan):return
	_log_event("ENEMY TURN", _describe_intent(actor, plan))
	if plan.ability != null:
		last_action = enemy_actions.execute(actor,plan)
		if boss_runtime != null and boss_runtime.owns(actor): boss_runtime.finish_action(actor, last_action)
		_emit_combat_event("ENEMY_ACTION", {"unit": _unit_data(actor), "message": last_action})
		return
	var target: TestUnit = plan.target_unit as TestUnit
	if plan.type == EnemyIntent.Type.ATTACK:
		if is_instance_valid(target) and target.is_alive() and grid.hex_distance(actor.hex_coordinate, target.hex_coordinate) <= actor.attack_range and (not actor.attack_requires_los or grid.has_los(actor.hex_coordinate,target.hex_coordinate)):
			last_action = "%s 攻击 %s，造成 %d 点伤害。" % [actor.display_name, target.display_name, plan.damage]
			var resolved := effects.resolve(actor, target, [Effect.make(Effect.Type.DAMAGE, plan.base_damage)], Vector2i.ZERO, "ENEMY_ATTACK")
			last_action = "%s 攻击 %s，实际伤害 %d。" % [actor.display_name, target.display_name, resolved.damage]
		else:
			last_action = "%s 攻击失败：%s。" % [actor.display_name, target_invalid_reason(actor,target,actor.attack_range,actor.attack_requires_los)]
	else:
		if plan.target_hex == actor.hex_coordinate:
			last_action = "%s 在 %s 等待。" % [actor.display_name, actor.hex_coordinate]
		elif effects.can_move(actor, plan.target_hex, actor.move_range):
			var move_effect := Effect.make(Effect.Type.MOVE_SELF)
			move_effect.distance = actor.move_range
			effects.resolve(actor, actor, [move_effect], plan.target_hex, "ENEMY_MOVE")
			last_action = "%s 移动至 %s。" % [actor.display_name, plan.target_hex]
		else:
			last_action = "%s 移动失败：目标格不可达。" % actor.display_name
	_emit_combat_event("ENEMY_ACTION", {"unit": _unit_data(actor), "message": last_action})
	_log_event("ENEMY RESULT", last_action)
	if boss_runtime != null and boss_runtime.owns(actor): boss_runtime.finish_action(actor, last_action)


func _clear_selection(clear_hover: bool = true) -> void:
	_actions_revealed = false
	cancel_skill_targeting(false)
	cancel_card_targeting(false)
	for player in player_units:
		player.set_selected(false)
	selected_unit = null
	movement_range.clear()
	attack_targets.clear()
	grid.show_movement_range(movement_range)
	grid.show_attack_range(attack_targets)
	if clear_hover:
		_clear_hover()


func _refresh_action_ranges() -> void:
	movement_range.clear()
	attack_targets.clear()
	if selected_skill != null:
		skill_targets = get_valid_skill_targets(selected_skill) if not is_instance_valid(skill_target_unit) else get_rescue_destinations()
		grid.show_skill_targets(skill_targets)
		_update_pattern_preview()
		grid.show_movement_range([])
		grid.show_attack_range([])
		return
	if selected_card != null:
		if not _can_use_card(selected_card):
			cancel_card_targeting(false)
		else:
			card_targets = get_valid_card_targets(selected_card.data, selected_unit)
			grid.show_card_targets(card_targets, selected_card.data.target_type)
			grid.show_movement_range([])
			grid.show_attack_range([])
			return
	if _can_player_act() and _actions_revealed and is_instance_valid(selected_unit) and selected_unit == current_acting_unit and selected_unit.ap > 0:
		movement_range = grid.get_movement_range(selected_unit.hex_coordinate, 0 if selected_unit.statuses.has("rooted") else selected_unit.effective_move_range() + Traits.movement_bonus(selected_unit, "MOVE"))
		if selected_unit.ap >= selected_unit.attack_ap_cost:
			for actor: Node2D in enemy_units + grid.objects.values():
				if target_invalid_reason(selected_unit,actor,selected_unit.attack_range,selected_unit.attack_requires_los).is_empty():
					attack_targets.append(actor.hex_coordinate)
	grid.show_movement_range(movement_range)
	grid.show_attack_range(attack_targets)


func _on_unit_damaged(amount: int, actor: Node2D) -> void:
	feedback_animator.capture_hit(actor, amount)
	_emit_combat_event("DAMAGE_TAKEN", {"unit": _unit_data(actor), "amount": amount})
	_log_event("DAMAGE", "%s -%d HP (%d remaining)" % [actor.display_name, amount, actor.hp])
	_request_battlefield_refresh()


func _on_unit_healed(amount: int, actor: Node2D) -> void:
	feedback_animator.capture_heal(actor, amount)


func _on_mental_changed(before: String, after: String, actor: Node2D) -> void:
	_emit_combat_event("MENTAL_STATE", {"unit": _unit_data(actor), "before": before, "after": after, "stress": actor.stress})
	if after == "BREAKDOWN" and not actor.fled and not _pending_flees.has(String(actor.name)):
		_pending_flees.append(String(actor.name))
	_request_battlefield_refresh()


func _commit_pending_flees() -> void:
	var pending := _pending_flees.duplicate()
	_pending_flees.clear()
	var current_left: bool = false
	for id: String in pending:
		var actor := grid.get_node_or_null(NodePath(id)) as TestUnit
		if actor == null or not actor.mental_rules_enabled or actor.stress < TestUnit.Mental.BREAKDOWN or not actor.is_alive() or not player_units.has(actor): continue
		if actor == current_acting_unit:
			_record_turn_end("fled")
			current_left = true
		actor.fled = true
		actor.set_acting(false)
		actor.set_selected(false)
		actor.hide()
		actor.action_memory.reset_all()
		_expire_temporary_objects(id)
		grid.set_occupied(actor.hex_coordinate, false)
		player_units.erase(actor)
		for index: int in range(initiative_queue.size() - 1, -1, -1):
			if initiative_queue[index].unit != actor: continue
			initiative_queue.remove_at(index)
			if index < current_turn_index: current_turn_index -= 1
		if selected_unit == actor or skill_target_unit == actor: _clear_selection()
		member_fled.emit(id, actor.hp, actor.stress)
		_emit_combat_event("FLED", {"unit": _unit_data(actor), "stress": actor.stress})
		_log_event("FLED", actor.display_name + " 因精神崩溃离场")
	if current_left:
		turn_serial += 1
		current_acting_unit = null
		current_enemy_action_snapshot = null
		battle_state = BattleState.TURN_TRANSITION
		_continue_after_flee.call_deferred(turn_serial)


func _continue_after_flee(serial: int) -> void:
	if serial == turn_serial and battle_state == BattleState.TURN_TRANSITION and current_acting_unit == null:
		start_current_unit_turn()


func _on_unit_died(actor: Node2D) -> void:
	if boss_runtime != null: boss_runtime.on_death(actor)
	if not (actor is EnemyUnit and actor.death_reason == "DEBUG_CLEAR"):
		feedback_animator.capture_death(actor)
	_emit_combat_event("DEATH", {"unit": _unit_data(actor), "reason": actor.death_reason if actor is EnemyUnit else "DAMAGE"})
	_expire_temporary_objects(String(actor.name))
	grid.set_occupied(actor.hex_coordinate, false)
	for entry in initiative_queue:
		if entry.unit == actor: entry.completed = true
	if actor is TestUnit:
		player_units.erase(actor)
	else:
		actor.intent = null
		enemy_units.erase(actor)
	if selected_unit == actor:
		_clear_selection()
	elif skill_target_unit == actor:
		cancel_skill_targeting(false)
	_log_event("DEATH", actor.display_name)
	if not _action_in_progress:
		_resolve_battlefield_change()


func _finish_battle(result: BattleState) -> void:
	if battle_state in [BattleState.BATTLE_WON, BattleState.BATTLE_LOST]:
		return
	if not rescue_context.is_empty():
		rescue_context.completed = true
		rescue_context.succeeded = result == BattleState.BATTLE_WON and enemy_units.is_empty()
	if boss_runtime != null: boss_runtime.finish_battle()
	_clear_temporary_objects()
	_record_turn_end("battle_end")
	_close_round(false)
	_emit_combat_event("BATTLE_END", {"result": "胜利" if result == BattleState.BATTLE_WON else "失败", "hand": _hand_ids()})
	battle_state = result
	debug_clear_pending = false
	turn_serial += 1 # 使尚未返回的敌人 Timer 和 deferred 推进失效。
	_refresh_pending = false
	if is_instance_valid(current_acting_unit):
		current_acting_unit.set_acting(false)
	current_acting_unit = null
	current_enemy_action_snapshot = null
	for actor in enemy_units:
		actor.intent = null
	reserved_hexes.clear()
	_clear_selection()
	grid.show_threats([], [])
	_update_ui()
	if run_mode:
		_emit_run_result(result)


func _run_initial_state(member_id: String) -> Dictionary:
	for initial: Dictionary in run_initial_members:
		if initial.get("run_member_id", "") == member_id:
			return initial
	return {}


func _emit_run_result(result: BattleState) -> void:
	if _run_result_emitted:
		return
	_run_result_emitted = true
	var snapshot := _capture_run_snapshot("VICTORY" if result == BattleState.BATTLE_WON else "DEFEAT")
	if not _run_initialized_ready:
		snapshot.result_type = "CONFIGURATION_ERROR"
		snapshot.configuration_error = last_action
	battle_finished.emit(snapshot)


func capture_run_progress() -> Dictionary:
	return _capture_run_snapshot("IN_PROGRESS").export_data() if run_mode else {}


func _capture_run_snapshot(result_type: String) -> BattleResultData:
	var snapshot := BattleResultData.new()
	snapshot.result_type = result_type
	snapshot.debug_assisted = debug_clear_used
	snapshot.debug_clear_used = debug_clear_used
	snapshot.debug_enemies_cleared = debug_enemies_cleared
	if boss_runtime != null: snapshot.mechanic_result = boss_runtime.export_data()
	if not rescue_context.is_empty(): snapshot.rescue_result = rescue_context.duplicate(true)
	snapshot.encounter_id = encounter_data.encounter_id if encounter_data != null else ""
	snapshot.round_count = round_number
	for initial: Dictionary in run_initial_members:
		var member_id := String(initial.get("run_member_id", ""))
		var actor := grid.get_node_or_null(NodePath(member_id)) as TestUnit
		var state: Dictionary = {
			"run_member_id": member_id,
			"template_id": String(initial.get("template_id", "")),
			"current_hp": actor.hp if actor != null else int(initial.get("current_hp", 0)),
			"current_stress": actor.stress if actor != null else int(initial.get("current_stress", 0)),
			"is_alive": actor.hp > 0 if actor != null else int(initial.get("current_hp", 0)) > 0,
			"active_skill_ids": actor.loadout.active_skill_ids.duplicate() if actor != null else initial.get("active_skill_ids", []).duplicate(),
			"trait_id": actor.loadout.trait_id if actor != null else String(initial.get("trait_id", "")),
		}
		if initial.get("mental_rules_enabled", false):
			state["fled"] = actor.fled if actor != null else false
			state["mental_state"] = TestUnit.Mental.state(int(state.current_stress))
		snapshot.party_states.append(state.duplicate(true))
		if state.get("fled", false): snapshot.fled_run_member_ids.append(member_id)
		elif state.is_alive:
			snapshot.surviving_party_states.append(state.duplicate(true))
		else:
			snapshot.dead_run_member_ids.append(member_id)
	if _run_diagnostics != null:
		snapshot.combat_diagnostics_snapshot = _run_diagnostics.export_data().duplicate(true)
	return snapshot


func _describe_intent(actor: EnemyUnit, intent: EnemyIntent) -> String:
	var target_name: String = intent.target_unit.display_name if is_instance_valid(intent.target_unit) else "无"
	if intent.ability != null and intent.preview_effect.has("ecology"):
		return "%s → %s · 格%s · 范围%d格 · %s" % [intent.ability.ability_name,target_name,intent.target_hex,intent.aoe_cells.size(),intent.preview_effect.ecology]
	if intent.ability != null:
		var suffix := " → %s" % intent.target_hex if intent.is_movement() else ""
		if intent.preview_effect.get("damage",0)>0:
			suffix += " / " + ("预计总伤害%d" if not intent.aoe_cells.is_empty() else "%d伤害") % intent.preview_effect.damage
		if intent.preview_effect.get("healing",0)>0: suffix += " / 治疗%d" % intent.preview_effect.healing
		for status: Dictionary in intent.preview_effect.get("statuses", []):
			suffix += " / 附加" + StatusState.DEFINITIONS[status.id][0]
		if not intent.stress_preview.is_empty():
			suffix += " / 压力 %d + %d → %d%s" % [intent.stress_preview.before, intent.stress_preview.amount, intent.stress_preview.after, " · 触发恐慌" if intent.panic_preview else ""]
		if intent.preview_effect.get("forced_move_immune", false):
			suffix += " / 拉拽免疫 / 无法拉动" if int(intent.preview_effect.get("forced_move_type", Effect.Type.PULL)) == Effect.Type.PULL else " / 推开免疫 / 无法推动"
		elif intent.ability.ability_id == "hook":
			suffix += " / 拉%d格→%s%s" % [int(intent.preview_effect.get("forced_move_distance", 2)), intent.forced_move_destination, " · 尖刺%d环境伤害" % intent.hazard_preview if intent.hazard_preview > 0 else ""]
		if not intent.aoe_cells.is_empty(): suffix += " / 半径%d · 命中%d只小狗" % [intent.ability.target_pattern.radius, intent.affected_target_ids.size()]
		if not intent.failure_reason.is_empty(): suffix += " / " + intent.failure_reason
		if intent.type == EnemyIntent.Type.SNIPE: suffix += " / 基础%d伤害" % intent.base_damage
		return "%s → %s%s" % [intent.ability.ability_name,target_name,suffix]
	if intent.type == EnemyIntent.Type.ATTACK:
		return "%s：攻击 %s / %d 点伤害" % [actor.display_name, target_name, intent.damage]
	return "%s：移动至 %s / 目标 %s" % [actor.display_name, intent.target_hex, target_name]


func _display_intent(actor: EnemyUnit) -> EnemyIntent:
	if actor == current_acting_unit and current_enemy_action_snapshot != null:
		return current_enemy_action_snapshot
	return actor.intent


func _update_threats() -> void:
	var moves: Array[Vector2i] = []
	var attacks: Array[Vector2i] = []
	for actor in enemy_units:
		var intent := _display_intent(actor)
		if intent == null:
			continue
		if not intent.aoe_cells.is_empty():
			attacks.append_array(intent.aoe_cells)
			continue
		if intent.ability != null and intent.ability.ability_id == "hook":
			moves.append(intent.forced_move_destination)
		if intent.type in [EnemyIntent.Type.AIM, EnemyIntent.Type.SNIPE] and is_instance_valid(intent.target_unit):
			attacks.append(intent.target_unit.hex_coordinate)
			continue
		if intent.is_movement():
			moves.append(intent.target_hex)
		elif intent.type in [EnemyIntent.Type.ATTACK, EnemyIntent.Type.DEBUFF] and is_instance_valid(intent.target_unit) and intent.target_unit.is_alive():
			for hex: Vector2i in grid.cells:
				if grid.hex_distance(actor.hex_coordinate,hex) > 0 and grid.hex_distance(actor.hex_coordinate,hex) <= (intent.ability.range if intent.ability != null else actor.attack_range) and (not (intent.ability.requires_los if intent.ability != null else actor.attack_requires_los) or grid.has_los(actor.hex_coordinate,hex)) and not grid.blocks_los(hex):
					attacks.append(hex)
	grid.show_threats(moves, attacks)


func _update_attack_preview() -> void:
	if battle_state == BattleState.BATTLE_WON or battle_state == BattleState.BATTLE_LOST:
		preview_label.text = "战斗结束\n按 F8 停止，再按 F6 重新开始。"
		return
	if battle_state == BattleState.ENEMY_UNIT_TURN:
		preview_label.text = "敌人单位回合\n当前敌人执行已锁定的行动，其余敌人仍为预览。"
		return
	if selected_skill != null:
		var skill_hint := "悬停技能按钮查看完整说明 · 右键或 Esc 取消"
		var center: Vector2i = current_acting_unit.hex_coordinate if selected_skill.target_type == SkillData.TargetType.SELF else hovered_hex
		var target: Node2D = skill_target_unit if is_instance_valid(skill_target_unit) else null
		var legal: bool = get_rescue_destinations().has(center) if target != null else get_valid_skill_targets(selected_skill).has(center)
		var preview: Dictionary = preview_skill_action(selected_skill, center, target) if legal else {}
		var details := PackedStringArray()
		var landing_warnings := PackedStringArray()
		var multiple_landings: bool = preview.get("events", []).filter(func(event): return event.has("environment_damage")).size() > 1
		for change: Dictionary in preview.get("events", []):
			if not change.get("success", true): continue
			var unit: Node = grid.get_node_or_null(NodePath(String(change.unit))) if change.has("unit") else null
			var name_text: String = unit.display_name if unit != null else ""
			if change.has("environment_damage"):
				details.append("%s落点 -%d%s" % [name_text, change.environment_damage, "，阵亡" if change.lethal else ""] if multiple_landings else "落点环境伤害 %d%s" % [change.environment_damage, "：单位将阵亡，后续效果不执行" if change.lethal else ""])
				landing_warnings.append("%s：落点环境伤害 %d%s" % [name_text, change.environment_damage, "，单位将阵亡，后续效果不执行" if change.lethal else ""])
			elif change.has("status"):
				details.append("%s：%s" % [name_text, StatusState.DEFINITIONS[change.status][0]])
			elif change.has("destination"):
				details.append("%s%s → %s" % [name_text, "壁垒" if change.has("object") else "", change.destination])
			elif change.has("actual") and change.effect in [Effect.Type.ADD_STRESS, Effect.Type.REMOVE_STRESS]:
				details.append("%s：压力 %d → %d%s" % [name_text, change.stress_before, change.stress_after, "（触发恐慌）" if change.get("panic", false) else ""])
		preview_label.tooltip_text = "\n".join(details + landing_warnings) + "\n" + skill_hint
		if selected_skill.target_pattern != null and selected_skill.target_pattern.kind != Pattern.Kind.SINGLE:
			var targets: Array[Node2D] = []
			if get_valid_skill_targets(selected_skill).has(center): targets = get_skill_pattern_targets(selected_skill, current_acting_unit, center)
			var target_label: String = "敌人" if selected_skill.target_group == SkillData.TargetGroup.ENEMIES else "友军"
			preview_label.text = "技能：%s · %d 行动点 · 右键或 Esc 取消\n命中 %d 个%s · 预计总伤害 %d / 治疗 %d / 减压 %d" % [selected_skill.display_name, selected_skill.ap_cost, targets.size(), target_label, preview.get("damage", 0), preview.get("healing", 0), preview.get("stress_removed", 0)]
			if not details.is_empty(): preview_label.text += "\n" + " · ".join(details)
			return
		if legal:
			if selected_skill.effects.any(func(effect): return effect.effect_type == Effect.Type.DAMAGE): details.append("预计伤害 %d" % preview.get("damage", 0))
			if selected_skill.effects.any(func(effect): return effect.effect_type == Effect.Type.HEAL): details.append("预计治疗 %d" % preview.get("healing", 0))
		preview_label.text = "技能：%s · %d 行动点 · %s\n%s\n完整明细请悬停预览 · 右键或 Esc 取消" % [selected_skill.display_name, selected_skill.ap_cost, "请选择目的地" if is_instance_valid(skill_target_unit) else "请选择目标", " · ".join(details)]
		return
	if selected_card != null and is_instance_valid(selected_unit):
		var data := selected_card.data
		var target_hint: String = ["敌人", "可沿路径到达的空格", "受伤友军（含自身）", "自身"][data.target_type]
		var hover_target: Node2D = (get_player_at(hovered_hex) if data.target_type == CardData.TargetType.FRIENDLY else get_enemy_at(hovered_hex)) if hover_active else null
		var actual_cost: int = data.cost_for(hover_target)
		var damage_text := ""
		if hover_target != null and card_targets.has(hovered_hex):
			for effect: Effect in data.effects:
				if effect.effect_type == Effect.Type.DAMAGE:
					damage_text = " · 预计伤害 %d" % Resolver.effect_preview(selected_unit, hover_target, effect).final
				elif effect.effect_type == Effect.Type.HEAL:
					damage_text = " · 预计治疗 %d" % Resolver.effect_preview(selected_unit, hover_target, effect).final
		preview_label.text = "卡牌：%s   使用者：%s   消耗：%d 行动点\n目标：%s（%d 格内），可选 %d 个\n右键或 Esc：取消" % [data.display_name, selected_unit.display_name, actual_cost, target_hint, data.range, card_targets.size()] + damage_text
		if hover_target != null:
			var reason := target_invalid_reason(selected_unit,hover_target,data.range,data.requires_los)
			if not reason.is_empty(): preview_label.text += "\n不可用：" + reason
		return
	if battle_state not in [BattleState.PLAYER_UNIT_TURN, BattleState.ENEMY_UNIT_TURN]:
		preview_label.text = "正在切换行动单位……"
		return
	var comparison := PackedStringArray(["角色对比 · 点击当前小狗显示范围，悬停敌人查看伤害"])
	if player_units.size() > 2:
		var row := PackedStringArray()
		for index: int in player_units.size():
			var player: TestUnit = player_units[index]
			row.append("%s %s · HP%d AP%d 速%d 移%d 攻%d/%d" % [player.marker, player.display_name, player.max_hp, player.max_ap, player.speed, player.move_range_per_ap, player.attack_damage, player.attack_range])
			if row.size() == 2 or index == player_units.size() - 1:
				comparison.append("    |    ".join(row))
				row.clear()
	else:
		for player in player_units:
			comparison.append("%s：生命上限 %d · 行动点 %d · 速度 %d · 移动 %d 格 · 普攻 %d 伤害 / %d 格" % [player.display_name, player.max_hp, player.max_ap, player.speed, player.move_range_per_ap, player.attack_damage, player.attack_range])
	preview_label.text = "\n".join(comparison)
	if battle_state != BattleState.PLAYER_UNIT_TURN or not hover_active or not is_instance_valid(selected_unit) or not attack_targets.has(hovered_hex):
		return
	var target := get_basic_target_at(hovered_hex)
	if target == null:
		return
	var hp_after: int = maxi(0, target.hp - int(Resolver.damage_preview(selected_unit, target, selected_unit.attack_damage).final))
	preview_label.text = "攻击预览   %s → %s\n伤害：%d   生命：%d → %d   行动点：%d → %d%s" % [
		selected_unit.display_name, target.display_name, Resolver.damage_preview(selected_unit, target, selected_unit.attack_damage).final,
		target.hp, hp_after, selected_unit.ap, selected_unit.ap - selected_unit.attack_ap_cost,
		("\n致命伤害" if hp_after == 0 else "") + (" · 掩体减伤1" if grid.is_cover(target.hex_coordinate) and grid.hex_distance(selected_unit.hex_coordinate,target.hex_coordinate) >= 2 else "")]


func _update_ui() -> void:
	_update_debug_clear_button()
	var actor_name: String = current_acting_unit.display_name if is_instance_valid(current_acting_unit) else "无"
	heading.text = ["战斗准备", "轮次开始", actor_name + " 的回合", actor_name + " 的回合", "回合切换", "战斗胜利", "战斗失败"][battle_state]
	end_turn_button.disabled = not _can_player_act()
	end_turn_button.text = "结束 %s 的回合" % actor_name if _can_player_act() else "结束当前单位回合"
	selected_label.text = "当前行动：" + actor_name
	stats_label.text = "生命：—    速度：—"
	if is_instance_valid(current_acting_unit):
		stats_label.text = "生命：%d / %d    速度：%d" % [current_acting_unit.hp, current_acting_unit.max_hp, current_acting_unit.speed]
		if current_acting_unit is TestUnit:
			stats_label.text = "生命：%d / %d    敏捷：%d" % [current_acting_unit.hp, current_acting_unit.max_hp, current_acting_unit.agility]
			stats_label.text += "\n行动点：%d / %d   移动：%d" % [current_acting_unit.ap, current_acting_unit.max_ap, current_acting_unit.effective_move_range()]
			if current_acting_unit.mental_rules_enabled:
				stats_label.text += "\n" + TestUnit.Mental.description(current_acting_unit.stress)
				stats_label.tooltip_text = "Stress 0–2 稳定；3–4 动摇；5 恐慌；6 崩溃逃跑。安抚降低压力，已有恐慌仍按自身回合结算。"
			for injury: Dictionary in _run_initial_state(String(current_acting_unit.name)).get("injuries", []):
				if injury.recovery_progress < injury.severity: stats_label.text += "\n持续腿伤：移动 -%d" % injury.active_effects.move_penalty
		else:
			stats_label.text += "\n移动：%d" % current_acting_unit.move_range
		stats_label.text += "\n攻击：%d 伤害 / %d 格" % [current_acting_unit.attack_damage, current_acting_unit.attack_range]
		if current_acting_unit is TestUnit and current_acting_unit.is_special_character():
			var dog: Dictionary = current_acting_unit.get_meta("persistent_dog_snapshot", {})
			var known: Dictionary = preload("res://meta/persistent_dog_record.gd").visible_stats(dog) if not dog.is_empty() else {}
			stats_label.text += "\n法术强度：%s · 沉着：%s" % [known.get("spell_power", current_acting_unit.spell_power), known.get("composure", current_acting_unit.composure)]
			selected_label.text = "当前行动：【特殊 · 固定配置】" + actor_name
	status_label.text = "状态：" + (current_acting_unit.statuses.summary() if is_instance_valid(current_acting_unit) else "无")
	status_label.tooltip_text = current_acting_unit.statuses.description() if is_instance_valid(current_acting_unit) else ""
	var skill_availability := {}
	if _can_player_act() and current_acting_unit.character_data != null:
		for skill: SkillData in current_acting_unit.get_active_skills():
			skill_availability[skill.id] = skill_unavailable_reason(skill)
	skill_ui.refresh(current_acting_unit, _can_player_act(), skill_availability, selected_skill)
	var team_lines := PackedStringArray()
	var has_special: bool = player_units.any(func(player): return player.is_special_character())
	for player in player_units:
		if player_units.size() > 2:
			team_lines.append("%s %s · HP%d/%d · 压力%d · %s" % ["▶" if player == current_acting_unit else player.marker, player.display_name, player.hp, player.max_hp, player.stress, player.statuses.summary()])
			continue
		if has_special:
			team_lines.append("%s · 生命%d/%d · AP%d · 压力%d" % [player.display_name, player.hp, player.max_hp, player.ap, player.stress])
			continue
		team_lines.append("%s   生命 %d/%d   行动点 %d/%d\n  压力 %d/%d%s" % [player.display_name, player.hp, player.max_hp, player.ap, player.max_ap, player.stress, player.max_stress, " · 恐慌" if player.statuses.has("panicked") else ""])
	_update_special_ui()
	team_label.text = "\n".join(team_lines) if not team_lines.is_empty() else "所有小狗均已阵亡"
	var order := PackedStringArray()
	for entry in initiative_queue:
		if not is_instance_valid(entry.unit):
			order.append("已移除单位（跳过）")
			continue
		var status := ""
		if not entry.unit.is_alive():
			status = "（阵亡）"
		elif entry.unit == current_acting_unit:
			status = "（当前）"
		elif entry.completed:
			status = "（完）"
		order.append(entry.unit.display_name + status)
	# 只使用名称与状态，不把内部骰点或分数传入 UI。
	order_label.text = "第 %d 轮 · 当前：%s\n%s" % [round_number, actor_name, " → ".join(order)]
	var intent_lines := PackedStringArray()
	for enemy in get_enemy_planning_order():
		var intent := _display_intent(enemy)
		if intent == null:
			continue
		var status := "（已行动）" if has_acted(enemy) else "（待行动）"
		if enemy == current_acting_unit:
			status = "（已锁定）"
		intent_lines.append("%s · %s%s %d/%d" % [enemy.display_name,enemy.role_name(),status,enemy.hp,enemy.max_hp] if enemy.is_archetype() else "%s%s  生命 %d/%d" % [enemy.display_name,status,enemy.hp,enemy.max_hp])
		if intent.ability != null:
			intent_lines.append("  " + _describe_intent(enemy,intent))
			intent_lines.append("  原因：" + intent.target_reason)
			continue
		var target_name: String = intent.target_unit.display_name if is_instance_valid(intent.target_unit) else "无"
		if is_instance_valid(intent.target_unit) and not intent.target_unit.is_alive():
			target_name += "（阵亡）"
		intent_lines.append("  攻击 %s / %d 伤害" % [target_name, intent.damage] if intent.type == EnemyIntent.Type.ATTACK else "  移动至 (%d, %d) / 追踪 %s" % [intent.target_hex.x, intent.target_hex.y, target_name])
		if intent.type == EnemyIntent.Type.MOVE and grid.is_hazard(intent.target_hex):
			intent_lines[-1] = "  移动至 (%d, %d) · 尖刺 -2" % [intent.target_hex.x, intent.target_hex.y]
		intent_lines.append("  原因：" + intent.target_reason)
	intent_label.add_theme_font_size_override("font_size",13 if enemy_units.size()>3 else 14)
	intent_label.text = "敌人下次行动（已行动者为预测）\n" + "\n".join(intent_lines)
	if boss_runtime != null: intent_label.text = boss_runtime.label_text() + "\n\n" + intent_label.text
	action_label.text = last_action
	if target_debug_panel != null and target_debug_panel.visible: target_debug_panel.refresh()
	_refresh_hand_ui()
	_update_attack_preview()
	if hover_active and battle_state in [BattleState.PLAYER_UNIT_TURN, BattleState.ENEMY_UNIT_TURN]: _update_inspection()


func _can_use_card(card: CardInstance) -> bool:
	if not _can_player_act() or card == null or not deck.hand.has(card):
		return false
	var data := card.data
	if not data.allowed_character_id.is_empty() and data.allowed_character_id != current_acting_unit.character_id:
		return false
	if data.target_type == CardData.TargetType.EMPTY_HEX and current_acting_unit.statuses.has("rooted"):
		return false
	return current_acting_unit.ap >= data.ap_cost or not get_valid_card_targets(data, current_acting_unit).is_empty()


func select_card(card: CardInstance) -> void:
	if presentation_busy(): return
	if battle_state != BattleState.PLAYER_UNIT_TURN or card == null or not deck.hand.has(card):
		return
	if not _can_player_act():
		last_action = "当前没有可控制的小狗。"
		_update_ui()
		return
	if not _can_use_card(card):
		if not card.data.allowed_character_id.is_empty() and card.data.allowed_character_id != current_acting_unit.character_id:
			last_action = "「%s」仅小狗 %s 可用。" % [card.data.display_name, card.data.allowed_character_id.trim_prefix("DOG_")]
		elif card.data.target_type == CardData.TargetType.EMPTY_HEX and current_acting_unit.statuses.has("rooted"):
			last_action = "定身期间无法使用移动牌。"
		else:
			last_action = "行动点不足，无法使用「%s」。" % card.data.display_name
		_update_ui()
		return
	cancel_skill_targeting(false)
	selected_unit = current_acting_unit as TestUnit
	selected_card = card
	_refresh_action_ranges()
	last_action = "请为「%s」选择目标。" % card.data.display_name if not card_targets.is_empty() else "没有合法目标，右键或 Esc 取消。"
	_update_ui()


func cancel_card_targeting(refresh: bool = true) -> void:
	if refresh and selected_card != null:
		last_action = "已取消卡牌选择。"
	selected_card = null
	card_targets.clear()
	grid.show_card_targets([])
	if refresh:
		_refresh_action_ranges()
		_update_ui()


func get_valid_card_targets(data: CardData, actor: TestUnit) -> Array[Vector2i]:
	var targets: Array[Vector2i] = []
	if not _can_player_act() or actor != current_acting_unit or not actor.is_alive():
		return targets
	if not data.allowed_character_id.is_empty() and data.allowed_character_id != actor.character_id:
		return targets
	if data.target_type == CardData.TargetType.EMPTY_HEX:
		if actor.ap >= data.ap_cost and not actor.statuses.has("rooted"):
			targets = grid.get_movement_range(actor.hex_coordinate, data.range)
		return targets
	var candidates: Array = enemy_units if data.target_type == CardData.TargetType.ENEMY else player_units
	for target: Node2D in candidates:
		if data.target_type == CardData.TargetType.SELF and target != actor:
			continue
		if target.is_alive() and grid.hex_distance(actor.hex_coordinate, target.hex_coordinate) <= data.range and (data.target_type != CardData.TargetType.ENEMY or not data.requires_los or grid.has_los(actor.hex_coordinate,target.hex_coordinate)) and actor.ap >= data.cost_for(target) and _effects_allow_target(data.effects, actor, target, data.require_push_destination):
			targets.append(target.hex_coordinate)
	return targets


func _effects_allow_target(action_effects: Array, actor: Node2D, target: Node2D, require_push: bool = false) -> bool:
	for effect: Effect in action_effects:
		if effect.effect_type == Effect.Type.REMOVE_STRESS and (not target.has_method("remove_stress") or target.stress <= 0):
			return false
		if effect.effect_type == Effect.Type.HEAL and target.hp >= target.max_hp:
			return false
		if effect.effect_type == Effect.Type.APPLY_STATUS and effect.status_id == "guard" and target.statuses.has("guard"):
			return false
		if effect.effect_type == Effect.Type.PUSH and require_push and not effects.forced_move_plan(actor, target, effect.distance).valid:
			return false
		if effect.effect_type == Effect.Type.PULL and not effects.forced_move_plan(actor, target, effect.distance, true).valid:
			return false
		if effect.effect_type == Effect.Type.MOVE_TARGET and (target.statuses.has("rooted") or grid.get_movement_range(target.hex_coordinate, effect.distance).is_empty()):
			return false
	return true


func _can_push(actor: TestUnit, enemy: EnemyUnit, distance: int) -> bool:
	return grid.hex_distance(actor.hex_coordinate, enemy.hex_coordinate) == 1 and effects.can_force(actor, enemy, distance)


func play_selected_card(coordinate: Vector2i) -> bool:
	if presentation_busy(): return false
	if not _can_use_card(selected_card):
		_record_rooted_card_attempt()
		cancel_card_targeting()
		return false
	var card := selected_card
	var actor := current_acting_unit as TestUnit
	if not get_valid_card_targets(card.data, actor).has(coordinate):
		last_action = "目标无效，未消耗行动点或卡牌。"
		_refresh_action_ranges()
		_update_ui()
		return false
	var target: Node2D = actor if card.data.target_type == CardData.TargetType.EMPTY_HEX else get_enemy_at(coordinate)
	if target == null:
		target = get_player_at(coordinate)
	var actual_cost: int = card.data.cost_for(target)
	_action_in_progress = true
	actor.ap -= actual_cost
	var resolved := effects.resolve(actor, target, card.data.effects, coordinate, "CARD")
	deck.discard_card(card, "PLAY")
	if actor.is_alive(): actor.action_memory.record_card()
	_emit_combat_event("CARD", {"unit": _unit_data(actor), "card": card.data.id, "card_name": card.data.display_name, "target_hex": coordinate, "ap": actual_cost, "damage": resolved.damage, "healing": resolved.healing, "movement": resolved.movement, "free_cost": actual_cost == 0 and card.data.ap_cost > 0})
	last_action = "%s 使用「%s」，目标 %s，消耗 %d 行动点。" % [actor.display_name, card.data.display_name, coordinate, actual_cost]
	cancel_card_targeting(false)
	_action_in_progress = false
	_resolve_battlefield_change()
	return true


func _log_event(category: String, message: String) -> void:
	if debug_events:
		print("[%s] %s" % [category, message])


func _update_inspection() -> void:
	if not hover_active or selected_card != null or selected_skill != null:
		return
	if not grid.cells[hovered_hex].mechanism_hint.is_empty():
		preview_label.text = grid.cells[hovered_hex].mechanism_hint
		return
	var object := grid.get_object_at(hovered_hex)
	if object != null:
		var blockers := PackedStringArray()
		if object.blocks_movement: blockers.append("阻挡移动")
		if object.blocks_los: blockers.append("阻挡视线")
		preview_label.text = "%s：生命 %d/%d · %s · 普通攻击可破坏" % [object.display_name, object.hp, object.max_hp, " / ".join(blockers)]
		if object.get("owner_stable_id") != null: preview_label.text += "\n拥有者下次自身回合开始时到期；死亡或战斗结束也会清除。"
		return
	if grid.is_hazard(hovered_hex):
		preview_label.text = "尖刺：移动落点受到 2 点环境伤害；不消耗防护，不受虚弱或易伤影响。"
		return
	if grid.is_cover(hovered_hex) and not grid.is_occupied(hovered_hex):
		preview_label.text = "掩体：可以通行；来自至少 2 格外的直接伤害 -1。相邻攻击和环境伤害不受影响。"
		return
	var inspected: Node2D = get_player_at(hovered_hex)
	if inspected == null:
		inspected = get_enemy_at(hovered_hex)
	if inspected == null or attack_targets.has(hovered_hex):
		return
	var reason := target_invalid_reason(current_acting_unit,inspected,current_acting_unit.attack_range,current_acting_unit.attack_requires_los) if _can_player_act() and inspected is EnemyUnit else ""
	var movement: int = inspected.move_range_per_ap if inspected is TestUnit else inspected.move_range
	preview_label.text = "查看：%s  生命 %d/%d  速度 %d\n移动 %d 格 · 攻击 %d 伤害 / %d 格" % [inspected.display_name, inspected.hp, inspected.max_hp, inspected.speed, movement, inspected.attack_damage, inspected.attack_range]
	if inspected is TestUnit:
		preview_label.text += " · 行动点 %d/%d · 压力 %d/%d" % [inspected.ap, inspected.max_ap, inspected.stress, inspected.max_stress]
	preview_label.text += "\n状态：" + inspected.statuses.summary() + (" · 不可攻击：" + reason if not reason.is_empty() else (" · 掩体：远程伤害 -1" if grid.is_cover(inspected.hex_coordinate) else ""))
	preview_label.tooltip_text = inspected.statuses.description()
	if inspected is TestUnit and inspected.character_data != null:
		for skill: SkillData in inspected.get_active_skills():
			preview_label.tooltip_text += "\n%s：%s" % [skill.display_name, skill.description]


func _unit_data(actor: Node2D) -> Dictionary:
	return {"id": String(actor.name), "name": actor.display_name, "team": "player" if actor is TestUnit else "enemy", "enemy_type": actor.enemy_data.enemy_id if actor is EnemyUnit and actor.enemy_data != null else "", "special_id": actor.character_id if actor is TestUnit and actor.is_special_character() else ""}


func _intent_data(intent: EnemyIntent) -> Dictionary:
	if intent == null:
		return {}
	return {"stress_preview": intent.stress_preview.duplicate(true), "panic_preview": intent.panic_preview, "forced_move_destination": intent.forced_move_destination, "hazard_preview": intent.hazard_preview, "aoe_cells": intent.aoe_cells.duplicate(), "aim_target_id": intent.aim_target_id, "aim_state": intent.aim_state, "failure_reason": intent.failure_reason, "target_reason": intent.target_reason, "ability_name": intent.ability.ability_name if intent.ability != null else "", "ability": intent.ability.ability_id if intent.ability != null else "", "preview_effect": intent.preview_effect.duplicate(true), "type": int(intent.type), "target": String(intent.target_unit.name) if is_instance_valid(intent.target_unit) else "", "hex": intent.target_hex if intent.is_movement() else Vector2i.ZERO, "damage": intent.damage if intent.type == EnemyIntent.Type.ATTACK else 0}


func _emit_combat_event(kind: String, data: Dictionary = {}) -> void:
	if kind in ["HAZARD", "CRATE_DESTROYED"]:
		_terrain_change_pending = true
	if kind == "ENEMY_ABILITY_ATTEMPT" and data.get("outcome", "") in ["hit", "aimed"]:
		_intent_change_cause = data.get("ability", "")
	if (kind == "ENEMY_ABILITY_ATTEMPT" and data.get("ability", "") == "aim" and data.get("outcome", "") == "aimed") or (kind == "EFFECT" and data.get("status", "") == "rooted" and data.get("change", "") == "applied"):
		var target_id: String = data.get("target", "")
		var target: TestUnit
		for player in player_units:
			if String(player.name) == target_id: target = player
		data["rooted_target_aimed"] = is_instance_valid(target) and target.statuses.has("rooted") and enemy_units.any(func(enemy): return enemy.aim_active and enemy.aim_target_stable_id == target_id)
	if kind == "EFFECT" and data.get("effect", -1) == Effect.Type.ADD_STRESS:
		_intent_change_cause = "mental"
	if kind == "EFFECT" and enemy_actions != null: enemy_actions.ecology.on_effect(data)
	if not combat_event.has_connections():
		return
	var event := data.duplicate(true)
	event["battlefield"] = grid.battlefield_data.battlefield_id if grid.battlefield_data != null else "compact_test_arena"
	event["kind"] = kind
	event["round"] = round_number
	event["turn"] = turn_serial
	combat_event.emit(event)


func _hand_ids() -> Array[String]:
	var ids: Array[String] = []
	for card in deck.hand:
		ids.append(card.data.id)
	return ids


func _record_turn_end(reason: String) -> void:
	if turn_serial == _recorded_turn_end or not is_instance_valid(current_acting_unit):
		return
	_recorded_turn_end = turn_serial
	_emit_combat_event("TURN_END", {"unit": _unit_data(current_acting_unit), "ap": current_acting_unit.ap if current_acting_unit is TestUnit else 0, "reason": reason})


func _close_round(completed: bool) -> void:
	if round_number <= _closed_round:
		return
	_closed_round = round_number
	_emit_combat_event("ROUND_END", {"completed": completed, "hand": _hand_ids()})


func shutdown() -> void:
	turn_serial += 1
	if boss_runtime != null: boss_runtime.shutdown(); boss_runtime = null
	battle_state = BattleState.BATTLE_SETUP
	if is_instance_valid(presentation): presentation.cancel_all()
	if is_instance_valid(card_animator): card_animator.shutdown()
	if is_instance_valid(feedback_animator): feedback_animator.shutdown()
	if is_instance_valid(unit_animator): unit_animator.shutdown()
	if is_instance_valid(skill_ui): skill_ui.stop_presentation()
	# 外部场景卸载时先撤销输入和挂起的回调，再销毁整个战斗实例。
	_clear_temporary_objects()
	set_process_input(false)
	set_process_unhandled_input(false)
	_refresh_pending = false
	debug_clear_pending = false
	_update_debug_clear_button()
	current_acting_unit = null
	current_enemy_action_snapshot = null
	selected_skill = null
	skill_target_unit = null
	selected_card = null
	effects.battle = null
	enemy_actions.battle = null
	if _run_diagnostics != null:
		if combat_event.is_connected(_run_diagnostics.record):
			combat_event.disconnect(_run_diagnostics.record)
		_run_diagnostics = null


func _expire_temporary_objects(owner_id: String) -> void:
	for hex: Vector2i in grid.expire_owner_objects(owner_id):
		_emit_combat_event("SYNERGY", {"metric": "temporary_barrier_expired", "hex": hex})


func _clear_temporary_objects() -> void:
	if not is_instance_valid(grid): return
	for hex: Vector2i in grid.clear_temporary_objects():
		_emit_combat_event("SYNERGY", {"metric": "temporary_barrier_expired", "hex": hex})


func actor_movement_blocked(actor: Node2D, coordinate: Vector2i) -> bool:
	if actor.statuses.has("rooted") and grid.cells.has(coordinate) and not grid.is_blocked(coordinate):
		_emit_combat_event("ROOTED_BLOCK", {"unit": _unit_data(actor), "action": "MOVE"})
		last_action = "定身中，不能移动。"
		_update_ui()
		return true
	return false


func _record_rooted_card_attempt() -> void:
	if selected_card != null and _can_player_act() and selected_card.data.target_type == CardData.TargetType.EMPTY_HEX and current_acting_unit.statuses.has("rooted"):
		_emit_combat_event("ROOTED_BLOCK", {"unit": _unit_data(current_acting_unit), "action": selected_card.data.id})


func _refresh_hand_ui() -> void:
	var presentation := {}
	for card: CardInstance in deck.hand:
		var data := card.data
		var reason := "选择目标"
		var enabled := _can_use_card(card)
		if not _can_player_act():
			reason = "等待小狗回合"
		elif not data.allowed_character_id.is_empty() and data.allowed_character_id != current_acting_unit.character_id:
			reason = "仅小狗 %s 可用" % data.allowed_character_id.trim_prefix("DOG_")
		elif data.target_type == CardData.TargetType.EMPTY_HEX and current_acting_unit.statuses.has("rooted"):
			reason = "定身：不能移动"
		elif not enabled:
			reason = "行动点不足"
		var cost := str(data.ap_cost)
		if not data.free_target_status.is_empty():
			cost = "%d / 0" % data.ap_cost
			if selected_card == card and hover_active and get_valid_card_targets(data, current_acting_unit).has(hovered_hex):
				cost = str(data.cost_for(get_enemy_at(hovered_hex)))
		presentation[card.instance_id] = {"enabled": enabled, "status": reason, "cost": cost}
	hand_ui.refresh(deck, _can_player_act(), current_acting_unit, selected_card, presentation)


func skill_unavailable_reason(skill: SkillData) -> String:
	if not _can_player_act():
		return "等待小狗回合"
	if skill == null or current_acting_unit.character_data == null or not get_actor_skills(current_acting_unit).has(skill):
		return "当前单位未装备此技能"
	if int(current_acting_unit.skill_cooldowns.get(skill.id, 0)) > 0:
		return "技能冷却中"
	if current_acting_unit.ap < skill.ap_cost:
		return "行动点不足"
	if skill.require_effective_target and get_valid_skill_targets(skill, false).is_empty():
		return "没有合法目标"
	return ""


func get_valid_skill_targets(skill: SkillData, check_availability: bool = true) -> Array[Vector2i]:
	var targets: Array[Vector2i] = []
	if skill == null or not _can_player_act() or (check_availability and not skill_unavailable_reason(skill).is_empty()):
		return targets
	var actor := current_acting_unit as TestUnit
	if skill.target_type == SkillData.TargetType.EMPTY_HEX:
		var moving: bool = skill.effects.any(func(effect): return effect.effect_type == Effect.Type.MOVE_SELF)
		if moving:
			if not actor.statuses.has("rooted"): targets = grid.get_movement_range(actor.hex_coordinate, skill.range + Traits.movement_bonus(actor, "SKILL"))
		else:
			for hex: Vector2i in grid.cells:
				if not grid.is_blocked(hex) and grid.get_object_at(hex) == null and not grid.is_hazard(hex) and grid.hex_distance(actor.hex_coordinate, hex) <= skill.range and (not skill.requires_los or grid.has_los(actor.hex_coordinate, hex)): targets.append(hex)
		return targets
	if skill.target_type == SkillData.TargetType.SELF:
		if skill.target_pattern != null:
			var affected := get_skill_pattern_targets(skill, actor, actor.hex_coordinate)
			if skill.require_effective_target and affected.is_empty(): return targets
			if skill.require_actual_forced_move and not affected.any(func(target): return _has_actual_forced_move(skill, actor, target)): return targets
		return [actor.hex_coordinate]
	if skill.target_type == SkillData.TargetType.DIRECTION:
		for neighbor in grid.get_hex_neighbors(actor.hex_coordinate):
			if grid.cells.has(neighbor) and not skill.target_pattern.get_cells(grid,actor.hex_coordinate,neighbor).is_empty(): targets.append(neighbor)
		return targets
	var candidates: Array = enemy_units if skill.target_type in [SkillData.TargetType.ENEMY, SkillData.TargetType.ENEMY_APPROACH] else player_units
	for target: Node2D in candidates:
		if not target.is_alive() or (target == actor and not skill.allow_self): continue
		if grid.hex_distance(actor.hex_coordinate, target.hex_coordinate) > skill.range: continue
		if skill.target_type != SkillData.TargetType.FRIENDLY_MOVE and skill.requires_los and not grid.has_los(actor.hex_coordinate,target.hex_coordinate): continue
		if not _skill_effects_allow_target(skill, actor, target): continue
		if is_approach_skill(skill) and get_approach_destinations(skill, target).is_empty(): continue
		targets.append(target.hex_coordinate)
	return targets


func is_approach_skill(skill: SkillData) -> bool:
	return skill != null and skill.target_type in [SkillData.TargetType.ENEMY_APPROACH, SkillData.TargetType.FRIENDLY_APPROACH]


func is_two_stage_skill(skill: SkillData) -> bool:
	return skill != null and (skill.target_type == SkillData.TargetType.FRIENDLY_MOVE or is_approach_skill(skill))


func _skill_effects_allow_target(skill: SkillData, actor: TestUnit, target: Node2D) -> bool:
	if not skill.reject_existing_status.is_empty() and target.statuses.has(skill.reject_existing_status): return false
	if skill.require_enemy_special_ability and (not target is EnemyUnit or target.enemy_data == null or not target.enemy_data.abilities.any(func(ability): return ability.ability_kind == 0)): return false
	if skill.effects.any(func(effect): return effect.effect_type == Effect.Type.SWAP) and (actor == target or actor.statuses.has("rooted") or target.statuses.has("rooted")): return false
	if skill.require_actual_forced_move and not skill.effects.any(func(effect): return effect.effect_type in [Effect.Type.PUSH, Effect.Type.PULL] and effects.forced_move_plan(actor, target, effect.distance, effect.effect_type == Effect.Type.PULL).valid): return false
	if skill.effects.any(func(effect): return effect.effect_type == Effect.Type.MOVE_SELF) and actor.statuses.has("rooted"): return false
	if not skill.require_all_effects:
		return skill.effects.any(func(effect): return _effects_allow_target([effect], actor, target))
	return _effects_allow_target(skill.effects, actor, target)


func _has_actual_forced_move(skill: SkillData, actor: Node2D, target: Node2D) -> bool:
	return skill.effects.any(func(effect): return effect.effect_type in [Effect.Type.PUSH, Effect.Type.PULL] and effects.can_force(actor, target, effect.distance, effect.effect_type == Effect.Type.PULL))


func get_skill_pattern_targets(skill: SkillData, actor: TestUnit, center: Vector2i) -> Array[Node2D]:
	var targets: Array[Node2D] = []
	if skill.target_pattern == null: return targets
	if skill.target_pattern.kind == Pattern.Kind.CHAIN:
		var primary: Node2D = get_enemy_at(center) if skill.target_group == SkillData.TargetGroup.ENEMIES else get_player_at(center)
		if primary == null or not _skill_effects_allow_target(skill, actor, primary): return targets
		targets.append(primary)
		var secondary: Array[Node2D] = []
		var pool: Array = enemy_units if skill.target_group == SkillData.TargetGroup.ENEMIES else player_units
		for candidate: Node2D in pool:
			if grid.has_meta("prototype_layered") and grid.layer_of(center)!=grid.layer_of(candidate.hex_coordinate):continue
			if candidate != primary and candidate.is_alive() and (candidate != actor or skill.allow_self) and grid.hex_distance(center, candidate.hex_coordinate) <= skill.target_pattern.secondary_radius: secondary.append(candidate)
		secondary.sort_custom(func(a: Node2D, b: Node2D) -> bool:
			var a_ratio: float = float(a.hp) / a.max_hp
			var b_ratio: float = float(b.hp) / b.max_hp
			if a_ratio != b_ratio: return a_ratio < b_ratio
			if a.hp != b.hp: return a.hp < b.hp
			return String(a.name) < String(b.name))
		for index in mini(secondary.size(), skill.target_pattern.max_secondary_targets): targets.append(secondary[index])
		return targets
	var cells: Array[Vector2i] = skill.target_pattern.get_cells(grid, actor.hex_coordinate, center)
	var candidates: Array = player_units if skill.target_group == SkillData.TargetGroup.FRIENDLIES else enemy_units
	for target: Node2D in candidates:
		if target.is_alive() and cells.has(target.hex_coordinate) and (target != actor or skill.allow_self) and _skill_effects_allow_target(skill, actor, target): targets.append(target)
	if skill.require_actual_forced_move: targets.sort_custom(func(a: Node2D, b: Node2D) -> bool: return String(a.name) < String(b.name))
	return targets


func get_skill_target_effects(skill: SkillData, target_index: int) -> Array:
	if skill.target_pattern != null and skill.target_pattern.kind == Pattern.Kind.CHAIN and target_index > 0:
		return skill.target_pattern.secondary_effects
	return skill.effects


func preview_skill_action(skill: SkillData, coordinate: Vector2i, target: Node2D = null) -> Dictionary:
	var actor := current_acting_unit as TestUnit
	if actor == null or skill == null: return {}
	var targets: Array[Node2D] = []
	if skill.target_pattern != null and skill.target_pattern.kind != Pattern.Kind.SINGLE:
		if get_valid_skill_targets(skill).has(coordinate): targets = get_skill_pattern_targets(skill, actor, coordinate)
	else:
		if target == null:
			target = actor if skill.target_type in [SkillData.TargetType.SELF, SkillData.TargetType.EMPTY_HEX] else (get_enemy_at(coordinate) if skill.target_type in [SkillData.TargetType.ENEMY, SkillData.TargetType.ENEMY_APPROACH] else get_player_at(coordinate))
		if target != null: targets.append(target)
	var effect_arrays: Array = []
	for index in targets.size(): effect_arrays.append(get_skill_target_effects(skill, index))
	var action := Resolver.action_context(actor, "SKILL", skill)
	action["require_movement_success"] = is_approach_skill(skill)
	return effects.preview_action(actor, targets, effect_arrays, coordinate, action)


func get_approach_destinations(skill: SkillData, target: Node2D) -> Array[Vector2i]:
	var targets: Array[Vector2i] = []
	var actor := current_acting_unit as TestUnit
	if actor == null or actor.statuses.has("rooted") or not is_instance_valid(target) or not target.is_alive(): return targets
	var steps := 0
	for effect: Effect in skill.effects:
		if effect.effect_type == Effect.Type.MOVE_SELF: steps = effect.distance
	steps += Traits.movement_bonus(actor, "SKILL")
	for hex: Vector2i in grid.get_movement_range(actor.hex_coordinate, steps):
		if grid.hex_distance(hex, target.hex_coordinate) == 1: targets.append(hex)
	return targets


func get_rescue_destinations() -> Array[Vector2i]:
	var targets: Array[Vector2i] = []
	if selected_skill == null or not is_instance_valid(skill_target_unit) or not skill_target_unit.is_alive():
		return targets
	if not get_valid_skill_targets(selected_skill).has(skill_target_unit.hex_coordinate):
		return targets
	if is_approach_skill(selected_skill): return get_approach_destinations(selected_skill, skill_target_unit)
	return grid.get_movement_range(skill_target_unit.hex_coordinate, 1)


func select_skill(skill: SkillData) -> void:
	if presentation_busy(): return
	if not skill_unavailable_reason(skill).is_empty():
		return
	cancel_card_targeting(false)
	cancel_skill_targeting(false)
	selected_skill = skill
	selected_unit = current_acting_unit as TestUnit
	_refresh_action_ranges()
	last_action = "选择「%s」的目标，右键或 Esc 取消。" % skill.display_name
	_update_ui()


func cancel_skill_targeting(refresh: bool = true) -> void:
	selected_skill = null
	skill_target_unit = null
	skill_targets.clear()
	grid.show_skill_targets([])
	_update_pattern_preview()
	if refresh:
		_refresh_action_ranges()
		_update_ui()


func play_selected_skill(coordinate: Vector2i) -> bool:
	if presentation_busy(): return false
	if not skill_unavailable_reason(selected_skill).is_empty():
		cancel_skill_targeting()
		return false
	var skill := selected_skill
	var actor := current_acting_unit as TestUnit
	if skill.target_pattern != null and skill.target_pattern.kind != Pattern.Kind.SINGLE:
		return _play_pattern_skill(skill,actor,coordinate)
	var target: Node2D
	if is_two_stage_skill(skill) and is_instance_valid(skill_target_unit):
		if not get_rescue_destinations().has(coordinate):
			last_action = "目的地无效，未消耗行动点或冷却。"
			_update_ui()
			return false
		target = skill_target_unit
	else:
		if not get_valid_skill_targets(skill).has(coordinate):
			return false
		target = actor if skill.target_type == SkillData.TargetType.EMPTY_HEX else (get_enemy_at(coordinate) if skill.target_type in [SkillData.TargetType.ENEMY, SkillData.TargetType.ENEMY_APPROACH] else get_player_at(coordinate))
		if is_two_stage_skill(skill):
			skill_target_unit = target
			_refresh_action_ranges()
			_update_ui()
			return false # 第一阶段不结算、不付费。
	var previous_intents := {}
	for enemy in enemy_units:
		previous_intents[String(enemy.name)] = _intent_data(enemy.intent)
	_action_in_progress = true
	actor.ap -= skill.ap_cost
	var action := Resolver.action_context(actor, "SKILL", skill)
	action["require_movement_success"] = is_approach_skill(skill)
	var resolved := effects.resolve(actor, target, skill.effects, coordinate, "SKILL", action)
	effects.finish_action(actor, action)
	if actor.is_alive():
		actor.skill_cooldowns[skill.id] = skill.cooldown
	_emit_combat_event("SKILL", {"unit": _unit_data(actor), "skill": skill.id, "skill_name": skill.display_name, "ap": skill.ap_cost, "damage": resolved.damage, "healing": resolved.healing, "movement": resolved.movement})
	last_action = "%s 使用「%s」，消耗 %d 行动点。" % [actor.display_name, skill.display_name, skill.ap_cost]
	cancel_skill_targeting(false)
	_action_in_progress = false
	_resolve_battlefield_change()
	if is_two_stage_skill(skill):
		var changes := 0
		for enemy in enemy_units:
			if previous_intents.get(String(enemy.name), {}) != _intent_data(enemy.intent):
				changes += 1
		_emit_combat_event("RESCUE_INTENT", {"unit": _unit_data(actor), "changes": changes})
	return true


func target_invalid_reason(actor: Node2D, target: Node2D, attack_range: int, requires_los: bool) -> String:
	if not is_instance_valid(actor) or not is_instance_valid(target) or not target.is_alive(): return "目标不存在或已死亡"
	if grid.hex_distance(actor.hex_coordinate,target.hex_coordinate) > attack_range: return "超出攻击范围"
	if requires_los:
		var result: Dictionary = grid.los_result(actor.hex_coordinate,target.hex_coordinate)
		if not result.clear: return result.reason
	return ""

func get_actor_skills(actor: Node2D) -> Array:
	if not is_instance_valid(actor) or not actor is TestUnit or actor.character_data == null: return []
	var result: Array = actor.get_active_skills()
	for skill: SkillData in debug_skills:
		if skill.allowed_character_id == actor.character_id: result.append(skill)
	return result

func _update_pattern_preview() -> void:
	pattern_cells.clear()
	if selected_skill != null and selected_skill.target_pattern != null and _can_player_act():
		var anchor: Vector2i = current_acting_unit.hex_coordinate if selected_skill.target_type == SkillData.TargetType.SELF else hovered_hex
		if get_valid_skill_targets(selected_skill).has(anchor): pattern_cells = selected_skill.target_pattern.get_cells(grid,current_acting_unit.hex_coordinate,anchor)
	for cell: Node2D in grid.cells.values():
		cell.pattern_preview = pattern_cells.has(cell.coordinate)
		cell.queue_redraw()

func _play_pattern_skill(skill: SkillData, actor: TestUnit, center: Vector2i) -> bool:
	if not get_valid_skill_targets(skill).has(center): return false
	var targets := get_skill_pattern_targets(skill, actor, center)
	_action_in_progress = true
	actor.ap -= skill.ap_cost
	var damage: int = 0
	var healing: int = 0
	var stress_removed: int = 0
	var action := Resolver.action_context(actor, "SKILL", skill)
	for index in targets.size():
		var target: Node2D = targets[index]
		if target.is_alive():
			var resolved := effects.resolve(actor,target,get_skill_target_effects(skill, index),center,"SKILL",action)
			damage += int(resolved.damage)
			healing += int(resolved.healing)
			stress_removed += int(resolved.stress_removed)
	effects.finish_action(actor, action)
	if actor.is_alive(): actor.skill_cooldowns[skill.id] = skill.cooldown
	_emit_combat_event("SKILL", {"unit": _unit_data(actor), "skill": skill.id, "skill_name": skill.display_name, "ap": skill.ap_cost, "damage": damage, "healing": healing, "stress_removed": stress_removed, "movement": {}, "target_count": targets.size(), "pattern": int(skill.target_pattern.kind)})
	var target_label: String = "敌人" if skill.target_group == SkillData.TargetGroup.ENEMIES else "友军"
	last_action = "%s：影响 %d 个%s，实际伤害 %d / 治疗 %d。" % [skill.display_name, targets.size(), target_label, damage, healing]
	cancel_skill_targeting(false)
	_action_in_progress = false
	_resolve_battlefield_change()
	return true


func _build_special_status() -> void:
	if not player_units.any(func(player): return player.is_special_character()): return
	special_status_label = Label.new()
	special_status_label.name = "SpecialRules"
	special_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	special_status_label.add_theme_font_size_override("font_size", 12)
	var info: VBoxContainer = team_label.get_parent()
	info.add_child(special_status_label)
	info.move_child(special_status_label, team_label.get_index() + 1)


func _update_special_ui() -> void:
	if special_status_label == null: return
	var lines := PackedStringArray()
	var details := PackedStringArray()
	for player in player_units:
		if not player.is_special_character(): continue
		for metadata: Dictionary in SpecialRules.get_rule_metadata(player):
			details.append(metadata.description)
			if metadata.type == SpecialRuleData.RuleType.STRESS_PREDATORY_RISK: continue
			if metadata.scope == SpecialRuleData.Scope.BATTLE:
				lines.append(("特殊能力：" if metadata.polarity == SpecialRuleData.Polarity.BENEFIT else "战斗负面：") + metadata.name)
			elif metadata.type == SpecialRuleData.RuleType.FOOD_CONSUMPTION_MULTIPLIER:
				lines.append("远征代价：食物消耗×%s（Run系统接入后生效）" % String.num(float(metadata.parameters.food_consumption_multiplier), 2))
		var risk_rule: Resource = SpecialRules.find_rule(player, SpecialRuleData.RuleType.STRESS_PREDATORY_RISK)
		if risk_rule != null:
			var preview: Dictionary = SpecialRules.predatory_preview(player, self)
			lines.append("%s · 捕食本性：%s" % [player.display_name, ["安全", "危险", "已武装", "失控结算"][int(preview.state)]])
			if preview.armed:
				lines.append("下次自身回合：%s" % ("附近无队友，失控不减压" if preview.target_id.is_empty() else "可能攻击%s · 预计扣血%d" % [preview.target_name, preview.expected_damage]))
			elif int(preview.state) == 1:
				lines.append("自身回合结束时武装；此前可减压。")
			if preview.armed: lines.append("下次自身回合前减压至%d以下可取消。" % int(risk_rule.parameters.stress_threshold))
	special_status_label.text = "\n".join(lines)
	special_status_label.tooltip_text = "\n".join(details)
