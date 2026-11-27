extends RefCounted

const Balance = preload("res://data/balance/balance_data_service.gd")

const Catalog = preload("res://characters/normal_character_catalog.gd")
const ALGORITHM_VERSION: int = 1
static var CONFIG_VERSION: int = Balance.generation_version()
static var config_version: int = CONFIG_VERSION
const MAX_SEED: int = 9007199254740991
const MIN_BUDGET: int = 48
const MAX_BUDGET: int = 52
const STAT_KEYS: Array[String] = ["max_hp", "attack_power", "agility", "spell_power", "composure"]
const MINIMUM: Array[int] = [8, 2, 3, 0, 0]
const MAXIMUM: Array[int] = [16, 6, 8, 8, 8]
const WEIGHT_SCALE: int = 64

static var _profile_epoch: int = -1
static var _profiles: Dictionary = {}
static var _action_sets: Dictionary = {}
static var _breed_tables: Dictionary = {}


static func generate(breed_id: String, seed_value: int, version: int = -1) -> Dictionary:
	var profile := _profile(version)
	if profile.is_empty() or not profile.breeds.has(breed_id): return {}
	version = int(profile.generation.version)
	if seed_value < 0 or seed_value > MAX_SEED or not Catalog.CHARACTERS.has(breed_id): return {}
	var table := _table(breed_id, version)
	if table.is_empty() or int(table.total_weight) <= 0: return {}
	var rng := RandomNumberGenerator.new()
	rng.seed = derive_seed(seed_value, "NORMAL_STATS:%d:%d:%s" % [ALGORITHM_VERSION, version, breed_id])
	# Two private draws retain every positive-weight interval, including intervals above 32 bits.
	var value: int = (int(rng.randi()) & 0x1fffff) * 4294967296 + int(rng.randi())
	var ticket: int = value % int(table.total_weight)
	var lower: int = 0
	var upper: int = table.cumulative.size() - 1
	while lower < upper:
		var middle: int = (lower + upper) >> 1
		if ticket < int(table.cumulative[middle]): upper = middle
		else: lower = middle + 1
	return _dictionary(table["values"][lower])


static func budget(stats: Dictionary, movement: int = 2, attack_range: int = 1, version: int = -1) -> int:
	if not validate_stats(stats, version).is_empty(): return -1
	var config: Dictionary = _profile(version).generation
	var result: int = 0
	for i: int in STAT_KEYS.size(): result += int(stats[STAT_KEYS[i]]) * int(config.budget_weights[i])
	var threshold: int = 0
	for pair: Array in config.calm_thresholds:
		if int(stats.composure) >= int(pair[0]): threshold = int(pair[1])
	return result + int(config.movement_weight) * (movement - int(config.base_movement)) + int(config.range_weight) * (attack_range - int(config.base_range)) + threshold


static func validate_stats(stats: Dictionary, version: int = -1) -> String:
	var profile := _profile(version)
	if profile.is_empty(): return "普通个体生成配置版本不存在。"
	var config: Dictionary = profile.generation
	if stats.size() != STAT_KEYS.size(): return "普通个体必须恰好保存五项基础属性。"
	for index: int in STAT_KEYS.size():
		var key: String = STAT_KEYS[index]
		if not stats.get(key) is int or stats[key] < int(config.minimum[index]) or stats[key] > int(config.maximum[index]):
			return "普通个体基础属性类型或范围无效：" + key
	return ""


static func validate_stats_any(stats: Dictionary) -> String:
	for version: int in Balance.generation_versions():
		if validate_stats(stats, version).is_empty(): return ""
	return "角色历史基础属性与合法生成配置均不一致。"


static func current_version() -> int:
	return Balance.generation_version()


static func supports_version(version: int) -> bool:
	return not _profile(version).is_empty()


static func birth_profile(breed_id: String, version: int) -> Dictionary:
	return _profile(version).get("breeds", {}).get(breed_id, {}).duplicate(true)


static func _profile(version: int) -> Dictionary:
	if not Balance.ensure_loaded(): return {}
	if _profile_epoch != Balance.epoch:
		_profiles.clear(); _action_sets.clear(); _breed_tables.clear()
		_profile_epoch = Balance.epoch
		CONFIG_VERSION = Balance.generation_version(); config_version = CONFIG_VERSION
	if version == -1: version = CONFIG_VERSION
	if not _profiles.has(version): _profiles[version] = Balance.generation_profile(version)
	return _profiles[version]


static func derive_seed(seed_value: int, domain: String) -> int:
	var accumulator: int = posmod(seed_value, MAX_SEED)
	for index: int in domain.length():
		accumulator = (accumulator * 131 + domain.unicode_at(index) + 1) % MAX_SEED
	return accumulator


static func configuration(breed_id: String, version: int = -1) -> Dictionary:
	var profile := _profile(version)
	if profile.is_empty() or not profile.breeds.has(breed_id): return {}
	version = int(profile.generation.version)
	var config: Dictionary = profile.generation
	var definition: Dictionary = profile.breeds[breed_id]
	var table := _table(breed_id, version)
	var combinations: int = 1
	for i: int in 5: combinations *= int(config.maximum[i]) - int(config.minimum[i]) + 1
	return {"algorithm_version": ALGORITHM_VERSION, "config_version": version,
		"minimum": config.minimum.duplicate(), "maximum": config.maximum.duplicate(), "minimum_budget": config.minimum_budget,
		"maximum_budget": config.maximum_budget, "move_range": int(definition.move_range), "attack_range": int(definition.attack_range),
		"raw_combinations": combinations, "budget_combinations": table.budget_count,
		"sampling_combinations": table["values"].size(), "total_weight": table.total_weight,
		"sampling": "INTEGER_CDF_PARETO_FRONTIER", "weight_scale": config.weight_scale,
		"seed_domain": "NORMAL_STATS:%d:%d:%s" % [ALGORITHM_VERSION, version, breed_id]}


static func is_sampling_combination(breed_id: String, stats: Dictionary, version: int = -1) -> bool:
	var profile := _profile(version)
	if profile.is_empty() or not profile.breeds.has(breed_id) or not validate_stats(stats, version).is_empty(): return false
	version = int(profile.generation.version)
	var config: Dictionary = profile.generation
	var definition: Dictionary = profile.breeds[breed_id]
	var point_budget: int = budget(stats, int(definition.move_range), int(definition.attack_range), version)
	if point_budget < int(config.minimum_budget) or point_budget > int(config.maximum_budget): return false
	for index: int in STAT_KEYS.size():
		if int(stats[STAT_KEYS[index]]) >= int(config.maximum[index]): continue
		var improved: Dictionary = stats.duplicate()
		improved[STAT_KEYS[index]] += 1
		if budget(improved, int(definition.move_range), int(definition.attack_range), version) <= int(config.maximum_budget): return false
	return true


static func _table(breed_id: String, version: int) -> Dictionary:
	var cache_key: String = "%d:%s" % [version, breed_id]
	if _breed_tables.has(cache_key): return _breed_tables[cache_key]
	var profile := _profile(version)
	if profile.is_empty(): return {}
	var config: Dictionary = profile.generation
	var definition: Dictionary = profile.breeds[breed_id]
	var action_key: String = "%d:%d:%d" % [version, int(definition.move_range), int(definition.attack_range)]
	if not _action_sets.has(action_key): _action_sets[action_key] = _enumerate(int(definition.move_range), int(definition.attack_range), version, config)
	var source: Dictionary = _action_sets[action_key]
	var centers: Array[int] = []
	for key: String in STAT_KEYS: centers.append(int(definition.stats[key]))
	var cumulative := PackedInt64Array()
	var total: int = 0
	for values: Array in source["values"]:
		var weight: int = 1
		for index: int in STAT_KEYS.size():
			var span: int = int(config.maximum[index]) - int(config.minimum[index])
			var denominator: int = span + 4 * absi(int(values[index]) - centers[index])
			weight *= maxi(1, int(floor(float(int(config.weight_scale) * span * span) / float(denominator * denominator))))
		total += weight
		cumulative.append(total)
	var table: Dictionary = {"values": source["values"], "budget_count": source.budget_count,
		"cumulative": cumulative, "total_weight": total}
	_breed_tables[cache_key] = table
	return table


static func _enumerate(movement: int, attack_range: int, version: int, config: Dictionary) -> Dictionary:
	var legal: Array = []
	var count: int = 0
	for hp: int in range(int(config.minimum[0]), int(config.maximum[0]) + 1):
		for attack: int in range(int(config.minimum[1]), int(config.maximum[1]) + 1):
			for agility: int in range(int(config.minimum[2]), int(config.maximum[2]) + 1):
				for spell: int in range(int(config.minimum[3]), int(config.maximum[3]) + 1):
					for calm: int in range(int(config.minimum[4]), int(config.maximum[4]) + 1):
						var values: Array[int] = [hp, attack, agility, spell, calm]
						var stats: Dictionary = _dictionary(values)
						var point_budget: int = budget(stats, movement, attack_range, version)
						if point_budget < int(config.minimum_budget) or point_budget > int(config.maximum_budget): continue
						count += 1
						var dominated: bool = false
						for index: int in STAT_KEYS.size():
							if values[index] >= int(config.maximum[index]): continue
							var improved: Dictionary = stats.duplicate()
							improved[STAT_KEYS[index]] += 1
							if budget(improved, movement, attack_range, version) <= int(config.maximum_budget):
								dominated = true
								break
						if not dominated: legal.append(values)
	return {"values": legal, "budget_count": count}


static func _dictionary(values: Array) -> Dictionary:
	var result: Dictionary = {}
	for index: int in STAT_KEYS.size(): result[STAT_KEYS[index]] = int(values[index])
	return result
