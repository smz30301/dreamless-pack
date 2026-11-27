extends RefCounted

const LAYOUTS: Dictionary = {
	"crescent_bay": preload("res://battlefields/layouts/crescent_bay.tres"),
	"gourd_rings": preload("res://battlefields/layouts/gourd_rings.tres"),
	"trefoil_court": preload("res://battlefields/layouts/trefoil_court.tres"),
	"fishbone_walk": preload("res://battlefields/layouts/fishbone_walk.tres"),
	"scorpion_gallery": preload("res://battlefields/layouts/scorpion_gallery.tres"),
	"gear_ring": preload("res://battlefields/layouts/gear_ring.tres"),
	"broken_star": preload("res://battlefields/layouts/broken_star.tres"),
	"spiral_court": preload("res://battlefields/layouts/spiral_court.tres"),
	"winged_rift": preload("res://battlefields/layouts/winged_rift.tres"),
	"honeycomb_hollows": preload("res://battlefields/layouts/honeycomb_hollows.tres"),
	"fan_ruins": preload("res://battlefields/layouts/fan_ruins.tres"),
	"hourglass_halls": preload("res://battlefields/layouts/hourglass_halls.tres"),
	"three_island_relay": preload("res://battlefields/layouts/three_island_relay.tres"),
	"opposite_echo": preload("res://battlefields/layouts/opposite_echo.tres"),
	"four_court_circuit": preload("res://battlefields/layouts/four_court_circuit.tres"),
	"rescue_island": preload("res://battlefields/layouts/rescue_island.tres"),
	"cross_gate_court": preload("res://battlefields/layouts/cross_gate_court.tres"),
	"foldbridge_ring": preload("res://battlefields/layouts/foldbridge_ring.tres"),
	"tidal_spikes": preload("res://battlefields/layouts/tidal_spikes.tres"),
	"twin_heart_court": preload("res://battlefields/layouts/twin_heart_court.tres"),
	"open_courtyard": preload("res://battlefields/layouts/open_courtyard.tres"),
	"open_terrace": preload("res://battlefields/layouts/open_terrace.tres"),
	"divided_pillars": preload("res://battlefields/layouts/divided_pillars.tres"),
	"divided_island": preload("res://battlefields/layouts/divided_island.tres"),
	"corridor_gate": preload("res://battlefields/layouts/corridor_gate.tres"),
	"corridor_pass": preload("res://battlefields/layouts/corridor_pass.tres"),
	"ruins_columns": preload("res://battlefields/layouts/ruins_columns.tres"),
	"ruins_yard": preload("res://battlefields/layouts/ruins_yard.tres"),
	"hazard_center": preload("res://battlefields/layouts/hazard_center.tres"),
	"hazard_crossing": preload("res://battlefields/layouts/hazard_crossing.tres"),
	"objective_fork": preload("res://battlefields/layouts/objective_fork.tres"),
	"objective_approach": preload("res://battlefields/layouts/objective_approach.tres"),
}


static func ids() -> Array:
	var result: Array = LAYOUTS.keys()
	result.sort()
	return result


static func get_layout(id: String) -> Resource:
	return LAYOUTS[id].duplicate(true) if LAYOUTS.has(id) else null
