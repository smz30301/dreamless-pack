extends RefCounted
## 精神判定（暗黑地牢式美德 / 崩溃）的数据与掷骰。
## 每场战斗首次到达阈值时判定一次：25% 美德，75% 崩溃。
## 崩溃后压力可以突破 100，达到死亡阈值时立即死亡。

const PATH := "res://data/core_demo/mental.json"
const DEFAULT := {
	"version": 1,
	"threshold": 100,
	"death_threshold": 200,
	"virtue_chance": 25,
	"virtue_recovery": 50,
	"virtues": [
		{"id": "stalwart", "name": "坚毅", "attack": 2, "stress_resist": 30, "team_calm": 5,
			"unique": "guard", "text": "攻击 +2，精神抗性 +30%；触发时全队压力 −5；戒备护盾 +2。"},
		{"id": "tenacious", "name": "顽强", "attack": 2, "stress_resist": 30, "team_calm": 5,
			"unique": "regen", "text": "攻击 +2，精神抗性 +30%；触发时全队压力 −5；每个自身回合开始恢复 2 生命。"},
		{"id": "inspiring", "name": "鼓舞", "attack": 2, "stress_resist": 30, "team_calm": 5,
			"unique": "aura", "text": "攻击 +2，精神抗性 +30%；触发时全队压力 −5；存活时全队普攻与技能伤害 +1。"},
	],
	"afflictions": [
		{"id": "selfish", "name": "自私", "attack": -2, "stress_resist": -25, "team_calm": -5,
			"unique": "refuse", "text": "攻击 −2，精神抗性 −25%；触发时全队压力 +5；拒绝队友的治疗与增益。"},
		{"id": "fearful", "name": "恐惧", "attack": -2, "stress_resist": -25, "team_calm": -5,
			"unique": "dread", "text": "攻击 −2，精神抗性 −25%；触发时全队压力 +5；每个自身回合开始 +3 压力。"},
		{"id": "hysterical", "name": "慌乱", "attack": -2, "stress_resist": -25, "team_calm": -5,
			"unique": "frenzy", "text": "攻击 −2，精神抗性 −25%；触发时全队压力 +5；每个自身回合少恢复 1 AP。"},
	],
}

static var _data: Dictionary


static func data() -> Dictionary:
	if _data.is_empty():
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
		_data = parsed if parsed is Dictionary else DEFAULT.duplicate(true)
	if _data.is_empty():
		_data = DEFAULT.duplicate(true)
	return _data


static func threshold() -> int:
	return int(data().get("threshold", 100))


static func death_threshold() -> int:
	return int(data().get("death_threshold", 200))


static func virtue_chance() -> int:
	return int(data().get("virtue_chance", 25))


static func virtue_recovery() -> int:
	return int(data().get("virtue_recovery", 50))


static func definition(id: String) -> Dictionary:
	for pool: Array in [data().get("virtues", []), data().get("afflictions", [])]:
		for row: Dictionary in pool:
			if String(row.get("id", "")) == id:
				return row.duplicate(true)
	return {}


static func name(id: String) -> String:
	return String(definition(id).get("name", ""))


static func rule(id: String) -> String:
	return String(definition(id).get("text", ""))


static func pool(state: String) -> Array:
	return data().get("virtues" if state == "virtue" else "afflictions", [])


static func chance_for(seed_value: int, order_index: int, turns: int) -> int:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value + order_index * 100003 + turns * 17 + 1009
	return rng.randi_range(1, 100)


static func roll(seed_value: int, order_index: int, turns: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value + order_index * 100003 + turns * 17 + 1009
	var chance := rng.randi_range(1, 100)
	var state := "virtue" if chance <= virtue_chance() else "affliction"
	var rows: Array = pool(state)
	var row: Dictionary = rows[rng.randi_range(0, rows.size() - 1)] if not rows.is_empty() else {}
	return {"state": state, "id": String(row.get("id", "")), "roll": chance,
		"name": String(row.get("name", "")), "virtue": state == "virtue"}


static func validate() -> String:
	var rows := data()
	if int(rows.get("version", 0)) != 1:
		return "精神判定配置版本无效。"
	if int(rows.get("threshold", 0)) <= 0 or int(rows.get("death_threshold", 0)) <= int(rows.get("threshold", 0)):
		return "精神判定阈值无效。"
	if virtue_chance() < 1 or virtue_chance() > 100:
		return "美德概率必须在 1–100。"
	if virtue_recovery() < 0 or virtue_recovery() >= threshold():
		return "美德回落值必须低于判定阈值。"
	var ids := {}
	for key: String in ["virtues", "afflictions"]:
		var pool_rows: Variant = rows.get(key)
		if not pool_rows is Array or pool_rows.size() != 3:
			return "精神判定需要 3 个美德与 3 个崩溃。"
		for row: Variant in pool_rows:
			if not row is Dictionary or not row.has_all(["id", "name", "attack", "stress_resist", "team_calm", "unique", "text"]):
				return "精神判定条目字段无效。"
			if String(row.id).is_empty() or ids.has(row.id) or int(row.attack) == 0 or int(row.stress_resist) == 0:
				return "精神判定条目标识或数值无效。"
			ids[row.id] = true
	return ""
