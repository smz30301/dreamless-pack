extends RefCounted

const Player = preload("res://scripts/test_unit.gd")
const Enemy = preload("res://scripts/enemy_unit.gd")
const Normal = preload("res://characters/normal_character_catalog.gd")
const Dog = preload("res://meta/persistent_dog_record.gd")
const Loadout = preload("res://characters/character_loadout.gd")
const Cards = preload("res://cards/card_catalog.gd")
const Balance = preload("res://data/balance/balance_data_service.gd")
const LabRenderer = preload("res://battlefield_lab/mechanism_renderer.gd")


static func create(map: Resource, seed_value: int, run_mode: bool, board: Node = null) -> Node:
	var battle: Node = load("res://scenes/battle_test.tscn").instantiate()
	var grid: Node = battle.get_node("HexGrid")
	if board != null:
		grid.free()
		grid = board
		grid.name = "HexGrid"
		battle.add_child(grid)
		battle.move_child(grid, 0)
	grid.battlefield_data = map
	battle.encounter_map_override = map
	battle.run_mode = run_mode
	battle.use_map_spawns = false
	battle.test_controls_enabled = false
	battle.battlefield_selector_enabled = false
	battle.debug_events = false
	battle.debug_tools_enabled = false
	battle.debug_fixed_seed = seed_value
	return battle


static func clear_authored_units(grid: Node, keep_enemies: bool = false) -> void:
	for actor: Node in grid.get_children():
		if actor is Player or (actor is Enemy and not keep_enemies): actor.free()


static func configure_run(battle: Node, setup: RefCounted, spawns: Array) -> void:
	var grid: Node = battle.get_node("HexGrid")
	grid.set_meta("damage_profile", setup.damage_profile if not setup.damage_profile.is_empty() else Balance.initial_damage_profile())
	battle.encounter_data = setup.get_encounter()
	battle.campaign_mechanic_config = setup.mechanic_config.duplicate(true)
	battle.rescue_context = setup.rescue_context.duplicate(true)
	battle.debug_tools_enabled = setup.debug_tools_enabled
	var deck: Node = battle.get_node("DeckManager")
	deck.shuffle_seed = setup.seed
	if not setup.deck_definition_ids.is_empty():
		var definitions: Array[Cards.CardData] = []
		for id: String in setup.deck_definition_ids: definitions.append(Cards.get_card(id))
		deck.starting_deck.assign(definitions)
	battle.run_initial_members = setup.player_party_entries.duplicate(true)
	for index: int in setup.player_party_entries.size():
		var entry: Dictionary = setup.player_party_entries[index]
		var actor := Player.new()
		actor.name = entry.run_member_id
		actor.build_slot_id = entry.run_member_id
		actor.character_data = Dog.character(entry.persistent_dog_snapshot) if entry.has("persistent_dog_snapshot") else Normal.get_character(entry.template_id)
		if entry.has("persistent_dog_snapshot"): actor.set_meta("persistent_dog_snapshot", entry.persistent_dog_snapshot.duplicate(true))
		var suffix: String = entry.run_member_id.trim_prefix("RUN_DOG_")
		var member_number: int = suffix.to_int() if suffix.is_valid_int() else index + 1
		actor.marker = String.chr(64 + member_number) if member_number in range(1, 27) else str(index + 1)
		actor.hex_coordinate = spawns[index]
		actor.z_index = 1
		var loadout := Loadout.new()
		loadout.active_skill_ids.assign(entry.active_skill_ids)
		loadout.trait_id = entry.trait_id
		battle.loadout_overrides[entry.run_member_id] = loadout
		battle.initial_unit_state[entry.run_member_id] = {"hp": entry.current_hp, "current_stress": entry.current_stress}
		grid.add_child(actor)


static func attach_mechanism(battle: Node, definition: Resource, runtime: RefCounted, renderer: Callable, all_events: bool) -> void:
	var grid: Node = battle.get_node("HexGrid")
	battle.set_meta("lab_mechanism", runtime)
	battle.combat_event.connect(func(event: Dictionary) -> void:
		if event.get("kind") != "ROUND_START" and not all_events: return
		if runtime.grid == null:
			runtime.bind(definition.mechanism, grid, battle)
			add_mechanism_renderer(grid, runtime, renderer)
		runtime.on_event(event))


static func add_mechanism_renderer(grid: Node, runtime: RefCounted, renderer: Callable) -> void:
	var view: Node = renderer.call() if renderer.is_valid() else LabRenderer.new()
	view.controller = runtime
	view.z_index = 3
	grid.add_child(view)
