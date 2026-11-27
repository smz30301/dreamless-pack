extends Control

const BattlefieldManager = preload("res://battlefields/battlefield_manager.gd")
const EnemyCatalog = preload("res://enemy/enemy_catalog.gd")
const BattleScene = preload("res://scenes/battle_test.tscn")
const Battle = preload("res://scripts/battle_test.gd")
const Player = preload("res://scripts/test_unit.gd")
const Enemy = preload("res://scripts/enemy_unit.gd")
const CharacterData = preload("res://characters/character_data.gd")
const NormalCatalog = preload("res://characters/normal_character_catalog.gd")
const StatusState = preload("res://combat/status_state.gd")
const Scenario = preload("res://sandbox/sandbox_scenario.gd")
const Diagnostics = preload("res://sandbox/combat_diagnostics.gd")
const Entry = preload("res://scripts/initiative_entry.gd")
const ArchitectureLab = preload("res://ui/character_architecture_lab.gd")
const Loadout = preload("res://characters/character_loadout.gd")
const StatPresets = preload("res://sandbox/character_stat_presets.gd")
const SpecialRules = preload("res://characters/special/special_rule_resolver.gd")
const SpecialCatalog = preload("res://characters/special/special_character_catalog.gd")
const SpecialLab = preload("res://ui/special_character_lab.gd")
const EncounterManager = preload("res://encounters/encounter_manager.gd")
const EncounterData = preload("res://encounters/encounter_data.gd")
const SpawnResolver = preload("res://encounters/formation_spawn_resolver.gd")
const Effect = preload("res://combat/combat_effect_data.gd")
const SPECIAL_SCENARIO_INDEX: int = 15
const SCENARIOS = [preload("res://sandbox/scenarios/ap_decision.tres"), preload("res://sandbox/scenarios/action_vs_card.tres"), preload("res://sandbox/scenarios/intent_manipulation.tres"), preload("res://sandbox/scenarios/shared_hand.tres"), preload("res://sandbox/scenarios/initiative.tres"), preload("res://sandbox/scenarios/character_combo.tres"), preload("res://sandbox/scenarios/protection_reposition.tres"), preload("res://sandbox/scenarios/terrain_foundation.tres"), preload("res://sandbox/scenarios/tactical_geometry.tres"), preload("res://sandbox/scenarios/enemy_archetype_lab.tres"), preload("res://sandbox/scenarios/mental_combat_lab.tres"), preload("res://sandbox/scenarios/position_control_lab.tres"), preload("res://sandbox/scenarios/aoe_pressure_lab.tres"), preload("res://sandbox/scenarios/marksman_lab.tres"), preload("res://sandbox/scenarios/character_architecture_lab.tres"), preload("res://sandbox/scenarios/special_character_lab.tres")]
const MAPS = BattlefieldManager.MAPS
const CARDS = {"leash_test": preload("res://cards/data/leash_test.tres"), "strike": preload("res://cards/data/strike.tres"), "dash": preload("res://cards/data/dash.tres"), "tactical_step": preload("res://cards/data/tactical_step.tres"), "shove": preload("res://cards/data/shove.tres"), "first_aid": preload("res://cards/data/first_aid.tres"), "heavy_bite": preload("res://cards/data/heavy_bite.tres"), "stand_firm": preload("res://cards/data/stand_firm.tres"), "quick_shot": preload("res://cards/data/quick_shot.tres"), "distracting_bark": preload("res://cards/data/distracting_bark.tres")}

var debug_skill_buttons: Array[Button] = []
var battlefield_selector: OptionButton
var map_hint: Label
var battlefield_index: int = 1
var battlefield_switch_count: int = 0
var battle: Battle
var diagnostics: Diagnostics
var initial_scenario_index: int = 0
var scenario_index: int = 0
var generation: int = 0
var selector: OptionButton
var fixed_seed: CheckButton
var seed_input: SpinBox
var description: Label
var viewport: SubViewport
var restart_button: Button
var summary_dialog: AcceptDialog
var summary_body: RichTextLabel
var last_error: String = ""
var stress_preset: int = -1
var clustered_formation: bool = true
var deployment_result: Dictionary = {}
var mental_preset_buttons: Array[Button] = []
var formation_buttons: Array[Button] = []
var loadout_overrides: Dictionary = {}
var stat_overrides: Dictionary = {}
var template_overrides: Dictionary = {}
var character_lab: ArchitectureLab
var character_lab_button: Button
var special_lab: SpecialLab
var special_lab_button: Button
var special_configuration: Dictionary = {"special_id": "HEAVY_MASTIFF", "fixture": "HOOK", "starting_stress": 0, "ally_fixture": "ADJACENT", "encounter_id": ""}


func _ready() -> void:
	get_window().size = Vector2i(1280, 800)
	var font := SystemFont.new()
	font.font_names = PackedStringArray(["Microsoft YaHei", "微软雅黑", "Noto Sans CJK SC"])
	theme = Theme.new()
	theme.default_font = font
	_build_ui()
	select_scenario(initial_scenario_index)


func _build_ui() -> void:
	var column := VBoxContainer.new()
	column.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(column)
	var toolbar := HBoxContainer.new()
	toolbar.add_theme_constant_override("separation", 8)
	column.add_child(toolbar)
	var title := Label.new()
	title.text = " 战斗沙盒 "
	toolbar.add_child(title)
	selector = OptionButton.new()
	selector.custom_minimum_size = Vector2(225, 44)
	for scenario in SCENARIOS:
		selector.add_item(scenario.scenario_name)
	toolbar.add_child(selector)
	selector.item_selected.connect(select_scenario)
	fixed_seed = CheckButton.new()
	fixed_seed.text = "固定种子"
	toolbar.add_child(fixed_seed)
	seed_input = SpinBox.new()
	seed_input.min_value = 0
	seed_input.max_value = 2147483647
	seed_input.custom_minimum_size.x = 130
	toolbar.add_child(seed_input)
	restart_button = _button(toolbar, "重新开始", func() -> void: restart_scenario())
	_button(toolbar, "战斗统计", show_summary)
	_button(toolbar, "事件日志", show_event_log)
	_button(toolbar, "模拟先攻 ×1000", func() -> void: show_simulation())
	var map_row := HBoxContainer.new()
	column.add_child(map_row)
	battlefield_selector = OptionButton.new()
	for map in MAPS:
		battlefield_selector.add_item(map.display_name)
	map_row.add_child(battlefield_selector)
	battlefield_selector.item_selected.connect(select_battlefield)
	map_hint = Label.new()
	map_hint.text = "切换战场会重新开始当前战局。"
	map_row.add_child(map_hint)
	character_lab_button = _button(map_row, "角色配置", show_character_lab)
	special_lab_button = _button(map_row, "特殊角色配置", show_special_lab)
	for index in range(2):
		var button := _button(map_row,"测试技能",func() -> void:
			if is_instance_valid(battle) and index < battle.debug_skills.size(): battle.select_skill(battle.debug_skills[index]))
		debug_skill_buttons.append(button)
	for value in [0, 3, 5]:
		var button := _button(map_row, "压力 %d" % value, func() -> void: set_stress_preset(value))
		mental_preset_buttons.append(button)
	formation_buttons.append(_button(map_row, "聚集站位", func() -> void: set_formation(true)))
	formation_buttons.append(_button(map_row, "分散站位", func() -> void: set_formation(false)))
	description = Label.new()
	description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	description.add_theme_font_size_override("font_size", 14)
	column.add_child(description)
	var container := SubViewportContainer.new()
	container.size_flags_vertical = Control.SIZE_EXPAND_FILL
	container.stretch = true
	column.add_child(container)
	viewport = SubViewport.new()
	viewport.size = Vector2i(1280, 720)
	viewport.handle_input_locally = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	container.add_child(viewport)
	summary_dialog = AcceptDialog.new()
	summary_dialog.title = "战斗诊断"
	summary_dialog.ok_button_text = "关闭"
	summary_dialog.min_size = Vector2i(900, 560)
	summary_dialog.theme = theme
	add_child(summary_dialog)
	summary_body = RichTextLabel.new()
	summary_body.custom_minimum_size = Vector2(860, 490)
	summary_body.bbcode_enabled = false
	summary_body.selection_enabled = true
	summary_body.add_theme_font_size_override("normal_font_size", 16)
	summary_dialog.add_child(summary_body)
	character_lab = ArchitectureLab.new()
	character_lab.theme = theme
	add_child(character_lab)
	character_lab.loadouts_applied.connect(func(configurations: Dictionary) -> void:
		if is_instance_valid(battle): battle.apply_loadouts(configurations))
	character_lab.builds_applied.connect(func(configurations: Dictionary, presets: Dictionary) -> void:
		if is_instance_valid(battle): battle.apply_builds(configurations, presets))
	character_lab.pool_builds_applied.connect(func(configurations: Dictionary, presets: Dictionary, templates: Dictionary) -> void:
		if is_instance_valid(battle): battle.apply_builds(configurations, presets, templates))
	character_lab.offer_generated.connect(func(plan: Dictionary) -> void:
		if is_instance_valid(battle): battle.record_skill_offers(plan))

	special_lab = SpecialLab.new()
	special_lab.theme = theme
	add_child(special_lab)
	special_lab.configuration_applied.connect(func(configuration: Dictionary) -> void: apply_special_configuration(configuration))


func _button(parent: Control, text: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size.y = 44
	button.pressed.connect(action)
	parent.add_child(button)
	return button


func select_scenario(index: int) -> void:
	scenario_index = clampi(index, 0, SCENARIOS.size() - 1)
	stress_preset = -1
	clustered_formation = true
	for button: Button in mental_preset_buttons: button.visible = scenario_index == 10
	for button: Button in formation_buttons: button.visible = scenario_index == 12
	special_lab_button.visible = scenario_index == SPECIAL_SCENARIO_INDEX
	selector.select(scenario_index)
	var definition: Scenario = SCENARIOS[scenario_index]
	battlefield_index = BattlefieldManager.index_of(definition.default_battlefield_id)
	battlefield_selector.disabled = false
	battlefield_selector.visible = true
	map_hint.visible = battlefield_selector.visible
	for i in MAPS.size(): battlefield_selector.set_item_disabled(i, not definition.supported_battlefields.has(MAPS[i].battlefield_id) and (scenario_index == SPECIAL_SCENARIO_INDEX or MAPS[i].layout_mode == 0))
	battlefield_selector.select(battlefield_index)
	var scenario: Scenario = SCENARIOS[scenario_index]
	fixed_seed.button_pressed = scenario.use_fixed_seed
	seed_input.value = scenario.rng_seed
	restart_scenario()


func set_stress_preset(value: int) -> void:
	if scenario_index != 10 or value not in [0, 3, 5]: return
	stress_preset = value
	restart_scenario()


func set_formation(clustered: bool) -> void:
	if scenario_index != 12: return
	clustered_formation = clustered
	restart_scenario()


func select_battlefield(index: int) -> void:
	if index < 0 or index >= MAPS.size() or index == battlefield_index or ((scenario_index == SPECIAL_SCENARIO_INDEX or MAPS[index].layout_mode == 0) and not SCENARIOS[scenario_index].supported_battlefields.has(MAPS[index].battlefield_id)):
		return
	battlefield_index = index
	battlefield_switch_count += 1
	battlefield_selector.select(index)
	restart_scenario()


func configured_scenario() -> Scenario:
	var scenario: Scenario = SCENARIOS[scenario_index].duplicate(true)
	var map: Resource = configured_map(scenario)
	scenario.columns = map.width
	scenario.rows = map.height
	if scenario_index == SPECIAL_SCENARIO_INDEX:
		return _configure_special_scenario(scenario, map)
	var profile: Dictionary = scenario.battlefield_setups.get(map.battlefield_id,{})
	if not profile.is_empty() or map.battlefield_id != "compact_test_arena": scenario.obstacles.clear()
	if profile.has("spawns"):
		var positions: Array = profile.spawns
		if scenario_index == 12 and not clustered_formation: positions = profile.get("split_spawns", positions)
		for i in scenario.player_setup.size(): scenario.player_setup[i].hex = positions[i]
		for i in scenario.enemy_setup.size(): scenario.enemy_setup[i].hex = positions[i + scenario.player_setup.size()]
	elif map.battlefield_id != "compact_test_arena":
		for setup: Dictionary in scenario.player_setup + scenario.enemy_setup:
			setup.hex = map.default_spawns.get(setup.id,setup.hex)
	if scenario_index == 10 and stress_preset >= 0:
		for setup: Dictionary in scenario.player_setup: setup.starting_stress = stress_preset
	deployment_result = {}
	if map.layout_mode != 0:
		for i in scenario.player_setup.size():
			scenario.player_setup[i].hex = map.default_spawns.get(scenario.player_setup[i].id, Vector2i(-999,-999))
		var encounter := preload("res://encounters/encounter_data.gd").new()
		encounter.formation_id = "SPREAD"
		for setup: Dictionary in scenario.enemy_setup:
			var entry := preload("res://encounters/enemy_spawn_data.gd").new()
			entry.enemy_type = setup.get("enemy_type", "grunt")
			encounter.enemy_spawns.append(entry)
		deployment_result = preload("res://encounters/formation_spawn_resolver.gd").resolve(map,encounter,scenario.player_setup.map(func(s):return s.hex))
		if deployment_result.error.is_empty():
			for i in scenario.enemy_setup.size(): scenario.enemy_setup[i].hex = deployment_result.positions[i]
	return scenario


func _configure_special_scenario(scenario: Scenario, map: Resource) -> Scenario:
	deployment_result = {}
	var special: CharacterData = SpecialCatalog.get_character(special_configuration.special_id)
	var dog_a: CharacterData = preload("res://characters/data/dog_a.tres")
	var dog_b: CharacterData = preload("res://characters/data/dog_b.tres")
	scenario.player_setup.assign([
		{"id": "SpecialDog", "character": special, "hex": Vector2i(0, 3), "starting_stress": int(special_configuration.starting_stress)},
		{"id": "DogA", "character": dog_a, "hex": Vector2i(0, 2)},
	])
	match String(special_configuration.ally_fixture):
		"NONE":
			scenario.player_setup[1].hex = Vector2i(-1, 5)
		"TWO":
			scenario.player_setup.append({"id": "DogB", "character": dog_b, "hex": Vector2i(-1, 3)})
		"LOW_HP":
			scenario.player_setup[1].hp = 2
	var encounter: EncounterData = _special_encounter()
	if encounter != null:
		scenario.enemy_setup.clear()
		for index in encounter.enemy_spawns.size():
			scenario.enemy_setup.append({"id": "EncounterEnemy%d" % (index + 1), "enemy_type": encounter.enemy_spawns[index].enemy_type, "hex": Vector2i.ZERO})
		deployment_result = SpawnResolver.resolve(map, encounter, scenario.player_setup.map(func(setup): return setup.hex))
		if String(deployment_result.error).is_empty():
			for index in scenario.enemy_setup.size():
				scenario.enemy_setup[index].hex = deployment_result.positions[index]
		return scenario
	var enemy_type: String = "chain_warden" if special_configuration.fixture in ["HOOK", "PUSH"] else ("dread_whisperer" if special_configuration.fixture == "COMBAT" else "grunt")
	var enemy_hex := Vector2i(2, 3) if special_configuration.fixture in ["HOOK", "COMBAT"] else Vector2i(1, 3)
	var setup := {"id": "EnemyA", "enemy_type": enemy_type, "hex": enemy_hex}
	if special_configuration.fixture == "PUSH":
		setup["enemy_data"] = _push_fixture_enemy()
	scenario.enemy_setup.assign([setup])
	return scenario


func _push_fixture_enemy() -> Resource:
	var definition: Resource = EnemyCatalog.TYPES.chain_warden.duplicate(true)
	var ability: Resource = definition.abilities[0].duplicate(true)
	ability.ability_id = "hook"
	ability.ability_name = "测试推击"
	ability.range = 1
	var push: Resource = Effect.make(Effect.Type.PUSH)
	push.distance = 1
	ability.effects.assign([Effect.make(Effect.Type.DAMAGE, 2), push])
	definition.abilities.assign([ability])
	definition.intent_priority.assign(["hook"])
	return definition


func _special_encounter() -> EncounterData:
	var id: String = special_configuration.get("encounter_id", "")
	if id.is_empty():
		return null
	for encounter: EncounterData in EncounterManager.ENCOUNTERS:
		if encounter.encounter_id == id:
			return encounter.duplicate(true) as EncounterData
	return null


func configured_map(scenario: Scenario) -> Resource:
	var map: Resource = BattlefieldManager.load_map(battlefield_index,scenario.battlefield_setups.get(MAPS[battlefield_index].battlefield_id,{}))
	if scenario.battlefield_setups.is_empty() and map.battlefield_id == "compact_test_arena":
		map.terrain_placements.clear()
		for hex: Vector2i in scenario.obstacles: map.terrain_placements[hex] = "wall"
	return map


func restart_scenario() -> void:
	var scenario: Scenario = configured_scenario()
	last_error = _configure_templates(scenario)
	var map: Resource = configured_map(scenario)
	# 配置验证发生在销毁旧战斗前。
	if last_error.is_empty(): last_error = deployment_result.get("error", "")
	if last_error.is_empty(): last_error = validate_scenario(scenario)
	if last_error.is_empty(): last_error = BattlefieldManager.validate_map(map,(scenario.player_setup + scenario.enemy_setup).map(func(setup): return setup.hex))
	if not last_error.is_empty():
		description.text = "配置错误：" + last_error
		return
	generation += 1
	summary_dialog.hide()
	special_lab.hide()
	var previous: Battle = battle
	diagnostics = Diagnostics.new()
	battle = BattleScene.instantiate()
	battle.loadout_overrides = loadout_overrides.duplicate(true)
	battle.stat_overrides = stat_overrides.duplicate(true)
	battle.template_overrides = template_overrides.duplicate()
	battle.loadout_restart_requested.connect(_on_loadouts_applied)
	battle.build_restart_requested.connect(_on_builds_applied)
	battle.pool_build_restart_requested.connect(_on_pool_builds_applied)
	battle.encounter_data = _special_encounter() if scenario_index == SPECIAL_SCENARIO_INDEX else null
	if battle.encounter_data != null:
		battle.encounter_map_override = map
	battle.spawn_diagnostics = deployment_result.duplicate(true)
	battle.debug_events = false
	battle.debug_tools_enabled = true
	battle.debug_fixed_seed = int(seed_input.value) if fixed_seed.button_pressed else -1
	var grid: Node2D = battle.get_node("HexGrid")
	grid.battlefield_data = map
	battle.battlefield_selector_enabled = false
	battle.debug_skills.assign(scenario.debug_skills)
	battle.use_map_spawns = false
	grid.columns = scenario.columns
	grid.rows = scenario.rows
	grid.hex_size = scenario.hex_size
	grid.obstacle_hexes.assign(scenario.obstacles)
	diagnostics.battlefield_switch_count = battlefield_switch_count
	for child in grid.get_children():
		child.free()
	for setup in scenario.player_setup:
		_add_unit(grid, setup, true)
	for setup in scenario.enemy_setup:
		_add_unit(grid, setup, false)
	var deck: Node = battle.get_node("DeckManager")
	deck.starting_deck.clear()
	for id in scenario.starting_deck:
		deck.starting_deck.append(CARDS[id])
	deck.shuffle_seed = battle.debug_fixed_seed
	battle.opening_hand_ids.assign(scenario.starting_hand)
	battle.draw_order_ids.assign(scenario.draw_order)
	battle.combat_event.connect(_on_combat_event)
	BattlefieldManager.restart(viewport,previous,battle)
	_update_debug_skill_buttons()
	if scenario_index == SPECIAL_SCENARIO_INDEX and battle.encounter_controls != null:
		battle.encounter_controls.hide()
	if scenario_index == SPECIAL_SCENARIO_INDEX:
		var encounter: EncounterData = _special_encounter()
		var fixture_name: String = encounter.display_name if encounter != null else String(SpecialLab.FIXTURES[special_configuration.fixture]).split(" · ")[0]
		description.text = " %s · %s · 压力 %d · %s" % [SpecialCatalog.get_character(special_configuration.special_id).display_name, fixture_name, special_configuration.starting_stress, SpecialLab.ALLIES[special_configuration.ally_fixture]]
		description.tooltip_text = scenario.description + "\n当前战场：" + MAPS[battlefield_index].display_name + "\n种子修改在重新开始后生效。"
	else:
		description.text = " " + scenario.description + "  | 种子修改在重新开始后生效。" + (" 当前战场：" + MAPS[battlefield_index].display_name)
		description.tooltip_text = ""


func _add_unit(grid: Node2D, setup: Dictionary, player: bool) -> void:
	var actor: Node2D = Player.new() if player else Enemy.new()
	actor.name = setup.id
	actor.hex_coordinate = setup.hex
	actor.z_index = 1
	if player:
		actor.build_slot_id = setup.get("build_slot_id", setup.character.character_id)
		actor.character_data = setup.character
		actor.marker = setup.get("slot_marker", setup.character.marker)
		StatPresets.apply_to_runtime(actor, stat_overrides.get(actor.build_slot_id, ""))
	elif setup.has("enemy_type"):
		actor.configure(setup.get("enemy_data", EnemyCatalog.TYPES[setup.enemy_type]))
	else:
		actor.display_name = setup.display_name
		actor.marker = setup.marker
		actor.max_hp = int(setup.max_hp)
		actor.speed = int(setup.speed)
		actor.attack_range = int(setup.attack_range)
		actor.attack_damage = int(setup.attack_damage)
		actor.move_range = int(setup.move_range)
	battle.initial_unit_state[setup.id] = {"hp": int(setup.get("hp", actor.max_hp)), "statuses": setup.get("statuses", []).duplicate()}
	if player:
		battle.initial_unit_state[setup.id]["starting_stress"] = int(setup.get("starting_stress", 0))
	if player and setup.has("ap"):
		battle.initial_unit_state[setup.id]["ap"] = int(setup.ap)
	grid.add_child(actor)


func validate_scenario(scenario: Scenario) -> String:
	if scenario.player_setup.is_empty() or scenario.enemy_setup.is_empty() or scenario.columns < 1 or scenario.rows < 1 or scenario.hex_size <= 0:
		return "地图尺寸和双方单位数量必须大于零。"
	var validation_map: Resource = MAPS[battlefield_index].duplicate(true)
	validation_map.width = scenario.columns
	validation_map.height = scenario.rows
	var valid: Dictionary = validation_map.valid_cells()
	var ids: Dictionary = {}
	var positions: Dictionary = {}
	for hex in scenario.obstacles:
		if not valid.has(hex):
			return "障碍超出棋盘。"
	for setup in scenario.player_setup + scenario.enemy_setup:
		for key in ["id", "hex"]:
			if not setup.has(key):
				return "单位缺少字段：" + key
		var hex: Vector2i = setup.hex
		if ids.has(setup.id) or positions.has(hex) or scenario.obstacles.has(hex) or not valid.has(hex):
			return "单位编号、位置重复，或位置不可通行。"
		ids[setup.id] = true
		positions[hex] = true
		for status_id: String in setup.get("statuses", []):
			if not StatusState.DEFINITIONS.has(status_id):
				return "未知初始状态。"
	for setup in scenario.player_setup:
		var definition: CharacterData = setup.get("character") as CharacterData
		if definition == null or definition.stats == null or definition.default_loadout == null or definition.character_id.is_empty() or definition.max_hp < 1 or definition.max_ap < 1 or definition.speed < 0 or definition.move_range < 0 or definition.attack_range < 1 or definition.attack_damage < 0:
			return "角色定义无效。"
		var slot_id: String = setup.get("build_slot_id", definition.character_id)
		var configured: Loadout = loadout_overrides.get(slot_id, definition.default_loadout) as Loadout
		if configured == null:
			return "角色技能配置无效。"
		var loadout_error: String = configured.validate(definition.character_kind, definition.special_profile)
		if not loadout_error.is_empty():
			return definition.display_name + "：" + loadout_error
		if definition.character_kind == 1:
			var profile_error: String = SpecialRules.validate_character(definition)
			if not profile_error.is_empty(): return profile_error
		var preset_id: Variant = stat_overrides.get(slot_id, "")
		if not preset_id is String:
			return "角色测试属性预设 ID 无效。"
		if definition.character_kind == 1 and not String(preset_id).is_empty():
			return "特殊角色不能使用普通测试属性预设。"
		var preset_error: String = StatPresets.validate_id(preset_id)
		if not preset_error.is_empty():
			return preset_error
		var selected_max_hp: int = definition.max_hp if String(preset_id).is_empty() else StatPresets.get_preset(preset_id).max_hp
		if setup.get("hp", selected_max_hp) < 1 or setup.get("hp", selected_max_hp) > selected_max_hp or setup.get("ap", definition.max_ap) < 0 or setup.get("ap", definition.max_ap) > definition.max_ap:
			return "角色初始生命或行动点无效。"
		if setup.get("starting_stress", 0) < 0 or setup.get("starting_stress", 0) > 6:
			return "角色初始压力必须在 0～6 之间。"
	for setup in scenario.enemy_setup:
		if setup.has("enemy_type"):
			if not EnemyCatalog.TYPES.has(setup.enemy_type): return "未知敌人职业。"
			var data: Resource = EnemyCatalog.TYPES[setup.enemy_type]
			if setup.get("hp",data.max_hp)<1 or setup.get("hp",data.max_hp)>data.max_hp: return "敌人初始生命无效。"
			continue
		for key in ["display_name", "marker", "max_hp", "speed", "attack_range", "attack_damage", "move_range"]:
			if not setup.has(key):
				return "敌人缺少字段：" + key
		if setup.max_hp < 1 or setup.get("hp", setup.max_hp) < 1 or setup.get("hp", setup.max_hp) > setup.max_hp or setup.speed < 0 or setup.move_range < 0 or setup.attack_range < 1 or setup.attack_damage < 0:
			return "敌人属性超出有效范围。"
	if scenario.starting_hand.size() > 5:
		return "起手牌不能超过五张。"
	var available: Dictionary = {}
	for id in scenario.starting_deck:
		if not CARDS.has(id):
			return "未知卡牌：" + id
		available[id] = available.get(id, 0) + 1
	for id in scenario.starting_hand + scenario.draw_order:
		if available.get(id, 0) <= 0:
			return "起手或抽牌顺序超过牌库内的实际张数：" + id
		available[id] -= 1
	return ""


func show_character_lab() -> void:
	if is_instance_valid(battle):
		var players: Array = battle.grid.get_children().filter(func(actor): return actor is Player)
		character_lab.open_for(players, loadout_overrides, stat_overrides, template_overrides)


func show_special_lab() -> void:
	if scenario_index != SPECIAL_SCENARIO_INDEX:
		select_scenario(SPECIAL_SCENARIO_INDEX)
	if is_instance_valid(battle):
		special_lab.open_for(special_configuration, battle)


func apply_special_configuration(configuration: Dictionary) -> bool:
	var fresh: Dictionary = special_configuration.duplicate(true)
	for key: String in ["special_id", "fixture", "ally_fixture", "encounter_id"]:
		if configuration.has(key):
			if not configuration[key] is String:
				last_error = "特殊角色调试选项必须为字符串：" + key
				return false
			fresh[key] = configuration[key]
	if configuration.has("starting_stress"):
		if typeof(configuration.starting_stress) != TYPE_INT:
			last_error = "特殊角色初始压力必须为整数。"
			return false
		fresh.starting_stress = configuration.starting_stress
	if SpecialCatalog.get_character(fresh.special_id) == null or not SpecialLab.FIXTURES.has(fresh.fixture) or not SpecialLab.ALLIES.has(fresh.ally_fixture) or fresh.starting_stress not in [0, 3, 4, 5]:
		last_error = "无效的特殊角色、战局、压力或队友站位选项。"
		return false
	if not String(fresh.encounter_id).is_empty() and not EncounterManager.ENCOUNTERS.any(func(encounter): return encounter.encounter_id == fresh.encounter_id):
		last_error = "未知特殊角色测试遭遇。"
		return false
	special_configuration = fresh
	if scenario_index != SPECIAL_SCENARIO_INDEX:
		select_scenario(SPECIAL_SCENARIO_INDEX)
	else:
		restart_scenario()
	return last_error.is_empty()


func select_special_character(id: String) -> bool:
	return apply_special_configuration({"special_id": id})


func set_special_fixture(id: String) -> bool:
	return apply_special_configuration({"fixture": id, "encounter_id": ""})


func set_special_stress(value: int) -> bool:
	return apply_special_configuration({"starting_stress": value})


func set_special_allies(id: String) -> bool:
	return apply_special_configuration({"ally_fixture": id})


func select_special_encounter(id: String) -> bool:
	return apply_special_configuration({"encounter_id": id})


func _on_loadouts_applied(configurations: Dictionary) -> void:
	loadout_overrides = configurations.duplicate(true)
	restart_scenario.call_deferred()


func _on_builds_applied(configurations: Dictionary, presets: Dictionary) -> void:
	loadout_overrides = configurations.duplicate(true)
	stat_overrides = presets.duplicate(true)
	restart_scenario.call_deferred()


func _on_pool_builds_applied(configurations: Dictionary, presets: Dictionary, templates: Dictionary) -> void:
	loadout_overrides = configurations.duplicate(true)
	stat_overrides = presets.duplicate()
	template_overrides = templates.duplicate()
	restart_scenario.call_deferred()


func _configure_templates(scenario: Scenario) -> String:
	for setup: Dictionary in scenario.player_setup:
		var original: CharacterData = setup.get("character") as CharacterData
		if original == null: return "角色定义缺失。"
		var slot_id: String = original.character_id
		setup["build_slot_id"] = slot_id
		setup["slot_marker"] = original.marker
		if template_overrides.has(slot_id):
			var template_id: Variant = template_overrides[slot_id]
			if original.character_kind == CharacterData.CharacterKind.SPECIAL or not template_id is String or NormalCatalog.get_character(template_id) == null:
				return "普通模板配置无效，或试图替换特殊角色。"
			setup["character"] = NormalCatalog.get_character(template_id)
	return ""


func _on_combat_event(event: Dictionary) -> void:
	_update_debug_skill_buttons.call_deferred()
	diagnostics.record(event)
	if event.kind == "BATTLE_END":
		_show_finished_summary.call_deferred(generation)


func _show_finished_summary(expected_generation: int) -> void:
	if expected_generation == generation:
		show_summary()


func show_summary() -> void:
	summary_dialog.title = "战斗统计 · " + SCENARIOS[scenario_index].scenario_name
	summary_body.text = diagnostics.summary_text()
	summary_dialog.popup_centered(Vector2i(940, 620))


func show_event_log() -> void:
	summary_dialog.title = "战斗事件日志"
	summary_body.text = diagnostics.event_log_text()
	summary_dialog.popup_centered(Vector2i(940, 620))


func simulate_initiative(rounds: int, seed_value: int) -> Dictionary:
	# 使用独立 RNG 和 Entry 排序规则；不消耗当前战斗 RNG，也不改队列。
	var rng := RandomNumberGenerator.new()
	if seed_value < 0:
		rng.randomize()
	else:
		rng.seed = seed_value
	var stats: Dictionary = {}
	var actors: Array[Node2D] = []
	actors.assign(battle.player_units + battle.enemy_units)
	for actor in actors:
		stats[String(actor.name)] = {"name": actor.display_name, "speed": actor.speed, "first": 0, "position_total": 0, "average_position": 0.0}
	for sample in range(maxi(0, rounds)):
		var queue: Array[RefCounted] = []
		for actor in actors:
			queue.append(Entry.new(actor, rng.randi_range(1, 6)))
		queue.sort_custom(Entry.acts_before)
		for i in queue.size():
			var row: Dictionary = stats[String(queue[i].unit.name)]
			row.position_total += i + 1
			if i == 0:
				row.first += 1
	for row: Dictionary in stats.values():
		row.average_position = float(row.position_total) / maxi(1, rounds)
	return {"rounds": maxi(0, rounds), "seed": seed_value, "units": stats}


func show_simulation() -> void:
	var data := simulate_initiative(1000, int(seed_input.value) if fixed_seed.button_pressed else -1)
	var lines := PackedStringArray(["独立模拟 1000 轮（当前存活单位）；不改变战斗或随机数状态。"])
	for row: Dictionary in data.units.values():
		lines.append("%s · 速度 %d · 首位 %d 次 · 平均位置 %.3f" % [row.name, row.speed, row.first, row.average_position])
	summary_dialog.title = "先攻调试模拟"
	summary_body.text = "\n".join(lines)
	summary_dialog.popup_centered(Vector2i(940, 620))


func _update_debug_skill_buttons() -> void:
	if not is_instance_valid(battle): return
	for index in debug_skill_buttons.size():
		var button := debug_skill_buttons[index]
		button.visible = index < battle.debug_skills.size()
		if not button.visible: continue
		var skill: Resource = battle.debug_skills[index]
		button.text = "%s · %d 行动点" % [skill.display_name,skill.ap_cost]
		button.tooltip_text = skill.description
		button.disabled = not battle.skill_unavailable_reason(skill).is_empty()
