extends RefCounted

const Fields = preload("res://run/run_save_fields.gd")
const Player = preload("res://scripts/test_unit.gd")
const Enemy = preload("res://scripts/enemy_unit.gd")
const Normal = preload("res://characters/normal_character_catalog.gd")
const Enemies = preload("res://enemy/enemy_catalog.gd")
const Maps = preload("res://battlefields/battlefield_manager.gd")
const Encounters = preload("res://run/campaign_encounter_catalog.gd")
const Loadout = preload("res://characters/character_loadout.gd")
const Intent = preload("res://scripts/enemy_intent.gd")
const Initiative = preload("res://scripts/initiative_entry.gd")
const Card = preload("res://cards/card_instance.gd")
const Cards = preload("res://cards/card_catalog.gd")
const ObjectNode = preload("res://battlefields/battlefield_object.gd")
const Temporary = preload("res://battlefields/temporary_battlefield_object.gd")
const Diagnostics = preload("res://sandbox/combat_diagnostics.gd")
const Boss = preload("res://combat/boss_mechanic_adapter.gd")
const Assembly = preload("res://battlefields/battle_assembly.gd")


static func prepare_unchecked(data: Dictionary, damage_profile: Dictionary = {}) -> Node:
	# Called only after full snapshot validation; does not start a new battle or consume RNG.
	var map: Resource = Maps.LayoutSnapshot.restore_unchecked(data.map_layout) if data.version>=3 else Maps.legacy_map(data.battlefield_id)
	var mechanic: Dictionary = data.boss.state.config.duplicate(true) if not data.boss.is_empty() else {}
	var battle := prepare_for_map(data, damage_profile, map, Encounters.prepare(data.encounter_id, data.battlefield_id, mechanic))
	battle.campaign_mechanic_config = mechanic
	return battle


static func prepare_for_map(data: Dictionary, damage_profile: Dictionary, map: Resource, encounter: Resource, board: Node = null) -> Node:
	map.object_placements.clear()
	map.terrain_placements.clear()
	for cell: Dictionary in data.grid.cells: map.terrain_placements[cell.hex] = cell.terrain_id
	var battle := Assembly.create(map, -1, true, board)
	var grid: Node = battle.get_node("HexGrid")
	if data.version >= 3: grid.set_meta("map_layout", data.map_layout.duplicate(true))
	grid.set_meta("damage_profile", damage_profile if not damage_profile.is_empty() else preload("res://data/balance/balance_data_service.gd").damage_profile(true))
	Assembly.clear_authored_units(grid)
	battle.encounter_data = encounter
	battle.restore_snapshot = data.duplicate(true)
	for row: Dictionary in data.units:
		var actor: Node2D
		if row.kind == "PLAYER":
			actor = Player.new()
			actor.build_slot_id = row.state.build_slot_id
			actor.character_data = preload("res://meta/persistent_dog_record.gd").character(row.persistent_dog_snapshot) if row.has("persistent_dog_snapshot") else Normal.get_character(row.template_id)
			if row.has("persistent_dog_snapshot"): actor.set_meta("persistent_dog_snapshot", row.persistent_dog_snapshot.duplicate(true))
			var loadout := Loadout.new()
			loadout.active_skill_ids.assign(row.skill_ids)
			loadout.trait_id = row.trait_id
			actor.loadout = loadout
		else:
			actor = Enemy.new()
			actor.enemy_data = Enemies.TYPES[row.template_id]
		actor.name = row.id
		actor.hex_coordinate = row.state.hex_coordinate
		actor.z_index = 1
		grid.add_child(actor)
	return battle


static func restore_ready(battle: Node, data: Dictionary) -> void:
	Fields.apply(battle, data.state)
	var actors: Dictionary = {}
	for row: Dictionary in data.units:
		var actor: Node2D = battle.grid.get_node(NodePath(row.id))
		Fields.apply(actor, row.state)
		if row.has("ecology_state"): actor.ecology_state = row.ecology_state.duplicate(true)
		Fields.apply(actor.statuses, row.statuses)
		Fields.apply(actor.action_memory, row.memory)
		if actor is Player:
			actor.skill_cooldowns = row.skill_cooldowns.duplicate(true)
			Fields.apply(actor.trait_runtime, row.trait_runtime)
		actor.position = battle.grid.hex_to_pixel(actor.hex_coordinate)
		actor.scale = Vector2.ONE * battle.grid.hex_size / 32.0
		actor.visible = actor.is_alive()
		actor._refresh_visual()
		actors[row.id] = actor
	for id: String in data.player_ids: battle.player_units.append(actors[id])
	for id: String in data.enemy_ids: battle.enemy_units.append(actors[id])
	var restore_map: Callable = battle.get_meta("restore_battlefield", Callable())
	if restore_map.is_valid():
		restore_map.call(battle, actors)
		battle.remove_meta("restore_battlefield")
	for cell: Dictionary in data.grid.cells:
		battle.grid.cells[cell.hex].walkable = cell.walkable
		battle.grid.cells[cell.hex].occupied = cell.occupied
	for row: Dictionary in data.grid.objects:
		if battle.encounter_predeployed and row.id.begins_with("MapTarget_"):
			battle.grid.restore_map_target(row)
			continue
		var object: Node2D
		if row.temporary:
			object = Temporary.new()
			object.configure(row.owner_id, row.object_type, row.max_hp, row.blocks_movement, row.blocks_los, row.expires_at)
		else: object = ObjectNode.new()
		object.name = row.id
		object.hex_coordinate = row.hex
		object.position = battle.grid.hex_to_pixel(row.hex)
		object.scale = Vector2.ONE * battle.grid.hex_size / 32.0
		object.z_index = 1
		battle.grid.objects[row.hex] = object
		battle.grid.add_child(object)
		object.hp = row.hp
		object.destroyed.connect(battle.grid._remove_object.bind(row.hex))
		object.destroyed.connect(battle._on_object_destroyed.bind(object))
	if data.version == 4:
		battle.grid.mechanism_state = data.map_mechanisms.duplicate(true)
		battle.grid.Mechanisms.refresh_markers(battle.grid)
	battle.grid.temporary_objects_created = data.grid.temporary_objects_created
	battle.grid.temporary_objects_expired = data.grid.temporary_objects_expired
	for row: Dictionary in data.initiative:
		var entry := Initiative.new(actors[row.unit_id], row.hidden_roll)
		entry.speed = row.speed
		entry.initiative_score = row.initiative_score
		entry.stable_order = row.stable_order
		entry.completed = row.completed
		battle.initiative_queue.append(entry)
	battle.current_acting_unit = actors[data.current_actor_id]
	battle.selected_unit = battle.current_acting_unit
	battle.selected_unit.set_selected(true)
	battle._initiative_rng.seed = data.initiative_rng.seed
	battle._initiative_rng.state = data.initiative_rng.state
	_restore_deck(battle.deck, data.deck)
	battle._run_diagnostics = Diagnostics.new()
	Fields.apply(battle._run_diagnostics, data.diagnostics)
	battle.combat_event.connect(battle._run_diagnostics.record)
	battle._build_presentation()
	battle._build_rescue_objective()
	if not data.boss.is_empty(): battle.boss_runtime = Boss.new(battle, data.boss.state.config, data.boss)
	# Boss setup has now restored its private legal ability set; references can be rebound.
	for row: Dictionary in data.units:
		var actor: Node2D = actors[row.id]
		if actor is Enemy: actor.intent = _restore_intent(row.intent, actor, battle, actors)
		if actor is Player: actor.mental_changed.connect(battle._on_mental_changed.bind(actor))
		actor.died.connect(battle._on_unit_died.bind(actor))
		actor.damaged.connect(battle._on_unit_damaged.bind(actor))
		actor.healed.connect(battle._on_unit_healed.bind(actor))
		battle.unit_animator.register_unit(actor)
	for hex: Vector2i in data.reserved: battle.reserved_hexes[hex] = actors[data.reserved[hex]]
	battle.hand_ui.card_clicked.connect(battle.select_card)
	battle.skill_ui.skill_clicked.connect(battle.select_skill)
	battle.end_turn_button.pressed.connect(battle._on_end_turn_pressed)
	battle.grid.battlefield_changed.connect(battle._request_battlefield_refresh)
	battle.get_viewport().size_changed.connect(battle._layout_board)
	if battle.get_viewport().has_signal("mouse_exited"): battle.get_viewport().connect("mouse_exited", battle._clear_hover)
	elif battle.get_viewport().get_parent() is SubViewportContainer: battle.get_viewport().get_parent().mouse_exited.connect(battle._clear_hover)
	battle._build_battlefield_selector()
	battle._build_encounter_controls()
	battle._build_character_lab()
	battle._build_special_status()
	battle._build_debug_clear_button()
	battle.get_node("DebugUI/Title").hide()
	battle.order_label.position.y = 8
	battle.panel.offset_top = 8
	battle._layout_board()
	battle._update_threats()
	battle._refresh_action_ranges()
	battle._update_ui()


static func _restore_deck(deck: Node, data: Dictionary) -> void:
	var cards: Dictionary = {}
	deck.starting_deck.clear()
	for row: Dictionary in data.cards:
		var card := Card.new(row.instance_id, Cards.get_card(row.definition_id))
		cards[row.instance_id] = card
		deck._all_cards.append(card)
		deck.starting_deck.append(card.data)
	for name: String in data.piles:
		for id: int in data.piles[name]: deck.get(name).append(cards[id])
	deck.total_cards = data.total_cards
	deck.shuffle_seed = data.rng_seed
	deck._rng.seed = data.rng_seed
	deck._rng.state = data.rng_state
	deck._presentation_serial = data.presentation_serial


static func _restore_intent(data: Dictionary, actor: Node, battle: Node, actors: Dictionary) -> RefCounted:
	if data.is_empty(): return null
	var intent := Intent.new()
	Fields.apply(intent, data.state)
	intent.target_unit = actors.get(data.target_id)
	intent.ability = battle.enemy_actions.find_ability(actor, data.ability_id) if not data.ability_id.is_empty() else null
	return intent
