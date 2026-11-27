extends RefCounted

const State = preload("res://meta/meta_state.gd")
const Store = preload("res://meta/meta_store.gd")
const Calculator = preload("res://meta/meta_reward_calculator.gd")
var store: Store
var error_message: String = ""
var startup_message: String = ""


func _init(path: String = Store.DEFAULT_PATH, individual_mode: bool = false) -> void:
	store = Store.new(path, individual_mode)


func open() -> bool:
	var success := store.load_state()
	error_message = store.error_message
	startup_message = store.recovery_message
	return success


static func new_run_token() -> String:
	return Crypto.new().generate_random_bytes(16).hex_encode()


func state_data() -> Dictionary:
	return store.state.export_data()


func research_points() -> int:
	return int(store.state.data.currency.research_points)


func pending_tokens() -> Array:
	return store.state.data.pending_rewards.keys()


func reward(token: String) -> Dictionary:
	return store.state.data.claimed_runs.get(token, store.state.data.pending_rewards.get(token, {})).duplicate(true)


func is_claimed(token: String) -> bool:
	return store.state.data.claimed_runs.has(token)


func stage_reward(token: String, snapshot: Dictionary) -> bool:
	error_message = ""
	if token.is_empty(): return false
	if not _reload(): return false
	if not reward(token).is_empty(): return true
	var record := Calculator.calculate(snapshot)
	if record.is_empty():
		error_message = "Run 尚未结束或结算数据无效，不能提交永久奖励。"
		return false
	record["run_token"] = token
	var candidate := state_data()
	candidate.pending_rewards[token] = record
	candidate.revision += 1
	return _save(candidate)


func claim(token: String) -> bool:
	error_message = ""
	if not _reload(): return false
	if is_claimed(token):
		error_message = "本次奖励已领取。"
		return false
	if not store.state.data.pending_rewards.has(token):
		error_message = "没有可领取的本次奖励。"
		return false
	var candidate := state_data()
	var record: Dictionary = candidate.pending_rewards[token]
	candidate.currency.research_points += int(record.research_points)
	for key: String in State.STAT_KEYS:
		if State.MAX_STATS.has(key): candidate.statistics[key] = maxi(candidate.statistics[key], int(record.statistics[key]))
		else: candidate.statistics[key] += int(record.statistics[key])
	record["claimed_at_unix"] = int(Time.get_unix_time_from_system())
	candidate.claimed_runs[token] = record
	candidate.pending_rewards.erase(token)
	candidate.revision += 1
	return _save(candidate)


func _reload() -> bool:
	if store.load_state(): return true
	error_message = store.error_message
	return false


func _save(candidate: Dictionary) -> bool:
	if store.save_data(candidate): return true
	error_message = store.error_message
	return false
