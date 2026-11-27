extends RefCounted
## 定义只读。只在新战斗初始化时配置节点，不重用上一场的运行状态。
const Resolver = preload("res://encounters/formation_spawn_resolver.gd")
const Formation = preload("res://encounters/formation_data.gd")
const Enemy = preload("res://scripts/enemy_unit.gd")
const Catalog = preload("res://enemy/enemy_catalog.gd")
const Status = preload("res://combat/status_state.gd")
const Maps = preload("res://battlefields/battlefield_manager.gd")
const ENCOUNTERS = [
	preload("res://encounters/data/first_contact.tres"),
	preload("res://encounters/data/iron_wall.tres"),
	preload("res://encounters/data/assassin_hunt.tres"),
	preload("res://encounters/data/cursed_ground.tres"),
	preload("res://encounters/data/elite_patrol.tres"),
	preload("res://encounters/data/dark_squad.tres"),
	preload("res://encounters/data/support_fortress.tres"),
	preload("res://encounters/data/execution_team.tres"),
	preload("res://encounters/data/hook_and_fang.tres"),
	preload("res://encounters/data/nightmare_hunt.tres"),
	preload("res://encounters/data/plague_line.tres"),
	preload("res://encounters/data/kill_zone.tres"),
	preload("res://encounters/data/cursed_shot.tres"),
	preload("res://encounters/data/dragged_to_hell.tres"),
	preload("res://encounters/data/mental_collapse.tres"),
	preload("res://encounters/data/support_battery.tres"),
	preload("res://encounters/data/split_formation.tres"),
	preload("res://encounters/data/dark_company.tres")]

static func battlefield_index(encounter: Resource) -> int:
	if encounter == null: return -1
	return Maps.index_of(encounter.battlefield_id)

static func validate(encounter: Resource, map: Resource, player_spawns: Array) -> String:
	if encounter == null or encounter.encounter_id.is_empty() or encounter.display_name.is_empty() or encounter.enemy_spawns.is_empty(): return "遭遇定义不完整。"
	if battlefield_index(encounter) < 0 or map == null: return "未知战场。"
	if encounter.difficulty < 1: return "难度必须大于零。"
	var positions: Array = player_spawns.duplicate()
	for spawn: Resource in encounter.enemy_spawns:
		if spawn == null or not Catalog.TYPES.has(spawn.enemy_type): return "未知敌人职业。"
		if spawn.optional_level < 1: return "敌人等级必须大于零。"
	if not Formation.NAMES.has(encounter.formation_id): return "未知阵型。"
	if map.layout_mode != 0:
		for hex: Vector2i in player_spawns:
			if map.deployment_zone(hex) != 0: return "玩家出生点不在玩家部署区。"
	var resolved := Resolver.resolve(map, encounter, player_spawns)
	if not resolved.error.is_empty(): return resolved.error
	positions.append_array(resolved.positions)
	return Maps.validate_map(map, positions)

static func initialize(battle: Node, encounter: Resource) -> Dictionary:
	var grid: Node2D = battle.get_node("HexGrid")
	var players: Array = []
	var existing: Array = []
	for child in grid.get_children():
		if child is Enemy: existing.append(child)
		elif child.get("character_data") != null: players.append(child.hex_coordinate)
	var error := validate(encounter, grid.battlefield_data, players)
	if not error.is_empty(): return {"error": error, "enemies": []}
	var resolved := Resolver.resolve(grid.battlefield_data, encounter, players)
	battle.spawn_diagnostics = resolved
	var counts := {}
	var seen := {}
	for spawn: Resource in encounter.enemy_spawns: counts[spawn.enemy_type] = int(counts.get(spawn.enemy_type, 0)) + 1
	var active: Array = []
	for i in encounter.enemy_spawns.size():
		var spawn: Resource = encounter.enemy_spawns[i]
		var actor: Node2D
		if i < existing.size(): actor = existing[i]
		else:
			actor = Enemy.new()
			actor.name = "EncounterEnemy%d" % (i + 1)
			actor.z_index = 1
			grid.add_child(actor)
		actor.configure(Catalog.TYPES[spawn.enemy_type])
		actor.hex_coordinate = resolved.positions[i]
		actor.statuses = Status.new()
		actor.ability_cooldowns.clear()
		actor.intent = null
		actor.show()
		seen[spawn.enemy_type] = int(seen.get(spawn.enemy_type, 0)) + 1
		if counts[spawn.enemy_type] > 1:
			actor.display_name += " %d" % seen[spawn.enemy_type]
			actor.marker += str(seen[spawn.enemy_type])
		active.append(actor)
	for actor: Node2D in existing:
		if active.has(actor): continue
		actor.hp = 0
		actor.intent = null
		actor.statuses = Status.new()
		actor.ability_cooldowns.clear()
		actor.hide()
	return {"error": "", "enemies": active}

static func enemy_list(encounter: Resource) -> String:
	var names := PackedStringArray()
	for spawn: Resource in encounter.enemy_spawns:
		var role: int = spawn.spawn_role if spawn.spawn_role >= 0 else Catalog.TYPES[spawn.enemy_type].preferred_spawn_role if Catalog.TYPES.has(spawn.enemy_type) else 0
		names.append((Catalog.TYPES[spawn.enemy_type].display_name if Catalog.TYPES.has(spawn.enemy_type) else "未知职业") + "·" + Formation.ROLE_NAMES[clampi(role, 0, 4)])
	return "阵型：" + Formation.NAMES.get(encounter.formation_id, encounter.formation_id) + "｜敌人列表：" + "、".join(names)
