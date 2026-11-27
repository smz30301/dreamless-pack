extends RefCounted

const Setup = preload("res://run/battle_setup_data.gd")
const Assembly = preload("res://battlefields/battle_assembly.gd")
const Maps = preload("res://battlefields/battlefield_manager.gd")
const Encounters = preload("res://encounters/encounter_manager.gd")
const PlayerSpawns = preload("res://encounters/player_spawn_resolver.gd")


static func prepare(setup: Setup) -> Dictionary:
	var error := setup.validate()
	if not error.is_empty(): return {"battle": null, "error": error}
	var encounter := setup.get_encounter()
	var map: Resource = Maps.load_map(Maps.index_of(setup.battlefield_id)) if setup.layout_snapshot.is_empty() else Maps.LayoutSnapshot.restore_unchecked(setup.layout_snapshot)
	var resolved := PlayerSpawns.resolve(map, encounter, setup.player_party_entries.size())
	if not resolved.error.is_empty(): return {"battle": null, "error": resolved.error}
	var spawns: Array[Vector2i] = []
	spawns.assign(resolved.positions)
	error = Encounters.validate(encounter, map, spawns)
	if not error.is_empty(): return {"battle": null, "error": error}
	var battle: Node = Assembly.create(map, setup.seed, true)
	var grid: Node = battle.get_node("HexGrid")
	if map.layout_version>0: grid.set_meta("map_layout",Maps.LayoutSnapshot.capture(map))
	Assembly.clear_authored_units(grid, true)
	Assembly.configure_run(battle, setup, spawns)
	return {"battle": battle, "error": ""}
