extends RefCounted
## 单位独享状态；共享 Profile 与 RuleData 只保存配置。

enum PredatoryState { SAFE, AT_RISK, ARMED, FRENZY_RESOLUTION }

var predatory_state: PredatoryState = PredatoryState.SAFE
var frenzy_armed: bool = false
var initialized_risk: bool = false
var trigger_counts: Dictionary = {}


func reset() -> void:
	predatory_state = PredatoryState.SAFE
	frenzy_armed = false
	initialized_risk = false
	trigger_counts.clear()
