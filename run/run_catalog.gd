extends RefCounted

const Definition = preload("res://run/run_definition_data.gd")
const Seed = preload("res://run/run_seed.gd")
const ROUTES: Dictionary = {
	"ROUTE_A": preload("res://run/data/route_a.tres"),
	"ROUTE_B": preload("res://run/data/route_b.tres"),
	"ROUTE_C": preload("res://run/data/route_c.tres"),
}


static func get_route(id: String) -> Definition:
	return ROUTES.get(id) as Definition


static func get_routes() -> Array[Definition]:
	var definitions: Array[Definition] = []
	for id: String in ROUTES:
		definitions.append(get_route(id))
	return definitions


static func select_route(run_seed: int) -> Definition:
	var rng := RandomNumberGenerator.new()
	rng.seed = Seed.route_seed(run_seed)
	var definitions := get_routes()
	return definitions[rng.randi_range(0, definitions.size() - 1)]


static func validate_all() -> String:
	for id: String in ROUTES:
		var definition := get_route(id)
		if definition == null or definition.run_definition_id != id:
			return "短 Run 目录 ID 与路线定义不一致：" + id
		var error := definition.validate()
		if not error.is_empty():
			return id + "：" + error
	return ""
