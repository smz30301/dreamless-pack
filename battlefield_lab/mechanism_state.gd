extends RefCounted

enum Phase { IDLE, WARNING, RESOLVING, ACTIVE, COOLDOWN }
var phase: Phase = Phase.IDLE
var round_number: int = 0
var entered_round: int = 0
var cycle: int = 0
var index: int = 0
var warning_cells: Array = []
var actual_cells: Array = []
var last_actual_cells: Array = []
var pending_cells: Array = []
var obstacle_hex: Variant = null
var events: Array = []
var resolutions: int = 0
var enabled: bool = true

func record(kind: String, payload: Dictionary = {}) -> void:
	events.append({"round":round_number,"kind":kind,"phase":Phase.keys()[phase],"cycle":cycle,"index":index,"payload":payload.duplicate(true)})
	if events.size()>64: events.pop_front()
