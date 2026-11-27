extends RefCounted

const Assembly = preload("res://battlefields/battle_assembly.gd")
const Player = preload("res://scripts/test_unit.gd")
const Enemy = preload("res://scripts/enemy_unit.gd")
const Enemies = preload("res://enemy/enemy_catalog.gd")
const Normal = preload("res://characters/normal_character_catalog.gd")
const Loadout = preload("res://characters/character_loadout.gd")
const Controller = preload("res://battlefield_lab/mechanism_controller.gd")

static func validate_placement(definition: Resource, placements: Array) -> String:
	var error: String=definition.validate()
	if not error.is_empty():return error
	if placements.is_empty() or placements.size()>12:return "敌人数量须为1至12。"
	var occupied: Array=definition.battlefield.default_spawns.values()
	for row: Variant in placements:
		if not row is Dictionary or not Enemies.TYPES.has(row.get("enemy_id")) or not row.get("hex") is Vector2i or not definition.battlefield.valid_cells().has(row.hex) or occupied.has(row.hex):return "敌人资源无效、位置越界或占位冲突。"
		occupied.append(row.hex)
	return ""

static func prepare(definition: Resource, placements: Array, seed_value: int = 42, adapters: Dictionary = {}) -> Dictionary:
	var error:=validate_placement(definition,placements)
	if not error.is_empty():return {"battle":null,"error":error}
	var battle: Node = Assembly.create(definition.battlefield.duplicate(true), seed_value, false, adapters.get("grid"))
	battle.set_meta("battlefield_lab_v2",true)
	battle.encounter_data=null
	var grid: Node=battle.get_node("HexGrid")
	grid.set_meta("battlefield_lab_v2",true)
	grid.set_meta("damage_profile",preload("res://data/balance/balance_data_service.gd").damage_profile().duplicate(true))
	for child: Node in grid.get_children():child.free()
	for i: int in 2:
		var actor:=Player.new();actor.name="LAB_DOG_"+str(i+1);actor.build_slot_id=String(actor.name)
		actor.character_data=Normal.get_character("DOG_A" if i==0 else "DOG_B")
		actor.hex_coordinate=grid.battlefield_data.default_spawns["DogA" if i==0 else "DogB"]
		var loadout:=Loadout.new();loadout.active_skill_ids.assign(["heavy_blow","arcane_bolt",""])
		battle.loadout_overrides[String(actor.name)]=loadout
		actor.marker="A" if i==0 else "B";actor.z_index=2;grid.add_child(actor)
	for i: int in placements.size():
		var actor:=Enemy.new();actor.name="LAB_ENEMY_"+str(i+1);actor.enemy_data=Enemies.TYPES[placements[i].enemy_id]
		actor.hex_coordinate=placements[i].hex;actor.z_index=2;grid.add_child(actor)
	var runtime:RefCounted=adapters.get("controller",Controller.new())
	var renderer: Callable = adapters.get("renderer_factory", Callable())
	if adapters.has("renderer"):
		var view: Node = adapters.renderer
		renderer = func() -> Node: return view
	Assembly.attach_mechanism(battle, definition, runtime, renderer, adapters.get("all_events", false))
	return {"battle":battle,"error":""}
