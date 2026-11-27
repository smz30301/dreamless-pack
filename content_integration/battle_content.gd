extends RefCounted

const PrototypeMaps = preload("res://battlefield_lab/prototypes/catalog.gd")
const ExpansionMaps = preload("res://battlefield_lab/expansion/catalog.gd")
const Expansion = preload("res://battlefield_lab/expansion/expansion_definition.gd")
const PrototypeGrid = preload("res://battlefield_lab/prototypes/prototype_grid.gd")
const ExpansionGrid = preload("res://battlefield_lab/expansion/expansion_grid.gd")
const PrototypeRuntime = preload("res://battlefield_lab/prototypes/prototype_controller.gd")
const ExpansionRuntime = preload("res://battlefield_lab/expansion/expansion_runtime.gd")
const PrototypeView = preload("res://battlefield_lab/prototypes/prototype_renderer.gd")
const ExpansionView = preload("res://battlefield_lab/expansion/expansion_renderer.gd")
const Catalog = preload("res://enemy/enemy_catalog.gd")
const Threat = preload("res://enemy/ecology/encounter_threat_evaluator.gd")
const Roster = preload("res://enemy/ecology/ecology_config.gd")
const Encounter = preload("res://encounters/encounter_data.gd")
const Setup = preload("res://run/battle_setup_data.gd")
const RunState = preload("res://run/run_state.gd")
const Assembly = preload("res://battlefields/battle_assembly.gd")
const Validator = preload("res://run/battle_save_validator.gd")
const Restore = preload("res://run/battle_restore_adapter.gd")
const Checkpoint = preload("res://content_integration/map_checkpoint.gd")
const Fields = preload("res://run/run_save_fields.gd")
const MAX_ENEMIES := 12


static func maps() -> Array:
	return PrototypeMaps.MAPS + ExpansionMaps.MAPS


static func map_by_id(id: String) -> Resource:
	for map: Resource in maps():
		if map.battlefield.battlefield_id == id: return map
	return null


static func preset_ids(map: Resource, id: String) -> Array[String]:
	var ids: Array[String] = []
	if id == "map_default":
		for row: Dictionary in map.presets["默认"]: ids.append(row.enemy_id)
	else:
		for preset: Dictionary in Threat.encounters():
			if preset.id != id: continue
			for row: Dictionary in preset.composition:
				for count: int in int(row.count): ids.append(row.enemy_id)
			break
	return ids


static func random_ids(seed_value: int, count: int) -> Array[String]:
	var keys: Array = Catalog.TYPES.keys()
	keys.sort()
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var ids: Array[String] = []
	for index: int in clampi(count, 1, MAX_ENEMIES): ids.append(keys[rng.randi_range(0, keys.size() - 1)])
	return ids


static func enemy_description(id: String) -> String:
	var enemy: Resource = Catalog.TYPES[id]
	if not enemy.ecology_id.is_empty() and Roster.prepare():
		for row: Dictionary in Roster.document.enemies:
			if row.id == id: return "%s · %s\n特长：%s\n反制：%s" % [enemy.display_name, row.category_name if row.has("category_name") else _role(enemy), row.description, row.counter]
	var names := PackedStringArray()
	for ability: Resource in enemy.abilities: names.append(ability.ability_name)
	return "%s · %s\n特长：%s" % [enemy.display_name, _role(enemy), "、".join(names) if not names.is_empty() else "标准攻击与追击"]


static func _role(enemy: Resource) -> String:
	return preload("res://enemy/enemy_data.gd").ROLE_NAMES[enemy.role]


static func selection_error(selection: Dictionary) -> String:
	var error := Fields.shape(selection, {"map_id": TYPE_STRING, "encounter_id": TYPE_STRING, "seed": TYPE_INT, "enemy_ids": TYPE_ARRAY}, "战斗选择")
	if not error.is_empty(): return error
	if map_by_id(selection.map_id) == null or selection.encounter_id.is_empty(): return "整合地图或遭遇身份无效。"
	if selection.seed < 0 or selection.seed > 2147483647: return "Seed 必须在 0 至 2147483647 之间。"
	if selection.enemy_ids.is_empty() or selection.enemy_ids.size() > MAX_ENEMIES: return "请配置 1 至 12 名敌人。"
	for id: Variant in selection.enemy_ids:
		if not id is String or not Catalog.TYPES.has(id): return "存在未知敌人。"
	return ""


static func prepare(state: RunState, selection: Dictionary, setup: Setup = null) -> Dictionary:
	var error := selection_error(selection)
	if not error.is_empty(): return {"battle": null, "error": error}
	var definition := map_by_id(selection.map_id)
	if setup == null: setup = Setup.from_state(state) as Setup
	setup.encounter_id = selection.encounter_id
	setup.seed = selection.seed
	setup.battlefield_id = selection.map_id
	setup.encounter_override = _encounter(selection)
	error = setup.validate()
	if not error.is_empty(): return {"battle": null, "error": error}
	var deployment := _deployment(definition, selection.enemy_ids, setup.player_party_entries.size())
	if deployment.is_empty(): return {"battle": null, "error": "地图没有足够的安全部署格。"}
	var battle := Assembly.create(definition.battlefield.duplicate(true), setup.seed, true, _board(definition))
	var board: Node = battle.get_node("HexGrid")
	Assembly.configure_run(battle, setup, deployment.players)
	battle.encounter_predeployed = true
	for index: int in selection.enemy_ids.size():
		var actor := Assembly.Enemy.new()
		actor.name = _enemy_name(index)
		actor.enemy_data = Catalog.TYPES[selection.enemy_ids[index]]
		actor.hex_coordinate = deployment.enemies[index].hex
		actor.set_meta("map_role", deployment.enemies[index].role)
		board.add_child(actor)
	Assembly.attach_mechanism(battle, definition, _runtime(definition), _renderer(definition), true)
	return {"battle": battle, "error": ""}


static func checkpoint_error(state: RefCounted, selection: Dictionary, battle: Dictionary, map_state: Dictionary) -> String:
	var definition := map_by_id(selection.map_id)
	var error := Validator.validate(battle, state, definition)
	if not error.is_empty(): return error
	var expected: Dictionary = {}
	for index: int in selection.enemy_ids.size(): expected[_enemy_name(index)] = selection.enemy_ids[index]
	var actual_enemies: Dictionary = {}
	for row: Dictionary in battle.units:
		if row.kind != "ENEMY": continue
		actual_enemies[row.id] = row.template_id
		if not expected.has(row.id) and (not row.id.begins_with("BROOD_") or row.template_id != "grunt"):
			return "存档敌人与整合遭遇不一致。"
	for id: String in expected:
		if actual_enemies.get(id) != expected[id]: return "存档缺少本场初始敌人。"
	return Checkpoint.validate(definition, map_state, battle)


static func restore(state: RefCounted, selection: Dictionary, data: Dictionary, map_state: Dictionary) -> Node:
	var definition := map_by_id(selection.map_id)
	var board := _board(definition)
	var battle := Restore.prepare_for_map(data, state.damage_profile, definition.battlefield.duplicate(true), _encounter(selection), board)
	battle.encounter_predeployed = true
	var runtime := _runtime(definition)
	var renderer := _renderer(definition)
	Assembly.attach_mechanism(battle, definition, runtime, renderer, true)
	battle.set_meta("restore_battlefield", func(combat: Node, actors: Dictionary) -> void:
		Checkpoint.restore(runtime, definition, board, combat, actors, map_state)
		Assembly.add_mechanism_renderer(board, runtime, renderer))
	return battle


static func interactions(definition: Resource) -> Array:
	if definition is Expansion: return definition.interactions
	return [{"id": "", "label": definition.mechanism.display_name}]


static func can_operate(battle: Node, id: String) -> bool:
	if not battle._can_player_act() or battle.current_acting_unit.ap < 1: return false
	var runtime: RefCounted = battle.get_meta("lab_mechanism", null)
	if runtime == null or runtime.grid == null: return false
	var actor: Node = battle.current_acting_unit
	var definition: Resource = battle.grid.blueprint
	if definition is Expansion:
		if runtime.control_turns.get(str(actor.get_instance_id()) + ":" + id, -1) == runtime.state.round_number: return false
		return runtime.available_interactions(actor).any(func(item: Dictionary) -> bool: return item.id == id)
	if runtime.control_turns.get(actor.get_instance_id(), -1) == runtime.state.round_number: return false
	return definition.controls.values().any(func(hex: Vector2i) -> bool:
		return battle.grid.layer_of(hex) == battle.grid.layer_of(actor.hex_coordinate) and battle.grid.hex_distance(hex, actor.hex_coordinate) <= 1)


static func operate(battle: Node, id: String) -> bool:
	if not can_operate(battle, id): return false
	var runtime: RefCounted = battle.get_meta("lab_mechanism")
	var actor: Node = battle.current_acting_unit
	return runtime.interact(actor, id) if runtime.has_method("interact") else runtime.operate(actor)


static func _encounter(selection: Dictionary) -> Resource:
	var encounter := Encounter.new()
	encounter.encounter_id = selection.encounter_id
	encounter.display_name = "内容整合战斗"
	encounter.battlefield_id = selection.map_id
	for id: String in selection.enemy_ids:
		var row := Encounter.Spawn.new()
		row.enemy_type = id
		encounter.enemy_spawns.append(row)
	return encounter


static func _board(definition: Resource) -> Node:
	var board: Node = ExpansionGrid.new() if definition is Expansion else PrototypeGrid.new()
	board.blueprint = definition
	board.set_meta("managed_map_runtime", true)
	return board


static func _runtime(definition: Resource) -> RefCounted:
	return ExpansionRuntime.new() if definition is Expansion else PrototypeRuntime.new()


static func _renderer(definition: Resource) -> Callable:
	if definition is Expansion: return func() -> Node: return ExpansionView.new()
	return func() -> Node: return PrototypeView.new()


static func _enemy_name(index: int) -> String:
	return "IntegrationEnemy%d" % (index + 1)


static func _deployment(definition: Resource, ids: Array, player_count: int) -> Dictionary:
	var map: Resource = definition.battlefield
	var occupied: Dictionary = {}
	var players: Array[Vector2i] = []
	for id: String in ["DogA", "DogB"]:
		var hex: Vector2i = map.default_spawns[id]
		occupied[hex] = true
		if players.size() < player_count: players.append(hex)
	var candidates: Array[Vector2i] = []
	for hex: Vector2i in definition.cells_info:
		if _safe_spawn(definition, hex) and not occupied.has(hex): candidates.append(hex)
	for index: int in range(players.size(), player_count):
		if candidates.is_empty(): return {}
		var position := _nearest(definition, candidates, players[index % 2])
		players.append(position)
		candidates.erase(position)
	var defaults: Array = definition.presets["默认"]
	var enemies: Array[Dictionary] = []
	for index: int in ids.size():
		var slot: Dictionary = defaults[index % defaults.size()]
		var anchor: Vector2i = slot.hex
		var candidate := anchor
		if not candidates.has(candidate):
			if candidates.is_empty(): return {}
			candidate = _nearest(definition, candidates, anchor)
		candidates.erase(candidate)
		enemies.append({"hex": candidate, "role": str(slot.get("role", "fighter"))})
	return {"players": players, "enemies": enemies}


static func _nearest(definition: Resource, candidates: Array[Vector2i], anchor: Vector2i) -> Vector2i:
	var best := candidates[0]
	var distance := _distance(definition, best, anchor)
	for candidate: Vector2i in candidates:
		var cost := _distance(definition, candidate, anchor)
		if cost < distance or (cost == distance and candidate < best):
			distance = cost
			best = candidate
	return best


static func _safe_spawn(definition: Resource, hex: Vector2i) -> bool:
	if definition.battlefield.terrain_placements.get(hex, "floor") in ["wall", "spikes"] or definition.battlefield.object_placements.has(hex): return false
	var zone: String = definition.cells_info[hex].get("zone", "")
	if zone in ["shallow", "lift_low", "lift_high"] and not definition.networks[0].get(zone, zone != "lift_high"): return false
	if definition is Expansion:
		for item: Dictionary in definition.interactions:
			if item.hex == hex and int(item.get("hp", 0)) > 0: return false
	return true


static func _distance(definition: Resource, a: Vector2i, b: Vector2i) -> int:
	var cell_a: Dictionary = definition.cells_info[a]
	var cell_b: Dictionary = definition.cells_info[b]
	var delta: Vector2i = cell_a.local - cell_b.local
	return absi(cell_a.floor - cell_b.floor) * 32 + maxi(absi(delta.x), maxi(absi(delta.y), absi(delta.x + delta.y)))
