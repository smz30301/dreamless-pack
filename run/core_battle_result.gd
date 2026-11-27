extends RefCounted

const Loot = preload("res://run/core_loot.gd")


static func run_id() -> String:
	return Crypto.new().generate_random_bytes(16).hex_encode()


static func begin(id: String, index: int, seed: int, ap_penalty: int = -1) -> Dictionary:
	return {"id": "%s:%d" % [id, index], "run_id": id, "seed": seed,
		"started_at": int(Time.get_unix_time_from_system()), "entry_hp": {},
		"used_items": {}, "ap_penalty": ap_penalty}


static func capture(context: Dictionary, map_id: String, snapshot: Dictionary, actors: Array,
		crate_broken: bool, legacy_terminal: bool) -> Dictionary:
	var players: Array[Dictionary] = []
	var enemies: Array[Dictionary] = []
	var alive: Array[String] = []
	var fallen: Array[String] = []
	for unit in actors:
		if not unit.auxiliary.is_empty():
			continue
		var key := String(unit.name)
		if context.started_at != null and not context.entry_hp.has(key):
			continue
		var row: Dictionary = snapshot.units[unit.stable_order]
		var identity := String(unit.get_meta("persistent_dog_id", key))
		var status := {}
		if not row.statuses.is_empty():
			status = row.statuses.duplicate(true)
		var participant := {"id": identity, "slot": int(unit.stable_order), "name": String(unit.display_name),
			"hp_before": context.entry_hp.get(key), "hp": int(row.hp), "max_hp": int(unit.max_hp),
			"max_ap": int(unit.max_ap), "stress": int(row.stress), "turns": int(row.turns),
			"injuries": ["bleeding"] if status.has("bleeding") else [], "statuses": status}
		if unit.enemy:
			enemies.append(participant)
		else:
			players.append(participant)
			if row.hp > 0:
				alive.append(identity)
			else:
				fallen.append(identity)
	var sources: Array[Dictionary] = []
	if snapshot.outcome == "victory" and not legacy_terminal:
		sources.append({"id": "encounter_victory", "label": "普通遭遇", "condition": "清除场上敌人", "item": ""})
	var crate: Dictionary = Loot.crate_source(map_id)
	if crate_broken and not crate.is_empty():
		sources.append(crate)
	var encounter_id := "M01_core_EN01_EN02" if map_id == "M01" else map_id + "_core"
	return {"id": context.id, "run_id": context.run_id, "seed": snapshot.seed, "run_seed": context.seed,
		"map_id": map_id, "encounter_id": encounter_id, "outcome": snapshot.outcome,
		"started_at": context.started_at, "ended_at": null if legacy_terminal else int(Time.get_unix_time_from_system()),
		"rounds": snapshot.round, "players": players, "enemies": enemies, "alive": alive, "fallen": fallen,
		"sources": sources, "used_items": context.used_items.duplicate(true), "legacy_terminal": legacy_terminal}
