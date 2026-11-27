extends RefCounted

const Roster = preload("res://run/core_roster.gd")
const Inventory = preload("res://run/core_inventory.gd")
const Relics = preload("res://run/core_relics.gd")
const Specials = preload("res://run/core_special_catalog.gd")


static func valid_slot(data: Dictionary, slot: int) -> bool:
	return slot >= 0 and slot <= data.departure.size() and slot < Roster.MAX_PARTY_SIZE


static func install(data: Dictionary, slot: int, role: String, member: Dictionary, retire_specials: bool = false) -> void:
	var demo: Dictionary = data.run.demo
	var snapshot := {"id": "P%d" % slot, "hex": [0, 0], "hp": int(member.stats.max_hp),
		"ap": 0, "stress": 0, "turns": 0, "statuses": {}, "panic_slot": -1, "cooldowns": {},
		"resolve": {"state": "", "id": "", "triggered": false},
		"memory": {"moved": 0, "skill": false, "family": -1}}
	if slot == data.departure.size():
		data.departure.append(member)
		data.team.append(member.breed)
		data.units.insert(slot, snapshot)
	else:
		var previous: Dictionary = data.departure[slot]
		if Inventory.living(data, slot) and (not demo.special.has(previous.id)
				or (retire_specials and not Specials.role(previous.id).is_empty())):
			data.run.profile.dogs[previous.id] = {"name": previous.name, "life": "MISSING", "rest": 0,
				"receipt": demo.active, "reason": "DISMISSED"}
		Relics.disable_owner(demo.relics, previous.id)
		if demo.has("pending_effects"):
			demo.pending_effects.erase(previous.id)
		if demo.pending_ap == slot:
			demo.pending_ap = -1
		data.departure[slot] = member
		data.team[slot] = member.breed
		data.units[slot] = snapshot
	demo.special[member.id] = role
	demo.participants.append(member.id)
